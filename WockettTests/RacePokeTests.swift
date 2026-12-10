import Testing
import CloudKit
import Foundation
import UserNotifications
@testable import PoCSquat

/// Races R6: pokes. The read rules (`RacePokeRules.accepted`), the send
/// rules on both sides, the ping wording, receiving through the
/// coordinator's one sync path (pings, quiet, mutes, final races), and
/// deleting a racer's pokes when they leave.
@MainActor
struct RacePokeTests {

    private let now = Date(timeIntervalSince1970: 2_000_000_000)
    private let hour: TimeInterval = 3_600

    // MARK: Fixtures

    private struct Offline: Error {}

    /// A race started `startedAgo` before `now`, `days` long.
    private func makeRace(_ name: String = "raceA", startedAgo: TimeInterval = 12 * 3_600, days: Double = 3) throws
        -> Race {
        let record = CKRecord(recordType: Race.recordType, recordID: CKRecord.ID(recordName: name))
        let start = now.addingTimeInterval(-startedAgo)
        record["title"] = "Office race"
        record["emoji"] = "🏁"
        record["targetSteps"] = 20_000
        record["startDate"] = start
        record["endDate"] = start.addingTimeInterval(days * 86_400)
        record["authorName"] = "CalmHeron31"
        return try #require(Race(record: record, creator: CKRecord.ID(recordName: "_them")))
    }

    private func entry(_ account: String, in race: Race, steps: Int = 1_000, hidden: Bool = false,
                       leftAt: Date? = nil) -> RaceEntry {
        RaceEntry(id: CKRecord.ID(recordName: "entry-\(account)"), raceRecordName: race.recordName,
                  displayName: "Gen\(account)", emoji: "🐕", steps: steps, finishedAt: nil, syncedAt: now,
                  account: account, leftAt: leftAt, isHidden: hidden)
    }

    private func poke(_ name: String, from account: String?, to: String = "entry-_me", kind: RacePokeKind = .wave,
                      at: Date?, race: String = "raceA") -> RacePoke {
        RacePoke(recordName: name, raceRecordName: race, toEntryRecordName: to, kind: kind, senderAccount: account,
                 createdAt: at)
    }

    private func pokeRecord(_ name: String, to: String = "entry-_me", kind: String = "wave",
                            race: String = "raceA") -> CKRecord {
        let record = CKRecord(recordType: RacePoke.recordType, recordID: CKRecord.ID(recordName: name))
        record["raceRecordName"] = race
        record["toEntryRecordName"] = to
        record["kind"] = kind
        return record
    }

    private let isMine: (RaceEntry) -> Bool = { $0.account == "_me" }

    // MARK: Reading

    @Test("A poke of a kind this version doesn't know, or with a field missing, is not read")
    func unknownKindIgnored() {
        let known = RaceStoredRecord(record: pokeRecord("p1", kind: "fire"), creator: CKRecord.ID(recordName: "_a"),
                                     createdAt: now)
        #expect(RacePoke(stored: known)?.kind == .fire)
        #expect(RacePoke(stored: known)?.senderAccount == "_a")
        let unknown = RaceStoredRecord(record: pokeRecord("p2", kind: "hug"), creator: nil, createdAt: now)
        #expect(RacePoke(stored: unknown) == nil)
        let noTarget = pokeRecord("p3")
        noTarget["toEntryRecordName"] = nil
        #expect(RacePoke(stored: RaceStoredRecord(record: noTarget, creator: nil, createdAt: now)) == nil)
    }

    @Test("Only pokes from another racer in the race, to my entry, inside the race, from someone shown, are kept")
    func ignoreRules() throws {
        let race = try makeRace()
        let entries = [entry("_me", in: race), entry("_a", in: race), entry("_b", in: race),
                       entry("_hidden", in: race, hidden: true),
                       entry("_left", in: race, leftAt: now.addingTimeInterval(-hour))]
        let at = now.addingTimeInterval(-hour)
        let pokes = [
            poke("ok", from: "_a", at: at),
            poke("outsider", from: "_stranger", at: at),
            poke("self", from: "_me", at: at),
            poke("notMine", from: "_a", to: "entry-_b", at: at),
            poke("beforeStart", from: "_a", at: race.startDate.addingTimeInterval(-1)),
            poke("atEnd", from: "_a", at: race.endDate),
            poke("noDate", from: "_a", at: nil),
            poke("noSender", from: nil, at: at),
            poke("hidden", from: "_hidden", at: at),
            poke("left", from: "_left", at: at),
            poke("otherRace", from: "_a", at: at, race: "raceB")
        ]
        let kept = RacePokeRules.accepted(pokes, race: race, entries: entries, isMine: isMine)
        #expect(kept.map(\.poke.recordName) == ["ok"])
        #expect(kept.first?.sender.account == "_a")
    }

