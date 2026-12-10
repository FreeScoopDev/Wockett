import Testing
import CloudKit
import Foundation
import UserNotifications
@testable import PoCSquat

/// Races R3: `RaceSyncCoordinator` with a fake race service, a fake step
/// source and the real `NotificationService` on `FakeNotificationCenter`.
/// Delivery is quiet (`.provisional`) throughout: race pings must go out
/// with it.
@MainActor
struct RaceSyncCoordinatorTests {

    private let now = Date(timeIntervalSince1970: 2_000_000_000)
    private let hour: TimeInterval = 3_600

    // MARK: Fakes

    private struct Offline: Error {}

    private final class FakeRaceService: RaceServicing {
        var races: [String: Race] = [:]
        var entries: [String: [RaceEntry]] = [:]
        var joined: Set<String> = []
        var failure: Error?
        var fetchRaceCalls: [String] = []
        var fetchEntriesCalls = 0
        /// When set, `fetchEntries` opens `entriesReached` and waits for it.
        var entriesHold: TestGate?
        var entriesReached: TestGate?
        var uploads: [(race: String, steps: Int, finishedAt: Date?, syncedAt: Date)] = []

        func createRace(_ draft: RaceDraft, racerEmoji: String, calendar: Calendar, now: Date)
            async throws -> (race: Race, entry: RaceEntry) { throw Offline() }
        func fetchRace(recordName: String) async throws -> Race? {
            fetchRaceCalls.append(recordName)
            if let failure { throw failure }
            return races[recordName]
        }
        func fetchEntries(for race: Race, now: Date) async throws -> [RaceEntry] {
            fetchEntriesCalls += 1
            if let entriesHold {
                await entriesReached?.open()
                await entriesHold.wait()
            }
            if let failure { throw failure }
            return entries[race.recordName] ?? []
        }
        func join(_ race: Race, emoji: String, now: Date) async throws -> RaceEntry { throw Offline() }
        func updateMyEntry(in race: Race, steps: Int, finishedAt: Date?, syncedAt: Date, now: Date)
            async throws -> RaceEntry? {
            if let failure { throw failure }
            guard joined.contains(race.recordName) else { return nil }
            uploads.append((race.recordName, steps, finishedAt, syncedAt))
            let mine = RaceEntry(id: CKRecord.ID(recordName: "mine-" + race.recordName),
                                 raceRecordName: race.recordName, displayName: "BraveOtter42", emoji: "🦦",
                                 steps: steps, finishedAt: finishedAt, syncedAt: syncedAt, account: "_me")
            entries[race.recordName, default: []].removeAll { $0.account == "_me" }
            entries[race.recordName, default: []].append(mine)
            return mine
        }
        func leave(_ race: Race, now: Date) async throws { joined.remove(race.recordName) }
        func deleteRace(_ race: Race, now: Date) async throws { throw Offline() }
        func forgetJoin(raceRecordName: String) { joined.remove(raceRecordName) }
        var joinedRaceNames: Set<String> { joined }
        func restoreJoins() async throws {}
        func isMine(_ entry: RaceEntry) -> Bool { entry.account == "_me" }
    }

    private final class FakeSteps: RaceStepSource {
        var buckets: [StepBucket] = []
        var failure: Error?
        /// When set, a read opens `reached` and waits for `hold` (a stuck
        /// Health query), then answers.
        var hold: TestGate?
        var reached: TestGate?
        func stepBuckets(from start: Date, to end: Date) async throws -> [StepBucket] {
            if let hold {
                await reached?.open()
                await hold.wait()
            }
            if let failure { throw failure }
            return buckets
        }
    }

    private struct Harness {
        let coordinator: RaceSyncCoordinator
        let service: FakeRaceService
        let steps: FakeSteps
        let center: FakeNotificationCenter
        let defaults: UserDefaults
    }

    private func harness(labels: [String: String] = [:]) -> Harness {
        let name = "RaceSyncCoordinatorTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name) ?? .standard
        defaults.removePersistentDomain(forName: name)
        let center = FakeNotificationCenter(status: .provisional)
        let notifications = NotificationService(center: center, defaults: defaults)
        let service = FakeRaceService()
        let steps = FakeSteps()
        let coordinator = RaceSyncCoordinator(service: service, steps: steps, notifications: notifications,
                                              defaults: defaults, labelFor: { labels[$0] }, clock: { self.now })
        return Harness(coordinator: coordinator, service: service, steps: steps, center: center, defaults: defaults)
    }

