import Foundation
import WidgetKit

// MARK: - Badge Type

enum WalkBadgeType: Equatable {
    // Existing
    case distance(km: Double)
    case streak(days: Int)
    case earlyBird
    case nightOwl
    case badgeCount(n: Int)
    // Rides
    case rideKm(km: Double)
    case rideStreak(days: Int)
    case crossTrainDay
    // Pets
    case petWalks(n: Int)
    case multiPetWalk
    // Explorer
    case communityRoutesCompleted(n: Int)
    case routesBookmarked(n: Int)
    case customRouteCreated
    case customRouteShared
    // Consistency
    case indoorWalks(n: Int)
    // Collection & Journaling
    case walkNotesAdded(n: Int)
    case manualEntries(n: Int)
    case wockettsGiven(n: Int)
    case wockettsReceived(n: Int)
    // Social
    case challengeShared
    // Races (from this phone's race history, `RaceBadges.swift`)
    case race(RaceBadgeRule)
}

// MARK: - Badge Model

struct WalkBadge: Identifiable {
    let id: String
    let name: String
    let description: String
    let emoji: String
    let type: WalkBadgeType

    /// `defaults` holds the counters badges read (bookmarks, manual entries,
    /// wocketts); tests pass a fresh suite so simulator leftovers can't leak in.
    func isEarned(sessions: [WalkSession], currentStreak: Int, defaults: UserDefaults = .standard) -> Bool {
        switch type {
        case .distance(let km):
            return totalWalkKm(from: sessions) >= km
        case .streak(let days):
            return currentStreak >= days
        case .earlyBird:
            return sessions.contains { Calendar.current.component(.hour, from: $0.date) < 8 }
        case .nightOwl:
            return sessions.contains { Calendar.current.component(.hour, from: $0.date) >= 20 }
        case .badgeCount(let n):
            let others = walkBadges.filter { $0.id != id && !$0.isRaceBadge }
            return others.filter { $0.isEarned(sessions: sessions, currentStreak: currentStreak, defaults: defaults) }.count >= n
        case .rideKm(let km):
            return totalRideKm(from: sessions) >= km
        case .rideStreak(let days):
            return rideStreak(from: sessions) >= days
        case .crossTrainDay:
            return hasCrossTrainDay(in: sessions)
        case .petWalks(let n):
            return sessions.filter { !$0.activePetIds.isEmpty }.count >= n
        case .multiPetWalk:
            return sessions.contains { $0.activePetIds.count >= 2 }
        case .communityRoutesCompleted(let n):
            return sessions.filter { $0.isCommunityRoute }.count >= n
        case .routesBookmarked(let n):
            return defaults.integer(forKey: "wkt_routesBookmarked_count") >= n
        case .customRouteCreated:
            return defaults.bool(forKey: "wkt_customRouteCreated")
        case .customRouteShared:
            return defaults.bool(forKey: "wkt_customRouteShared")
        case .indoorWalks(let n):
            return sessions.filter { $0.activityType == ActivityMode.stationary.rawValue }.count >= n
        case .walkNotesAdded(let n):
            return sessions.filter { !$0.notes.isEmpty }.count >= n
        case .manualEntries(let n):
            return defaults.integer(forKey: "wkt_manualEntries_count") >= n
        case .wockettsGiven(let n):
            return StreakStore.wockettsGiven(defaults: defaults) >= n
        case .wockettsReceived(let n):
            return defaults.integer(forKey: "wkt_wocketts_received") >= n
        case .challengeShared:
            return defaults.bool(forKey: "wkt_challengeShared")
        case .race(let rule):
            return rule.isEarned(RaceHistoryStore.forBadges(defaults).entries)
        }
    }

    func progress(sessions: [WalkSession], currentStreak: Int, defaults: UserDefaults = .standard) -> Double {
        if let amount = amount(sessions: sessions, currentStreak: currentStreak, defaults: defaults) {
            return min(1.0, amount.done / max(1, amount.target))
        }
        return isEarned(sessions: sessions, currentStreak: currentStreak, defaults: defaults) ? 1.0 : 0.0
    }

