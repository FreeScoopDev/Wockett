import CloudKit
import Foundation
import Observation

// Races (slice R2): the view models behind the Races screen, the track and
// create. Each takes a `RaceEnvironment`, so tests run every flow on the
// in-memory service and a fake step source. Rules come from the core
// (RaceRules, RaceStandings, RaceJoinWindow); nothing here re-derives one.

// MARK: - Races screen

@MainActor
@Observable
final class RacesListModel {
    struct Item: Identifiable {
        let snapshot: RaceRefreshSnapshot
        var id: String { snapshot.race.recordName }
        var race: Race { snapshot.race }
        var phase: RacePhase { snapshot.standings.phase }
    }

    private(set) var items: [Item] = []
    private(set) var didLoad = false
    private(set) var isLoading = false
    /// A plain line when a refresh failed; the last standings stay.
    private(set) var failure: String?
    /// Races (slice R5): what the race history held after the last load (its
    /// size and newest race), so "Your racing" is read again when a reload
    /// put a race into history. Changes only in `load()`: steady while idle.
    private(set) var historyMark = ""

    @ObservationIgnored let env: RaceEnvironment

    init(env: RaceEnvironment) {
        self.env = env
    }

    /// Newest first in each group.
    var running: [Item] { group(.running) }
    var upcoming: [Item] { group(.upcoming) }
    var finished: [Item] { group(.ended) }

    private func group(_ phase: RacePhase) -> [Item] {
        items.filter { $0.phase == phase }.sorted { $0.race.startDate > $1.race.startDate }
    }

    /// Every joined race: fetched, my steps uploaded, standings refreshed. A
    /// race that is gone (cancelled, removed, hidden) drops out of the list; a
    /// race that fails to refresh keeps its last standings.
    /// `restoreJoins` runs once per launch: it finds this account's races
    /// after a reinstall or on a second phone.
    private static var restored = false

    func load() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        if !Self.restored {
            if (try? await RaceSync.bounded(env) { [env] in try await env.service.restoreJoins() }) != nil {
                Self.restored = true
            }
        }
        var failed: String?
        var fresh: [Item] = []
        for name in env.service.joinedRaceNames.sorted() {
            let old = items.first { $0.id == name }
            do {
                fresh.append(Item(snapshot: try await RaceSync.refresh(named: name, env: env)))
            } catch RaceSyncError.vanished {
                // Gone: it drops out of the list.
            } catch is CancellationError {
                // The screen went away mid-load: nothing failed, and the races
                // shown stay as they are.
                return
            } catch {
                failed = RaceWording.failure(error)
                if let old { fresh.append(old) }
            }
        }
        items = fresh
        failure = failed
        let history = env.history.entries
        historyMark = "\(history.count) \(history.last?.raceRecordName ?? "")"
        didLoad = true
    }

    func remove(_ recordName: String) {
        items.removeAll { $0.id == recordName }
    }

    /// What a race link comes to on this screen.
    enum LinkOutcome {
        case open(Race)
        case notice(String)
    }

    /// Where the race link stands. Once a link was tried it is never tried
    /// again just because this screen reappeared (popping back from any race,
    /// Leave, Cancel): only pull to refresh retries one that failed.
    enum LinkState: Equatable {
        case untried
        case handled
        /// The fetch failed or was cancelled: pull to refresh tries again.
        case failed
    }

    private(set) var linkState: LinkState = .untried

    /// The race a link names: on the screen's first appearance, or with
    /// `retry` (pull to refresh) after a failed try. Nil otherwise.
    func openLink(_ recordName: String, retry: Bool = false) async -> LinkOutcome? {
        guard linkState == .untried || (retry && linkState == .failed) else { return nil }
        linkState = .handled
        do {
            let found = try await RaceSync.bounded(env) { [env] in
                try await env.service.fetchRace(recordName: recordName)
            }
            return found.map(LinkOutcome.open) ?? .notice(RaceWording.missing)
        } catch is CancellationError {
            linkState = .failed
            return nil
        } catch {
            linkState = .failed
            return .notice("Couldn't open that race. \(RaceWording.failure(error))")
        }
    }
}

// MARK: - One race

@MainActor
@Observable
final class RaceTrackModel {
    enum State: Equatable {
        case loading
        /// Missing, hidden or deleted.
        case missing
        /// Not in it yet: the join screen.
        case joining
        case racing
        /// Couldn't load at all (no race to show yet).
        case failed(String)
    }

