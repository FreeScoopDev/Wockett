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
    static func compute(race: Race, entries: [RaceEntry], now: Date,
                        isMine: (RaceEntry) -> Bool = { _ in false }) -> RaceStandings {
        let places = rank(entries)
        let everyoneFinished = entries.count >= 2 && entries.allSatisfy(\.hasFinished)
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
            endMoment = entries.compactMap(\.finishedAt).max()
        } else {
            endMoment = race.endDate
        }

        func syncedBy(_ moment: Date) -> (RaceEntry) -> Bool {
            { entry in (entry.syncedAt.map { $0 >= moment }) ?? false }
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
