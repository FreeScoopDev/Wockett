import Foundation
import HealthKit

// Races (slice R1): a racer's total and the moment it crossed the target,
// from Apple Health step buckets. The tally is pure; the HealthKit read is
// the one place Races touches Health, and it asks for nothing new (step
// count is already read by StepManager).

// MARK: - Buckets

/// Steps counted in one interval, as Health's statistics give them.
struct StepBucket: Equatable {
    let start: Date
    let end: Date
    let count: Double
}

/// A racer's total inside the race window, and when it reached the target.
struct RaceTally: Equatable {
    let steps: Int
    /// Nil until the total reaches the target.
    let finishedAt: Date?
}

enum RaceStepTally {
    /// Steps inside [start, min(now, deadline)]. A bucket that straddles an
    /// edge counts the share of its steps that falls inside, spread evenly
    /// over the bucket; a bucket wholly outside counts nothing. When the
    /// total reaches `target`, `finishedAt` is the crossing moment, linearly
    /// interpolated inside the bucket where the running total crosses.
    static func tally(buckets: [StepBucket], target: Int, start: Date, deadline: Date, now: Date) -> RaceTally {
        let windowEnd = min(now, deadline)
        guard windowEnd > start else { return RaceTally(steps: 0, finishedAt: nil) }
        var total = 0.0
        var finishedAt: Date?
        for bucket in buckets.sorted(by: { $0.start < $1.start }) where bucket.count > 0 {
            let from = max(bucket.start, start)
            let to = min(bucket.end, windowEnd)
            let length = bucket.end.timeIntervalSince(bucket.start)
            let counted: Double
            if length <= 0 {
                // An instant: inside or not.
                guard bucket.start >= start, bucket.start <= windowEnd else { continue }
                counted = bucket.count
            } else {
                guard to > from else { continue }
                counted = bucket.count * to.timeIntervalSince(from) / length
            }
            let before = total
            total += counted
            if finishedAt == nil, total >= Double(target) {
                let share = counted > 0 ? (Double(target) - before) / counted : 0
                finishedAt = from.addingTimeInterval(to.timeIntervalSince(from) * max(0, min(1, share)))
            }
        }
        return RaceTally(steps: saturatingInt(total.rounded(.down)), finishedAt: finishedAt)
    }
}

// MARK: - Source

/// Where a racer's step buckets come from: Health on a phone, a fake in tests.
protocol RaceStepSource {
    /// Step buckets covering [start, end]. Empty when Health has nothing or
    /// may not be read (Health never says a read was refused).
    func stepBuckets(from start: Date, to end: Date) async throws -> [StepBucket]
}

enum RaceProgress {
    /// This racer's tally for `race` at `now`. Steps always count from the
    /// race's start, also for a racer who joined late.
    static func myTally(race: Race, source: RaceStepSource, now: Date) async throws -> RaceTally {
        let end = min(now, race.endDate)
        guard end > race.startDate else { return RaceTally(steps: 0, finishedAt: nil) }
        let buckets = try await source.stepBuckets(from: race.startDate, to: end)
        return RaceStepTally.tally(buckets: buckets, target: race.targetSteps,
                                   start: race.startDate, deadline: race.endDate, now: now)
    }
}

/// Apple Health's step count in 5-minute buckets from the race's start.
/// A statistics collection query with a cumulative sum, so iPhone and Apple
/// Watch samples of the same steps are counted once, and samples typed into
/// Health by hand are left out.
final class HealthKitRaceStepSource: RaceStepSource {
    static let bucketLength = DateComponents(minute: 5)

    private let store: HKHealthStore

    init(store: HKHealthStore = HKHealthStore()) {
        self.store = store
    }

    /// Leaves out samples whose `HKMetadataKeyWasUserEntered` is true. A
    /// sample without the key (every sample a device records) is kept: its
    /// metadata value is nil, and nil is not equal to YES.
    static func notUserEntered() -> NSPredicate {
        NSPredicate(format: "metadata.%K != YES", HKMetadataKeyWasUserEntered)
    }

    /// The whole predicate: samples in [start, end], minus hand-entered ones.
    static func predicate(from start: Date, to end: Date) -> NSPredicate {
        NSCompoundPredicate(andPredicateWithSubpredicates: [
            HKQuery.predicateForSamples(withStart: start, end: end),
            notUserEntered()
        ])
    }

    func stepBuckets(from start: Date, to end: Date) async throws -> [StepBucket] {
        guard HKHealthStore.isHealthDataAvailable(), end > start else { return [] }
        let query = HKStatisticsCollectionQuery(
            quantityType: HKQuantityType(.stepCount),
            quantitySamplePredicate: Self.predicate(from: start, to: end),
            options: .cumulativeSum,
            anchorDate: start,
            intervalComponents: Self.bucketLength
        )
        return try await withCheckedThrowingContinuation { continuation in
            query.initialResultsHandler = { _, results, error in
                guard let results else {
                    // Read access never asked for: nothing to read yet, not a failure.
                    if let hkError = error as? HKError, hkError.code == .errorAuthorizationNotDetermined {
                        continuation.resume(returning: [])
                    } else {
                        continuation.resume(throwing: error ?? HKError(.errorHealthDataUnavailable))
                    }
                    return
                }
                var buckets: [StepBucket] = []
                results.enumerateStatistics(from: start, to: end) { stats, _ in
                    let count = stats.sumQuantity()?.doubleValue(for: .count()) ?? 0
                    guard count > 0 else { return }
                    // The last interval runs past `end`; only its part up to `end` was asked for.
                    buckets.append(StepBucket(start: stats.startDate, end: min(stats.endDate, end), count: count))
                }
                continuation.resume(returning: buckets)
            }
            store.execute(query)
        }
    }
}
