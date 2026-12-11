import CloudKit
import Foundation

// Races (slice R2): what the race screens say, pure. Every function takes
// `now`; nothing here reads the clock. No activity word: a race counts steps,
// whatever the racer did to take them.

// MARK: - Display rows

/// One racer as the screens show them: the single layer between the core's
/// standings and the views, so a change in the core's rows changes only
/// `rows(from:…)`.
struct RaceRacerRow: Identifiable, Equatable {
    let id: String
    let place: Int
    let emoji: String
    /// The generated community name, with this phone's private label beside it.
    let name: String
    /// The generated name alone (what a label is set against).
    let generatedName: String
    let steps: Int
    let syncedAt: Date?
    let isMine: Bool
    /// CloudKit's creator of the entry: what a private label is keyed by.
    let account: String?
    /// Left the race (kept in the standings with the steps they had).
    var hasLeft = false
    /// Blocked, reported or suspended: shown without name, emoji or label.
    var isHidden = false
    /// The core's entry, for Report.
    let entry: RaceEntry

    static let hiddenName = RaceWordingShared.hiddenRacer
    static let hiddenEmoji = "•"

    var shownName: String { isHidden ? Self.hiddenName : name }
    var shownEmoji: String { isHidden ? Self.hiddenEmoji : emoji }

    static func rows(from standings: RaceStandings, isMine: (RaceEntry) -> Bool,
                     labels: RaceLabelStore) -> [RaceRacerRow] {
        standings.places.map { standing in
            let entry = standing.entry
            let mine = isMine(entry)
            return RaceRacerRow(id: entry.id.recordName, place: standing.place, emoji: entry.emoji,
                                name: mine ? entry.displayName : labels.displayName(entry.displayName, account: entry.account),
                                generatedName: entry.displayName, steps: entry.steps, syncedAt: entry.syncedAt,
                                isMine: mine, account: entry.account, hasLeft: standing.hasLeft,
                                isHidden: standing.isHidden, entry: entry)
        }
    }
}

// MARK: - Wording

enum RaceWording {
    /// 1st, 2nd, 3rd, 4th … 11th, 12th, 13th … 21st.
    static func ordinal(_ place: Int) -> String {
        let tens = place % 100
        if (11...13).contains(tens) { return "\(place)th" }
        switch place % 10 {
        case 1: return "\(place)st"
        case 2: return "\(place)nd"
        case 3: return "\(place)rd"
        default: return "\(place)th"
        }
    }

    static func steps(_ count: Int, locale: Locale = .current) -> String {
        "\(count.formatted(.number.locale(locale))) step\(count == 1 ? "" : "s")"
    }

    /// Whole days, hours and minutes in a span (negative counts as zero):
    /// the one split every race time is worded from.
    static func split(_ seconds: TimeInterval) -> (days: Int, hours: Int, minutes: Int) {
        let minutes = Int(max(0, seconds) / 60)
        return (minutes / 1_440, (minutes % 1_440) / 60, minutes % 60)
    }

    /// "2 d 4 h", "5 h 10 min", "12 min", "under a minute".
    static func span(_ seconds: TimeInterval) -> String {
        let (days, hours, mins) = split(seconds)
        if days > 0 { return hours > 0 ? "\(days) d \(hours) h" : "\(days) d" }
        if hours > 0 { return mins > 0 ? "\(hours) h \(mins) min" : "\(hours) h" }
        if mins > 0 { return "\(mins) min" }
        return "under a minute"
    }

    /// Time to the start, time left, or how long ago it ended.
    static func timeLine(race: Race, standings: RaceStandings, now: Date) -> String {
        switch standings.phase {
        case .upcoming:
            return "Starts in \(span(race.startDate.timeIntervalSince(now)))"
        case .running:
            return "\(span(race.endDate.timeIntervalSince(now))) left"
        case .ended:
            let end = standings.endMoment ?? race.endDate
            return now.timeIntervalSince(end) < 60 ? "Ended just now" : "Ended \(span(now.timeIntervalSince(end))) ago"
        }
    }

    /// "synced 2 h ago" under a racer's name.
    static func synced(_ date: Date?, now: Date) -> String {
        guard let date else { return "not synced yet" }
        let ago = now.timeIntervalSince(date)
        if ago < 60 { return "synced just now" }
        return "synced \(span(ago)) ago"
    }

    /// The line at the top of the track for the viewer: their place and gap,
    /// or what is going on when there is no place to give.
    static func headline(rows: [RaceRacerRow], standings: RaceStandings, race: Race, now: Date,
                         locale: Locale = .current) -> String {
        if standings.nobodyJoined {
            return "Nobody else joined, so this race has no result."
        }
        let others = rows.filter { !$0.isMine }
        guard let mine = rows.first(where: \.isMine) else {
            // Not racing (left, or looking before joining): who leads.
            guard let leader = rows.first, standings.phase != .upcoming else {
                return "\(rows.count) racer\(rows.count == 1 ? "" : "s") on the line."
            }
            return standings.phase == .ended
                ? "\(leader.shownName) finished 1st with \(steps(leader.steps, locale: locale))."
                : "\(leader.shownName) leads with \(steps(leader.steps, locale: locale))."
        }
        switch standings.phase {
        case .upcoming:
            return others.isEmpty
                ? "You're the only racer so far. Send the link to invite friends."
                : "You and \(others.count) other\(others.count == 1 ? "" : "s") are on the line."
        case .running:
            if others.isEmpty {
                return "You're the only racer so far. Send the link to invite friends."
            }
            return placeLine(mine: mine, others: others, rows: rows, ended: false, locale: locale)
        case .ended:
            let line = placeLine(mine: mine, others: others, rows: rows, ended: true, locale: locale)
            return line
        }
    }

