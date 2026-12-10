import Foundation

// Races (slice R4): a rematch, and what this phone remembers about a
// finished race (the celebration was shown; a rematch was started). Pure
// apart from UserDefaults; nothing here is uploaded.

enum RaceRematch {
    /// The race's length in whole days, as the creator picked it: the
    /// start-to-deadline span rounded (a daylight-saving change makes a day
    /// 23 or 25 hours), kept inside the core's bounds.
    static func lengthDays(_ race: Race) -> Int {
        let days = Int((race.endDate.timeIntervalSince(race.startDate) / 86_400).rounded())
        return min(RaceRules.maxLengthDays, max(RaceRules.minLengthDays, days))
    }

    /// The preset whose target and length the race has, else Custom. A race
    /// record keeps no preset, so it is read back from its numbers.
    static func preset(for race: Race) -> RacePreset {
        let days = lengthDays(race)
        return RacePreset.allCases.first { $0.targetSteps == race.targetSteps && $0.lengthDays == days } ?? .custom
    }

    /// The new race: same preset (or the same custom target and length),
    /// same title and emoji, starting tomorrow at 8:00 local.
    static func draft(from race: Race, now: Date, calendar: Calendar) -> RaceDraft {
        RaceDraft(title: race.title, emoji: race.emoji, preset: preset(for: race),
                  startDate: RaceCreateModel.defaultStart(now: now, calendar: calendar),
                  customTargetSteps: race.targetSteps, customLengthDays: lengthDays(race))
    }
}

/// What this phone remembers about finished races, per race record name:
/// whether the finish celebration was shown, and the rematch started from
/// it. UserDefaults on this phone only.
struct RaceFinishMemory {
    /// [race record name] whose celebration has been shown.
    static let celebratedKey = "wkt_raceCelebrated_v1"
    /// [old race record name: rematch race record name].
    static let rematchKey = "wkt_raceRematches_v1"

    var defaults: UserDefaults = .standard

    func hasCelebrated(_ recordName: String) -> Bool {
        celebrated.contains(recordName)
    }

    func markCelebrated(_ recordName: String) {
        var names = celebrated
        guard !names.contains(recordName) else { return }
        names.append(recordName)
        defaults.set(names, forKey: Self.celebratedKey)
    }

    /// The rematch started from `recordName` on this phone, if any.
    func rematch(of recordName: String) -> String? {
        (defaults.dictionary(forKey: Self.rematchKey) as? [String: String])?[recordName]
    }

    func setRematch(_ newRecordName: String, of recordName: String) {
        var all = defaults.dictionary(forKey: Self.rematchKey) as? [String: String] ?? [:]
        all[recordName] = newRecordName
        defaults.set(all, forKey: Self.rematchKey)
    }

    /// Forgets the rematch started from `recordName` (it was deleted or
    /// cancelled), so Rematch is offered again.
    func clearRematch(of recordName: String) {
        var all = defaults.dictionary(forKey: Self.rematchKey) as? [String: String] ?? [:]
        guard all.removeValue(forKey: recordName) != nil else { return }
        defaults.set(all, forKey: Self.rematchKey)
    }

    private var celebrated: [String] {
        defaults.stringArray(forKey: Self.celebratedKey) ?? []
    }
}

enum RaceCelebration {
    /// Whether the finish moment plays now: there is a result the viewer
    /// raced in and still races in (not left on another phone), and this
    /// phone hasn't shown it for this race before. Crossing the line while
    /// others race plays it at once (it names no place); an ended race only
    /// once the viewer's place can't change, so a provisional "You won!"
    /// never plays and then turns into 2nd when a late phone syncs.
    static func isDue(_ result: RaceResult?, recordName: String, memory: RaceFinishMemory) -> Bool {
        guard let result, let mine = result.mine, !mine.hasLeft, result.kind != .nobodyJoined else { return false }
        guard result.kind == .stillRacing || result.myPlaceSettled else { return false }
        return !memory.hasCelebrated(recordName)
    }
}
