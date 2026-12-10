import Foundation
import CloudKit

// Races (slice R1): the two public records and how they are read. Reading is
// defensive like `WalkChallenge`: anyone with an iCloud account can write a
// public record, so every number is bounded and anything outside the rules
// is not shown.

// CloudKit schema (cloudkit/schema.ckdb; Joe deploys it to Production).
//
// Record type: "Race"           grants as ChallengeEntry; queryable: ___createdBy, ___recordID
//   title         String       1 to 40 characters, passes ContentFilter
//   emoji         String       one emoji
//   targetSteps   Int64        5,000 to 500,000
//   startDate     Date/Time
//   endDate       Date/Time    the deadline, 1 to 30 days after the start (read with 1 h slack for clock changes)
//   authorName    String       the creator's claimed community name
//
// Record type: "RaceEntry"      grants as ChallengeEntry; queryable: raceRecordName, ___createdBy
//   raceRecordName String      the Race's record name
//   displayName    String      the racer's claimed community name (never typed)
//   emoji          String      one emoji the racer picked
//   steps          Int64       Health steps since the race's start, capped at the deadline
//   finishedAt     Date/Time   when the racer's total crossed the target; absent until then
//   syncedAt       Date/Time   when the racer's phone last worked out `steps`
//
// No query lists races: a race is opened only by its record name (a link).

/// A number read from a record, whatever CloudKit handed back for it. A
/// `Double` saturates instead of trapping (`saturatingInt`).
private func recordInt(_ value: Any?) -> Int? {
    switch value {
    case let int as Int:       return int
    case let int64 as Int64:   return Int(int64)
    case let double as Double: return saturatingInt(double)
    default:                   return nil
    }
}

// MARK: - Race

struct Race: Identifiable, Equatable {
    static let recordType = "Race"
    let id: CKRecord.ID
    let title: String
    let emoji: String
    let targetSteps: Int
    let startDate: Date
    /// The deadline.
    let endDate: Date
    let authorName: String
    /// The account that created it (CloudKit's creator), for Block and Report.
    let authorAccount: String?

    var recordName: String { id.recordName }
    var author: CommunityAuthor { CommunityAuthor(name: authorName, account: authorAccount) }
    /// Joining closes here; a race still alone here ends as "nobody joined".
    var halfway: Date { RaceRules.halfway(start: startDate, deadline: endDate) }

    /// Nil for a record that is not a race: a required field missing, a
    /// target or length outside the rules, a deadline before the start, or a
    /// title or emoji the create screen would refuse. (An entry's bad emoji
    /// falls back instead; a race's is part of what was validated.) `creator` is a seam for tests (records built in a test have none).
    init?(record: CKRecord, creator: CKRecord.ID? = nil) {
        guard record.recordType == Self.recordType,
              let title = record["title"] as? String,
              let targetSteps = recordInt(record["targetSteps"]),
              let startDate = record["startDate"] as? Date,
              let endDate = record["endDate"] as? Date,
              let authorName = record["authorName"] as? String,
              !authorName.isEmpty, authorName.count <= ContentFilter.nameLengthLimit,
              RaceRules.isValidTarget(targetSteps),
              endDate > startDate,
              RaceRules.isValidSpan(start: startDate, deadline: endDate),
              RaceRules.titleProblem(title) == nil,
              let emoji = record["emoji"] as? String, RaceRules.isSingleEmoji(emoji)
        else { return nil }
        self.id = record.recordID
        self.title = RaceRules.trimmedTitle(title)
        self.emoji = emoji
        self.targetSteps = targetSteps
        self.startDate = startDate
        self.endDate = endDate
        self.authorName = authorName
        self.authorAccount = CommunityAuthor.account(of: record, creator: creator)
    }

    /// A new Race record. CloudKit picks a random record name, which is what
    /// keeps a race unlisted: it is found only through its link.
    static func newRecord(title: String, emoji: String, targetSteps: Int, startDate: Date, endDate: Date,
                          authorName: String) -> CKRecord {
        let record = CKRecord(recordType: recordType)
        record["title"] = RaceRules.trimmedTitle(title)
        record["emoji"] = emoji
        record["targetSteps"] = targetSteps
        record["startDate"] = startDate
        record["endDate"] = endDate
        record["authorName"] = authorName
        return record
    }
}

