#if DEBUG
import CloudKit
import Foundation
import UserNotifications

// Races (slice R2): `-WKTRaceDemo`, a Debug-only seed in the style of
// `-WKTDemo`. The race screens run on an in-memory store holding a running
// race with five racers, an upcoming one, a finished one still waiting for a
// sync, and one this phone hasn't joined. A fake step source gives "my" steps,
// so the screens can be seen on a Simulator with no Health data, no second
// iCloud account and no CloudKit record types. Nothing touches iCloud.
// `-WKTRaceDemoJoin` also opens the unjoined race as a link would, and
// `-WKTRaceDemoOpen <name>` any seeded race (demo-running, demo-upcoming,
// demo-finished, demo-join), so screenshots need no tapping through.

enum RaceDemo {
    static let argument = "-WKTRaceDemo"
    static let joinArgument = "-WKTRaceDemoJoin"
    static let openArgument = "-WKTRaceDemoOpen"
    static let me = "_demo_me"
    static let myName = "SwiftHeron27"
    static let joinRaceName = "demo-join"
    private static let suite = "wkt.raceDemo"

    static func isRequested(by arguments: [String]) -> Bool {
        arguments.contains(argument) || arguments.contains(joinArgument) || arguments.contains(openArgument)
    }

    /// The link the join seed opens, or nil.
    static func launchLink(arguments: [String]) -> URL? {
        if arguments.contains(joinArgument) { return RaceLink.url(for: joinRaceName) }
        guard let index = arguments.firstIndex(of: openArgument), index + 1 < arguments.count else { return nil }
        return RaceLink.url(for: arguments[index + 1])
    }

    private final class NoSuspensions: CommunitySuspensionStore {
        func suspensions() async throws -> [Suspension] { [] }
    }

    /// Delivers nothing: the seed's syncs go through the real coordinator,
    /// but its pings must not reach the Simulator's notification centre.
    private final class SilentNotificationCenter: NotificationCentering {
        func authorizationStatus() async -> UNAuthorizationStatus { .denied }
        func requestAuthorization(options: UNAuthorizationOptions) async throws -> Bool { false }
        func add(_ request: UNNotificationRequest) async throws {}
        func removePending(withIdentifiers ids: [String]) {}
        func removeDelivered(withIdentifiers ids: [String]) {}
        func pendingIdentifiers() async -> [String] { [] }
        func setCategories(_ categories: Set<UNNotificationCategory>) {}
    }

    /// Steps per race start: my total in each seeded race.
    private struct FixedSteps: RaceStepSource {
        let byStart: [Date: Int]
        func stepBuckets(from start: Date, to end: Date) async throws -> [StepBucket] {
            guard let count = byStart[start], count > 0 else { return [] }
            return [StepBucket(start: start, end: start.addingTimeInterval(60), count: Double(count))]
        }
    }

    @MainActor
    static func environmentIfRequested(arguments: [String] = ProcessInfo.processInfo.arguments,
                                       now: Date = Date()) -> RaceEnvironment? {
        guard isRequested(by: arguments) else { return nil }
        let defaults = UserDefaults(suiteName: suite) ?? .standard
        defaults.removePersistentDomain(forName: suite)
        defaults.set(CommunityTerms.version, forKey: CommunityTerms.acceptedVersionKey)
        let moderation = CommunityModerationStore(defaults: defaults, myAccount: { me },
                                                  notifications: NotificationCenter(), onAccountChange: {})
        let suspensions = SuspensionService(store: NoSuspensions(), moderation: moderation,
                                            refreshAccount: {}, termsDefaults: defaults)
        let store = InMemoryRaceRecordStore(account: me)
        let service = RaceService(store: store, suspensions: suspensions, moderation: moderation,
                                  claimName: { myName }, defaults: defaults)
        let labels = RaceLabelStore(defaults: defaults)
        labels.setLabel("Sam from work", for: "_demo_b")
        let steps = RaceDemoFinish.Steps(base: FixedSteps(byStart: seed(store: store, defaults: defaults, now: now)),
                                         spreads: RaceDemoFinish.spreads(now: now))
        let coordinator = RaceSyncCoordinator(
            service: service, steps: steps,
            notifications: NotificationService(center: SilentNotificationCenter(), defaults: defaults),
            defaults: defaults, labels: labels)
        coordinator.pokes = .demo(isMine: service.isMine,
                                  isMyAccount: { moderation.isMine(CommunityAuthor(name: "", account: $0)) },
                                  ensureCanPost: { try await suspensions.ensureCanPost() }, defaults: defaults,
                                  me: me, now: now)
        return RaceEnvironment(
            service: service,
            steps: steps,
            labels: labels,
            coordinator: coordinator,
            isMyRace: { moderation.isMine($0.author) },
            myName: { myName },
            markDeleted: { moderation.markDeleted($0) },
            requestDeletion: { _, _ in .sent },
            askHealthAccess: {})
    }

