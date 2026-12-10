import CloudKit
import Foundation

// Races (slice R4): the result of a race, pure. Built from the core's
// standings (`RaceStandings.compute`) and the screens' rows (`RaceRacerRow`),
// so places, ties, provisional and final are the core's; nothing here ranks
// anyone. Every function takes `now`.

/// One racer on the result screen.
struct RaceResultRacer: Identifiable, Equatable {
    let id: String
    /// The core's place: tied racers share it.
    let place: Int
    /// "You" for the viewer, "Hidden racer" for a hidden one, else the
    /// generated community name.
    let name: String
    /// This phone's private label for the racer; never for the viewer or a hidden racer.
    let label: String?
    /// The racer's emoji; `RaceRacerRow.hiddenEmoji` for a hidden racer.
    let emoji: String
    let steps: Int
    /// From the race's start to the moment this racer crossed the target;
    /// nil for a racer who did not finish.
    let timeTaken: TimeInterval?
    let isMine: Bool
    let hasLeft: Bool
    let isHidden: Bool

    var hasFinished: Bool { timeTaken != nil }
}

/// One step of the podium: places 1, 2 and 3 as the core gave them. Tied
/// racers share a step; a place nobody holds (1, 1, 3) has no step.
struct RacePodiumStep: Identifiable, Equatable {
    let place: Int
    let racers: [RaceResultRacer]
    var id: Int { place }
}

struct RaceResult: Equatable {
    enum Kind: Equatable {
        /// One racer at the halfway instant: no result.
        case nobodyJoined
        /// Someone reached the target: first to the line wins.
        case finished
        /// The deadline passed with nobody at the target: the leader wins.
        case noFinisher
        /// The viewer has crossed the line; others are still racing.
        case stillRacing
    }

    let kind: Kind
    /// The core's `isFinal`.
    let isFinal: Bool
    /// The core's count of racers still to sync (0 once final).
    let racersToSync: Int
    /// Places 1 to 3, best first.
    let podium: [RacePodiumStep]
    /// Every racer, best first (hidden and left ones included).
    let order: [RaceResultRacer]
    let mine: RaceResultRacer?
    /// Racers still running (not finished, not left) while `kind` is `.stillRacing`.
    let stillRunning: Int
    /// Whether this viewer's own place can no longer change: the result is
    /// final, or they crossed the line and every racer has synced since
    /// (anyone who left before then is not waited for, as in the core).
    let myPlaceSettled: Bool

    /// The share card is offered once the viewer's place is settled; never
    /// for "nobody joined", and never to someone who isn't racing.
    var offersShareCard: Bool { mine != nil && kind != .nobodyJoined && myPlaceSettled }

    /// Rematch is offered from an ended result (final or provisional) to
    /// anyone who raced; not while the race is still going.
    var offersRematch: Bool { mine != nil && kind != .stillRacing }

    /// The result to show, or nil when there is none yet: before the end,
    /// unless the viewer has already crossed the line.
    static func make(race: Race, standings: RaceStandings, rows: [RaceRacerRow],
                     labels: RaceLabelStore, now: Date) -> RaceResult? {
        let mineCrossed = standings.mine?.entry.hasFinished ?? false
        let kind: Kind
        switch standings.phase {
        case .upcoming:
            return nil
        case .running:
            guard mineCrossed else { return nil }
            kind = .stillRacing
        case .ended:
            if standings.nobodyJoined {
                kind = .nobodyJoined
            } else if standings.places.contains(where: { $0.entry.hasFinished }) {
                kind = .finished
            } else {
                kind = .noFinisher
            }
        }

        let entries = Dictionary(standings.places.map { ($0.entry.id.recordName, $0.entry) },
                                 uniquingKeysWith: { first, _ in first })
        let order: [RaceResultRacer] = rows.map { row in
            let finish = entries[row.id]?.finishedAt
            return RaceResultRacer(
                id: row.id, place: row.place,
                name: row.isMine ? "You" : (row.isHidden ? RaceRacerRow.hiddenName : row.generatedName),
                label: row.isMine || row.isHidden ? nil : labels.label(for: row.account),
                emoji: row.shownEmoji, steps: row.steps,
                timeTaken: finish.map { $0.timeIntervalSince(race.startDate) },
                isMine: row.isMine, hasLeft: row.hasLeft, isHidden: row.isHidden)
        }
        let podium: [RacePodiumStep] = kind == .nobodyJoined ? [] : (1...3).compactMap { place in
            let racers = order.filter { $0.place == place }
            return racers.isEmpty ? nil : RacePodiumStep(place: place, racers: racers)
        }

        var settled = standings.isFinal
        if !settled, let finish = standings.mine?.entry.finishedAt {
            settled = standings.places.allSatisfy { standing in
                let entry = standing.entry
                return (entry.leftAt.map { $0 <= finish } ?? false) || (entry.syncedAt.map { $0 >= finish } ?? false)
            }
        }
        let running = standings.places.filter { !$0.entry.hasFinished && !$0.entry.hasLeft }.count
        return RaceResult(kind: kind, isFinal: standings.isFinal, racersToSync: standings.racersToSync,
                          podium: podium, order: order, mine: order.first(where: \.isMine),
                          stillRunning: kind == .stillRacing ? running : 0,
                          myPlaceSettled: settled && kind != .nobodyJoined)
    }
}

// MARK: - Wording

