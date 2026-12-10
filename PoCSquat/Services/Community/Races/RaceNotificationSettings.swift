import Foundation

// Races (slice R3): the switches that decide whether a race may ping, and
// what the phone remembers between syncs. Both live on this phone only.

/// The "Race updates" switch (Settings, with the other notification
/// switches; on by default) and the per-race mutes (the track screen).
/// Muted or off, sync still runs; there are no pings and scheduled ones are
/// removed (`RaceSyncCoordinator`).
final class RaceNotificationSettings {
    /// Also `NotificationKind.race`'s `preferenceKey`, so
    /// `NotificationService.schedule` refuses race pings while it is off.
    static let raceUpdatesKey = "notif_raceUpdates"
    /// Record names of the muted races.
    static let mutedKey = "wkt_raceMutedRaces_v1"

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var raceUpdatesOn: Bool { defaults.object(forKey: Self.raceUpdatesKey) as? Bool ?? true }

    var mutedRaceNames: Set<String> { Set(defaults.stringArray(forKey: Self.mutedKey) ?? []) }

    func isMuted(raceRecordName: String) -> Bool { mutedRaceNames.contains(raceRecordName) }

    func setMuted(_ muted: Bool, raceRecordName: String) {
        var names = mutedRaceNames
        if muted { names.insert(raceRecordName) } else { names.remove(raceRecordName) }
        defaults.set(names.sorted(), forKey: Self.mutedKey)
    }

    func clearMutes() {
        defaults.removeObject(forKey: Self.mutedKey)
    }

    func pingSettings(raceRecordName: String) -> RacePingSettings {
        RacePingSettings(raceUpdatesOn: raceUpdatesOn, raceMuted: isMuted(raceRecordName: raceRecordName))
    }
}

/// What a ping needs to name a race without fetching it again.
struct RaceSyncInfo: Codable, Equatable {
    var title: String
    var emoji: String
    var targetSteps: Int
    var startDate: Date
    var endDate: Date

    init(title: String, emoji: String, targetSteps: Int, startDate: Date, endDate: Date) {
        self.title = title
        self.emoji = emoji
        self.targetSteps = targetSteps
        self.startDate = startDate
        self.endDate = endDate
    }

    init(_ race: Race) {
        self.init(title: race.title, emoji: race.emoji, targetSteps: race.targetSteps,
                  startDate: race.startDate, endDate: race.endDate)
    }
}

/// One race as this phone remembers it between syncs.
struct RaceSyncRecord: Codable, Equatable {
    var info: RaceSyncInfo
    /// The standings seen at the last successful sync; nil before the first.
    var snapshot: RaceSnapshot?
    /// When the last "passed" ping for this race was sent.
    var lastPassedPing: Date?
    /// When a sync of this race was last tried, successful or not: races
    /// tried longest ago go first when a wake can't do them all.
    var lastAttempt: Date?
}

/// The standings memory, per race, in the phone's defaults. Record names,
/// race titles and places only; nothing here is uploaded.
final class RaceSyncMemory {
    static let recordsKey = "wkt_raceSyncMemory_v1"
    /// Races this phone is done with (final, vanished): never synced or
    /// pinged again, so "result final" pings once. Pruned to joined races.
    static let doneKey = "wkt_raceSyncDone_v1"

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var records: [String: RaceSyncRecord] {
        get {
            guard let data = defaults.data(forKey: Self.recordsKey),
                  let decoded = try? JSONDecoder().decode([String: RaceSyncRecord].self, from: data)
            else { return [:] }
            return decoded
        }
        set {
            if let data = try? JSONEncoder().encode(newValue) { defaults.set(data, forKey: Self.recordsKey) }
        }
    }

    var done: Set<String> {
        get { Set(defaults.stringArray(forKey: Self.doneKey) ?? []) }
        set { defaults.set(newValue.sorted(), forKey: Self.doneKey) }
    }

    func record(_ raceRecordName: String) -> RaceSyncRecord? { records[raceRecordName] }

    func update(_ raceRecordName: String, info: RaceSyncInfo, _ change: (inout RaceSyncRecord) -> Void) {
        var all = records
        var record = all[raceRecordName] ?? RaceSyncRecord(info: info)
        record.info = info
        change(&record)
        all[raceRecordName] = record
        records = all
    }

    func forget(_ raceRecordName: String) {
        var all = records
        all[raceRecordName] = nil
        records = all
    }

    func removeAll() {
        defaults.removeObject(forKey: Self.recordsKey)
        defaults.removeObject(forKey: Self.doneKey)
    }
}
