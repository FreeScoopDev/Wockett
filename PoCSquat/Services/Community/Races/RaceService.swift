import Foundation
import CloudKit

// Races (slice R1): the public-database side. Same patterns as
// `ChallengeService`: posting is refused for a suspended account, every read
// goes through `CommunityModerationStore.shouldHide`, and the racer's name is
// the account's claimed community name. There is no query for all races: a
// race is fetched only by the record name its link carries.

// MARK: - Store seam

/// A record, the account that created it (CloudKit's creator) and when.
struct RaceStoredRecord {
    let record: CKRecord
    let creator: CKRecord.ID?
    let createdAt: Date?

    /// `createdAt` nil takes the record's own creation date.
    init(record: CKRecord, creator: CKRecord.ID?, createdAt: Date? = nil) {
        self.record = record
        self.creator = creator
        self.createdAt = createdAt ?? record.creationDate
    }
}

/// The CloudKit calls Races makes, behind a protocol so the rules are tested
/// without a network or an iCloud account (CI has neither).
protocol RaceRecordStore: AnyObject {
    /// Saves and returns the record as stored.
    func save(_ record: CKRecord) async throws -> RaceStoredRecord
    /// Nil when no record has that name.
    func fetch(recordName: String) async throws -> RaceStoredRecord?
    /// The entries whose `raceRecordName` is `raceRecordName`, oldest first,
    /// at most `RaceRules.maxEntriesRead`.
    func entries(raceRecordName: String) async throws -> [RaceStoredRecord]
    /// This account's own entries in any race, at most
    /// `RaceRules.maxEntriesRead` (a query by creator, never one on races).
    func myEntries() async throws -> [RaceStoredRecord]
    /// Deleting a record that is already gone is not an error.
    func delete(recordName: String) async throws
}

