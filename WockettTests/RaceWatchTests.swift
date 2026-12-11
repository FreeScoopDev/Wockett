import Testing
import CloudKit
import Foundation
import UserNotifications
@testable import PoCSquat

/// Races on the Apple Watch (R7, feat/races-watch): which race the watch
/// shows and what of it (`RaceWatchPick`), the glance payload with and
/// without a race between old and new builds, what the Race complication
/// and row show (`WatchRaceDisplay`), the per-race store (`RaceWatchFeed`)
/// and the coordinator's hook that feeds it.

private enum RW {
    static let now = Date(timeIntervalSince1970: 2_000_000_000)
    static let hour: TimeInterval = 3_600
    static let day: TimeInterval = 86_400

    static func summary(_ title: String = "Office race", start: TimeInterval = -day, deadline: TimeInterval = 2 * day,
                        steps: Int = 12_000, target: Int = 50_000, place: Int? = 2, tied: Bool = false,
                        phase: WatchRaceSummary.Phase = .running, computedAt: TimeInterval = 0) -> WatchRaceSummary {
        WatchRaceSummary(title: title, emoji: "🏁", steps: steps, target: target, place: place, placeTied: tied,
                         racers: 4, phase: phase, start: now.addingTimeInterval(start),
                         deadline: now.addingTimeInterval(deadline), computedAt: now.addingTimeInterval(computedAt))
    }

    static func race(_ name: String = "raceA", startIn: TimeInterval = -12 * hour, days: Double = 3,
                     target: Int = 20_000) throws -> Race {
        let record = CKRecord(recordType: Race.recordType, recordID: CKRecord.ID(recordName: name))
        let start = now.addingTimeInterval(startIn)
        record["title"] = "Office race"
        record["emoji"] = "🏁"
        record["targetSteps"] = target
        record["startDate"] = start
        record["endDate"] = start.addingTimeInterval(days * day)
        record["authorName"] = "CalmHeron31"
        return try #require(Race(record: record, creator: CKRecord.ID(recordName: "_them")))
    }

    static func entry(_ account: String, in race: Race, steps: Int, leftAt: Date? = nil) -> RaceEntry {
        RaceEntry(id: CKRecord.ID(recordName: "entry-\(account)"), raceRecordName: race.recordName,
                  displayName: "Gen\(account)", emoji: "🐕", steps: steps, finishedAt: nil, syncedAt: now,
                  account: account, leftAt: leftAt)
    }

    static func standings(_ race: Race, _ entries: [RaceEntry], at time: Date = now) -> RaceStandings {
        RaceStandings.compute(race: race, entries: entries, now: time, isMine: { $0.account == "_me" })
    }

    static func defaults() -> UserDefaults {
        let name = "RaceWatchTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name) ?? .standard
        defaults.removePersistentDomain(forName: name)
        return defaults
    }
}

// MARK: - Which race

@MainActor
struct RaceWatchPickTests {
    @Test("The running race with the nearest deadline wins over a later one and over any upcoming one")
    func runningNearestDeadline() {
        let candidates = [
            "late": RW.summary("Late", deadline: 3 * RW.day),
            "soon": RW.summary("Soon", deadline: 5 * RW.hour),
            "next": RW.summary("Next", start: RW.hour, deadline: 2 * RW.hour, place: nil, phase: .upcoming)
        ]
        #expect(RaceWatchPick.choose(candidates, now: RW.now)?.title == "Soon")
    }

    @Test("With no running race, the upcoming race starting soonest")
    func upcomingSoonest() {
        let candidates = [
            "b": RW.summary("Later", start: 2 * RW.day, deadline: 9 * RW.day, place: nil, phase: .upcoming),
            "a": RW.summary("Sooner", start: 3 * RW.hour, deadline: 10 * RW.day, place: nil, phase: .upcoming)
        ]
        #expect(RaceWatchPick.choose(candidates, now: RW.now)?.title == "Sooner")
    }

    @Test("A race past its deadline is never chosen; nothing left is nil")
    func endedLeftOut() {
        let ended = ["old": RW.summary("Old", start: -3 * RW.day, deadline: -RW.hour)]
        #expect(RaceWatchPick.choose(ended, now: RW.now) == nil)
        #expect(RaceWatchPick.choose([:], now: RW.now) == nil)
    }

