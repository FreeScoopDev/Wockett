import Testing
import CloudKit
import Foundation
import UserNotifications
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
        /// Where the coordinator's pings land (quiet delivery, as from first launch).
        let center: FakeNotificationCenter
        let moderation: CommunityModerationStore
        var coordinator: RaceSyncCoordinator { env.coordinator }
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
        let source = stepSource ?? Steps(count: steps)
        let labels = RaceLabelStore(defaults: defaults)
        let center = FakeNotificationCenter(status: .provisional)
        let coordinator = RaceSyncCoordinator(service: service, steps: source,
                                              notifications: NotificationService(center: center, defaults: defaults),
                                              defaults: defaults, labels: labels, clock: { self.now })
        let env = RaceEnvironment(
            service: service,
            steps: source,
            labels: labels,
            coordinator: coordinator,
            isMyRace: { moderation.isMine($0.author) },
            myName: { "BraveOtter42" },
            markDeleted: { calls.markedDeleted.append($0.recordName) },
            requestDeletion: { _, _ in .sent },
            askHealthAccess: { calls.healthAsks += 1 },
            now: { self.now },
            calendar: .current)
        return Harness(env: env, service: service, store: store, calls: calls, center: center,
                       moderation: moderation)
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

    // MARK: Leave message

    /// An ended race of `others` other racers plus me, over for `overFor`.
    private func endedRace(in h: Harness, others: Int, overFor: TimeInterval) throws -> Race {
        let race = try othersRace(in: h.store, startIn: -(3 * 86_400 + overFor), racers: others)
        h.store.insert(RaceEntry.newRecord(raceRecordName: race.recordName, displayName: "BraveOtter42",
                                           emoji: "🦊", now: now.addingTimeInterval(-86_400)),
                       creator: "_me", createdAt: now.addingTimeInterval(-86_400))
        return race
    }

    @Test func leaveWarnsOnlyWhileTheResultIsProvisional() async throws {
        // Over for an hour, the other racer not synced since: provisional.
        let h = harness()
        let provisional = try endedRace(in: h, others: 1, overFor: hour)
        let early = RaceTrackModel(recordName: provisional.recordName, env: h.env)
        await early.load()
        #expect(early.standings?.isFinal == false)
        #expect(early.leaveMessage.contains(RaceWording.leaveBeforeFinal))

        // Nobody else joined: final at once and never recorded, so no "not final yet".
        let alone = try endedRace(in: h, others: 0, overFor: hour)
        let solo = RaceTrackModel(recordName: alone.recordName, env: h.env)
        await solo.load()
        #expect(solo.standings?.isFinal == true)
        #expect(!solo.leaveMessage.contains(RaceWording.leaveBeforeFinal))
        #expect(solo.leaveMessage.contains("from your list on this phone"))

        // Past the day of grace: final.
        let old = try endedRace(in: h, others: 1, overFor: 2 * 86_400)
        let late = RaceTrackModel(recordName: old.recordName, env: h.env)
        await late.load()
        #expect(late.standings?.isFinal == true)
        #expect(!late.leaveMessage.contains(RaceWording.leaveBeforeFinal))
    }

    @Test func leaveDoesNotWarnForARaceAlreadyInTheRecord() async throws {
        let h = harness()
        let race = try endedRace(in: h, others: 1, overFor: 2 * 86_400)
        try await h.service.restoreJoins()
        let model = RaceTrackModel(recordName: race.recordName, env: h.env)
        await model.load()
        #expect(h.env.history.entry(for: race.recordName) != nil)
        // A screen that has no standings yet (not loaded, or offline) goes by the record alone.
        let unloaded = RaceTrackModel(recordName: race.recordName, env: h.env, race: race)
        #expect(unloaded.standings == nil)
        #expect(!unloaded.leaveMessage.contains(RaceWording.leaveBeforeFinal))
        h.env.history.removeAll()
        #expect(unloaded.leaveMessage.contains(RaceWording.leaveBeforeFinal))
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
                                    coordinator: h.env.coordinator, isMyRace: h.env.isMyRace, myName: h.env.myName,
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
        /// Run by the held reader itself as it resumes (once).
        var afterHold: (() -> Void)?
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
                let after = afterHold
                afterHold = nil
                after?()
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

    /// A virtual clock for `RaceEnvironment.sleep`. A shared-refresh
    /// deadline is due at the virtual time it began plus its duration, and
    /// only `advance(to:)` moves the time, so one that begins later is due
    /// later whatever order the sleepers ran in. A `.call` deadline (any
    /// bound a caller puts around a refresh) passes on `passCalls()`, those
    /// started later included, so it is caught whenever its sleeper runs.
    private final class ManualDeadlines {
        private typealias Sleeper = (kind: RaceDeadlineKind, due: Duration, cont: CheckedContinuation<Void, Never>)
        private(set) var now: Duration = .zero
        private var sleeping: [Sleeper] = []
        private var callsPassed = false
        private var sharedStarted = 0
        private var sharedWaiter: (count: Int, cont: CheckedContinuation<Void, Never>)?
        func sleep(_ kind: RaceDeadlineKind, _ duration: Duration) async throws {
            try Task.checkCancellation()   // its race was decided before it ran
            if kind == .call, callsPassed { return }   // started after its time had gone by
            let due = now + duration
            await withCheckedContinuation { c in
                sleeping.append((kind, due, c))
                if kind == .sharedRefresh {
                    sharedStarted += 1
                    if let w = sharedWaiter, sharedStarted >= w.count {
                        sharedWaiter = nil
                        w.cont.resume()
                    }
                }
            }
        }
        /// Returns once `count` shared-refresh deadlines have begun.
        func sharedRefreshesStarted(_ count: Int) async {
            if sharedStarted >= count { return }
            await withCheckedContinuation { sharedWaiter = (count, $0) }
        }
        /// Moves the time to `time`; every shared deadline due by then passes.
        func advance(to time: Duration) {
            now = time
            resume { $0.kind == .sharedRefresh && $0.due <= time }
        }
        /// Every `.call` deadline passes, those started later included.
        func passCalls() {
            callsPassed = true
            resume { $0.kind == .call }
        }
        /// Every deadline still waiting passes, so no sleeper outlives the test.
        func passAll() { resume { _ in true } }
        private func resume(_ due: (Sleeper) -> Bool) {
            let now = sleeping.filter(due)
            sleeping.removeAll(where: due)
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
        env.deadline = .seconds(20)
        let race = try othersRace(in: inner, startIn: -hour)
        let model = RaceTrackModel(recordName: race.recordName, env: env, race: race)
        // t = 0: a refresh starts and is held in its read.
        gate.armed = true
        let before = Task { @MainActor [env] in try await RaceSync.refresh(race, env: env) }
        await gate.held()
        // The running refresh's deadline began at t = 0 (shared number 0: no
        // other can begin until it ends, and it cannot end while held).
        await deadlines.sharedRefreshesStarted(1)
        // t = 5: the join, then the joiner's fresh refresh, which must wait
        // for the running one. A shared bound begun now (around the wait plus
        // the work) is due at 25; a caller's bound around it all is a `.call`.
        deadlines.advance(to: .seconds(5))
        _ = try await h.service.join(race, emoji: "🦊", now: now)
        var started: CheckedContinuation<Void, Never>?
        let mine = Task { @MainActor in
            started?.resume()
            await model.refresh(fresh: true)
        }
        await withCheckedContinuation { started = $0 }
        // t = 15: the running refresh's read comes back. The clock moves in
        // that reader as it resumes, after everything the fresh call set off.
        gate.afterHold = { deadlines.advance(to: .seconds(15)) }
        gate.armed = true
        gate.release()
        _ = try await before.value
        // The fresh refresh's own read, held: its own bound began at 15 or
        // later (it cannot exist before the wait ended), so it is due at 35
        // or later, whichever order the deadlines began in.
        await gate.held()
        #expect(deadlines.now == .seconds(15))
        // t = 30: 15 s into its own work, 25 s since it was asked for.
        deadlines.passCalls()
        deadlines.advance(to: .seconds(30))
        gate.release()
        await mine.value
        deadlines.passAll()
        #expect(model.failure == nil, "not timed out by a bound that included the wait")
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

    // MARK: Wiring (R3): the screens on the one sync path

    private func pings(_ h: Harness, _ notice: RaceNotice, _ name: String) -> [UNNotificationRequest] {
        h.center.added.filter { $0.identifier == NotificationKind.race(notice, name).identifier }
    }

    private func cancelled(_ h: Harness, _ notice: RaceNotice, _ name: String, since mark: Int) -> Bool {
        h.center.removedPending.dropFirst(mark).flatMap { $0 }.contains(NotificationKind.race(notice, name).identifier)
    }

    /// Someone else's entry with a fixed record name, so a later call moves it.
    private func setRacer(_ store: InMemoryRaceRecordStore, _ race: Race, account: String, name: String,
                          steps: Int) {
        let record = CKRecord(recordType: RaceEntry.recordType,
                              recordID: CKRecord.ID(recordName: "entry-\(account)-\(race.recordName)"))
        let made = RaceEntry.newRecord(raceRecordName: race.recordName, displayName: name, emoji: "🐕",
                                       now: now.addingTimeInterval(-86_400))
        for key in made.allKeys() { record[key] = made[key] }
        record["steps"] = steps
        record["syncedAt"] = now
        store.insert(record, creator: account, createdAt: now.addingTimeInterval(-86_400))
    }

    /// Fails reading race records once `failRaces` is set (entries still work).
    private final class RaceReadsFail: RaceRecordStore {
        let inner: InMemoryRaceRecordStore
        var failRaces = false
        init(_ inner: InMemoryRaceRecordStore) { self.inner = inner }
        func entries(raceRecordName: String) async throws -> [RaceStoredRecord] {
            try await inner.entries(raceRecordName: raceRecordName)
        }
        func save(_ record: CKRecord) async throws -> RaceStoredRecord { try await inner.save(record) }
        func fetch(recordName: String) async throws -> RaceStoredRecord? {
            if failRaces { throw CKError(.networkUnavailable) }
            return try await inner.fetch(recordName: recordName)
        }
        func myEntries() async throws -> [RaceStoredRecord] { try await inner.myEntries() }
        func delete(recordName: String) async throws { try await inner.delete(recordName: recordName) }
    }

    @Test func joiningSchedulesTheRacesPingsAndLeavingCancelsThem() async throws {
        let inner = InMemoryRaceRecordStore(account: "_me")
        let reads = RaceReadsFail(inner)
        let h = harness(store: inner, recordStore: reads)
        let race = try othersRace(in: inner, startIn: 2 * hour)
        let model = RaceTrackModel(recordName: race.recordName, env: h.env)
        await model.load()
        #expect(pings(h, .start, race.recordName).isEmpty)
        // The refresh after the join fails, so only the join itself can
        // have scheduled the pings.
        reads.failRaces = true
        #expect(await model.join(emoji: "🦊"))
        #expect(model.failure != nil, "the refresh after the join failed")
        #expect(pings(h, .start, race.recordName).count == 1, "start ping scheduled at once")
        #expect(pings(h, .endingSoon, race.recordName).count == 1)
        reads.failRaces = false
        let mark = h.center.removedPending.count
        #expect(await model.leave())
        #expect(cancelled(h, .start, race.recordName, since: mark))
        #expect(cancelled(h, .endingSoon, race.recordName, since: mark))
        #expect(h.coordinator.memory.record(race.recordName) == nil)
    }

    @Test func creatingSchedulesItsPingsAndCancellingRemovesThem() async throws {
        let h = harness()
        let create = RaceCreateModel(env: h.env)
        create.startDate = now.addingTimeInterval(2 * hour)
        let race = try #require(await create.create())
        #expect(!pings(h, .start, race.recordName).isEmpty)
        let model = RaceTrackModel(recordName: race.recordName, env: h.env, race: race)
        await model.load()
        let mark = h.center.removedPending.count
        #expect(await model.deleteRace() == .deleted)
        #expect(cancelled(h, .start, race.recordName, since: mark))
        #expect(h.coordinator.memory.record(race.recordName) == nil)
    }

    @Test func muteRoundTrip() async throws {
        let h = harness()
        let race = try othersRace(in: h.store, startIn: 2 * hour)
        let model = RaceTrackModel(recordName: race.recordName, env: h.env)
        await model.load()
        #expect(await model.join(emoji: "🦊"))
        #expect(!model.isMuted)
        let mark = h.center.removedPending.count
        await model.setMuted(true)
        #expect(model.isMuted)
        #expect(h.coordinator.isMuted(raceRecordName: race.recordName))
        #expect(cancelled(h, .start, race.recordName, since: mark), "muting removes its scheduled pings")
        // The track screen opened again shows it muted.
        #expect(RaceTrackModel(recordName: race.recordName, env: h.env).isMuted)
        let scheduled = pings(h, .start, race.recordName).count
        await model.setMuted(false)
        #expect(!model.isMuted)
        #expect(!h.coordinator.isMuted(raceRecordName: race.recordName))
        #expect(pings(h, .start, race.recordName).count == scheduled + 1, "unmuting schedules them again")
    }

    @Test func aTrackRefreshStoresTheStandingsInTheCoordinator() async throws {
        let h = harness(steps: 5_000)
        let race = try othersRace(in: h.store, startIn: -hour, racers: 0)
        setRacer(h.store, race, account: "_sam", name: "CalmHeron31", steps: 1_000)
        let model = RaceTrackModel(recordName: race.recordName, env: h.env)
        await model.load()
        // The fresh refresh after the join goes through the coordinator too.
        #expect(await model.join(emoji: "🦊"))
        let stored = try #require(h.coordinator.memory.record(race.recordName)?.snapshot)
        #expect(stored.myKey != nil)
        #expect(stored.places[stored.myKey ?? ""] == 1)
        #expect(model.snapshot?.myTally?.steps == 5_000)
    }

    @Test func noPingForARaceOnScreenWhoeverSyncsItUntilTheScreenGoes() async throws {
        let h = harness(steps: 5_000)
        let race = try othersRace(in: h.store, startIn: -hour, racers: 0)
        setRacer(h.store, race, account: "_sam", name: "CalmHeron31", steps: 1_000)
        let model = RaceTrackModel(recordName: race.recordName, env: h.env)
        model.appeared()
        await model.load()
        #expect(await model.join(emoji: "🦊"))

        // Sam passes me while the race is on screen; the Races list (not the
        // track) syncs it: stored, no ping.
        setRacer(h.store, race, account: "_sam", name: "CalmHeron31", steps: 9_000)
        await RacesListModel(env: h.env).load()
        #expect(pings(h, .passed, race.recordName).isEmpty)
        let stored = try #require(h.coordinator.memory.record(race.recordName)?.snapshot)
        #expect(stored.places[stored.myKey ?? ""] == 2, "the standings are still stored")

        // A second screen of the same race goes away: the first is still up.
        let second = RaceTrackModel(recordName: race.recordName, env: h.env)
        second.appeared()
        second.disappeared()
        setRacer(h.store, race, account: "_sam", name: "CalmHeron31", steps: 2_000)
        await RacesListModel(env: h.env).load()
        setRacer(h.store, race, account: "_sam", name: "CalmHeron31", steps: 9_500)
        await RacesListModel(env: h.env).load()
        #expect(pings(h, .passed, race.recordName).isEmpty)

        // The screen goes: back ahead, then a new pass pings.
        model.disappeared()
        setRacer(h.store, race, account: "_sam", name: "CalmHeron31", steps: 2_000)
        await RacesListModel(env: h.env).load()
        setRacer(h.store, race, account: "_sam", name: "CalmHeron31", steps: 9_800)
        await RacesListModel(env: h.env).load()
        #expect(pings(h, .passed, race.recordName).count == 1)
    }

    /// SwiftUI can call `onAppear` twice with no `onDisappear` between: one
    /// disappearance still ends the look, and one with no appearance does nothing.
    @Test func aScreenAppearingTwiceIsLookedAtUntilItGoesOnce() {
        let h = harness()
        let name = "raceTwice"
        let model = RaceTrackModel(recordName: name, env: h.env)
        model.disappeared()
        #expect(!h.coordinator.isLookedAt(raceRecordName: name))
        h.coordinator.beginLooking(raceRecordName: name)
        model.disappeared()
        #expect(h.coordinator.isLookedAt(raceRecordName: name), "a disappearance it never began ends nothing")
        h.coordinator.endLooking(raceRecordName: name)

        model.appeared()
        model.appeared()
        #expect(h.coordinator.isLookedAt(raceRecordName: name))
        model.disappeared()
        #expect(!h.coordinator.isLookedAt(raceRecordName: name))
    }

    @Test func aRaceScreenLeftUpInTheBackgroundPingsAgain() async throws {
        let h = harness(steps: 5_000)
        let race = try othersRace(in: h.store, startIn: -hour, racers: 0)
        setRacer(h.store, race, account: "_sam", name: "CalmHeron31", steps: 1_000)
        let model = RaceTrackModel(recordName: race.recordName, env: h.env)
        model.appeared()
        await model.load()
        #expect(await model.join(emoji: "🦊"))
        // The app goes to the background with the track still up; a
        // background wake finds Sam ahead of me.
        h.coordinator.sceneIsActive = false
        setRacer(h.store, race, account: "_sam", name: "CalmHeron31", steps: 9_000)
        _ = await h.coordinator.syncAll(trigger: .refreshTask)
        #expect(pings(h, .passed, race.recordName).count == 1)
        // Back in front, the same screen up: quiet again (past the 3-hour limit).
        h.coordinator.sceneIsActive = true
        let later = now.addingTimeInterval(4 * hour)
        setRacer(h.store, race, account: "_sam", name: "CalmHeron31", steps: 2_000)
        _ = await h.coordinator.syncRace(named: race.recordName, now: later)
        setRacer(h.store, race, account: "_sam", name: "CalmHeron31", steps: 9_900)
        _ = await h.coordinator.syncRace(named: race.recordName, now: later)
        #expect(pings(h, .passed, race.recordName).count == 1)
    }

    // MARK: Busy, cancelled and replaced syncs

    @Test("A screen meeting a running sync waits for it, then syncs again", .timeLimit(.minutes(5)))
    func busyThenWaitThenSyncAgain() async throws {
        let gate = GatedSteps()
        let h = harness(stepSource: gate)
        let race = try othersRace(in: h.store, startIn: -hour)
        _ = try await h.service.join(race, emoji: "🦊", now: now)
        var saves = 0
        h.store.saveFailure = { _ in saves += 1; return nil }
        let background = Task { @MainActor in await h.coordinator.syncRace(named: race.recordName) }
        await gate.held()
        gate.gated = false
        // The screen's refresh meets it (.busy) and waits.
        var waiting: CheckedContinuation<Void, Never>?
        h.coordinator.didStartWaiting = { _ in waiting?.resume(); waiting = nil }
        let screen = Task { @MainActor in try await RaceSync.refresh(race, env: h.env) }
        await withCheckedContinuation { waiting = $0 }
        gate.release()
        guard case .synced = await background.value else { Issue.record("the background sync finished"); return }
        let shown = try await screen.value
        #expect(shown.myTally?.steps == 900)
        #expect(gate.reads == 2, "the screen ran its own sync after the wait")
        #expect(saves == 2)
    }

    @Test("A cancelled sync is not busy, frees its waiters, and never saves late", .timeLimit(.minutes(5)))
    func aCancelledSyncSavesNothingLate() async throws {
        let gate = GatedSteps()
        let h = harness(stepSource: gate)
        let race = try othersRace(in: h.store, startIn: -hour)
        _ = try await h.service.join(race, emoji: "🦊", now: now)
        var saved: [Date] = []
        h.store.saveFailure = { record in
            if let at = record["syncedAt"] as? Date { saved.append(at) }
            return nil
        }
        let old = Task { @MainActor in await h.coordinator.syncRace(named: race.recordName, now: now) }
        await gate.held()
        // Someone waits on it; then it is cancelled (a pass past its time
        // limit) while its Health read hangs.
        var waiting: CheckedContinuation<Void, Never>?
        h.coordinator.didStartWaiting = { _ in waiting?.resume(); waiting = nil }
        let waiter = Task { @MainActor in await h.coordinator.waitForSync(named: race.recordName) }
        await withCheckedContinuation { waiting = $0 }
        old.cancel()
        await waiter.value
        // Not busy: a new sync runs and saves.
        gate.gated = false
        let newer = now.addingTimeInterval(60)
        guard case .synced = await h.coordinator.syncRace(named: race.recordName, now: newer) else {
            Issue.record("the new sync ran"); return
        }
        // The old read comes back late: it saves nothing over the newer one.
        gate.release()
        guard case .failed(let error) = await old.value, error is CancellationError else {
            Issue.record("the cancelled sync reports its cancellation"); return
        }
        #expect(saved == [newer])
        #expect(h.coordinator.memory.record(race.recordName)?.lastAttempt == newer)
    }

    @Test("A cancelled sync's late standings are dropped: no stale ping", .timeLimit(.minutes(5)))
    func aCancelledSyncsLateStandingsAreDropped() async throws {
        let inner = InMemoryRaceRecordStore(account: "_me")
        let gate = GatedEntries(inner)
        let h = harness(steps: 5_000, store: inner, recordStore: gate)
        let race = try othersRace(in: inner, startIn: -hour, racers: 0)
        setRacer(inner, race, account: "_sam", name: "CalmHeron31", steps: 1_000)
        _ = try await h.service.join(race, emoji: "🦊", now: now)
        _ = await h.coordinator.syncRace(named: race.recordName)   // first sync: I lead
        // Sam passes me; a sync reads that and is held, then cancelled.
        setRacer(inner, race, account: "_sam", name: "CalmHeron31", steps: 9_000)
        gate.armed = true
        let old = Task { @MainActor in await h.coordinator.syncRace(named: race.recordName) }
        await gate.held()
        old.cancel()
        // Sam drops back; a new sync sees me ahead: nothing to ping.
        setRacer(inner, race, account: "_sam", name: "CalmHeron31", steps: 2_000)
        guard case .synced = await h.coordinator.syncRace(named: race.recordName) else {
            Issue.record("the new sync ran"); return
        }
        // The old read (Sam ahead) comes back: dropped, no ping, the newer
        // standings stay.
        gate.release()
        _ = await old.value
        #expect(pings(h, .passed, race.recordName).isEmpty)
        let stored = try #require(h.coordinator.memory.record(race.recordName)?.snapshot)
        #expect(stored.places[stored.myKey ?? ""] == 1)
    }

    /// The real service, except that every upload finds this account out of
    /// the race while the phone still remembers it (`.notRacing` each time).
    private final class AlwaysOut: RaceServicing {
        let inner: RaceService
        let name: String
        var updates = 0
        init(_ inner: RaceService, name: String) { self.inner = inner; self.name = name }
        func createRace(_ draft: RaceDraft, racerEmoji: String, calendar: Calendar, now: Date)
            async throws -> (race: Race, entry: RaceEntry) {
            try await inner.createRace(draft, racerEmoji: racerEmoji, calendar: calendar, now: now)
        }
        func fetchRace(recordName: String) async throws -> Race? { try await inner.fetchRace(recordName: recordName) }
        func fetchEntries(for race: Race, now: Date) async throws -> [RaceEntry] {
            try await inner.fetchEntries(for: race, now: now)
        }
        func join(_ race: Race, emoji: String, now: Date) async throws -> RaceEntry {
            try await inner.join(race, emoji: emoji, now: now)
        }
        func updateMyEntry(in race: Race, steps: Int, finishedAt: Date?, syncedAt: Date, now: Date)
            async throws -> RaceEntry? {
            updates += 1
            return nil
        }
        func leave(_ race: Race, now: Date) async throws { try await inner.leave(race, now: now) }
        var joinedRaceNames: Set<String> { inner.joinedRaceNames.union([name]) }
        func restoreJoins() async throws { try await inner.restoreJoins() }
        func isMine(_ entry: RaceEntry) -> Bool { inner.isMine(entry) }
        func deleteRace(_ race: Race, now: Date) async throws { try await inner.deleteRace(race, now: now) }
        func forgetJoin(raceRecordName: String) { inner.forgetJoin(raceRecordName: raceRecordName) }
    }

    @Test func aScreenRefreshTriesThreeTimesThenSaysItTookTooLong() async throws {
        let h = harness(steps: 500)
        let race = try othersRace(in: h.store, startIn: -hour)
        let out = AlwaysOut(h.service, name: race.recordName)
        var env = h.env
        env.coordinator = RaceSyncCoordinator(service: out, steps: Steps(count: 500),
                                              notifications: NotificationService(center: h.center,
                                                                                 defaults: Self.freshDefaults()),
                                              defaults: Self.freshDefaults())
        await #expect(throws: RaceSyncError.timedOut) { try await RaceSync.refresh(race, env: env) }
        #expect(out.updates == 3)
    }

    @Test func aPingUsesTheLabelButNeverForAHiddenRacer() async throws {
        let h = harness(steps: 5_000)
        let race = try othersRace(in: h.store, startIn: -hour, racers: 0)
        setRacer(h.store, race, account: "_sam", name: "CalmHeron31", steps: 1_000)
        setRacer(h.store, race, account: "_kim", name: "BoldFinch12", steps: 500)
        let model = RaceTrackModel(recordName: race.recordName, env: h.env)
        await model.load()
        #expect(await model.join(emoji: "🦊"))
        let sam = try #require(model.rows.first { $0.account == "_sam" })
        model.setLabel("Sam", for: sam)
        let kim = try #require(model.rows.first { $0.account == "_kim" })
        model.setLabel("Kim", for: kim)

        setRacer(h.store, race, account: "_sam", name: "CalmHeron31", steps: 9_000)
        await RacesListModel(env: h.env).load()
        let labelled = try #require(pings(h, .passed, race.recordName).last)
        #expect(labelled.content.body.hasPrefix("Sam"), "the private label, from the screens' store")

        // Kim is reported (hidden) and passes me later: never named or labelled.
        h.moderation.report(CKRecord.ID(recordName: "entry-_kim-\(race.recordName)"))
        setRacer(h.store, race, account: "_kim", name: "BoldFinch12", steps: 9_900)
        let later = RaceEnvironment(service: h.env.service, steps: h.env.steps, labels: h.env.labels,
                                    coordinator: h.env.coordinator, isMyRace: h.env.isMyRace,
                                    myName: h.env.myName, markDeleted: h.env.markDeleted,
                                    requestDeletion: h.env.requestDeletion,
                                    askHealthAccess: h.env.askHealthAccess,
                                    now: { self.now.addingTimeInterval(4 * self.hour) })
        await RacesListModel(env: later).load()
        let hidden = try #require(pings(h, .passed, race.recordName).last)
        #expect(hidden !== labelled)
        #expect(hidden.content.body.hasPrefix(RaceWordingShared.hiddenRacer))
        #expect(!hidden.content.body.contains("Kim") && !hidden.content.body.contains("BoldFinch12"))
    }

    private struct UnreadableSteps: RaceStepSource {
        struct Locked: Error {}
        func stepBuckets(from start: Date, to end: Date) async throws -> [StepBucket] { throw Locked() }
    }

    @Test func stepsUnreadableStillShowsTheOthersWithTheHealthHint() async throws {
        let h = harness(stepSource: UnreadableSteps())
        // A day in (the hint waits that long), before halfway (joining is open).
        let race = try othersRace(in: h.store, startIn: -30 * hour, racers: 2)
        let model = RaceTrackModel(recordName: race.recordName, env: h.env)
        await model.load()
        #expect(await model.join(emoji: "🦊"))
        await model.refresh()
        #expect(model.failure == nil)
        #expect(model.rows.count == 3)
        #expect(model.rows.filter { !$0.isMine }.map(\.steps).sorted() == [1_000, 2_000])
        #expect(model.showsHealthHint)
    }
}

