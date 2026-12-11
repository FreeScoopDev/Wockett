import CloudKit
import Foundation
import Observation

// Races (slice R6): pokes, a little needling between racers. Three presets
// fixed in the app; the record carries only a kind code, never text, so
// there is nothing to moderate. A poke is received on the race's one sync
// path (`RaceSyncCoordinator`, foreground or background), shown on the track
// and raised as one local ping per sync (never a remote push). Every limit is
// kept by the sender and checked again by the receiver, which trusts nothing
// it reads: anyone with an iCloud account can write a public record.

// CloudKit schema (cloudkit/schema.ckdb; Joe deploys it to Production).
//
// Record type: "RacePoke"        grants as RaceEntry; queryable: raceRecordName, toEntryRecordName,
//                                ___createdBy; sortable: ___createTime (newest first)
//   raceRecordName     String    the Race's record name
//   toEntryRecordName  String    the receiving racer's RaceEntry record name
//   kind               String    a `RacePokeKind` code
//
// The sender is the record's creator: there is no "from" field to forge.

// MARK: - Kinds

/// The three pokes. The raw value is what the record carries.
enum RacePokeKind: String, CaseIterable, Codable, Identifiable {
    case wave
    case fire
    case turtle

    var id: String { rawValue }

    var emoji: String {
        switch self {
        case .wave:   return "👋"
        case .fire:   return "🔥"
        case .turtle: return "🐢"
        }
    }

    /// What the poke says, as its own short line.
    var phrase: String {
        switch self {
        case .wave:   return "Catch me if you can"
        case .fire:   return "You're on fire"
        case .turtle: return "Too slow!"
        }
    }
}

// MARK: - Record

struct RacePoke: Equatable, Identifiable {
    static let recordType = "RacePoke"

    let recordName: String
    let raceRecordName: String
    let toEntryRecordName: String
    let kind: RacePokeKind
    /// CloudKit's creator: the account that sent it.
    let senderAccount: String?
    /// The server's creation date, which the limits count by. Nil when unknown.
    let createdAt: Date?

    var id: String { recordName }

    /// Nil for a record that is not a poke, misses a field, or carries a
    /// kind this version doesn't know.
    init?(stored: RaceStoredRecord) {
        let record = stored.record
        guard record.recordType == Self.recordType,
              let race = record["raceRecordName"] as? String, !race.isEmpty,
              let to = record["toEntryRecordName"] as? String, !to.isEmpty,
              let code = record["kind"] as? String, let kind = RacePokeKind(rawValue: code)
        else { return nil }
        self.init(recordName: record.recordID.recordName, raceRecordName: race, toEntryRecordName: to, kind: kind,
                  senderAccount: CommunityAuthor.account(of: record, creator: stored.creator),
                  createdAt: stored.createdAt)
    }

    init(recordName: String, raceRecordName: String, toEntryRecordName: String, kind: RacePokeKind,
         senderAccount: String?, createdAt: Date?) {
        self.recordName = recordName
        self.raceRecordName = raceRecordName
        self.toEntryRecordName = toEntryRecordName
        self.kind = kind
        self.senderAccount = senderAccount
        self.createdAt = createdAt
    }

    static func newRecord(raceRecordName: String, toEntryRecordName: String, kind: RacePokeKind) -> CKRecord {
        let record = CKRecord(recordType: recordType)
        record["raceRecordName"] = raceRecordName
        record["toEntryRecordName"] = toEntryRecordName
        record["kind"] = kind.rawValue
        return record
    }
}

/// A poke that passed every rule, with the racer it came from.
struct RacePokeReceived: Equatable {
    let poke: RacePoke
    let sender: RaceEntry
    /// Never nil: `RacePokeRules.accepted` drops pokes with no creation date.
    var createdAt: Date { poke.createdAt ?? .distantPast }
}

// MARK: - Rules

enum RacePokeRules {
    /// Per sender, per receiver, per race day.
    static let maxPerDay = 3
    /// The most poke records one read takes (the newest).
    static let maxRead = 200
    /// A poke not yet handled still counts as new when made up to this long
    /// before the newest handled one: CloudKit's query index can show a
    /// poke later than one made after it.
    static let lateWindow: TimeInterval = 5 * 60
    /// How long a poke marks its sender on the track.
    static let markFor: TimeInterval = 24 * 3_600
    /// Pokes the track's activity strip shows.
    static let stripCount = 3

