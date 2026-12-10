import Testing
import Foundation
@testable import PoCSquat

/// Races R3: which pings a change in the standings earns. Pure: snapshots
/// in, pings out, no notification center.
struct RacePingDecisionTests {

    private let now = Date(timeIntervalSince1970: 2_000_000_000)
    private let hour: TimeInterval = 3_600

    /// Places by key; "me" is this phone's racer.
    private func snap(_ places: [String: Int], finished: Set<String> = [], firsts: [String] = [],
                      phase: RaceSnapshot.Phase = .running, confirmed: Bool = false, final: Bool = false,
                      me: String? = "me", left: Set<String> = []) -> RaceSnapshot {
        RaceSnapshot(phase: phase, places: places, finished: finished, firstFinishers: firsts, myKey: me,
                     winnerConfirmed: confirmed, isFinal: final, left: left)
    }

    private func decide(_ previous: RaceSnapshot?, _ current: RaceSnapshot,
                        settings: RacePingSettings = .on, lastPassed: Date? = nil) -> [RacePing] {
        RacePingDecision.decide(previous: previous, current: current, now: now, settings: settings,
                                lastPassedPing: lastPassed)
    }

    // MARK: Passed

    @Test func aRacerWhoWasBehindAndIsNowAheadPings() {
        let pings = decide(snap(["me": 1, "sam": 2, "ali": 3]), snap(["sam": 1, "me": 2, "ali": 3]))
        #expect(pings == [.passed(by: ["sam"])])
    }

    @Test func severalPassersAreOnePing() {
        let pings = decide(snap(["me": 1, "sam": 2, "ali": 3]), snap(["ali": 1, "sam": 2, "me": 3]))
        #expect(pings == [.passed(by: ["ali", "sam"])])
        let copy = RacePingCopy.message(for: pings[0], info: info, names: ["ali": "Ali", "sam": "Sam"])
        #expect(copy.body.hasPrefix("2 racers have passed you"))
    }

    @Test func atMostOnePassedPingInThreeHours() {
        let before = snap(["me": 1, "sam": 2])
        let after = snap(["sam": 1, "me": 2])
        #expect(decide(before, after, lastPassed: now.addingTimeInterval(-3 * hour + 60)).isEmpty)
        #expect(decide(before, after, lastPassed: now.addingTimeInterval(-3 * hour)) == [.passed(by: ["sam"])])
    }

    @Test func myOwnMovesNeverPing() {
        // I passed Sam.
        #expect(decide(snap(["sam": 1, "me": 2]), snap(["me": 1, "sam": 2])).isEmpty)
        // A racer new to the standings appears ahead: not a pass.
        #expect(decide(snap(["me": 1]), snap(["new": 1, "me": 2])).isEmpty)
        // A racer who was level with me (shared place) is now ahead: not "behind".
        #expect(decide(snap(["me": 1, "sam": 1]), snap(["sam": 1, "me": 2])).isEmpty)
        // Someone ahead stays ahead while I drop: nobody passed me.
        #expect(decide(snap(["sam": 1, "me": 2, "ali": 3]), snap(["sam": 1, "me": 2, "ali": 3])).isEmpty)
    }

    @Test func aRacerWhoLeftBetweenMySyncsNeverPasses() {
        let pings = decide(snap(["me": 1, "sam": 2]), snap(["sam": 1, "me": 2], left: ["sam"]))
        #expect(pings.isEmpty)
    }

    @Test func droppingBelowALeftRacersFrozenTotalNeverPings() {
        // Sam left behind me; my total dropped (Health removed samples) below Sam's frozen one.
        let pings = decide(snap(["me": 1, "sam": 2, "ali": 3], left: ["sam"]),
                           snap(["sam": 1, "me": 2, "ali": 3], left: ["sam"]))
        #expect(pings.isEmpty)
    }