    @Test("The receiver keeps at most 3 a race day per sender per receiver, by the server's date")
    func receiverCapsPerDay() throws {
        let race = try makeRace(startedAgo: 30 * 3_600)
        let entries = [entry("_me", in: race), entry("_a", in: race), entry("_b", in: race)]
        // Race day 0 is the first 24 h from the start; day 1 the next.
        let day0 = race.startDate.addingTimeInterval(hour)
        let day1 = race.startDate.addingTimeInterval(25 * hour)
        var pokes = (0..<5).map { poke("a0-\($0)", from: "_a", at: day0.addingTimeInterval(Double($0) * 60)) }
        pokes += (0..<2).map { poke("a1-\($0)", from: "_a", at: day1.addingTimeInterval(Double($0) * 60)) }
        pokes += (0..<3).map { poke("b0-\($0)", from: "_b", at: day0.addingTimeInterval(Double($0) * 60)) }
        let kept = RacePokeRules.accepted(pokes.shuffled(), race: race, entries: entries, isMine: isMine)
            .map(\.poke.recordName)
        #expect(Set(kept) == ["a0-0", "a0-1", "a0-2", "a1-0", "a1-1", "b0-0", "b0-1", "b0-2"],
                "the first 3 of day 0 from _a, both of day 1, all 3 from _b")
    }

    // MARK: Sending

    @Test("Sending is refused outside the race, to yourself, when not racing, to a racer who left, and at the limit")
    func sendRefusals() throws {
        let running = try makeRace()
        let entries = [entry("_me", in: running), entry("_a", in: running),
                       entry("_left", in: running, leftAt: now.addingTimeInterval(-hour))]
        func refusal(_ race: Race, _ target: RaceEntry, entries: [RaceEntry], sent: Int = 0, at: Date? = nil)
            -> RacePokeRefusal? {
            RacePokeRules.refusal(race: race, target: target, entries: entries, isMine: isMine, sentToday: sent,
                                  now: at ?? now)
        }
        let a = entries[1]
        #expect(refusal(running, a, entries: entries) == nil)
        #expect(refusal(running, a, entries: entries, at: running.startDate.addingTimeInterval(-1)) == .notRunning)
        #expect(refusal(running, a, entries: entries, at: running.endDate) == .notRunning)
        #expect(refusal(running, entries[0], entries: entries) == .yourself)
        #expect(refusal(running, a, entries: Array(entries.dropFirst())) == .notRacing)
        #expect(refusal(running, entries[2], entries: entries) == .notInRace)
        #expect(refusal(running, a, entries: entries, sent: 2) == nil)
        #expect(refusal(running, a, entries: entries, sent: 3) == .limitReached)
    }

    private func pokeService(store: InMemoryRacePokeStore, defaults: UserDefaults,
                             canPost: @escaping () async throws -> Void = {}) -> RacePokeService {
        RacePokeService(store: store, isMine: isMine, ensureCanPost: canPost,
                        defaults: defaults)
    }

    private func freshDefaults() -> UserDefaults {
        let name = "RacePokeTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name) ?? .standard
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test("The sender's phone stops at 3 a day to one racer, and a reinstall still counts the cloud's")
    func senderLimitBothWays() async throws {
        let race = try makeRace()
        let entries = [entry("_me", in: race), entry("_a", in: race), entry("_b", in: race)]
        let store = InMemoryRacePokeStore(account: "_me")
        store.clock = { self.now }
        let service = pokeService(store: store, defaults: freshDefaults())
        for kind in [RacePokeKind.wave, .fire, .turtle] {
            try await service.send(kind, to: entries[1], race: race, entries: entries, now: now)
        }
        await #expect(throws: RacePokeRefusal.limitReached) {
            try await service.send(.wave, to: entries[1], race: race, entries: entries, now: now)
        }
        #expect(store.recordNames.count == 3)
        // Another racer has their own 3.
        try await service.send(.wave, to: entries[2], race: race, entries: entries, now: now)

        // A reinstall: the phone remembers nothing, the cloud still has 3 to _a.
        let reinstalled = pokeService(store: store, defaults: freshDefaults())
        #expect(reinstalled.sentToday(race: race, to: "entry-_a", now: now) == 0)
        await #expect(throws: RacePokeRefusal.limitReached) {
            try await reinstalled.send(.wave, to: entries[1], race: race, entries: entries, now: now)
        }
        // The next race day is a new day.
        try await reinstalled.send(.wave, to: entries[1], race: race, entries: entries,
                                   now: now.addingTimeInterval(24 * hour))
        #expect(store.recordNames.count == 5)
    }

    @Test("A suspended account sends nothing")
    func suspendedCannotSend() async throws {
        let race = try makeRace()
        let entries = [entry("_me", in: race), entry("_a", in: race)]
        let store = InMemoryRacePokeStore(account: "_me")
        let service = pokeService(store: store, defaults: freshDefaults()) {
            throw CommunityAccessError.suspended(until: nil)
        }
        await #expect(throws: (any Error).self) {
            try await service.send(.fire, to: entries[1], race: race, entries: entries, now: now)
        }
        #expect(store.recordNames.isEmpty)
    }

    @Test("A sent poke carries only the race, the receiver's entry and a kind code")
    func recordShape() {
        let record = RacePoke.newRecord(raceRecordName: "raceA", toEntryRecordName: "entry-_a", kind: .turtle)
        #expect(record.recordType == "RacePoke")
        #expect(Set(record.allKeys()) == ["raceRecordName", "toEntryRecordName", "kind"])
        #expect(record["kind"] as? String == "turtle")
    }

    // MARK: Wording

    @Test("One ping per sync: a single poke says who and what; several collapse")
    func collapseWording() throws {
        let race = try makeRace()
        let info = RaceSyncInfo(race)
        let a = entry("_a", in: race), b = entry("_b", in: race)
        func received(_ name: String, _ sender: RaceEntry, _ kind: RacePokeKind = .wave) -> RacePokeReceived {
            RacePokeReceived(poke: poke(name, from: sender.account, kind: kind, at: now), sender: sender)
        }
        let name: (RaceEntry) -> String = { $0.displayName }
        let one = RacePokeCopy.ping([received("1", a, .fire)], info: info, name: name)
        #expect(one.title == "🏁 Office race")
        #expect(one.body == "Gen_a poked you: 🔥 You're on fire")
        let sameRacer = RacePokeCopy.ping([received("1", a), received("2", a)], info: info, name: name)
        #expect(sameRacer.body == "2 pokes from Gen_a. Open Wockett to see them.")
        let several = RacePokeCopy.ping([received("1", a), received("2", b), received("3", a)], info: info, name: name)
        #expect(several.body == "3 pokes from 2 racers. Open Wockett to see them.")
        for message in [one, sameRacer, several] {
            #expect(!message.body.lowercased().contains("just now"))
        }
    }

    // MARK: Receiving through the coordinator

    private final class FakeRaceService: RaceServicing {
        var races: [String: Race] = [:]
        var entries: [String: [RaceEntry]] = [:]
        var joined: Set<String> = []
        /// The next fetches fail (offline).
        var failing = false

        func createRace(_ draft: RaceDraft, racerEmoji: String, calendar: Calendar, now: Date)
            async throws -> (race: Race, entry: RaceEntry) { throw Offline() }
        func fetchRace(recordName: String) async throws -> Race? {
            if failing { throw Offline() }
            return races[recordName]
        }
        func fetchEntries(for race: Race, now: Date) async throws -> [RaceEntry] { entries[race.recordName] ?? [] }
        func join(_ race: Race, emoji: String, now: Date) async throws -> RaceEntry { throw Offline() }
        func updateMyEntry(in race: Race, steps: Int, finishedAt: Date?, syncedAt: Date, now: Date)
            async throws -> RaceEntry? {
            entries[race.recordName]?.first { $0.account == "_me" }
        }
        func leave(_ race: Race, now: Date) async throws { joined.remove(race.recordName) }
        func deleteRace(_ race: Race, now: Date) async throws { throw Offline() }
        func forgetJoin(raceRecordName: String) { joined.remove(raceRecordName) }
        var joinedRaceNames: Set<String> { joined }
        func restoreJoins() async throws {}
        func isMine(_ entry: RaceEntry) -> Bool { entry.account == "_me" }
    }

    private struct NoSteps: RaceStepSource {
        func stepBuckets(from start: Date, to end: Date) async throws -> [StepBucket] { [] }
    }

    /// Counts reads, so "never fetched" can be seen.
    private final class CountingPokeStore: RacePokeStore {
        let inner = InMemoryRacePokeStore(account: "_me")
        var reads = 0
        /// Called during a receiver's read, before it returns.
        var onReceiveRead: (() -> Void)?
        func save(_ record: CKRecord) async throws -> RaceStoredRecord { try await inner.save(record) }
        func pokes(raceRecordName: String) async throws -> [RaceStoredRecord] {
            reads += 1
            return try await inner.pokes(raceRecordName: raceRecordName)
        }
        func pokes(raceRecordName: String, to entryRecordNames: [String]) async throws -> [RaceStoredRecord] {
            reads += 1
            onReceiveRead?()
            return try await inner.pokes(raceRecordName: raceRecordName, to: entryRecordNames)
        }
        func myPokes(raceRecordName: String) async throws -> [RaceStoredRecord] {
            reads += 1
            return try await inner.myPokes(raceRecordName: raceRecordName)
        }
        func delete(recordName: String) async throws { try await inner.delete(recordName: recordName) }
    }

    private struct Harness {
        let coordinator: RaceSyncCoordinator
        let service: FakeRaceService
        let store: CountingPokeStore
        let pokes: RacePokeService
        let center: FakeNotificationCenter
        let defaults: UserDefaults
        let race: Race

        var pokePings: [UNNotificationRequest] {
            center.added.filter { $0.identifier == NotificationKind.race(.poke, race.recordName).identifier }
        }

        func insert(_ name: String, from account: String, kind: String = "wave", at: Date, to: String = "entry-_me") {
            let record = CKRecord(recordType: RacePoke.recordType, recordID: CKRecord.ID(recordName: name))
            record["raceRecordName"] = race.recordName
            record["toEntryRecordName"] = to
            record["kind"] = kind
            store.inner.insert(record, creator: account, createdAt: at)
        }
    }

    private func harness(labels: [String: String] = [:], race: Race? = nil) throws -> Harness {
        let defaults = freshDefaults()
        let center = FakeNotificationCenter(status: .provisional)
        let notifications = NotificationService(center: center, defaults: defaults)
        let service = FakeRaceService()
        let race = try race ?? makeRace()
        service.races[race.recordName] = race
        service.joined.insert(race.recordName)
        service.entries[race.recordName] = [entry("_me", in: race), entry("_a", in: race), entry("_b", in: race),
                                            entry("_hidden", in: race, hidden: true)]
        let coordinator = RaceSyncCoordinator(service: service, steps: NoSteps(), notifications: notifications,
                                              defaults: defaults, labelFor: { labels[$0] }, clock: { self.now })
        let store = CountingPokeStore()
        let pokes = RacePokeService(store: store, isMine: service.isMine,
                                    ensureCanPost: {}, defaults: defaults)
        coordinator.pokes = pokes
        return Harness(coordinator: coordinator, service: service, store: store, pokes: pokes, center: center,
                       defaults: defaults, race: race)
    }

    @Test("With no poke state (reinstall, data deletion) the first sync pings nothing; later pokes ping once, collapsed, and show on the track")
    func receivePingsNewPokesOnce() async throws {
        let h = try harness(labels: ["_a": "Sam from work"])
        h.insert("old", from: "_a", at: now.addingTimeInterval(-5 * hour))
        _ = await h.coordinator.syncRace(named: "raceA", now: now)
        #expect(h.pokePings.isEmpty, "first read: what is there is handled, not pinged")
        #expect(h.pokes.recent(raceRecordName: "raceA").map(\.recordName) == ["old"])

        h.insert("new", from: "_a", kind: "turtle", at: now.addingTimeInterval(-hour))
        _ = await h.coordinator.syncRace(named: "raceA", now: now)
        #expect(h.pokePings.count == 1)
        #expect(h.pokePings.last?.content.body == "Sam from work poked you: 🐢 Too slow!", "the private label")
        #expect(h.pokePings.last?.content.userInfo[RaceNotifications.raceRecordNameKey] as? String == "raceA")

        _ = await h.coordinator.syncRace(named: "raceA", now: now)
        #expect(h.pokePings.count == 1, "a handled poke never pings again")

        h.insert("n1", from: "_a", at: now.addingTimeInterval(-30 * 60))
        h.insert("n2", from: "_b", at: now.addingTimeInterval(-20 * 60))
        h.insert("n3", from: "_hidden", at: now.addingTimeInterval(-10 * 60))
        _ = await h.coordinator.syncRace(named: "raceA", now: now)
        #expect(h.pokePings.count == 2)
        #expect(h.pokePings.last?.content.body == "2 pokes from 2 racers. Open Wockett to see them.",
                "the hidden racer's poke is not counted")
        #expect(h.pokes.recent(raceRecordName: "raceA").map(\.recordName) == ["n2", "n1", "new"])
        let marks = h.pokes.marks(raceRecordName: "raceA", entries: h.service.entries["raceA"] ?? [], now: now)
        #expect(marks == ["entry-_a": "👋", "entry-_b": "👋"])
    }

    @Test("Looking at the race, muting its pokes, muting the race or turning Race updates off: shown, never pinged")
    func mutePaths() async throws {
        let paths: [(String, (Harness) async -> Void)] = [
            ("looking", { $0.coordinator.beginLooking(raceRecordName: "raceA") }),
            ("pokes muted", { $0.pokes.setMuted(true, raceRecordName: "raceA") }),
            ("race muted", { await $0.coordinator.setMuted(true, raceRecordName: "raceA", now: self.now) }),
            ("race updates off", { $0.defaults.set(false, forKey: RaceNotificationSettings.raceUpdatesKey) })
        ]
        for (label, silence) in paths {
            let h = try harness()
            _ = await h.coordinator.syncRace(named: "raceA", now: now)
            await silence(h)
            h.insert("p-\(label)", from: "_a", at: now.addingTimeInterval(-hour))
            _ = await h.coordinator.syncRace(named: "raceA", now: now)
            #expect(h.pokePings.isEmpty, "\(label): no ping")
            #expect(h.pokes.recent(raceRecordName: "raceA").map(\.recordName) == ["p-\(label)"],
                    "\(label): still on the track")
        }
    }

    @Test("A final race's pokes are never fetched, and the phone forgets them")
    func finalRaceNotFetched() async throws {
        // Ended long ago with every racer synced after the end: final.
        let race = try makeRace(startedAgo: 10 * 86_400, days: 1)
        let h = try harness(race: race)
        h.pokes.setMuted(true, raceRecordName: race.recordName)
        _ = await h.coordinator.syncRace(named: race.recordName, now: now)
        #expect(h.store.reads == 0)
        #expect(!h.pokes.isMuted(raceRecordName: race.recordName))
    }

    @Test("Nothing is fetched before the start, nor for a race this account has left")
    func notFetchedWhenNotRacing() async throws {
        let h = try harness()
        let upcoming = try makeRace("raceU", startedAgo: -hour)
        func view(_ race: Race, _ entries: [RaceEntry]) -> RaceSyncView {
            RaceSyncView(race: race, entries: entries,
                         standings: RaceStandings.compute(race: race, entries: entries, now: now,
                                                          isMine: h.service.isMine))
        }
        let notifications = NotificationService(center: h.center, defaults: h.defaults)
        await h.pokes.receive(view(upcoming, [entry("_me", in: upcoming), entry("_a", in: upcoming)]), quiet: false,
                              racePingsAllowed: true, labelFor: { _ in nil }, notifications: notifications,
                              stillCurrent: { true }, now: now)
        #expect(h.store.reads == 0, "before the start")
        let left = [entry("_me", in: h.race, leftAt: now.addingTimeInterval(-hour)), entry("_a", in: h.race)]
        await h.pokes.receive(view(h.race, left), quiet: false, racePingsAllowed: true, labelFor: { _ in nil },
                              notifications: notifications, stillCurrent: { true }, now: now)
        #expect(h.store.reads == 0, "left")
    }

    @Test("Joined before the start: a poke made before my first sync after the start pings at that sync")
    func joinedBeforeStartPingsFirstPoke() async throws {
        // Joined on this phone (`didJoin`) before the start.
        let race = try makeRace(startedAgo: -hour)
        let joined = try harness(race: race)
        await joined.coordinator.didJoin(race, now: now)
        joined.insert("early", from: "_a", at: now.addingTimeInterval(2 * hour))
        _ = await joined.coordinator.syncRace(named: "raceA", now: now.addingTimeInterval(3 * hour))
        #expect(joined.pokePings.count == 1, "joined: the first read after the start pings")
        _ = await joined.coordinator.syncRace(named: "raceA", now: now.addingTimeInterval(4 * hour))
        #expect(joined.pokePings.count == 1, "and never again")

        // Joined elsewhere (or before this version): a sync before the start
        // makes the state, as joining does.
        let synced = try harness(race: race)
        _ = await synced.coordinator.syncRace(named: "raceA", now: now)
        #expect(synced.store.reads == 0, "nothing read before the start")
        synced.insert("early", from: "_a", at: now.addingTimeInterval(2 * hour))
        _ = await synced.coordinator.syncRace(named: "raceA", now: now.addingTimeInterval(3 * hour))
        #expect(synced.pokePings.count == 1, "synced before the start: the first read after it pings")
    }

    @Test("Reinstalled, rejoining a running race through the link (already joined), the refresh fails: the next background sync still pings none of the old pokes")
    func reinstallRejoinRunningRaceStaysQuiet() async throws {
        let h = try harness()
        h.insert("old1", from: "_a", at: now.addingTimeInterval(-5 * hour))
        h.insert("old2", from: "_b", at: now.addingTimeInterval(-2 * hour))
        // The join reports "already joined" for a running race: the model
        // calls `didJoin` as for a new join.
        await h.coordinator.didJoin(h.race, now: now)
        #expect(h.pokes.states["raceA"] == nil, "no checked state for a race already running")
        // The refresh right after fails.
        h.service.failing = true
        _ = await h.coordinator.syncRace(named: "raceA", now: now)
        #expect(h.store.reads == 0)
        // Later, a background sync.
        h.service.failing = false
        _ = await h.coordinator.syncRace(named: "raceA", now: now.addingTimeInterval(hour))
        #expect(h.store.reads == 1)
        #expect(h.pokePings.isEmpty, "the first read on this phone is quiet")
        #expect(h.pokes.recent(raceRecordName: "raceA").map(\.recordName) == ["old2", "old1"])
    }

    @Test("A poke that shows up late, made before one already handled, pings once; one far older does not")
    func outOfOrderVisibility() async throws {
        let h = try harness()
        _ = await h.coordinator.syncRace(named: "raceA", now: now)
        h.insert("later", from: "_a", at: now.addingTimeInterval(-10 * 60))
        _ = await h.coordinator.syncRace(named: "raceA", now: now)
        #expect(h.pokePings.count == 1)
        // Made 2 minutes before "later", visible only now.
        h.insert("earlier", from: "_b", kind: "fire", at: now.addingTimeInterval(-12 * 60))
        _ = await h.coordinator.syncRace(named: "raceA", now: now)
        #expect(h.pokePings.count == 2, "the late one pings")
        #expect(h.pokePings.last?.content.body == "Gen_b poked you: 🔥 You're on fire", "only the late one")
        _ = await h.coordinator.syncRace(named: "raceA", now: now)
        #expect(h.pokePings.count == 2, "no double ping")
        // Older than the late window before the newest handled poke: not new.
        h.insert("stale", from: "_b", at: now.addingTimeInterval(-40 * 60))
        _ = await h.coordinator.syncRace(named: "raceA", now: now)
        #expect(h.pokePings.count == 2)
    }

    @Test("Two pokes made at the same instant, one visible later: each pings once")
    func sameTimestamp() async throws {
        let h = try harness()
        _ = await h.coordinator.syncRace(named: "raceA", now: now)
        let instant = now.addingTimeInterval(-15 * 60)
        h.insert("t1", from: "_a", at: instant)
        _ = await h.coordinator.syncRace(named: "raceA", now: now)
        #expect(h.pokePings.count == 1)
        h.insert("t2", from: "_b", kind: "turtle", at: instant)
        _ = await h.coordinator.syncRace(named: "raceA", now: now)
        #expect(h.pokePings.count == 2, "the tie is not lost")
        #expect(h.pokePings.last?.content.body == "Gen_b poked you: 🐢 Too slow!")
        _ = await h.coordinator.syncRace(named: "raceA", now: now)
        #expect(h.pokePings.count == 2, "nor pinged twice")
        #expect(Set(h.pokes.states["raceA"]?.handled ?? []) == ["t1", "t2"])
    }

    @Test("Pokes to other racers can't push mine out of the newest-200 read")
    func receiverFilteredRead() async throws {
        let h = try harness()
        _ = await h.coordinator.syncRace(named: "raceA", now: now)
        h.insert("mine", from: "_a", at: now.addingTimeInterval(-2 * hour))
        for index in 0..<(RacePokeRules.maxRead + 20) {
            h.insert("junk-\(index)", from: "_b", at: now.addingTimeInterval(-Double(index)), to: "entry-_a")
        }
        _ = await h.coordinator.syncRace(named: "raceA", now: now)
        #expect(h.pokePings.count == 1)
        #expect(h.pokes.recent(raceRecordName: "raceA").map(\.recordName) == ["mine"])
    }

    @Test("220 newer pokes from other accounts can't hide my sent pokes from the daily count or the leave cleanup")
    func junkCannotHideMine() async throws {
        let h = try harness()
        let entries = h.service.entries["raceA"] ?? []
        // Three sent to _a today, before a reinstall: only the cloud knows them.
        for index in 0..<RacePokeRules.maxPerDay {
            h.insert("mine-\(index)", from: "_me", at: now.addingTimeInterval(-2 * hour + Double(index)),
                     to: "entry-_a")
        }
        for index in 0..<(RacePokeRules.maxRead + 20) {
            h.insert("junk-\(index)", from: index.isMultiple(of: 2) ? "_a" : "_b",
                     at: now.addingTimeInterval(-Double(index)), to: index.isMultiple(of: 2) ? "entry-_b" : "entry-_a")
        }
        #expect(h.pokes.sentToday(race: h.race, to: "entry-_a", now: now) == 0, "the phone remembers nothing")
        await #expect(throws: RacePokeRefusal.limitReached) {
            try await h.pokes.send(.wave, to: entries[1], race: h.race, entries: entries, now: now)
        }

        h.coordinator.didLeave(raceRecordName: "raceA")
        await h.pokes.cleanup?.value
        let left = h.store.inner.recordNames
        #expect(left.filter { $0.hasPrefix("mine-") }.isEmpty, "all of mine deleted")
        #expect(left.count == RacePokeRules.maxRead + 20, "nobody else's")
    }

    @Test("A race everyone has finished offers no Poke and refuses one, before its end date too")
    func noPokesOnceEveryoneFinished() throws {
        let race = try makeRace()
        func racer(_ account: String, finished: Bool) -> RaceEntry {
            RaceEntry(id: CKRecord.ID(recordName: "entry-\(account)"), raceRecordName: race.recordName,
                      displayName: "Gen\(account)", emoji: "🐕", steps: finished ? 20_000 : 5_000,
                      finishedAt: finished ? now.addingTimeInterval(-hour) : nil, syncedAt: now, account: account,
                      leftAt: nil, isHidden: false)
        }
        let racing = [racer("_me", finished: true), racer("_a", finished: false)]
        #expect(RacePokeRules.offersPoke(race: race, target: racing[1], entries: racing, isMine: isMine, now: now))
        let done = [racer("_me", finished: true), racer("_a", finished: true)]
        #expect(now < race.endDate)
        #expect(RaceStandings.compute(race: race, entries: done, now: now, isMine: isMine).isFinal)
        #expect(!RacePokeRules.offersPoke(race: race, target: done[1], entries: done, isMine: isMine, now: now))
        #expect(RacePokeRules.refusal(race: race, target: done[1], entries: done, isMine: isMine, sentToday: 0,
                                      now: now) == .notRunning)
    }

    @Test("A race that vanishes, or that I'm no longer in, takes its poke state and \"Mute pokes\" with it")
    func finishForgetsPokes() async throws {
        let vanished = try harness()
        _ = await vanished.coordinator.syncRace(named: "raceA", now: now)
        vanished.pokes.setMuted(true, raceRecordName: "raceA")
        #expect(vanished.pokes.states["raceA"] != nil)
        vanished.service.races["raceA"] = nil
        let gone = await vanished.coordinator.syncRace(named: "raceA", now: now)
        guard case .vanished = gone else {
            Issue.record("expected vanished, got \(gone)")
            return
        }
        #expect(vanished.pokes.states["raceA"] == nil)
        #expect(!vanished.pokes.isMuted(raceRecordName: "raceA"))

        let notRacing = try harness()
        _ = await notRacing.coordinator.syncRace(named: "raceA", now: now)
        notRacing.pokes.setMuted(true, raceRecordName: "raceA")
        notRacing.service.entries["raceA"]?.removeAll { $0.account == "_me" }
        let out = await notRacing.coordinator.syncRace(named: "raceA", now: now)
        guard case .notRacing = out else {
            Issue.record("expected notRacing, got \(out)")
            return
        }
        #expect(notRacing.pokes.states["raceA"] == nil)
        #expect(!notRacing.pokes.isMuted(raceRecordName: "raceA"))
    }

    @Test("A sync cancelled while reading pokes pings nothing and leaves the handled state as it was")
    func cancelledDuringPokeRead() async throws {
        let h = try harness()
        _ = await h.coordinator.syncRace(named: "raceA", now: now)
        let before = h.pokes.states["raceA"]
        h.insert("p", from: "_a", at: now.addingTimeInterval(-hour))
        var sync: Task<RaceSyncResult, Never>?
        h.store.onReceiveRead = { sync?.cancel() }
        sync = Task { await h.coordinator.syncRace(named: "raceA", now: self.now) }
        _ = await sync?.value
        #expect(h.store.reads == 2, "the cancelled sync did read")
        #expect(h.pokePings.isEmpty)
        #expect(h.pokes.states["raceA"] == before)

        h.store.onReceiveRead = nil
        _ = await h.coordinator.syncRace(named: "raceA", now: now)
        #expect(h.pokePings.count == 1, "the next sync pings it")
    }

    @Test("A sync cancelled before the pokes step never reads them")
    func cancelledBeforePokes() async throws {
        let h = try harness()
        _ = await h.coordinator.syncRace(named: "raceA", now: now)
        let before = h.pokes.states["raceA"]
        h.insert("p", from: "_a", at: now.addingTimeInterval(-hour))
        var sync: Task<RaceSyncResult, Never>?
        // The watch hook runs just before `record`: cancel there.
        h.coordinator.onRaceView = { _, view, _, _ in if view != nil { sync?.cancel() } }
        sync = Task { await h.coordinator.syncRace(named: "raceA", now: self.now) }
        _ = await sync?.value
        #expect(h.store.reads == 1, "only the first sync read pokes")
        #expect(h.pokePings.isEmpty)
        #expect(h.pokes.states["raceA"] == before)
    }

    // MARK: Cleanup

    @Test("Leaving a race deletes my sent pokes in it and nobody else's")
    func leaveDeletesMine() async throws {
        let h = try harness()
        h.store.inner.clock = { self.now }
        let entries = h.service.entries["raceA"] ?? []
        try await h.pokes.send(.fire, to: entries[1], race: h.race, entries: entries, now: now)
        // One sent before a reinstall: only the cloud knows it is mine.
        let earlier = CKRecord(recordType: RacePoke.recordType, recordID: CKRecord.ID(recordName: "mine-earlier"))
        earlier["raceRecordName"] = "raceA"
        earlier["toEntryRecordName"] = "entry-_b"
        earlier["kind"] = "wave"
        h.store.inner.insert(earlier, creator: "_me", createdAt: now.addingTimeInterval(-hour))
        h.insert("theirs", from: "_a", at: now.addingTimeInterval(-hour))
        #expect(h.store.inner.recordNames.count == 3)

        h.coordinator.didLeave(raceRecordName: "raceA")
        await h.pokes.cleanup?.value
        #expect(h.store.inner.recordNames == ["theirs"])
        #expect(h.pokes.states["raceA"] == nil)
    }

    @Test("Delete my community data finds the pokes this phone sent, and forgets every race's pokes")
    func dataDeletionForgets() async throws {
        let h = try harness()
        h.store.inner.clock = { self.now }
        let entries = h.service.entries["raceA"] ?? []
        try await h.pokes.send(.wave, to: entries[1], race: h.race, entries: entries, now: now)
        h.pokes.setMuted(true, raceRecordName: "raceA")
        let sent = RacePokeService.rememberedSentNames(in: h.defaults)
        #expect(sent.count == 1)
        #expect(CommunityDataDeletion.remembered(.racePokes, me: "_me", defaults: h.defaults).map(\.recordName) == sent)
        h.pokes.forgetAll()
        #expect(h.pokes.states.isEmpty)
        #expect(!h.pokes.isMuted(raceRecordName: "raceA"))
        #expect(RacePokeService.rememberedSentNames(in: h.defaults).isEmpty)
    }
}
