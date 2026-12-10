import Testing
import CloudKit
import Foundation
@testable import PoCSquat

/// Races R1: presets, validation bounds on both sides, the join window, and
/// a race made in a non-UTC time zone across a daylight-saving change.
struct RaceRulesTests {

    private let now = Date(timeIntervalSince1970: 2_000_000_000)
    private let hour: TimeInterval = 3_600
    private let day: TimeInterval = 86_400

    private func draft(title: String = "Office race", emoji: String = "🏁", target: Int = 20_000,
                       days: Int = 3, startIn: TimeInterval = 7_200) -> RaceDraft {
        RaceDraft(title: title, emoji: emoji, targetSteps: target, lengthDays: days,
                  startDate: now.addingTimeInterval(startIn))
    }

    // MARK: Presets

    @Test func presets() {
        #expect(RacePreset.dayDash.targetSteps == 10_000 && RacePreset.dayDash.lengthDays == 1)
        #expect(RacePreset.weekendRace.targetSteps == 20_000 && RacePreset.weekendRace.lengthDays == 3)
        #expect(RacePreset.weekRace.targetSteps == 50_000 && RacePreset.weekRace.lengthDays == 7)
        #expect(RacePreset.longHaul.targetSteps == 100_000 && RacePreset.longHaul.lengthDays == 14)
        #expect(RacePreset.custom.targetSteps == nil && RacePreset.custom.lengthDays == nil)
        let custom = RaceDraft(title: "x", emoji: "🏁", preset: .custom, startDate: now,
                               customTargetSteps: 33_000, customLengthDays: 9)
        #expect(custom.targetSteps == 33_000 && custom.lengthDays == 9)
        for preset in RacePreset.allCases where preset != .custom {
            #expect(RaceDraft(title: "Race", emoji: "🏁", preset: preset, startDate: now.addingTimeInterval(7_200))
                .problems(now: now).isEmpty, "\(preset) is a valid race")
        }
    }

    // MARK: Validation bounds

    @Test func validDraftHasNoProblems() {
        #expect(draft().problems(now: now).isEmpty)
    }

    @Test func targetBounds() {
        #expect(draft(target: 5_000).problems(now: now).isEmpty)
        #expect(draft(target: 4_999).problems(now: now) == [.targetTooLow])
        #expect(draft(target: 500_000).problems(now: now).isEmpty)
        #expect(draft(target: 500_001).problems(now: now) == [.targetTooHigh])
    }

    @Test func lengthBounds() {
        #expect(draft(days: 1).problems(now: now).isEmpty)
        #expect(draft(days: 0).problems(now: now) == [.lengthTooShort])
        #expect(draft(days: 30).problems(now: now).isEmpty)
        #expect(draft(days: 31).problems(now: now) == [.lengthTooLong])
    }

    @Test func startBounds() {
        #expect(draft(startIn: hour).problems(now: now).isEmpty)
        #expect(draft(startIn: hour - 1).problems(now: now) == [.startTooSoon])
        #expect(draft(startIn: 14 * day).problems(now: now).isEmpty)
        #expect(draft(startIn: 14 * day + 1).problems(now: now) == [.startTooLate])
    }

    @Test func titleRules() {
        #expect(draft(title: "   ").problems(now: now) == [.titleEmpty])
        #expect(draft(title: String(repeating: "a", count: 40)).problems(now: now).isEmpty)
        #expect(draft(title: "  " + String(repeating: "a", count: 40) + "  ").problems(now: now).isEmpty)
        #expect(draft(title: String(repeating: "a", count: 41)).problems(now: now) == [.titleTooLong])
        #expect(draft(title: "shit race").problems(now: now) == [.titleNotAllowed])
    }

    @Test func emojiRules() {
        for good in ["🏁", "🐕", "👍🏽", "🏳️‍🌈", "1️⃣", "🇬🇧", "❤️"] {
            #expect(RaceRules.isSingleEmoji(good), "\(good) is one emoji")
        }
        for bad in ["", "a", "1", "#", "🏁🏁", "🏁a", "©"] {
            #expect(!RaceRules.isSingleEmoji(bad), "\(bad) is not one emoji")
        }
        #expect(draft(emoji: "AB").problems(now: now) == [.emojiInvalid])
    }

    /// A6: one character is not enough; the first scalar must be shown as an
    /// emoji, and what follows may only be emoji modifiers or joined emoji.
    @Test func emojiRuleRefusesMarksAndText() {
        for good in ["👩‍💻", "🏴󠁧󠁢󠁳󠁣󠁴󠁿", "#️⃣", "✌🏿", "☺️"] {
            #expect(RaceRules.isSingleEmoji(good), "\(good) is one emoji")
        }
        // One character each, but not emoji.
        for bad in ["1\u{0301}", "#\u{0301}", "🏁\u{0301}", "☺", "✌", "👩\u{200D}", "1\u{20E3}\u{0301}"] {
            #expect(bad.count == 1)
            #expect(!RaceRules.isSingleEmoji(bad), "\(bad.unicodeScalars.map(\.value)) is not one emoji")
        }
    }

    /// Tags only make a subdivision flag; an emoji is at most 16 scalars.
    @Test func emojiTagsAndLength() {
        let tags = "\u{E0067}\u{E0062}\u{E0065}\u{E006E}\u{E0067}"
        #expect(RaceRules.isSingleEmoji("🏴" + tags + "\u{E007F}"), "England's flag")
        #expect(!RaceRules.isSingleEmoji("😀" + tags + "\u{E007F}"), "tags after a face")
        #expect(!RaceRules.isSingleEmoji("🏴" + tags), "no cancel tag at the end")
        let sixteen = "🏴" + String(repeating: "\u{E0067}", count: 14) + "\u{E007F}"
        let seventeen = "🏴" + String(repeating: "\u{E0067}", count: 15) + "\u{E007F}"
        #expect(sixteen.unicodeScalars.count == 16 && seventeen.count == 1)
        #expect(RaceRules.isSingleEmoji(sixteen))
        #expect(!RaceRules.isSingleEmoji(seventeen), "17 scalars")
    }

    @Test func everyProblemIsReported() throws {
        let bad = draft(title: "", emoji: "x", target: 1, days: 99, startIn: 0)
        #expect(bad.problems(now: now) == [.titleEmpty, .emojiInvalid, .targetTooLow, .lengthTooLong, .startTooSoon])
        #expect(throws: RaceProblem.titleEmpty) { try bad.validate(now: now) }
        try draft().validate(now: now)
    }

    // MARK: Join window

    private let start = Date(timeIntervalSince1970: 2_000_000_000)
    private var deadline: Date { start.addingTimeInterval(4 * day) }

    @Test func joinAllowedBeforeStartAndUntilHalfway() {
        #expect(RaceJoinWindow.refusal(start: start, deadline: deadline, entryCount: 1, hasOwnEntry: false,
                                       now: start.addingTimeInterval(-day)) == nil)
        #expect(RaceJoinWindow.refusal(start: start, deadline: deadline, entryCount: 7, hasOwnEntry: false,
                                       now: start.addingTimeInterval(2 * day - 1)) == nil)
    }

    @Test func joinRefusals() {
        #expect(RaceJoinWindow.refusal(start: start, deadline: deadline, entryCount: 1, hasOwnEntry: false,
                                       now: start.addingTimeInterval(2 * day)) == .pastHalfway)
        #expect(RaceJoinWindow.refusal(start: start, deadline: deadline, entryCount: 8, hasOwnEntry: false,
                                       now: start) == .full)
        #expect(RaceJoinWindow.refusal(start: start, deadline: deadline, entryCount: 2, hasOwnEntry: true,
                                       now: start) == .alreadyJoined)
    }

    // MARK: Time zones

    /// A 1-day race starting 9:00 the day before US clocks go back ends at
    /// 9:00 local the next day: 25 hours. The record reader accepts that span,
    /// and halfway is the instant in the middle, whatever the zone.
    @Test func nonUTCTimeZoneAcrossDaylightSaving() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/New_York"))
        let start = try #require(calendar.date(from: DateComponents(year: 2026, month: 10, day: 31, hour: 9)))
        let deadline = try #require(RaceRules.deadline(start: start, lengthDays: 1, calendar: calendar))
        #expect(deadline.timeIntervalSince(start) == 25 * hour)
        #expect(calendar.component(.hour, from: deadline) == 9)
        #expect(RaceRules.isValidSpan(start: start, deadline: deadline))
        #expect(RaceRules.halfway(start: start, deadline: deadline) == start.addingTimeInterval(12.5 * hour))

        // Spring forward: 23 hours, still a valid 1-day race.
        let spring = try #require(calendar.date(from: DateComponents(year: 2027, month: 3, day: 13, hour: 9)))
        let springEnd = try #require(RaceRules.deadline(start: spring, lengthDays: 1, calendar: calendar))
        #expect(springEnd.timeIntervalSince(spring) == 23 * hour)
        #expect(RaceRules.isValidSpan(start: spring, deadline: springEnd))

        let record = Race.newRecord(title: "Fall back", emoji: "🍂", targetSteps: 10_000,
                                    startDate: start, endDate: deadline, authorName: "BraveOtter42")
        #expect(Race(record: record) != nil)
    }
}