    /// How far a countable badge has got, in its own unit: km for distance
    /// badges, days for streaks, a count for the rest. Nil for a badge that is
    /// simply done or not (Early Bird, Cartographer, …). `progress` is built
    /// from this, so the Community hub's "to go" (`BadgeRemaining`) and its
    /// percentage cannot disagree.
    func amount(sessions: [WalkSession], currentStreak: Int,
                defaults: UserDefaults = .standard) -> (done: Double, target: Double)? {
        switch type {
        case .distance(let km):
            return (totalWalkKm(from: sessions), km)
        case .streak(let days):
            return (Double(currentStreak), Double(days))
        case .earlyBird, .nightOwl, .crossTrainDay, .multiPetWalk,
             .customRouteCreated, .customRouteShared, .challengeShared:
            return nil
        case .badgeCount(let n):
            let others = walkBadges.filter { $0.id != id && !$0.isRaceBadge }
            let count = others.filter { $0.isEarned(sessions: sessions, currentStreak: currentStreak, defaults: defaults) }.count
            return (Double(count), Double(n))
        case .rideKm(let km):
            return (totalRideKm(from: sessions), km)
        case .rideStreak(let days):
            return (Double(rideStreak(from: sessions)), Double(days))
        case .petWalks(let n):
            return (Double(sessions.filter { !$0.activePetIds.isEmpty }.count), Double(n))
        case .communityRoutesCompleted(let n):
            return (Double(sessions.filter { $0.isCommunityRoute }.count), Double(n))
        case .routesBookmarked(let n):
            return (Double(defaults.integer(forKey: "wkt_routesBookmarked_count")), Double(n))
        case .indoorWalks(let n):
            return (Double(sessions.filter { $0.activityType == ActivityMode.stationary.rawValue }.count), Double(n))
        case .walkNotesAdded(let n):
            return (Double(sessions.filter { !$0.notes.isEmpty }.count), Double(n))
        case .manualEntries(let n):
            return (Double(defaults.integer(forKey: "wkt_manualEntries_count")), Double(n))
        case .wockettsGiven(let n):
            return (Double(StreakStore.wockettsGiven(defaults: defaults)), Double(n))
        case .wockettsReceived(let n):
            return (Double(defaults.integer(forKey: "wkt_wocketts_received")), Double(n))
        case .race(let rule):
            return rule.amount(RaceHistoryStore.forBadges(defaults).entries)
        }
    }

    // MARK: - Private helpers

    private func totalWalkKm(from sessions: [WalkSession]) -> Double {
        sessions
            .filter { $0.activityType != ActivityMode.cycling.rawValue }
            .reduce(0.0) { $0 + $1.totalDistance } / 1000
    }

    private func totalRideKm(from sessions: [WalkSession]) -> Double {
        sessions
            .filter { $0.activityType == ActivityMode.cycling.rawValue }
            .reduce(0.0) { $0 + $1.totalDistance } / 1000
    }

    private func rideStreak(from sessions: [WalkSession]) -> Int {
        let cal = Calendar.current
        let rideDays = Set(sessions
            .filter { $0.activityType == ActivityMode.cycling.rawValue }
            .map { cal.startOfDay(for: $0.date) })
        let today = cal.startOfDay(for: Date())
        // Count back from today; if today has no ride, try starting from yesterday
        for start in [today, cal.date(byAdding: .day, value: -1, to: today)].compactMap({ $0 }) {
            guard rideDays.contains(start) else { continue }
            var count = 0
            var day = start
            while rideDays.contains(day) {
                count += 1
                guard let prev = cal.date(byAdding: .day, value: -1, to: day) else { break }
                day = prev
            }
            return count
        }
        return 0
    }

    private func hasCrossTrainDay(in sessions: [WalkSession]) -> Bool {
        let cal = Calendar.current
        var walkDays = Set<Date>()
        var rideDays = Set<Date>()
        for s in sessions {
            let day = cal.startOfDay(for: s.date)
            if s.activityType == ActivityMode.cycling.rawValue { rideDays.insert(day) }
            else { walkDays.insert(day) }
        }
        return !walkDays.isDisjoint(with: rideDays)
    }
}

// MARK: - Badge Catalogue

