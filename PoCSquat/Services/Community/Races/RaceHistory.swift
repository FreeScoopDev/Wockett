import CloudKit
import Foundation

// Races (slice R5): this phone's own history of finished races, which the
// rewards (badges, the record per opponent, the win streak) are counted
// from. Written once per race, when its result goes final, and kept on this
// phone only: the public records may be deleted later, and nothing here is
// ever uploaded. A provisional result never counts, and neither does
// "nobody joined" (no result) or a race this phone wasn't racing in.
//
// Written from `RaceHistoryStore.observe`, called only by
// `RaceSyncCoordinator.record`: the one sync path, which the screens'
// `RaceSync.refresh` goes through (`syncRace`) as background syncs do.

/// One opponent in a finished race, as this phone saw them when it went final.
struct RaceHistoryOpponent: Codable, Equatable {
    /// CloudKit's creator of their entry: what the record per opponent and a
    /// private label are keyed by. Nil when CloudKit didn't say.
    let account: String?
    /// Their entry's record name, for Community's hide check.
    let entryRecordName: String
    /// Their generated community name then.
    let name: String
    let emoji: String
    let place: Int
    /// Hidden by Community when the race went final: never shown by name.
    let isHidden: Bool
}

/// One finished race with a final result, from this phone's point of view.
struct RaceHistoryEntry: Codable, Equatable, Identifiable {
    let raceRecordName: String
    let title: String
    let emoji: String
    let targetSteps: Int
    /// When the race ended (the core's `endMoment`): what the streak is ordered by.
    let endedAt: Date
    /// The core's place: tied racers share it.
    let myPlace: Int
    /// Everyone in the race, me included.
    let racerCount: Int
    let opponents: [RaceHistoryOpponent]
    /// Steps between me and the racer just behind me, when neither of us
    /// crossed the line (the leader at the deadline won). Nil otherwise.
    let marginSteps: Int?
    /// Time between my crossing and that of the racer just behind me, when
    /// both crossed. Nil otherwise.
    let marginTime: TimeInterval?
    /// At some sync while the race was running, I was behind the leader by
    /// at least `RaceHistory.comebackShare` of the target.
    let trailedByAFifth: Bool

    var id: String { raceRecordName }

    /// First, alone: a tie for 1st is not a win.
    var isWin: Bool { myPlace == 1 && !opponents.contains { $0.place == 1 } }
    /// 1st to 3rd (ties included), in a race of at least
    /// `RaceHistory.podiumMinRacers` racers: in a race of three, third is last.
    var isPodium: Bool { myPlace <= 3 && racerCount >= RaceHistory.podiumMinRacers }
    /// Won by under `RaceHistory.photoFinishSteps` steps, or under
    /// `RaceHistory.photoFinishTime` between crossings.
    var isPhotoFinish: Bool {
        guard isWin else { return false }
        if let marginSteps, marginSteps < RaceHistory.photoFinishSteps { return true }
        if let marginTime, marginTime < RaceHistory.photoFinishTime { return true }
        return false
    }
    var isComeback: Bool { isWin && trailedByAFifth }
}

// Decoded field by field, so an entry written by another build (a field
// added or dropped later) still reads: only the race, its end and my place
// are required.
extension RaceHistoryOpponent {
    private enum CodingKeys: String, CodingKey {
        case account, entryRecordName, name, emoji, place, isHidden
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(account: try c.decodeIfPresent(String.self, forKey: .account),
                  entryRecordName: try c.decodeIfPresent(String.self, forKey: .entryRecordName) ?? "",
                  name: try c.decodeIfPresent(String.self, forKey: .name) ?? "",
                  emoji: try c.decodeIfPresent(String.self, forKey: .emoji) ?? "",
                  place: try c.decodeIfPresent(Int.self, forKey: .place) ?? Int.max,
                  isHidden: try c.decodeIfPresent(Bool.self, forKey: .isHidden) ?? false)
    }
}