    private static func placeLine(mine: RaceRacerRow, others: [RaceRacerRow], rows: [RaceRacerRow],
                                  ended: Bool, locale: Locale) -> String {
        let place = ordinal(mine.place)
        let tied = others.filter { $0.place == mine.place }
        if let first = tied.first {
            let with = tied.count == 1 ? first.shownName : "\(tied.count) others"
            return ended ? "You tied for \(place) with \(with)." : "Tied for \(place) with \(with)."
        }
        if mine.place == 1 {
            // The nearest racer behind: the first row after mine.
            guard let next = rows.first(where: { $0.place > 1 }) else { return ended ? "You won." : "1st." }
            let lead = steps(max(0, mine.steps - next.steps), locale: locale)
            return ended ? "You won, \(lead) ahead of \(next.shownName)." : "1st, \(lead) ahead of \(next.shownName)."
        }
        // The nearest racer ahead: the last row with a better place.
        guard let ahead = rows.last(where: { $0.place < mine.place }) else { return "\(place)." }
        let gap = steps(max(0, ahead.steps - mine.steps), locale: locale)
        return ended
            ? "You finished \(place), \(gap) behind \(ahead.shownName)."
            : "\(place), \(gap) behind \(ahead.shownName)."
    }

    /// Under the headline once the race has ended: provisional or final.
    static func resultLine(_ standings: RaceStandings) -> String? {
        guard standings.phase == .ended, !standings.nobodyJoined else { return nil }
        if standings.isFinal { return "Final result." }
        let count = standings.racersToSync
        return "Provisional: waiting for \(count) racer\(count == 1 ? "" : "s") to sync."
    }

    /// Whether to show the Health hint: the race started a day ago or more,
    /// it is still running, and my total is still zero.
    static func showsHealthHint(myTotal: Int?, race: Race, phase: RacePhase, now: Date) -> Bool {
        guard let myTotal, myTotal == 0, phase == .running else { return false }
        return now.timeIntervalSince(race.startDate) >= 86_400
    }

    static let healthHint = "No steps counted yet. Check that Wockett may read steps: Settings → Health → Data Access & Devices → Wockett."

    /// Plain words for anything a race action threw.
    static func failure(_ error: Error) -> String {
        if let access = error as? CommunityAccessError { return access.message }
        if let local = error as? RaceJoinRefusal { return local.errorDescription ?? fallback }
        if let problem = error as? RaceProblem { return problem.errorDescription ?? fallback }
        if let saved = error as? RaceServiceError { return saved.errorDescription ?? fallback }
        if let sync = error as? RaceSyncError { return sync.errorDescription ?? timedOut }
        switch (error as? CKError)?.code {
        case .notAuthenticated?:
            return "Sign in to iCloud in the Settings app to race."
        case .networkUnavailable?, .networkFailure?, .serviceUnavailable?, .requestRateLimited?, .zoneBusy?:
            return "Couldn't reach iCloud. Showing the last standings."
        case .unknownItem?, .invalidArguments?, .serverRejectedRequest?:
            return "Races aren't available yet. Try again later."
        default:
            return fallback
        }
    }

    static let leaveBeforeFinal = "The result isn't final yet, so this race won't count in your race record or badges."
    static let fallback = "Couldn't update the race. Pull down to try again."
    static let timedOut = "That's taking too long. Check your connection and try again."
    static let missing = "That race isn't available. It may have been cancelled or removed."
    /// The track screen's per-race mute (the "Race updates" switch in Settings covers every race).
    static let mute = "Mute updates for this race"
    static let unmute = "Unmute"
    static let mutedNotice = "Updates for this race are muted. Unmute it from the menu."
}

extension RaceWording {
    /// What Leave does, said before it happens: before the start the entry is
    /// removed; while racing it stays in the standings marked left; after the
    /// end only this phone forgets the race. `recorded` is whether the race
    /// is already in this phone's race history (`RaceHistoryStore`): a race
    /// let go before its result was final there never counts, so the message
    /// says so.
    static func leaveMessage(race: Race?, now: Date, recorded: Bool) -> String {
        guard let race, now >= race.startDate else {
            return "The race hasn't started, so your entry is removed. You can join again with the link while joining is open."
        }
        if now >= race.endDate {
            let over = "The race is over. It goes from your list on this phone; your result stays in the race for everyone else."
            return recorded ? over : over + " " + leaveBeforeFinal
        }
        return "You stay in the standings with the steps you have, marked as left, and your steps stop counting. The race goes on for everyone else."
    }
}