    /// The race day `date` falls in: 24-hour blocks from the race's start.
    /// Not the phone's calendar day, so sender and receiver count the same
    /// days whatever their time zones.
    static func day(of date: Date, race: Race) -> Int {
        Int((date.timeIntervalSince(race.startDate) / 86_400).rounded(.down))
    }

    static func isRunning(_ race: Race, now: Date) -> Bool {
        now >= race.startDate && now < race.endDate
    }

    /// The pokes to keep, oldest first. A poke is dropped when its sender
    /// has no entry in the race (by account), is this account, is hidden
    /// (reported, blocked, suspended) or has left; when it is addressed to
    /// an entry that is not this account's; when it was made outside the
    /// race (by the server's date, none when unknown); and past
    /// `maxPerDay` from one sender to one receiver in one race day.
    static func accepted(_ pokes: [RacePoke], race: Race, entries: [RaceEntry],
                         isMine: (RaceEntry) -> Bool) -> [RacePokeReceived] {
        var byAccount: [String: RaceEntry] = [:]
        for entry in entries {
            guard let account = entry.account, byAccount[account] == nil else { continue }
            byAccount[account] = entry
        }
        let myEntries = Set(entries.filter { isMine($0) && !$0.hasLeft }.map(\.id.recordName))
        let ordered = pokes.sorted {
            ($0.createdAt ?? .distantPast, $0.recordName) < ($1.createdAt ?? .distantPast, $1.recordName)
        }
        var counts: [String: Int] = [:]
        var kept: [RacePokeReceived] = []
        for poke in ordered {
            guard poke.raceRecordName == race.recordName,
                  let created = poke.createdAt, created >= race.startDate, created < race.endDate,
                  let account = poke.senderAccount, let sender = byAccount[account],
                  !isMine(sender), !sender.isHidden, !sender.hasLeft,
                  myEntries.contains(poke.toEntryRecordName)
            else { continue }
            let key = "\(account)|\(poke.toEntryRecordName)|\(day(of: created, race: race))"
            guard counts[key, default: 0] < maxPerDay else { continue }
            counts[key, default: 0] += 1
            kept.append(RacePokeReceived(poke: poke, sender: sender))
        }
        return kept
    }

    /// Whether the track offers "Poke" on `target`'s row: a running race
    /// (not ended early because everyone finished, so never a final one),
    /// this account racing in it, the target someone else who has not left
    /// and is not hidden.
    static func offersPoke(race: Race, target: RaceEntry, entries: [RaceEntry], isMine: (RaceEntry) -> Bool,
                           now: Date) -> Bool {
        refusal(race: race, target: target, entries: entries, isMine: isMine, sentToday: 0, now: now) == nil
    }

    /// Why this phone can't send a poke to `target` now; nil when it can.
    static func refusal(race: Race, target: RaceEntry, entries: [RaceEntry], isMine: (RaceEntry) -> Bool,
                        sentToday: Int, now: Date) -> RacePokeRefusal? {
        // The standings' phase too: a race everyone has finished is over
        // (and may be final) before its end date.
        guard isRunning(race, now: now),
              RaceStandings.compute(race: race, entries: entries, now: now, isMine: isMine).phase == .running
        else { return .notRunning }
        if isMine(target) { return .yourself }
        guard entries.contains(where: { isMine($0) && !$0.hasLeft }) else { return .notRacing }
        guard target.raceRecordName == race.recordName, !target.hasLeft, !target.isHidden,
              entries.contains(where: { $0.id == target.id })
        else { return .notInRace }
        if sentToday >= maxPerDay { return .limitReached }
        return nil
    }
}

enum RacePokeRefusal: LocalizedError, Equatable {
    case notRunning
    case yourself
    case notRacing
    case notInRace
    case limitReached

