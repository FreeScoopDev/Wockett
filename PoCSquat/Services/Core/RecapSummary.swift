import Foundation
import MapKit

// MARK: - Year in review (recap)
//
// Health → Insights → Year in review: a calendar year or month of the
// activities recorded in Wockett, drawn as a card the person can share as an
// image. Built only from the saved session history, like Insights: no
// Health, no location, nothing sent anywhere.
//
// What counts is Insights' rule, not a new one: every activity the person
// recorded (walks, runs, hikes, rides, indoor walks), minus sessions flagged
// as possibly driving (`InsightsSummary.counted`). Rides are in the distance,
// so the total is named neutrally ("across 12 activities"), never "walked".
// Pet-credit entries (`WalkSession.isPetCreditEntry`) are a pet's share of an
// indoor walk, not an activity of the person's: they are left out of every
// total here, and count only in the pet's own line, as they do in Insights'
// pet totals (`InsightsSummary.pets`).
//
// Everything takes `now` and a `Calendar`, so periods follow the person's
// calendar and time zone and tests fix both (CI runs in UTC).

/// A calendar year, or one month of one.
enum RecapPeriod: Hashable {
    case year(Int)
    case month(year: Int, month: Int)

    var year: Int {
        switch self {
        case .year(let y): return y
        case .month(let y, _): return y
        }
    }
}

/// One pet's line on the card.
struct RecapPetLine: Equatable {
    let name: String
    let emoji: String
    let distanceMeters: Double
    let sessions: Int
}

struct RecapStats: Equatable {
    let period: RecapPeriod
    /// Kilometres when true, miles when false: the person's unit setting.
    let metric: Bool
    var sessions = 0
    var distanceMeters: Double = 0
    /// The sessions' recorded time, as Insights' "Active time".
    var duration: TimeInterval = 0
    var activeDays = 0
    /// The longest run of consecutive active days inside the period.
    var longestStreakDays = 0
    /// The longest single activity's distance.
    var longestOutingMeters: Double = 0
    /// Pets that took part in the period, most distance first.
    var pets: [RecapPetLine] = []

    var isEmpty: Bool { sessions == 0 }
}

enum RecapSummary {

    /// The sessions a recap counts: Insights' rule, without pet-credit entries.
    nonisolated static func counted(_ sessions: [WalkSession]) -> [WalkSession] {
        InsightsSummary.counted(sessions).filter { !$0.isPetCreditEntry }
    }

    /// The period as a start-inclusive, end-exclusive interval in `calendar`.
    nonisolated static func interval(_ period: RecapPeriod, calendar: Calendar) -> DateInterval {
        let components: DateComponents
        let unit: Calendar.Component
        switch period {
        case .year(let y):
            components = DateComponents(year: y, month: 1, day: 1)
            unit = .year
        case .month(let y, let m):
            components = DateComponents(year: y, month: m, day: 1)
            unit = .month
        }
        guard let start = calendar.date(from: components),
              let range = calendar.dateInterval(of: unit, for: start) else {
            return DateInterval(start: .distantPast, duration: 0)
        }
        return range
    }

    /// Whether `date` is in `range`: start included, end excluded, so a
    /// session at 00:00 on 1 January belongs to the new year only. The one
    /// membership rule for months, stats and hasSessions.
    nonisolated static func includes(_ range: DateInterval, _ date: Date) -> Bool {
        date >= range.start && date < range.end
    }

    /// Whether `now` is inside the period, so it must read as unfinished.
    nonisolated static func isInProgress(_ period: RecapPeriod, now: Date, calendar: Calendar) -> Bool {
        interval(period, calendar: calendar).contains(now)
    }

    /// The year the recap opens on: last year in January, when it has
    /// anything to show, otherwise this year so far.
    nonisolated static func defaultPeriod(_ sessions: [WalkSession], now: Date, calendar: Calendar) -> RecapPeriod {
        let year = calendar.component(.year, from: now)
        if calendar.component(.month, from: now) == 1,
           hasSessions(sessions, in: .year(year - 1), calendar: calendar) {
            return .year(year - 1)
        }
        return .year(year)
    }

    /// The years to choose from, newest first: this year always, last year
    /// when it has sessions.
    nonisolated static func years(_ sessions: [WalkSession], now: Date, calendar: Calendar) -> [Int] {
        let year = calendar.component(.year, from: now)
        return hasSessions(sessions, in: .year(year - 1), calendar: calendar) ? [year, year - 1] : [year]
    }

    /// The months of `year` that have sessions, January first.
    nonisolated static func months(_ sessions: [WalkSession], in year: Int, calendar: Calendar) -> [RecapPeriod] {
        let range = interval(.year(year), calendar: calendar)
        let months = Set(counted(sessions)
            .filter { includes(range, $0.date) }
            .map { calendar.component(.month, from: $0.date) })
        return months.sorted().map { .month(year: year, month: $0) }
    }

    nonisolated static func hasSessions(_ sessions: [WalkSession], in period: RecapPeriod,
                                        calendar: Calendar) -> Bool {
        let range = interval(period, calendar: calendar)
        return counted(sessions).contains { includes(range, $0.date) }
    }

