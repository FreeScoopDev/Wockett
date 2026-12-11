import Foundation
import CloudKit

// Races (slice R3): what the phone remembers of a race between syncs, and
// which pings a change earns. Pure: `RacePingDecision.decide` is a function of
// (previous, current, now, settings), tested without notifications. Pings are
// local and fire when the phone next syncs (a HealthKit wake or the hourly
// refresh), so they can be an hour or more late: the copy never claims
// "just now" or live timing.

// MARK: - Notification kinds

/// The race pings. Each race has its own identifier per notice
/// (`NotificationKind.race`), so a new one replaces its own last copy and
/// leaving or muting a race removes exactly that race's scheduled ones.
enum RaceNotice: String, CaseIterable {
    /// Scheduled at join or create for the start instant.
    case start
    /// A racer who was behind is now ahead (several collapse into one).
    case passed
    /// The first racer to finish, when it is not me.
    case finisher
    /// My own crossing.
    case youFinished = "you-finished"
    /// Scheduled 3 hours before the deadline (1 hour for a one-day race).
    case endingSoon = "ending-soon"
    /// The result became final.
    case final
    /// Races R6: pokes received in one sync (several collapse into one).
    case poke
}

enum RaceNotifications {
    /// `userInfo` key of every race ping: the race's record name. A tap on
    /// any race ping opens that race (`NotificationService.pendingRaceRecordName`).
    static let raceRecordNameKey = "wkt.race"
    /// Notification Center groups race pings together.
    static let thread = "wkt.races"
    /// At most one "passed" ping per race in this long.
    static let passedInterval: TimeInterval = 3 * 3_600

    /// How long before the deadline "ending soon" fires: 1 hour for a
    /// one-day race (read with the same clock-change slack as the rules),
    /// else 3 hours.
    static func endingSoonLead(start: Date, deadline: Date) -> TimeInterval {
        deadline.timeIntervalSince(start) <= 86_400 + RaceRules.lengthSlack ? 3_600 : 3 * 3_600
    }

    static func endingSoonDate(start: Date, deadline: Date) -> Date {
        deadline.addingTimeInterval(-endingSoonLead(start: start, deadline: deadline))
    }
}

// MARK: - Shared wording

/// Race words that pings and screens must say the same way. Named apart
/// from the screens' own wording type so both can live side by side.
enum RaceWordingShared {
    /// A racer Community hides: never named, never labelled, no emoji.
    static let hiddenRacer = "Hidden racer"
}

// MARK: - Standings memory

/// The standings a phone last saw for one race: place per racer, who had
/// finished, the phase and how settled the result was. Stored after every
/// sync (`RaceSyncMemory`), on this phone only. Every field decodes with a
/// default: the memory is decoded as a whole with `try?`, so one field an
/// older build did not write would otherwise wipe every race's standings.
struct RaceSnapshot: Codable, Equatable {
    enum Phase: String, Codable {
        case upcoming, running, ended

        init(_ phase: RacePhase) {
            switch phase {
            case .upcoming: self = .upcoming
            case .running:  self = .running
            case .ended:    self = .ended
            }
        }
    }

    var phase: Phase
    /// Place per racer key (`RaceSnapshot.key`).
    var places: [String: Int]
    /// Keys of the racers who had finished.
    var finished: Set<String>
    /// Keys in first place among finishers (more than one on an exact tie);
    /// empty while nobody has finished.
    var firstFinishers: [String]
    /// This phone's racer, if it is racing.
    var myKey: String?
    var winnerConfirmed: Bool
    var isFinal: Bool
    var nobodyJoined: Bool
    /// Keys of the racers who had left the race (their totals are frozen).
    var left: Set<String>

    var myPlace: Int? { myKey.flatMap { places[$0] } }
    var iFinished: Bool { myKey.map(finished.contains) ?? false }

    /// One key per racer: the account, as `RaceRoster` groups them.
    static func key(of entry: RaceEntry) -> String {
        entry.account ?? "entry:" + entry.id.recordName
    }

    init(phase: Phase, places: [String: Int], finished: Set<String>, firstFinishers: [String], myKey: String?,
         winnerConfirmed: Bool = false, isFinal: Bool = false, nobodyJoined: Bool = false,
         left: Set<String> = []) {
        self.phase = phase
        self.places = places
        self.finished = finished
        self.firstFinishers = firstFinishers
        self.myKey = myKey
        self.winnerConfirmed = winnerConfirmed
        self.isFinal = isFinal
        self.nobodyJoined = nobodyJoined
        self.left = left
    }

