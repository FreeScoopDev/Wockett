import Foundation
import CloudKit

// Races (slice R1): who is where, pure. From a race, its entries and `now`.

enum RacePhase: Equatable {
    case upcoming
    case running
    case ended
}

/// One racer's line in the standings.
struct RaceStanding: Equatable {
    let entry: RaceEntry
    /// 1-based. Exact ties share a place and the next place is skipped (1, 1, 3).
    let place: Int
    /// Steps behind the nearest racer with a better place; nil in first place.
    let gapToAhead: Int?

    /// The racer left the race after it started: shown as left, ranked by
    /// the steps (and any finish) the entry had.
    var hasLeft: Bool { entry.hasLeft }
    /// Community hides this racer: show "Hidden racer", no name or emoji.
    var isHidden: Bool { entry.isHidden }
}

/// Who the racers of a race are, from every valid entry read: one entry per
/// account (the newest `syncedAt`), taken in the order the accounts first
/// created an entry, and only the first `RaceRules.maxRacers`. The 8-racer
/// cap and one entry per account are enforced here, by every reader, not
/// only at join time. Pure; the service and the screens both use it.
enum RaceRoster {
    /// Which of one account's entries counts (also for adopting and
    /// restoring this account's own): the newest `syncedAt`, one with a
    /// `syncedAt` over one without, then the smaller record name.
    static func isPreferred(syncedAt: Date?, recordName: String,
                            over otherSyncedAt: Date?, recordName otherName: String) -> Bool {
        switch (syncedAt, otherSyncedAt) {
        case let (mine?, other?) where mine != other: return mine > other
        case (.some, .none): return true
        case (.none, .some): return false
        default: return recordName < otherName
        }
    }

    static func racers(_ entries: [RaceEntry]) -> [RaceEntry] {
        // An entry with no account (never from CloudKit) is its own racer.
        let byAccount = Dictionary(grouping: entries) { $0.account ?? "entry:" + $0.id.recordName }
        let kept: [(entry: RaceEntry, firstCreated: Date?)] = byAccount.values.compactMap { group in
            let newest = group.max { lhs, rhs in
                isPreferred(syncedAt: rhs.syncedAt, recordName: rhs.id.recordName,
                            over: lhs.syncedAt, recordName: lhs.id.recordName)
            }
            return newest.map { ($0, group.compactMap(\.createdAt).min()) }
        }
        let ordered = kept.sorted { lhs, rhs in
            switch (lhs.firstCreated, rhs.firstCreated) {
            case let (left?, right?) where left != right: return left < right
            case (.some, .none): return true
            case (.none, .some): return false
            default: return lhs.entry.id.recordName < rhs.entry.id.recordName
            }
        }
        return ordered.prefix(RaceRules.maxRacers).map(\.entry)
    }
}

struct RaceStandings: Equatable {
    let phase: RacePhase
    /// Best first.
    let places: [RaceStanding]
    /// One racer at the halfway instant: the race ends without a result.
    let nobodyJoined: Bool
    /// The moment that decides the winner: the earliest `finishedAt`, or the
    /// deadline once it has passed with nobody finished. Nil before either.
    let winningMoment: Date?
    /// When the race ended: the halfway instant for "nobody joined", the last
    /// finish when everyone finished, else the deadline. Nil while not ended.
    let endMoment: Date?
    /// A winner exists and every racer synced at or after the winning moment.
    let winnerConfirmed: Bool
    /// Ended, and every racer synced at or after the end, or 24 hours have
    /// passed since the deadline. Until then the result is provisional.
    let isFinal: Bool
    /// Racers whose last sync is before the moment that matters now (the end
    /// once ended, else the winning moment); 0 once final.
    let racersToSync: Int
    /// The viewer's own line, if the viewer is racing.
    let mine: RaceStanding?

    var myPlace: Int? { mine?.place }
    var myGap: Int? { mine?.gapToAhead }
    /// The racers in first place (more than one on an exact tie); empty
    /// while there is no winner.
    var winners: [RaceEntry] {
        guard winningMoment != nil, !nobodyJoined else { return [] }
        return places.filter { $0.place == 1 }.map(\.entry)
    }

