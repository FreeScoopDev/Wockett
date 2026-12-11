import Testing
import CloudKit
import Foundation
import UserNotifications
@testable import PoCSquat

/// Settings > Community > Delete my community data (audit 2026-10-12,
/// finding 15): every public type you can delete, found by creator and by
/// what this phone remembers; challenges others joined are asked for, not
/// deleted; failures are reported per type.
@MainActor
struct CommunityDataDeletionTests {

    // MARK: What it covers (hard-coded on purpose)

    @Test("The delete covers exactly these public record types")
    func coveredTypes() {
        #expect(CommunityDataDeletion.kinds.map(\.recordType)
                == ["CommunityVote", "WocketAchievement", "SharedRoute", "ChallengeEntry", "RacePoke", "RaceEntry", "Challenge",
                    "Race",
                    "CommunityName"])
    }

    @Test("Reports, trail nominations and trail reports are named as what it can't delete")
    func undeletableTypes() {
        #expect(CommunityDataDeletion.undeletable.map(\.recordType) == ["CommunityReport", "TrailNomination", "TrailFactReport"])
        #expect(CommunityDataDeletion.undeletableNote.contains("Reports and trail nominations you sent, and your trail reports"))
    }

    @Test("Every type the delete covers is queryable by creator in the schema; the two it can't delete grant the creator nothing")
    func schemaAgrees() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("cloudkit/schema.ckdb")
        let schema = try String(contentsOf: url, encoding: .utf8)
        func block(_ type: String) throws -> String {
            let start = try #require(schema.range(of: "RECORD TYPE \(type) ("))
            let end = try #require(schema.range(of: ");", range: start.upperBound..<schema.endIndex))
            return String(schema[start.upperBound..<end.lowerBound])
        }
        for type in CommunityDataDeletion.kinds.map(\.recordType) {
            let b = try block(type)
            #expect(b.range(of: #""___createdBy"\s+REFERENCE QUERYABLE"#, options: .regularExpression) != nil, "\(type)")
            #expect(b.contains(#"GRANT WRITE TO "_creator""#), "\(type): the creator can delete it")
        }
        for type in CommunityDataDeletion.undeletable.map(\.recordType) {
            #expect(!(try block(type)).contains("_creator"), "\(type)")
        }
        #expect(try block("CommunityBlockList").contains("entries         STRING"))
    }

    // MARK: Fakes

    private final class FakeStore: CommunityDataStore {
        var me = "_me"
        var userError: Error?
        var byType: [String: [CKRecord]] = [:]
        var queryErrors: [String: Error] = [:]
        var deleteErrors: [String: Error] = [:]
        var deleted: [String] = []

        func currentUser() async throws -> String {
            if let userError { throw userError }
            return me
        }
        func records(ofType type: String, createdBy account: String) async throws -> [CKRecord] {
            #expect(account == me)
            if let error = queryErrors[type] { throw error }
            return byType[type] ?? []
        }
        func delete(_ ids: [CKRecord.ID]) async throws -> [CKRecord.ID: Error?] {
            var out: [CKRecord.ID: Error?] = [:]
            for id in ids {
                if let error = deleteErrors[id.recordName] {
                    out[id] = .some(error)
                } else {
                    deleted.append(id.recordName)
                    out[id] = .some(nil)
                }
            }
            return out
        }
    }

    private func defaults() -> UserDefaults {
        let name = "CommunityDataDeletionTests-\(UUID().uuidString)"
        let d = UserDefaults(suiteName: name) ?? .standard
        d.removePersistentDomain(forName: name)
        return d
    }

    private func record(_ type: String, _ name: String, _ fields: [String: CKRecordValue] = [:]) -> CKRecord {
        let r = CKRecord(recordType: type, recordID: CKRecord.ID(recordName: name))
        for (k, v) in fields { r[k] = v }
        return r
    }

    private func challenge(_ name: String) -> CKRecord {
        record("Challenge", name, ["title": "10k" as CKRecordValue, "startDate": Date() as CKRecordValue,
                                   "endDate": Date().addingTimeInterval(86_400) as CKRecordValue,
                                   "goalSteps": 10_000 as CKRecordValue, "authorName": "Me" as CKRecordValue])
    }

    private func runner(_ store: FakeStore, _ d: UserDefaults,
                        plan: @escaping (WalkChallenge) async -> ChallengeDeletion.Plan = { _ in .delete },
                        requested: @escaping (String) -> Void = { _ in },
                        racePlan: @escaping (Race) async -> RaceDeletion.Plan? = { _ in .cancel },
                        raceRequested: @escaping (String, Int) -> Void = { _, _ in },
                        nameDeleted: @escaping () -> Void = {},
                        raceSync: RaceSyncCoordinator? = nil) -> CommunityDataDeletionRun {
        CommunityDataDeletionRun(
            store: store, defaults: d,
            moderation: CommunityModerationStore(defaults: d, myAccount: { "_me" }, notifications: NotificationCenter()),
            plan: plan,
            request: { c, _ in requested(c.id.recordName); return .sent },
            racePlan: racePlan,
            raceRequest: { r, others in raceRequested(r.recordName, others); return .sent },
            // Never the app's shared coordinator: its own, on a fake center and these defaults.
            raceSync: raceSync ?? raceCoordinator(d),
            nameDeleted: nameDeleted)
    }

    /// A race coordinator on a notification center that records, and `d`.
    private func raceCoordinator(_ d: UserDefaults,
                                 center: FakeNotificationCenter = FakeNotificationCenter(status: .provisional))
        -> RaceSyncCoordinator {
        RaceSyncCoordinator(service: RaceService.shared, steps: NoSteps(),
                            notifications: NotificationService(center: center, defaults: d), defaults: d)
    }

    /// A valid Race record named `name`.
    private func raceRecord(_ name: String, start: Date = Date().addingTimeInterval(7_200)) -> CKRecord {
        let made = Race.newRecord(title: "Office race", emoji: "🏁", targetSteps: 20_000, startDate: start,
                                  endDate: start.addingTimeInterval(3 * 86_400), authorName: "BraveOtter42")
        let r = CKRecord(recordType: Race.recordType, recordID: CKRecord.ID(recordName: name))
        for key in made.allKeys() { r[key] = made[key] }
        return r
    }

    // MARK: Behaviour

    @Test("Deletes every type's records found by creator, in order, and reports counts")
    func deletesEverything() async {
        let store = FakeStore()
        store.byType = [
            "CommunityVote": [record("CommunityVote", "vote.p1._me")],
            "WocketAchievement": [record("WocketAchievement", "post1")],
            "SharedRoute": [record("SharedRoute", "route1"), record("SharedRoute", "route2")],
            "ChallengeEntry": [record("ChallengeEntry", "entry1")],
            "Challenge": [challenge("ch1")],
            "CommunityName": [record("CommunityName", "name.mistyoak42")]
        ]
        var progress: [CommunityDataKind] = []
        var nameGone = 0
        let report = await runner(store, defaults(), nameDeleted: { nameGone += 1 }).run { progress.append($0) }
        #expect(progress == CommunityDataDeletion.kinds)
        #expect(store.deleted == ["vote.p1._me", "post1", "route1", "route2", "entry1", "ch1", "name.mistyoak42"])
        #expect(report.results.map(\.deleted) == [1, 1, 2, 1, 0, 0, 1, 0, 1])
        #expect(!report.hasFailures)
        #expect(nameGone == 1, "the name claim is forgotten so the next post claims a new one")
    }

    @Test("Records this phone remembers are deleted even when the creator query fails, and the failure is said")
    func rememberedWhenQueryFails() async {
        let d = defaults()
        d.set(["route1"], forKey: CommunityRouteService.publishedKey)
        d.set(["c1": "entry1"], forKey: ChallengeService.joinedKey)
        d.set(["post9"], forKey: AchievementFeedService.likedKey)
        d.set(["route7"], forKey: CommunityRouteService.votedKey)
        d.set("MistyOak42", forKey: CommunityNameService.claimedKey)
        d.set("_me", forKey: CommunityNameService.claimedOwnerKey)
        let store = FakeStore()
        for kind in CommunityDataDeletion.kinds { store.queryErrors[kind.recordType] = CKError(.invalidArguments) }
        let report = await runner(store, d).run()
        #expect(store.deleted == ["vote.post9._me", "vote.route7._me", "route1", "entry1", "name.mistyoak42"])
        #expect(report.results.allSatisfy { $0.failures.count == 1 })
        #expect(report.hasFailures)
        #expect(d.stringArray(forKey: CommunityRouteService.publishedKey) == [])
        #expect((d.dictionary(forKey: ChallengeService.joinedKey) as? [String: String]) == [:])
        #expect(d.stringArray(forKey: CommunityRouteService.votedKey) == [], "a deleted vote must not read as voted")
        #expect(d.stringArray(forKey: AchievementFeedService.likedKey) == [])
        #expect(StreakStore.wockettsGiven(defaults: d) == 1, "the Wockett Giver badge keeps the count it reached")
        #expect(report.account == "_me", "the support email can carry the account ID")
        #expect(report.results.first?.failures == [
            "Couldn't look them all up (iCloud can't look these up yet. Email us and we'll remove them.) Any this iPhone remembers were still deleted."])
        #expect(d.bool(forKey: UnsentVoteCatchUp.doneKey), "the catch-up must never re-send deleted votes")
    }

    @Test("A challenge others joined is asked for, not deleted")
    func challengeWithOthers() async {
        let store = FakeStore()
        store.byType = ["Challenge": [challenge("solo"), challenge("shared")]]
        var asked: [String] = []
        let report = await runner(store, defaults(),
                                  plan: { $0.id.recordName == "shared" ? .request(others: 2) : .delete },
                                  requested: { asked.append($0) }).run()
        #expect(store.deleted == ["solo"])
        #expect(asked == ["shared"])
        let challenges = report.results.first { $0.kind == .challenges }
        #expect(challenges?.deleted == 1)
        #expect(challenges?.requested == 1)
    }

    @Test("A challenge this version can't read is kept and reported, never deleted blind")
    func unreadableChallengeKept() async {
        let store = FakeStore()
        store.byType = ["Challenge": [record("Challenge", "future", ["goalType": "elevation" as CKRecordValue])]]
        let report = await runner(store, defaults(), plan: { _ in .delete }).run()
        #expect(store.deleted.isEmpty)
        let challenges = report.results.first { $0.kind == .challenges }
        #expect(challenges?.deleted == 0)
        #expect(challenges?.failures.count == 1)
    }

    @Test("Only the marks of votes actually deleted are cleared")
    func onlyDeletedMarksCleared() async {
        let d = defaults()
        d.set(["p1", "p2"], forKey: AchievementFeedService.likedKey)
        let store = FakeStore()
        store.deleteErrors = ["vote.p2._me": CKError(.networkFailure)]
        _ = await runner(store, d).run()
        #expect(d.stringArray(forKey: AchievementFeedService.likedKey) == ["p2"])
    }

    @Test("A record that won't delete is reported, and the rest still go")
    func partialFailure() async {
        let store = FakeStore()
        store.byType = ["SharedRoute": [record("SharedRoute", "ok"), record("SharedRoute", "stuck")]]
        store.deleteErrors = ["stuck": CKError(.networkFailure)]
        let report = await runner(store, defaults()).run()
        let routes = report.results.first { $0.kind == .routes }
        #expect(routes?.deleted == 1)
        #expect(routes?.failures == ["Couldn't reach iCloud. Check your connection and try again."])
        #expect(report.hasFailures)
    }

    @Test("Signed out of iCloud: nothing runs and it says to sign in")
    func signedOut() async {
        let store = FakeStore()
        store.userError = CKError(.notAuthenticated)
        let report = await runner(store, defaults()).run()
        #expect(report.stopped == CommunityDataDeletion.signInMessage)
        #expect(report.results.isEmpty)
        #expect(store.deleted.isEmpty)
    }

    @Test("A remembered vote that was never saved isn't counted as deleted")
    func unsavedVoteNotCounted() async {
        let d = defaults()
        d.set(["post9"], forKey: AchievementFeedService.likedKey)
        let store = FakeStore()
        store.deleteErrors = ["vote.post9._me": CKError(.unknownItem)]
        let report = await runner(store, d).run()
        let votes = report.results.first { $0.kind == .votes }
        #expect(votes?.deleted == 0)
        #expect(votes?.failures == [])
        #expect(votes?.summary == "nothing to delete")
    }

    @Test("The support email carries the account ID a moderator needs")
    func supportEmail() throws {
        let url = try #require(CommunityDataDeletion.supportMailURL(account: "_abc123"))
        let text = try #require(url.absoluteString.removingPercentEncoding)
        #expect(text.hasPrefix("mailto:support@wockett.app"))
        #expect(text.contains("My identifier: _abc123"))
    }

    // MARK: Races (slice R2)

    @Test("A race not started is deleted; one others are racing in files the owner request and is kept")
    func racesSortedByPlan() async {
        let store = FakeStore()
        store.byType = ["Race": [raceRecord("upcoming"), raceRecord("solo"), raceRecord("shared")]]
        var asked: [String: Int] = [:]
        let plans: [String: RaceDeletion.Plan] = ["upcoming": .cancel, "solo": .delete, "shared": .request(others: 2)]
        let report = await runner(store, defaults(), racePlan: { plans[$0.recordName] },
                                  raceRequested: { asked[$0] = $1 }).run()
        #expect(store.deleted == ["upcoming", "solo"])
        #expect(asked == ["shared": 2])
        let races = report.results.first { $0.kind == .races }
        #expect(races?.deleted == 2)
        #expect(races?.requested == 1)
        #expect(races?.failures == [])
    }

    @Test("A race whose racers couldn't be checked is kept and the failure said")
    func raceCheckFailedKept() async {
        let store = FakeStore()
        store.byType = ["Race": [raceRecord("unchecked")]]
        var asked = 0
        let report = await runner(store, defaults(), racePlan: { _ in nil }, raceRequested: { _, _ in asked += 1 }).run()
        #expect(store.deleted.isEmpty)
        #expect(asked == 0)
        let races = report.results.first { $0.kind == .races }
        #expect(races?.deleted == 0)
        #expect(races?.failures.count == 1)
        #expect(report.hasFailures)
    }

    private struct NoSteps: RaceStepSource {
        func stepBuckets(from start: Date, to end: Date) async throws -> [StepBucket] { [] }
    }

    @Test("Deleting community data forgets every race's stored standings, mutes and scheduled pings")
    func forgetsRacePingsAndStandings() async throws {
        let d = defaults()
        let center = FakeNotificationCenter(status: .provisional)
        let coordinator = raceCoordinator(d, center: center)
        let race = try #require(Race(record: raceRecord("joined"), creator: CKRecord.ID(recordName: "_me")))
        await coordinator.didJoin(race)
        coordinator.settings.setMuted(true, raceRecordName: "joined")
        #expect(center.added.contains { $0.identifier == NotificationKind.race(.start, "joined").identifier })
        let mark = center.removedPending.count
        _ = await runner(FakeStore(), d, raceSync: coordinator).run()
        let removed = center.removedPending.dropFirst(mark).flatMap { $0 }
        #expect(removed.contains(NotificationKind.race(.start, "joined").identifier))
        #expect(removed.contains(NotificationKind.race(.endingSoon, "joined").identifier))
        #expect(coordinator.memory.records.isEmpty)
        #expect(!coordinator.isMuted(raceRecordName: "joined"))
    }

    @Test("Race pokes (R6): found by creator and as remembered, deleted, and the phone forgets every race's pokes")
    func racePokesDeletedAndForgotten() async throws {
        let d = defaults()
        let state = ["joined": RacePokeRaceState(checked: true, sent: [
            RacePokeSent(recordName: "sent1", toEntryRecordName: "e", at: Date())])]
        d.set(try JSONEncoder().encode(state), forKey: RacePokeService.statesKey)
        let coordinator = raceCoordinator(d)
        let pokes = RacePokeService(store: InMemoryRacePokeStore(), isMine: { _ in false },
                                    ensureCanPost: {}, defaults: d)
        coordinator.pokes = pokes
        pokes.setMuted(true, raceRecordName: "joined")
        #expect(pokes.states["joined"] != nil)
        let store = FakeStore()
        store.byType = ["RacePoke": [record("RacePoke", "found1", [:])]]
        let report = await runner(store, d, raceSync: coordinator).run()
        #expect(Set(store.deleted).isSuperset(of: ["found1", "sent1"]))
        #expect(report.results.first { $0.kind == .racePokes }?.deleted == 2)
        #expect(!pokes.isMuted(raceRecordName: "joined"))
        #expect(pokes.states.isEmpty)
    }

    @Test("Remembered race entries are deleted even when the creator query fails, and only those are forgotten")
    func rememberedRaceEntries() async {
        let d = defaults()
        d.set(["r1": "re1", "r2": "re2"], forKey: RaceService.joinedKey)
        let store = FakeStore()
        store.queryErrors["RaceEntry"] = CKError(.invalidArguments)
        store.deleteErrors = ["re2": CKError(.networkFailure)]
        let report = await runner(store, d).run()
        #expect(store.deleted == ["re1"])
        let entries = report.results.first { $0.kind == .raceEntries }
        #expect(entries?.deleted == 1)
        #expect((d.dictionary(forKey: RaceService.joinedKey) as? [String: String]) == ["r2": "re2"],
                "the race whose entry is gone is forgotten; the one that failed is still remembered")
    }

    @Test("The let-go list is cleared when race entries are gone, and kept when their lookup failed")
    func letGoList() async {
        let cleared = defaults()
        cleared.set(["r9": Date()], forKey: RaceService.letGoKey)
        _ = await runner(FakeStore(), cleared).run()
        #expect(cleared.object(forKey: RaceService.letGoKey) == nil)

        let kept = defaults()
        kept.set(["r9": Date()], forKey: RaceService.letGoKey)
        let store = FakeStore()
        store.queryErrors["RaceEntry"] = CKError(.invalidArguments)
        _ = await runner(store, kept).run()
        #expect(kept.dictionary(forKey: RaceService.letGoKey)?.keys.sorted() == ["r9"])
    }

    @Test("Race entries found by creator are deleted and the joined races forgotten")
    func raceEntriesForgotten() async {
        let d = defaults()
        d.set(["r1": "re1"], forKey: RaceService.joinedKey)
        let store = FakeStore()
        store.byType = ["RaceEntry": [record("RaceEntry", "re1")]]
        _ = await runner(store, d).run()
        #expect(store.deleted == ["re1"], "found and remembered is one delete, not two")
        #expect((d.dictionary(forKey: RaceService.joinedKey) as? [String: String]) == [:])
    }

    @Test("Race labels, celebrations and rematches kept on this phone are cleared, and the confirmation says so")
    func raceMemoryCleared() async {
        let d = defaults()
        RaceLabelStore(defaults: d).setLabel("Sam from work", for: "_ann")
        let memory = RaceFinishMemory(defaults: d)
        memory.markCelebrated("r1")
        memory.setRematch("r2", of: "r1")
        _ = await runner(FakeStore(), d).run()
        #expect(d.object(forKey: RaceLabelStore.key) == nil)
        #expect(d.object(forKey: RaceFinishMemory.celebratedKey) == nil)
        #expect(d.object(forKey: RaceFinishMemory.rematchKey) == nil)
        #expect(!memory.hasCelebrated("r1") && memory.rematch(of: "r1") == nil)
        #expect(RaceLabelStore(defaults: d).label(for: "_ann") == nil)
        #expect(CommunityDataDeletion.confirmMessage.contains("Race labels and finishes kept on this iPhone are deleted."))
    }

    @Test("RaceDeletion.plan: an entry of unknown account, or a racer who left, counts as someone else's")
    func racePlanUnknownAndLeft() throws {
        let start = Date(timeIntervalSince1970: 2_000_000_000)
        let race = try #require(Race(record: raceRecord("planned", start: start), creator: CKRecord.ID(recordName: "_me")))
        let after = start.addingTimeInterval(3_600)
        let moderation = CommunityModerationStore(defaults: defaults(), myAccount: { "_me" },
                                                  notifications: NotificationCenter())
        func entry(_ name: String, creator: String?, leftAt: Date? = nil) throws -> RaceEntry {
            let r = RaceEntry.newRecord(raceRecordName: "planned", displayName: "Racer", emoji: "🐕", now: start)
            let named = CKRecord(recordType: RaceEntry.recordType, recordID: CKRecord.ID(recordName: name))
            for key in r.allKeys() { named[key] = r[key] }
            if let leftAt { named["leftAt"] = leftAt }
            return try #require(RaceEntry(record: named, race: race, now: after,
                                          creator: creator.map { CKRecord.ID(recordName: $0) }, createdAt: start))
        }
        let mine = try entry("e-me", creator: "_me")
        let isMine: (RaceEntry) -> Bool = { moderation.isMine($0.author) }
        #expect(RaceDeletion.plan(race: race, entries: [mine], isMine: isMine, now: after) == .delete)
        #expect(RaceDeletion.plan(race: race, entries: [mine, try entry("e-unknown", creator: nil)],
                                  isMine: isMine, now: after) == .request(others: 1),
                "when in doubt, ask rather than delete")
        #expect(RaceDeletion.plan(race: race, entries: [mine, try entry("e-left", creator: "_them", leftAt: start)],
                                  isMine: isMine, now: after) == .request(others: 1),
                "a racer who left keeps their result in the standings")
        #expect(RaceDeletion.plan(race: race, entries: [mine, try entry("e-unknown", creator: nil)],
                                  isMine: isMine, now: start.addingTimeInterval(-60)) == .cancel)
    }

    /// Races R5: the run itself (not just `RacePhoneData`) clears the race
    /// history, and the coordinator's `forgetAll()` still finds the race's
    /// scheduled pings to cancel: the history clear never wipes its memory.
    @Test("Deleting community data clears the race history and still cancels scheduled race pings")
    func clearsRaceHistoryAndCancelsRacePings() async throws {
        let d = defaults()
        let center = FakeNotificationCenter(status: .provisional)
        let coordinator = raceCoordinator(d, center: center)
        let race = try #require(Race(record: raceRecord("joinedR5"), creator: CKRecord.ID(recordName: "_me")))
        await coordinator.didJoin(race)
        coordinator.settings.setMuted(true, raceRecordName: "joinedR5")
        let start = NotificationKind.race(.start, "joinedR5").identifier
        #expect(center.added.contains { $0.identifier == start })
        let history = RaceHistoryStore(defaults: d)
        history.replaceAll([RaceHistoryEntry(raceRecordName: "past", title: "Race", emoji: "🏁", targetSteps: 20_000,
                                             endedAt: Date(), myPlace: 1, racerCount: 2, opponents: [],
                                             marginSteps: nil, marginTime: nil, trailedByAFifth: false)])
        d.set(["joinedR5"], forKey: RaceHistoryStore.trailedKey)
        let mark = center.removedPending.count

        var run = runner(FakeStore(), d)
        run.raceSync = coordinator
        _ = await run.run()

        let removed = center.removedPending.dropFirst(mark).flatMap { $0 }
        #expect(removed.contains(start), "the scheduled ping is cancelled")
        #expect(coordinator.memory.records.isEmpty && !coordinator.isMuted(raceRecordName: "joinedR5"))
        #expect(history.entries.isEmpty && d.object(forKey: RaceHistoryStore.key) == nil)
        #expect(d.object(forKey: RaceHistoryStore.trailedKey) == nil)
    }
}