    let recordName: String
    private(set) var state: State = .loading
    private(set) var race: Race?
    private(set) var snapshot: RaceRefreshSnapshot?
    private(set) var rows: [RaceRacerRow] = []
    /// Races (slice R5): my record with each racer, by row id, read from the
    /// history once per refresh or relabel.
    private(set) var recordLines: [String: String] = [:]
    /// A plain line when the last refresh failed; the last standings stay.
    private(set) var failure: String?
    private(set) var isBusy = false
    /// What a Join, Leave or Cancel came to, for an alert.
    var actionMessage: String?
    /// "Mute updates for this race" is on (no pings for it on this phone).
    private(set) var isMuted = false

    @ObservationIgnored let env: RaceEnvironment
    /// This screen has told the coordinator it is looking (`appeared`).
    @ObservationIgnored private var looking = false

    init(recordName: String, env: RaceEnvironment, race: Race? = nil) {
        self.recordName = recordName
        self.env = env
        self.race = race
        self.isMuted = env.coordinator.isMuted(raceRecordName: recordName)
    }

    var isCreator: Bool { race.map(env.isMyRace) ?? false }
    var isJoined: Bool { env.service.joinedRaceNames.contains(recordName) }
    var standings: RaceStandings? { snapshot?.standings }

    /// What Leave will do, for its confirmation. It warns that the race won't
    /// count only while the result is still provisional: not once the
    /// standings are final (which covers "nobody joined", never recorded) or
    /// the race is in this phone's race history.
    var leaveMessage: String {
        let recorded = race.map { env.history.entry(for: $0.recordName) != nil } ?? false
        return RaceWording.leaveMessage(race: race, now: env.now(),
                                        settled: recorded || standings?.isFinal == true)
    }
    var phase: RacePhase? { snapshot?.standings.phase }

    /// Joining is open (share is offered to every racer while it is).
    var joiningOpen: Bool {
        guard let race else { return false }
        return RaceJoinWindow.refusal(start: race.startDate, deadline: race.endDate,
                                      entryCount: snapshot?.entries.count ?? 0, hasOwnEntry: false,
                                      now: env.now()) == nil
    }

    /// The core's reason this phone can't join now, if any.
    var joinRefusal: RaceJoinRefusal? {
        guard let race else { return nil }
        let entries = snapshot?.entries ?? []
        let refusal = RaceJoinWindow.refusal(start: race.startDate, deadline: race.endDate,
                                             entryCount: entries.count,
                                             hasOwnEntry: entries.contains(where: env.service.isMine), now: env.now())
        // Already in (a reinstall, another phone): the join screen opens the race instead.
        return refusal == .alreadyJoined ? nil : refusal
    }

    /// Whether this account already has an entry in the race (this phone may
    /// not remember it: a reinstall, or a second phone).
    var hasOwnEntry: Bool {
        (snapshot?.entries ?? []).contains { env.service.isMine($0) && !$0.hasLeft }
    }

    var headline: String {
        guard let race, let standings else { return "" }
        return RaceWording.headline(rows: rows, standings: standings, race: race, now: env.now())
    }

    var timeLine: String {
        guard let race, let standings else { return "" }
        return RaceWording.timeLine(race: race, standings: standings, now: env.now())
    }

    var showsHealthHint: Bool {
        guard let race, let phase, isJoined else { return false }
        let total = snapshot?.myTally?.steps ?? rows.first(where: \.isMine)?.steps
        return RaceWording.showsHealthHint(myTotal: total, race: race, phase: phase, now: env.now())
    }

    /// Opens the race: the track when joined, the join screen when not.
    func load() async {
        do {
            let found = try await RaceSync.bounded(env) { [env, recordName] in
                try await env.service.fetchRace(recordName: recordName)
            }
            guard let found else {
                state = .missing
                return
            }
            race = found
        } catch is CancellationError {
            return
        } catch {
            if race == nil {
                state = .failed(RaceWording.failure(error))
                return
            }
            failure = RaceWording.failure(error)
        }
        await refresh()
    }