    @Test func passesOnlyWhileTheRaceRunsAndIHaveNotFinished() {
        #expect(decide(snap(["me": 1, "sam": 2]), snap(["sam": 1, "me": 2], phase: .ended)).isEmpty)
        #expect(decide(snap(["me": 1, "sam": 2], finished: ["me"], firsts: ["me"]),
                       snap(["sam": 1, "me": 2], finished: ["me", "sam"], firsts: ["sam"])).isEmpty)
    }

    // MARK: Finishes

    @Test func onlyTheFirstFinisherPings() {
        let first = decide(snap(["sam": 1, "me": 2]), snap(["sam": 1, "me": 2], finished: ["sam"], firsts: ["sam"]))
        #expect(first == [.someoneFinished("sam")])
        // A second finisher: nothing.
        let second = decide(snap(["sam": 1, "ali": 2, "me": 3], finished: ["sam"], firsts: ["sam"]),
                            snap(["sam": 1, "ali": 2, "me": 3], finished: ["sam", "ali"], firsts: ["sam"]))
        #expect(second.isEmpty)
    }

    @Test func iAmNeverTheSomeoneWhoFinished() {
        let pings = decide(snap(["me": 1, "sam": 2]), snap(["me": 1, "sam": 2], finished: ["me"], firsts: ["me"]))
        #expect(pings == [.youFinished(place: 1, provisional: true)])
    }

    @Test func myFinishSaysProvisionalUntilTheWinnerIsConfirmed() {
        let confirmed = decide(snap(["me": 1, "sam": 2]),
                               snap(["me": 1, "sam": 2], finished: ["me"], firsts: ["me"], confirmed: true))
        #expect(confirmed == [.youFinished(place: 1, provisional: false)])
        let second = decide(snap(["sam": 1, "me": 2], finished: ["sam"], firsts: ["sam"]),
                            snap(["sam": 1, "me": 2], finished: ["sam", "me"], firsts: ["sam"], confirmed: true))
        #expect(second == [.youFinished(place: 2, provisional: true)])
    }

    // MARK: Final

    @Test func finalPingsOnceWithMyPlaceAndNothingElse() {
        let previous = snap(["sam": 1, "me": 2, "ali": 3], phase: .ended)
        let final = snap(["sam": 1, "me": 2, "ali": 3], finished: ["sam"], firsts: ["sam"], phase: .ended,
                         confirmed: true, final: true)
        #expect(decide(previous, final) == [.resultFinal(place: 2, racers: 3)])
        // Already final last time: never again.
        #expect(decide(final, final).isEmpty)
    }

    // MARK: Off, muted, first sync, not racing

    @Test func mutedOrSwitchedOffPingsNothing() {
        let before = snap(["me": 1, "sam": 2])
        let after = snap(["sam": 1, "me": 2], finished: ["sam"], firsts: ["sam"])
        #expect(!decide(before, after).isEmpty, "the same change pings when allowed")
        #expect(decide(before, after, settings: RacePingSettings(raceUpdatesOn: true, raceMuted: true)).isEmpty)
        #expect(decide(before, after, settings: RacePingSettings(raceUpdatesOn: false, raceMuted: false)).isEmpty)
    }

    @Test func theFirstSyncAfterJoiningLatePingsNothing() {
        let late = snap(["sam": 1, "ali": 2, "me": 3], finished: ["sam"], firsts: ["sam"])
        #expect(decide(nil, late).isEmpty)
        #expect(decide(nil, snap(["sam": 1, "me": 2], phase: .ended, final: true)).isEmpty)
    }

    @Test func aPhoneThatIsNotRacingPingsNothing() {
        #expect(decide(snap(["a": 1, "b": 2], me: nil),
                       snap(["b": 1, "a": 2], finished: ["b"], firsts: ["b"], me: nil)).isEmpty)
    }

    // MARK: Copy

    private let info = RaceSyncInfo(title: "Office race", emoji: "🏁", targetSteps: 20_000,
                                    startDate: Date(timeIntervalSince1970: 2_000_000_000),
                                    endDate: Date(timeIntervalSince1970: 2_000_000_000 + 3 * 86_400))

    @Test func copyNamesTheRacerAndNeverClaimsLiveTiming() {
        let pings: [RacePing] = [.passed(by: ["sam"]), .passed(by: ["sam", "ali"]), .someoneFinished("sam"),
                                 .youFinished(place: 1, provisional: true),
                                 .youFinished(place: 1, provisional: false),
                                 .youFinished(place: 3, provisional: true),
                                 .resultFinal(place: 1, racers: 4), .resultFinal(place: 2, racers: 4)]
        var all = pings.map { RacePingCopy.message(for: $0, info: info, names: ["sam": "Sam", "ali": "Ali"]) }
        all += [RacePingCopy.start(info), RacePingCopy.endingSoon(info)]
        for message in all {
            let text = (message.title + " " + message.body).lowercased()
            #expect(!text.contains("just now") && !text.contains("right now") && !text.contains("live"), "\(text)")
        }
        #expect(all[0].body.hasPrefix("Sam has passed you"))
        #expect(all[2].body.hasPrefix("Sam has reached the finish"))
        #expect(all[5].body.hasPrefix("3rd place so far"))
        #expect(all[7].body == "You finished 2nd of 4.")
    }

    @Test func ordinalsAreEnglishWhateverThePhonesRegion() throws {
        // The whole Locale, not its identifier: an English-region simulator's
        // own locale is also "en_US", but it carries the phone's settings.
        let locale = try #require(RacePingCopy.ordinalFormatter().locale)
        #expect(locale == Locale(identifier: "en_US"))
        #expect(locale != Locale.autoupdatingCurrent)
        #expect(RacePingCopy.ordinal(2) == "2nd")
    }

    // MARK: Memory

    /// A blob a build before `left` existed wrote: it must still decode, or
    /// `RaceSyncMemory` (decoded whole with `try?`) would lose every race.
    @Test func anOldFormatStoredBlobStillDecodes() throws {
        let name = "RacePingDecisionTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let old = """
        {"raceA":{"info":{"title":"Office race","emoji":"🏁","targetSteps":20000,"startDate":0,"endDate":259200},\
        "snapshot":{"phase":"running","places":{"me":1,"sam":2},"finished":[],"firstFinishers":[],"myKey":"me",\
        "winnerConfirmed":false,"isFinal":false,"nobodyJoined":false}}}
        """
        defaults.set(Data(old.utf8), forKey: RaceSyncMemory.recordsKey)
        let snapshot = try #require(RaceSyncMemory(defaults: defaults).record("raceA")?.snapshot)
        #expect(snapshot.places == ["me": 1, "sam": 2])
        #expect(snapshot.left.isEmpty)
    }

    @Test func endingSoonIsThreeHoursAheadOrOneForADayRace() {
        let start = now
        let day = start.addingTimeInterval(86_400)
        let week = start.addingTimeInterval(7 * 86_400)
        #expect(RaceNotifications.endingSoonDate(start: start, deadline: day) == day.addingTimeInterval(-hour))
        #expect(RaceNotifications.endingSoonDate(start: start, deadline: week) == week.addingTimeInterval(-3 * hour))
        // A one-day race over a clock change (25 h) is still a one-day race.
        let longDay = start.addingTimeInterval(86_400 + hour)
        #expect(RaceNotifications.endingSoonDate(start: start, deadline: longDay) == longDay.addingTimeInterval(-hour))
    }
}
