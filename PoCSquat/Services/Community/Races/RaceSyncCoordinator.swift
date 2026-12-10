import Foundation
import UserNotifications

// Races (slice R3): one code path that uploads this racer's steps, reads the
// field, remembers the standings and raises local pings. The HealthKit step
// observer's wake and the hourly refresh task call `backgroundSync`; screens
// call `syncRace` (one race) or `syncAll(trigger: .foreground)`. Pings are
// local only (no remote push, no CloudKit subscription) and fire when the
// phone next wakes, so they can be an hour or more late.

/// What one race's sync found. Screens show `view` when there is one.
enum RaceSyncResult {
    /// Uploaded my entry and read the field (a running or ended race).
    case synced(RaceSyncView)
    /// My steps could not be read (Health is closed while the phone is
    /// locked): nothing uploaded, but the field was read and pings decided
    /// from my entry as last uploaded. Screens show `view` and may say my
    /// own total is not current.
    case stepsUnreadable(RaceSyncView)
    /// Not started: nothing uploaded; the start ping is (re)scheduled.
    case upcoming(RaceSyncView)
    /// A race this phone has not joined (or has left): read, nothing written.
    case notJoined(RaceSyncView)
    /// Deleted, cancelled or hidden: its pings and standings are gone.
    case vanished
    /// This account is no longer in it (left or deleted elsewhere).
    case notRacing
    /// Offline or CloudKit failed. The previous standings are kept.
    case failed
    /// Another sync of the same race is running.
    case busy
}

struct RaceSyncView {
    let race: Race
    let entries: [RaceEntry]
    let standings: RaceStandings
}

/// What a whole pass did, for logs and tests.
struct RaceSyncReport: Equatable {
    var attempted: [String] = []
    var synced = 0
    var failed = 0
    /// True when the pass did nothing at all (no joined live race, or a
    /// HealthKit wake too soon after the last pass, or one already running).
    var skipped = false
    /// True when a background pass hit its time limit.
    var timedOut = false
}

@MainActor
final class RaceSyncCoordinator {
    enum Trigger: Equatable {
        /// HealthKit's step observer (background delivery, also in the foreground).
        case healthKitWake
        /// The hourly `BGAppRefreshTask`.
        case refreshTask
        /// A screen asked.
        case foreground
    }

    static let shared = RaceSyncCoordinator(service: RaceService.shared, steps: HealthKitRaceStepSource(),
                                            notifications: .shared)

    /// Races per background wake. Each is up to four CloudKit calls and one
    /// Health query; three fit the wake's time budget with room to spare.
    static let maxRacesPerWake = 3
    /// A screen may refresh every race this phone is in.
    static let maxRacesForeground = RaceRules.maxEntriesRead
    /// HealthKit's observer also fires for every new sample while the app is
    /// in front; passes closer together than this are skipped.
    static let minHealthKitInterval: TimeInterval = 15 * 60
    /// An upcoming race is checked (cancelled? the start ping still right?)
    /// in the background only within this long before its start.
    static let upcomingCheckWindow: TimeInterval = 24 * 3_600
    /// Time limits inside a background wake, after the existing work there.
    static let refreshTaskTimeLimit: TimeInterval = 15
    static let healthKitWakeTimeLimit: TimeInterval = 10

    private let service: RaceServicing
    private let steps: RaceStepSource
    private let notifications: NotificationService
    let settings: RaceNotificationSettings
    let memory: RaceSyncMemory
    // R3-WIRE: pass slice 2's private labels store here
    // (`labelFor: { RaceLabels.shared.label(for: $0) }` or its equivalent).
    /// A racer's private label on this phone, by account.
    var labelFor: (String) -> String?
    /// Told of every race view built and every race let go (nil), with
    /// whether my steps were read this sync and `now`: the watch's race (R7).
    var onRaceView: ((String, RaceSyncView?, _ myStepsRead: Bool, Date) -> Void)?
    /// Told when `forgetAll` drops every race (community data deletion).
    var onForgetAll: (() -> Void)?
    private let clock: () -> Date

