import Testing
import CloudKit
import Foundation
import UserNotifications
@testable import PoCSquat

/// Races R5: the race history (written once, only from a final result, kept
/// when the race record is gone), the Races badges at each threshold, the
/// record per opponent, Rivals, the win streak and what data deletion clears.
@MainActor
struct RaceRewardsTests {

    private let now = Date(timeIntervalSince1970: 2_000_000_000)
    private let hour: TimeInterval = 3_600
    private let day: TimeInterval = 86_400

    private static func freshDefaults() -> UserDefaults {
        let name = "RaceRewardsTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name) ?? .standard
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    private func race(_ name: String = "raceA", start: Date, days: Double = 3, target: Int = 20_000) throws -> Race {
        let record = CKRecord(recordType: Race.recordType, recordID: CKRecord.ID(recordName: name))
        record["title"] = "Office race"
        record["emoji"] = "🏁"
        record["targetSteps"] = target
        record["startDate"] = start
        record["endDate"] = start.addingTimeInterval(days * day)
        record["authorName"] = "CalmHeron31"
        return try #require(Race(record: record, creator: CKRecord.ID(recordName: "_them")))
    }

    /// "Me" is the viewer; every racer's account is "_" + name.
    private func entry(_ name: String, _ steps: Int, in race: Race, finished: Date? = nil, synced: Date? = nil,
                       hidden: Bool = false, left: Date? = nil) -> RaceEntry {
        RaceEntry(id: CKRecord.ID(recordName: "\(race.recordName)-\(name)"), raceRecordName: race.recordName,
                  displayName: name, emoji: "🐕", steps: steps, finishedAt: finished,
                  syncedAt: synced ?? now, account: "_\(name)", leftAt: left,
                  createdAt: race.startDate.addingTimeInterval(-hour), isHidden: hidden)
    }

    private func standings(_ race: Race, _ entries: [RaceEntry], at time: Date? = nil) -> RaceStandings {
        RaceStandings.compute(race: race, entries: entries, now: time ?? now) { $0.displayName == "Me" }
    }

    /// A history entry for the pure tests.
    private func past(_ name: String, endedAgo days: Double, me: Int, _ opponents: [(String, Int)],
                      racers: Int? = nil, marginSteps: Int? = nil, marginTime: TimeInterval? = nil,
                      trailed: Bool = false, hidden: Set<String> = []) -> RaceHistoryEntry {
        RaceHistoryEntry(raceRecordName: name, title: "Race", emoji: "🏁", targetSteps: 20_000,
                         endedAt: now.addingTimeInterval(-days * day), myPlace: me,
                         racerCount: racers ?? opponents.count + 1,
                         opponents: opponents.map { who, place in
                             RaceHistoryOpponent(account: "_\(who)", entryRecordName: "\(name)-\(who)", name: who,
                                                 emoji: "🐕", place: place, isHidden: hidden.contains(who))
                         },
                         marginSteps: marginSteps, marginTime: marginTime, trailedByAFifth: trailed)
    }

    private func badge(_ id: String) throws -> WalkBadge {
        try #require(walkBadges.first { $0.id == id })
    }

    private func earned(_ id: String, _ history: [RaceHistoryEntry]) throws -> Bool {
        let defaults = Self.freshDefaults()
        RaceHistoryStore(defaults: defaults).replaceAll(history)
        return try badge(id).isEarned(sessions: [], currentStreak: 0, defaults: defaults)
    }

    // MARK: History

    @Test func onlyAFinalResultIsWrittenAndOnlyOnce() throws {
        let store = RaceHistoryStore(defaults: Self.freshDefaults())
        let r = try race(start: now.addingTimeInterval(-3.5 * day))
        // Ended 12 hours ago; Ann last synced before the end: provisional.
        let provisional = standings(r, [entry("Me", 15_000, in: r), entry("Ann", 9_000, in: r, synced: r.endDate.addingTimeInterval(-hour))])
        #expect(!provisional.isFinal)
        #expect(!store.observe(race: r, standings: provisional, myStepsRead: true))
        #expect(store.entries.isEmpty, "a provisional result never counts")

        let final = standings(r, [entry("Me", 15_000, in: r), entry("Ann", 9_000, in: r)])
        #expect(final.isFinal)
        #expect(store.observe(race: r, standings: final, myStepsRead: true))
        #expect(store.entries.map(\.myPlace) == [1])

        // A later sync with other numbers writes nothing.
        let later = standings(r, [entry("Me", 1_000, in: r), entry("Ann", 19_000, in: r)])
        #expect(!store.observe(race: r, standings: later, myStepsRead: true))
        #expect(store.entries.count == 1 && store.entries.first?.myPlace == 1)
    }

    @Test func nobodyJoinedOrNotRacingWritesNothing() throws {
        let store = RaceHistoryStore(defaults: Self.freshDefaults())
        let alone = try race("alone", start: now.addingTimeInterval(-4 * day))
        let nobody = standings(alone, [entry("Me", 15_000, in: alone)])
        #expect(nobody.isFinal && nobody.nobodyJoined)
        #expect(!store.observe(race: alone, standings: nobody, myStepsRead: true))
        let theirs = try race("theirs", start: now.addingTimeInterval(-4 * day))
        let watching = standings(theirs, [entry("Ann", 15_000, in: theirs), entry("Bo", 9_000, in: theirs)])
        #expect(!store.observe(race: theirs, standings: watching, myStepsRead: true))
        #expect(store.entries.isEmpty)
    }

    @Test func aRaceILeftIsNeverRecorded() throws {
        let store = RaceHistoryStore(defaults: Self.freshDefaults())
        let r = try race(start: now.addingTimeInterval(-4 * day))
        let left = standings(r, [entry("Me", 15_000, in: r, left: r.startDate.addingTimeInterval(day)),
                                 entry("Ann", 9_000, in: r)])
        #expect(left.isFinal && left.mine != nil)
        #expect(RaceHistory.entry(race: r, standings: left, trailed: false) == nil)
        #expect(!store.observe(race: r, standings: left, myStepsRead: true))
        #expect(store.entries.isEmpty, "no place, win or streak from a race I left")
        let stayed = standings(r, [entry("Me", 15_000, in: r), entry("Ann", 9_000, in: r)])
        #expect(store.observe(race: r, standings: stayed, myStepsRead: true), "the same race, raced to the end, counts")
    }

    @Test func aStoredHistoryThatCannotBeReadIsNeverOverwritten() throws {
        let defaults = Self.freshDefaults()
        let store = RaceHistoryStore(defaults: defaults)
        let unreadable = Data("{\"from\":\"a later build\"}".utf8)
        defaults.set(unreadable, forKey: RaceHistoryStore.key)
        let r = try race(start: now.addingTimeInterval(-4 * day))
        let final = standings(r, [entry("Me", 15_000, in: r), entry("Ann", 9_000, in: r)])
        #expect(!store.observe(race: r, standings: final, myStepsRead: true))
        #expect(defaults.data(forKey: RaceHistoryStore.key) == unreadable, "kept as it was")
        #expect(store.entries.isEmpty)
    }

    @Test func anEntryMissingLaterFieldsStillReads() throws {
        let defaults = Self.freshDefaults()
        let json = """
        [{"raceRecordName":"old","endedAt":0,"myPlace":1,
          "opponents":[{"entryRecordName":"old-Ann","name":"Ann","emoji":"🐕","place":2}]}]
        """
        defaults.set(Data(json.utf8), forKey: RaceHistoryStore.key)
        let read = try #require(RaceHistoryStore(defaults: defaults).entries.first)
        #expect(read.raceRecordName == "old" && read.racerCount == 2 && read.isWin)
        #expect(read.marginSteps == nil && !read.trailedByAFifth && read.opponents.first?.isHidden == false)
    }

    @Test func theHistoryKeepsTheNewest500AndTheTrailedListLetsGoOfRecordedRaces() throws {
        let defaults = Self.freshDefaults()
        let store = RaceHistoryStore(defaults: defaults)
        #expect(RaceHistoryStore.maxEntries == 500)
        store.replaceAll((0..<500).map { past("p\($0)", endedAgo: Double(600 - $0), me: 2, [("Ann", 1)]) })
        let r = try race("newest", start: now.addingTimeInterval(-4 * day))
        // A trailed mark for a race already in history, and one for the race being written.
        defaults.set(["p3", "newest", "stillRunning"], forKey: RaceHistoryStore.trailedKey)
        let final = standings(r, [entry("Me", 15_000, in: r), entry("Ann", 9_000, in: r)])
        #expect(store.observe(race: r, standings: final, myStepsRead: true))
        let kept = store.entries
        #expect(kept.count == 500)
        #expect(kept.first?.raceRecordName == "p1", "the oldest went")
        #expect(kept.last?.raceRecordName == "newest")
        #expect(defaults.stringArray(forKey: RaceHistoryStore.trailedKey) == ["stillRunning"])
    }

    @Test func theTrailedListIsCapped() throws {
        let defaults = Self.freshDefaults()
        let store = RaceHistoryStore(defaults: defaults)
        defaults.set((0..<RaceHistoryStore.maxTrailed).map { "old\($0)" }, forKey: RaceHistoryStore.trailedKey)
        let r = try race("behind", start: now.addingTimeInterval(-12 * hour))
        store.observe(race: r, standings: standings(r, [entry("Me", 1_000, in: r), entry("Ann", 5_000, in: r)]),
                      myStepsRead: true)
        let trailed = defaults.stringArray(forKey: RaceHistoryStore.trailedKey) ?? []
        #expect(trailed.count == RaceHistoryStore.maxTrailed)
        #expect(trailed.last == "behind" && !trailed.contains("old0"))
    }

    /// The Races screen's "Your racing" reads again when a reload turns a
    /// race final (same races listed, so the ids alone wouldn't change),
    /// and its token stays put while nothing changes.
    @Test func theListsHistoryMarkMovesWhenAReloadRecordsARace() async throws {
        final class Clock { var time: Date; init(_ time: Date) { self.time = time } }
        let defaults = Self.freshDefaults()
        let service = FakeRaceService()
        let r = try race(start: now.addingTimeInterval(-2.5 * day))   // ends in half a day
        let after = r.endDate.addingTimeInterval(hour)
        let clock = Clock(now)
        let env = raceEnv(service, defaults, now: { clock.time })
        service.races[r.recordName] = r
        service.joined = [r.recordName]
        service.entries[r.recordName] = [entry("Me", 15_000, in: r, synced: after),
                                         entry("Ann", 9_000, in: r, synced: after)]
        let list = RacesListModel(env: env)
        await list.load()
        let running = list.historyMark
        await list.load()
        #expect(list.historyMark == running, "steady while nothing changes")
        clock.time = after.addingTimeInterval(hour)
        await list.load()
        #expect(list.items.map(\.id) == [r.recordName])
        #expect(list.historyMark != running)
        let final = list.historyMark
        await list.load()
        #expect(list.historyMark == final)
    }

    @Test func theEntryHoldsPlacesAccountsAndMargins() throws {
        let r = try race(start: now.addingTimeInterval(-4 * day))
        let both = standings(r, [
            entry("Me", 20_000, in: r, finished: r.startDate.addingTimeInterval(day)),
            entry("Ann", 20_000, in: r, finished: r.startDate.addingTimeInterval(day + 7 * 60), hidden: true),
            entry("Bo", 12_000, in: r)
        ])
        let entry1 = try #require(RaceHistory.entry(race: r, standings: both, trailed: false))
        #expect(entry1.myPlace == 1 && entry1.racerCount == 3)
        #expect(entry1.opponents.map(\.account) == ["_Ann", "_Bo"])
        #expect(entry1.opponents.map(\.place) == [2, 3])
        #expect(entry1.opponents.map(\.isHidden) == [true, false])
        #expect(entry1.marginTime == 7 * 60 && entry1.marginSteps == nil)
        #expect(entry1.endedAt == r.endDate)

        let noFinisher = standings(r, [entry("Me", 15_000, in: r), entry("Ann", 14_600, in: r)])
        let entry2 = try #require(RaceHistory.entry(race: r, standings: noFinisher, trailed: false))
        #expect(entry2.marginSteps == 400 && entry2.marginTime == nil)
    }

    @Test func trailingIsNotedWhileRunningWithMyStepsReadAtAFifthOfTheTarget() throws {
        let store = RaceHistoryStore(defaults: Self.freshDefaults())
        let r = try race(start: now.addingTimeInterval(-12 * hour))   // target 20,000: a fifth is 4,000
        let justUnder = standings(r, [entry("Me", 1_001, in: r), entry("Ann", 5_000, in: r)])
        #expect(!RaceHistory.isTrailing(race: r, standings: justUnder))
        let atAFifth = standings(r, [entry("Me", 1_000, in: r), entry("Ann", 5_000, in: r)])
        #expect(RaceHistory.isTrailing(race: r, standings: atAFifth))

        // My total wasn't read this time: the gap may be stale, not noted.
        store.observe(race: r, standings: atAFifth, myStepsRead: false)
        #expect((store.defaults.stringArray(forKey: RaceHistoryStore.trailedKey) ?? []).isEmpty)
        store.observe(race: r, standings: atAFifth, myStepsRead: true)

        let after = r.endDate.addingTimeInterval(hour)
        let won = standings(r, [entry("Me", 20_000, in: r, finished: r.startDate.addingTimeInterval(2 * day), synced: after),
                                entry("Ann", 18_000, in: r, synced: after)], at: after)
        #expect(store.observe(race: r, standings: won, myStepsRead: true))
        let written = try #require(store.entry(for: r.recordName))
        #expect(written.trailedByAFifth && written.isComeback)
        #expect((store.defaults.stringArray(forKey: RaceHistoryStore.trailedKey) ?? []).isEmpty, "let go once written")
    }

    @Test func theHistoryIsKeptWhenTheRaceRecordIsGone() async throws {
        let defaults = Self.freshDefaults()
        let service = FakeRaceService()
        let notifications = NotificationService(center: FakeNotificationCenter(status: .provisional), defaults: defaults)
        let coordinator = RaceSyncCoordinator(service: service, steps: NoSteps(), notifications: notifications,
                                              defaults: defaults, clock: { self.now })
        let r = try race(start: now.addingTimeInterval(-4 * day))
        service.races[r.recordName] = r
        service.joined = [r.recordName]
        service.entries[r.recordName] = [entry("Me", 15_000, in: r), entry("Ann", 9_000, in: r)]
        _ = await coordinator.syncRace(named: r.recordName)
        #expect(coordinator.history.entries.map(\.raceRecordName) == [r.recordName], "written by the background sync")

        // The creator deleted it: the record is gone, the history stays.
        service.races = [:]
        let result = await coordinator.syncRace(named: r.recordName)
        guard case .vanished = result else { Issue.record("expected .vanished, got \(result)"); return }
        #expect(RaceHistoryStore(defaults: defaults).entries.map(\.myPlace) == [1])
    }

    /// The screens' refresh goes through the coordinator (`syncRace`), which
    /// is the one place the history is written.
    @Test func theScreensRefreshWritesTheHistoryToo() async throws {
        let defaults = Self.freshDefaults()
        let service = FakeRaceService()
        let env = raceEnv(service, defaults, now: { self.now })
        let r = try race(start: now.addingTimeInterval(-4 * day))
        service.races[r.recordName] = r
        service.joined = [r.recordName]
        service.entries[r.recordName] = [entry("Me", 9_000, in: r), entry("Ann", 12_000, in: r)]
        _ = try await RaceSync.refresh(r, env: env)
        #expect(env.history.entries.map(\.myPlace) == [2])
    }

    /// One sync path: the screens' refresh (every time the Races screen or a
    /// race opens, quiet while the race is on screen) and a background sync
    /// both reach `RaceSyncCoordinator.record`. One entry, and one write of
    /// the history, however many times either runs once the race is final.
    @Test func screenAndBackgroundSyncsWriteAFinalRaceOnceByItsRecordName() async throws {
        let defaults = try #require(CountingDefaults(suiteName: "RaceRewardsTests-\(UUID().uuidString)"))
        let service = FakeRaceService()
        let env = raceEnv(service, defaults, now: { self.now })
        let r = try race(start: now.addingTimeInterval(-4 * day))
        service.races[r.recordName] = r
        service.joined = [r.recordName]
        service.entries[r.recordName] = [entry("Me", 15_000, in: r), entry("Ann", 9_000, in: r)]

        // On screen: the sync is quiet (no ping), but history is not a ping.
        env.coordinator.beginLooking(raceRecordName: r.recordName)
        _ = try await RaceSync.refresh(r, env: env)
        #expect(env.history.entries.map(\.raceRecordName) == [r.recordName], "written by a quiet sync")
        _ = try await RaceSync.refresh(r, env: env)
        env.coordinator.endLooking(raceRecordName: r.recordName)
        _ = await env.coordinator.syncRace(named: r.recordName)
        _ = try await RaceSync.refresh(r, env: env)
        #expect(env.history.entries.map(\.raceRecordName) == [r.recordName])
        #expect(defaults.historyWrites == 1, "written once, not at every refresh")
    }

    /// A sync of a running race (or a background wake) never decodes the
    /// stored history: the entry is built first, and only a final one reads it.
    @Test func aRunningRaceSyncNeverReadsTheHistory() throws {
        let defaults = try #require(CountingDefaults(suiteName: "RaceRewardsTests-\(UUID().uuidString)"))
        let store = RaceHistoryStore(defaults: defaults)
        store.replaceAll([past("old", endedAgo: 9, me: 1, [("Ann", 2)])])
        let r = try race(start: now.addingTimeInterval(-12 * hour))
        let running = standings(r, [entry("Me", 1_000, in: r), entry("Ann", 5_000, in: r)])
        #expect(!running.isFinal)
        defaults.historyReads = 0
        #expect(!store.observe(race: r, standings: running, myStepsRead: true))
        #expect(defaults.historyReads == 0, "the history key is not read for a running race")

        let after = r.endDate.addingTimeInterval(hour)
        let final = standings(r, [entry("Me", 20_000, in: r, synced: after), entry("Ann", 5_000, in: r, synced: after)],
                              at: after)
        #expect(store.observe(race: r, standings: final, myStepsRead: true))
        #expect(defaults.historyReads > 0, "a final race reads it, to write once")
    }

    /// The screens read the history the coordinator writes, even when the
    /// labels sit on other defaults (the app's labels and coordinator differ).
    @Test func theScreensReadTheCoordinatorsHistoryNotTheLabels() async throws {
        let defaults = Self.freshDefaults()
        let service = FakeRaceService()
        let labels = RaceLabelStore(defaults: Self.freshDefaults())
        let notifications = NotificationService(center: FakeNotificationCenter(status: .provisional), defaults: defaults)
        let coordinator = RaceSyncCoordinator(service: service, steps: NoSteps(), notifications: notifications,
                                              defaults: defaults, labels: labels, clock: { self.now })
        let env = RaceEnvironment(service: service, steps: NoSteps(), labels: labels, coordinator: coordinator,
                                  isMyRace: { _ in false }, myName: { "Me" }, markDeleted: { _ in },
                                  requestDeletion: { _, _ in .sent }, askHealthAccess: {}, now: { self.now })
        let r = try race(start: now.addingTimeInterval(-4 * day))
        service.races[r.recordName] = r
        service.joined = [r.recordName]
        service.entries[r.recordName] = [entry("Me", 15_000, in: r), entry("Ann", 9_000, in: r)]
        _ = try await RaceSync.refresh(r, env: env)
        #expect(env.history.entries.map(\.raceRecordName) == [r.recordName])
        #expect(RaceRewardsSummary.make(env: env).won == 1, "the Races screen counts it")
    }

    /// A screen environment whose coordinator (on a recording notification
    /// center) shares `defaults`, as the Debug seed's does.
    private func raceEnv(_ service: FakeRaceService, _ defaults: UserDefaults,
                         now: @escaping () -> Date) -> RaceEnvironment {
        let labels = RaceLabelStore(defaults: defaults)
        let notifications = NotificationService(center: FakeNotificationCenter(status: .provisional), defaults: defaults)
        let coordinator = RaceSyncCoordinator(service: service, steps: NoSteps(), notifications: notifications,
                                              defaults: defaults, labels: labels, clock: now)
        return RaceEnvironment(service: service, steps: NoSteps(), labels: labels, coordinator: coordinator,
                               isMyRace: { _ in false }, myName: { "Me" }, markDeleted: { _ in },
                               requestDeletion: { _, _ in .sent }, askHealthAccess: {}, now: now)
    }

    // MARK: Badges

    @Test func finishedAndWinBadgesAtTheirThresholds() throws {
        let win = { (i: Int) in self.past("w\(i)", endedAgo: Double(i), me: 1, [("Ann", 2)]) }
        let loss = past("l", endedAgo: 30, me: 2, [("Ann", 1)])
        #expect(try !earned("firstrace", []))
        #expect(try earned("firstrace", [loss]))
        #expect(try !earned("firstwin", [loss]))
        #expect(try earned("firstwin", [win(1)]))
        #expect(try !earned("hattrick", (1...2).map(win) + [loss]))
        #expect(try earned("hattrick", (1...3).map(win)))
        #expect(try !earned("tenwins", (1...9).map(win)))
        #expect(try earned("tenwins", (1...10).map(win)))
        // A tie for 1st is not a win.
        #expect(try !earned("firstwin", [past("t", endedAgo: 1, me: 1, [("Ann", 1)])]))
    }

    @Test func podiumCountsOnlyInRacesOfFourOrMore() throws {
        let inFour = { (i: Int) in self.past("f\(i)", endedAgo: Double(i), me: 3, [("Ann", 1), ("Bo", 2), ("Cy", 4)]) }
        let inThree = { (i: Int) in self.past("t\(i)", endedAgo: Double(i + 10), me: 3, [("Ann", 1), ("Bo", 2)]) }
        let inTwo = past("two", endedAgo: 30, me: 1, [("Ann", 2)])
        #expect(inFour(1).isPodium && !inThree(1).isPodium && !inTwo.isPodium)
        #expect(try earned("podium5", (1...5).map(inFour)))
        #expect(try !earned("podium5", (1...4).map(inFour) + [inThree(1)]), "third of three is last")
        #expect(try !earned("podium5", (1...4).map(inFour) + [inTwo]), "a win of two isn't a podium")
        #expect(try badge("podium5").description.contains("races of 4 or more racers"))
    }

    @Test func podiumBadgeCountsTopThreeIncludingTies() throws {
        let third = { (i: Int) in self.past("p\(i)", endedAgo: Double(i), me: 3, [("Ann", 1), ("Bo", 1), ("Cy", 4)]) }
        let fourth = past("f", endedAgo: 40, me: 4, [("Ann", 1), ("Bo", 2), ("Cy", 3)])
        #expect(try !earned("podium5", (1...4).map(third) + [fourth]))
        #expect(try earned("podium5", (1...5).map(third)))
        let amount = try badge("podium5").amount(sessions: [], currentStreak: 0, defaults: {
            let d = Self.freshDefaults(); RaceHistoryStore(defaults: d).replaceAll((1...4).map(third)); return d
        }())
        #expect(amount?.done == 4 && amount?.target == 5)
    }

    @Test func photoFinishBelow500StepsOr10Minutes() throws {
        #expect(try earned("photofinish", [past("a", endedAgo: 1, me: 1, [("Ann", 2)], marginSteps: 499)]))
        #expect(try !earned("photofinish", [past("a", endedAgo: 1, me: 1, [("Ann", 2)], marginSteps: 500)]))
        #expect(try earned("photofinish", [past("a", endedAgo: 1, me: 1, [("Ann", 2)], marginTime: 599)]))
        #expect(try !earned("photofinish", [past("a", endedAgo: 1, me: 1, [("Ann", 2)], marginTime: 600)]))
        #expect(try !earned("photofinish", [past("a", endedAgo: 1, me: 2, [("Ann", 1)], marginSteps: 10)]), "a close loss")
    }

    @Test func comebackNeedsAWinAfterTrailing() throws {
        #expect(try earned("comeback", [past("a", endedAgo: 1, me: 1, [("Ann", 2)], trailed: true)]))
        #expect(try !earned("comeback", [past("a", endedAgo: 1, me: 1, [("Ann", 2)])]))
        #expect(try !earned("comeback", [past("a", endedAgo: 1, me: 2, [("Ann", 1)], trailed: true)]))
    }

    @Test func fullHouseNeedsEightRacers() throws {
        let seven = (1...6).map { ("R\($0)", $0 + 1) }
        #expect(try !earned("fullhouse", [past("a", endedAgo: 1, me: 1, seven)]))
        #expect(try earned("fullhouse", [past("a", endedAgo: 1, me: 8, seven + [("R7", 1)])]))
    }

    @Test func raceBadgesAreAGroupThatBadgeHunterDoesNotCount() throws {
        let ids = walkBadges.map(\.id)
        #expect(Set(ids).count == ids.count, "badge ids are unique")
        #expect(raceBadges.map(\.id) == ["firstrace", "firstwin", "hattrick", "tenwins", "podium5",
                                         "photofinish", "comeback", "fullhouse"])
        #expect(raceBadges.allSatisfy { ids.contains($0.id) })
        // Every race badge earned, no walk at all: Badge Hunter is still not.
        let wins = (1...10).map { past("w\($0)", endedAgo: Double($0), me: 1, (1...7).map { ("R\($0)", $0 + 1) },
                                       marginSteps: 10, trailed: true) }
        #expect(try raceBadges.allSatisfy { try earned($0.id, wins) })
        #expect(try !earned("badgehunter", wins))
    }

    // MARK: Record per opponent

    @Test func theRecordCountsSharedFinalRacesWithTiesForNeither() {
        let history = [
            past("r1", endedAgo: 4, me: 1, [("Ann", 2)]),
            past("r2", endedAgo: 3, me: 2, [("Ann", 2), ("Bo", 1)]),   // tie with Ann
            past("r3", endedAgo: 2, me: 1, [("Bo", 2)]),               // Ann not in it
            past("r4", endedAgo: 1, me: 3, [("Ann", 1), ("Bo", 2)])
        ]
        let ann = RaceHeadToHead.between(meAnd: "_Ann", in: history)
        #expect(ann == RaceHeadToHead(races: 3, mine: 1, theirs: 1))
        let bo = RaceHeadToHead.between(meAnd: "_Bo", in: history)
        #expect(bo == RaceHeadToHead(races: 3, mine: 1, theirs: 2))
        let labels = RaceLabelStore(defaults: Self.freshDefaults())
        labels.setLabel("Mum", for: "_Ann")
        #expect(RaceRivals.recordLine(account: "_Ann", name: "Ann", isMine: false, isHidden: false,
                                      history: history, labels: labels) == "You 1, Ann (Mum) 1")
        #expect(RaceRivals.recordLine(account: "_Cy", name: "Cy", isMine: false, isHidden: false,
                                      history: history, labels: labels) == nil, "no race together yet")
        #expect(RaceRivals.recordLine(account: "_Me", name: "Me", isMine: true, isHidden: false,
                                      history: history, labels: labels) == nil)
    }

    @Test func hiddenRacersAreNeverNamedInRecordsOrRivals() {
        let history = [
            past("r1", endedAgo: 3, me: 1, [("Ann", 2), ("Bo", 3)], hidden: ["Bo"]),
            past("r2", endedAgo: 2, me: 2, [("Ann", 1), ("Bo", 3)]),
            past("r3", endedAgo: 1, me: 1, [("Cy", 2)])
        ]
        let labels = RaceLabelStore(defaults: Self.freshDefaults())
        labels.setLabel("Sam", for: "_Bo")
        labels.setLabel("Dad", for: "_Cy")
        #expect(RaceRivals.recordLine(account: "_Bo", name: "Bo", isMine: false, isHidden: true,
                                      history: history, labels: labels) == "You 2, Hidden racer 0")
        let rivals = RaceRivals.make(history: history, labels: labels) { $0.account == "_Cy" }
        #expect(rivals.map(\.account) == ["_Bo", "_Ann", "_Cy"], "most races together first, then most wins")
        let bo = rivals[0], cy = rivals[2]
        #expect(bo.isHidden && bo.name == "Hidden racer" && bo.label == nil && bo.emoji == RaceRacerRow.hiddenEmoji)
        #expect(cy.isHidden && cy.name == "Hidden racer" && cy.label == nil, "hidden by Community now")
        #expect(rivals[1].name == "Ann" && rivals[1].record == RaceHeadToHead(races: 2, mine: 1, theirs: 1))
    }

    // MARK: Win streak

    @Test func theStreakIsBrokenByALossAndByATieAndOrderedByEndDate() {
        let win = { (name: String, ago: Double) in self.past(name, endedAgo: ago, me: 1, [("Ann", 2)]) }
        let loss = past("loss", endedAgo: 5, me: 2, [("Ann", 1)])
        let tie = past("tie", endedAgo: 2, me: 1, [("Ann", 1)])
        // Out of order on purpose: end dates decide.
        let history = [win("w1", 1), tie, win("w3", 3), win("w4", 4), loss, win("w6", 6), win("w7", 7), win("w8", 8)]
        let streak = RaceWinStreak.from(history)
        #expect(streak == RaceWinStreak(current: 1, best: 3))
        #expect(streak.line == "Best streak: 3 wins in a row")
        let running = RaceWinStreak.from([win("a", 3), win("b", 2), past("late", endedAgo: 1, me: 2, [("Ann", 1)])])
        #expect(running == RaceWinStreak(current: 0, best: 2), "a loss ends it")
        #expect(RaceWinStreak.from([loss, win("a", 3), win("b", 2)]).line == "2 wins in a row, your best")
        #expect(RaceWinStreak.from([win("a", 9), win("b", 8), win("c", 7), loss, win("d", 2), win("e", 1)]).line
                == "2 wins in a row · best 3")
        #expect(RaceWinStreak.from([win("a", 1)]).line == nil, "shown from 2")
    }

    // MARK: Deletion

    /// The coordinator's memory is its own: clearing it here would leave its
    /// scheduled pings with nothing to find them by (the run calls
    /// `forgetAll()` for those; `CommunityDataDeletionTests`).
    @Test func racePhoneDataClearsTheHistoryButNeverTheCoordinatorsMemory() {
        let defaults = Self.freshDefaults()
        RaceHistoryStore(defaults: defaults).replaceAll([past("r1", endedAgo: 1, me: 1, [("Ann", 2)])])
        defaults.set(["raceB"], forKey: RaceHistoryStore.trailedKey)
        let memory = RaceSyncMemory(defaults: defaults)
        memory.update("raceB", info: RaceSyncInfo(title: "T", emoji: "🏁", targetSteps: 20_000,
                                                   startDate: now, endDate: now.addingTimeInterval(day))) { _ in }
        memory.done = ["raceC"]

        RacePhoneData.clear(defaults: defaults)
        #expect(RaceHistoryStore(defaults: defaults).entries.isEmpty)
        #expect(defaults.object(forKey: RaceHistoryStore.trailedKey) == nil)
        #expect(memory.records.keys.sorted() == ["raceB"] && memory.done == ["raceC"])
        #expect(CommunityDataDeletion.confirmMessage.contains("Your race history and standings on this iPhone go too."))
    }

    // MARK: Fakes

    private struct Offline: Error {}

    /// Counts writes of the race history.
    private final class CountingDefaults: UserDefaults, @unchecked Sendable {
        var historyWrites = 0
        var historyReads = 0
        override func data(forKey key: String) -> Data? {
            if key == RaceHistoryStore.key { historyReads += 1 }
            return super.data(forKey: key)
        }
        override func object(forKey key: String) -> Any? {
            if key == RaceHistoryStore.key { historyReads += 1 }
            return super.object(forKey: key)
        }
        override func set(_ value: Any?, forKey key: String) {
            if key == RaceHistoryStore.key { historyWrites += 1 }
            super.set(value, forKey: key)
        }
    }

    private struct NoSteps: RaceStepSource {
        func stepBuckets(from start: Date, to end: Date) async throws -> [StepBucket] { [] }
    }

    private final class FakeRaceService: RaceServicing {
        var races: [String: Race] = [:]
        var entries: [String: [RaceEntry]] = [:]
        var joined: Set<String> = []

        func createRace(_ draft: RaceDraft, racerEmoji: String, calendar: Calendar, now: Date)
            async throws -> (race: Race, entry: RaceEntry) { throw Offline() }
        func fetchRace(recordName: String) async throws -> Race? { races[recordName] }
        func fetchEntries(for race: Race, now: Date) async throws -> [RaceEntry] { entries[race.recordName] ?? [] }
        func join(_ race: Race, emoji: String, now: Date) async throws -> RaceEntry { throw Offline() }
        func updateMyEntry(in race: Race, steps: Int, finishedAt: Date?, syncedAt: Date, now: Date)
            async throws -> RaceEntry? {
            // The tests' "Me" entry is already in place: answer with it as is.
            entries[race.recordName]?.first { $0.displayName == "Me" }
        }
        func leave(_ race: Race, now: Date) async throws { joined.remove(race.recordName) }
        func deleteRace(_ race: Race, now: Date) async throws { throw Offline() }
        func forgetJoin(raceRecordName: String) { joined.remove(raceRecordName) }
        var joinedRaceNames: Set<String> { joined }
        func restoreJoins() async throws {}
        func isMine(_ entry: RaceEntry) -> Bool { entry.displayName == "Me" }
    }
}
