import Foundation

/// Races (slice R2): where each racer's marker sits on the drawn course, pure.
/// A marker's position is its steps over the target, from 0 (the start line)
/// to 1 (the finish flag); past the target it stays at the flag. Before the
/// start everyone is on the line. Markers that would overlap move to the next
/// lane up, so every one stays visible and tappable.
enum RaceTrackLayout {
    struct Marker: Equatable, Identifiable {
        let id: String
        /// 0 at the start line, 1 at the finish flag.
        let fraction: Double
        /// 0 is the lane on the course; each lane above it is one marker higher.
        let lane: Int
    }

    struct Racer: Equatable {
        let id: String
        let steps: Int
    }

    /// Steps over target, kept between 0 and 1. A target of 0 or less (never
    /// a valid race) puts everyone on the line.
    static func fraction(steps: Int, target: Int) -> Double {
        guard target > 0 else { return 0 }
        return min(1, max(0, Double(steps) / Double(target)))
    }

    /// Positions and lanes for `racers`. `minSpacing` is the least distance,
    /// as a share of the course's length, two markers in one lane may be
    /// apart (a marker's width over the course's width). Racers further along
    /// are placed first, so the leaders stay on the course itself; every later
    /// marker takes the lowest lane where it overlaps nobody.
    static func markers(for racers: [Racer], target: Int, phase: RacePhase, minSpacing: Double) -> [Marker] {
        let placed = racers.map { racer in
            (racer.id, phase == .upcoming ? 0 : fraction(steps: racer.steps, target: target))
        }
        // Furthest first; equal positions by id, so the layout is the same every time.
        let order = placed.sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.0 < $1.0 }
        var lanes: [[Double]] = []
        var result: [String: Marker] = [:]
        for (id, position) in order {
            let lane = lanes.firstIndex { taken in
                taken.allSatisfy { abs($0 - position) >= minSpacing }
            } ?? lanes.count
            if lane == lanes.count { lanes.append([]) }
            lanes[lane].append(position)
            result[id] = Marker(id: id, fraction: position, lane: lane)
        }
        // In the order given, so a view's ForEach keeps its identity.
        return racers.compactMap { result[$0.id] }
    }

    /// How many lanes `markers` use (at least 1).
    static func laneCount(_ markers: [Marker]) -> Int {
        (markers.map(\.lane).max() ?? 0) + 1
    }
}