    /// A race with a fixed record name, `startIn` from `now`.
    private func makeRace(_ name: String, startIn: TimeInterval, days: Double = 3, target: Int = 20_000) throws -> Race {
        let record = CKRecord(recordType: Race.recordType, recordID: CKRecord.ID(recordName: name))
        let start = now.addingTimeInterval(startIn)
        record["title"] = "Office race"
        record["emoji"] = "🏁"
        record["targetSteps"] = target
        record["startDate"] = start
        record["endDate"] = start.addingTimeInterval(days * 86_400)
        record["authorName"] = "CalmHeron31"
        return try #require(Race(record: record, creator: CKRecord.ID(recordName: "_them")))
    }

    private func other(_ account: String, in race: Race, steps: Int, finishedAt: Date? = nil,
                       syncedAt: Date? = nil, hidden: Bool = false, leftAt: Date? = nil) -> RaceEntry {
        RaceEntry(id: CKRecord.ID(recordName: "entry-\(account)-\(race.recordName)"), raceRecordName: race.recordName,
                  displayName: "Gen\(account)", emoji: "🐕", steps: steps, finishedAt: finishedAt,
                  syncedAt: syncedAt ?? now, account: account, leftAt: leftAt, isHidden: hidden)
    }

    /// A running race (started 12 h ago, 3 days long), joined, with others.
    private func joinedRunningRace(_ h: Harness, name: String = "raceA", others: [RaceEntry] = []) throws -> Race {
        let race = try makeRace(name, startIn: -12 * hour)
        h.service.races[name] = race
        h.service.joined.insert(name)
        h.service.entries[name] = others
        return race
    }

    private func mySteps(_ h: Harness, _ race: Race, _ count: Double, over hours: Double = 10) {
        h.steps.buckets = [StepBucket(start: race.startDate, end: race.startDate.addingTimeInterval(hours * hour),
                                      count: count)]
    }

    private func added(_ h: Harness, _ notice: RaceNotice, _ name: String = "raceA") -> [UNNotificationRequest] {
        h.center.added.filter { $0.identifier == NotificationKind.race(notice, name).identifier }
    }

    /// Whether `notice` was cancelled after `mark` (a count of
    /// `removedPending`). `schedule` also removes a pending copy before it
    /// adds, so a cancel is only proof when counted from a mark.
    private func removed(_ h: Harness, _ notice: RaceNotice, _ name: String = "raceA", since mark: Int) -> Bool {
        h.center.removedPending.dropFirst(mark).flatMap { $0 }.contains(NotificationKind.race(notice, name).identifier)
    }

    // MARK: Upload

    @Test func uploadsMyStepsAndTheCrossingMoment() async throws {
        let h = harness()
        let race = try joinedRunningRace(h)
        mySteps(h, race, 25_000)
        let report = await h.coordinator.syncAll(trigger: .refreshTask)
        #expect(report.attempted == ["raceA"] && report.synced == 1)
        let upload = try #require(h.service.uploads.first)
        #expect(upload.steps == 25_000)
        // 20,000 of 25,000 steps spread over 10 hours: 8 hours in.
        #expect(upload.finishedAt == race.startDate.addingTimeInterval(8 * hour))
        #expect(upload.syncedAt == now)
        #expect(h.coordinator.memory.record("raceA")?.snapshot?.iFinished == true)
    }

    @Test func aFailedFetchKeepsThePreviousStandingsAndPingsNothing() async throws {
        let h = harness()
        let race = try joinedRunningRace(h, others: [other("_sam", in: try makeRace("raceA", startIn: -12 * hour),
                                                           steps: 1_000)])
        mySteps(h, race, 5_000)
        await h.coordinator.syncAll(trigger: .refreshTask)
        let seen = try #require(h.coordinator.memory.record("raceA")?.snapshot)
        #expect(seen.myPlace == 1)

        // Offline: Sam has passed, but the phone can't know.
        h.service.entries["raceA"] = [other("_sam", in: race, steps: 9_000)]
        h.service.failure = Offline()
        let failed = await h.coordinator.syncRace(named: "raceA", now: now.addingTimeInterval(hour))
        guard case .failed = failed else { Issue.record("expected .failed, got \(failed)"); return }
        #expect(h.coordinator.memory.record("raceA")?.snapshot == seen)
        #expect(added(h, .passed).isEmpty)

        // Back online: compared with what was seen before the failure, Sam passed.
        h.service.failure = nil
        await h.coordinator.syncRace(named: "raceA", now: now.addingTimeInterval(2 * hour))
        #expect(added(h, .passed).count == 1)
    }