let walkBadges: [WalkBadge] = [
    // Distance — walking only
    WalkBadge(id: "first",     name: "First Steps",   description: "Walk your first km",          emoji: "🚶",   type: .distance(km: 1)),
    WalkBadge(id: "warming",   name: "Warming Up",    description: "10 km total walked",          emoji: "🔥",   type: .distance(km: 10)),
    WalkBadge(id: "rolling",   name: "On a Roll",     description: "50 km total walked",          emoji: "⚡️",  type: .distance(km: 50)),
    WalkBadge(id: "century",   name: "Century Walk",  description: "100 km total walked",         emoji: "💯",   type: .distance(km: 100)),
    WalkBadge(id: "marathon",  name: "Marathoner",    description: "500 km total walked",         emoji: "🏅",   type: .distance(km: 500)),
    WalkBadge(id: "legend",    name: "Legend",        description: "1,000 km total walked",       emoji: "🌟",   type: .distance(km: 1000)),
    // Streaks
    WalkBadge(id: "week1",     name: "Week One",      description: "7-day goal streak",           emoji: "🗓️",   type: .streak(days: 7)),
    WalkBadge(id: "fortnight", name: "Fortnight",     description: "14-day goal streak",          emoji: "🌱",   type: .streak(days: 14)),
    WalkBadge(id: "month1",    name: "Month Strong",  description: "30-day goal streak",          emoji: "📅",   type: .streak(days: 30)),
    WalkBadge(id: "ironwill",  name: "Iron Will",     description: "60-day goal streak",          emoji: "💪",   type: .streak(days: 60)),
    WalkBadge(id: "centurion", name: "Centurion",     description: "100-day goal streak",         emoji: "💎",   type: .streak(days: 100)),
    // Time-of-day
    WalkBadge(id: "earlybird", name: "Early Bird",    description: "Complete a walk before 8am",  emoji: "🌅",   type: .earlyBird),
    WalkBadge(id: "nightowl",  name: "Night Owl",     description: "Complete a walk after 8pm",   emoji: "🌙",   type: .nightOwl),
    // Meta
    WalkBadge(id: "badgehunter", name: "Badge Hunter", description: "Earn 5 other badges",        emoji: "🏆",   type: .badgeCount(n: 5)),
    // Rides
    WalkBadge(id: "firstride",    name: "Two Wheels",        description: "Complete your first bike ride",  emoji: "🚴",   type: .rideKm(km: 1)),
    WalkBadge(id: "centuryride",  name: "Century Ride",      description: "100 km total cycled",            emoji: "🚵",   type: .rideKm(km: 100)),
    WalkBadge(id: "pedalpower",   name: "Pedal Power",       description: "500 km total cycled",            emoji: "⚙️",   type: .rideKm(km: 500)),
    WalkBadge(id: "crosstrain",   name: "Cross Trainer",     description: "Walk and ride on the same day",  emoji: "🔄",   type: .crossTrainDay),
    WalkBadge(id: "roadwarrior",  name: "Road Warrior",      description: "7-day cycling streak",           emoji: "🛣️",   type: .rideStreak(days: 7)),
    // Pets
    WalkBadge(id: "firstwalkies", name: "First Walkies",     description: "Complete a walk with a pet",     emoji: "🐶",   type: .petWalks(n: 1)),
    WalkBadge(id: "packleader",   name: "Pack Leader",       description: "Walk with 2+ pets at once",      emoji: "🐕‍🦺",  type: .multiPetWalk),
    WalkBadge(id: "pawprints",    name: "Paw Prints",        description: "Log 25 walks with a pet",        emoji: "🐾",   type: .petWalks(n: 25)),
    // Explorer
    WalkBadge(id: "cartographer",     name: "Cartographer",       description: "Build your first custom route",    emoji: "✏️",   type: .customRouteCreated),
    WalkBadge(id: "communitybuilder", name: "Community Builder",  description: "Share a route with the community", emoji: "🌐",   type: .customRouteShared),
    WalkBadge(id: "trailblazer",      name: "Trailblazer",        description: "Complete 5 community routes",      emoji: "🧭",   type: .communityRoutesCompleted(n: 5)),
    WalkBadge(id: "routescout",       name: "Route Scout",        description: "Bookmark 10 routes",               emoji: "🔖",   type: .routesBookmarked(n: 10)),
    // Consistency
    WalkBadge(id: "indoorally",  name: "Rain Check",     description: "Log 5 indoor walks",                emoji: "🏠",   type: .indoorWalks(n: 5)),
    // Collection & Journaling
    WalkBadge(id: "notetaker",    name: "Note Taker",    description: "Add notes to 10 walks",              emoji: "📝",   type: .walkNotesAdded(n: 10)),
    WalkBadge(id: "historian",    name: "Historian",     description: "Log a past walk manually",            emoji: "🕰️",   type: .manualEntries(n: 1)),
    WalkBadge(id: "firstwockett", name: "Wockett Giver", description: "Give a Wockett to a community route", emoji: "🎁",  type: .wockettsGiven(n: 1)),
    // Social
    WalkBadge(id: "challengeaccepted", name: "Challenge Accepted", description: "Challenge a friend to beat your streak", emoji: "🤝", type: .challengeShared),
] + raceBadges

// MARK: - Streak Store

@Observable
final class StreakStore {
    static let shared = StreakStore.make(demo: isWKTDemoMode)

