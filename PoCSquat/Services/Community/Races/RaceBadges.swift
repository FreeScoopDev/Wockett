import Foundation

// Races (slice R5): the Races group of badges, in the existing badge system
// (`WalkBadgeType.race`, `walkBadges`, seen-state, pins). Earned state and
// progress come from this phone's race history (`RaceHistoryStore`).

enum RaceBadgeRule: Equatable {
    /// Finished `n` races with a final result.
    case finished(Int)
    case wins(Int)
    /// Placed 1st to 3rd (ties included) `n` times, in races of at least
    /// `RaceHistory.podiumMinRacers` racers.
    case podiums(Int)
    case photoFinish
    case comeback
    /// Finished a race of `RaceRules.maxRacers` racers.
    case fullHouse

    func count(in history: [RaceHistoryEntry]) -> Int {
        switch self {
        case .finished:    return history.count
        case .wins:        return history.filter(\.isWin).count
        case .podiums:     return history.filter(\.isPodium).count
        case .photoFinish: return history.filter(\.isPhotoFinish).count
        case .comeback:    return history.filter(\.isComeback).count
        case .fullHouse:   return history.filter { $0.racerCount >= RaceRules.maxRacers }.count
        }
    }

    /// The count a badge needs.
    var target: Int {
        switch self {
        case .finished(let n), .wins(let n), .podiums(let n): return n
        case .photoFinish, .comeback, .fullHouse:            return 1
        }
    }

    func isEarned(_ history: [RaceHistoryEntry]) -> Bool { count(in: history) >= target }

    /// Done and target for a countable badge; nil for one that is simply done or not.
    func amount(_ history: [RaceHistoryEntry]) -> (done: Double, target: Double)? {
        switch self {
        case .finished, .wins, .podiums: return (Double(count(in: history)), Double(target))
        case .photoFinish, .comeback, .fullHouse: return nil
        }
    }
}

let raceBadges: [WalkBadge] = [
    WalkBadge(id: "firstrace",   name: "Off the Line",   description: "Finish your first race",                  emoji: "🏁", type: .race(.finished(1))),
    WalkBadge(id: "firstwin",    name: "First Win",      description: "Win a race",                              emoji: "🥇", type: .race(.wins(1))),
    WalkBadge(id: "hattrick",    name: "Hat Trick",      description: "Win 3 races",                             emoji: "🎩", type: .race(.wins(3))),
    WalkBadge(id: "tenwins",     name: "Champion",       description: "Win 10 races",                            emoji: "👑", type: .race(.wins(10))),
    WalkBadge(id: "podium5",     name: "Podium Regular", description: "Finish in the top 3 five times, in races of 4 or more racers", emoji: "🎖️", type: .race(.podiums(5))),
    WalkBadge(id: "photofinish", name: "Photo Finish",   description: "Win by under 500 steps or 10 minutes",    emoji: "📸", type: .race(.photoFinish)),
    WalkBadge(id: "comeback",    name: "Comeback Kid",   description: "Win after trailing by a fifth of the target", emoji: "🚀", type: .race(.comeback)),
    WalkBadge(id: "fullhouse",   name: "Full House",     description: "Finish a race with 8 racers",             emoji: "🎉", type: .race(.fullHouse))
]

extension WalkBadge {
    /// A Races badge: kept out of Badge Hunter's count, so that badge's rule
    /// is what it was before Races.
    var isRaceBadge: Bool {
        if case .race = type { return true }
        return false
    }
}