    /// Sets Sam's entry in raceA (replacing the one there).
    private func setSam(_ h: Harness, _ race: Race, steps: Int, finishedAt: Date? = nil) {
        h.service.entries["raceA", default: []].removeAll { $0.account == "_sam" }
        h.service.entries["raceA", default: []].append(other("_sam", in: race, steps: steps, finishedAt: finishedAt))
    }

    /// Health is unreadable while the phone is locked, which is when most
    /// background wakes come. My row in the cloud is then stale (my real
    /// total is usually higher), so no "passed" ping until a sync can read
    /// my steps; a real pass pings then, once.
    @Test func aStepReadFailureWaitsForTheNextReadableSyncToPingAPass() async throws {
        let h = harness()
        let race = try joinedRunningRace(h, others: [other("_sam", in: try makeRace("raceA", startIn: -12 * hour),
                                                           steps: 1_000)])
        mySteps(h, race, 5_000)
        await h.coordinator.syncAll(trigger: .refreshTask)
        let fetchesBefore = h.service.fetchEntriesCalls

        setSam(h, race, steps: 9_000)
        h.steps.failure = Offline()
        let result = await h.coordinator.syncRace(named: "raceA", now: now.addingTimeInterval(hour))
        guard case .stepsUnreadable = result else {
            Issue.record("expected .stepsUnreadable, got \(result)"); return
        }
        #expect(h.service.uploads.count == 1, "nothing uploaded")
        #expect(h.service.fetchEntriesCalls == fetchesBefore + 1, "the field was read")
        #expect(added(h, .passed).isEmpty, "no pass while my steps can't be read")

        // Readable again, and Sam really is ahead: one ping.
        h.steps.failure = nil
        await h.coordinator.syncRace(named: "raceA", now: now.addingTimeInterval(2 * hour))
        #expect(added(h, .passed).count == 1)
    }

    /// The stale row said Sam was ahead, but my real total was higher all
    /// along: no ping, then or later.
    @Test func aStepReadFailureNeverPingsAPassThatDidNotHappen() async throws {
        let h = harness()
        let race = try joinedRunningRace(h, others: [other("_sam", in: try makeRace("raceA", startIn: -12 * hour),
                                                           steps: 1_000)])
        mySteps(h, race, 5_000)
        await h.coordinator.syncAll(trigger: .refreshTask)

        setSam(h, race, steps: 9_000)
        h.steps.failure = Offline()
        await h.coordinator.syncRace(named: "raceA", now: now.addingTimeInterval(hour))
        h.steps.failure = nil
        mySteps(h, race, 12_000)
        await h.coordinator.syncRace(named: "raceA", now: now.addingTimeInterval(2 * hour))
        #expect(added(h, .passed).isEmpty)
    }

    /// "Someone finished" doesn't depend on my total: it fires anyway.
    @Test func someoneFinishedStillPingsWhileMyStepsAreUnreadable() async throws {
        let h = harness()
        let race = try joinedRunningRace(h, others: [other("_sam", in: try makeRace("raceA", startIn: -12 * hour),
                                                           steps: 1_000)])
        mySteps(h, race, 5_000)
        await h.coordinator.syncAll(trigger: .refreshTask)

        setSam(h, race, steps: 20_000, finishedAt: now.addingTimeInterval(-hour))
        h.steps.failure = Offline()
        let result = await h.coordinator.syncRace(named: "raceA", now: now.addingTimeInterval(hour))
        guard case .stepsUnreadable = result else {
            Issue.record("expected .stepsUnreadable, got \(result)"); return
        }
        #expect(added(h, .finisher).count == 1)
        #expect(added(h, .passed).isEmpty)
    }