    /// Reads my steps, uploads them, fetches the others. A failure keeps the
    /// standings already shown and says so in one line. While the screen is
    /// up (`appeared`) no sync of this race pings. `fresh` after a
    /// change of this phone's (`RaceSync.refresh`): never a refresh that
    /// started before it. Not bounded again here: the refresh it waits for
    /// and its own each have the deadline, and one bound around both would
    /// call a fresh refresh that worked "timed out".
    func refresh(fresh: Bool = false) async {
        guard let race else { return }
        do {
            let latest = try await RaceSync.refresh(race, env: env, fresh: fresh)
            apply(latest)
            failure = nil
        } catch RaceSyncError.vanished {
            state = .missing
        } catch {
            // No CancellationError case: leaving the screen cancels only this
            // caller, and the shared refresh it awaits is its own task.
            failure = RaceWording.failure(error)
            if snapshot == nil, state == .loading { state = .failed(failure ?? RaceWording.fallback) }
        }
    }

    private func apply(_ fresh: RaceRefreshSnapshot) {
        snapshot = fresh
        rows = RaceRacerRow.rows(from: fresh.standings, isMine: env.service.isMine, labels: env.labels)
        recordLines = env.raceRecordLines(for: rows)
        state = isJoined || hasOwnEntry ? .racing : .joining
        // A final, left or vanished race loses its mute in the coordinator.
        isMuted = env.coordinator.isMuted(raceRecordName: recordName)
    }

    /// The track screen is on screen: no sync of this race pings (any
    /// caller: the list, a background wake, coming to the front).
    /// SwiftUI can call `onAppear` twice with no `onDisappear` between:
    /// this screen counts as one look, begun once.
    func appeared() {
        guard !looking else { return }
        looking = true
        env.coordinator.beginLooking(raceRecordName: recordName)
    }

    /// The track screen went away: its race pings again. Ends only a look
    /// this screen began.
    func disappeared() {
        guard looking else { return }
        looking = false
        env.coordinator.endLooking(raceRecordName: recordName)
    }

    /// The track screen's "Mute updates for this race" / "Unmute".
    func setMuted(_ muted: Bool) async {
        await env.coordinator.setMuted(muted, raceRecordName: recordName, now: env.now())
        isMuted = env.coordinator.isMuted(raceRecordName: recordName)
    }

    /// After a label changed: the names again, no network.
    func relabel() {
        guard let snapshot else { return }
        apply(snapshot)
    }

    /// Joins with `emoji`. False, with the reason in `actionMessage`, when refused.
    @discardableResult
    func join(emoji: String) async -> Bool {
        guard let race, !isBusy else { return false }
        isBusy = true
        defer { isBusy = false }
        await env.askHealthAccess()
        do {
            _ = try await RaceSync.bounded(env) { [env] in try await env.service.join(race, emoji: emoji, now: env.now()) }
            await env.coordinator.didJoin(race, now: env.now())
            await refresh(fresh: true)
            state = .racing
            return true
        } catch RaceJoinRefusal.alreadyJoined {
            // This account is in already (a reinstall, another phone): open
            // the race, with this phone remembering it so updates resume.
            _ = try? await RaceSync.bounded(env) { [env] in try await env.service.restoreJoins() }
            if isJoined { await env.coordinator.didJoin(race, now: env.now()) }
            await refresh(fresh: true)
            state = .racing
            return true
        } catch {
            actionMessage = RaceWording.failure(error)
            return false
        }
    }

    /// Leaves the race. True once out.
    @discardableResult
    func leave() async -> Bool {
        guard let race, !isBusy else { return false }
        isBusy = true
        defer { isBusy = false }
        do {
            try await RaceSync.bounded(env) { [env] in try await env.service.leave(race, now: env.now()) }
            env.coordinator.didLeave(raceRecordName: race.recordName)
            isMuted = false
            return true
        } catch {
            actionMessage = RaceWording.failure(error)
            return false
        }
    }

    /// The creator's Cancel / Delete, by the core's standings and `RaceDeletion`.
    var deletionPlan: RaceDeletion.Plan? {
        guard let race, isCreator else { return nil }
        return RaceDeletion.plan(race: race, entries: snapshot?.entries ?? [], isMine: env.service.isMine,
                                 now: env.now())
    }

    /// What Cancel / Delete came to.
    enum DeletionOutcome: Equatable {
        case deleted
        /// Others joined after this screen last looked: offer the request
        /// instead (the standings are refreshed so the button says so too).
        case askInstead(others: Int)
        /// Nothing deleted; the reason is in `actionMessage`.
        case failed
    }