extension Race: CommunityModerated {}

// MARK: - Race entry

struct RaceEntry: Identifiable, Equatable {
    static let recordType = "RaceEntry"
    /// Shown when an entry's emoji is not one emoji.
    static let defaultEmoji = "🏃"

    let id: CKRecord.ID
    let raceRecordName: String
    let displayName: String
    let emoji: String
    let steps: Int
    /// When this racer's total crossed the target. Nil until then, and nil
    /// when the record's value can't be true (see `init`).
    let finishedAt: Date?
    /// When this racer's phone last worked out `steps`. Nil if it never said.
    let syncedAt: Date?
    /// The account that created it (CloudKit's creator).
    let account: String?

    var author: CommunityAuthor { CommunityAuthor(name: displayName, account: account) }
    var hasFinished: Bool { finishedAt != nil }

    /// The most steps an entry may carry at `now`: 100,000 for every day
    /// since the start, counting a started day as whole, at least one day.
    static func maxSteps(for race: Race, now: Date) -> Int {
        let counted = min(now, race.endDate).timeIntervalSince(race.startDate)
        let days = max(1, Int((counted / 86_400).rounded(.up)))
        return days * RaceRules.maxStepsPerDay
    }

    /// Nil for an entry that is not one of `race`'s, misses a required field,
    /// or is tampered: negative steps, or more than `maxSteps`. A `finishedAt`
    /// is kept only when the steps reach the target and it lies between the
    /// start and the deadline. A bad emoji falls back to the default.
    /// `creator` is a seam for tests.
    init?(record: CKRecord, race: Race, now: Date, creator: CKRecord.ID? = nil) {
        guard record.recordType == Self.recordType,
              let raceRecordName = record["raceRecordName"] as? String,
              raceRecordName == race.recordName,
              let displayName = record["displayName"] as? String,
              !displayName.isEmpty, displayName.count <= ContentFilter.nameLengthLimit,
              let steps = recordInt(record["steps"]),
              steps >= 0, steps <= Self.maxSteps(for: race, now: now)
        else { return nil }
        self.id = record.recordID
        self.raceRecordName = raceRecordName
        self.displayName = displayName
        let emoji = record["emoji"] as? String ?? ""
        self.emoji = RaceRules.isSingleEmoji(emoji) ? emoji : Self.defaultEmoji
        self.steps = steps
        if let finished = record["finishedAt"] as? Date, steps >= race.targetSteps,
           finished >= race.startDate, finished <= race.endDate {
            self.finishedAt = finished
        } else {
            self.finishedAt = nil
        }
        self.syncedAt = record["syncedAt"] as? Date
        self.account = CommunityAuthor.account(of: record, creator: creator)
    }

    /// An entry built in memory (tests, previews and the fake store).
    init(id: CKRecord.ID, raceRecordName: String, displayName: String, emoji: String, steps: Int,
         finishedAt: Date?, syncedAt: Date?, account: String?) {
        self.id = id
        self.raceRecordName = raceRecordName
        self.displayName = displayName
        self.emoji = emoji
        self.steps = steps
        self.finishedAt = finishedAt
        self.syncedAt = syncedAt
        self.account = account
    }

    /// A new RaceEntry record: no steps yet, synced at `now`.
    static func newRecord(raceRecordName: String, displayName: String, emoji: String, now: Date) -> CKRecord {
        let record = CKRecord(recordType: recordType)
        record["raceRecordName"] = raceRecordName
        record["displayName"] = displayName
        record["emoji"] = emoji
        record["steps"] = 0
        record["syncedAt"] = now
        return record
    }

    /// `record` with a new total. `finishedAt` nil removes the field.
    static func updated(_ record: CKRecord, steps: Int, finishedAt: Date?, syncedAt: Date) -> CKRecord {
        record["steps"] = max(0, steps)
        record["finishedAt"] = finishedAt
        record["syncedAt"] = syncedAt
        return record
    }
}

extension RaceEntry: CommunityModerated {}