    private enum CodingKeys: String, CodingKey {
        case phase, places, finished, firstFinishers, myKey, winnerConfirmed, isFinal, nobodyJoined, left
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(phase: try c.decodeIfPresent(Phase.self, forKey: .phase) ?? .running,
                  places: try c.decodeIfPresent([String: Int].self, forKey: .places) ?? [:],
                  finished: try c.decodeIfPresent(Set<String>.self, forKey: .finished) ?? [],
                  firstFinishers: try c.decodeIfPresent([String].self, forKey: .firstFinishers) ?? [],
                  myKey: try c.decodeIfPresent(String.self, forKey: .myKey),
                  winnerConfirmed: try c.decodeIfPresent(Bool.self, forKey: .winnerConfirmed) ?? false,
                  isFinal: try c.decodeIfPresent(Bool.self, forKey: .isFinal) ?? false,
                  nobodyJoined: try c.decodeIfPresent(Bool.self, forKey: .nobodyJoined) ?? false,
                  left: try c.decodeIfPresent(Set<String>.self, forKey: .left) ?? [])
    }

    init(_ standings: RaceStandings) {
        var places: [String: Int] = [:]
        var finished: Set<String> = []
        var left: Set<String> = []
        for line in standings.places {
            let key = Self.key(of: line.entry)
            places[key] = line.place
            if line.entry.hasFinished { finished.insert(key) }
            if line.entry.hasLeft { left.insert(key) }
        }
        // Finished racers rank first, so the first finishers are first place,
        // when first place has finished.
        let firsts = standings.places.filter { $0.place == 1 && $0.entry.hasFinished }.map { Self.key(of: $0.entry) }
        self.init(phase: Phase(standings.phase), places: places, finished: finished, firstFinishers: firsts,
                  myKey: standings.mine.map { Self.key(of: $0.entry) },
                  winnerConfirmed: standings.winnerConfirmed, isFinal: standings.isFinal,
                  nobodyJoined: standings.nobodyJoined, left: left)
    }
}

// MARK: - Decision

/// Whether this race may ping: the "Race updates" switch and the race's mute.
struct RacePingSettings: Equatable {
    var raceUpdatesOn: Bool
    var raceMuted: Bool

    var allowsPings: Bool { raceUpdatesOn && !raceMuted }

    static let on = RacePingSettings(raceUpdatesOn: true, raceMuted: false)
}

enum RacePing: Equatable {
    /// Racer keys that passed me, best placed first.
    case passed(by: [String])
    /// The first racer to finish (not me).
    case someoneFinished(String)
    /// My own crossing, at the place the phone knows.
    case youFinished(place: Int, provisional: Bool)
    /// The result became final.
    case resultFinal(place: Int, racers: Int)

    var notice: RaceNotice {
        switch self {
        case .passed:          return .passed
        case .someoneFinished: return .finisher
        case .youFinished:     return .youFinished
        case .resultFinal:     return .final
        }
    }
}