    var errorDescription: String? {
        switch self {
        case .notRunning:   return "Pokes work only while the race is on."
        case .yourself:     return "You can't poke yourself."
        case .notRacing:    return "Only racers in this race can send pokes."
        case .notInRace:    return "That racer isn't in the race any more."
        case .limitReached: return "That's 3 pokes to them today. Try again tomorrow."
        }
    }
}

// MARK: - Copy

/// Every sentence pokes say. Pokes arrive when the receiver's phone next
/// syncs the race, often an hour or more later: nothing says "just now".
enum RacePokeCopy {
    /// One ping for everything one sync found.
    static func ping(_ received: [RacePokeReceived], info: RaceSyncInfo, name: (RaceEntry) -> String)
        -> RacePingCopy.Message {
        let title = "\(info.emoji) \(info.title)"
        let senders = Set(received.map(\.sender.id))
        if received.count == 1, let first = received.first {
            return RacePingCopy.Message(title: title,
                                        body: "\(name(first.sender)) poked you: \(first.poke.kind.emoji) \(first.poke.kind.phrase)")
        }
        if senders.count == 1, let first = received.first {
            return RacePingCopy.Message(title: title,
                                        body: "\(received.count) pokes from \(name(first.sender)). Open Wockett to see them.")
        }
        return RacePingCopy.Message(title: title,
                                    body: "\(received.count) pokes from \(senders.count) racers. Open Wockett to see them.")
    }

    /// The activity strip's line for one poke.
    static func line(name: String, kind: RacePokeKind) -> String {
        "\(name): \(kind.phrase)"
    }

    /// "earlier this hour", "3 h ago", "2 d ago".
    static func ago(_ date: Date, now: Date) -> String {
        let seconds = max(0, now.timeIntervalSince(date))
        if seconds < 3_600 { return "within the hour" }
        if seconds < 86_400 { return "\(Int(seconds / 3_600)) h ago" }
        return "\(Int(seconds / 86_400)) d ago"
    }

    static func left(_ count: Int) -> String {
        switch count {
        case 0:  return "No pokes left for them today."
        case 1:  return "1 poke left for them today."
        default: return "\(count) pokes left for them today."
        }
    }

    static let delayNote = "They see it when their phone next checks the race, which can take an hour or more."
    static let sentNote = "Poke sent."
    static let mute = "Mute pokes"
    static let unmute = "Unmute pokes"
    static let mutedNotice = "Pokes for this race are muted. They still show here."
}

// MARK: - Store

/// The CloudKit calls pokes make, behind a protocol so the rules are tested
/// without a network or an iCloud account.
protocol RacePokeStore: AnyObject {
    func save(_ record: CKRecord) async throws -> RaceStoredRecord
    /// The race's pokes, newest first, at most `RacePokeRules.maxRead`.
    func pokes(raceRecordName: String) async throws -> [RaceStoredRecord]
    /// The race's pokes to these entries (mine), newest first, at most
    /// `RacePokeRules.maxRead`: filtered in the query, so pokes to other
    /// racers can't push mine out of the read.
    func pokes(raceRecordName: String, to entryRecordNames: [String]) async throws -> [RaceStoredRecord]
    /// The pokes this account made in the race, newest first, at most
    /// `RacePokeRules.maxRead`: filtered by creator in the query, so other
    /// racers' pokes can't push mine out of the read (the sender's daily
    /// count and the leave cleanup).
    func myPokes(raceRecordName: String) async throws -> [RaceStoredRecord]
    /// Deleting a record that is already gone is not an error.
    func delete(recordName: String) async throws
}

final class CloudKitRacePokeStore: RacePokeStore {
    private let container = CKContainer(identifier: WockettCloud.containerID)
    private var db: CKDatabase { container.publicCloudDatabase }

    func save(_ record: CKRecord) async throws -> RaceStoredRecord {
        let saved = try await db.save(record)
        return RaceStoredRecord(record: saved, creator: saved.creatorUserRecordID)
    }

    func pokes(raceRecordName: String) async throws -> [RaceStoredRecord] {
        try await newest(NSPredicate(format: "raceRecordName == %@", raceRecordName))
    }