enum RaceResultWording {
    /// How long a finisher took: "14 h 3 min", "2 d 4 h 12 min", "45 min",
    /// "under a minute". Days, hours and minutes, each left out when zero.
    static func timeTaken(_ seconds: TimeInterval) -> String {
        let minutes = Int(max(0, seconds) / 60)
        let days = minutes / 1_440, hours = (minutes % 1_440) / 60, mins = minutes % 60
        var parts: [String] = []
        if days > 0 { parts.append("\(days) d") }
        if hours > 0 { parts.append("\(hours) h") }
        if mins > 0 { parts.append("\(mins) min") }
        return parts.isEmpty ? "under a minute" : parts.joined(separator: " ")
    }

    /// "1 hour 2 minutes"-style words for VoiceOver.
    static func spokenTimeTaken(_ seconds: TimeInterval) -> String {
        let minutes = Int(max(0, seconds) / 60)
        let days = minutes / 1_440, hours = (minutes % 1_440) / 60, mins = minutes % 60
        func unit(_ count: Int, _ word: String) -> String { "\(count) \(word)\(count == 1 ? "" : "s")" }
        var parts: [String] = []
        if days > 0 { parts.append(unit(days, "day")) }
        if hours > 0 { parts.append(unit(hours, "hour")) }
        if mins > 0 { parts.append(unit(mins, "minute")) }
        return parts.isEmpty ? "under a minute" : parts.joined(separator: " ")
    }

    /// The big line at the top of the result.
    static func title(_ result: RaceResult) -> String {
        guard let mine = result.mine else {
            switch result.kind {
            case .nobodyJoined: return "Nobody else joined"
            default:
                let winners = result.order.filter { $0.place == 1 }
                guard let first = winners.first else { return "Race over" }
                return winners.count > 1 ? "A tie for 1st" : "\(first.name) won"
            }
        }
        let tied = result.order.contains { !$0.isMine && $0.place == mine.place }
        switch result.kind {
        case .nobodyJoined:
            return "Nobody else joined"
        case .stillRacing:
            return "You crossed the line!"
        case .finished, .noFinisher:
            if mine.place == 1 { return tied ? "You tied for 1st!" : "You won!" }
            let place = RaceWording.ordinal(mine.place)
            return tied ? "You tied for \(place)" : "You finished \(place)"
        }
    }

    /// The line under the title: what decided it, in plain words.
    static func detail(_ result: RaceResult, race: Race, locale: Locale = .current) -> String {
        let target = RaceWording.steps(race.targetSteps, locale: locale)
        switch result.kind {
        case .nobodyJoined:
            return "Nobody else joined by halfway, so this race has no result."
        case .noFinisher:
            return "Nobody reached \(target), so the leader at the deadline wins."
        case .stillRacing:
            if let time = result.mine?.timeTaken {
                return "You reached \(target) in \(timeTaken(time)). The others race on until they finish or time runs out."
            }
            return "The others race on until they finish or time runs out."
        case .finished:
            guard let mine = result.mine else { return "First to \(target) won." }
            if let time = mine.timeTaken {
                return "You reached \(target) in \(timeTaken(time))."
            }
            let short = max(0, race.targetSteps - mine.steps)
            return "You took \(RaceWording.steps(mine.steps, locale: locale)), \(short.formatted(.number.locale(locale))) short of the line."
        }
    }

    /// Provisional or final, in the core's words; while still racing, how
    /// many are still running. Nil for "nobody joined".
    static func status(_ result: RaceResult, standings: RaceStandings) -> String? {
        switch result.kind {
        case .nobodyJoined:
            return nil
        case .stillRacing:
            let count = result.stillRunning
            return "Still racing: \(count) racer\(count == 1 ? "" : "s") on the course. Places may change until the race ends."
        case .finished, .noFinisher:
            return RaceWording.resultLine(standings)
        }
    }

    /// "22,640 steps · 1 d 14 h", "· left" for a racer who left.
    static func racerDetail(_ racer: RaceResultRacer, locale: Locale = .current) -> String {
        var parts = [RaceWording.steps(racer.steps, locale: locale)]
        if let time = racer.timeTaken { parts.append(timeTaken(time)) }
        if racer.hasLeft { parts.append("left") }
        return parts.joined(separator: " · ")
    }

    /// What VoiceOver says for one racer: place, name, label, steps, time, left.
    static func spoken(_ racer: RaceResultRacer, tied: Bool, locale: Locale = .current) -> String {
        var parts = ["\(tied ? "Tied " : "")\(RaceWording.ordinal(racer.place))", racer.name]
        if let label = racer.label { parts.append(label) }
        parts.append(RaceWording.steps(racer.steps, locale: locale))
        if let time = racer.timeTaken { parts.append("finished in \(spokenTimeTaken(time))") }
        if racer.hasLeft { parts.append("left the race") }
        return parts.joined(separator: ", ")
    }

    /// The podium as one sentence: "1st, You. 2nd, BraveOtter42. 3rd, tied, A and B."
    static func spokenPodium(_ podium: [RacePodiumStep]) -> String {
        podium.map { step in
            let names = step.racers.map(\.name)
            let joined = names.count > 1
                ? "tied, " + names.dropLast().joined(separator: ", ") + " and " + (names.last ?? "")
                : (names.first ?? "")
            return "\(RaceWording.ordinal(step.place)), \(joined)."
        }.joined(separator: " ")
    }
}
