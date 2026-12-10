import Foundation

// Races on the Apple Watch (slice R7, feat/races-watch). Every race view the
// sync coordinator builds (`RaceSyncCoordinator.onRaceView`) is turned into
// a small `WatchRaceSummary` and kept here per race; the glance
// (`WatchBridge`) asks for the one that matters most and sends it with the
// steps and pets, through the existing send policy. The summary is the
// steps the phone last synced, never live watch steps.

/// Which race the watch shows, and what of it. Pure, for the tests.
enum RaceWatchPick {
    /// My line in a race as the watch gets it. Nil when I am not racing in
    /// it (no line of mine, or I left), or when it has ended.
    static func summary(race: Race, standings: RaceStandings, now: Date) -> WatchRaceSummary? {
        guard let mine = standings.mine, !mine.hasLeft else { return nil }
        let phase: WatchRaceSummary.Phase
        switch standings.phase {
        case .ended:    return nil
        case .upcoming: phase = .upcoming
        case .running:  phase = .running
        }
        let started = phase == .running
        let tied = standings.places.filter { $0.place == mine.place }.count > 1
        return WatchRaceSummary(title: race.title, emoji: race.emoji, steps: started ? max(0, mine.entry.steps) : 0,
                                target: race.targetSteps, place: started ? mine.place : nil,
                                placeTied: started && tied, racers: standings.places.count, phase: phase,
                                start: race.startDate, deadline: race.endDate, computedAt: now)
    }

    /// The race that matters most at `now`: the running race with the
    /// nearest deadline, else the upcoming one starting soonest. Whether a
    /// race runs is judged from its dates at `now`, not the phase it was
    /// stored with (an upcoming race whose start has passed is running); one
    /// past its deadline is left out. Equal dates: the smaller record name.
    static func choose(_ candidates: [String: WatchRaceSummary], now: Date) -> WatchRaceSummary? {
        let live = candidates.filter { $0.value.deadline > now }
        let running = live.filter { $0.value.start <= now }
        if let best = running.min(by: { ($0.value.deadline, $0.key) < ($1.value.deadline, $1.key) }) {
            return best.value
        }
        return live.min(by: { ($0.value.start, $0.key) < ($1.value.start, $1.key) })?.value
    }
}

/// The latest summary per joined race, kept in the phone's defaults so a
/// background launch still has every race, not only the one it synced.
@MainActor
final class RaceWatchFeed {
    static let shared = RaceWatchFeed(defaults: .standard)
    static let key = "wkt_raceWatchFeed_v1"

    private let defaults: UserDefaults

    init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    private var stored: [String: WatchRaceSummary] {
        get {
            guard let data = defaults.data(forKey: Self.key),
                  let decoded = try? JSONDecoder().decode([String: WatchRaceSummary].self, from: data)
            else { return [:] }
            return decoded
        }
        set {
            if newValue.isEmpty {
                defaults.removeObject(forKey: Self.key)
            } else if let data = try? JSONEncoder().encode(newValue) {
                defaults.set(data, forKey: Self.key)
            }
        }
    }

    /// How long an unchanged summary keeps its `computedAt`: a sync that
    /// changed nothing is not new content (no re-send, no complication
    /// transfer) until the stored time is this old, then its time is moved
    /// on so the watch does not dim numbers the phone has just confirmed.
    static let unchangedRefreshAge: TimeInterval = 30 * 60

    /// A race view from the coordinator; nil when the race was let go
    /// (final, vanished, left). `myStepsRead` false (Health locked, nothing
    /// uploaded): my cloud entry holds old steps, so a stored summary is kept
    /// as it was, with its real `computedAt`, and one first seen then is
    /// dated by my entry's `syncedAt`; a race that ended or that I left is
    /// still removed. Returns whether anything changed.
    @discardableResult
    func record(_ raceRecordName: String, view: RaceSyncView?, myStepsRead: Bool = true, now: Date) -> Bool {
        var all = stored
        let old = all[raceRecordName]
        var summary = view.flatMap { RaceWatchPick.summary(race: $0.race, standings: $0.standings, now: now) }
        if !myStepsRead, summary != nil {
            if old != nil { return false }
            guard let syncedAt = view?.standings.mine?.entry.syncedAt else { return false }
            summary?.computedAt = min(syncedAt, now)
        }
        if let old, let new = summary, Self.sameContent(old, new),
           now.timeIntervalSince(old.computedAt) < Self.unchangedRefreshAge {
            return false
        }
        guard old != summary else { return false }
        all[raceRecordName] = summary
        stored = all
        return true
    }

    /// Equal apart from `computedAt`.
    static func sameContent(_ lhs: WatchRaceSummary, _ rhs: WatchRaceSummary) -> Bool {
        var rhs = rhs
        rhs.computedAt = lhs.computedAt
        return lhs == rhs
    }

    /// The summary for the watch: the best of the races still joined.
    func current(joined: Set<String>, now: Date) -> WatchRaceSummary? {
        let all = stored
        let kept = all.filter { joined.contains($0.key) }
        if kept.count != all.count { stored = kept }
        return RaceWatchPick.choose(kept, now: now)
    }

    /// Community data deletion and tests.
    func removeAll() {
        stored = [:]
    }
}