final class CloudKitRaceRecordStore: RaceRecordStore {
    private let container = CKContainer(identifier: WockettCloud.containerID)
    private var db: CKDatabase { container.publicCloudDatabase }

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
        // Oldest first (`___createTime` is SORTABLE), so the 200 read are the
        // first 200 made: a flood of later records can't push racers out.
        query.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: true)]
        return try await records(matching: query)
    }

    func myEntries() async throws -> [RaceStoredRecord] {
        let me = try await container.userRecordID()
        let query = CKQuery(recordType: RaceEntry.recordType,
                            predicate: NSPredicate(format: "creatorUserRecordID == %@",
                                                   CKRecord.Reference(recordID: me, action: .none)))
        return try await records(matching: query)
    }

    /// Follows the cursor up to `RaceRules.maxEntriesRead` records. Readers
    /// still order by creation date themselves (`RaceRoster`).
    private func records(matching query: CKQuery) async throws -> [RaceStoredRecord] {
        let limit = RaceRules.maxEntriesRead
        var found: [CKRecord] = []
        var (results, cursor) = try await db.records(matching: query, resultsLimit: limit)
        found += results.compactMap { try? $0.1.get() }
        while let next = cursor, found.count < limit {
            (results, cursor) = try await db.records(continuingMatchFrom: next, resultsLimit: limit - found.count)
            found += results.compactMap { try? $0.1.get() }
        }
        return found.prefix(limit).map { RaceStoredRecord(record: $0, creator: $0.creatorUserRecordID) }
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
    /// Set to make saving some records fail (returns the error, or nil to save).
    var saveFailure: ((CKRecord) -> Error?)?
    /// Records here have no CloudKit creation date: each gets the next second.
    private var clock = Date(timeIntervalSince1970: 1_000_000_000)

    private func nextCreation() -> Date {
        clock = clock.addingTimeInterval(1)
        return clock
    }

    init(account: String = "_me") {
        self.account = account
    }

    func insert(_ record: CKRecord, creator: String?, createdAt: Date? = nil) {
        records[record.recordID.recordName] = RaceStoredRecord(
            record: record, creator: creator.map { CKRecord.ID(recordName: $0) },
            createdAt: createdAt ?? nextCreation())
    }

    var recordNames: Set<String> { Set(records.keys) }

    func save(_ record: CKRecord) async throws -> RaceStoredRecord {
        if let failure { throw failure }
        if let error = saveFailure?(record) { throw error }
        let name = record.recordID.recordName
        let stored = RaceStoredRecord(record: record,
                                      creator: records[name]?.creator ?? CKRecord.ID(recordName: account),
                                      createdAt: records[name]?.createdAt ?? nextCreation())
        records[name] = stored
        return stored
    }

    func fetch(recordName: String) async throws -> RaceStoredRecord? {
        if let failure { throw failure }
        return records[recordName]
    }

    func entries(raceRecordName: String) async throws -> [RaceStoredRecord] {
        if let failure { throw failure }
        return Array(records.values.filter {
            $0.record.recordType == RaceEntry.recordType
                && $0.record["raceRecordName"] as? String == raceRecordName
        }.sorted { ($0.createdAt ?? .distantPast) < ($1.createdAt ?? .distantPast) }
            .prefix(RaceRules.maxEntriesRead))
    }

    func myEntries() async throws -> [RaceStoredRecord] {
        if let failure { throw failure }
        return Array(records.values.filter {
            $0.record.recordType == RaceEntry.recordType && $0.creator?.recordName == account
        }.prefix(RaceRules.maxEntriesRead))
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
    /// The race's racers (`RaceRoster.racers` of every valid entry): hidden
    /// ones included with `isHidden` set, left ones included. Tampered
    /// entries are dropped.
    func fetchEntries(for race: Race, now: Date) async throws -> [RaceEntry]
    /// Joins with this account's claimed name and `emoji`. Throws
    /// `RaceJoinRefusal.full` also when the race holds
    /// `RaceRules.maxEntriesRead` entry records (a flood). After a reinstall
    /// or on a second phone this throws `.alreadyJoined`: callers adopt the
    /// existing entry through `updateMyEntry` or `restoreJoins` instead.
    func join(_ race: Race, emoji: String, now: Date) async throws -> RaceEntry
    /// Writes this account's total. Nil when this account has no entry in
    /// the race, or has left it. An entry made on another phone (or before a
    /// reinstall) is found and adopted.
    func updateMyEntry(in race: Race, steps: Int, finishedAt: Date?, syncedAt: Date, now: Date)
        async throws -> RaceEntry?
    /// Before the start: deletes this account's entry. From the start on:
    /// marks it left (`leftAt` = `now`); it stays in the race with what it
    /// had and is no longer synced. After the deadline the record is not
    /// touched, and this phone remembers it let the race go, so neither
    /// `restoreJoins` nor a later sync takes it back. In every case this
    /// phone forgets the race.
    func leave(_ race: Race, now: Date) async throws
    /// Record names of the races this phone joined or created (and has not
    /// left). After a reinstall or on a second phone, `restoreJoins` refills it.
    var joinedRaceNames: Set<String> { get }
    /// Finds this account's entries (by creator) and remembers the races of
    /// those not left.
    func restoreJoins() async throws
    /// Whether `entry` is this account's.
    func isMine(_ entry: RaceEntry) -> Bool
    /// The creator's Cancel / Delete: deletes the race record, then this
    /// account's entries in it (best effort), and this phone forgets the race.
    /// The caller checks `RaceDeletion.plan` first; from the start on this
    /// also reads the entries afresh and throws
    /// `RaceDeletionRefusal.othersJoined` (deleting nothing) when anyone
    /// else's entry is there, so a join the creator hasn't seen yet still counts.
    func deleteRace(_ race: Race, now: Date) async throws
    /// This phone stops remembering the race. Nothing is uploaded or deleted.
    func forgetJoin(raceRecordName: String)
}

extension RaceServicing {
    /// `leave(_:now:)` at the current time.
    func leave(_ race: Race) async throws {
        try await leave(race, now: Date())
    }
}

final class RaceService: RaceServicing {
    static let shared: RaceService = AppModelContainer.isRunningUnderTests
        ? RaceService(store: InMemoryRaceRecordStore(), claimName: { "TestRacer10" })
        : RaceService(store: CloudKitRaceRecordStore())

    /// [raceRecordName: entryRecordName] of the races this phone is in:
    /// record names only, like `ChallengeService.joinedKey`.
    static let joinedKey = "wkt_joinedRaceEntries_v1"
    /// [raceRecordName: its deadline] of races left after their deadline. Such
    /// an entry is not marked left (the result stays for everyone), so this
    /// is what keeps `restoreJoins` and adoption from bringing the race back.
    /// It counts only once the deadline has really passed: a race let go by a
    /// phone whose clock was ahead is taken back while it still runs. On this
    /// phone only; the `letGoLimit` with the latest deadlines are kept.
    static let letGoKey = "wkt_raceLetGo_v1"
    static let letGoLimit = 200

    private let store: RaceRecordStore
    private let suspensions: SuspensionService
    private let moderation: CommunityModerationStore
    private let claimName: () async throws -> String
    private let defaults: UserDefaults
    /// The clock `restoreJoins` judges let-go races by (it has no race to ask).
    private let clock: () -> Date

    /// Everything but `store` is a seam for tests.
    init(store: RaceRecordStore,
         suspensions: SuspensionService = .shared,
         moderation: CommunityModerationStore = .shared,
         claimName: @escaping () async throws -> String = { @MainActor in
             try await CommunityNameService.shared.claimedName()
         },
         defaults: UserDefaults = .standard,
         clock: @escaping () -> Date = Date.init) {
        self.store = store
        self.suspensions = suspensions
        self.moderation = moderation
        self.claimName = claimName
        self.defaults = defaults
        self.clock = clock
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
        do {
            let entry = try await saveEntry(in: race, displayName: name, emoji: racerEmoji, now: now)
            return (race, entry)
        } catch {
            // All or nothing: a race with no racers is not left behind.
            try? await store.delete(recordName: race.recordName)
            throw error
        }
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
        return RaceRoster.racers(try await readEntries(for: race, now: now)).map { entry in
            var entry = entry
            entry.isHidden = moderation.shouldHide(id: entry.id, author: entry.author)
            return entry
        }
    }

    /// Every valid entry, before `RaceRoster` and with nothing hidden: every
    /// viewer counts the same racers.
    private func readEntries(for race: Race, now: Date) async throws -> [RaceEntry] {
        entries(from: try await store.entries(raceRecordName: race.recordName), race: race, now: now)
    }

    private func entries(from stored: [RaceStoredRecord], race: Race, now: Date) -> [RaceEntry] {
        stored.compactMap {
            RaceEntry(record: $0.record, race: race, now: now, creator: $0.creator, createdAt: $0.createdAt)
        }
    }

    // MARK: Join, update, leave

    func join(_ race: Race, emoji: String, now: Date = Date()) async throws -> RaceEntry {
        guard RaceRules.isSingleEmoji(emoji) else { throw RaceProblem.emojiInvalid }
        try await suspensions.ensureCanPost()
        let stored = try await store.entries(raceRecordName: race.recordName)
        if stored.count >= RaceRules.maxEntriesRead { throw RaceJoinRefusal.full }
        let entries = entries(from: stored, race: race, now: now)
        if let refusal = RaceJoinWindow.refusal(start: race.startDate, deadline: race.endDate,
                                                entryCount: RaceRoster.racers(entries).count,
                                                hasOwnEntry: entries.contains(where: isMine), now: now) {
            throw refusal
        }
        let name = try await claimName()
        return try await saveEntry(in: race, displayName: name, emoji: emoji, now: now)
    }

    func updateMyEntry(in race: Race, steps: Int, finishedAt: Date?, syncedAt: Date, now: Date = Date())
        async throws -> RaceEntry? {
        guard let entryName = try await myEntryName(in: race, now: now) else { return nil }
        guard let stored = try await store.fetch(recordName: entryName), stored.record["leftAt"] == nil else {
            // Deleted elsewhere (data deletion, a moderator) or left on
            // another phone: this phone is out.
            forgetJoin(raceRecordName: race.recordName)
            return nil
        }
        // A sync cancelled while reading must not save over a newer one.
        try Task.checkCancellation()
        let record = RaceEntry.updated(stored.record, steps: steps, finishedAt: finishedAt, syncedAt: syncedAt)
        let saved = try await store.save(record)
        return RaceEntry(record: saved.record, race: race, now: now, creator: saved.creator,
                         createdAt: saved.createdAt)
    }

    func leave(_ race: Race, now: Date) async throws {
        if now >= race.endDate {
            // The race is over: the record stays as it is; only this phone lets go.
            rememberLetGo(race)
            forgetJoin(raceRecordName: race.recordName)
            return
        }
        guard let entryName = try await myEntryName(in: race, now: now) else { return }
        if now < race.startDate {
            try await store.delete(recordName: entryName)
        } else if let stored = try await store.fetch(recordName: entryName), stored.record["leftAt"] == nil {
            _ = try await store.save(RaceEntry.left(stored.record, at: now))
        }
        forgetJoin(raceRecordName: race.recordName)
    }

    /// The entry this phone races with: the one it remembers, else this
    /// account's entry (not left) among the race's, adopted and remembered
    /// (a reinstall, or a second phone). Nil when the account has none.
    private func myEntryName(in race: Race, now: Date) async throws -> String? {
        if let remembered = joinedEntries[race.recordName] { return remembered }
        // Let go after the deadline stays let go. Before the deadline the list
        // cannot be right (a wrong clock at the time of leaving), so the
        // running race is taken back as after a reinstall.
        if now >= race.endDate, letGo[race.recordName] != nil { return nil }
        let mine = try await readEntries(for: race, now: now)
            .filter { moderation.isMine($0.author) && !$0.hasLeft }
        guard let adopted = RaceRoster.racers(mine).first else { return nil }
        rememberJoin(raceRecordName: race.recordName, entryRecordName: adopted.id.recordName)
        return adopted.id.recordName
    }

    func restoreJoins() async throws {
        var newest: [String: (entryName: String, syncedAt: Date?)] = [:]
        for stored in try await store.myEntries() {
            let record = stored.record
            guard record.recordType == RaceEntry.recordType, record["leftAt"] == nil,
                  let raceName = record["raceRecordName"] as? String, ChallengeLink.isValid(raceName)
            else { continue }
            let synced = record["syncedAt"] as? Date
            if let found = newest[raceName],
               !RaceRoster.isPreferred(syncedAt: synced, recordName: record.recordID.recordName,
                                       over: found.syncedAt, recordName: found.entryName) { continue }
            newest[raceName] = (record.recordID.recordName, synced)
        }
        var joined = joinedEntries
        let letGo = letGo
        let now = clock()
        for (raceName, found) in newest where joined[raceName] == nil {
            // Let go, and its deadline has passed: it stays gone.
            if let deadline = letGo[raceName], now >= deadline { continue }
            joined[raceName] = found.entryName
        }
        defaults.set(joined, forKey: Self.joinedKey)
    }

    private func saveEntry(in race: Race, displayName: String, emoji: String, now: Date) async throws -> RaceEntry {
        let record = RaceEntry.newRecord(raceRecordName: race.recordName, displayName: displayName,
                                         emoji: emoji, now: now)
        let saved = try await store.save(record)
        guard let entry = RaceEntry(record: saved.record, race: race, now: now, creator: saved.creator,
                                    createdAt: saved.createdAt) else {
            throw RaceServiceError.notSaved
        }
        rememberJoin(raceRecordName: race.recordName, entryRecordName: saved.record.recordID.recordName)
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

    private var letGo: [String: Date] {
        defaults.dictionary(forKey: Self.letGoKey) as? [String: Date] ?? [:]
    }

    private func rememberLetGo(_ race: Race) {
        var all = letGo
        all[race.recordName] = race.endDate
        if all.count > Self.letGoLimit {
            let newest = all.sorted { ($0.value, $0.key) > ($1.value, $1.key) }.prefix(Self.letGoLimit)
            all = Dictionary(uniqueKeysWithValues: newest.map { ($0.key, $0.value) })
        }
        defaults.set(all, forKey: Self.letGoKey)
    }

    func forgetJoin(raceRecordName: String) {
        var joined = joinedEntries
        joined[raceRecordName] = nil
        defaults.set(joined, forKey: Self.joinedKey)
    }

    // MARK: Delete (slice R2)

    func deleteRace(_ race: Race, now: Date) async throws {
        // Read who is mine before the race goes: an entry left behind belongs
        // to a race nobody can open. From the start on, the read must succeed:
        // someone may have joined since the creator's screen last refreshed,
        // and a started race with others in it is not the creator's to delete
        // (`RaceDeletion`). Hidden and left entries are someone else's too.
        let entries: [RaceEntry]?
        if now >= race.startDate {
            let read = try await readEntries(for: race, now: now)
            if read.contains(where: { !isMine($0) }) {
                let others = RaceRoster.racers(read).filter { !isMine($0) }.count
                throw RaceDeletionRefusal.othersJoined(others: max(others, 1))
            }
            entries = read
        } else {
            entries = try? await readEntries(for: race, now: now)
        }
        var mine = Set((entries ?? []).filter(isMine).map(\.id.recordName))
        if let remembered = joinedEntries[race.recordName] { mine.insert(remembered) }
        try await store.delete(recordName: race.recordName)
        for name in mine.sorted() { try? await store.delete(recordName: name) }
        forgetJoin(raceRecordName: race.recordName)
    }

    // MARK: What this phone remembers, for Delete my community data

    /// The entry record names remembered in `defaults`.
    static func rememberedEntryNames(in defaults: UserDefaults) -> [String] {
        ((defaults.dictionary(forKey: joinedKey) as? [String: String]) ?? [:]).values.sorted()
    }

    /// Forgets which races were left after their deadline (Delete my
    /// community data: nothing about races stays on the phone).
    static func forgetLetGo(in defaults: UserDefaults) {
        defaults.removeObject(forKey: letGoKey)
    }

    /// Forgets the races whose remembered entry is one of `entryRecordNames`.
    static func forgetJoins(entryRecordNames: Set<String>, in defaults: UserDefaults) {
        let joined = (defaults.dictionary(forKey: joinedKey) as? [String: String]) ?? [:]
        defaults.set(joined.filter { !entryRecordNames.contains($0.value) }, forKey: joinedKey)
    }
}

/// `deleteRace` refused: the race has started and others are in it, so the
/// creator asks the Wockett team instead (`RaceDeletion.Plan.request`).
enum RaceDeletionRefusal: LocalizedError, Equatable {
    case othersJoined(others: Int)

    var errorDescription: String? {
        switch self {
        case .othersJoined(let others): RaceDeletion.requestMessage(others: others)
        }
    }
}

enum RaceServiceError: LocalizedError, Equatable {
    /// CloudKit saved something the app can't read back as a race or entry.
    case notSaved

    var errorDescription: String? { "Couldn't save the race. Check your connection and try again." }
}
