import Testing
import CloudKit
import Foundation
@testable import PoCSquat

/// Races R1: reading `Race` and `RaceEntry` records defensively. Anyone with
/// an iCloud account can write a public record, so a record outside the rules
/// is not shown, and an entry with an impossible total is dropped.
struct RaceRecordsTests {

    static let start = Date(timeIntervalSince1970: 2_000_000_000)
    static let day: TimeInterval = 86_400

    static func raceRecord(name: String = "race-1", title: String? = "Office race", emoji: String? = "🏁",
                           target: Any? = 20_000, start: Date? = start,
                           end: Date? = start.addingTimeInterval(3 * day),
                           author: String? = "BraveOtter42") -> CKRecord {
        let record = CKRecord(recordType: Race.recordType, recordID: CKRecord.ID(recordName: name))
        record["title"] = title
        record["emoji"] = emoji
        record["targetSteps"] = target as? CKRecordValue
        record["startDate"] = start
        record["endDate"] = end
        record["authorName"] = author
        return record
    }

    static func race(target: Int = 20_000, days: Double = 3) -> Race {
        Race(record: raceRecord(target: target, end: start.addingTimeInterval(days * day)))!
    }

    static func entryRecord(name: String = "entry-1", race: String = "race-1", displayName: String? = "CalmHeron31",
                            emoji: String? = "🐕", steps: Any? = 1_000, finishedAt: Date? = nil,
                            syncedAt: Date? = start, leftAt: Date? = nil) -> CKRecord {
        let record = CKRecord(recordType: RaceEntry.recordType, recordID: CKRecord.ID(recordName: name))
        record["raceRecordName"] = race
        record["displayName"] = displayName
        record["emoji"] = emoji
        record["steps"] = steps as? CKRecordValue
        record["finishedAt"] = finishedAt
        record["syncedAt"] = syncedAt
        record["leftAt"] = leftAt
        return record
    }

    // MARK: Race

    @Test func readsAValidRace() throws {
        let race = try #require(Race(record: Self.raceRecord(), creator: CKRecord.ID(recordName: "_alice")))
        #expect(race.title == "Office race" && race.emoji == "🏁" && race.targetSteps == 20_000)
        #expect(race.authorAccount == "_alice")
        #expect(race.halfway == Self.start.addingTimeInterval(1.5 * Self.day))
    }

    @Test func missingRequiredFieldIsNotARace() {
        #expect(Race(record: Self.raceRecord(title: nil)) == nil)
        #expect(Race(record: Self.raceRecord(target: nil)) == nil)
        #expect(Race(record: Self.raceRecord(start: nil)) == nil)
        #expect(Race(record: Self.raceRecord(end: nil)) == nil)
        #expect(Race(record: Self.raceRecord(author: nil)) == nil)
    }

    @Test func outOfRangeRaceIsNotARace() {
        #expect(Race(record: Self.raceRecord(target: 4_999)) == nil)
        #expect(Race(record: Self.raceRecord(target: 500_001)) == nil)
        #expect(Race(record: Self.raceRecord(target: 1e30)) == nil, "a huge Double saturates, not traps")
        #expect(Race(record: Self.raceRecord(target: Double.nan)) == nil)
        #expect(Race(record: Self.raceRecord(end: Self.start.addingTimeInterval(-Self.day))) == nil, "end before start")
        #expect(Race(record: Self.raceRecord(end: Self.start.addingTimeInterval(12 * 3_600))) == nil, "half a day")
        #expect(Race(record: Self.raceRecord(end: Self.start.addingTimeInterval(31 * Self.day))) == nil)
        #expect(Race(record: Self.raceRecord(title: String(repeating: "a", count: 41))) == nil)
        #expect(Race(record: Self.raceRecord(title: "bitch race")) == nil)
        #expect(Race(record: Self.raceRecord(target: 5_000, end: Self.start.addingTimeInterval(30 * Self.day))) != nil)
    }

    /// Unlike an entry's, a race's emoji was validated when it was made: a
    /// bad one means the record is not a race.
    @Test func badRaceEmojiIsNotARace() {
        #expect(Race(record: Self.raceRecord(emoji: "lol")) == nil)
        #expect(Race(record: Self.raceRecord(emoji: "🏁🏁")) == nil)
        #expect(Race(record: Self.raceRecord(emoji: nil)) == nil)
    }

