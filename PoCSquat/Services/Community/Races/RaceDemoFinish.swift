#if DEBUG
import CloudKit
import Foundation

// Races (slice R4): the Debug seed's finished races (`-WKTRaceDemo`), for the
// result screen, the finish moment and the share card on a Simulator:
// - demo-won: final, I won; two racers tied for 3rd, one left.
// - demo-provisional: ended 3 hours ago, one racer still to sync; I
//   finished 2nd and everyone synced after my finish, so my card is offered.
// - demo-nofinish: final, nobody reached the target; the leader won.
// - demo-alone: nobody joined.
// Open one with `-WKTRaceDemoOpen <name>`. My own steps come from `Steps`,
// spread over hours so the crossing moment is a real one.
enum RaceDemoFinish {
    private static let day: TimeInterval = 86_400
    private static let hour: TimeInterval = 3_600

    /// My steps in one race: the total, spread evenly from the start over `over`.
    struct Spread {
        let count: Int
        let over: TimeInterval
    }

    private static func wonStart(_ now: Date) -> Date { now.addingTimeInterval(-9 * day) }
    private static func provisionalStart(_ now: Date) -> Date { now.addingTimeInterval(-3 * day - 3 * hour) }
    private static func longStart(_ now: Date) -> Date { now.addingTimeInterval(-14 * day - 30 * hour) }
    private static func aloneStart(_ now: Date) -> Date { now.addingTimeInterval(-3 * day) }

    /// My steps per race start in these races.
    static func spreads(now: Date) -> [Date: Spread] {
        [wonStart(now): Spread(count: 56_300, over: 6 * day),
         provisionalStart(now): Spread(count: 23_100, over: 2.5 * day),
         longStart(now): Spread(count: 88_410, over: 14 * day),
         aloneStart(now): Spread(count: 7_020, over: 20 * hour)]
    }

    /// The seed's step source: these races' starts from `spreads`, every
    /// other start from `base`.
    struct Steps: RaceStepSource {
        let base: RaceStepSource
        let spreads: [Date: Spread]
        func stepBuckets(from start: Date, to end: Date) async throws -> [StepBucket] {
            guard let spread = spreads[start] else { return try await base.stepBuckets(from: start, to: end) }
            return [StepBucket(start: start, end: start.addingTimeInterval(spread.over), count: Double(spread.count))]
        }
    }

    /// Puts the finished races in `store` and joins this phone to them.
    static func seed(store: InMemoryRaceRecordStore, me: String, myName: String, joined: inout [String: String],
                     now: Date) {
        var joinedHere: [String: String] = [:]
        func race(_ name: String, title: String, emoji: String, target: Int, start: Date, days: Double,
                  creator: String, author: String) {
            let record = Race.newRecord(title: title, emoji: emoji, targetSteps: target, startDate: start,
                                        endDate: start.addingTimeInterval(days * day), authorName: author)
            let named = CKRecord(recordType: Race.recordType, recordID: CKRecord.ID(recordName: name))
            for key in record.allKeys() { named[key] = record[key] }
            store.insert(named, creator: creator, createdAt: start.addingTimeInterval(-day))
        }
        func entry(_ race: String, _ id: String, name: String, emoji: String, steps: Int, synced: Date,
                   creator: String, finishedAt: Date? = nil, leftAt: Date? = nil, order: Int) {
            let record = CKRecord(recordType: RaceEntry.recordType, recordID: CKRecord.ID(recordName: "\(race)-\(id)"))
            record["raceRecordName"] = race
            record["displayName"] = name
            record["emoji"] = emoji
            record["steps"] = steps
            record["syncedAt"] = synced
            record["finishedAt"] = finishedAt
            record["leftAt"] = leftAt
            store.insert(record, creator: creator, createdAt: now.addingTimeInterval(-30 * day + Double(order)))
            if creator == me { joinedHere[race] = record.recordID.recordName }
        }

        // Won: a week race that ended two days ago (final).
        let wonStart = Self.wonStart(now)
        let wonEnd = wonStart.addingTimeInterval(7 * day)
        race("demo-won", title: "Week race", emoji: "🏆", target: 50_000, start: wonStart, days: 7,
             creator: me, author: myName)
        entry("demo-won", "me", name: myName, emoji: "🦊", steps: 0, synced: now, creator: me, order: 0)
        entry("demo-won", "a", name: "BraveOtter42", emoji: "🐢", steps: 50_000, synced: wonEnd.addingTimeInterval(hour),
              creator: "_demo_a", finishedAt: wonStart.addingTimeInterval(6 * day + 2 * hour), order: 1)
        entry("demo-won", "b", name: "CalmFinch8", emoji: "🐝", steps: 41_200, synced: wonEnd.addingTimeInterval(2 * hour),
              creator: "_demo_b", order: 2)
        entry("demo-won", "c", name: "MightyElk15", emoji: "🦖", steps: 41_200, synced: wonEnd.addingTimeInterval(5 * hour),
              creator: "_demo_c", order: 3)
        entry("demo-won", "d", name: "QuietLynx3", emoji: "🐧", steps: 12_050, synced: wonStart.addingTimeInterval(2 * day),
              creator: "_demo_d", leftAt: wonStart.addingTimeInterval(2 * day), order: 4)

        // Provisional: a weekend race that ended 3 hours ago; CalmFinch8 last
        // synced before the end (but after my finish).
        let provStart = Self.provisionalStart(now)
        race("demo-provisional", title: "Weekend race", emoji: "☀️", target: 20_000, start: provStart, days: 3,
             creator: "_demo_a", author: "BraveOtter42")
        entry("demo-provisional", "a", name: "BraveOtter42", emoji: "🐢", steps: 20_000, synced: now.addingTimeInterval(-hour),
              creator: "_demo_a", finishedAt: provStart.addingTimeInterval(day + 20 * hour), order: 0)
        entry("demo-provisional", "me", name: myName, emoji: "🦊", steps: 0, synced: now, creator: me, order: 1)
        entry("demo-provisional", "b", name: "CalmFinch8", emoji: "🐝", steps: 14_800, synced: now.addingTimeInterval(-8 * hour),
              creator: "_demo_b", order: 2)

        // Nobody finished: a long haul that ended 30 hours ago (final).
        let longStart = Self.longStart(now)
        race("demo-nofinish", title: "Long haul", emoji: "🔥", target: 100_000, start: longStart, days: 14,
             creator: "_demo_c", author: "MightyElk15")
        entry("demo-nofinish", "c", name: "MightyElk15", emoji: "🦖", steps: 92_480, synced: now.addingTimeInterval(-20 * hour),
              creator: "_demo_c", order: 0)
        entry("demo-nofinish", "me", name: myName, emoji: "🦊", steps: 0, synced: now, creator: me, order: 1)
        entry("demo-nofinish", "a", name: "BraveOtter42", emoji: "🐢", steps: 61_020, synced: now.addingTimeInterval(-25 * hour),
              creator: "_demo_a", order: 2)

        // Nobody joined: a day dash nobody else came to.
        let aloneStart = Self.aloneStart(now)
        race("demo-alone", title: "Day dash", emoji: "🎯", target: 10_000, start: aloneStart, days: 1,
             creator: me, author: myName)
        entry("demo-alone", "me", name: myName, emoji: "🦊", steps: 0, synced: now, creator: me, order: 0)

        joined.merge(joinedHere) { _, new in new }
    }
}
#endif