    @Test("A race stored as upcoming whose start has passed counts as running")
    func startedSinceStored() {
        let candidates = [
            "started": RW.summary("Started", start: -RW.hour, deadline: 4 * RW.day, place: nil, phase: .upcoming),
            "running": RW.summary("Running", deadline: 5 * RW.day)
        ]
        #expect(RaceWatchPick.choose(candidates, now: RW.now)?.title == "Started")
    }

    @Test("Equal deadlines: the smaller record name, every time")
    func tieOnDeadline() {
        let candidates = ["zeta": RW.summary("Z"), "alpha": RW.summary("A")]
        #expect(RaceWatchPick.choose(candidates, now: RW.now)?.title == "A")
    }

    @Test("A running race's summary: my steps, target, place, racers, dates and when")
    func summaryOfRunningRace() throws {
        let race = try RW.race()
        let entries = [RW.entry("_me", in: race, steps: 7_000), RW.entry("b", in: race, steps: 9_000),
                       RW.entry("c", in: race, steps: 1_000)]
        let summary = try #require(RaceWatchPick.summary(race: race, standings: RW.standings(race, entries), now: RW.now))
        #expect(summary == WatchRaceSummary(title: "Office race", emoji: "🏁", steps: 7_000, target: 20_000,
                                            place: 2, placeTied: false, racers: 3, phase: .running,
                                            start: race.startDate, deadline: race.endDate, computedAt: RW.now))
    }

    @Test("An exact tie for my place is flagged; a tie elsewhere is not")
    func summaryTie() throws {
        let race = try RW.race()
        let tied = [RW.entry("_me", in: race, steps: 5_000), RW.entry("b", in: race, steps: 5_000),
                    RW.entry("c", in: race, steps: 9_000)]
        let mine = try #require(RaceWatchPick.summary(race: race, standings: RW.standings(race, tied), now: RW.now))
        #expect(mine.place == 2 && mine.placeTied)
        let others = [RW.entry("_me", in: race, steps: 9_000), RW.entry("b", in: race, steps: 5_000),
                      RW.entry("c", in: race, steps: 5_000)]
        let first = try #require(RaceWatchPick.summary(race: race, standings: RW.standings(race, others), now: RW.now))
        #expect(first.place == 1 && !first.placeTied)
    }

    @Test("Upcoming: no place and no steps; ended, left or not mine: no summary")
    func summaryOtherPhases() throws {
        let upcoming = try RW.race("up", startIn: 6 * RW.hour)
        let upEntries = [RW.entry("_me", in: upcoming, steps: 0), RW.entry("b", in: upcoming, steps: 0)]
        let soon = try #require(RaceWatchPick.summary(race: upcoming, standings: RW.standings(upcoming, upEntries),
                                                      now: RW.now))
        #expect(soon.phase == .upcoming && soon.place == nil && !soon.placeTied && soon.steps == 0)

        let running = try RW.race()
        let entries = [RW.entry("_me", in: running, steps: 4_000), RW.entry("b", in: running, steps: 1_000)]
        let afterDeadline = running.endDate.addingTimeInterval(RW.hour)
        #expect(RaceWatchPick.summary(race: running, standings: RW.standings(running, entries, at: afterDeadline),
                                      now: afterDeadline) == nil)
        let left = [RW.entry("_me", in: running, steps: 4_000, leftAt: RW.now.addingTimeInterval(-RW.hour)),
                    RW.entry("b", in: running, steps: 1_000)]
        #expect(RaceWatchPick.summary(race: running, standings: RW.standings(running, left), now: RW.now) == nil)
        let notMine = [RW.entry("a", in: running, steps: 4_000), RW.entry("b", in: running, steps: 1_000)]
        #expect(RaceWatchPick.summary(race: running, standings: RW.standings(running, notMine), now: RW.now) == nil)
    }
}

// MARK: - Payload compatibility

