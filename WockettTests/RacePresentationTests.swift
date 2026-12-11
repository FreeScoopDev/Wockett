import Testing
import CloudKit
import Foundation
@testable import PoCSquat

/// Races R2: where markers sit on the course, the headline's wording, and
/// the private labels kept on this phone.
@MainActor
struct RacePresentationTests {

    private let now = Date(timeIntervalSince1970: 2_000_000_000)
    private let hour: TimeInterval = 3_600
    private let us = Locale(identifier: "en_US")

    private static func freshDefaults() -> UserDefaults {
        let name = "RacePresentationTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name) ?? .standard
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    // MARK: Marker positions

    private func racer(_ id: String, _ steps: Int) -> RaceTrackLayout.Racer {
        RaceTrackLayout.Racer(id: id, steps: steps)
    }

    @Test func fractionIsClampedToTheCourse() {
        #expect(RaceTrackLayout.fraction(steps: 0, target: 20_000) == 0)
        #expect(RaceTrackLayout.fraction(steps: 10_000, target: 20_000) == 0.5)
        #expect(RaceTrackLayout.fraction(steps: 20_000, target: 20_000) == 1)
        #expect(RaceTrackLayout.fraction(steps: 31_000, target: 20_000) == 1)
        #expect(RaceTrackLayout.fraction(steps: -5, target: 20_000) == 0)
        #expect(RaceTrackLayout.fraction(steps: 500, target: 0) == 0)
    }

    @Test func apartRacersShareTheCourseLane() {
        let markers = RaceTrackLayout.markers(for: [racer("a", 0), racer("b", 10_000), racer("c", 25_000)],
                                              target: 20_000, phase: .running, minSpacing: 0.1)
        #expect(markers.map(\.id) == ["a", "b", "c"])
        #expect(markers.map(\.fraction) == [0, 0.5, 1])
        #expect(markers.map(\.lane) == [0, 0, 0])
        #expect(RaceTrackLayout.laneCount(markers) == 1)
    }

    @Test func overlappingRacersFanOutLeaderOnTheCourse() {
        // b leads; a and c are within one marker of b and of each other.
        let markers = RaceTrackLayout.markers(for: [racer("a", 9_800), racer("b", 10_000), racer("c", 9_900),
                                                    racer("d", 2_000)],
                                              target: 20_000, phase: .running, minSpacing: 0.05)
        let lanes = Dictionary(uniqueKeysWithValues: markers.map { ($0.id, $0.lane) })
        #expect(lanes == ["b": 0, "c": 1, "a": 2, "d": 0])
        #expect(RaceTrackLayout.laneCount(markers) == 3)
    }

    @Test func tiesAreLaidOutTheSameEveryTime() {
        let one = RaceTrackLayout.markers(for: [racer("y", 5_000), racer("x", 5_000)],
                                          target: 20_000, phase: .running, minSpacing: 0.1)
        let two = RaceTrackLayout.markers(for: [racer("x", 5_000), racer("y", 5_000)],
                                          target: 20_000, phase: .running, minSpacing: 0.1)
        #expect(one.first { $0.id == "x" }?.lane == 0)
        #expect(two.first { $0.id == "x" }?.lane == 0)
        #expect(one.first { $0.id == "y" }?.lane == 1)
    }

    @Test func beforeTheStartEveryoneIsOnTheLine() {
        let markers = RaceTrackLayout.markers(for: [racer("a", 4_000), racer("b", 12_000)],
                                              target: 20_000, phase: .upcoming, minSpacing: 0.1)
        #expect(markers.map(\.fraction) == [0, 0])
        #expect(Set(markers.map(\.lane)) == [0, 1])
    }

    // MARK: Headline

    /// A race that starts `startIn` from now and lasts 3 days.
    private func race(startIn: TimeInterval) throws -> Race {
        let start = now.addingTimeInterval(startIn)
        let record = Race.newRecord(title: "Office race", emoji: "🏁", targetSteps: 20_000, startDate: start,
                                    endDate: start.addingTimeInterval(3 * 86_400), authorName: "CalmHeron31")
        return try #require(Race(record: record, creator: CKRecord.ID(recordName: "_me")))
    }

    private func entry(_ name: String, _ steps: Int, in race: Race, at time: Date) throws -> RaceEntry {
        let record = RaceEntry.newRecord(raceRecordName: race.recordName, displayName: name, emoji: "🐕",
                                         now: time)
        record["steps"] = steps
        return try #require(RaceEntry(record: record, race: race, now: time,
                                      creator: CKRecord.ID(recordName: "_\(name)"),
                                      createdAt: race.startDate.addingTimeInterval(-hour)))
    }

    /// The headline for "Me" racing against `others` (name, steps).
    private func headline(me: Int?, others: [(String, Int)], startIn: TimeInterval,
                          at offset: TimeInterval = 0) throws -> String {
        let race = try race(startIn: startIn)
        let time = now.addingTimeInterval(offset)
        var entries = try others.map { try entry($0.0, $0.1, in: race, at: time) }
        if let me { entries.append(try entry("Me", me, in: race, at: time)) }
        let isMine: (RaceEntry) -> Bool = { $0.displayName == "Me" }
        let standings = RaceStandings.compute(race: race, entries: entries, now: time, isMine: isMine)
        let rows = RaceRacerRow.rows(from: standings, isMine: isMine,
                                     labels: RaceLabelStore(defaults: Self.freshDefaults()))
        return RaceWording.headline(rows: rows, standings: standings, race: race, now: time, locale: us)
    }

    @Test func leadingSaysTheLeadOverTheNextRacer() throws {
        #expect(try headline(me: 9_000, others: [("Ann", 7_500), ("Bo", 3_000)], startIn: -hour)
                == "1st, 1,500 steps ahead of Ann.")
    }

    @Test func trailingSaysTheGapToTheRacerAhead() throws {
        #expect(try headline(me: 7_000, others: [("Ann", 9_000), ("Bo", 8_200)], startIn: -hour)
                == "3rd, 1,200 steps behind Bo.")
    }

    @Test func tiedSaysWithWhom() throws {
        #expect(try headline(me: 8_000, others: [("Ann", 8_000), ("Bo", 3_000)], startIn: -hour)
                == "Tied for 1st with Ann.")
    }

    @Test func aloneAsksForFriends() throws {
        #expect(try headline(me: 4_000, others: [], startIn: -hour)
                == "You're the only racer so far. Send the link to invite friends.")
    }

    @Test func beforeTheStartCountsWhoIsOnTheLine() throws {
        #expect(try headline(me: 0, others: [("Ann", 0), ("Bo", 0)], startIn: 2 * hour)
                == "You and 2 others are on the line.")
        #expect(try headline(me: 0, others: [("Ann", 0)], startIn: 2 * hour)
                == "You and 1 other are on the line.")
    }

    @Test func afterTheEndSaysHowItFinished() throws {
        // Ended a day ago; everyone synced after the end.
        #expect(try headline(me: 15_000, others: [("Ann", 12_000)], startIn: -4 * 86_400)
                == "You won, 3,000 steps ahead of Ann.")
        #expect(try headline(me: 11_000, others: [("Ann", 12_000)], startIn: -4 * 86_400)
                == "You finished 2nd, 1,000 steps behind Ann.")
    }

    @Test func leaveSaysWhichOfTheThreeHappens() throws {
        let upcoming = try race(startIn: hour)
        let running = try race(startIn: -hour)
        let ended = try race(startIn: -4 * 86_400)
        #expect(RaceWording.leaveMessage(race: upcoming, now: now, recorded: false).contains("entry is removed"))
        #expect(RaceWording.leaveMessage(race: running, now: now, recorded: false).contains("marked as left"))
        let final = RaceWording.leaveMessage(race: ended, now: now, recorded: true)
        #expect(final.contains("from your list on this phone"))
        #expect(!final.contains(RaceWording.leaveBeforeFinal))
        // Not yet in this phone's race history: leaving now loses it for the record and badges.
        let early = RaceWording.leaveMessage(race: ended, now: now, recorded: false)
        #expect(early.hasSuffix("for everyone else. " + RaceWording.leaveBeforeFinal))
        // The warning is only for a race that is over.
        #expect(!RaceWording.leaveMessage(race: upcoming, now: now, recorded: false).contains(RaceWording.leaveBeforeFinal))
        #expect(!RaceWording.leaveMessage(race: running, now: now, recorded: false).contains(RaceWording.leaveBeforeFinal))
    }

    @Test func syncedSaysHowLongAgo() {
        #expect(RaceWording.synced(nil, now: now) == "not synced yet")
        #expect(RaceWording.synced(now.addingTimeInterval(-20), now: now) == "synced just now")
        #expect(RaceWording.synced(now.addingTimeInterval(-2 * hour), now: now) == "synced 2 h ago")
    }

    // MARK: Labels

    @Test func labelIsKeptPerAccountAndTrimmed() {
        let store = RaceLabelStore(defaults: Self.freshDefaults())
        store.setLabel("  Sam from work \n", for: "_sam")
        #expect(store.label(for: "_sam") == "Sam from work")
        #expect(store.label(for: "_other") == nil)
        #expect(store.displayName("CalmFinch8", account: "_sam") == "CalmFinch8 (Sam from work)")
        #expect(store.displayName("CalmFinch8", account: "_other") == "CalmFinch8")
    }

    @Test func labelIsCutToTwentyCharacters() {
        let store = RaceLabelStore(defaults: Self.freshDefaults())
        store.setLabel(String(repeating: "x", count: 30), for: "_sam")
        #expect(store.label(for: "_sam")?.count == RaceLabelStore.maxLength)
        #expect(RaceLabelStore.maxLength == 20)
    }

    @Test func emptyLabelRemovesItAndNoAccountKeepsNothing() {
        let defaults = Self.freshDefaults()
        let store = RaceLabelStore(defaults: defaults)
        store.setLabel("Sam", for: "_sam")
        store.setLabel("   ", for: "_sam")
        #expect(store.label(for: "_sam") == nil)
        store.setLabel("Nobody", for: nil)
        #expect(store.label(for: nil) == nil)
        #expect((defaults.dictionary(forKey: RaceLabelStore.key) ?? [:]).isEmpty)
    }

    @Test func labelsSurviveANewStoreOnTheSameDefaults() {
        let defaults = Self.freshDefaults()
        RaceLabelStore(defaults: defaults).setLabel("Mum", for: "_mum")
        #expect(RaceLabelStore(defaults: defaults).label(for: "_mum") == "Mum")
    }
}
