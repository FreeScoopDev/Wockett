import Testing
import CloudKit
import Foundation
@testable import PoCSquat

/// Races R1: phase, places and ties, gaps, provisional and final results,
/// a late sync that changes the winner, the 24-hour rule and "nobody joined".
struct RaceStandingsTests {

    private let hour: TimeInterval = 3_600
    /// 20,000 steps over 3 days from `start`.
    private let race = RaceRecordsTests.race(target: 20_000, days: 3)
    private var start: Date { race.startDate }
    private var deadline: Date { race.endDate }

    private func at(_ hours: Double) -> Date { start.addingTimeInterval(hours * hour) }

    private func entry(_ name: String, steps: Int, finished: Double? = nil, synced: Double?) -> RaceEntry {
        RaceEntry(id: CKRecord.ID(recordName: name), raceRecordName: race.recordName, displayName: name,
                  emoji: "🐕", steps: steps, finishedAt: finished.map(at), syncedAt: synced.map(at),
                  account: "_\(name)")
    }

    private func standings(_ entries: [RaceEntry], now: Double, me: String? = nil) -> RaceStandings {
        RaceStandings.compute(race: race, entries: entries, now: at(now),
                              isMine: { $0.id.recordName == me })
    }

    // MARK: Phase

    @Test func phases() {
        let two = [entry("a", steps: 0, synced: 0), entry("b", steps: 0, synced: 0)]
        #expect(standings(two, now: -1).phase == .upcoming)
        #expect(standings(two, now: 0).phase == .running)
        #expect(standings(two, now: 71.9).phase == .running)
        #expect(standings(two, now: 72).phase == .ended)
    }

    @Test func endsWhenEveryoneHasFinished() {
        // a last synced before b finished: ended, but provisional until a syncs again.
        let waiting = standings([entry("a", steps: 20_000, finished: 10, synced: 10),
                                 entry("b", steps: 21_000, finished: 20, synced: 20)], now: 21)
        #expect(waiting.phase == .ended)
        #expect(waiting.endMoment == at(20))
        #expect(!waiting.isFinal && waiting.racersToSync == 1)
        #expect(waiting.winnerConfirmed, "both synced after a's winning moment")

        let done = standings([entry("a", steps: 20_400, finished: 10, synced: 20.5),
                              entry("b", steps: 21_000, finished: 20, synced: 20)], now: 21)
        #expect(done.isFinal && done.racersToSync == 0)
    }

    @Test func goesOnForTheOthersAfterOneFinishes() {
        let result = standings([entry("a", steps: 20_000, finished: 10, synced: 12),
                                entry("b", steps: 9_000, synced: 12)], now: 13)
        #expect(result.phase == .running)
        #expect(result.winningMoment == at(10))
        #expect(result.winnerConfirmed)
        #expect(!result.isFinal)
    }

    // MARK: Places, ties, gaps

    @Test func finishersFirstByTimeThenBySteps() {
        let result = standings([entry("slow", steps: 1_000, synced: 30),
                                entry("late", steps: 25_000, finished: 20, synced: 30),
                                entry("early", steps: 20_000, finished: 10, synced: 30),
                                entry("mid", steps: 15_000, synced: 30)], now: 30, me: "mid")
        #expect(result.places.map(\.entry.displayName) == ["early", "late", "mid", "slow"])
        #expect(result.places.map(\.place) == [1, 2, 3, 4])
        #expect(result.places.map(\.gapToAhead) == [nil, 0, 10_000, 14_000])
        #expect(result.myPlace == 3)
        #expect(result.myGap == 10_000)
    }

    @Test func exactTiesShareAPlaceAndSkipTheNext() {
        let result = standings([entry("a", steps: 5_000, synced: 5), entry("b", steps: 5_000, synced: 5),
                                entry("c", steps: 4_000, synced: 5), entry("d", steps: 3_000, synced: 5)],
                               now: 5, me: "b")
        #expect(result.places.map(\.place) == [1, 1, 3, 4])
        #expect(result.places.map(\.gapToAhead) == [nil, nil, 1_000, 1_000])
        #expect(result.myPlace == 1 && result.myGap == nil)
    }

