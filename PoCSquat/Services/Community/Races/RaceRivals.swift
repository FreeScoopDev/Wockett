import Foundation

// Races (slice R5): the record per opponent, the Rivals list and the win
// streak, pure, from this phone's race history (`RaceHistoryStore`). Only the
// race's own racers are ever compared: there is no leaderboard.

/// Me against one opponent, over the final races we were both in: whoever
/// placed higher wins that race; a tie counts for neither.
struct RaceHeadToHead: Equatable {
    var races = 0
    var mine = 0
    var theirs = 0

    static func between(meAnd account: String, in history: [RaceHistoryEntry]) -> RaceHeadToHead {
        var record = RaceHeadToHead()
        for entry in history {
            guard let them = entry.opponents.first(where: { $0.account == account }) else { continue }
            record.races += 1
            if entry.myPlace < them.place { record.mine += 1 }
            if them.place < entry.myPlace { record.theirs += 1 }
        }
        return record
    }
}

/// One opponent on the Rivals list, keyed by account.
struct RaceRival: Identifiable, Equatable {
    let account: String
    /// "Hidden racer" for a hidden one, else their latest generated name.
    let name: String
    /// Their latest emoji; `RaceRacerRow.hiddenEmoji` for a hidden racer.
    let emoji: String
    /// This phone's private label; never for a hidden racer.
    let label: String?
    let isHidden: Bool
    let record: RaceHeadToHead
    var id: String { account }
}

enum RaceRivals {
    /// Everyone this phone has finished a race with, most races shared
    /// first, then most wins over them. An opponent is hidden when Community
    /// hid them in any shared race or hides them now (`isHiddenNow`).
    static func make(history: [RaceHistoryEntry], labels: RaceLabelStore,
                     isHiddenNow: (RaceHistoryOpponent) -> Bool = { _ in false }) -> [RaceRival] {
        var latest: [String: RaceHistoryOpponent] = [:]
        var hidden: Set<String> = []
        for entry in history {     // oldest first, so the last name seen wins
            for opponent in entry.opponents {
                guard let account = opponent.account, !account.isEmpty else { continue }
                latest[account] = opponent
                if opponent.isHidden || isHiddenNow(opponent) { hidden.insert(account) }
            }
        }
        let rivals = latest.map { account, opponent -> RaceRival in
            let isHidden = hidden.contains(account)
            return RaceRival(account: account, name: isHidden ? RaceRacerRow.hiddenName : opponent.name,
                             emoji: isHidden ? RaceRacerRow.hiddenEmoji : opponent.emoji,
                             label: isHidden ? nil : labels.label(for: account), isHidden: isHidden,
                             record: RaceHeadToHead.between(meAnd: account, in: history))
        }
        return rivals.sorted {
            ($1.record.races, $1.record.mine, $0.name, $0.account) < ($0.record.races, $0.record.mine, $1.name, $1.account)
        }
    }

    /// "You 3, BraveOtter42 1"; the name carries the private label when one
    /// is set ("BraveOtter42 (Mum)"). A hidden racer is "Hidden racer".
    static func recordLine(_ record: RaceHeadToHead, name: String) -> String {
        "You \(record.mine), \(name) \(record.theirs)"
    }

    /// The name a record line uses for an opponent.
    static func shownName(name: String, account: String?, isHidden: Bool, labels: RaceLabelStore) -> String {
        isHidden ? RaceRacerRow.hiddenName : labels.displayName(name, account: account)
    }

    /// The line for one racer on a screen (result order, standings): nil for
    /// me, for a racer with no account, or before any final race together.
    static func recordLine(account: String?, name: String, isMine: Bool, isHidden: Bool,
                           history: [RaceHistoryEntry], labels: RaceLabelStore) -> String? {
        guard !isMine, let account, !account.isEmpty else { return nil }
        let record = RaceHeadToHead.between(meAnd: account, in: history)
        guard record.races > 0 else { return nil }
        return recordLine(record, name: shownName(name: name, account: account, isHidden: isHidden, labels: labels))
    }
}

/// Consecutive final races won, by race end date. A loss or a tie for 1st
/// breaks it.
struct RaceWinStreak: Equatable {
    /// The run of wins ending with the latest race.
    let current: Int
    /// The longest run in the history.
    let best: Int

    /// Shown on the Races screen from 2.
    static let shownFrom = 2

    static func from(_ history: [RaceHistoryEntry]) -> RaceWinStreak {
        let ordered = history.sorted { ($0.endedAt, $0.raceRecordName) < ($1.endedAt, $1.raceRecordName) }
        var run = 0, best = 0
        for entry in ordered {
            run = entry.isWin ? run + 1 : 0
            best = max(best, run)
        }
        return RaceWinStreak(current: run, best: best)
    }

    /// "3 wins in a row · best 4"; "Best: 4 wins in a row" once the current
    /// run is under 2; nil when no streak of 2 has happened.
    var line: String? {
        if current >= Self.shownFrom {
            return best > current ? "\(current) wins in a row · best \(best)" : "\(current) wins in a row, your best"
        }
        return best >= Self.shownFrom ? "Best streak: \(best) wins in a row" : nil
    }
}
