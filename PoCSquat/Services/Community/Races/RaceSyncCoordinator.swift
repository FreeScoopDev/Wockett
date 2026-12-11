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
    /// Offline or CloudKit failed, or the sync was cancelled (`error` is
    /// then a `CancellationError`). The previous standings are kept.
    case failed(Error)
    /// Another sync of the same race is running.
    case busy
}

struct RaceSyncView {
    let race: Race
    let entries: [RaceEntry]
    let standings: RaceStandings
    /// My own total as read from Health this sync; nil when it wasn't read
    /// (not joined, not started, or Health unreadable).
    var myTally: RaceTally?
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

    static let shared: RaceSyncCoordinator = {
        let coordinator = RaceSyncCoordinator(service: RaceService.shared, steps: HealthKitRaceStepSource(),
                                              notifications: .shared, labels: RaceLabelStore())
        coordinator.pokes = .shared
        return coordinator
    }()

    /// Races per background wake. Each is up to four CloudKit calls, one
    /// more for a started race's pokes (`RacePokeService.receive`), and one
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
    /// Races (slice R5): where a race goes into this phone's history once final.
    let history: RaceHistoryStore
    /// A racer's private label on this phone, by account (`RaceLabelStore`
    /// in the app, the same store the screens write).
    var labelFor: (String) -> String?
    /// Races R6: pokes, received on every sync of a started race this phone
    /// races in (`RacePokeService.receive`). Nil: no pokes.
    var pokes: RacePokeService?
    /// Told of every race view built and every race let go (nil), with
    /// whether my steps were read this sync and `now`: the watch's race (R7).
    var onRaceView: ((String, RaceSyncView?, _ myStepsRead: Bool, Date) -> Void)?
    /// Told when `forgetAll` drops every race (community data deletion).
    var onForgetAll: (() -> Void)?
    private let clock: () -> Date