struct RaceWatchPayloadTests {
    /// What a phone from before races sends (1.21's fields exactly).
    private static let oldFormat = #"""
    {"steps":6240,"goal":10000,"day":"2033-05-18","stepsUntil":800000000,"petsUntil":800000000,
     "madeAt":798000000,"pets":[{"id":"00000000-0000-0000-0000-00000000D0C0","name":"Sample dog",
     "emoji":"🐕","steps":4100,"goal":8000}]}
    """#

    /// The same with a race, as a phone with races sends it.
    private static let newFormat = #"""
    {"steps":6240,"goal":10000,"day":"2033-05-18","stepsUntil":800000000,"petsUntil":800000000,
     "madeAt":798000000,"pets":[],"race":{"title":"Office race","emoji":"🏁","steps":12000,"target":50000,
     "place":2,"placeTied":true,"racers":4,"phase":"running","start":797000000,"deadline":799000000,
     "computedAt":798000000}}
    """#

    /// What the watch from before races decodes into: the old snapshot's fields.
    private struct OldSnapshot: Decodable, Equatable {
        var steps: Int?
        var goal: Int
        var day: String
        var stepsUntil: Date
        var petsUntil: Date
        var madeAt: Date
        var pets: [WatchGlancePet]
    }

    @Test("A new watch reads an old phone's payload, with no race")
    func newReadsOld() throws {
        let snapshot = try JSONDecoder().decode(WatchGlanceSnapshot.self, from: Data(Self.oldFormat.utf8))
        #expect(snapshot.steps == 6_240 && snapshot.pets.count == 1)
        #expect(snapshot.race == nil)
        #expect(WatchGlanceWire.decode(from: [WatchGlanceWire.key: Data(Self.oldFormat.utf8)]) == snapshot)
    }

    @Test("A new payload decodes with its race")
    func newReadsNew() throws {
        let snapshot = try JSONDecoder().decode(WatchGlanceSnapshot.self, from: Data(Self.newFormat.utf8))
        let race = try #require(snapshot.race)
        #expect(race.title == "Office race" && race.place == 2 && race.placeTied && race.racers == 4)
        #expect(race.phase == .running && race.computedAt == Date(timeIntervalSinceReferenceDate: 798_000_000))
    }

    @Test("An old watch reads a new phone's payload, race and all, as before")
    func oldReadsNew() throws {
        let old = try JSONDecoder().decode(OldSnapshot.self, from: Data(Self.newFormat.utf8))
        #expect(old.steps == 6_240 && old.goal == 10_000 && old.day == "2033-05-18")
        // And what this build encodes, not only the literal.
        var snapshot = try JSONDecoder().decode(WatchGlanceSnapshot.self, from: Data(Self.oldFormat.utf8))
        snapshot.race = RW.summary()
        let data = try #require(WatchGlanceWire.payload(snapshot)[WatchGlanceWire.key] as? Data)
        let decoded = try JSONDecoder().decode(OldSnapshot.self, from: data)
        #expect(decoded.pets == snapshot.pets && decoded.madeAt == snapshot.madeAt)
        #expect(WatchGlanceWire.decode(from: [WatchGlanceWire.key: data]) == snapshot)
    }

    @Test("A race this build cannot read is dropped; the steps and pets still arrive")
    func unreadableRaceDropped() throws {
        let future = Self.newFormat.replacingOccurrences(of: #""phase":"running""#, with: #""phase":"paused""#)
        #expect(future != Self.newFormat)
        let snapshot = try JSONDecoder().decode(WatchGlanceSnapshot.self, from: Data(future.utf8))
        #expect(snapshot.race == nil && snapshot.steps == 6_240)
    }

    @Test("A changed race is new content for the send policy")
    func raceChangeIsContent() throws {
        let base = try JSONDecoder().decode(WatchGlanceSnapshot.self, from: Data(Self.oldFormat.utf8))
        var withRace = base
        withRace.race = RW.summary()
        #expect(!withRace.sameContent(as: base))
        var moved = withRace
        moved.race?.place = 1
        #expect(!moved.sameContent(as: withRace))
    }
}

// MARK: - What the watch shows

struct WatchRaceDisplayTests {
    @Test("Stale only once the numbers are more than 3 hours old")
    func staleRule() {
        #expect(!WatchRaceDisplay.isStale(RW.summary(computedAt: -3 * RW.hour), now: RW.now))
        #expect(WatchRaceDisplay.isStale(RW.summary(computedAt: -3 * RW.hour - 1), now: RW.now))
        #expect(!WatchRaceDisplay.isStale(RW.summary(), now: RW.now))
        let glance = WatchRaceDisplay.glance(.raceTestSnapshot(RW.summary(computedAt: -4 * RW.hour)), now: RW.now)
        #expect(glance?.stale == true)
    }

    @Test("The ring clamps at 0 and 1, and is 0 with no target")
    func ringClamps() {
        #expect(WatchRaceDisplay.fraction(steps: 25_000, target: 50_000) == 0.5)
        #expect(WatchRaceDisplay.fraction(steps: 80_000, target: 50_000) == 1)
        #expect(WatchRaceDisplay.fraction(steps: -10, target: 50_000) == 0)
        #expect(WatchRaceDisplay.fraction(steps: 100, target: 0) == 0)
    }

    @Test("Place wording: ordinals, ties and no place")
    func placeWording() {
        #expect(WatchRaceDisplay.place(1, tied: false) == "1st")
        #expect(WatchRaceDisplay.place(2, tied: false) == "2nd")
        #expect(WatchRaceDisplay.place(3, tied: true) == "=3rd")
        #expect(WatchRaceDisplay.place(11, tied: false) == "11th")
        #expect(WatchRaceDisplay.place(nil, tied: true) == nil)
        #expect(WatchRaceDisplay.placeLine(RW.summary(place: 2)) == "2nd of 4")
        #expect(WatchRaceDisplay.placeLine(RW.summary(place: 1, tied: true)) == "Tied 1st of 4")
        #expect(WatchRaceDisplay.placeLine(RW.summary(place: nil)) == nil)
    }

    @Test("Moments and time left follow the dates")
    func timeLine() {
        let race = RW.summary(start: RW.hour, deadline: 2 * RW.day + 5 * RW.hour, place: nil, phase: .upcoming)
        #expect(WatchRaceDisplay.moment(race, now: RW.now) == .upcoming)
        #expect(WatchRaceDisplay.timeLine(race, now: RW.now) == "Starts in 1h")
        let later = RW.now.addingTimeInterval(2 * RW.hour)
        #expect(WatchRaceDisplay.moment(race, now: later) == .running)
        #expect(WatchRaceDisplay.timeLine(race, now: later) == "2d 3h left")
        #expect(WatchRaceDisplay.timeLine(race, now: race.deadline.addingTimeInterval(-40 * 60)) == "40m left")
        #expect(WatchRaceDisplay.timeLine(race, now: race.deadline) == "Ended")
        #expect(WatchRaceDisplay.moment(race, now: race.deadline) == .ended)
    }

    @Test("The numbers are labelled with their age, never as live")
    func ageWording() {
        #expect(WatchRaceDisplay.ageLine(RW.summary(computedAt: -20), now: RW.now) == "As of now")
        #expect(WatchRaceDisplay.ageLine(RW.summary(computedAt: -4 * RW.hour), now: RW.now) == "As of 4h ago")
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        let locale = Locale(identifier: "en_US")
        let today = WatchRaceDisplay.asOfLine(RW.summary(computedAt: -RW.hour), now: RW.now, calendar: utc,
                                              locale: locale)
        #expect(today.hasPrefix("As of ") && today.contains(":") && !today.contains("Tue"))
        let earlier = WatchRaceDisplay.asOfLine(RW.summary(computedAt: -RW.day), now: RW.now, calendar: utc,
                                                locale: locale)
        #expect(earlier.hasPrefix("As of Tue"))
    }

    @Test("Complication centres: the age when stale, the place when fresh, no \"0\" before the start")
    func complicationCentres() throws {
        let fresh = try #require(WatchRaceDisplay.glance(.raceTestSnapshot(RW.summary(place: 2)), now: RW.now))
        #expect(WatchRaceDisplay.circularCentre(fresh, now: RW.now) == "2nd")
        #expect(WatchRaceDisplay.rectangularHeadline(fresh, now: RW.now) == "2nd")
        let old = try #require(WatchRaceDisplay.glance(.raceTestSnapshot(RW.summary(computedAt: -4 * RW.hour)),
                                                       now: RW.now))
        #expect(WatchRaceDisplay.circularCentre(old, now: RW.now) == "4h")
        let soon = try #require(WatchRaceDisplay.glance(
            .raceTestSnapshot(RW.summary(start: 3 * RW.hour, steps: 0, place: nil, phase: .upcoming)), now: RW.now))
        #expect(WatchRaceDisplay.circularCentre(soon, now: RW.now) == nil)
        #expect(WatchRaceDisplay.rectangularHeadline(soon, now: RW.now) == "Starts in 3h")
    }

    @Test("No race: the placeholder, and one timeline entry")
    func noRace() {
        #expect(WatchRaceDisplay.glance(.raceTestSnapshot(nil), now: RW.now) == nil)
        #expect(WatchRaceDisplay.glance(nil, now: RW.now) == nil)
        #expect(WatchRaceDisplay.entryDates(.raceTestSnapshot(nil), now: RW.now) == [RW.now])
    }

    @Test("The timeline steps every 15 minutes and adds the start, the deadline and going stale")
    func timeline() {
        let race = RW.summary(start: 30 * 60 + 7, deadline: 4 * RW.hour + 11, place: nil, phase: .upcoming,
                              computedAt: -2 * RW.hour)
        let dates = WatchRaceDisplay.entryDates(.raceTestSnapshot(race), now: RW.now)
        #expect(dates.first == RW.now)
        #expect(dates.contains(race.start) && dates.contains(race.deadline))
        #expect(dates.contains(race.computedAt.addingTimeInterval(WatchRaceDisplay.staleAfter + 1)))
        #expect(dates.contains(RW.now.addingTimeInterval(15 * 60)))
        #expect(dates.allSatisfy { $0 <= race.deadline.addingTimeInterval(1) })
        #expect(dates == dates.sorted())
    }
}

private extension WatchGlanceSnapshot {
    static func raceTestSnapshot(_ race: WatchRaceSummary?) -> WatchGlanceSnapshot {
        .make(steps: 100, goal: 10_000, pets: [], dayStart: RW.now, now: RW.now, race: race)
    }
}

// MARK: - The phone's store and the coordinator's hook

@MainActor
struct RaceWatchFeedTests {
    @Test("The feed keeps one summary per race, drops let-go and no-longer-joined races, and picks the best")
    func feed() throws {
        let feed = RaceWatchFeed(defaults: RW.defaults())
        let race = try RW.race("a")
        let entries = [RW.entry("_me", in: race, steps: 3_000), RW.entry("b", in: race, steps: 1_000)]
        let view = RaceSyncView(race: race, entries: entries, standings: RW.standings(race, entries))
        #expect(feed.record("a", view: view, now: RW.now))
        #expect(!feed.record("a", view: view, now: RW.now))
        #expect(feed.current(joined: ["a"], now: RW.now)?.steps == 3_000)
        #expect(feed.current(joined: [], now: RW.now) == nil)
        // Pruned for good, not only hidden.
        #expect(feed.current(joined: ["a"], now: RW.now) == nil)
        #expect(feed.record("a", view: view, now: RW.now))
        #expect(feed.record("a", view: nil, now: RW.now))
        #expect(feed.current(joined: ["a"], now: RW.now) == nil)
    }

    @Test("A sync that changed nothing is not new content until the stored time is 30 minutes old")
    func unchangedSync() throws {
        let feed = RaceWatchFeed(defaults: RW.defaults())
        let race = try RW.race("a")
        let entries = [RW.entry("_me", in: race, steps: 3_000), RW.entry("b", in: race, steps: 1_000)]
        let view = RaceSyncView(race: race, entries: entries, standings: RW.standings(race, entries))
        #expect(feed.record("a", view: view, now: RW.now))
        let soon = RW.now.addingTimeInterval(10 * 60)
        #expect(!feed.record("a", view: view, now: soon))
        #expect(feed.current(joined: ["a"], now: soon)?.computedAt == RW.now)
        let later = RW.now.addingTimeInterval(RaceWatchFeed.unchangedRefreshAge)
        #expect(feed.record("a", view: view, now: later))
        #expect(feed.current(joined: ["a"], now: later)?.computedAt == later)
        let moved = [RW.entry("_me", in: race, steps: 3_500), RW.entry("b", in: race, steps: 1_000)]
        let movedView = RaceSyncView(race: race, entries: moved, standings: RW.standings(race, moved))
        #expect(feed.record("a", view: movedView, now: later.addingTimeInterval(60)))
    }

    @Test("Each race sync tells the hook its view, and leaving tells it the race is gone")
    func coordinatorHook() async throws {
        let race = try RW.race("hooked")
        let service = HookRaceService(race: race, others: [RW.entry("b", in: race, steps: 9_000)])
        let defaults = RW.defaults()
        let center = FakeNotificationCenter(status: .provisional)
        let coordinator = RaceSyncCoordinator(service: service, steps: HookSteps(race: race),
                                              notifications: NotificationService(center: center, defaults: defaults),
                                              defaults: defaults, clock: { RW.now })
        let feed = RaceWatchFeed(defaults: defaults)
        var calls: [(String, Bool)] = []
        coordinator.onRaceView = { name, view, myStepsRead, now in
            calls.append((name, view != nil))
            feed.record(name, view: view, myStepsRead: myStepsRead, now: now)
        }
        _ = await coordinator.syncRace(named: "hooked")
        #expect(calls.map(\.0) == ["hooked"] && calls.map(\.1) == [true])
        let summary = try #require(feed.current(joined: service.joinedRaceNames, now: RW.now))
        #expect(summary.steps == 4_000 && summary.place == 2 && summary.racers == 2)

        coordinator.didLeave(raceRecordName: "hooked")
        #expect(calls.last.map { $0.0 == "hooked" && !$0.1 } == true)
        #expect(feed.current(joined: service.joinedRaceNames, now: RW.now) == nil)
    }

    private static func hooked(_ race: Race, steps: HookSteps, defaults: UserDefaults)
        -> (RaceSyncCoordinator, RaceWatchFeed, HookRaceService) {
        let service = HookRaceService(race: race, others: [RW.entry("b", in: race, steps: 9_000)])
        let center = FakeNotificationCenter(status: .provisional)
        let coordinator = RaceSyncCoordinator(service: service, steps: steps,
                                              notifications: NotificationService(center: center, defaults: defaults),
                                              defaults: defaults, clock: { RW.now })
        let feed = RaceWatchFeed(defaults: defaults)
        coordinator.onRaceView = { name, view, myStepsRead, now in
            feed.record(name, view: view, myStepsRead: myStepsRead, now: now)
        }
        return (coordinator, feed, service)
    }

    @Test("Health unreadable: the summary and its time stay as they were; a race that ended is still cleared")
    func stepsUnreadable() async throws {
        let race = try RW.race("hooked")
        let steps = HookSteps(race: race)
        let (coordinator, feed, service) = Self.hooked(race, steps: steps, defaults: RW.defaults())
        _ = await coordinator.syncRace(named: "hooked")
        let before = try #require(feed.current(joined: service.joinedRaceNames, now: RW.now))
        #expect(before.steps == 4_000 && before.computedAt == RW.now)

        // Locked: Health throws, and the field moved past my stale cloud entry.
        steps.unreadable = true
        service.entries = [RW.entry("_me", in: race, steps: 4_000), RW.entry("b", in: race, steps: 3_000),
                           RW.entry("c", in: race, steps: 8_000)]
        let later = RW.now.addingTimeInterval(2 * RW.hour)
        let result = await coordinator.syncRace(named: "hooked", now: later)
        guard case .stepsUnreadable = result else {
            Issue.record("expected stepsUnreadable, got \(result)")
            return
        }
        #expect(feed.current(joined: service.joinedRaceNames, now: later) == before)

        // The race ended during a locked sync: gone from the watch all the same.
        let ended = race.endDate.addingTimeInterval(RW.hour)
        _ = await coordinator.syncRace(named: "hooked", now: ended)
        #expect(feed.current(joined: service.joinedRaceNames, now: RW.now) == nil)
    }

    @Test("Health unreadable on the first sync: the summary is dated by my entry's last upload, not now")
    func firstSyncUnreadable() async throws {
        let race = try RW.race("hooked")
        let steps = HookSteps(race: race)
        steps.unreadable = true
        let (coordinator, feed, service) = Self.hooked(race, steps: steps, defaults: RW.defaults())
        service.entries.append(RW.entry("_me", in: race, steps: 2_000))
        let later = RW.now.addingTimeInterval(5 * RW.hour)
        _ = await coordinator.syncRace(named: "hooked", now: later)
        let summary = try #require(feed.current(joined: service.joinedRaceNames, now: later))
        #expect(summary.steps == 2_000 && summary.computedAt == RW.now)
    }

    @Test("Deleting community data clears every race from the feed through the forget-all hook")
    func forgetAllClearsFeed() async throws {
        let race = try RW.race("hooked")
        let defaults = RW.defaults()
        let (coordinator, feed, service) = Self.hooked(race, steps: HookSteps(race: race), defaults: defaults)
        _ = await coordinator.syncRace(named: "hooked")
        #expect(feed.current(joined: service.joinedRaceNames, now: RW.now) != nil)
        var forgot = 0
        coordinator.onForgetAll = {
            forgot += 1
            feed.removeAll()
        }
        coordinator.forgetAll()
        #expect(forgot == 1)
        #expect(feed.current(joined: service.joinedRaceNames, now: RW.now) == nil)
        #expect(defaults.data(forKey: RaceWatchFeed.key) == nil)
    }

    @Test("A looked-at (quiet) sync still tells the watch hook its view")
    func quietSyncTellsWatch() async throws {
        let race = try RW.race("hooked")
        let (coordinator, feed, service) = Self.hooked(race, steps: HookSteps(race: race), defaults: RW.defaults())
        var views = 0
        coordinator.onRaceView = { name, view, myStepsRead, now in
            if view != nil { views += 1 }
            feed.record(name, view: view, myStepsRead: myStepsRead, now: now)
        }
        coordinator.beginLooking(raceRecordName: "hooked")
        #expect(coordinator.isLookedAt(raceRecordName: "hooked"))
        _ = await coordinator.syncRace(named: "hooked")
        #expect(views == 1)
        #expect(feed.current(joined: service.joinedRaceNames, now: RW.now)?.steps == 4_000)
    }

    @Test("A sync cancelled during the Health read tells the watch hook nothing")
    func cancelledSyncTellsNothing() async throws {
        let race = try RW.race("hooked")
        let steps = HookSteps(race: race)
        let (coordinator, feed, service) = Self.hooked(race, steps: steps, defaults: RW.defaults())
        var calls = 0
        coordinator.onRaceView = { name, view, myStepsRead, now in
            calls += 1
            feed.record(name, view: view, myStepsRead: myStepsRead, now: now)
        }
        var sync: Task<RaceSyncResult, Never>?
        steps.onRead = { sync?.cancel() }
        sync = Task { await coordinator.syncRace(named: "hooked") }
        let result = await sync?.value
        guard case .failed? = result else {
            Issue.record("expected a failed (cancelled) sync, got \(String(describing: result))")
            return
        }
        #expect(calls == 0)
        #expect(feed.current(joined: service.joinedRaceNames, now: RW.now) == nil)
    }
}

/// A joined running race; my upload becomes my entry.
@MainActor
private final class HookRaceService: RaceServicing {
    let race: Race
    var entries: [RaceEntry]
    init(race: Race, others: [RaceEntry]) {
        self.race = race
        self.entries = others
    }
    private struct Unused: Error {}
    func createRace(_ draft: RaceDraft, racerEmoji: String, calendar: Calendar, now: Date)
        async throws -> (race: Race, entry: RaceEntry) { throw Unused() }
    func fetchRace(recordName: String) async throws -> Race? { recordName == race.recordName ? race : nil }
    func fetchEntries(for race: Race, now: Date) async throws -> [RaceEntry] { entries }
    func join(_ race: Race, emoji: String, now: Date) async throws -> RaceEntry { throw Unused() }
    func updateMyEntry(in race: Race, steps: Int, finishedAt: Date?, syncedAt: Date, now: Date)
        async throws -> RaceEntry? {
        let mine = RW.entry("_me", in: race, steps: steps)
        entries.removeAll { $0.account == "_me" }
        entries.append(mine)
        return mine
    }
    func leave(_ race: Race, now: Date) async throws {}
    var joinedRaceNames: Set<String> { [race.recordName] }
    func restoreJoins() async throws {}
    func isMine(_ entry: RaceEntry) -> Bool { entry.account == "_me" }
    func deleteRace(_ race: Race, now: Date) async throws { throw Unused() }
    func forgetJoin(raceRecordName: String) {}
}

/// 4,000 steps in the first hour of the race; throws (Health locked) when
/// `unreadable`.
private final class HookSteps: RaceStepSource {
    private struct Locked: Error {}
    let race: Race
    var unreadable = false
    /// Called during the read, before it returns (to cancel the sync there).
    var onRead: (() -> Void)?
    init(race: Race) { self.race = race }
    func stepBuckets(from start: Date, to end: Date) async throws -> [StepBucket] {
        onRead?()
        if unreadable { throw Locked() }
        return [StepBucket(start: race.startDate, end: race.startDate.addingTimeInterval(300), count: 4_000)]
    }
}
