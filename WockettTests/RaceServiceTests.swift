import Testing
import CloudKit
import Foundation
@testable import PoCSquat

/// Races R1: `RaceService` on the in-memory store. A suspended account can't
/// create or join, a hidden race or racer is not returned, joining follows
/// the join window, and the phone remembers only record names.
@MainActor
struct RaceServiceTests {

    private let now = Date(timeIntervalSince1970: 2_000_000_000)
    private let hour: TimeInterval = 3_600

    private final class NoSuspensions: CommunitySuspensionStore {
        var list: [Suspension] = []
        func suspensions() async throws -> [Suspension] { list }
    }

    private struct Harness {
        let service: RaceService
        let store: InMemoryRaceRecordStore
        let moderation: CommunityModerationStore
        let defaults: UserDefaults
    }

    private static func freshDefaults() -> UserDefaults {
        let name = "RaceServiceTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name) ?? .standard
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    /// `account` is who this phone is signed in as; `suspended` lists accounts
    /// a moderator suspended.
    private func harness(account: String = "_me", suspended: [String] = [],
                         store: InMemoryRaceRecordStore? = nil, clock: Date = .distantFuture) -> Harness {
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
        let service = RaceService(store: store, suspensions: suspensionService, moderation: moderation,
                                  claimName: { "BraveOtter42" }, defaults: defaults, clock: { clock })
        return Harness(service: service, store: store, moderation: moderation, defaults: defaults)
    }

    private func draft(startIn: TimeInterval = 2 * 3_600) -> RaceDraft {
        RaceDraft(title: "Office race", emoji: "🏁", preset: .weekendRace, startDate: now.addingTimeInterval(startIn))
    }

    /// A race someone else made, already in the store.
    private func othersRace(in store: InMemoryRaceRecordStore, startIn: TimeInterval = 2 * 3_600,
                            racers: Int = 1) throws -> Race {
        let start = now.addingTimeInterval(startIn)
        let record = Race.newRecord(title: "Their race", emoji: "🏁", targetSteps: 20_000, startDate: start,
                                    endDate: start.addingTimeInterval(3 * 86_400), authorName: "CalmHeron31")
        store.insert(record, creator: "_them")
        let race = try #require(Race(record: record, creator: CKRecord.ID(recordName: "_them")))
        for index in 0..<racers {
            store.insert(RaceEntry.newRecord(raceRecordName: race.recordName, displayName: "Racer\(index)",
                                             emoji: "🐕", now: now), creator: "_racer\(index)")
        }
        return race
    }

    // MARK: Create

    @Test func createMakesTheRaceAndTheCreatorsEntry() async throws {
        let h = harness()
        let (race, entry) = try await h.service.createRace(draft(), racerEmoji: "🦦", calendar: .current, now: now)
        #expect(race.targetSteps == 20_000)
        #expect(race.endDate == Calendar.current.date(byAdding: .day, value: 3, to: race.startDate))
        #expect(race.authorName == "BraveOtter42")
        #expect(entry.raceRecordName == race.recordName && entry.displayName == "BraveOtter42")
        #expect(entry.emoji == "🦦" && entry.steps == 0 && entry.syncedAt == now)
        #expect(h.store.recordNames == [race.recordName, entry.id.recordName])
        #expect(h.service.joinedRaceNames == [race.recordName])
        #expect(h.service.isMine(entry))
        // Only record names are kept on the phone.
        let stored = h.defaults.dictionary(forKey: RaceService.joinedKey) as? [String: String]
        #expect(stored == [race.recordName: entry.id.recordName])
    }

    @Test func createRefusesAnInvalidDraft() async {
        let h = harness()
        await #expect(throws: RaceProblem.startTooSoon) {
            _ = try await h.service.createRace(draft(startIn: 60), racerEmoji: "🦦", calendar: .current, now: now)
        }
        await #expect(throws: RaceProblem.emojiInvalid) {
            _ = try await h.service.createRace(draft(), racerEmoji: "no", calendar: .current, now: now)
        }
        #expect(h.store.recordNames.isEmpty)
    }

    /// A5: if the creator's entry can't be saved, the race is deleted too.
    @Test func createIsAllOrNothing() async {
        let h = harness()
        h.store.saveFailure = { $0.recordType == RaceEntry.recordType ? CKError(.networkFailure) : nil }
        await #expect(throws: CKError.self) {
            _ = try await h.service.createRace(draft(), racerEmoji: "🦦", calendar: .current, now: now)
        }
        #expect(h.store.recordNames.isEmpty)
        #expect(h.service.joinedRaceNames.isEmpty)
    }

    @Test func suspendedAccountCannotCreate() async {
        let h = harness(suspended: ["_me"])
        await #expect(throws: CommunityAccessError.suspended(until: nil)) {
            _ = try await h.service.createRace(draft(), racerEmoji: "🦦", calendar: .current, now: now)
        }
        #expect(h.store.recordNames.isEmpty)
    }

    // MARK: Fetch

    @Test func fetchRaceByRecordName() async throws {
        let h = harness()
        let race = try othersRace(in: h.store)
        #expect(try await h.service.fetchRace(recordName: race.recordName) == race)
        #expect(try await h.service.fetchRace(recordName: "missing") == nil)
        // A name a link can't carry is refused before any fetch, even if a record has it.
        let odd = Race.newRecord(title: "Odd", emoji: "🏁", targetSteps: 20_000, startDate: race.startDate,
                                 endDate: race.endDate, authorName: "CalmHeron31")
        let oddName = CKRecord(recordType: Race.recordType, recordID: CKRecord.ID(recordName: "bad name/.."))
        for key in odd.allKeys() { oddName[key] = odd[key] }
        h.store.insert(oddName, creator: "_them")
        #expect(try await h.service.fetchRace(recordName: "bad name/..") == nil)
    }

    @Test func hiddenRaceIsNotReturned() async throws {
        let h = harness()
        let race = try othersRace(in: h.store)
        h.moderation.block(race.author)
        #expect(try await h.service.fetchRace(recordName: race.recordName) == nil)

        let reported = harness()
        let other = try othersRace(in: reported.store)
        reported.moderation.report(other.id)
        #expect(try await reported.service.fetchRace(recordName: other.recordName) == nil)
    }

    @Test func raceBySuspendedCreatorIsNotReturned() async throws {
        let h = harness(suspended: ["_them"])
        let race = try othersRace(in: h.store)
        #expect(try await h.service.fetchRace(recordName: race.recordName) == nil)
    }

    @Test func invalidRaceRecordIsNotReturned() async throws {
        let h = harness()
        let record = Race.newRecord(title: "Too big", emoji: "🏁", targetSteps: 900_000, startDate: now,
                                    endDate: now.addingTimeInterval(86_400), authorName: "CalmHeron31")
        h.store.insert(record, creator: "_them")
        #expect(try await h.service.fetchRace(recordName: record.recordID.recordName) == nil)
    }

    /// A2: hidden racers come back flagged, so every viewer counts the same
    /// racers; tampered entries are still dropped.
    @Test func entriesFlagHiddenOnesAndDropTamperedOnes() async throws {
        let h = harness(suspended: ["_racer1"])
        let race = try othersRace(in: h.store, racers: 3)
        let tampered = RaceEntry.newRecord(raceRecordName: race.recordName, displayName: "Cheat", emoji: "🐕", now: now)
        tampered["steps"] = 5_000_000
        h.store.insert(tampered, creator: "_cheat")
        h.moderation.block(CommunityAuthor(name: "Racer2", account: "_racer2"))
        let entries = try await h.service.fetchEntries(for: race, now: now)
        #expect(entries.map(\.displayName) == ["Racer0", "Racer1", "Racer2"])
        #expect(entries.map(\.isHidden) == [false, true, true])
    }

    /// A4: readers take one entry per account and only the first 8 racers.
    @Test func entriesAreTheRoster() async throws {
        let h = harness()
        let race = try othersRace(in: h.store, racers: 8)
        let late = RaceEntry.newRecord(raceRecordName: race.recordName, displayName: "Late", emoji: "🐕", now: now)
        h.store.insert(late, creator: "_late")
        let again = RaceEntry.newRecord(raceRecordName: race.recordName, displayName: "Racer0", emoji: "🐕",
                                        now: now.addingTimeInterval(60))
        h.store.insert(again, creator: "_racer0")
        let entries = try await h.service.fetchEntries(for: race, now: now.addingTimeInterval(60))
        #expect(entries.count == 8)
        #expect(!entries.map(\.displayName).contains("Late"))
        #expect(entries.filter { $0.account == "_racer0" }.map(\.id) == [again.recordID])
    }

    // MARK: Join

    @Test func joinAddsMyEntry() async throws {
        let h = harness()
        let race = try othersRace(in: h.store)
        let entry = try await h.service.join(race, emoji: "🦊", now: now)
        #expect(entry.displayName == "BraveOtter42" && entry.emoji == "🦊")
        #expect(h.service.joinedRaceNames == [race.recordName])
        let entries = try await h.service.fetchEntries(for: race, now: now)
        #expect(entries.count == 2)
        #expect(entries.filter(h.service.isMine).map(\.id) == [entry.id])
    }

    @Test func suspendedAccountCannotJoin() async throws {
        let h = harness(suspended: ["_me"])
        let race = try othersRace(in: h.store)
        await #expect(throws: CommunityAccessError.suspended(until: nil)) {
            _ = try await h.service.join(race, emoji: "🦊", now: now)
        }
        #expect(h.service.joinedRaceNames.isEmpty)
    }

    @Test func joinRefusals() async throws {
        let h = harness()
        let full = try othersRace(in: h.store, racers: 8)
        await #expect(throws: RaceJoinRefusal.full) { _ = try await h.service.join(full, emoji: "🦊", now: now) }

        let started = try othersRace(in: h.store, startIn: -36 * hour)
        await #expect(throws: RaceJoinRefusal.pastHalfway) {
            _ = try await h.service.join(started, emoji: "🦊", now: now)
        }

        let open = try othersRace(in: h.store)
        _ = try await h.service.join(open, emoji: "🦊", now: now)
        await #expect(throws: RaceJoinRefusal.alreadyJoined) {
            _ = try await h.service.join(open, emoji: "🦊", now: now)
        }
    }

    /// A4: a second entry by one account takes no second place.
    @Test func joinCountsOneEntryPerAccount() async throws {
        let h = harness()
        let race = try othersRace(in: h.store, racers: 7)
        h.store.insert(RaceEntry.newRecord(raceRecordName: race.recordName, displayName: "Racer0",
                                           emoji: "🐕", now: now), creator: "_racer0")
        let entry = try await h.service.join(race, emoji: "🦊", now: now)
        #expect(try await h.service.fetchEntries(for: race, now: now).map(\.id).contains(entry.id))
    }

    /// The account's entry made on another phone (not in this phone's list)
    /// still counts as already joined.
    @Test func entryFromAnotherDeviceCountsAsJoined() async throws {
        let h = harness()
        let race = try othersRace(in: h.store)
        h.store.insert(RaceEntry.newRecord(raceRecordName: race.recordName, displayName: "BraveOtter42",
                                           emoji: "🐕", now: now), creator: "_me")
        await #expect(throws: RaceJoinRefusal.alreadyJoined) {
            _ = try await h.service.join(race, emoji: "🦊", now: now)
        }
    }

    // MARK: Update and leave

    @Test func updateMyEntry() async throws {
        let h = harness()
        let race = try othersRace(in: h.store, startIn: -6 * hour)
        let mine = try await h.service.join(race, emoji: "🦊", now: now.addingTimeInterval(-6 * hour + 60))
        let finished = now.addingTimeInterval(-60)
        let updated = try #require(try await h.service.updateMyEntry(in: race, steps: 21_000, finishedAt: finished,
                                                                    syncedAt: now, now: now))
        #expect(updated.id == mine.id && updated.steps == 21_000 && updated.finishedAt == finished)
    }

    /// A1: before the start, leaving deletes the entry.
    @Test func leaveBeforeTheStartDeletes() async throws {
        let h = harness()
        let race = try othersRace(in: h.store)
        let mine = try await h.service.join(race, emoji: "🦊", now: now)
        try await h.service.leave(race, now: race.startDate.addingTimeInterval(-1))
        #expect(!h.store.recordNames.contains(mine.id.recordName))
        #expect(h.service.joinedRaceNames.isEmpty)
    }

    /// A1: from the start on, leaving marks the entry left; it stays in the
    /// race with its steps, and this phone stops syncing it.
    @Test func leaveAfterTheStartKeepsTheEntry() async throws {
        let h = harness()
        let race = try othersRace(in: h.store, startIn: -hour)
        _ = try await h.service.join(race, emoji: "🦊", now: now)
        _ = try await h.service.updateMyEntry(in: race, steps: 4_000, finishedAt: nil, syncedAt: now, now: now)
        try await h.service.leave(race, now: race.startDate)
        #expect(h.service.joinedRaceNames.isEmpty)
        let entries = try await h.service.fetchEntries(for: race, now: now)
        let mine = try #require(entries.first(where: h.service.isMine))
        #expect(mine.leftAt == race.startDate && mine.steps == 4_000)
        #expect(entries.count == 2, "the race is still contested")
        #expect(try await h.service.updateMyEntry(in: race, steps: 9_000, finishedAt: nil, syncedAt: now, now: now)
                == nil, "a left entry is not adopted or synced")
        #expect(try await h.service.fetchEntries(for: race, now: now).first(where: h.service.isMine)?.steps == 4_000)
        #expect(h.service.joinedRaceNames.isEmpty)
    }

    /// Leaving after the deadline touches nothing; this phone lets go.
    @Test func leaveAfterTheDeadlineOnlyForgets() async throws {
        let h = harness()
        let race = try othersRace(in: h.store, startIn: -hour)
        let mine = try await h.service.join(race, emoji: "🦊", now: now)
        let later = race.endDate.addingTimeInterval(2 * hour)
        try await h.service.leave(race, now: later)
        #expect(h.service.joinedRaceNames.isEmpty)
        let record = try #require(try await h.store.fetch(recordName: mine.id.recordName))
        #expect(record.record["leftAt"] == nil)
    }

    /// A race left after its deadline stays gone: the entry is not marked left,
    /// so without the let-go list `restoreJoins` (once per launch) brought it
    /// back, and the next sync adopted and uploaded it again.
    @Test func aRaceLeftAfterTheDeadlineDoesNotComeBack() async throws {
        let h = harness()
        let race = try othersRace(in: h.store, startIn: -hour)
        let mine = try await h.service.join(race, emoji: "🦊", now: now)
        let later = race.endDate.addingTimeInterval(2 * hour)
        try await h.service.leave(race, now: later)
        try await h.service.restoreJoins()
        #expect(h.service.joinedRaceNames.isEmpty)
        let updated = try await h.service.updateMyEntry(in: race, steps: 9_000, finishedAt: nil,
                                                        syncedAt: later, now: later)
        #expect(updated == nil)
        #expect(h.service.joinedRaceNames.isEmpty)
        let record = try #require(try await h.store.fetch(recordName: mine.id.recordName))
        #expect(record.record["steps"] as? Int == 0)
        // Data deletion's cleanup forgets the list with everything else.
        RaceService.forgetLetGo(in: h.defaults)
        try await h.service.restoreJoins()
        #expect(h.service.joinedRaceNames == [race.recordName])
    }

    /// Left with a clock that was ahead: while the race is really still
    /// running, the next update takes the entry back.
    @Test func aRaceLetGoByAWrongClockIsTakenBackWhileRunning() async throws {
        let h = harness(clock: now)   // the clock is right again
        let race = try othersRace(in: h.store, startIn: -hour)
        _ = try await h.service.join(race, emoji: "🦊", now: now)
        try await h.service.leave(race, now: race.endDate.addingTimeInterval(hour))
        // What the app does: the Races list restores, then syncs what is joined.
        try await h.service.restoreJoins()
        #expect(h.service.joinedRaceNames == [race.recordName])
        h.service.forgetJoin(raceRecordName: race.recordName)
        let updated = try await h.service.updateMyEntry(in: race, steps: 4_000, finishedAt: nil,
                                                        syncedAt: now, now: now)
        #expect(updated?.steps == 4_000)
        #expect(h.service.joinedRaceNames == [race.recordName])
    }

    /// Other races of mine still come back after one was let go.
    @Test func restoreKeepsRacesNotLetGo() async throws {
        let h = harness()
        let ended = try othersRace(in: h.store, startIn: -hour)
        _ = try await h.service.join(ended, emoji: "🦊", now: now)
        let running = try othersRace(in: h.store, startIn: -hour)
        _ = try await h.service.join(running, emoji: "🦊", now: now)
        try await h.service.leave(ended, now: ended.endDate.addingTimeInterval(hour))
        h.service.forgetJoin(raceRecordName: running.recordName)   // as after a reinstall
        try await h.service.restoreJoins()
        #expect(h.service.joinedRaceNames == [running.recordName])
    }

    /// The remembered entry was left on another phone: no write, forgotten.
    @Test func updateStopsForAnEntryLeftElsewhere() async throws {
        let h = harness()
        let race = try othersRace(in: h.store, startIn: -hour)
        let mine = try await h.service.join(race, emoji: "🦊", now: now)
        let stored = try #require(try await h.store.fetch(recordName: mine.id.recordName))
        _ = try await h.store.save(RaceEntry.left(stored.record, at: now))
        #expect(try await h.service.updateMyEntry(in: race, steps: 7_000, finishedAt: nil, syncedAt: now, now: now)
                == nil)
        #expect(h.service.joinedRaceNames.isEmpty)
        let after = try #require(try await h.store.fetch(recordName: mine.id.recordName))
        #expect(after.record["steps"] as? Int == 0)
    }

    /// A race holding 200 entry records (a flood) takes no one else.
    @Test func joinRefusesAFloodedRace() async throws {
        let h = harness()
        let race = try othersRace(in: h.store, racers: 1)
        for index in 0..<(RaceRules.maxEntriesRead - 1) {
            let junk = RaceEntry.newRecord(raceRecordName: race.recordName, displayName: "Junk", emoji: "🐕", now: now)
            junk["steps"] = -1 - index
            h.store.insert(junk, creator: "_junk\(index)")
        }
        await #expect(throws: RaceJoinRefusal.full) { _ = try await h.service.join(race, emoji: "🦊", now: now) }
        let fewer = try othersRace(in: h.store, racers: 1)
        for index in 0..<(RaceRules.maxEntriesRead - 2) {
            let junk = RaceEntry.newRecord(raceRecordName: fewer.recordName, displayName: "Junk", emoji: "🐕", now: now)
            junk["steps"] = -1
            h.store.insert(junk, creator: "_junk\(index)")
        }
        _ = try await h.service.join(fewer, emoji: "🦊", now: now)
    }

    /// The fake, like CloudKit, returns the oldest 200.
    @Test func entriesAreReadOldestFirst() async throws {
        let store = InMemoryRaceRecordStore()
        for index in 0..<(RaceRules.maxEntriesRead + 1) {
            store.insert(RaceEntry.newRecord(raceRecordName: "r", displayName: "R\(index)", emoji: "🐕", now: now),
                         creator: "_r\(index)")
        }
        let read = try await store.entries(raceRecordName: "r")
        #expect(read.count == RaceRules.maxEntriesRead)
        #expect(!read.contains { $0.record["displayName"] as? String == "R\(RaceRules.maxEntriesRead)" })
    }

    /// A3: with nothing remembered (a reinstall, a second phone), update and
    /// leave find this account's entry among the race's and adopt it.
    @Test func updateAdoptsMyEntryFromAnotherPhone() async throws {
        let h = harness()
        let race = try othersRace(in: h.store, startIn: -hour)
        let elsewhere = RaceEntry.newRecord(raceRecordName: race.recordName, displayName: "BraveOtter42",
                                            emoji: "🐕", now: now)
        h.store.insert(elsewhere, creator: "_me")
        #expect(h.service.joinedRaceNames.isEmpty)
        let updated = try #require(try await h.service.updateMyEntry(in: race, steps: 3_000, finishedAt: nil,
                                                                    syncedAt: now, now: now))
        #expect(updated.id == elsewhere.recordID && updated.steps == 3_000)
        #expect(h.service.joinedRaceNames == [race.recordName])

        let leaver = harness(store: h.store)
        try await leaver.service.leave(race, now: now)
        #expect(h.store.recordNames.contains(elsewhere.recordID.recordName))
        let left = try await h.service.fetchEntries(for: race, now: now).first { $0.id == elsewhere.recordID }
        #expect(left?.hasLeft == true)
    }

    /// A3: `restoreJoins` remembers the races of this account's entries, not
    /// left ones and not other accounts'.
    @Test func restoreJoinsFindsMyEntries() async throws {
        let h = harness()
        let racing = try othersRace(in: h.store, startIn: -hour)
        let left = try othersRace(in: h.store, startIn: -hour)
        let notMine = try othersRace(in: h.store, startIn: -hour)
        let mine = RaceEntry.newRecord(raceRecordName: racing.recordName, displayName: "BraveOtter42",
                                       emoji: "🐕", now: now)
        h.store.insert(mine, creator: "_me")
        h.store.insert(RaceEntry.left(RaceEntry.newRecord(raceRecordName: left.recordName, displayName: "BraveOtter42",
                                                          emoji: "🐕", now: now), at: now), creator: "_me")
        _ = notMine
        try await h.service.restoreJoins()
        #expect(h.service.joinedRaceNames == [racing.recordName])
        let stored = h.defaults.dictionary(forKey: RaceService.joinedKey) as? [String: String]
        #expect(stored == [racing.recordName: mine.recordID.recordName])
    }

    /// `restoreJoins` picks the same one of two entries as `RaceRoster`.
    @Test func restoreJoinsPicksLikeTheRoster() async throws {
        let h = harness()
        let race = try othersRace(in: h.store, startIn: -hour)
        for (name, synced) in [("entry-b", now), ("entry-a", now), ("entry-c", now.addingTimeInterval(-60))] {
            let record = CKRecord(recordType: RaceEntry.recordType, recordID: CKRecord.ID(recordName: name))
            let fields = RaceEntry.newRecord(raceRecordName: race.recordName, displayName: "BraveOtter42",
                                             emoji: "🐕", now: synced)
            for key in fields.allKeys() { record[key] = fields[key] }
            h.store.insert(record, creator: "_me")
        }
        try await h.service.restoreJoins()
        let stored = h.defaults.dictionary(forKey: RaceService.joinedKey) as? [String: String]
        let mine = try await h.service.fetchEntries(for: race, now: now).filter { $0.account == "_me" }
        #expect(stored?[race.recordName] == "entry-a")
        #expect(mine.map(\.id.recordName) == ["entry-a"])
    }

    @Test func updateForgetsAnEntryDeletedElsewhere() async throws {
        let h = harness()
        let race = try othersRace(in: h.store, startIn: -hour)
        let mine = try await h.service.join(race, emoji: "🦊", now: now)
        try await h.store.delete(recordName: mine.id.recordName)
        #expect(try await h.service.updateMyEntry(in: race, steps: 5, finishedAt: nil, syncedAt: now, now: now) == nil)
        #expect(h.service.joinedRaceNames.isEmpty)
    }

    // MARK: Unlisted, no CloudKit under tests

    /// Races are opened only by record name: the CloudKit store has no query
    /// on the Race type, and the shared service under tests is in memory.
    @Test func noRaceListingAndNoCloudKitUnderTests() throws {
        let source = try String(contentsOf: Self.repo.appendingPathComponent(
            "PoCSquat/Services/Community/Races/RaceService.swift"), encoding: .utf8)
        #expect(!source.contains("CKQuery(recordType: Race.recordType"))
        #expect(source.contains("CKQuery(recordType: RaceEntry.recordType"))
        _ = RaceService.shared   // would trap here if it made a CKContainer without entitlements
        #expect(AppModelContainer.isRunningUnderTests)
    }

    // MARK: Delete and forget (slice R2)

    @Test func deleteRaceRemovesTheRaceAndMyEntryKeepsOthersEntriesAndForgets() async throws {
        let h = harness()
        let (race, entry) = try await h.service.createRace(draft(), racerEmoji: "🦦", calendar: .current, now: now)
        let other = RaceEntry.newRecord(raceRecordName: race.recordName, displayName: "Racer0", emoji: "🐕", now: now)
        h.store.insert(other, creator: "_racer0")
        try await h.service.deleteRace(race, now: now)
        #expect(!h.store.recordNames.contains(race.recordName))
        #expect(!h.store.recordNames.contains(entry.id.recordName))
        #expect(h.store.recordNames == [other.recordID.recordName], "someone else's entry is not this phone's to delete")
        #expect(h.service.joinedRaceNames.isEmpty)
    }

    @Test func deleteRaceThatFailsKeepsEverything() async throws {
        let h = harness()
        let (race, _) = try await h.service.createRace(draft(), racerEmoji: "🦦", calendar: .current, now: now)
        let before = h.store.recordNames
        h.store.failure = CKError(.networkUnavailable)
        await #expect(throws: CKError.self) { try await h.service.deleteRace(race, now: now) }
        h.store.failure = nil
        #expect(h.store.recordNames == before)
        #expect(h.service.joinedRaceNames == [race.recordName], "a race that wasn't deleted is still remembered")
    }

    @Test func afterTheStartDeleteRaceRefusesWhenSomeoneJoinedSinceTheLastLook() async throws {
        let h = harness()
        let (race, _) = try await h.service.createRace(draft(), racerEmoji: "🦦", calendar: .current, now: now)
        // Joined after the creator's screen last refreshed.
        h.store.insert(RaceEntry.newRecord(raceRecordName: race.recordName, displayName: "Racer0", emoji: "🐕",
                                           now: race.startDate), creator: "_racer0")
        let before = h.store.recordNames
        await #expect(throws: RaceDeletionRefusal.othersJoined(others: 1)) {
            try await h.service.deleteRace(race, now: race.startDate.addingTimeInterval(60))
        }
        #expect(h.store.recordNames == before, "nothing is deleted")
        #expect(h.service.joinedRaceNames == [race.recordName])
    }

    @Test func afterTheStartARacerWhoLeftStillBlocksDelete() async throws {
        let h = harness()
        let (race, _) = try await h.service.createRace(draft(), racerEmoji: "🦦", calendar: .current, now: now)
        let left = RaceEntry.newRecord(raceRecordName: race.recordName, displayName: "Racer0", emoji: "🐕",
                                       now: race.startDate)
        left["leftAt"] = race.startDate.addingTimeInterval(30)
        h.store.insert(left, creator: "_racer0")
        let before = h.store.recordNames
        await #expect(throws: RaceDeletionRefusal.othersJoined(others: 1)) {
            try await h.service.deleteRace(race, now: race.startDate.addingTimeInterval(60))
        }
        #expect(h.store.recordNames == before, "nothing is deleted")
    }

    @Test func afterTheStartTheCreatorAloneStillDeletes() async throws {
        let h = harness()
        let (race, _) = try await h.service.createRace(draft(), racerEmoji: "🦦", calendar: .current, now: now)
        try await h.service.deleteRace(race, now: race.startDate.addingTimeInterval(60))
        #expect(h.store.recordNames.isEmpty)
        #expect(h.service.joinedRaceNames.isEmpty)
    }

    @Test func forgetJoinTouchesOnlyThisPhone() async throws {
        let h = harness()
        let (first, _) = try await h.service.createRace(draft(), racerEmoji: "🦦", calendar: .current, now: now)
        let (second, _) = try await h.service.createRace(draft(), racerEmoji: "🦦", calendar: .current, now: now)
        let records = h.store.recordNames
        h.service.forgetJoin(raceRecordName: first.recordName)
        #expect(h.service.joinedRaceNames == [second.recordName])
        #expect(h.store.recordNames == records, "forgetting deletes nothing")
    }

    @Test func rememberedEntriesAreReadAndForgottenByEntryName() {
        let d = Self.freshDefaults()
        d.set(["r1": "e1", "r2": "e2"], forKey: RaceService.joinedKey)
        #expect(RaceService.rememberedEntryNames(in: d) == ["e1", "e2"])
        RaceService.forgetJoins(entryRecordNames: ["e1"], in: d)
        #expect(d.dictionary(forKey: RaceService.joinedKey) as? [String: String] == ["r2": "e2"])
    }

    private static var repo: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    }
}