    /// The recap's numbers. A session belongs to the period its start falls
    /// in. `pets` are the pets in the app now: a removed pet has no line.
    static func stats(_ sessions: [WalkSession], pets: [PetProfile], period: RecapPeriod,
                      calendar: Calendar, metric: Bool) -> RecapStats {
        let range = interval(period, calendar: calendar)
        var stats = RecapStats(period: period, metric: metric)
        var days = Set<Date>()
        for s in counted(sessions) where includes(range, s.date) {
            stats.sessions += 1
            stats.distanceMeters += s.totalDistance
            stats.duration += s.elapsedTime
            stats.longestOutingMeters = max(stats.longestOutingMeters, s.totalDistance)
            days.insert(calendar.startOfDay(for: s.date))
        }
        stats.activeDays = days.count
        stats.longestStreakDays = longestStreak(days, calendar: calendar)
        stats.pets = InsightsSummary.pets(sessions, pets: pets, in: range).map {
            RecapPetLine(name: $0.pet.name, emoji: $0.pet.displayEmoji,
                         distanceMeters: $0.distanceMeters, sessions: $0.sessions)
        }
        return stats
    }

    /// The longest run of consecutive calendar days in `days` (starts of day).
    nonisolated static func longestStreak(_ days: Set<Date>, calendar: Calendar) -> Int {
        var best = 0, run = 0
        var previous: Date?
        for day in days.sorted() {
            if let previous, calendar.date(byAdding: .day, value: 1, to: previous) == day {
                run += 1
            } else {
                run = 1
            }
            best = max(best, run)
            previous = day
        }
        return best
    }
}

// MARK: - Wording

enum RecapText {
    /// How many pets the card names before "and N more".
    static let petLimit = 3

    /// "2026", "2026 so far", "March 2026", "December 2026 so far".
    static func periodLabel(_ period: RecapPeriod, now: Date, calendar: Calendar) -> String {
        let base = name(period, calendar: calendar)
        return RecapSummary.isInProgress(period, now: now, calendar: calendar) ? base + " so far" : base
    }

    /// "2026", "March 2026": the period's name alone.
    static func name(_ period: RecapPeriod, calendar: Calendar) -> String {
        switch period {
        case .year:
            return year(period, calendar: calendar)
        case .month:
            let f = DateFormatter()
            f.calendar = calendar
            f.timeZone = calendar.timeZone
            f.locale = calendar.locale ?? .current
            f.setLocalizedDateFormatFromTemplate("MMMMy")
            return f.string(from: RecapSummary.interval(period, calendar: calendar).start)
        }
    }

    /// The period's year as `calendar` writes it: "2026" in the Gregorian
    /// calendar, "8 Reiwa" in the Japanese one. Formatted from a date in the
    /// period, never `String(year)`: a year number alone is ambiguous in a
    /// calendar with eras, so other calendars get the era too.
    static func year(_ period: RecapPeriod, calendar: Calendar) -> String {
        let f = DateFormatter()
        f.calendar = calendar
        f.timeZone = calendar.timeZone
        f.locale = calendar.locale ?? .current
        let gregorian = calendar.identifier == .gregorian || calendar.identifier == .iso8601
        f.setLocalizedDateFormatFromTemplate(gregorian ? "y" : "Gy")
        return f.string(from: RecapSummary.interval(.year(period.year), calendar: calendar).start)
    }

    /// A month's short name for its chip: "Mar".
    static func monthChip(_ period: RecapPeriod, calendar: Calendar) -> String {
        let f = DateFormatter()
        f.calendar = calendar
        f.timeZone = calendar.timeZone
        f.locale = calendar.locale ?? .current
        f.setLocalizedDateFormatFromTemplate("MMM")
        return f.string(from: RecapSummary.interval(period, calendar: calendar).start)
    }

    /// The app's abbreviated distance, in the person's unit.
    static func distance(_ meters: Double, metric: Bool) -> String {
        let f = MKDistanceFormatter()
        f.unitStyle = .abbreviated
        f.units = metric ? .metric : .imperial
        return f.string(fromDistance: meters)
    }

    static func activities(_ n: Int) -> String {
        "\(n.formatted()) \(n == 1 ? "activity" : "activities")"
    }

    static func days(_ n: Int) -> String {
        "\(n.formatted()) \(n == 1 ? "day" : "days")"
    }

    static func outings(_ n: Int) -> String {
        "\(n.formatted()) \(n == 1 ? "outing" : "outings")"
    }

    /// "across 12 activities", under the headline distance.
    static func across(_ stats: RecapStats) -> String {
        "across " + activities(stats.sessions)
    }

    static func petDetail(_ pet: RecapPetLine, metric: Bool) -> String {
        "\(distance(pet.distanceMeters, metric: metric)) · \(outings(pet.sessions))"
    }

    /// "and 2 more", or nil when every pet is named.
    static func morePets(_ stats: RecapStats) -> String? {
        let extra = stats.pets.count - petLimit
        return extra > 0 ? "and \(extra) more" : nil
    }

    /// "Nothing recorded in March 2026."
    static func empty(_ period: RecapPeriod, now: Date, calendar: Calendar) -> String {
        let label = name(period, calendar: calendar)
        return RecapSummary.isInProgress(period, now: now, calendar: calendar)
            ? "Nothing recorded yet in \(label)."
            : "Nothing recorded in \(label)."
    }

    /// The whole card as VoiceOver reads it, in the card's order.
    static func accessibilityLabel(_ stats: RecapStats, now: Date, calendar: Calendar) -> String {
        var parts = [
            "Wockett recap, " + periodLabel(stats.period, now: now, calendar: calendar),
            distance(stats.distanceMeters, metric: stats.metric) + " " + across(stats),
            "Active days, \(stats.activeDays.formatted())",
            "Longest streak, " + days(stats.longestStreakDays),
            "Longest outing, " + distance(stats.longestOutingMeters, metric: stats.metric),
            "Active time, " + InsightsText.duration(stats.duration)
        ]
        for pet in stats.pets.prefix(petLimit) {
            parts.append("\(pet.name), " + petDetail(pet, metric: stats.metric))
        }
        if let more = morePets(stats) { parts.append(more + " pets") }
        return parts.joined(separator: ". ")
    }
}