extension RaceHistoryEntry {
    private enum CodingKeys: String, CodingKey {
        case raceRecordName, title, emoji, targetSteps, endedAt, myPlace, racerCount, opponents
        case marginSteps, marginTime, trailedByAFifth
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let opponents = try c.decodeIfPresent([RaceHistoryOpponent].self, forKey: .opponents) ?? []
        self.init(raceRecordName: try c.decode(String.self, forKey: .raceRecordName),
                  title: try c.decodeIfPresent(String.self, forKey: .title) ?? "",
                  emoji: try c.decodeIfPresent(String.self, forKey: .emoji) ?? "",
                  targetSteps: try c.decodeIfPresent(Int.self, forKey: .targetSteps) ?? 0,
                  endedAt: try c.decode(Date.self, forKey: .endedAt),
                  myPlace: try c.decode(Int.self, forKey: .myPlace),
                  racerCount: try c.decodeIfPresent(Int.self, forKey: .racerCount) ?? opponents.count + 1,
                  opponents: opponents,
                  marginSteps: try c.decodeIfPresent(Int.self, forKey: .marginSteps),
                  marginTime: try c.decodeIfPresent(TimeInterval.self, forKey: .marginTime),
                  trailedByAFifth: try c.decodeIfPresent(Bool.self, forKey: .trailedByAFifth) ?? false)
    }
}

enum RaceHistory {
    static let photoFinishSteps = 500
    static let photoFinishTime: TimeInterval = 10 * 60
    /// "Trailing" for a comeback: behind the leader by a fifth of the target.
    static let comebackShare = 0.2
    /// A top-3 place counts toward the Podium badge only in a race of this
    /// many racers or more (everyone in the result's full order).
    static let podiumMinRacers = 4

    /// The history entry for a race whose result is final, from the core's
    /// standings; nil while provisional, for "nobody joined", or when this
    /// phone isn't one of the racers.
    static func entry(race: Race, standings: RaceStandings, trailed: Bool) -> RaceHistoryEntry? {
        guard standings.isFinal, !standings.nobodyJoined, let mine = standings.mine else { return nil }
        // A race I left is not one I finished: no place, win or streak from it.
        guard !mine.hasLeft else { return nil }
        let others = standings.places.filter { $0.entry.id != mine.entry.id }
        let opponents = others.map { standing in
            RaceHistoryOpponent(account: standing.entry.account, entryRecordName: standing.entry.id.recordName,
                                name: standing.entry.displayName, emoji: standing.entry.emoji, place: standing.place,
                                isHidden: standing.isHidden)
        }
        // The racer just behind: the best place after mine.
        let behind = others.filter { $0.place > mine.place }.min { $0.place < $1.place }
        var marginSteps: Int?
        var marginTime: TimeInterval?
        if let behind {
            switch (mine.entry.finishedAt, behind.entry.finishedAt) {
            case let (mineAt?, theirsAt?):
                marginTime = max(0, theirsAt.timeIntervalSince(mineAt))
            case (nil, nil):
                marginSteps = max(0, mine.entry.steps - behind.entry.steps)
            default:
                // I crossed and they didn't: their total at the end says
                // nothing about how close it was when I crossed.
                break
            }
        }
        return RaceHistoryEntry(raceRecordName: race.recordName, title: race.title, emoji: race.emoji,
                                targetSteps: race.targetSteps, endedAt: standings.endMoment ?? race.endDate,
                                myPlace: mine.place, racerCount: standings.places.count, opponents: opponents,
                                marginSteps: marginSteps, marginTime: marginTime, trailedByAFifth: trailed)
    }

    /// Whether I am behind the leader by a fifth of the target or more,
    /// while the race is running. Never once it has ended.
    static func isTrailing(race: Race, standings: RaceStandings) -> Bool {
        guard standings.phase == .running, let mine = standings.mine else { return false }
        let best = standings.places.filter { $0.entry.id != mine.entry.id }.map(\.entry.steps).max() ?? 0
        return Double(best - mine.entry.steps) >= comebackShare * Double(race.targetSteps)
    }
}

/// The history on this phone, in UserDefaults (the sync coordinator's:
/// `.standard` in the app, the seed's or a test's own otherwise). The screens
/// read it through `RaceEnvironment.history`, the coordinator's store, so
/// they read what it writes. Never uploaded.
struct RaceHistoryStore {
    /// JSON `[RaceHistoryEntry]`.
    static let key = "wkt_raceHistory_v1"
    /// Record names of running races in which I have been seen trailing by a
    /// fifth of the target, oldest first; a race leaves the list when it
    /// goes into history.
    static let trailedKey = "wkt_raceTrailed_v1"
    /// The newest races kept: the badges and records count from these.
    static let maxEntries = 500
    /// Running races remembered as trailed. Far more than this phone can be
    /// in at once (`RaceRules`), so only races that vanished without going
    /// final are ever dropped.
    static let maxTrailed = 50

