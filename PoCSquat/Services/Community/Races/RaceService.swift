import Foundation
import CloudKit

// Races (slice R1): the public-database side. Same patterns as
// `ChallengeService`: posting is refused for a suspended account, every read
// goes through `CommunityModerationStore.shouldHide`, and the racer's name is
// the account's claimed community name. There is no query for all races: a
// race is fetched only by the record name its link carries.

// MARK: - Store seam

/// A record and the account that created it (CloudKit's creator).
struct RaceStoredRecord {
    let record: CKRecord
    let creator: CKRecord.ID?
}

/// The CloudKit calls Races makes, behind a protocol so the rules are tested
/// without a network or an iCloud account (CI has neither).
protocol RaceRecordStore: AnyObject {
    /// Saves and returns the record as stored.
    func save(_ record: CKRecord) async throws -> RaceStoredRecord
    /// Nil when no record has that name.
    func fetch(recordName: String) async throws -> RaceStoredRecord?
    /// The entries whose `raceRecordName` is `raceRecordName`.
    func entries(raceRecordName: String) async throws -> [RaceStoredRecord]
    /// Deleting a record that is already gone is not an error.
    func delete(recordName: String) async throws
}

final class CloudKitRaceRecordStore: RaceRecordStore {
    private let db = CKContainer(identifier: WockettCloud.containerID).publicCloudDatabase

    func save(_ record: CKRecord) async throws -> RaceStoredRecord {
        let saved = try await db.save(record)
        return RaceStoredRecord(record: saved, creator: saved.creatorUserRecordID)
    }

    func fetch(recordName: String) async throws -> RaceStoredRecord? {
        do {
            let record = try await db.record(for: CKRecord.ID(recordName: recordName))
            return RaceStoredRecord(record: record, creator: record.creatorUserRecordID)
        } catch let error as CKError where error.code == .unknownItem {
            return nil
        }
    }

    func entries(raceRecordName: String) async throws -> [RaceStoredRecord] {
        let query = CKQuery(recordType: RaceEntry.recordType,
                            predicate: NSPredicate(format: "raceRecordName == %@", raceRecordName))
        // At most 8 racers; the rest of the room is for entries the reader drops.
        let (results, _) = try await db.records(matching: query, resultsLimit: 50)
        return results.compactMap { try? $0.1.get() }
            .map { RaceStoredRecord(record: $0, creator: $0.creatorUserRecordID) }
    }

    func delete(recordName: String) async throws {
        do {
            _ = try await db.deleteRecord(withID: CKRecord.ID(recordName: recordName))
        } catch let error as CKError where error.code == .unknownItem {
            return
        }
    }
}

/// Records in memory: the fake for tests, and what the app uses under unit
/// and UI tests so no `CKContainer` is made. Records it saves are created by
/// `account`; `insert` puts in records made by someone else.
final class InMemoryRaceRecordStore: RaceRecordStore {
    private var records: [String: RaceStoredRecord] = [:]
    let account: String
    /// Set to make every call fail, as an offline phone would.
    var failure: Error?

    init(account: String = "_me") {
        self.account = account
    }

    func insert(_ record: CKRecord, creator: String?) {
        records[record.recordID.recordName] = RaceStoredRecord(
            record: record, creator: creator.map { CKRecord.ID(recordName: $0) })
    }

    var recordNames: Set<String> { Set(records.keys) }

    func save(_ record: CKRecord) async throws -> RaceStoredRecord {
        if let failure { throw failure }
        let name = record.recordID.recordName
        let stored = RaceStoredRecord(record: record,
                                      creator: records[name]?.creator ?? CKRecord.ID(recordName: account))
        records[name] = stored
        return stored
    }

    func fetch(recordName: String) async throws -> RaceStoredRecord? {
        if let failure { throw failure }
        return records[recordName]
    }

    func entries(raceRecordName: String) async throws -> [RaceStoredRecord] {
        if let failure { throw failure }
        return records.values.filter {
            $0.record.recordType == RaceEntry.recordType
                && $0.record["raceRecordName"] as? String == raceRecordName
        }
    }