    /// The sync running for each race, with a token so a finished sync
    /// clears only its own slot. A cancelled one no longer counts as running
    /// (a hung Health read can't hold the race), and from then on it neither
    /// uploads, stores nor pings: every step after an await checks that its
    /// token is still the race's and not cancelled (`isCurrent`).
    private var inFlight: [String: (token: UUID, task: Task<RaceSyncResult, Never>)] = [:]
    /// Callers of `waitForSync`, by the token of the sync they wait on;
    /// resumed when it ends or is cancelled.
    private var waiters: [UUID: [UUID: CheckedContinuation<Void, Never>]] = [:]
    /// For tests: called when a caller starts waiting in `waitForSync`.
    var didStartWaiting: (String) -> Void = { _ in }
    /// Races on screen now (track screen), counted so two screens of one
    /// race don't cancel each other. Any sync of these stays quiet while the
    /// app is active: standings stored, finishes marked, no ping.
    private var lookingAt: [String: Int] = [:]
    /// False once the app leaves the front (the app root sets it from its
    /// scene phase). A screen still "on" in the background is not being
    /// looked at, so its race pings again; back in front it is quiet again
    /// without the screen having to reappear.
    var sceneIsActive = true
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
        self.history = RaceHistoryStore(defaults: defaults)
        self.labelFor = labelFor
        self.clock = clock
    }

    /// Pings name a racer by the private label `labels` holds for them.
    convenience init(service: RaceServicing, steps: RaceStepSource, notifications: NotificationService,
                     defaults: UserDefaults = .standard, labels: RaceLabelStore,
                     clock: @escaping () -> Date = { Date() }) {
        self.init(service: service, steps: steps, notifications: notifications, defaults: defaults,
                  labelFor: { labels.label(for: $0) }, clock: clock)
    }

    // MARK: Looking

    /// The track screen of `name` appeared.
    func beginLooking(raceRecordName name: String) {
        lookingAt[name, default: 0] += 1
    }

    /// The track screen of `name` went away.
    func endLooking(raceRecordName name: String) {
        guard let count = lookingAt[name] else { return }
        lookingAt[name] = count > 1 ? count - 1 : nil
    }

    /// Whether the person is looking at `name` now (on screen, app in front).
    func isLookedAt(raceRecordName name: String) -> Bool {
        sceneIsActive && lookingAt[name] != nil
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
    /// call (through `RaceSync.refresh`) for a foreground refresh, and what
    /// every pass calls. A race being looked at (`beginLooking`) gets no
    /// ping for what changed, whoever asked; its standings are stored and
    /// the start and "ending soon" pings still scheduled.
    func syncRace(named name: String, now: Date? = nil) async -> RaceSyncResult {
        let now = now ?? clock()
        if let running = inFlight[name], !running.task.isCancelled { return .busy }
        let token = UUID()
        let task = Task { @MainActor [self] in
            defer {
                if inFlight[name]?.token == token { inFlight[name] = nil }
                releaseWaiters(token)
            }
            return await syncNow(name, token: token, now: now)
        }
        inFlight[name] = (token, task)
        return await withTaskCancellationHandler {
            await task.value
        } onCancel: {
            task.cancel()
            // Whoever waits on it goes on: a cancelled sync is not running.
            Task { @MainActor [self] in releaseWaiters(token) }
        }
    }

    /// Waits for the sync of `name` running now, if there is one (a screen
    /// that met `.busy` waits, then syncs again). Returns as soon as that
    /// sync ends or is cancelled, or the caller is.
    func waitForSync(named name: String) async {
        guard let running = inFlight[name], !running.task.isCancelled else { return }
        let token = running.token
        let id = UUID()
        didStartWaiting(name)
        await withTaskCancellationHandler {
            await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
                if Task.isCancelled || running.task.isCancelled {
                    cont.resume()
                } else {
                    waiters[token, default: [:]][id] = cont
                }
            }
        } onCancel: {
            Task { @MainActor [self] in waiters[token]?.removeValue(forKey: id)?.resume() }
        }
    }

    private func releaseWaiters(_ token: UUID) {
        let waiting = waiters.removeValue(forKey: token) ?? [:]
        waiting.values.forEach { $0.resume() }
    }

    /// Whether the sync holding `token` is still the race's own and not
    /// cancelled: only then may it upload, store or ping.
    private func isCurrent(_ name: String, _ token: UUID) -> Bool {
        guard let running = inFlight[name] else { return false }
        return running.token == token && !running.task.isCancelled
    }

    private func checkCurrent(_ name: String, _ token: UUID) throws {
        if !isCurrent(name, token) { throw CancellationError() }
    }

    private func syncNow(_ name: String, token: UUID, now: Date) async -> RaceSyncResult {
        let joined = service.joinedRaceNames.contains(name)
        do {
            let fetched = try await service.fetchRace(recordName: name)
            try checkCurrent(name, token)
            guard let race = fetched else {
                if joined { finish(name, done: true) }
                return .vanished
            }
            guard joined else {
                let entries = try await service.fetchEntries(for: race, now: now)
                let result = view(race, entries, now: now)
                tellWatch(result, myStepsRead: true, token: token, now: now)
                return .notJoined(result)
            }
            let info = RaceSyncInfo(race)
            memory.update(name, info: info) { $0.lastAttempt = now }

            if now < race.startDate {
                // A race joined before this version (or on another phone)
                // gets its poke state here, so its first read after the
                // start pings what is there.
                pokes?.didJoin(race, now: now)
                await scheduleReminders(name, info: info, iFinished: false, now: now)
                let entries = try await service.fetchEntries(for: race, now: now)
                let result = view(race, entries, now: now)
                tellWatch(result, myStepsRead: true, token: token, now: now)
                return .upcoming(result)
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
            // A pass past its time limit, or a sync a newer one replaced,
            // must not upload or ping later.
            try checkCurrent(name, token)
            if let tally {
                let updated = try await service.updateMyEntry(in: race, steps: tally.steps,
                                                              finishedAt: tally.finishedAt, syncedAt: now, now: now)
                try checkCurrent(name, token)
                guard updated != nil else {
                    // Left on another phone, or the entry was deleted: the
                    // service has already forgotten the join.
                    finish(name, done: false)
                    return .notRacing
                }
            }
            let entries = try await service.fetchEntries(for: race, now: now)
            var result = view(race, entries, now: now)
            result.myTally = tally
            try checkCurrent(name, token)
            // Before `record`, so a looked-at (quiet) sync still updates the watch.
            tellWatch(result, myStepsRead: tally != nil, token: token, now: now)
            await record(result, info: info, myStepsRead: tally != nil, token: token, now: now)
            if let pokes, isCurrent(name, token) {
                await pokes.receive(result, quiet: isLookedAt(raceRecordName: name),
                                    racePingsAllowed: settings.pingSettings(raceRecordName: name).allowsPings,
                                    labelFor: labelFor, notifications: notifications,
                                    stillCurrent: { [self] in isCurrent(name, token) }, now: now)
            }
            return tally == nil ? .stepsUnreadable(result) : .synced(result)
        } catch {
            // Offline, or CloudKit or Health failed: keep what was seen last.
            // A cancelled or replaced sync writes nothing.
            if joined, isCurrent(name, token), let info = memory.record(name)?.info {
                memory.update(name, info: info) { $0.lastAttempt = now }
            }
            return .failed(error)
        }
    }

    private func view(_ race: Race, _ entries: [RaceEntry], now: Date) -> RaceSyncView {
        RaceSyncView(race: race, entries: entries,
                     standings: RaceStandings.compute(race: race, entries: entries, now: now,
                                                      isMine: service.isMine))
    }

    /// Hands a built view to `onRaceView` (the watch's race, R7), only while
    /// the sync is still the race's own: a cancelled or replaced one tells
    /// the watch nothing. Quiet (looked-at) syncs still tell it.
    private func tellWatch(_ view: RaceSyncView, myStepsRead: Bool, token: UUID, now: Date) {
        let name = view.race.recordName
        guard isCurrent(name, token) else { return }
        onRaceView?(name, view, myStepsRead, now)
    }

    /// Compares with the last standings, stores the new ones, pings, and
    /// lets the race go once its result is final. The decision and the
    /// store happen together, before any await, so a sync running after this
    /// one compares with what this one saw (never a second ping for it).
    /// Once stored, every decided ping goes out even if the sync is
    /// cancelled meanwhile (the stored standings already count them as
    /// told); only the reminders and letting a final race go wait for it
    /// still being the race's sync.
    ///
    /// `myStepsRead` false (Health unreadable, nothing uploaded): my row in
    /// the cloud is stale and my real total is usually higher, so places
    /// mean nothing. The previous places and my key are kept, which leaves
    /// no passer to find (never "passed", and the 3-hour limit is not
    /// started), so a real pass pings at the next sync that reads my steps. Phase, finishers and the final
    /// state are stored and their pings still fire.
    ///
    /// Looked at (`isLookedAt`): stored as usual, but no ping.
    private func record(_ result: RaceSyncView, info: RaceSyncInfo, myStepsRead: Bool, token: UUID,
                        now: Date) async {
        let name = result.race.recordName
        guard isCurrent(name, token) else { return }
        // Races (slice R5): the one place a race goes into this phone's
        // history, once final. Looked-at (quiet) syncs too: history is not a ping.
        history.observe(race: result.race, standings: result.standings, myStepsRead: myStepsRead)
        let quiet = isLookedAt(raceRecordName: name)
        let stored = memory.record(name)
        var current = RaceSnapshot(result.standings)
        if !myStepsRead && !current.isFinal {
            current.places = stored?.snapshot?.places ?? [:]
            current.myKey = stored?.snapshot?.myKey
        }
        let pings = quiet ? [] : RacePingDecision.decide(previous: stored?.snapshot, current: current, now: now,
                                                         settings: settings.pingSettings(raceRecordName: name),
                                                         lastPassedPing: stored?.lastPassedPing)
        let names = Dictionary(result.entries.map { entry in
            (RaceSnapshot.key(of: entry), displayName(entry))
        }, uniquingKeysWith: { first, _ in first })
        let passed = pings.contains { $0.notice == .passed }
        memory.update(name, info: info) { record in
            record.snapshot = current
            if passed { record.lastPassedPing = now }
        }
        for ping in pings {
            let message = RacePingCopy.message(for: ping, info: info, names: names)
            await notifications.schedule(.race(ping.notice, name), title: message.title, body: message.body,
                                         trigger: nil, userInfo: [RaceNotifications.raceRecordNameKey: name])
        }
        // A sync cancelled or replaced while pinging leaves the rest to the
        // race's next sync, which schedules the reminders again (every
        // `record` does) and lets a final race go.
        guard isCurrent(name, token) else { return }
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
        pokes?.didJoin(race, now: now)
        await scheduleReminders(race.recordName, info: info, iFinished: false, now: now)
    }

    /// After leaving or cancelling: its scheduled pings, standings and mute go.
    /// Pokes first: they read the sent pokes `finish` would forget.
    func didLeave(raceRecordName name: String) {
        pokes?.didLeave(raceRecordName: name)
        finish(name, done: false)
    }

    func isMuted(raceRecordName name: String) -> Bool { settings.isMuted(raceRecordName: name) }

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

    /// Community data deletion: every race's pings, standings and mutes.
    func forgetAll() {
        Set(memory.records.keys).union(service.joinedRaceNames).forEach(cancelScheduled)
        memory.removeAll()
        settings.clearMutes()
        onForgetAll?()
    }

    /// The race is over for this phone (final, vanished, left): scheduled
    /// pings, standings, mute and its poke state (with "Mute pokes") go. `done` keeps a joined race from being
    /// synced again, which is what makes "result final" ping once.
    private func finish(_ name: String, done: Bool) {
        onRaceView?(name, nil, true, clock())
        cancelScheduled(name)
        memory.forget(name)
        settings.setMuted(false, raceRecordName: name)
        pokes?.forget(raceRecordName: name)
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
