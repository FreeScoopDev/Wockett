import Testing
import CloudKit
import Foundation
@testable import PoCSquat

/// Races R2: the race link and the share message. The link is built and read
/// by one rule, the same as `ChallengeLink`'s, and anything else is refused.
@MainActor
struct RaceLinkTests {

    @Test func buildsAndReadsTheSameLink() throws {
        let url = try #require(RaceLink.url(for: "AbC-123_x"))
        #expect(url.absoluteString == "https://wockett.app/r/?id=AbC-123_x")
        #expect(RaceLink.recordName(from: url) == "AbC-123_x")
    }

    @Test func refusesToBuildAnInvalidID() {
        #expect(RaceLink.url(for: "") == nil)
        #expect(RaceLink.url(for: "a/b") == nil)
        #expect(RaceLink.url(for: String(repeating: "a", count: ChallengeLink.maxIDLength + 1)) == nil)
    }

    @Test func refusesHostileLinks() throws {
        let hostile = [
            "http://wockett.app/r/?id=abc",                 // not https
            "https://wockett.app.evil.example/r/?id=abc",   // look-alike host
            "https://evil.example/r/?id=abc",               // other host
            "https://wockett.app/c/?id=abc",                // a challenge link
            "https://wockett.app/r/x/?id=abc",              // other path
            "https://wockett.app/r/?id=abc&id=def",         // two ids
            "https://wockett.app/r/?id=",                   // empty id
            "https://wockett.app/r/",                       // no id
            "https://wockett.app/r/?id=ab%2Fcd",            // a slash, encoded
            "https://wockett.app/r/?id=..%2F..%2Fetc",      // a path escape
            "https://wockett.app/r/?id=abc%20def",          // a space
            "https://wockett.app/r/?id=%F0%9F%8F%81",       // an emoji
            "https://wockett.app/r/?id=" + String(repeating: "a", count: ChallengeLink.maxIDLength + 1)
        ]
        for text in hostile {
            let url = try #require(URL(string: text))
            #expect(RaceLink.recordName(from: url) == nil, "accepted \(text)")
        }
    }

    @Test func acceptsThePathWithoutItsSlash() throws {
        let url = try #require(URL(string: "https://wockett.app/r?id=abc"))
        #expect(RaceLink.recordName(from: url) == "abc")
    }

    @Test func inboxHoldsOnlyRaceLinks() throws {
        let inbox = RaceLinkInbox()
        #expect(!inbox.post(try #require(URL(string: "https://wockett.app/c/?id=abc"))))
        #expect(inbox.consume() == nil)
        #expect(inbox.post(try #require(URL(string: "https://wockett.app/r/?id=abc"))))
        #expect(inbox.consume() == "abc")
        #expect(inbox.consume() == nil)
    }

    // MARK: Share message

    private func race(title: String = "Office race") throws -> Race {
        let start = Date(timeIntervalSince1970: 2_000_000_000)
        let record = Race.newRecord(title: title, emoji: "🏁", targetSteps: 20_000, startDate: start,
                                    endDate: start.addingTimeInterval(3 * 86_400), authorName: "CalmHeron31")
        return try #require(Race(record: record, creator: CKRecord.ID(recordName: "_them")))
    }

    @Test func shareMessageHasTitleTargetStartAndLink() throws {
        let race = try race()
        let utc = try #require(TimeZone(identifier: "UTC"))
        let text = RaceShareMessage.text(for: race, isCreator: true, locale: Locale(identifier: "en_US"),
                                         timeZone: utc)
        #expect(text.contains("\"Office race\""))
        #expect(text.contains("20,000 steps"))
        #expect(text.contains(RaceShareMessage.startText(race.startDate, locale: Locale(identifier: "en_US"),
                                                         timeZone: utc)))
        #expect(text.hasSuffix("https://wockett.app/r/?id=\(race.recordName)"))
        #expect(text.hasPrefix("Join my "))
        #expect(RaceShareMessage.text(for: race, isCreator: false).hasPrefix("Join the "))
    }

    @Test func shareMessageNamesNoRacer() throws {
        let race = try race()
        let text = RaceShareMessage.text(for: race, isCreator: false)
        // Not even the creator's generated name.
        #expect(!text.contains("CalmHeron31"))
    }

    @Test func startTextShowsTheYearOnlyWhenItIsNotThisYear() throws {
        let utc = try #require(TimeZone(identifier: "UTC"))
        let us = Locale(identifier: "en_US")
        let start = Date(timeIntervalSince1970: 2_000_000_000) // Wed, May 18, 2033, 03:33 UTC
        let sameYear = RaceShareMessage.startText(start, now: start.addingTimeInterval(-86_400), locale: us,
                                                  timeZone: utc)
        #expect(sameYear == "Wed, May 18 at 3:33\u{202F}AM")
        let nextYear = RaceShareMessage.startText(start, now: start.addingTimeInterval(-200 * 86_400), locale: us,
                                                  timeZone: utc)
        #expect(nextYear.contains("2033"))
        #expect(!sameYear.contains("2033"))
        // The invitation says the start the same way.
        let race = try race()
        #expect(RaceShareMessage.text(for: race, isCreator: true, now: start, locale: us, timeZone: utc)
            .contains("It starts \(sameYear)."))
    }
}