    func delete(recordName: String) async throws {
        if let failure { throw failure }
        records[recordName] = nil
    }
}

// MARK: - Service

/// What screens and background work call, behind a protocol so they can be
/// handed a double. `RaceService` is the implementation; on
/// `InMemoryRaceRecordStore` (the fake) it runs every rule without CloudKit.
protocol RaceServicing: AnyObject {
    /// Makes the race and the creator's entry (racer 1).
    func createRace(_ draft: RaceDraft, racerEmoji: String, calendar: Calendar, now: Date)
        async throws -> (race: Race, entry: RaceEntry)
    /// Nil when it does not exist, is not a valid race, or is one Community hides.
    func fetchRace(recordName: String) async throws -> Race?
    /// The race's entries, minus tampered and hidden ones.
    func fetchEntries(for race: Race, now: Date) async throws -> [RaceEntry]
    /// Joins with this account's claimed name and `emoji`.
    func join(_ race: Race, emoji: String, now: Date) async throws -> RaceEntry
    /// Writes this account's total. Nil when this phone has no entry in the race.
    func updateMyEntry(in race: Race, steps: Int, finishedAt: Date?, syncedAt: Date, now: Date)
        async throws -> RaceEntry?
    /// Deletes this account's entry.
    func leave(_ race: Race) async throws
    /// Record names of the races this phone joined or created.
    var joinedRaceNames: Set<String> { get }
    /// Whether `entry` is this account's.
    func isMine(_ entry: RaceEntry) -> Bool
}

final class RaceService: RaceServicing {
    static let shared: RaceService = AppModelContainer.isRunningUnderTests
        ? RaceService(store: InMemoryRaceRecordStore(), claimName: { "TestRacer10" })
        : RaceService(store: CloudKitRaceRecordStore())

    /// [raceRecordName: entryRecordName] of the races this phone is in:
    /// record names only, like `ChallengeService.joinedKey`.
    static let joinedKey = "wkt_joinedRaceEntries_v1"

    private let store: RaceRecordStore
    private let suspensions: SuspensionService
    private let moderation: CommunityModerationStore
    private let claimName: () async throws -> String
    private let defaults: UserDefaults

    /// Everything but `store` is a seam for tests.
    init(store: RaceRecordStore,
         suspensions: SuspensionService = .shared,
         moderation: CommunityModerationStore = .shared,
         claimName: @escaping () async throws -> String = { @MainActor in
             try await CommunityNameService.shared.claimedName()
         },
         defaults: UserDefaults = .standard) {
        self.store = store
        self.suspensions = suspensions
        self.moderation = moderation
        self.claimName = claimName
        self.defaults = defaults
    }

    // MARK: Create

    func createRace(_ draft: RaceDraft, racerEmoji: String, calendar: Calendar = .current, now: Date = Date())
        async throws -> (race: Race, entry: RaceEntry) {
        try draft.validate(now: now)
        guard RaceRules.isSingleEmoji(racerEmoji) else { throw RaceProblem.emojiInvalid }
        guard let deadline = RaceRules.deadline(start: draft.startDate, lengthDays: draft.lengthDays,
                                                calendar: calendar)
        else { throw RaceProblem.lengthTooLong }
        try await suspensions.ensureCanPost()
        let name = try await claimName()
        let raceRecord = Race.newRecord(title: draft.title, emoji: draft.emoji, targetSteps: draft.targetSteps,
                                        startDate: draft.startDate, endDate: deadline, authorName: name)
        let savedRace = try await store.save(raceRecord)
        guard let race = Race(record: savedRace.record, creator: savedRace.creator) else {
            throw RaceServiceError.notSaved
        }
        let entry = try await saveEntry(in: race, displayName: name, emoji: racerEmoji, now: now)
        return (race, entry)
    }

    // MARK: Read

    func fetchRace(recordName: String) async throws -> Race? {
        guard ChallengeLink.isValid(recordName) else { return nil }
        await suspensions.refreshIfStale()
        guard let stored = try await store.fetch(recordName: recordName),
              let race = Race(record: stored.record, creator: stored.creator),
              !moderation.shouldHide(id: race.id, author: race.author)
        else { return nil }
        return race
    }