    /// Under -WKTDemo nothing is persisted: the seeded demo history would
    /// otherwise raise the real longest streak, mark badges as seen (so the
    /// user never gets their celebration) and put the demo streak on the widget.
    static func make(demo: Bool) -> StreakStore {
        StreakStore(defaults: demo ? nil : .standard)
    }

    /// Where the longest streak and seen badges are kept; nil keeps them in
    /// memory only and skips the widget's streak too.
    let defaults: UserDefaults?
    private var seenInMemory: Set<String> = []

    var currentStreak: Int = 0
    var appleADayStreak: Int = 0
    var longestStreak: Int = 0

    private let longestKey    = "wkt_longestStreak_v1"
    private let seenBadgesKey = "wkt_seenBadges_v1"

    init(defaults: UserDefaults? = .standard) {
        self.defaults = defaults
        longestStreak = defaults?.integer(forKey: longestKey) ?? 0
    }

    /// Recomputes streaks and returns a newly unlocked badge if one was just earned.
    @discardableResult
    func refresh(sessions: [WalkSession], todaySteps: Int, dailyGoal: Int) -> WalkBadge? {
        currentStreak   = compute(sessions: sessions, todaySteps: todaySteps, threshold: dailyGoal)
        appleADayStreak = compute(sessions: sessions, todaySteps: todaySteps, threshold: 10_000)
        if currentStreak > longestStreak {
            longestStreak = currentStreak
            defaults?.set(longestStreak, forKey: longestKey)
        }
        if defaults != nil {
            AppGroup.defaults?.set(currentStreak, forKey: AppGroup.WidgetKey.streak)
        }
        return checkNewBadge(sessions: sessions)
    }

    private func checkNewBadge(sessions: [WalkSession]) -> WalkBadge? {
        let prevSeen  = defaults.map { Set($0.stringArray(forKey: seenBadgesKey) ?? []) } ?? seenInMemory
        let nowEarned = walkBadges.filter { $0.isEarned(sessions: sessions, currentStreak: currentStreak) }
        let newOnes   = nowEarned.filter { !prevSeen.contains($0.id) }
        let seen      = prevSeen.union(Set(nowEarned.map(\.id)))
        if let defaults { defaults.set(Array(seen), forKey: seenBadgesKey) } else { seenInMemory = seen }
        return newOnes.first
    }

    private func compute(sessions: [WalkSession], todaySteps: Int, threshold: Int) -> Int {
        Self.compute(sessions: sessions, todaySteps: todaySteps, threshold: threshold,
                     now: Date(), calendar: .current)
    }

    /// Consecutive days, ending today or yesterday, whose steps reach
    /// `threshold`. Today's steps are `todaySteps` (Health or the pedometer);
    /// a past day's are its recorded sessions' `humanSteps`, so a ride adds
    /// none: its "steps" are only distance / 0.762 m, and a 14 km ride used to
    /// keep a 10,000-step streak alive by itself. Today below the threshold
    /// does not break the streak; it starts from yesterday instead.
    nonisolated static func compute(sessions: [WalkSession], todaySteps: Int, threshold: Int,
                                    now: Date, calendar cal: Calendar) -> Int {
        let today = cal.startOfDay(for: now)
        var stepsByDay: [Date: Int] = [:]
        for s in sessions {
            let day = cal.startOfDay(for: s.date)
            stepsByDay[day, default: 0] += ActivitySummaryContent.humanSteps(s)
        }
        stepsByDay[today] = todaySteps
        var startDay = today
        if todaySteps < threshold, let yesterday = cal.date(byAdding: .day, value: -1, to: today) {
            startDay = yesterday
        }
        var count = 0
        var day = startDay
        while (stepsByDay[day] ?? 0) >= threshold {
            count += 1
            guard let prev = cal.date(byAdding: .day, value: -1, to: day) else { break }
            day = prev
        }
        return count
    }

    func totalKm(from sessions: [WalkSession]) -> Double {
        sessions.reduce(0.0) { $0 + $1.totalDistance } / 1000
    }
}

// MARK: - Wocketts given

extension StreakStore {
    /// Set by Delete my community data before it clears the route vote
    /// marks, so the Wockett Giver badge keeps the count it had reached.
    static let wockettsGivenFloorKey = "wkt_wockettsGiven_floor"

    /// Wocketts given: this phone's route vote marks, or the count kept
    /// when they were cleared, whichever is higher.
    static func wockettsGiven(defaults: UserDefaults = .standard) -> Int {
        max((defaults.stringArray(forKey: CommunityRouteService.votedKey) ?? []).count,
            defaults.integer(forKey: wockettsGivenFloorKey))
    }
}