    private var inFlight: Set<String> = []
    private var passRunning = false
    private var lastHealthKitPass: Date?

    init(service: RaceServicing, steps: RaceStepSource, notifications: NotificationService,
         defaults: UserDefaults = .standard, labelFor: @escaping (String) -> String? = { _ in nil },
         clock: @escaping () -> Date = { Date() }) {
        self.service = service
        self.steps = steps
        self.notifications = notifications
        self.settings = RaceNotificationSettings(defaults: defaults)
        self.memory = RaceSyncMemory(defaults: defaults)
        self.labelFor = labelFor
        self.clock = clock
    }

    // MARK: Background

    /// The background entry point: a bounded pass inside a time limit. Never
    /// throws and always returns, so the caller's completion runs; call it
    /// after the wake's existing work.
    @discardableResult
    func backgroundSync(trigger: Trigger, timeLimit: TimeInterval? = nil) async -> RaceSyncReport {
        let limit = timeLimit ?? (trigger == .healthKitWake ? Self.healthKitWakeTimeLimit : Self.refreshTaskTimeLimit)
        var report = RaceSyncReport(skipped: true)
        let finished = await RaceTimeLimit.run(seconds: limit) { [self] in
            report = await syncAll(trigger: trigger)
        }
        if !finished { report.timedOut = true }
        return report
    }

    // MARK: Passes

    /// Syncs the joined races that need it: running ones first, then ended
    /// ones whose result is not final yet, then (in the background only
    /// those within a day of their start) upcoming ones; the least recently
    /// tried first within each group. A background trigger takes at most
    /// `maxRacesPerWake`. With no such race it makes no call at all.
    @discardableResult
    func syncAll(trigger: Trigger, now: Date? = nil) async -> RaceSyncReport {
        let now = now ?? clock()
        guard !passRunning else { return RaceSyncReport(skipped: true) }
        if trigger == .healthKitWake, let last = lastHealthKitPass,
           now.timeIntervalSince(last) < Self.minHealthKitInterval {
            return RaceSyncReport(skipped: true)
        }
        passRunning = true
        defer { passRunning = false }

        let joined = service.joinedRaceNames
        forgetRacesNoLongerJoined(joined: joined)
        let records = memory.records
        let candidates = joined.subtracting(memory.done).compactMap { name -> (String, Int, Date)? in
            guard let group = Self.group(records[name]?.info, trigger: trigger, now: now) else { return nil }
            return (name, group, records[name]?.lastAttempt ?? .distantPast)
        }
        .sorted { ($0.1, $0.2, $0.0) < ($1.1, $1.2, $1.0) }
        let limit = trigger == .foreground ? Self.maxRacesForeground : Self.maxRacesPerWake
        let chosen = candidates.prefix(limit).map(\.0)
        guard !chosen.isEmpty else { return RaceSyncReport(skipped: true) }
        if trigger == .healthKitWake { lastHealthKitPass = now }

        var report = RaceSyncReport()
        for name in chosen {
            if Task.isCancelled { break }
            report.attempted.append(name)
            switch await syncRace(named: name, now: now) {
            case .failed, .stepsUnreadable: report.failed += 1
            case .busy:   break
            default:      report.synced += 1
            }
        }
        return report
    }

    /// 0 running (or not known yet), 1 ended but not final, 2 upcoming; nil
    /// to leave it for now.
    private static func group(_ info: RaceSyncInfo?, trigger: Trigger, now: Date) -> Int? {
        guard let info else { return 0 }
        if now < info.startDate {
            let soon = info.startDate.timeIntervalSince(now) <= upcomingCheckWindow
            return soon || trigger == .foreground ? 2 : nil
        }
        return now < info.endDate ? 0 : 1
    }

    // MARK: One race