enum RacePingDecision {
    /// The pings earned between two syncs of one race. Nothing when pings
    /// are off or muted, on the first sync (`previous` nil: just joined, or
    /// joined late) and when this phone is not racing. A result going final
    /// is the only ping that sync (it says everything the others would),
    /// and only once: never when `previous` was already final.
    ///
    /// - Passed: a racer placed behind me last time is placed ahead now,
    ///   while the race runs and I have not finished. Several are one ping.
    ///   At most one per `RaceNotifications.passedInterval` since
    ///   `lastPassedPing`. My own moves (I pass someone, or a racer new to
    ///   the standings appears ahead) never ping, and neither does a racer
    ///   who has left (left between syncs, or I dropped below a frozen total).
    /// - Someone finished: the first finisher only, and not when it is me.
    /// - You finished: when my own crossing first shows; provisional unless
    ///   the result is settled (a confirmed winner for first place).
    static func decide(previous: RaceSnapshot?, current: RaceSnapshot, now: Date, settings: RacePingSettings,
                       lastPassedPing: Date?) -> [RacePing] {
        guard settings.allowsPings, let previous, let me = current.myKey, let myPlace = current.places[me]
        else { return [] }

        if current.isFinal {
            guard !previous.isFinal, !current.nobodyJoined else { return [] }
            return [.resultFinal(place: myPlace, racers: current.places.count)]
        }

        var pings: [RacePing] = []
        if current.iFinished && !previous.iFinished {
            let provisional = myPlace == 1 ? !current.winnerConfirmed : true
            pings.append(.youFinished(place: myPlace, provisional: provisional))
        } else if previous.firstFinishers.isEmpty, let first = current.firstFinishers.first,
                  !current.firstFinishers.contains(me) {
            pings.append(.someoneFinished(first))
        }

        if current.phase == .running, !current.iFinished, previous.myKey == me,
           let myPrevious = previous.places[me] {
            let passers = current.places
                .filter { key, place in
                    key != me && !current.left.contains(key) && !previous.left.contains(key)
                        && place < myPlace && (previous.places[key].map { $0 > myPrevious } ?? false)
                }
                .sorted { $0.value != $1.value ? $0.value < $1.value : $0.key < $1.key }
                .map(\.key)
            let recentlyPinged = lastPassedPing.map { now.timeIntervalSince($0) < RaceNotifications.passedInterval }
                ?? false
            if !passers.isEmpty && !recentlyPinged {
                pings.append(.passed(by: passers))
            }
        }
        return pings
    }
}

// MARK: - Copy

/// The words of every race ping. Pings arrive when the phone next syncs,
/// so nothing here says "just now" or implies live timing.
enum RacePingCopy {
    struct Message: Equatable {
        let title: String
        let body: String
    }

    /// "2nd" inside English sentences whatever the phone's region: the app
    /// has no other language, so the phone's locale would mix "2." into them.
    static func ordinalFormatter() -> NumberFormatter {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US")
        formatter.numberStyle = .ordinal
        return formatter
    }

    static func ordinal(_ place: Int) -> String {
        ordinalFormatter().string(from: NSNumber(value: place)) ?? "\(place)"
    }

    private static func heading(_ info: RaceSyncInfo) -> String { "\(info.emoji) \(info.title)" }

    /// Fires at the start instant, so "has started" is true when it shows.
    static func start(_ info: RaceSyncInfo) -> Message {
        Message(title: "\(heading(info)) has started",
                body: "Steps count from the start. Open Wockett to see the field.")
    }

    /// Fires at its own time, so the hours it names are true when it shows.
    static func endingSoon(_ info: RaceSyncInfo) -> Message {
        let lead = RaceNotifications.endingSoonLead(start: info.startDate, deadline: info.endDate)
        let when = lead <= 3_600 ? "in an hour" : "in 3 hours"
        return Message(title: "\(heading(info)) ends \(when)",
                       body: "There's still time to reach \(info.targetSteps.formatted()) steps.")
    }

    /// `names`: how each racer reads on this phone (private label, else
    /// generated name, `RaceWordingShared.hiddenRacer` when hidden).
    static func message(for ping: RacePing, info: RaceSyncInfo, names: [String: String]) -> Message {
        switch ping {
        case .passed(let keys):
            if keys.count == 1, let name = names[keys[0]] {
                return Message(title: heading(info), body: "\(name) has passed you. Open Wockett to see the gap.")
            }
            return Message(title: heading(info),
                           body: "\(keys.count) racers have passed you. Open Wockett to see the gap.")
        case .someoneFinished(let key):
            let name = names[key] ?? RaceWordingShared.hiddenRacer
            return Message(title: heading(info),
                           body: "\(name) has reached the finish. The race goes on for the other places.")
        case .youFinished(let place, let provisional):
            if place == 1 {
                return provisional
                    ? Message(title: "You reached the finish first in \(heading(info))",
                              body: "Provisional until every racer's phone has synced.")
                    : Message(title: "You won \(heading(info))!",
                              body: "First to \(info.targetSteps.formatted()) steps.")
            }
            return Message(title: "You finished \(heading(info))",
                           body: "\(ordinal(place)) place so far. Provisional until every racer's phone has synced.")
        case .resultFinal(let place, let racers):
            if place == 1 {
                return Message(title: "You won \(heading(info))", body: "The result is final.")
            }
            return Message(title: "\(heading(info)): the result is final",
                           body: "You finished \(ordinal(place)) of \(racers).")
        }
    }
}