    @Test func finishersTiedOnTimeAndStepsShareAPlace() {
        let result = standings([entry("a", steps: 20_000, finished: 10, synced: 11),
                                entry("b", steps: 20_000, finished: 10, synced: 11),
                                entry("c", steps: 20_500, finished: 10.5, synced: 11)], now: 11)
        #expect(result.places.map(\.place) == [1, 1, 3])
        #expect(result.winners.count == 2)
    }

    // MARK: Provisional and final

    /// A finished at 10:00 and synced. B last synced at 9:00, so the winner
    /// isn't confirmed. B's phone then syncs late: B crossed at 9:30, so B is
    /// the winner after all.
    @Test func lateSyncChangesTheWinner() {
        let before = standings([entry("a", steps: 20_000, finished: 10, synced: 10),
                                entry("b", steps: 15_000, synced: 9)], now: 11)
        #expect(before.winners.map(\.displayName) == ["a"])
        #expect(!before.winnerConfirmed)
        #expect(before.racersToSync == 1)

        let after = standings([entry("a", steps: 20_000, finished: 10, synced: 10),
                               entry("b", steps: 22_000, finished: 9.5, synced: 12)], now: 12)
        #expect(after.winners.map(\.displayName) == ["b"])
        #expect(after.winningMoment == at(9.5))
        #expect(after.winnerConfirmed)
        #expect(after.racersToSync == 0)
    }

    @Test func deadlineWithNobodyFinishedWaitsForSyncs() {
        let entries = [entry("a", steps: 18_000, synced: 72.5), entry("b", steps: 19_000, synced: 70)]
        let result = standings(entries, now: 73)
        #expect(result.phase == .ended)
        #expect(result.winningMoment == deadline)
        #expect(result.winners.map(\.displayName) == ["b"])
        #expect(!result.winnerConfirmed)
        #expect(!result.isFinal)
        #expect(result.racersToSync == 1)

        let synced = standings([entry("a", steps: 18_000, synced: 72.5), entry("b", steps: 19_500, synced: 74)],
                               now: 74)
        #expect(synced.isFinal && synced.winnerConfirmed && synced.racersToSync == 0)
    }

    /// One racer never syncs again: the result is final 24 hours after the
    /// deadline anyway, and not a moment before.
    @Test func finalTwentyFourHoursAfterTheDeadline() {
        let entries = [entry("a", steps: 18_000, synced: 72.5), entry("b", steps: 2_000, synced: 5)]
        let justBefore = standings(entries, now: 72 + 24 - 0.001)
        #expect(!justBefore.isFinal)
        #expect(justBefore.racersToSync == 1)
        let at24 = standings(entries, now: 72 + 24)
        #expect(at24.isFinal)
        #expect(at24.racersToSync == 0)
        #expect(!at24.winnerConfirmed, "b never synced past the deadline")
    }

    @Test func neverSyncedCountsAsWaiting() {
        let result = standings([entry("a", steps: 20_000, finished: 10, synced: 10),
                                entry("b", steps: 0, synced: nil)], now: 11)
        #expect(!result.winnerConfirmed && result.racersToSync == 1)
    }

    // MARK: Nobody joined

    @Test func aloneAtHalfwayIsNobodyJoined() {
        let alone = [entry("a", steps: 9_000, synced: 30)]
        let beforeHalfway = standings(alone, now: 35.9)
        #expect(!beforeHalfway.nobodyJoined && beforeHalfway.phase == .running)
        let atHalfway = standings(alone, now: 36)
        #expect(atHalfway.nobodyJoined)
        #expect(atHalfway.phase == .ended)
        #expect(atHalfway.endMoment == race.halfway)
        #expect(atHalfway.winners.isEmpty && !atHalfway.winnerConfirmed)
        #expect(atHalfway.isFinal)
    }

    @Test func aloneAndFinishedBeforeHalfwayIsNotAnEnd() {
        let result = standings([entry("a", steps: 20_000, finished: 20, synced: 20)], now: 21)
        #expect(result.phase == .running)
    }
}