    var defaults: UserDefaults = .standard

    /// What is stored: nil when there is a history that can't be read (a
    /// later build's format, damage), which must then never be overwritten.
    private func stored() -> [RaceHistoryEntry]? {
        guard let data = defaults.data(forKey: Self.key) else { return [] }
        return try? JSONDecoder().decode([RaceHistoryEntry].self, from: data)
    }

    private static func ordered(_ entries: [RaceHistoryEntry]) -> [RaceHistoryEntry] {
        entries.sorted { ($0.endedAt, $0.raceRecordName) < ($1.endedAt, $1.raceRecordName) }
    }

    /// Oldest end first; empty when none can be read.
    var entries: [RaceHistoryEntry] { Self.ordered(stored() ?? []) }

    func entry(for raceRecordName: String) -> RaceHistoryEntry? {
        entries.first { $0.raceRecordName == raceRecordName }
    }

    /// What a sync saw. While running (and only when my own steps were read
    /// this time, so my total is current), notes whether I trail by a fifth
    /// of the target. Once the result is final, writes the race into the
    /// history, once: a race already there is never written again. A stored
    /// history that can't be read is left as it is (nothing written). Keeps
    /// the newest `maxEntries`. Returns true when it wrote one.
    @discardableResult
    func observe(race: Race, standings: RaceStandings, myStepsRead: Bool) -> Bool {
        let name = race.recordName
        var trailed = defaults.stringArray(forKey: Self.trailedKey) ?? []
        if myStepsRead, RaceHistory.isTrailing(race: race, standings: standings), !trailed.contains(name) {
            trailed.append(name)
            defaults.set(Array(trailed.suffix(Self.maxTrailed)), forKey: Self.trailedKey)
        }
        // The entry first: a running or provisional race never decodes the
        // stored history (up to `maxEntries`) at all.
        guard let entry = RaceHistory.entry(race: race, standings: standings, trailed: trailed.contains(name)),
              var all = stored(),
              !all.contains(where: { $0.raceRecordName == name })
        else { return false }
        all.append(entry)
        all = Array(Self.ordered(all).suffix(Self.maxEntries))
        guard let data = try? JSONEncoder().encode(all) else { return false }
        defaults.set(data, forKey: Self.key)
        // A race in the history (or just dropped from it) no longer needs its mark.
        let kept = Set(all.map(\.raceRecordName))
        trailed.removeAll { $0 == name || kept.contains($0) }
        defaults.set(Array(trailed.suffix(Self.maxTrailed)), forKey: Self.trailedKey)
        return all.contains { $0.raceRecordName == name }
    }

    /// Writes entries as they are (the Debug seed and tests).
    func replaceAll(_ entries: [RaceHistoryEntry]) {
        if let data = try? JSONEncoder().encode(entries) { defaults.set(data, forKey: Self.key) }
    }

    func removeAll() {
        defaults.removeObject(forKey: Self.key)
        defaults.removeObject(forKey: Self.trailedKey)
    }

    /// The store the badges read: `.standard`, or under the Debug seed
    /// (`-WKTRaceDemo`) the seed's own defaults, so its rewards show.
    static func forBadges(_ defaults: UserDefaults) -> RaceHistoryStore {
        #if DEBUG
        if defaults === UserDefaults.standard, let demo = RaceDemoRewards.defaultsIfRequested() {
            return RaceHistoryStore(defaults: demo)
        }
        #endif
        return RaceHistoryStore(defaults: defaults)
    }
}

/// "Delete my community data": the race history (and the trailing list
/// beside it) goes. The run clears the private labels and finish memory
/// itself. The stored standings, mutes and
/// scheduled pings are the coordinator's: the run calls its `forgetAll()`,
/// which cancels the pings before forgetting the races. Never clear its
/// memory from here, or those pings could no longer be found to cancel.
enum RacePhoneData {
    static func clear(defaults: UserDefaults) {
        RaceHistoryStore(defaults: defaults).removeAll()
    }
}