    // MARK: Which races, how many

    @Test func noJoinedLiveRaceMeansNoWorkAtAll() async throws {
        let h = harness()
        var report = await h.coordinator.syncAll(trigger: .healthKitWake)
        #expect(report.skipped && report.attempted.isEmpty)
        // A joined race starting in three days: left for later in the background.
        let later = try makeRace("later", startIn: 3 * 86_400)
        h.service.races["later"] = later
        h.service.joined = ["later"]
        await h.coordinator.didJoin(later)
        report = await h.coordinator.syncAll(trigger: .refreshTask)
        #expect(report.skipped && report.attempted.isEmpty)
        #expect(h.service.fetchRaceCalls.isEmpty, "not one CloudKit call")
        #expect(h.service.uploads.isEmpty)
    }

    @Test func aWakeSyncsAtMostThreeRacesRunningOnesFirst() async throws {
        let h = harness()
        for name in ["end1", "end2"] {
            // Ended 12 hours ago; Sam has not synced since before the end, so not final.
            let ended = try makeRace(name, startIn: -3.5 * 86_400)
            h.service.races[name] = ended
            h.service.joined.insert(name)
            h.service.entries[name] = [other("_sam", in: ended, steps: 100,
                                             syncedAt: ended.endDate.addingTimeInterval(-86_400))]
            await h.coordinator.didJoin(ended)
        }
        for name in ["run1", "run2"] {
            _ = try joinedRunningRace(h, name: name)
        }
        let first = await h.coordinator.syncAll(trigger: .refreshTask)
        #expect(first.attempted.count == RaceSyncCoordinator.maxRacesPerWake)
        #expect(Set(first.attempted.prefix(2)) == ["run1", "run2"], "running races first")
        let firstEnded = try #require(first.attempted.last)
        // The next wake takes the ended race left out, before the ones just done.
        let second = await h.coordinator.syncAll(trigger: .refreshTask, now: now.addingTimeInterval(hour))
        #expect(second.attempted.contains(firstEnded == "end1" ? "end2" : "end1"))
        // A screen refresh takes them all.
        let foreground = await h.coordinator.syncAll(trigger: .foreground, now: now.addingTimeInterval(2 * hour))
        #expect(foreground.attempted.count == 4)
    }

