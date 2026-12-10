import Testing
import CloudKit
import Foundation
@testable import PoCSquat

/// Races R2: the screens' view models through the real `RaceService` on the
/// in-memory store and a fixed step source: create, join and its refusals, a
/// failed refresh that keeps the standings, leave and cancel.
@MainActor
struct RaceModelsTests {

    private let now = Date(timeIntervalSince1970: 2_000_000_000)
    private let hour: TimeInterval = 3_600

    private final class NoSuspensions: CommunitySuspensionStore {
        var list: [Suspension] = []
        func suspensions() async throws -> [Suspension] { list }
    }

    private struct Steps: RaceStepSource {
        var count = 0
        func stepBuckets(from start: Date, to end: Date) async throws -> [StepBucket] {
            count > 0 ? [StepBucket(start: start, end: start.addingTimeInterval(60), count: Double(count))] : []
        }
    }

    /// Records what the screens asked of the environment's closures.
    private final class Calls {
        var markedDeleted: [String] = []
        var healthAsks = 0
    }

    private struct Harness {
        let env: RaceEnvironment
        let service: RaceService
        let store: InMemoryRaceRecordStore
        let calls: Calls
    }

    private static func freshDefaults() -> UserDefaults {
        let name = "RaceModelsTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name) ?? .standard
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    private func harness(account: String = "_me", suspended: [String] = [], steps: Int = 0,
                         store: InMemoryRaceRecordStore? = nil, stepSource: RaceStepSource? = nil,
                         recordStore: RaceRecordStore? = nil) -> Harness {
        let defaults = Self.freshDefaults()
        let moderation = CommunityModerationStore(defaults: defaults, myAccount: { account },
                                                  notifications: NotificationCenter(), now: { self.now })
        let suspensions = NoSuspensions()
        suspensions.list = suspended.map { Suspension(account: $0, until: nil) }
        let terms = Self.freshDefaults()
        terms.set(CommunityTerms.version, forKey: CommunityTerms.acceptedVersionKey)
        let suspensionService = SuspensionService(store: suspensions, moderation: moderation, now: { self.now },
                                                  refreshAccount: {}, termsDefaults: terms)
        let store = store ?? InMemoryRaceRecordStore(account: account)
        let service = RaceService(store: recordStore ?? store, suspensions: suspensionService, moderation: moderation,
                                  claimName: { "BraveOtter42" }, defaults: defaults)
        let calls = Calls()
        let env = RaceEnvironment(
            service: service,
            steps: stepSource ?? Steps(count: steps),
            labels: RaceLabelStore(defaults: defaults),
            isMyRace: { moderation.isMine($0.author) },
            myName: { "BraveOtter42" },
            markDeleted: { calls.markedDeleted.append($0.recordName) },
            requestDeletion: { _, _ in .sent },
            askHealthAccess: { calls.healthAsks += 1 },
            now: { self.now },
            calendar: .current)
        return Harness(env: env, service: service, store: store, calls: calls)
    }

    /// A race someone else made, with `racers` others in it.
    private func othersRace(in store: InMemoryRaceRecordStore, startIn: TimeInterval = 2 * 3_600,
                            racers: Int = 1) throws -> Race {
        let start = now.addingTimeInterval(startIn)
        let record = Race.newRecord(title: "Their race", emoji: "🏁", targetSteps: 20_000, startDate: start,
                                    endDate: start.addingTimeInterval(3 * 86_400), authorName: "CalmHeron31")
        store.insert(record, creator: "_them", createdAt: now.addingTimeInterval(-2 * 86_400))
        let race = try #require(Race(record: record, creator: CKRecord.ID(recordName: "_them")))
        for index in 0..<racers {
            let entry = RaceEntry.newRecord(raceRecordName: race.recordName, displayName: "Racer\(index)",
                                            emoji: "🐕", now: now.addingTimeInterval(-86_400))
            entry["steps"] = 1_000 * (index + 1)
            store.insert(entry, creator: "_racer\(index)",
                         createdAt: now.addingTimeInterval(-86_400 + Double(index)))
        }
        return race
    }

    // MARK: Create

    @Test func createMakesARaceThatOpensJoined() async throws {
        let h = harness()
        let model = RaceCreateModel(env: h.env)
        model.preset = .weekendRace
        model.title = "Office race"
        model.startDate = now.addingTimeInterval(2 * hour)
        let race = try #require(await model.create())
        #expect(model.failure == nil)
        #expect(race.title == "Office race")
        #expect(h.calls.healthAsks == 1)

        let track = RaceTrackModel(recordName: race.recordName, env: h.env, race: race)
        await track.load()
        #expect(track.state == .racing)
        #expect(track.isCreator && track.joiningOpen)
        #expect(track.rows.map(\.isMine) == [true])
    }

    @Test func createSaysTheCoresProblemAndMakesNothing() async {
        let h = harness()
        let model = RaceCreateModel(env: h.env)
        model.startDate = now.addingTimeInterval(60)
        #expect(await model.create() == nil)
        #expect(model.failure == RaceProblem.startTooSoon.errorDescription)
        #expect(h.store.recordNames.isEmpty)
        #expect(h.calls.healthAsks == 0)
    }

    @Test func createFailureReadsPlainly() async {
        let h = harness()
        h.store.failure = CKError(.serverRejectedRequest)
        let model = RaceCreateModel(env: h.env)
        model.startDate = now.addingTimeInterval(2 * hour)
        #expect(await model.create() == nil)
        #expect(model.failure == "Races aren't available yet. Try again later.")
    }

    @Test func customPresetTitleAndDefaultStart() throws {
        let h = harness()
        let model = RaceCreateModel(env: h.env)
        model.preset = .custom
        #expect(model.title == "Step race")
        model.preset = .dayDash
        #expect(model.title == RacePreset.dayDash.name)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "UTC"))
        let start = RaceCreateModel.defaultStart(now: now, calendar: calendar)
        #expect(calendar.component(.hour, from: start) == 8 && calendar.component(.minute, from: start) == 0)
        #expect(calendar.dateComponents([.day], from: calendar.startOfDay(for: now),
                                        to: calendar.startOfDay(for: start)).day == 1)
    }

    // MARK: Join

    @Test func joinFromALinkPutsMeInTheStandings() async throws {
        let h = harness()
        let race = try othersRace(in: h.store, racers: 2)
        let model = RaceTrackModel(recordName: race.recordName, env: h.env)
        await model.load()
        #expect(model.state == .joining)
        #expect(model.joinRefusal == nil)
        #expect(await model.join(emoji: "🦊"))
        #expect(model.state == .racing)
        #expect(h.service.joinedRaceNames == [race.recordName])
        #expect(model.rows.count == 3)
        #expect(model.rows.first(where: \.isMine)?.emoji == "🦊")
    }

    @Test func aMissingRaceSaysSo() async {
        let h = harness()
        let model = RaceTrackModel(recordName: "nope", env: h.env)
        await model.load()
        #expect(model.state == .missing)
    }

    @Test func aFullRaceRefuses() async throws {
        let h = harness()
        let race = try othersRace(in: h.store, racers: RaceRules.maxRacers)
        let model = RaceTrackModel(recordName: race.recordName, env: h.env)
        await model.load()
        #expect(model.state == .joining)
        #expect(model.joinRefusal == .full)
        #expect(!model.joiningOpen)
    }

    @Test func aRacePastHalfwayRefuses() async throws {
        let h = harness()
        let race = try othersRace(in: h.store, startIn: -2 * 86_400)
        let model = RaceTrackModel(recordName: race.recordName, env: h.env)
        await model.load()
        #expect(model.joinRefusal == .pastHalfway)
        #expect(!(await model.join(emoji: "🦊")))
        #expect(model.actionMessage == RaceJoinRefusal.pastHalfway.errorDescription)
        #expect(model.state == .joining)
    }

    @Test func aSuspendedAccountCantJoin() async throws {
        let h = harness(suspended: ["_me"])
        let race = try othersRace(in: h.store)
        let model = RaceTrackModel(recordName: race.recordName, env: h.env)
        await model.load()
        #expect(!(await model.join(emoji: "🦊")))
        #expect(model.actionMessage != nil && model.actionMessage != RaceWording.fallback)
        #expect(model.state == .joining)
        #expect(h.service.joinedRaceNames.isEmpty)
    }

    @Test func alreadyInOnAnotherPhoneOpensTheRace() async throws {
        let store = InMemoryRaceRecordStore(account: "_me")
        let race = try othersRace(in: store)
        // An entry this account made before a reinstall: this phone forgot it.
        store.insert(RaceEntry.newRecord(raceRecordName: race.recordName, displayName: "BraveOtter42",
                                         emoji: "🦊", now: now), creator: "_me", createdAt: now)
        let h = harness(store: store)
        let model = RaceTrackModel(recordName: race.recordName, env: h.env)
        await model.load()
        #expect(model.state == .racing)
        #expect(model.joinRefusal == nil)
    }

    // MARK: Refresh

    @Test func refreshUploadsMyStepsOnceStarted() async throws {
        let h = harness(steps: 4_321)
        let race = try othersRace(in: h.store, startIn: -hour)
        let model = RaceTrackModel(recordName: race.recordName, env: h.env)
        await model.load()
        #expect(await model.join(emoji: "🦊"))
        #expect(model.rows.first(where: \.isMine)?.steps == 4_321)
    }

    @Test func aFailedRefreshKeepsTheLastStandings() async throws {
        let h = harness(steps: 500)
        let race = try othersRace(in: h.store, startIn: -hour, racers: 2)
        let model = RaceTrackModel(recordName: race.recordName, env: h.env)
        await model.load()
        #expect(await model.join(emoji: "🦊"))
        let before = model.rows
        #expect(before.count == 3)

        h.store.failure = CKError(.networkUnavailable)
        await model.refresh()
        #expect(model.rows == before)
        #expect(model.state == .racing)
        #expect(model.failure != nil)
        #expect(!model.isBusy)

        h.store.failure = nil
        await model.refresh()
        #expect(model.failure == nil)
    }

    @Test func listKeepsItsRacesWhenALoadFails() async throws {
        let h = harness()
        let create = RaceCreateModel(env: h.env)
        create.startDate = now.addingTimeInterval(2 * hour)
        _ = try #require(await create.create())
        let list = RacesListModel(env: h.env)
        await list.load()
        #expect(list.upcoming.count == 1)
        h.store.failure = CKError(.networkUnavailable)
        await list.load()
        #expect(list.upcoming.count == 1)
        #expect(list.failure != nil)
        #expect(!list.isLoading)
    }

    // MARK: Leave and cancel

    @Test func leavingBeforeTheStartRemovesMyEntry() async throws {
        let h = harness()
        let race = try othersRace(in: h.store)
        let model = RaceTrackModel(recordName: race.recordName, env: h.env)
        await model.load()
        #expect(await model.join(emoji: "🦊"))
        let count = h.store.recordNames.count
        #expect(await model.leave())
        #expect(h.store.recordNames.count == count - 1)
        #expect(h.service.joinedRaceNames.isEmpty)
    }

    @Test func cancellingBeforeTheStartDeletesTheRaceAndMyEntry() async throws {
        let h = harness()
        let create = RaceCreateModel(env: h.env)
        create.startDate = now.addingTimeInterval(2 * hour)
        let race = try #require(await create.create())
        let model = RaceTrackModel(recordName: race.recordName, env: h.env, race: race)
        await model.load()
        #expect(model.deletionPlan == .cancel)
        #expect(await model.deleteRace() == .deleted)
        #expect(h.store.recordNames.isEmpty)
        #expect(h.calls.markedDeleted == [race.recordName])
        #expect(h.service.joinedRaceNames.isEmpty)
    }

    @Test func afterTheStartWithOthersInTheCreatorAsks() async throws {
        let store = InMemoryRaceRecordStore(account: "_me")
        let h = harness(store: store)
        let create = RaceCreateModel(env: h.env)
        create.startDate = now.addingTimeInterval(2 * hour)
        let race = try #require(await create.create())
        store.insert(RaceEntry.newRecord(raceRecordName: race.recordName, displayName: "Racer0", emoji: "🐕",
                                         now: now), creator: "_racer0", createdAt: now)
        let later = RaceEnvironment(service: h.env.service, steps: h.env.steps, labels: h.env.labels,
                                    isMyRace: h.env.isMyRace, myName: h.env.myName,
                                    markDeleted: h.env.markDeleted,
                                    requestDeletion: h.env.requestDeletion,
                                    askHealthAccess: h.env.askHealthAccess,
                                    now: { self.now.addingTimeInterval(3 * self.hour) })
        let model = RaceTrackModel(recordName: race.recordName, env: later, race: race)
        await model.load()
        #expect(model.deletionPlan == .request(others: 1))
    }

    @Test func deletingAfterSomeoneJoinedSinceTheLastLookOffersTheRequest() async throws {
        let store = InMemoryRaceRecordStore(account: "_me")
        let h = harness(store: store)
        let create = RaceCreateModel(env: h.env)
        create.startDate = now.addingTimeInterval(2 * hour)
        let race = try #require(await create.create())
        var later = h.env
        later.now = { self.now.addingTimeInterval(3 * self.hour) }
        let model = RaceTrackModel(recordName: race.recordName, env: later, race: race)
        await model.load()
        #expect(model.deletionPlan == .delete)
        // Someone joins after this screen looked.
        store.insert(RaceEntry.newRecord(raceRecordName: race.recordName, displayName: "Racer0", emoji: "🐕",
                                         now: now), creator: "_racer0", createdAt: now)
        #expect(await model.deleteRace() == .askInstead(others: 1))
        #expect(store.recordNames.contains(race.recordName))
        #expect(h.calls.markedDeleted.isEmpty)
        #expect(model.deletionPlan == .request(others: 1), "the screen now offers the request")
        #expect(model.actionMessage == nil)
    }

    // MARK: Links, overlaps, cancellation (critic run 1)

    @Test func aLinkOpensItsRaceOnceNotOnEveryAppearance() async throws {
        let h = harness()
        let race = try othersRace(in: h.store)
        let list = RacesListModel(env: h.env)
        guard case .open(let opened)? = await list.openLink(race.recordName) else {
            Issue.record("the link should open its race")
            return
        }
        #expect(opened.recordName == race.recordName)
        // Popping back from the race (or Leave / Cancel) runs `.task` again.
        #expect(await list.openLink(race.recordName) == nil)
    }

    @Test func aLinkThatFailedToLoadIsTriedAgainOnlyByPullToRefresh() async throws {
        let h = harness()
        let race = try othersRace(in: h.store)
        let list = RacesListModel(env: h.env)
        h.store.failure = CKError(.networkUnavailable)
        guard case .notice? = await list.openLink(race.recordName) else {
            Issue.record("a failed fetch says so")
            return
        }
        #expect(list.linkState == .failed)
        h.store.failure = nil
        // Back from another race: the screen reappears, the link stays put.
        #expect(await list.openLink(race.recordName) == nil)
        guard case .open? = await list.openLink(race.recordName, retry: true) else {
            Issue.record("pull to refresh opens it")
            return
        }
        #expect(await list.openLink(race.recordName, retry: true) == nil, "opened once only")
        #expect(await list.openLink(race.recordName) == nil)
    }

    @Test func aLinkToARaceThatIsGoneSaysSoOnce() async {
        let h = harness()
        let list = RacesListModel(env: h.env)
        guard case .notice(let text)? = await list.openLink("no-such-race") else {
            Issue.record("a missing race says so")
            return
        }
        #expect(text == RaceWording.missing)
        #expect(await list.openLink("no-such-race") == nil)
    }

    @Test func aCancelledListLoadIsNotAFailureAndKeepsTheRaces() async throws {
        let h = harness()
        let create = RaceCreateModel(env: h.env)
        create.startDate = now.addingTimeInterval(2 * hour)
        _ = try #require(await create.create())
        let list = RacesListModel(env: h.env)
        await list.load()
        #expect(list.upcoming.count == 1)
        let cancelled = Task { @MainActor in await list.load() }
        cancelled.cancel()
        await cancelled.value
        #expect(list.failure == nil)
        #expect(list.upcoming.count == 1)
        #expect(!list.isLoading)
    }

    @Test func joiningOpenFollowsTheJoinWindow() async throws {
        let h = harness()
        let open = try othersRace(in: h.store, racers: 2)
        let model = RaceTrackModel(recordName: open.recordName, env: h.env)
        await model.load()
        #expect(model.joiningOpen)
        let full = try othersRace(in: h.store, racers: RaceRules.maxRacers)
        let fullModel = RaceTrackModel(recordName: full.recordName, env: h.env)
        await fullModel.load()
        #expect(!fullModel.joiningOpen)
        // Exactly at halfway the window is closed (`RaceJoinWindow`: now >= halfway).
        let started = try othersRace(in: h.store, startIn: -1.5 * 86_400)
        let late = RaceTrackModel(recordName: started.recordName, env: h.env)
        await late.load()
        #expect(!late.joiningOpen)
    }

    /// Holds every step read until released, and says when one is waiting.
    private final class GatedSteps: RaceStepSource {
        var reads = 0
        var gated = true
        private var waiting: [CheckedContinuation<Void, Never>] = []
        private var heldWaiters: [CheckedContinuation<Void, Never>] = []
        func stepBuckets(from start: Date, to end: Date) async throws -> [StepBucket] {
            reads += 1
            if gated {
                await withCheckedContinuation { c in
                    waiting.append(c)
                    let arrived = heldWaiters
                    heldWaiters = []
                    arrived.forEach { $0.resume() }
                }
            }
            return [StepBucket(start: start, end: start.addingTimeInterval(60), count: 900)]
        }
        func release() { waiting.forEach { $0.resume() }; waiting = [] }
        func held() async {
            if !waiting.isEmpty { return }
            await withCheckedContinuation { heldWaiters.append($0) }
        }
    }

    @Test("Two refreshes of one race at once read and save once", .timeLimit(.minutes(5)))
    func overlappingRefreshesJoin() async throws {
        let gate = GatedSteps()
        let h = harness(stepSource: gate)
        let race = try othersRace(in: h.store, startIn: -hour)
        gate.gated = false
        let model = RaceTrackModel(recordName: race.recordName, env: h.env)
        await model.load()
        #expect(await model.join(emoji: "🦊"))
        var saves = 0
        h.store.saveFailure = { _ in saves += 1; return nil }
        gate.reads = 0
        gate.gated = true

        let first = Task { @MainActor in try await RaceSync.refresh(race, env: h.env) }
        await gate.held()
        // The second caller reaches the join without suspending once it
        // starts (all on the main actor); see ContributionStatusTests.
        var started: CheckedContinuation<Void, Never>?
        let second = Task { @MainActor in
            started?.resume()
            return try await RaceSync.refresh(race, env: h.env)
        }
        await withCheckedContinuation { started = $0 }
        // Ungated: a second read (refreshes not joined) answers at once, so
        // the counts fail the test instead of a read waiting for ever.
        gate.gated = false
        gate.release()
        _ = try await first.value
        _ = try await second.value
        #expect(gate.reads == 1)
        #expect(saves == 1)
    }

    /// Holds the first entries read after `armed` (returning what it read
    /// before the hold), and says when one is waiting.
    private final class GatedEntries: RaceRecordStore {
        let inner: InMemoryRaceRecordStore
        var armed = false
        private var waiting: CheckedContinuation<Void, Never>?
        private var heldWaiter: CheckedContinuation<Void, Never>?
        init(_ inner: InMemoryRaceRecordStore) { self.inner = inner }
        func entries(raceRecordName: String) async throws -> [RaceStoredRecord] {
            let read = try await inner.entries(raceRecordName: raceRecordName)
            if armed {
                armed = false
                await withCheckedContinuation { c in
                    waiting = c
                    heldWaiter?.resume()
                    heldWaiter = nil
                }
            }
            return read
        }
        func held() async {
            if waiting != nil { return }
            await withCheckedContinuation { heldWaiter = $0 }
        }
        func release() { waiting?.resume(); waiting = nil }
        func save(_ record: CKRecord) async throws -> RaceStoredRecord { try await inner.save(record) }
        func fetch(recordName: String) async throws -> RaceStoredRecord? {
            try await inner.fetch(recordName: recordName)
        }
        func myEntries() async throws -> [RaceStoredRecord] { try await inner.myEntries() }
        func delete(recordName: String) async throws { try await inner.delete(recordName: recordName) }
    }

    @Test("After a join, the joiner's refresh is never one that started before it", .timeLimit(.minutes(5)))
    func aFreshRefreshWaitsForTheRunningOne() async throws {
        let inner = InMemoryRaceRecordStore(account: "_me")
        let gate = GatedEntries(inner)
        let h = harness(store: inner, recordStore: gate)
        let race = try othersRace(in: inner, startIn: -hour)
        gate.armed = true
        let before = Task { @MainActor in try await RaceSync.refresh(race, env: h.env) }
        await gate.held()
        _ = try await h.service.join(race, emoji: "🦊", now: now)
        // The joiner's refresh reaches RaceSync without suspending once it
        // starts (all on the main actor), so it meets the running refresh.
        var started: CheckedContinuation<Void, Never>?
        let mine = Task { @MainActor in
            started?.resume()
            return try await RaceSync.refresh(race, env: h.env, fresh: true)
        }
        await withCheckedContinuation { started = $0 }
        gate.release()
        let early = try await before.value
        #expect(!early.entries.contains(where: h.service.isMine), "read before the join")
        let after = try await mine.value
        #expect(after.entries.contains(where: h.service.isMine))
    }

    /// Deadlines for `RaceEnvironment.sleep` that pass only when the test
    /// says so. They are told apart by kind and, for shared refreshes, by
    /// number (0 for the first to start), never by when a sleeper task
    /// happened to run relative to the test.
    private final class ManualDeadlines {
        private var waiting: [(kind: RaceDeadlineKind, number: Int, cont: CheckedContinuation<Void, Never>)] = []
        private var callsPassed = false
        private var sharedStarted = 0
        private var sharedWaiter: (count: Int, cont: CheckedContinuation<Void, Never>)?
        func sleep(_ kind: RaceDeadlineKind, _ duration: Duration) async throws {
            try Task.checkCancellation()   // its race was decided before it ran
            if kind == .call, callsPassed { return }   // started after its time had gone by
            await withCheckedContinuation { c in
                var number = 0
                if kind == .sharedRefresh {
                    number = sharedStarted
                    sharedStarted += 1
                }
                waiting.append((kind, number, c))
                if let w = sharedWaiter, sharedStarted >= w.count {
                    sharedWaiter = nil
                    w.cont.resume()
                }
            }
        }
        /// Returns once `count` shared-refresh deadlines are waiting or done.
        func sharedRefreshesStarted(_ count: Int) async {
            if sharedStarted >= count { return }
            await withCheckedContinuation { sharedWaiter = (count, $0) }
        }
        /// The `number`th shared-refresh deadline passes.
        func passSharedRefresh(_ number: Int) {
            resume { $0.kind == .sharedRefresh && $0.number == number }
        }
        /// Every `.call` deadline passes, those started later included.
        func passCalls() {
            callsPassed = true
            resume { $0.kind == .call }
        }
        /// Every deadline still waiting passes, so no sleeper outlives the test.
        func passAll() { resume { _ in true } }
        private func resume(_ due: ((kind: RaceDeadlineKind, number: Int, cont: CheckedContinuation<Void, Never>)) -> Bool) {
            let now = waiting.filter(due)
            waiting.removeAll(where: due)
            now.forEach { $0.cont.resume() }
        }
    }

    @Test("A fresh refresh that waited for the running one still applies its result", .timeLimit(.minutes(5)))
    func aFreshRefreshIsNotTimedOutByItsWait() async throws {
        let inner = InMemoryRaceRecordStore(account: "_me")
        let gate = GatedEntries(inner)
        let deadlines = ManualDeadlines()
        let h = harness(store: inner, recordStore: gate)
        var env = h.env
        env.sleep = deadlines.sleep
        let race = try othersRace(in: inner, startIn: -hour)
        let model = RaceTrackModel(recordName: race.recordName, env: env, race: race)
        gate.armed = true
        let before = Task { @MainActor [env] in try await RaceSync.refresh(race, env: env) }
        await gate.held()
        // The running refresh's deadline is shared refresh number 0: no
        // other can start until it ends, and it cannot end while held.
        await deadlines.sharedRefreshesStarted(1)
        _ = try await h.service.join(race, emoji: "🦊", now: now)
        var started: CheckedContinuation<Void, Never>?
        let mine = Task { @MainActor in
            started?.resume()
            await model.refresh(fresh: true)
        }
        await withCheckedContinuation { started = $0 }
        // The running refresh ends; the fresh one then runs its own, held too.
        gate.armed = true
        gate.release()
        _ = try await before.value
        await gate.held()
        // Time passes: past the first refresh's deadline and any bound a
        // caller put around the wait (a `.call` deadline, begun before the
        // first ended), inside the fresh refresh's own (number 1).
        deadlines.passSharedRefresh(0)
        deadlines.passCalls()
        gate.release()
        await mine.value
        deadlines.passAll()
        #expect(model.failure == nil, "not timed out")
        #expect(model.rows.contains { $0.isMine }, "the refresh after the join is applied")
    }

    @Test("A hung refresh times out and frees its slot for the next", .timeLimit(.minutes(5)))
    func aHungRefreshDoesNotHoldItsSlot() async throws {
        let gate = GatedSteps()
        let h = harness(stepSource: gate)
        let race = try othersRace(in: h.store, startIn: -hour)
        _ = try await h.service.join(race, emoji: "🦊", now: now)
        var quick = h.env
        quick.deadline = .milliseconds(100)
        var patient = h.env
        patient.deadline = .seconds(60)
        // The step read never answers; the outer bound only stops a hung test.
        await #expect(throws: RaceSyncError.timedOut) {
            try await RaceSync.bounded(patient) { try await RaceSync.refresh(race, env: quick) }
        }
        try #require(!RaceSync.isRefreshing(race, env: h.env), "a timed-out refresh keeps no slot")
        gate.gated = false
        let later = try await RaceSync.refresh(race, env: patient)
        #expect(later.myTally?.steps == 900)
        #expect(later.entries.contains(where: h.service.isMine))
        gate.release()
    }
}