    /// Cancels or deletes the race (`RaceServicing.deleteRace`: the race
    /// record, then my entry).
    @discardableResult
    func deleteRace() async -> DeletionOutcome {
        guard let race, isCreator, !isBusy else { return .failed }
        isBusy = true
        defer { isBusy = false }
        do {
            try await RaceSync.bounded(env) { [env] in try await env.service.deleteRace(race, now: env.now()) }
            env.coordinator.didLeave(raceRecordName: race.recordName)
            env.markDeleted(race.id)
            return .deleted
        } catch RaceDeletionRefusal.othersJoined(let others) {
            await refresh(fresh: true)
            return .askInstead(others: others)
        } catch {
            actionMessage = RaceWording.failure(error)
            return .failed
        }
    }

    func requestDeletion(others: Int) async {
        guard let race else { return }
        switch await env.requestDeletion(race, others) {
        case .sent: actionMessage = RaceDeletion.requestSent
        case .alreadySent: actionMessage = RaceDeletion.requestAlreadySent
        case .failed(let text): actionMessage = text
        }
    }

    /// A reported racer, gone from this phone's view at once.
    func hideRacer(_ id: CKRecord.ID) {
        rows.removeAll { $0.id == id.recordName }
    }

    func setLabel(_ text: String, for row: RaceRacerRow) {
        env.labels.setLabel(text, for: row.account)
        relabel()
    }
}

// MARK: - Create

@MainActor
@Observable
final class RaceCreateModel {
    static let raceEmojis = ["🏁", "🏆", "🔥", "⚡️", "🌟", "🎯", "🚀", "🌿", "☀️", "❄️"]
    static let racerEmojis = ["🦊", "🐢", "🐇", "🦄", "🐝", "🐙", "🦖", "🐧", "🦁", "🐼", "🦉", "🐸"]

    var preset: RacePreset = .weekendRace {
        didSet {
            // The title follows the preset until the creator types their own.
            if !titleEdited { title = preset == .custom ? "Step race" : preset.name }
        }
    }
    var title = RacePreset.weekendRace.name {
        didSet { if title != preset.name, title != "Step race" { titleEdited = true } }
    }
    private var titleEdited = false
    var emoji = "🏁"
    var racerEmoji = "🦊"
    var startDate: Date
    var customTarget = 30_000
    var customDays = 5
    private(set) var isSaving = false
    /// The service's reason the last create failed.
    var failure: String?

    @ObservationIgnored let env: RaceEnvironment

    init(env: RaceEnvironment) {
        self.env = env
        self.startDate = Self.defaultStart(now: env.now(), calendar: env.calendar)
    }

    /// Tomorrow at 8:00 local.
    static func defaultStart(now: Date, calendar: Calendar) -> Date {
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) ?? now
        return calendar.date(bySettingHour: 8, minute: 0, second: 0, of: tomorrow) ?? tomorrow
    }

    /// The start picker's bounds, from the core's rules.
    var startRange: ClosedRange<Date> {
        let now = env.now()
        return now.addingTimeInterval(RaceRules.minStartLead)...now.addingTimeInterval(RaceRules.maxStartLead)
    }

    var draft: RaceDraft {
        RaceDraft(title: title, emoji: emoji, preset: preset, startDate: startDate,
                  customTargetSteps: customTarget, customLengthDays: customDays)
    }

    /// The core's reasons, in its order; empty when the race can be made.
    var problems: [RaceProblem] {
        var found = draft.problems(now: env.now())
        if !RaceRules.isSingleEmoji(racerEmoji), !found.contains(.emojiInvalid) { found.append(.emojiInvalid) }
        return found
    }

    /// Makes the race. Nil, with the reason in `failure`, when it fails.
    func create() async -> Race? {
        guard !isSaving else { return nil }
        if let first = problems.first {
            failure = first.errorDescription
            return nil
        }
        isSaving = true
        defer { isSaving = false }
        await env.askHealthAccess()
        do {
            let made = try await RaceSync.bounded(env) { [env, draft, racerEmoji] in
                try await env.service.createRace(draft, racerEmoji: racerEmoji, calendar: env.calendar, now: env.now())
            }
            failure = nil
            await env.coordinator.didJoin(made.race, now: env.now())
            return made.race
        } catch {
            failure = RaceWording.failure(error)
            return nil
        }
    }
}