    /// `isMine` says which entry is the viewer's (the service knows: the
    /// account that created it, or the entry this phone joined with).
    /// `entries` are the racers (`RaceRoster.racers`), hidden and left ones
    /// included: every viewer gets the same standings. A left entry is
    /// ranked like any other; it never syncs again, so it is not waited for
    /// (it counts as synced) and does not need to finish for "everyone
    /// finished".
    static func compute(race: Race, entries: [RaceEntry], now: Date,
                        isMine: (RaceEntry) -> Bool = { _ in false }) -> RaceStandings {
        let places = rank(entries)
        let stillRacing = entries.filter { !$0.hasLeft }
        let everyoneFinished = entries.count >= 2 && !stillRacing.isEmpty && stillRacing.allSatisfy(\.hasFinished)
        let nobodyJoined = now >= race.halfway && entries.count <= 1

        let phase: RacePhase
        if now < race.startDate && !nobodyJoined {
            phase = .upcoming
        } else if nobodyJoined || now >= race.endDate || everyoneFinished {
            phase = .ended
        } else {
            phase = .running
        }

        let firstFinish = entries.compactMap(\.finishedAt).min()
        let winningMoment: Date?
        if nobodyJoined {
            winningMoment = nil
        } else if let firstFinish {
            winningMoment = firstFinish
        } else if now >= race.endDate {
            winningMoment = race.endDate
        } else {
            winningMoment = nil
        }

        let endMoment: Date?
        if phase != .ended {
            endMoment = nil
        } else if nobodyJoined {
            endMoment = race.halfway
        } else if everyoneFinished {
            endMoment = stillRacing.compactMap(\.finishedAt).max()
        } else {
            endMoment = race.endDate
        }

        func syncedBy(_ moment: Date) -> (RaceEntry) -> Bool {
            // A racer who left by `moment` will never sync again: nothing to wait for.
            { entry in (entry.leftAt.map { $0 <= moment } ?? false) || (entry.syncedAt.map { $0 >= moment } ?? false) }
        }
        let winnerConfirmed = winningMoment.map { entries.allSatisfy(syncedBy($0)) } ?? false
        let pastGrace = now >= race.endDate.addingTimeInterval(RaceRules.resultGrace)
        let isFinal: Bool
        if nobodyJoined {
            isFinal = true
        } else if let endMoment {
            isFinal = pastGrace || entries.allSatisfy(syncedBy(endMoment))
        } else {
            isFinal = false
        }
        let waitingFor = endMoment ?? winningMoment
        let racersToSync = isFinal ? 0 : (waitingFor.map { moment in
            entries.filter { !syncedBy(moment)($0) }.count
        } ?? 0)

        return RaceStandings(phase: phase, places: places, nobodyJoined: nobodyJoined,
                             winningMoment: winningMoment, endMoment: endMoment,
                             winnerConfirmed: winnerConfirmed, isFinal: isFinal,
                             racersToSync: racersToSync, mine: places.first { isMine($0.entry) })
    }

    /// Earlier `finishedAt` first (finished racers before the rest), then
    /// more steps. Racers equal on both share a place.
    static func rank(_ entries: [RaceEntry]) -> [RaceStanding] {
        func isAhead(_ lhs: RaceEntry, _ rhs: RaceEntry) -> Bool {
            switch (lhs.finishedAt, rhs.finishedAt) {
            case let (left?, right?) where left != right: return left < right
            case (.some, .none): return true
            case (.none, .some): return false
            default: return lhs.steps > rhs.steps
            }
        }
        // Record name last, so equal racers come out in the same order every time.
        let sorted = entries.sorted {
            if isAhead($0, $1) { return true }
            if isAhead($1, $0) { return false }
            return $0.id.recordName < $1.id.recordName
        }
        var result: [RaceStanding] = []
        for (index, entry) in sorted.enumerated() {
            let tiedWithPrevious = index > 0 && !isAhead(sorted[index - 1], entry)
            let place = tiedWithPrevious ? result[index - 1].place : index + 1
            // The nearest racer with a better place: the last one before this place began.
            let ahead = place > 1 ? sorted[place - 2] : nil
            let gap = ahead.map { max(0, $0.steps - entry.steps) }
            result.append(RaceStanding(entry: entry, place: place, gapToAhead: gap))
        }
        return result
    }
}