    /// Syncs one race: for a joined race that has started, reads my steps,
    /// uploads my entry (steps, crossing moment, `syncedAt`), reads the
    /// field, compares with the standings last seen and pings. What screens
    /// call for a foreground refresh of the race they show.
    func syncRace(named name: String, now: Date? = nil) async -> RaceSyncResult {
        let now = now ?? clock()
        guard !inFlight.contains(name) else { return .busy }
        inFlight.insert(name)
        defer { inFlight.remove(name) }

        let joined = service.joinedRaceNames.contains(name)
        do {
            guard let race = try await service.fetchRace(recordName: name) else {
                if joined { finish(name, done: true) }
                return .vanished
            }
            guard joined else {
                let entries = try await service.fetchEntries(for: race, now: now)
                return .notJoined(view(race, entries, now: now))
            }
            let info = RaceSyncInfo(race)
            memory.update(name, info: info) { $0.lastAttempt = now }

            if now < race.startDate {
                await scheduleReminders(name, info: info, iFinished: false, now: now)
                let entries = try await service.fetchEntries(for: race, now: now)
                return .upcoming(view(race, entries, now: now))
            }

            // Health is unreadable while the phone is locked, which is when
            // most background wakes come: skip the upload, but still read the
            // field for the pings that don't depend on my total (see `record`).
            var tally: RaceTally?
            do {
                tally = try await RaceProgress.myTally(race: race, source: steps, now: now)
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                tally = nil
            }
            // A pass past its time limit must not upload or ping later.
            try Task.checkCancellation()
            if let tally {
                guard try await service.updateMyEntry(in: race, steps: tally.steps, finishedAt: tally.finishedAt,
                                                      syncedAt: now, now: now) != nil else {
                    // Left on another phone, or the entry was deleted: the
                    // service has already forgotten the join.
                    finish(name, done: false)
                    return .notRacing
                }
            }
            let entries = try await service.fetchEntries(for: race, now: now)
            let result = view(race, entries, now: now, myStepsRead: tally != nil)
            try Task.checkCancellation()
            await record(result, info: info, myStepsRead: tally != nil, now: now)
            return tally == nil ? .stepsUnreadable(result) : .synced(result)
        } catch {
            // Offline, or CloudKit or Health failed: keep what was seen last.
            if joined, let info = memory.record(name)?.info {
                memory.update(name, info: info) { $0.lastAttempt = now }
            }
            return .failed
        }
    }

    private func view(_ race: Race, _ entries: [RaceEntry], now: Date, myStepsRead: Bool = true) -> RaceSyncView {
        let view = RaceSyncView(race: race, entries: entries,
                                standings: RaceStandings.compute(race: race, entries: entries, now: now,
                                                                 isMine: service.isMine))
        onRaceView?(race.recordName, view, myStepsRead, now)
        return view
    }

    /// Compares with the last standings, pings, stores the new ones, and
    /// lets the race go once its result is final.
    ///
    /// `myStepsRead` false (Health unreadable, nothing uploaded): my row in
    /// the cloud is stale and my real total is usually higher, so places
    /// mean nothing. The previous places and my key are kept, which leaves
    /// no passer to find (never "passed", and the 3-hour limit is not
    /// started), so a real pass pings at the next sync that reads my steps. Phase, finishers and the final
    /// state are stored and their pings still fire.
    private func record(_ result: RaceSyncView, info: RaceSyncInfo, myStepsRead: Bool, now: Date) async {
        let name = result.race.recordName
        let stored = memory.record(name)
        var current = RaceSnapshot(result.standings)
        if !myStepsRead && !current.isFinal {
            current.places = stored?.snapshot?.places ?? [:]
            current.myKey = stored?.snapshot?.myKey
        }
        let pings = RacePingDecision.decide(previous: stored?.snapshot, current: current, now: now,
                                            settings: settings.pingSettings(raceRecordName: name),
                                            lastPassedPing: stored?.lastPassedPing)
        let names = Dictionary(result.entries.map { entry in
            (RaceSnapshot.key(of: entry), displayName(entry))
        }, uniquingKeysWith: { first, _ in first })
        for ping in pings {
            let message = RacePingCopy.message(for: ping, info: info, names: names)
            await notifications.schedule(.race(ping.notice, name), title: message.title, body: message.body,
                                         trigger: nil, userInfo: [RaceNotifications.raceRecordNameKey: name])
        }
        let passed = pings.contains { $0.notice == .passed }
        memory.update(name, info: info) { record in
            record.snapshot = current
            if passed { record.lastPassedPing = now }
        }
        if current.isFinal {
            finish(name, done: true)
        } else {
            await scheduleReminders(name, info: info, iFinished: current.iFinished || current.phase == .ended,
                                    now: now)
        }
    }