    /// Reading allows a length up to an hour off whole days (a clock change),
    /// 1 day minus 1 h to 30 days plus 1 h, and nothing beyond.
    @Test func readLengthAllowsAnHourForClockChanges() {
        let hour: TimeInterval = 3_600
        func race(span: TimeInterval) -> Race? {
            Race(record: Self.raceRecord(target: 5_000, end: Self.start.addingTimeInterval(span)))
        }
        #expect(race(span: Self.day - hour) != nil)
        #expect(race(span: Self.day - hour - 1) == nil)
        #expect(race(span: 30 * Self.day + hour) != nil)
        #expect(race(span: 30 * Self.day + hour + 1) == nil)
    }

    @Test func wrongRecordTypeIsNotARace() {
        let valid = Self.raceRecord()
        let other = CKRecord(recordType: "Challenge", recordID: valid.recordID)
        for key in valid.allKeys() { other[key] = valid[key] }
        #expect(Race(record: valid) != nil)
        #expect(Race(record: other) == nil)
    }

    // MARK: Entry

    @Test func readsAValidEntry() throws {
        let race = Self.race()
        let entry = try #require(RaceEntry(record: Self.entryRecord(), race: race,
                                           now: Self.start.addingTimeInterval(3_600),
                                           creator: CKRecord.ID(recordName: "_bob")))
        #expect(entry.steps == 1_000 && entry.emoji == "🐕" && entry.account == "_bob")
        #expect(entry.syncedAt == Self.start && entry.finishedAt == nil)
    }

    @Test func entryOfAnotherRaceIsDropped() {
        #expect(RaceEntry(record: Self.entryRecord(race: "race-2"), race: Self.race(), now: Self.start) == nil)
    }

    @Test func entryMissingAFieldIsDropped() {
        let race = Self.race()
        #expect(RaceEntry(record: Self.entryRecord(displayName: nil), race: race, now: Self.start) == nil)
        #expect(RaceEntry(record: Self.entryRecord(steps: nil), race: race, now: Self.start) == nil)
    }

    /// 100,000 steps a day since the start, a started day counting as whole,
    /// and at least one day even before the start.
    @Test func tamperedTotalsAreDropped() {
        let race = Self.race(target: 50_000, days: 7)
        let early = Self.start.addingTimeInterval(-3_600)
        #expect(RaceEntry(record: Self.entryRecord(steps: -1), race: race, now: early) == nil)
        #expect(RaceEntry(record: Self.entryRecord(steps: 100_000), race: race, now: early) != nil)
        #expect(RaceEntry(record: Self.entryRecord(steps: 100_001), race: race, now: early) == nil)
        let dayAndABit = Self.start.addingTimeInterval(Self.day + 60)
        #expect(RaceEntry(record: Self.entryRecord(steps: 200_000), race: race, now: dayAndABit) != nil)
        #expect(RaceEntry(record: Self.entryRecord(steps: 200_001), race: race, now: dayAndABit) == nil)
        // Capped at the deadline: 7 days is the most there can ever be.
        let longAfter = Self.start.addingTimeInterval(40 * Self.day)
        #expect(RaceEntry(record: Self.entryRecord(steps: 700_000), race: race, now: longAfter) != nil)
        #expect(RaceEntry(record: Self.entryRecord(steps: 700_001), race: race, now: longAfter) == nil)
        #expect(RaceEntry(record: Self.entryRecord(steps: 1e30), race: race, now: longAfter) == nil)
    }

    /// A7: steps reach the target; not after `now`; not after the deadline;
    /// not before start + target / 100,000 days (20,000 steps: 0.2 days).
    @Test func finishedAtKeptOnlyWhenItCanBeTrue() throws {
        let race = Self.race(target: 20_000, days: 3)
        let fastest = Self.start.addingTimeInterval(0.2 * Self.day)
        let inside = Self.start.addingTimeInterval(Self.day)
        func finished(steps: Int = 20_000, at date: Date, now: Date = race.endDate.addingTimeInterval(Self.day))
            throws -> Date? {
            try #require(RaceEntry(record: Self.entryRecord(steps: steps, finishedAt: date), race: race, now: now))
                .finishedAt
        }
        #expect(try finished(at: inside) == inside)
        #expect(try finished(steps: 19_999, at: inside) == nil, "short of the target")
        #expect(try finished(at: fastest) == fastest, "as fast as 100,000 steps a day allows")
        #expect(try finished(at: fastest.addingTimeInterval(-1)) == nil, "faster than 100,000 steps a day")
        #expect(try finished(at: Self.start.addingTimeInterval(-1)) == nil, "before the start")
        #expect(try finished(at: race.endDate) == race.endDate)
        #expect(try finished(at: race.endDate.addingTimeInterval(1)) == nil, "after the deadline")
        #expect(try finished(at: inside, now: inside) == inside, "at now")
        #expect(try finished(at: inside, now: inside.addingTimeInterval(-1)) == nil, "after now")
    }

    /// A1: `leftAt` is read, written by `left(_:at:)`, and left alone by `updated`.
    @Test func leftAtReadsBack() throws {
        let race = Self.race()
        let leftAt = Self.start.addingTimeInterval(Self.day)
        let racing = try #require(RaceEntry(record: Self.entryRecord(), race: race, now: leftAt))
        #expect(racing.leftAt == nil && !racing.hasLeft && !racing.isHidden)
        let left = RaceEntry.left(Self.entryRecord(), at: leftAt)
        let read = try #require(RaceEntry(record: left, race: race, now: leftAt))
        #expect(read.leftAt == leftAt && read.hasLeft)
        let updated = RaceEntry.updated(left, steps: 5, finishedAt: nil, syncedAt: leftAt)
        #expect(updated["leftAt"] as? Date == leftAt)
    }

    /// A `leftAt` before the start or after `now` can't be true: not left.
    @Test func leftAtOutsideTheRaceIsIgnored() throws {
        let race = Self.race()
        let now = Self.start.addingTimeInterval(Self.day)
        func leftAt(_ date: Date) throws -> Date? {
            try #require(RaceEntry(record: Self.entryRecord(leftAt: date), race: race, now: now)).leftAt
        }
        #expect(try leftAt(Self.start) == Self.start)
        #expect(try leftAt(Self.start.addingTimeInterval(-1)) == nil, "before the start")
        #expect(try leftAt(now) == now)
        #expect(try leftAt(now.addingTimeInterval(1)) == nil, "after now")
    }

    @Test func badEntryEmojiFallsBack() throws {
        let race = Self.race()
        for bad: String? in ["🐕🐕", "x", nil] {
            let entry = try #require(RaceEntry(record: Self.entryRecord(emoji: bad), race: race, now: Self.start))
            #expect(entry.emoji == RaceEntry.defaultEmoji)
        }
    }

    @Test func newRecordsReadBack() throws {
        let record = Race.newRecord(title: "  Lunch laps  ", emoji: "🥪", targetSteps: 10_000,
                                    startDate: Self.start, endDate: Self.start.addingTimeInterval(Self.day),
                                    authorName: "BraveOtter42")
        let race = try #require(Race(record: record))
        #expect(race.title == "Lunch laps")
        let entryRecord = RaceEntry.newRecord(raceRecordName: race.recordName, displayName: "BraveOtter42",
                                              emoji: "🦦", now: Self.start)
        let entry = try #require(RaceEntry(record: entryRecord, race: race, now: Self.start))
        #expect(entry.steps == 0 && entry.syncedAt == Self.start)
        let later = Self.start.addingTimeInterval(3 * 3_600)   // 10,000 steps take at least 2.4 h
        let updated = RaceEntry.updated(entryRecord, steps: 10_000, finishedAt: later, syncedAt: later)
        let read = try #require(RaceEntry(record: updated, race: race, now: later))
        #expect(read.steps == 10_000 && read.finishedAt == later && read.syncedAt == later)
        let cleared = RaceEntry.updated(updated, steps: 10, finishedAt: nil, syncedAt: later)
        #expect(cleared["finishedAt"] == nil)
    }
}
