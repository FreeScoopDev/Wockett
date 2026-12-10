import Testing
import HealthKit
import Foundation
@testable import PoCSquat

/// Races R1: a racer's total from Health step buckets, the crossing moment,
/// the late joiner, and the predicate that leaves out hand-entered steps.
struct RaceStepTallyTests {

    private let start = Date(timeIntervalSince1970: 2_000_000_000)
    private let hour: TimeInterval = 3_600
    private var deadline: Date { start.addingTimeInterval(24 * hour) }

    private func bucket(_ from: TimeInterval, _ to: TimeInterval, _ count: Double) -> StepBucket {
        StepBucket(start: start.addingTimeInterval(from), end: start.addingTimeInterval(to), count: count)
    }

    private func tally(_ buckets: [StepBucket], target: Int = 10_000, now: Date? = nil) -> RaceTally {
        RaceStepTally.tally(buckets: buckets, target: target, start: start, deadline: deadline,
                            now: now ?? deadline.addingTimeInterval(hour))
    }

    @Test func sumsBucketsInsideTheWindow() {
        let result = tally([bucket(0, 300, 100), bucket(300, 600, 200)])
        #expect(result == RaceTally(steps: 300, finishedAt: nil))
    }

    @Test func bucketsWhollyOutsideCountNothing() {
        let result = tally([bucket(-600, -300, 5_000), bucket(0, 300, 100),
                            bucket(24 * hour, 24 * hour + 300, 5_000)])
        #expect(result.steps == 100)
    }

    /// Half the bucket lies before the start: half its steps count.
    @Test func bucketStraddlingTheStart() {
        #expect(tally([bucket(-150, 150, 400)]).steps == 200)
    }

    /// A quarter of the bucket lies before the deadline: a quarter counts.
    @Test func bucketStraddlingTheDeadline() {
        let end = 24 * hour
        #expect(tally([bucket(end - 75, end + 225, 400)]).steps == 100)
    }

    /// Before the deadline, the window ends at `now`.
    @Test func windowEndsAtNow() {
        let result = tally([bucket(0, 600, 600)], now: start.addingTimeInterval(300))
        #expect(result.steps == 300)
    }

    /// 9,000 before the crossing bucket; it holds 2,000 over 5 minutes, so the
    /// remaining 1,000 are reached halfway through it.
    @Test func crossingMomentIsInterpolated() {
        let result = tally([bucket(0, 3_600, 9_000), bucket(3_600, 3_900, 2_000), bucket(3_900, 4_200, 500)])
        #expect(result.steps == 11_500)
        #expect(result.finishedAt == start.addingTimeInterval(3_750))
    }

    @Test func crossingExactlyAtABucketEnd() {
        let result = tally([bucket(0, 300, 4_000), bucket(300, 600, 6_000)])
        #expect(result.finishedAt == start.addingTimeInterval(600))
    }

    @Test func crossingInsideAStraddlingBucketUsesOnlyItsInsidePart() {
        // Bucket [-300, 300] with 20,000 steps: 10,000 inside, over [0, 300].
        let result = tally([bucket(-300, 300, 20_000)])
        #expect(result.steps == 10_000)
        #expect(result.finishedAt == start.addingTimeInterval(300))
    }

    @Test func unsortedBucketsAreSortedFirst() {
        let result = tally([bucket(300, 600, 2_000), bucket(0, 300, 9_000)])
        #expect(result.finishedAt == start.addingTimeInterval(450))
    }

    @Test func nothingBeforeTheStart() {
        #expect(tally([bucket(0, 300, 100)], now: start.addingTimeInterval(-60)) == RaceTally(steps: 0, finishedAt: nil))
    }

    // MARK: Late joiner

    /// Records the interval it was asked for.
    private final class FakeSteps: RaceStepSource {
        let buckets: [StepBucket]
        var asked: (Date, Date)?
        init(_ buckets: [StepBucket]) { self.buckets = buckets }
        func stepBuckets(from start: Date, to end: Date) async throws -> [StepBucket] {
            asked = (start, end)
            return buckets
        }
    }

    /// Someone who joins 10 hours in still counts every step since the start.
    @Test func lateJoinerCountsFromTheRaceStart() async throws {
        let race = RaceRecordsTests.race(target: 10_000, days: 1)
        let joinedAt = race.startDate.addingTimeInterval(10 * hour)
        let now = joinedAt.addingTimeInterval(hour)
        let source = FakeSteps([
            StepBucket(start: race.startDate, end: race.startDate.addingTimeInterval(300), count: 6_000),
            StepBucket(start: joinedAt, end: joinedAt.addingTimeInterval(300), count: 1_000)
        ])
        let result = try await RaceProgress.myTally(race: race, source: source, now: now)
        #expect(source.asked?.0 == race.startDate)
        #expect(source.asked?.1 == now)
        #expect(result.steps == 7_000)
    }

    @Test func tallyAfterTheDeadlineAsksOnlyUpToIt() async throws {
        let race = RaceRecordsTests.race(target: 10_000, days: 1)
        let source = FakeSteps([])
        _ = try await RaceProgress.myTally(race: race, source: source, now: race.endDate.addingTimeInterval(5 * hour))
        #expect(source.asked?.1 == race.endDate)
    }

    // MARK: Health predicate

    /// The Simulator has no Health data, so the query itself can't be run
    /// here. This checks the predicate's text and evaluates it against
    /// samples built in memory: hand-entered steps out, everything else in.
    @Test func predicateLeavesOutHandEnteredSamples() {
        let format = HealthKitRaceStepSource.notUserEntered().predicateFormat
        #expect(format == "metadata.HKWasUserEntered != 1")
        func sample(_ metadata: [String: Any]?) -> HKQuantitySample {
            HKQuantitySample(type: HKQuantityType(.stepCount), quantity: HKQuantity(unit: .count(), doubleValue: 100),
                             start: start, end: start.addingTimeInterval(60), metadata: metadata)
        }
        let predicate = HealthKitRaceStepSource.notUserEntered()
        #expect(!predicate.evaluate(with: sample([HKMetadataKeyWasUserEntered: true])))
        #expect(predicate.evaluate(with: sample([HKMetadataKeyWasUserEntered: false])))
        #expect(predicate.evaluate(with: sample(nil)))
        #expect(predicate.evaluate(with: sample(["other": "x"])))
        let whole = HealthKitRaceStepSource.predicate(from: start, to: deadline).predicateFormat
        #expect(whole.contains("HKWasUserEntered"))
        #expect(HealthKitRaceStepSource.bucketLength == DateComponents(minute: 5))
    }
}