    /// Puts the races in `store`, joins this phone to three of them, and
    /// returns my step total per race start.
    private static func seed(store: InMemoryRaceRecordStore, defaults: UserDefaults, now: Date) -> [Date: Int] {
        let hour: TimeInterval = 3_600, day: TimeInterval = 86_400
        var joined: [String: String] = [:]
        var mySteps: [Date: Int] = [:]

        func race(_ name: String, title: String, emoji: String, target: Int, start: Date, days: Double,
                  creator: String, author: String) {
            let record = Race.newRecord(title: title, emoji: emoji, targetSteps: target, startDate: start,
                                        endDate: start.addingTimeInterval(days * day), authorName: author)
            let named = CKRecord(recordType: Race.recordType, recordID: CKRecord.ID(recordName: name))
            for key in record.allKeys() { named[key] = record[key] }
            store.insert(named, creator: creator)
        }
        func entry(_ race: String, _ id: String, name: String, emoji: String, steps: Int, syncedAgo: TimeInterval,
                   creator: String, finishedAt: Date? = nil, leftAgo: TimeInterval? = nil) {
            let record = CKRecord(recordType: RaceEntry.recordType, recordID: CKRecord.ID(recordName: "\(race)-\(id)"))
            record["raceRecordName"] = race
            record["displayName"] = name
            record["emoji"] = emoji
            record["steps"] = steps
            record["syncedAt"] = now.addingTimeInterval(-syncedAgo)
            record["finishedAt"] = finishedAt
            record["leftAt"] = leftAgo.map { now.addingTimeInterval(-$0) }
            store.insert(record, creator: creator)
            if creator == me { joined[race] = record.recordID.recordName }
        }

        // Running: 2 days in, 5 left.
        let runningStart = now.addingTimeInterval(-2 * day)
        race("demo-running", title: "Office step-off", emoji: "🏁", target: 50_000, start: runningStart, days: 7,
             creator: me, author: myName)
        entry("demo-running", "me", name: myName, emoji: "🦊", steps: 0, syncedAgo: 3 * hour, creator: me)
        entry("demo-running", "a", name: "BraveOtter42", emoji: "🐢", steps: 22_640, syncedAgo: 2 * hour, creator: "_demo_a")
        entry("demo-running", "b", name: "CalmFinch8", emoji: "🐝", steps: 21_900, syncedAgo: 25 * 60, creator: "_demo_b")
        entry("demo-running", "c", name: "MightyElk15", emoji: "🦖", steps: 12_350, syncedAgo: 9 * hour, creator: "_demo_c")
        entry("demo-running", "d", name: "QuietLynx3", emoji: "🐧", steps: 4_100, syncedAgo: 26 * hour, creator: "_demo_d",
              leftAgo: 26 * hour)
        mySteps[runningStart] = 21_400

        // Upcoming: tomorrow at 8.
        let calendar = Calendar.current
        let upcomingStart = RaceCreateModel.defaultStart(now: now, calendar: calendar)
        race("demo-upcoming", title: "Weekend race", emoji: "☀️", target: 20_000, start: upcomingStart, days: 3,
             creator: "_demo_a", author: "BraveOtter42")
        entry("demo-upcoming", "a", name: "BraveOtter42", emoji: "🐢", steps: 0, syncedAgo: 5 * hour, creator: "_demo_a")
        entry("demo-upcoming", "me", name: myName, emoji: "🦊", steps: 0, syncedAgo: 4 * hour, creator: me)

        // Finished yesterday, one racer still to sync.
        let finishedStart = now.addingTimeInterval(-2 * day - 2 * hour)
        race("demo-finished", title: "Day dash", emoji: "⚡️", target: 10_000, start: finishedStart, days: 1,
             creator: "_demo_c", author: "MightyElk15")
        entry("demo-finished", "c", name: "MightyElk15", emoji: "🦖", steps: 10_000, syncedAgo: 20 * hour,
              creator: "_demo_c", finishedAt: finishedStart.addingTimeInterval(14 * hour))
        entry("demo-finished", "me", name: myName, emoji: "🦊", steps: 0, syncedAgo: 22 * hour, creator: me)
        entry("demo-finished", "d", name: "QuietLynx3", emoji: "🐧", steps: 6_200, syncedAgo: 40 * hour, creator: "_demo_d")
        mySteps[finishedStart] = 8_730

        // Not joined: what a link opens.
        let joinStart = now.addingTimeInterval(5 * hour)
        race(joinRaceName, title: "Lunchtime league", emoji: "🎯", target: 50_000, start: joinStart, days: 7,
             creator: "_demo_b", author: "CalmFinch8")
        entry(joinRaceName, "b", name: "CalmFinch8", emoji: "🐝", steps: 0, syncedAgo: hour, creator: "_demo_b")
        entry(joinRaceName, "a", name: "BraveOtter42", emoji: "🐢", steps: 0, syncedAgo: 2 * hour, creator: "_demo_a")

        RaceDemoFinish.seed(store: store, me: me, myName: myName, joined: &joined, now: now)
        defaults.set(joined, forKey: RaceService.joinedKey)
        return mySteps
    }
}
#endif
