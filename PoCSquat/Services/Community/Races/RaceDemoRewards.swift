#if DEBUG
import Foundation

// Races (slice R5): the Debug seed's past races (`-WKTRaceDemo`), so the
// rewards show on a Simulator: the Races badges, Rivals, the win streak and
// the record line. Seven races already in the history whose records are
// gone (history outlives them); the seed's final races (demo-won,
// demo-nofinish) join it when the Races screen first refreshes them, which
// leaves a current streak of 2 (best 4). One rival is hidden.
enum RaceDemoRewards {
    private static let day: TimeInterval = 86_400
    private static let hour: TimeInterval = 3_600
    private static let suite = "wkt.raceDemo"

    /// The seed's defaults (the race screens' labels and history), seeded,
    /// when the Debug seed was asked for; nil otherwise. For the badges,
    /// which may be opened before any race screen.
    static func defaultsIfRequested(arguments: [String] = ProcessInfo.processInfo.arguments) -> UserDefaults? {
        guard RaceDemo.isRequested(by: arguments), let defaults = UserDefaults(suiteName: suite) else { return nil }
        if RaceHistoryStore(defaults: defaults).entries.isEmpty { seed(defaults: defaults, now: Date()) }
        return defaults
    }

    static func seed(defaults: UserDefaults, now: Date) {
        func opponent(_ id: String, _ name: String, _ emoji: String, _ place: Int,
                      hidden: Bool = false) -> RaceHistoryOpponent {
            RaceHistoryOpponent(account: "_demo_\(id)", entryRecordName: "demo-past-\(id)-\(place)",
                                name: name, emoji: emoji, place: place, isHidden: hidden)
        }
        func past(_ name: String, title: String, emoji: String, endedAgo: TimeInterval, myPlace: Int,
                  _ opponents: [RaceHistoryOpponent], marginTime: TimeInterval? = nil,
                  trailed: Bool = false) -> RaceHistoryEntry {
            RaceHistoryEntry(raceRecordName: name, title: title, emoji: emoji, targetSteps: 50_000,
                             endedAt: now.addingTimeInterval(-endedAgo), myPlace: myPlace,
                             racerCount: opponents.count + 1, opponents: opponents, marginSteps: nil,
                             marginTime: marginTime, trailedByAFifth: trailed)
        }
        let otter = { opponent("a", "BraveOtter42", "🐢", $0) }
        let finch = { opponent("b", "CalmFinch8", "🐝", $0) }
        let elk = { opponent("c", "MightyElk15", "🦖", $0) }
        let entries = [
            // Won by 6 minutes after trailing by a fifth: Photo finish, Comeback.
            past("demo-past-1", title: "Lunch league", emoji: "🥪", endedAgo: 40 * day, myPlace: 1,
                 [otter(2), finch(3)], marginTime: 6 * 60, trailed: true),
            past("demo-past-2", title: "Office step-off", emoji: "🏁", endedAgo: 33 * day, myPlace: 1, [otter(2)]),
            // Eight racers: Full house.
            past("demo-past-3", title: "Big week", emoji: "🎉", endedAgo: 26 * day, myPlace: 1,
                 [otter(2), finch(3), elk(4), opponent("d", "QuietLynx3", "🐧", 5),
                  opponent("e", "SunnyMole7", "🦔", 6), opponent("f", "BoldCrane21", "🦩", 7),
                  opponent("g", "TidyWren4", "🐦", 8)]),
            past("demo-past-4", title: "Weekend race", emoji: "☀️", endedAgo: 19 * day, myPlace: 1, [finch(2), elk(3)]),
            past("demo-past-5", title: "Day dash", emoji: "⚡️", endedAgo: 12 * day, myPlace: 3, [otter(1), finch(2)]),
            // After demo-won (won) and demo-nofinish (lost): two wins in a row.
            past("demo-past-6", title: "Day dash", emoji: "⚡️", endedAgo: 20 * hour, myPlace: 1, [otter(2)]),
            past("demo-past-7", title: "Night owls", emoji: "🌙", endedAgo: 6 * hour, myPlace: 1,
                 [finch(2), opponent("h", "RowdyYak9", "🐃", 3, hidden: true)])
        ]
        RaceHistoryStore(defaults: defaults).replaceAll(entries)
    }
}
#endif