    /// A hidden racer is never named, not even by a private label; else the
    /// private label, else the generated name.
    private func displayName(_ entry: RaceEntry) -> String {
        if entry.isHidden { return RaceWordingShared.hiddenRacer }
        if let account = entry.account, let label = labelFor(account), !label.isEmpty { return label }
        return entry.displayName
    }

    // MARK: Scheduled pings

    /// The start ping (while the start is ahead) and "ending soon" (while I
    /// have not finished and its moment is ahead). Removed when the race is
    /// muted or "Race updates" is off.
    private func scheduleReminders(_ name: String, info: RaceSyncInfo, iFinished: Bool, now: Date) async {
        let allowed = settings.pingSettings(raceRecordName: name).allowsPings
        let userInfo = [RaceNotifications.raceRecordNameKey: name]
        if allowed, info.startDate > now {
            let message = RacePingCopy.start(info)
            await notifications.schedule(.race(.start, name), title: message.title, body: message.body,
                                         trigger: Self.trigger(at: info.startDate, now: now), userInfo: userInfo)
        } else {
            notifications.cancel(.race(.start, name))
        }
        let endingSoon = RaceNotifications.endingSoonDate(start: info.startDate, deadline: info.endDate)
        if allowed, !iFinished, endingSoon > now {
            let message = RacePingCopy.endingSoon(info)
            await notifications.schedule(.race(.endingSoon, name), title: message.title, body: message.body,
                                         trigger: Self.trigger(at: endingSoon, now: now), userInfo: userInfo)
        } else {
            notifications.cancel(.race(.endingSoon, name))
        }
    }

    /// A time interval, not calendar components: the instant stays right if
    /// the phone changes time zone.
    static func trigger(at date: Date, now: Date) -> UNTimeIntervalNotificationTrigger {
        UNTimeIntervalNotificationTrigger(timeInterval: max(1, date.timeIntervalSince(now)), repeats: false)
    }

    private func cancelScheduled(_ name: String) {
        for notice in RaceNotice.allCases { notifications.cancel(.race(notice, name)) }
    }

    // MARK: Join, leave, mute, switch

    // R3-WIRE: slice 2's create and join screens call this after a successful
    // `createRace` / `join` (the next sync would also schedule them).
    /// After creating or joining: remembers the race and schedules its start
    /// and "ending soon" pings. Never asks for notification permission:
    /// pings go out by whatever delivery the app has (quiet delivery from
    /// the first launch counts); the full prompt stays with Settings.
    func didJoin(_ race: Race, now: Date? = nil) async {
        let now = now ?? clock()
        let info = RaceSyncInfo(race)
        memory.update(race.recordName, info: info) { _ in }
        var done = memory.done
        done.remove(race.recordName)
        memory.done = done
        await scheduleReminders(race.recordName, info: info, iFinished: false, now: now)
    }

    // R3-WIRE: slice 2's leave and cancel actions call this (the next sync
    // also notices the race is no longer joined and does the same).
    /// After leaving or cancelling: its scheduled pings, standings and mute go.
    func didLeave(raceRecordName name: String) {
        finish(name, done: false)
    }