    func pokes(raceRecordName: String, to entryRecordNames: [String]) async throws -> [RaceStoredRecord] {
        try await newest(NSPredicate(format: "raceRecordName == %@ AND toEntryRecordName IN %@", raceRecordName,
                                     entryRecordNames))
    }

    func myPokes(raceRecordName: String) async throws -> [RaceStoredRecord] {
        let me = try await container.userRecordID()
        return try await newest(NSPredicate(format: "creatorUserRecordID == %@ AND raceRecordName == %@",
                                            CKRecord.Reference(recordID: me, action: .none), raceRecordName))
    }

    private func newest(_ predicate: NSPredicate) async throws -> [RaceStoredRecord] {
        let query = CKQuery(recordType: RacePoke.recordType, predicate: predicate)
        query.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        let limit = RacePokeRules.maxRead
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

/// Pokes in memory: the fake for tests, the Debug seed, and what the app
/// uses under tests so no `CKContainer` is made.
final class InMemoryRacePokeStore: RacePokeStore {
    private var records: [String: RaceStoredRecord] = [:]
    let account: String
    var failure: Error?
    /// What `save` gives a record as its server creation date.
    var clock: () -> Date = { Date() }
    private(set) var deleted: [String] = []

    init(account: String = "_me") {
        self.account = account
    }

    /// A poke someone else made. `createdAt` nil: a record with no server date.
    func insert(_ record: CKRecord, creator: String?, createdAt: Date?) {
        records[record.recordID.recordName] = RaceStoredRecord(
            record: record, creator: creator.map { CKRecord.ID(recordName: $0) }, createdAt: createdAt)
    }

    var recordNames: Set<String> { Set(records.keys) }

    func save(_ record: CKRecord) async throws -> RaceStoredRecord {
        if let failure { throw failure }
        let stored = RaceStoredRecord(record: record, creator: CKRecord.ID(recordName: account), createdAt: clock())
        records[record.recordID.recordName] = stored
        return stored
    }

    func pokes(raceRecordName: String) async throws -> [RaceStoredRecord] {
        try newest { $0["raceRecordName"] as? String == raceRecordName }
    }

    /// Honours the receiver filter as the CloudKit query does.
    func pokes(raceRecordName: String, to entryRecordNames: [String]) async throws -> [RaceStoredRecord] {
        try newest { record in
            record["raceRecordName"] as? String == raceRecordName
                && (record["toEntryRecordName"] as? String).map(entryRecordNames.contains) == true
        }
    }

    /// Honours the creator filter as the CloudKit query does.
    func myPokes(raceRecordName: String) async throws -> [RaceStoredRecord] {
        try newest({ $0["raceRecordName"] as? String == raceRecordName }, creator: account)
    }

    private func newest(_ matches: (CKRecord) -> Bool, creator: String? = nil) throws -> [RaceStoredRecord] {
        if let failure { throw failure }
        return Array(records.values
            .filter { $0.record.recordType == RacePoke.recordType && matches($0.record) }
            .filter { stored in creator.map { stored.creator?.recordName == $0 } ?? true }
            .sorted { ($0.createdAt ?? .distantPast, $0.record.recordID.recordName)
                > ($1.createdAt ?? .distantPast, $1.record.recordID.recordName) }
            .prefix(RacePokeRules.maxRead))
    }

    func delete(recordName: String) async throws {
        if let failure { throw failure }
        deleted.append(recordName)
        records[recordName] = nil
    }
}

// MARK: - What the phone keeps

/// One poke shown on the track: who, which, when (the server's date).
struct RacePokeActivity: Codable, Equatable, Identifiable {
    let recordName: String
    let senderAccount: String
    let kind: RacePokeKind
    let createdAt: Date

    var id: String { recordName }
}

/// A poke this phone sent, for the sender-side limit and for deleting it.
struct RacePokeSent: Codable, Equatable {
    let recordName: String
    let toEntryRecordName: String
    let at: Date
}

/// Per race, on this phone only (nothing here is uploaded).
struct RacePokeRaceState: Codable, Equatable {
    /// False until the race's first read, which then pings nothing and only
    /// marks what is there as handled. Joining on this phone (and any sync
    /// before the start) makes the state already checked with nothing
    /// handled (`didJoin`), so the first read after the start pings what is
    /// there; only a joined race with no state here (a reinstall, after data
    /// deletion) gets the quiet first read.
    var checked = false
    /// The newest handled poke's server date.
    var lastHandled: Date?
    /// The handled pokes still in the read window, by record name. A poke
    /// not in it is new when made after `lastHandled` minus
    /// `RacePokeRules.lateWindow`, so one that shows up late, or at the same
    /// date as a handled one, pings once and never twice.
    var handled: [String] = []
    /// What the track shows, newest first.
    var recent: [RacePokeActivity] = []
    var sent: [RacePokeSent] = []
}

// MARK: - Service

/// Sends, receives and remembers pokes. The coordinator calls `receive` on
/// every sync of a started race; the track screen calls `send` and reads
/// `recent` / `marks`; leaving a race calls `didLeave`.
@MainActor
@Observable
final class RacePokeService {
    static let statesKey = "wkt_racePokes_v1"
    static let mutedKey = "wkt_racePokesMuted_v1"

    static let shared = RacePokeService(
        store: AppModelContainer.isRunningUnderTests ? InMemoryRacePokeStore() : CloudKitRacePokeStore(),
        isMine: { RaceService.shared.isMine($0) },
        ensureCanPost: { try await SuspensionService.shared.ensureCanPost() })

    @ObservationIgnored private let store: RacePokeStore
    @ObservationIgnored private let isMine: (RaceEntry) -> Bool
    @ObservationIgnored private let ensureCanPost: () async throws -> Void
    @ObservationIgnored private let defaults: UserDefaults
    /// The last leave's cleanup, for tests to await.
    @ObservationIgnored private(set) var cleanup: Task<Void, Never>?

    private(set) var states: [String: RacePokeRaceState] {
        didSet {
            if let data = try? JSONEncoder().encode(states) { defaults.set(data, forKey: Self.statesKey) }
        }
    }
    private(set) var mutedRaces: Set<String> {
        didSet { defaults.set(mutedRaces.sorted(), forKey: Self.mutedKey) }
    }

    init(store: RacePokeStore, isMine: @escaping (RaceEntry) -> Bool,
         ensureCanPost: @escaping () async throws -> Void, defaults: UserDefaults = .standard) {
        self.store = store
        self.isMine = isMine
        self.ensureCanPost = ensureCanPost
        self.defaults = defaults
        self.states = defaults.data(forKey: Self.statesKey)
            .flatMap { try? JSONDecoder().decode([String: RacePokeRaceState].self, from: $0) } ?? [:]
        self.mutedRaces = Set(defaults.stringArray(forKey: Self.mutedKey) ?? [])
    }

    // MARK: Mute

    func isMuted(raceRecordName name: String) -> Bool { mutedRaces.contains(name) }

    func setMuted(_ muted: Bool, raceRecordName name: String) {
        if muted { mutedRaces.insert(name) } else { mutedRaces.remove(name) }
    }

    // MARK: Track

    /// The newest pokes for the track's activity strip.
    func recent(raceRecordName name: String) -> [RacePokeActivity] {
        states[name]?.recent ?? []
    }

    /// Entry record name → the emoji of the newest poke its racer sent
    /// within `RacePokeRules.markFor`, for a mark on their marker.
    func marks(raceRecordName name: String, entries: [RaceEntry], now: Date) -> [String: String] {
        var marks: [String: String] = [:]
        for activity in recent(raceRecordName: name) where now.timeIntervalSince(activity.createdAt) < RacePokeRules.markFor {
            guard let entry = entries.first(where: { $0.account == activity.senderAccount && !$0.isHidden }),
                  marks[entry.id.recordName] == nil else { continue }
            marks[entry.id.recordName] = activity.kind.emoji
        }
        return marks
    }

    // MARK: Send

    /// Pokes this phone sent to `entryRecordName` in the race day of `now`.
    func sentToday(race: Race, to entryRecordName: String, now: Date) -> Int {
        let today = RacePokeRules.day(of: now, race: race)
        return (states[race.recordName]?.sent ?? []).filter {
            $0.toEntryRecordName == entryRecordName && RacePokeRules.day(of: $0.at, race: race) == today
        }.count
    }

    /// Sends `kind` to `target`. Refused (`RacePokeRefusal`) outside a running
    /// race, to yourself, to a racer who left, and past the daily limit, which
    /// is counted on this phone and again from this account's pokes in the
    /// cloud (a reinstall forgets the phone's count). A suspended account
    /// can't send (`ensureCanPost`).
    func send(_ kind: RacePokeKind, to target: RaceEntry, race: Race, entries: [RaceEntry], now: Date) async throws {
        let to = target.id.recordName
        let local = sentToday(race: race, to: to, now: now)
        if let refusal = RacePokeRules.refusal(race: race, target: target, entries: entries, isMine: isMine,
                                               sentToday: local, now: now) {
            throw refusal
        }
        try await ensureCanPost()
        let today = RacePokeRules.day(of: now, race: race)
        let inCloud = try await store.myPokes(raceRecordName: race.recordName)
            .compactMap(RacePoke.init(stored:))
            .filter { poke in
                poke.toEntryRecordName == to
                    && poke.createdAt.map { RacePokeRules.day(of: $0, race: race) == today } == true
            }.count
        if max(local, inCloud) >= RacePokeRules.maxPerDay { throw RacePokeRefusal.limitReached }
        let saved = try await store.save(RacePoke.newRecord(raceRecordName: race.recordName, toEntryRecordName: to,
                                                            kind: kind))
        var state = states[race.recordName] ?? RacePokeRaceState()
        state.sent.append(RacePokeSent(recordName: saved.record.recordID.recordName, toEntryRecordName: to, at: now))
        // Only the race's current days matter for the limit.
        state.sent = state.sent.filter { RacePokeRules.day(of: $0.at, race: race) >= today - 1 }
        states[race.recordName] = state
    }

    // MARK: Receive

    /// Joined on this phone, or synced, before the start: the race's poke
    /// state exists, already checked with nothing handled, so its first read
    /// after the start pings the pokes it finds. Never touches a state that
    /// exists. At or after the start it does nothing: a running race with no
    /// state here (a reinstall rejoining through the link, which reports
    /// "already joined") keeps its quiet first read, or every poke already
    /// in the race would ping at once.
    func didJoin(_ race: Race, now: Date) {
        guard now < race.startDate, states[race.recordName] == nil else { return }
        states[race.recordName] = RacePokeRaceState(checked: true)
    }

    /// One sync's pokes for `view`'s race: fetched (never for a final race,
    /// nor before the start, nor when this account isn't racing in it),
    /// read through `RacePokeRules.accepted`, shown on the track, and the
    /// ones newer than the last handled raised as one ping. No ping on the
    /// race's first read, while `quiet` (the person is looking at the race),
    /// when race pings are off or muted (`racePingsAllowed`), or with pokes
    /// muted for the race. `stillCurrent` is the coordinator's check that the
    /// sync was not cancelled or replaced: false after the fetch, nothing is
    /// stored or pinged.
    func receive(_ view: RaceSyncView, quiet: Bool, racePingsAllowed: Bool, labelFor: (String) -> String?,
                 notifications: NotificationService, stillCurrent: () -> Bool, now: Date) async {
        let race = view.race
        let name = race.recordName
        if view.standings.isFinal {
            forget(raceRecordName: name)
            return
        }
        let mine = view.entries.filter { isMine($0) && !$0.hasLeft }.map(\.id.recordName)
        guard now >= race.startDate, !mine.isEmpty else { return }
        guard let stored = try? await store.pokes(raceRecordName: name, to: mine), stillCurrent() else { return }
        let accepted = RacePokeRules.accepted(stored.compactMap(RacePoke.init(stored:)), race: race,
                                              entries: view.entries, isMine: isMine)
        var state = states[name] ?? RacePokeRaceState()
        let handled = Set(state.handled)
        let floor = state.lastHandled?.addingTimeInterval(-RacePokeRules.lateWindow)
        let fresh = accepted.filter { received in
            !handled.contains(received.poke.recordName) && floor.map { received.createdAt > $0 } != false
        }
        let firstRead = !state.checked
        // Bounded by the read: a handled poke that left the window is older
        // than everything read, so below the floor from then on.
        let read = Set(stored.map(\.record.recordID.recordName))
        state.handled = handled.union(fresh.map(\.poke.recordName)).intersection(read).sorted()
        if let newest = fresh.map(\.createdAt).max(), newest > state.lastHandled ?? .distantPast {
            state.lastHandled = newest
        }
        state.checked = true
        state.recent = accepted.reversed().prefix(RacePokeRules.stripCount).compactMap { received in
            received.poke.senderAccount.map {
                RacePokeActivity(recordName: received.poke.recordName, senderAccount: $0, kind: received.poke.kind,
                                 createdAt: received.createdAt)
            }
        }
        states[name] = state
        guard !firstRead, !fresh.isEmpty, !quiet, racePingsAllowed, !isMuted(raceRecordName: name) else { return }
        let message = RacePokeCopy.ping(fresh, info: RaceSyncInfo(race)) { sender in
            if let account = sender.account, let label = labelFor(account), !label.isEmpty { return label }
            return sender.displayName
        }
        await notifications.schedule(.race(.poke, name), title: message.title, body: message.body, trigger: nil,
                                     userInfo: [RaceNotifications.raceRecordNameKey: name])
    }

    // MARK: Leave and delete

    /// Leaving a race (or the creator cancelling it): this account's pokes in
    /// it are deleted (best effort, in the background) and the phone forgets
    /// the race's pokes.
    func didLeave(raceRecordName name: String) {
        let remembered = Set(states[name]?.sent.map(\.recordName) ?? [])
        forget(raceRecordName: name)
        let store = store
        cleanup = Task { @MainActor in
            var names = remembered
            if let stored = try? await store.myPokes(raceRecordName: name) {
                names.formUnion(stored.map(\.record.recordID.recordName))
            }
            for recordName in names.sorted() { try? await store.delete(recordName: recordName) }
        }
    }

    func forget(raceRecordName name: String) {
        if states[name] != nil { states[name] = nil }
        if mutedRaces.contains(name) { mutedRaces.remove(name) }
    }

    /// Delete my community data: everything this phone keeps about pokes.
    func forgetAll() {
        states = [:]
        mutedRaces = []
    }

    /// The record names of the pokes this phone remembers sending, for
    /// Delete my community data (the query by creator finds the rest).
    static func rememberedSentNames(in defaults: UserDefaults) -> [String] {
        let states = defaults.data(forKey: statesKey)
            .flatMap { try? JSONDecoder().decode([String: RacePokeRaceState].self, from: $0) } ?? [:]
        return states.values.flatMap { $0.sent.map(\.recordName) }.sorted()
    }
}

#if DEBUG
extension RacePokeService {
    /// `-WKTRaceDemo`: three pokes received in the running race, so the
    /// track shows its marks and strip with no iCloud.
    static func demo(isMine: @escaping (RaceEntry) -> Bool,
                     ensureCanPost: @escaping () async throws -> Void, defaults: UserDefaults, me: String,
                     now: Date) -> RacePokeService {
        let store = InMemoryRacePokeStore(account: me)
        func poke(_ id: String, from account: String, _ kind: RacePokeKind, minutesAgo: Double) {
            let record = CKRecord(recordType: RacePoke.recordType, recordID: CKRecord.ID(recordName: "demo-poke-\(id)"))
            record["raceRecordName"] = "demo-running"
            record["toEntryRecordName"] = "demo-running-me"
            record["kind"] = kind.rawValue
            store.insert(record, creator: account, createdAt: now.addingTimeInterval(-minutesAgo * 60))
        }
        poke("1", from: "_demo_c", .wave, minutesAgo: 5 * 60)
        poke("2", from: "_demo_a", .turtle, minutesAgo: 2 * 60)
        poke("3", from: "_demo_b", .fire, minutesAgo: 35)
        return RacePokeService(store: store, isMine: isMine, ensureCanPost: ensureCanPost, defaults: defaults)
    }
}
#endif