    @Test func healthKitWakesCloserThanFifteenMinutesAreSkipped() async throws {
        let h = harness()
        _ = try joinedRunningRace(h)
        #expect(await h.coordinator.syncAll(trigger: .healthKitWake).attempted == ["raceA"])
        #expect(await h.coordinator.syncAll(trigger: .healthKitWake, now: now.addingTimeInterval(14 * 60)).skipped)
        #expect(await h.coordinator.syncAll(trigger: .healthKitWake, now: now.addingTimeInterval(15 * 60))
            .attempted == ["raceA"])
    }

    // MARK: Pings

    @Test func aPassPingsOnceNamingTheRacerByPrivateLabel() async throws {
        let h = harness(labels: ["_sam": "Sam"])
        let race = try joinedRunningRace(h, others: [other("_sam", in: try makeRace("raceA", startIn: -12 * hour),
                                                           steps: 1_000)])
        mySteps(h, race, 5_000)
        await h.coordinator.syncAll(trigger: .refreshTask)
        #expect(added(h, .passed).isEmpty, "the first sync never pings")

        h.service.entries["raceA"] = [other("_sam", in: race, steps: 9_000)]
        await h.coordinator.syncAll(trigger: .refreshTask, now: now.addingTimeInterval(hour))
        let ping = try #require(added(h, .passed).first)
        #expect(ping.content.body.hasPrefix("Sam has passed you"))
        #expect(ping.trigger == nil, "delivered at once, as the phone learns it")
        #expect(ping.content.userInfo[RaceNotifications.raceRecordNameKey] as? String == "raceA")
        #expect(ping.content.threadIdentifier == RaceNotifications.thread)
    }

    @Test func aHiddenRacerIsNotNamed() async throws {
        let h = harness(labels: ["_sam": "Sam"])
        let race = try joinedRunningRace(h, others: [other("_sam", in: try makeRace("raceA", startIn: -12 * hour),
                                                           steps: 1_000, hidden: true)])
        mySteps(h, race, 5_000)
        await h.coordinator.syncAll(trigger: .refreshTask)
        h.service.entries["raceA"] = [other("_sam", in: race, steps: 9_000, hidden: true)]
        await h.coordinator.syncAll(trigger: .refreshTask, now: now.addingTimeInterval(hour))
        let ping = try #require(added(h, .passed).first)
        #expect(ping.content.body.hasPrefix(RaceWordingShared.hiddenRacer + " has passed you"))
        #expect(!ping.content.body.contains("Sam"), "not even by a private label")
        #expect(!ping.content.body.contains("Gen_sam"))
    }

    @Test func aRacerWhoLeftBetweenSyncsNeverPasses() async throws {
        let h = harness()
        let race = try joinedRunningRace(h, others: [other("_sam", in: try makeRace("raceA", startIn: -12 * hour),
                                                           steps: 1_000)])
        mySteps(h, race, 5_000)
        await h.coordinator.syncAll(trigger: .refreshTask)
        // Sam's last upload came with leaving: ahead of me, but gone.
        h.service.entries["raceA", default: []].removeAll { $0.account == "_sam" }
        h.service.entries["raceA", default: []].append(other("_sam", in: race, steps: 9_000,
                                                            leftAt: now.addingTimeInterval(-hour)))
        await h.coordinator.syncAll(trigger: .refreshTask, now: now.addingTimeInterval(hour))
        #expect(h.coordinator.memory.record("raceA")?.snapshot?.left == ["_sam"])
        #expect(added(h, .passed).isEmpty)
    }

    @Test func aFinalResultPingsOnceAndTheRaceIsLetGo() async throws {
        let h = harness()
        let race = try joinedRunningRace(h, others: [other("_sam", in: try makeRace("raceA", startIn: -12 * hour),
                                                           steps: 1_000)])
        mySteps(h, race, 5_000)
        await h.coordinator.syncAll(trigger: .refreshTask)

        // After the deadline, everyone synced past it: final.
        let after = race.endDate.addingTimeInterval(hour)
        h.service.entries["raceA"] = [other("_sam", in: race, steps: 9_000, syncedAt: after)]
        let mark = h.center.removedPending.count
        await h.coordinator.syncAll(trigger: .refreshTask, now: after)
        let final = try #require(added(h, .final).first)
        #expect(final.content.body == "You finished 2nd of 2.")
        #expect(h.coordinator.memory.record("raceA") == nil, "standings let go")
        #expect(removed(h, .endingSoon, since: mark) && removed(h, .start, since: mark), "scheduled pings removed")

        let calls = h.service.fetchRaceCalls.count
        let again = await h.coordinator.syncAll(trigger: .refreshTask, now: after.addingTimeInterval(2 * hour))
        #expect(again.skipped && h.service.fetchRaceCalls.count == calls, "never synced again")
        #expect(added(h, .final).count == 1)
    }

    // MARK: Scheduled pings

    @Test func joiningSchedulesTheStartAndEndingSoon() async throws {
        let h = harness()
        let upcoming = try makeRace("raceA", startIn: 5 * hour)
        await h.coordinator.didJoin(upcoming)
        let start = try #require(added(h, .start).first?.trigger as? UNTimeIntervalNotificationTrigger)
        #expect(start.timeInterval == 5 * hour)
        let ending = try #require(added(h, .endingSoon).first?.trigger as? UNTimeIntervalNotificationTrigger)
        #expect(ending.timeInterval == 5 * hour + 3 * 86_400 - 3 * hour)
        #expect(added(h, .start).first?.content.userInfo[RaceNotifications.raceRecordNameKey] as? String == "raceA")
        #expect(h.center.authRequests.isEmpty, "joining never asks for notification permission")
    }

    @Test func endingSoonIsRemovedWhenIFinish() async throws {
        let h = harness()
        let race = try joinedRunningRace(h)
        mySteps(h, race, 5_000)
        await h.coordinator.syncAll(trigger: .refreshTask)
        #expect(added(h, .endingSoon).count >= 1)
        let scheduledBefore = added(h, .endingSoon).count
        let cancelsBefore = h.center.removedPending.count

        mySteps(h, race, 25_000)
        await h.coordinator.syncAll(trigger: .refreshTask, now: now.addingTimeInterval(hour))
        #expect(added(h, .endingSoon).count == scheduledBefore, "not scheduled again")
        let cancels = h.center.removedPending.dropFirst(cancelsBefore).flatMap { $0 }
        #expect(cancels.contains(NotificationKind.race(.endingSoon, "raceA").identifier))
    }

    @Test func mutingRemovesScheduledPingsAndSilencesTheRace() async throws {
        let h = harness()
        let race = try joinedRunningRace(h, others: [other("_sam", in: try makeRace("raceA", startIn: -12 * hour),
                                                           steps: 1_000)])
        mySteps(h, race, 5_000)
        await h.coordinator.syncAll(trigger: .refreshTask)
        let cancelsBefore = h.center.removedPending.count
        await h.coordinator.setMuted(true, raceRecordName: "raceA")
        let cancels = h.center.removedPending.dropFirst(cancelsBefore).flatMap { $0 }
        #expect(cancels.contains(NotificationKind.race(.endingSoon, "raceA").identifier))
        #expect(h.coordinator.isMuted(raceRecordName: "raceA"))

        let scheduled = h.center.added.count
        h.service.entries["raceA"] = [other("_sam", in: race, steps: 9_000)]
        let result = await h.coordinator.syncAll(trigger: .refreshTask, now: now.addingTimeInterval(hour))
        #expect(result.synced == 1 && h.service.uploads.count == 2, "sync still runs")
        #expect(h.center.added.count == scheduled, "no ping, nothing scheduled")
        #expect(h.coordinator.memory.record("raceA")?.snapshot?.myPlace == 2, "standings still remembered")

        await h.coordinator.setMuted(false, raceRecordName: "raceA", now: now.addingTimeInterval(hour))
        #expect(added(h, .endingSoon).count == 2, "unmuting schedules it again")
    }

    @Test func raceUpdatesOffRemovesEveryRacesPingsAndOnPutsThemBack() async throws {
        let h = harness()
        await h.coordinator.didJoin(try makeRace("raceA", startIn: 5 * hour))
        await h.coordinator.didJoin(try makeRace("raceB", startIn: 6 * hour))
        h.defaults.set(false, forKey: RaceNotificationSettings.raceUpdatesKey)
        let mark = h.center.removedPending.count
        await h.coordinator.raceUpdatesChanged(isOn: false)
        #expect(removed(h, .start, "raceA", since: mark) && removed(h, .start, "raceB", since: mark))
        #expect(removed(h, .endingSoon, "raceA", since: mark))
        let scheduled = h.center.added.count
        await h.coordinator.didJoin(try makeRace("raceC", startIn: 5 * hour))
        #expect(h.center.added.count == scheduled, "nothing scheduled while off")

        h.defaults.set(true, forKey: RaceNotificationSettings.raceUpdatesKey)
        await h.coordinator.raceUpdatesChanged(isOn: true)
        #expect(added(h, .start, "raceA").count == 2 && added(h, .start, "raceC").count == 1)
    }

    // MARK: Cleanup

    @Test func aVanishedRaceLosesItsPingsAndStandingsAndIsNotFetchedAgain() async throws {
        let h = harness()
        let upcoming = try makeRace("raceA", startIn: 5 * hour)
        h.service.joined = ["raceA"]
        await h.coordinator.didJoin(upcoming)
        let mark = h.center.removedPending.count
        // Cancelled by its creator: the record is gone.
        let result = await h.coordinator.syncRace(named: "raceA")
        guard case .vanished = result else { Issue.record("expected .vanished, got \(result)"); return }
        #expect(removed(h, .start, since: mark) && removed(h, .endingSoon, since: mark))
        #expect(h.coordinator.memory.record("raceA") == nil)
        let calls = h.service.fetchRaceCalls.count
        #expect(await h.coordinator.syncAll(trigger: .foreground).skipped)
        #expect(h.service.fetchRaceCalls.count == calls)
    }

    @Test func aRaceLeftElsewhereIsLetGoOnTheNextPass() async throws {
        let h = harness()
        _ = try joinedRunningRace(h)
        await h.coordinator.syncAll(trigger: .refreshTask)
        await h.coordinator.setMuted(true, raceRecordName: "raceA")
        #expect(h.coordinator.memory.record("raceA") != nil)
        h.service.joined = []
        let mark = h.center.removedPending.count
        await h.coordinator.syncAll(trigger: .refreshTask, now: now.addingTimeInterval(hour))
        #expect(h.coordinator.memory.record("raceA") == nil)
        #expect(!h.coordinator.isMuted(raceRecordName: "raceA"))
        #expect(removed(h, .endingSoon, since: mark))
    }

    @Test func leavingRemovesThePingsAndStandings() async throws {
        let h = harness()
        await h.coordinator.didJoin(try makeRace("raceA", startIn: 5 * hour))
        let mark = h.center.removedPending.count
        h.coordinator.didLeave(raceRecordName: "raceA")
        #expect(removed(h, .start, since: mark) && removed(h, .endingSoon, since: mark))
        #expect(h.coordinator.memory.record("raceA") == nil)
    }

    // MARK: Taps

    @Test func tappingARacePingLeavesTheRaceToOpenAcrossALaunch() async throws {
        let center = FakeNotificationCenter(status: .provisional)
        let name = "RaceSyncCoordinatorTests-tap-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defaults.removePersistentDomain(forName: name)
        let service = NotificationService(center: center, defaults: defaults)
        let content = UNMutableNotificationContent()
        content.userInfo = [RaceNotifications.raceRecordNameKey: "raceA"]
        await service.handle(actionIdentifier: UNNotificationDefaultActionIdentifier,
                             notificationIdentifier: NotificationKind.race(.passed, "raceA").identifier,
                             snapshot: NotificationSnapshot(content))
        #expect(service.pendingAction == NotificationAction.openRace)
        // A cold launch: a new service reads what the tap left.
        let relaunched = NotificationService(center: center, defaults: defaults)
        #expect(relaunched.consumePendingRace() == "raceA")
        #expect(relaunched.consumePendingRace() == nil)
        #expect(NotificationService(center: center, defaults: defaults).pendingRaceRecordName == nil)

        // A malformed name is not kept.
        content.userInfo = [RaceNotifications.raceRecordNameKey: "../x"]
        let other = NotificationService(center: center, defaults: defaults)
        await other.handle(actionIdentifier: UNNotificationDefaultActionIdentifier, notificationIdentifier: "x",
                           snapshot: NotificationSnapshot(content))
        #expect(other.pendingRaceRecordName == nil && other.pendingAction == nil)
    }

    @Test func raceKindsAreQuietAndGatedByRaceUpdates() {
        let kind = NotificationKind.race(.passed, "raceA")
        #expect(kind.identifier == "race-passed-raceA")
        #expect(kind.preferenceKey == RaceNotificationSettings.raceUpdatesKey)
        #expect(kind.isOnByDefault)
        #expect(kind.interruptionLevel == .active)
        #expect(!kind.bannersInForeground)
        #expect(Set(RaceNotice.allCases.map { NotificationKind.race($0, "r").identifier }).count
                == RaceNotice.allCases.count)
    }

    // MARK: Time limit

    @Test func theTimeLimitReturnsWithoutWaitingForStuckWork() async {
        let gate = TestGate()
        let finished = await RaceTimeLimit.run(seconds: 0.05) { await gate.wait() }
        #expect(!finished)
        gate.open()
        #expect(await RaceTimeLimit.run(seconds: 300) {})
    }

    @Test func aBackgroundSyncThatTimesOutStillReturns() async throws {
        let h = harness()
        _ = try joinedRunningRace(h)
        let hold = TestGate()
        h.steps.hold = hold
        let report = await h.coordinator.backgroundSync(trigger: .refreshTask, timeLimit: 0.05)
        #expect(report.timedOut)
        #expect(h.service.uploads.isEmpty)
        hold.open()
    }

    /// The time limit cancels the pass, but a Health query or CloudKit call
    /// already running answers later: the pass must then neither upload
    /// nor ping. Driven by cancelling the task directly, so the test can
    /// wait for the late work to end.
    @Test func aTimedOutPassNeitherUploadsNorPingsLater() async throws {
        let h = harness()
        let race = try joinedRunningRace(h, others: [other("_sam", in: try makeRace("raceA", startIn: -12 * hour),
                                                           steps: 1_000)])
        mySteps(h, race, 5_000)
        await h.coordinator.syncAll(trigger: .refreshTask)
        let seen = try #require(h.coordinator.memory.record("raceA")?.snapshot)
        h.service.entries["raceA", default: []].removeAll { $0.account == "_sam" }
        h.service.entries["raceA", default: []].append(other("_sam", in: race, steps: 9_000))

        let hold = TestGate()
        let reached = TestGate()
        h.steps.hold = hold
        h.steps.reached = reached
        let coordinator = h.coordinator
        let later = now.addingTimeInterval(hour)
        let pass = Task { await coordinator.syncRace(named: "raceA", now: later) }
        await reached.wait()
        pass.cancel()
        hold.open()
        let result = await pass.value
        guard case .failed = result else { Issue.record("expected .failed, got \(result)"); return }
        #expect(h.service.uploads.count == 1, "no upload after the limit")
        #expect(added(h, .passed).isEmpty, "no ping after the limit")
        #expect(h.coordinator.memory.record("raceA")?.snapshot == seen)
    }

    /// The same, cancelled while reading the field (after the upload): the
    /// late answer must not ping or be recorded.
    @Test func aPassCancelledWhileReadingTheFieldRecordsNothing() async throws {
        let h = harness()
        let race = try joinedRunningRace(h, others: [other("_sam", in: try makeRace("raceA", startIn: -12 * hour),
                                                           steps: 1_000)])
        mySteps(h, race, 5_000)
        await h.coordinator.syncAll(trigger: .refreshTask)
        let seen = try #require(h.coordinator.memory.record("raceA")?.snapshot)
        setSam(h, race, steps: 9_000)

        let hold = TestGate()
        let reached = TestGate()
        h.service.entriesHold = hold
        h.service.entriesReached = reached
        let coordinator = h.coordinator
        let later = now.addingTimeInterval(hour)
        let pass = Task { await coordinator.syncRace(named: "raceA", now: later) }
        await reached.wait()
        pass.cancel()
        hold.open()
        let result = await pass.value
        guard case .failed = result else { Issue.record("expected .failed, got \(result)"); return }
        #expect(added(h, .passed).isEmpty, "no ping after the limit")
        #expect(h.coordinator.memory.record("raceA")?.snapshot == seen)
    }

    /// Cancelled and replaced while its first ping is being added: the
    /// standings are stored already (counting both pings as told), so both
    /// still go out, once each, and the replacing sync adds no copy and
    /// schedules the reminders the cancelled one skipped.
    @Test func aSyncCancelledWhilePingingStillSendsEveryDecidedPingOnce() async throws {
        let h = harness()
        let race = try joinedRunningRace(h, others: [other("_sam", in: try makeRace("raceA", startIn: -12 * hour),
                                                           steps: 1_000)])
        mySteps(h, race, 5_000)
        await h.coordinator.syncAll(trigger: .refreshTask)
        // Sam finishes past me: "someone finished", then "passed".
        setSam(h, race, steps: 20_000, finishedAt: now.addingTimeInterval(-hour))

        let hold = TestGate()
        let reached = TestGate()
        h.center.addHold = hold
        h.center.addReached = reached
        let coordinator = h.coordinator
        let later = now.addingTimeInterval(hour)
        let pass = Task { await coordinator.syncRace(named: "raceA", now: later) }
        await reached.wait()
        pass.cancel()
        let endingSoonBefore = added(h, .endingSoon).count
        _ = await coordinator.syncRace(named: "raceA", now: later.addingTimeInterval(60))
        #expect(added(h, .endingSoon).count == endingSoonBefore + 1, "the replacing sync schedules the reminders")
        hold.open()
        _ = await pass.value
        #expect(added(h, .finisher).count == 1)
        #expect(added(h, .passed).count == 1)
    }
}

/// Opens once; everyone waiting resumes then (no polling).
@MainActor
final class TestGate {
    private var isOpen = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    func wait() async {
        if isOpen { return }
        await withCheckedContinuation { waiters.append($0) }
    }

    func open() {
        isOpen = true
        waiters.forEach { $0.resume() }
        waiters = []
    }
}