    func isMuted(raceRecordName name: String) -> Bool { settings.isMuted(raceRecordName: name) }

    // R3-WIRE: slice 2's track screen shows a mute control bound to this.
    /// The track screen's per-race mute. Muting removes the race's scheduled
    /// pings; unmuting schedules them again from what the phone remembers.
    func setMuted(_ muted: Bool, raceRecordName name: String, now: Date? = nil) async {
        settings.setMuted(muted, raceRecordName: name)
        if muted {
            cancelScheduled(name)
        } else if let record = memory.record(name) {
            await scheduleReminders(name, info: record.info, iFinished: record.snapshot?.iFinished ?? false,
                                    now: now ?? clock())
        }
    }

    /// Settings' "Race updates" switch changed: off removes every race's
    /// scheduled pings; on schedules the unmuted ones again.
    func raceUpdatesChanged(isOn: Bool, now: Date? = nil) async {
        let names = Set(memory.records.keys).union(service.joinedRaceNames)
        if !isOn {
            names.forEach(cancelScheduled)
            return
        }
        let now = now ?? clock()
        for (name, record) in memory.records where !memory.done.contains(name) {
            await scheduleReminders(name, info: record.info, iFinished: record.snapshot?.iFinished ?? false,
                                    now: now)
        }
    }

    // R3-WIRE: slice 2's data deletion calls this.
    /// Community data deletion: every race's pings, standings and mutes.
    func forgetAll() {
        Set(memory.records.keys).union(service.joinedRaceNames).forEach(cancelScheduled)
        memory.removeAll()
        settings.clearMutes()
        onForgetAll?()
    }

    /// The race is over for this phone (final, vanished, left): scheduled
    /// pings, standings and mute go. `done` keeps a joined race from being
    /// synced again, which is what makes "result final" ping once.
    private func finish(_ name: String, done: Bool) {
        onRaceView?(name, nil, true, clock())
        cancelScheduled(name)
        memory.forget(name)
        settings.setMuted(false, raceRecordName: name)
        if done {
            var all = memory.done
            all.insert(name)
            memory.done = all
        }
    }

    /// A race left on this phone, another phone or by data deletion is no
    /// longer joined: let it go. The done list keeps only joined races.
    private func forgetRacesNoLongerJoined(joined: Set<String>) {
        for name in memory.records.keys where !joined.contains(name) {
            finish(name, done: false)
        }
        let done = memory.done
        if !done.isSubset(of: joined) { memory.done = done.intersection(joined) }
    }
}

// MARK: - Time limit

/// Runs work with a wall-clock limit, for background wakes that must call
/// their completion in time. On the limit the work is cancelled (it stops
/// between races) and the caller goes on without waiting for it.
enum RaceTimeLimit {
    /// True when `work` finished within `seconds`.
    static func run(seconds: TimeInterval, _ work: @escaping @MainActor () async -> Void) async -> Bool {
        let gate = RaceOnceGate()
        let worker = Task { @MainActor in
            await work()
            gate.open(true)
        }
        let timer = Task { @MainActor in
            try? await Task.sleep(for: .seconds(seconds))
            if !Task.isCancelled { gate.open(false) }
        }
        let finished = await withTaskCancellationHandler {
            await gate.wait()
        } onCancel: {
            Task { @MainActor in gate.open(false) }
        }
        timer.cancel()
        if !finished { worker.cancel() }
        return finished
    }
}

/// Resolves once, with the first value it is given.
@MainActor
private final class RaceOnceGate {
    private var value: Bool?
    private var waiter: CheckedContinuation<Bool, Never>?

    func open(_ result: Bool) {
        guard value == nil else { return }
        value = result
        waiter?.resume(returning: result)
        waiter = nil
    }

    func wait() async -> Bool {
        if let value { return value }
        return await withCheckedContinuation { waiter = $0 }
    }
}