    func fetchEntries(for race: Race, now: Date = Date()) async throws -> [RaceEntry] {
        await suspensions.refreshIfStale()
        return try await readEntries(for: race, now: now)
            .filter { !moderation.shouldHide(id: $0.id, author: $0.author) }
    }

    /// Every valid entry, hidden ones included: joining counts racers others
    /// see even if this phone hides one of them.
    private func readEntries(for race: Race, now: Date) async throws -> [RaceEntry] {
        try await store.entries(raceRecordName: race.recordName).compactMap {
            RaceEntry(record: $0.record, race: race, now: now, creator: $0.creator)
        }
    }

    // MARK: Join, update, leave

    func join(_ race: Race, emoji: String, now: Date = Date()) async throws -> RaceEntry {
        guard RaceRules.isSingleEmoji(emoji) else { throw RaceProblem.emojiInvalid }
        try await suspensions.ensureCanPost()
        let entries = try await readEntries(for: race, now: now)
        if let refusal = RaceJoinWindow.refusal(start: race.startDate, deadline: race.endDate,
                                                entryCount: entries.count,
                                                hasOwnEntry: entries.contains(where: isMine), now: now) {
            throw refusal
        }
        let name = try await claimName()
        return try await saveEntry(in: race, displayName: name, emoji: emoji, now: now)
    }

    func updateMyEntry(in race: Race, steps: Int, finishedAt: Date?, syncedAt: Date, now: Date = Date())
        async throws -> RaceEntry? {
        guard let entryName = joinedEntries[race.recordName] else { return nil }
        guard let stored = try await store.fetch(recordName: entryName) else {
            // Deleted elsewhere (data deletion, a moderator): this phone is out.
            forgetJoin(raceRecordName: race.recordName)
            return nil
        }
        let record = RaceEntry.updated(stored.record, steps: steps, finishedAt: finishedAt, syncedAt: syncedAt)
        let saved = try await store.save(record)
        return RaceEntry(record: saved.record, race: race, now: now, creator: saved.creator)
    }

    func leave(_ race: Race) async throws {
        guard let entryName = joinedEntries[race.recordName] else { return }
        try await store.delete(recordName: entryName)
        forgetJoin(raceRecordName: race.recordName)
    }

    private func saveEntry(in race: Race, displayName: String, emoji: String, now: Date) async throws -> RaceEntry {
        let record = RaceEntry.newRecord(raceRecordName: race.recordName, displayName: displayName,
                                         emoji: emoji, now: now)
        let saved = try await store.save(record)
        rememberJoin(raceRecordName: race.recordName, entryRecordName: saved.record.recordID.recordName)
        guard let entry = RaceEntry(record: saved.record, race: race, now: now, creator: saved.creator) else {
            throw RaceServiceError.notSaved
        }
        return entry
    }

    // MARK: Yours

    func isMine(_ entry: RaceEntry) -> Bool {
        moderation.isMine(entry.author) || joinedEntries.values.contains(entry.id.recordName)
    }

    var joinedRaceNames: Set<String> { Set(joinedEntries.keys) }

    private var joinedEntries: [String: String] {
        defaults.dictionary(forKey: Self.joinedKey) as? [String: String] ?? [:]
    }

    private func rememberJoin(raceRecordName: String, entryRecordName: String) {
        var joined = joinedEntries
        joined[raceRecordName] = entryRecordName
        defaults.set(joined, forKey: Self.joinedKey)
    }

    private func forgetJoin(raceRecordName: String) {
        var joined = joinedEntries
        joined[raceRecordName] = nil
        defaults.set(joined, forKey: Self.joinedKey)
    }
}

enum RaceServiceError: LocalizedError, Equatable {
    /// CloudKit saved something the app can't read back as a race or entry.
    case notSaved

    var errorDescription: String? { "Couldn't save the race. Check your connection and try again." }
}
