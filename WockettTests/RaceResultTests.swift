import Testing
import CloudKit
import Foundation
import SwiftUI
import UIKit
@testable import PoCSquat

/// Races R4: the result built from the core's standings (podium ties, no
/// finisher, nobody joined, provisional to final), time-taken wording, the
/// rematch's values, the share card's content and picture, and the finish
/// moment playing once.
@MainActor
struct RaceResultTests {

    private let now = Date(timeIntervalSince1970: 2_000_000_000)
    private let hour: TimeInterval = 3_600
    private let day: TimeInterval = 86_400
    private let us = Locale(identifier: "en_US")

    private static func freshDefaults() -> UserDefaults {
        let name = "RaceResultTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name) ?? .standard
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    private func race(start: Date, days: Double = 3, target: Int = 20_000, title: String = "Office race") throws -> Race {
        let record = Race.newRecord(title: title, emoji: "🏁", targetSteps: target, startDate: start,
                                    endDate: start.addingTimeInterval(days * day), authorName: "CalmHeron31")
        return try #require(Race(record: record, creator: CKRecord.ID(recordName: "_me")))
    }

    private func entry(_ name: String, _ steps: Int, in race: Race, finished: Date? = nil, synced: Date? = nil,
                       left: Date? = nil, hidden: Bool = false, emoji: String = "🐕") -> RaceEntry {
        RaceEntry(id: CKRecord.ID(recordName: "\(race.recordName)-\(name)"), raceRecordName: race.recordName,
                  displayName: name, emoji: emoji, steps: steps, finishedAt: finished,
                  syncedAt: synced ?? now, account: "_\(name)", leftAt: left,
                  createdAt: race.startDate.addingTimeInterval(-hour), isHidden: hidden)
    }

    private struct Built {
        let result: RaceResult?
        let standings: RaceStandings
        let race: Race
    }

    /// "Me" is the viewer.
    private func build(_ race: Race, _ entries: [RaceEntry], at time: Date? = nil,
                       labels: RaceLabelStore? = nil) -> Built {
        let labels = labels ?? RaceLabelStore(defaults: Self.freshDefaults())
        let isMine: (RaceEntry) -> Bool = { $0.displayName == "Me" }
        let standings = RaceStandings.compute(race: race, entries: entries, now: time ?? now, isMine: isMine)
        let rows = RaceRacerRow.rows(from: standings, isMine: isMine, labels: labels)
        let result = RaceResult.make(race: race, standings: standings, rows: rows, labels: labels, now: time ?? now)
        return Built(result: result, standings: standings, race: race)
    }

    // MARK: Result from the standings

    @Test func tiesShareAPodiumStepAndThePlaceAfterIsSkipped() throws {
        // Ended 2 days ago, final. I finished; Ann and Bo tied on steps; Cy 4th.
        let r = try race(start: now.addingTimeInterval(-5 * day))
        let built = build(r, [
            entry("Me", 20_000, in: r, finished: r.startDate.addingTimeInterval(2 * day)),
            entry("Ann", 15_000, in: r),
            entry("Bo", 15_000, in: r),
            entry("Cy", 9_000, in: r)
        ])
        let result = try #require(built.result)
        #expect(result.kind == .finished)
        #expect(result.isFinal)
        #expect(result.podium.map(\.place) == [1, 2])
        #expect(result.podium[0].racers.map(\.name) == ["You"])
        #expect(Set(result.podium[1].racers.map(\.name)) == ["Ann", "Bo"])
        #expect(result.order.map(\.place) == [1, 2, 2, 4])
        #expect(result.mine?.timeTaken == 2 * day)
        #expect(RaceResultWording.title(result) == "You won!")
        #expect(RaceResultWording.spokenPodium(result.podium, locale: us)
                == "1st, You, finished in 2 days. 2nd, tied, Ann and Bo, 15,000 steps.")
    }

    @Test func aTieForFirstSaysSo() throws {
        let r = try race(start: now.addingTimeInterval(-5 * day))
        let built = build(r, [entry("Me", 12_000, in: r), entry("Ann", 12_000, in: r), entry("Bo", 3_000, in: r)])
        let result = try #require(built.result)
        #expect(result.podium.first?.racers.count == 2)
        #expect(RaceResultWording.title(result) == "You tied for 1st!")
    }

    @Test func noFinisherTheLeaderAtTheDeadlineWins() throws {
        let r = try race(start: now.addingTimeInterval(-5 * day))
        let built = build(r, [entry("Me", 14_000, in: r), entry("Ann", 18_500, in: r), entry("Bo", 2_000, in: r)])
        let result = try #require(built.result)
        #expect(result.kind == .noFinisher)
        #expect(result.podium.first?.racers.map(\.name) == ["Ann"])
        #expect(RaceResultWording.title(result) == "You finished 2nd")
        #expect(RaceResultWording.detail(result, race: r, locale: us)
                == "Nobody reached 20,000 steps, so the leader at the deadline wins.")
        #expect(result.order.allSatisfy { $0.timeTaken == nil })
    }

    @Test func nobodyJoinedHasNoPodiumAndNoCard() throws {
        // A day past the halfway instant with only me in it.
        let r = try race(start: now.addingTimeInterval(-3 * day), days: 4)
        let built = build(r, [entry("Me", 4_000, in: r)])
        let result = try #require(built.result)
        #expect(result.kind == .nobodyJoined)
        #expect(result.podium.isEmpty)
        #expect(!result.offersShareCard)
        #expect(RaceResultWording.title(result) == "Nobody else joined")
        #expect(RaceResultWording.status(result, standings: built.standings) == nil)
        #expect(RaceShareCardContent.make(result: result, race: r, standings: built.standings, now: now) == nil)
    }

    @Test func provisionalSaysWhoIsAwaitedThenTurnsFinalWithTheLateFinisher() throws {
        // Ended an hour ago. I finished on day 2; Ann last synced before the end.
        let r = try race(start: now.addingTimeInterval(-3 * day - hour))
        let myFinish = r.startDate.addingTimeInterval(2 * day)
        let before = build(r, [
            entry("Me", 20_000, in: r, finished: myFinish),
            entry("Ann", 12_000, in: r, synced: r.startDate.addingTimeInterval(day))
        ])
        let provisional = try #require(before.result)
        #expect(!provisional.isFinal)
        #expect(provisional.racersToSync == 1)
        #expect(RaceResultWording.status(provisional, standings: before.standings)
                == "Provisional: waiting for 1 racer to sync.")
        #expect(RaceResultWording.title(provisional) == "You won!")
        // Ann synced before my finish: my place could still change, so no
        // card and no "You won!" celebration that could turn into 2nd.
        #expect(!provisional.offersShareCard)
        let memory = RaceFinishMemory(defaults: Self.freshDefaults())
        #expect(!RaceCelebration.isDue(provisional, recordName: r.recordName, memory: memory))

        // Ann's phone syncs: she had finished earlier.
        let after = build(r, [
            entry("Me", 20_000, in: r, finished: myFinish),
            entry("Ann", 21_000, in: r, finished: r.startDate.addingTimeInterval(day + 20 * hour), synced: now)
        ])
        let final = try #require(after.result)
        #expect(final.isFinal)
        #expect(RaceResultWording.status(final, standings: after.standings) == "Final result.")
        #expect(RaceResultWording.title(final) == "You finished 2nd")
        #expect(final.offersShareCard)
        #expect(RaceCelebration.isDue(final, recordName: r.recordName, memory: memory))
    }

    @Test func myPlaceSettlesOnceEveryoneSyncedAfterMyFinish() throws {
        // Provisional, but Ann synced after my finish (and Bo left before it).
        let r = try race(start: now.addingTimeInterval(-3 * day - hour))
        let myFinish = r.startDate.addingTimeInterval(2 * day)
        let built = build(r, [
            entry("Me", 20_000, in: r, finished: myFinish),
            entry("Ann", 12_000, in: r, synced: myFinish.addingTimeInterval(hour)),
            entry("Bo", 3_000, in: r, synced: r.startDate.addingTimeInterval(hour), left: r.startDate.addingTimeInterval(hour))
        ])
        let result = try #require(built.result)
        #expect(!result.isFinal)
        #expect(result.myPlaceSettled)
        #expect(result.offersShareCard)
        // Settled before the race is final: the celebration may play.
        #expect(RaceCelebration.isDue(result, recordName: r.recordName,
                                      memory: RaceFinishMemory(defaults: Self.freshDefaults())))
    }

    @Test func aRaceILeftOnAnotherPhoneOffersNoCelebrationCardOrRematch() throws {
        // Ended and final; my entry says I left on day 1 (another phone).
        let r = try race(start: now.addingTimeInterval(-5 * day))
        let built = build(r, [
            entry("Me", 6_000, in: r, left: r.startDate.addingTimeInterval(day)),
            entry("Ann", 14_000, in: r), entry("Bo", 9_000, in: r)
        ])
        let result = try #require(built.result)
        #expect(result.isFinal && result.myPlaceSettled && result.mine?.hasLeft == true)
        #expect(!result.offersShareCard)
        #expect(!result.offersRematch)
        #expect(!RaceCelebration.isDue(result, recordName: r.recordName,
                                       memory: RaceFinishMemory(defaults: Self.freshDefaults())))
        #expect(RaceShareCardContent.make(result: result, race: r, standings: built.standings, now: now) == nil)
    }

    @Test func podiumKeepsTheMinutesOfTwoFinishersInsideOneHourPastADay() throws {
        // 1st and 2nd both finished at 2 d 7 h, 43 minutes apart: the podium
        // must still tell them apart.
        let r = try race(start: now.addingTimeInterval(-6 * day), days: 3, target: 20_000)
        let built = build(r, [
            entry("Ann", 20_000, in: r, finished: r.startDate.addingTimeInterval(2 * day + 7 * hour + 10 * 60)),
            entry("Me", 20_400, in: r, finished: r.startDate.addingTimeInterval(2 * day + 7 * hour + 53 * 60)),
            entry("Bo", 14_000, in: r)
        ])
        let result = try #require(built.result)
        let figures = result.podium.map { RaceResultWording.podiumFigure($0, locale: us) }
        #expect(figures == ["2 d 7 h 10 min", "2 d 7 h 53 min", "14,000 steps"])
        #expect(figures[0] != figures[1])
    }

    @Test func finishersReadByTheirTimeAndOthersByTheirSteps() throws {
        // Final: Ann finished first in fewer steps than my running total;
        // Bo never finished.
        let r = try race(start: now.addingTimeInterval(-6 * day), days: 3, target: 20_000)
        let built = build(r, [
            entry("Ann", 20_000, in: r, finished: r.startDate.addingTimeInterval(day + 20 * hour + 5 * 60)),
            entry("Me", 23_100, in: r, finished: r.startDate.addingTimeInterval(2 * day + 7 * hour + 53 * 60)),
            entry("Bo", 14_000, in: r)
        ])
        let result = try #require(built.result)
        #expect(result.podium.map(\.place) == [1, 2, 3])
        // The podium shows what decided each place, never a bigger total under a lower place.
        #expect(result.podium.map { RaceResultWording.podiumFigure($0, locale: us) } == ["1 d 20 h 5 min", "2 d 7 h 53 min", "14,000 steps"])
        #expect(RaceResultWording.spokenPodium(result.podium, locale: us)
                == "1st, Ann, finished in 1 day 20 hours 5 minutes. 2nd, You, finished in 2 days 7 hours 53 minutes. 3rd, Bo, 14,000 steps.")
        let mine = try #require(result.mine)
        #expect(RaceResultWording.racerDetail(mine, locale: us) == "Finished in 2 d 7 h 53 min · 23,100 steps now")
        #expect(RaceResultWording.spoken(mine, tied: false, locale: us)
                == "2nd, You, finished in 2 days 7 hours 53 minutes, 23,100 steps now")
        let bo = try #require(result.order.last)
        #expect(RaceResultWording.racerDetail(bo, locale: us) == "14,000 steps")
        #expect(RaceResultWording.spoken(bo, tied: false, locale: us) == "3rd, Bo, 14,000 steps")
    }

    @Test func crossingTheLineWhileOthersRaceIsAResultStillRacing() throws {
        let r = try race(start: now.addingTimeInterval(-2 * day))
        let built = build(r, [
            entry("Me", 20_500, in: r, finished: r.startDate.addingTimeInterval(day + 14 * hour)),
            entry("Ann", 11_000, in: r),
            entry("Bo", 9_000, in: r)
        ])
        let result = try #require(built.result)
        #expect(result.kind == .stillRacing)
        #expect(result.stillRunning == 2)
        #expect(!result.offersRematch)
        #expect(RaceResultWording.title(result) == "You crossed the line!")
        #expect(RaceResultWording.status(result, standings: built.standings)?.hasPrefix("Still racing: 2 racers") == true)

        // Not crossed yet, or before the start: no result.
        let running = build(r, [entry("Me", 9_000, in: r), entry("Ann", 11_000, in: r)])
        #expect(running.result == nil)
        let upcoming = try race(start: now.addingTimeInterval(2 * hour))
        #expect(build(upcoming, [entry("Me", 0, in: upcoming), entry("Ann", 0, in: upcoming)]).result == nil)
    }

    @Test func leftHiddenAndLabelledRacersReadAsEverywhere() throws {
        let r = try race(start: now.addingTimeInterval(-5 * day))
        let labels = RaceLabelStore(defaults: Self.freshDefaults())
        labels.setLabel("Sam from work", for: "_Ann")
        labels.setLabel("never shown", for: "_Bo")
        let built = build(r, [
            entry("Me", 14_000, in: r),
            entry("Ann", 18_500, in: r),
            entry("Bo", 9_000, in: r, hidden: true, emoji: "🦖"),
            entry("Cy", 4_000, in: r, left: r.startDate.addingTimeInterval(day))
        ], labels: labels)
        let result = try #require(built.result)
        let ann = try #require(result.order.first { $0.id.hasSuffix("Ann") })
        #expect(ann.name == "Ann" && ann.label == "Sam from work")
        let hidden = try #require(result.order.first { $0.isHidden })
        #expect(hidden.name == "Hidden racer" && hidden.label == nil && hidden.emoji == RaceRacerRow.hiddenEmoji)
        let left = try #require(result.order.first { $0.hasLeft })
        #expect(RaceResultWording.racerDetail(left, locale: us) == "4,000 steps · left")
        #expect(RaceResultWording.spoken(left, tied: false, locale: us) == "4th, Cy, 4,000 steps, left the race")
        #expect(result.mine?.label == nil)
    }

    // MARK: Time taken

    @Test func timeTakenWording() {
        #expect(RaceResultWording.timeTaken(0) == "under a minute")
        #expect(RaceResultWording.timeTaken(59) == "under a minute")
        #expect(RaceResultWording.timeTaken(45 * 60) == "45 min")
        #expect(RaceResultWording.timeTaken(14 * hour + 3 * 60 + 40) == "14 h 3 min")
        #expect(RaceResultWording.timeTaken(day) == "1 d")
        #expect(RaceResultWording.timeTaken(2 * day + 4 * hour + 12 * 60) == "2 d 4 h 12 min")
        #expect(RaceResultWording.timeTaken(day + 5 * 60) == "1 d 5 min")
        #expect(RaceResultWording.timeTaken(-30) == "under a minute")
        #expect(RaceResultWording.spokenTimeTaken(day + hour + 60) == "1 day 1 hour 1 minute")
        #expect(RaceResultWording.spokenTimeTaken(2 * day + 2 * hour) == "2 days 2 hours")
        // One split under every race time.
        let split = RaceWording.split(2 * day + 4 * hour + 12 * 60 + 59)
        #expect(split.days == 2 && split.hours == 4 && split.minutes == 12)
        let negative = RaceWording.split(-5)
        #expect(negative.days == 0 && negative.hours == 0 && negative.minutes == 0)
        #expect(RaceWording.span(2 * day + 4 * hour + 12 * 60) == "2 d 4 h")
    }

    // MARK: Rematch

    @Test func rematchKeepsThePresetTitleAndStartsTomorrowAtEight() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/New_York"))
        let r = try race(start: now.addingTimeInterval(-5 * day), days: 3, target: 20_000, title: "Office race")
        #expect(RaceRematch.preset(for: r) == .weekendRace)
        let draft = RaceRematch.draft(from: r, now: now, calendar: calendar)
        #expect(draft.title == "Office race")
        #expect(draft.emoji == "🏁")
        #expect(draft.targetSteps == 20_000 && draft.lengthDays == 3)
        let parts = calendar.dateComponents([.day, .hour, .minute], from: draft.startDate)
        let tomorrow = calendar.dateComponents([.day], from: calendar.date(byAdding: .day, value: 1, to: now) ?? now)
        #expect(parts.day == tomorrow.day && parts.hour == 8 && parts.minute == 0)
        #expect(draft.problems(now: now).isEmpty)
    }

    @Test func rematchOfACustomRaceKeepsItsTargetAndLength() throws {
        let r = try race(start: now.addingTimeInterval(-9 * day), days: 5, target: 35_000)
        #expect(RaceRematch.preset(for: r) == .custom)
        let draft = RaceRematch.draft(from: r, now: now, calendar: .current)
        #expect(draft.targetSteps == 35_000 && draft.lengthDays == 5)
        // A preset's target with another length is custom too.
        let odd = try race(start: now.addingTimeInterval(-9 * day), days: 4, target: 20_000)
        #expect(RaceRematch.preset(for: odd) == .custom)
        // A day shortened by a daylight-saving change is still one day.
        let record = Race.newRecord(title: "Dash", emoji: "🏁", targetSteps: 10_000, startDate: now,
                                    endDate: now.addingTimeInterval(23 * hour), authorName: "CalmHeron31")
        let dash = try #require(Race(record: record, creator: CKRecord.ID(recordName: "_me")))
        #expect(RaceRematch.lengthDays(dash) == 1)
        #expect(RaceRematch.preset(for: dash) == .dayDash)
    }

    @Test func rematchMakesTheRaceAndThisPhoneRemembersIt() async throws {
        let defaults = Self.freshDefaults()
        let terms = Self.freshDefaults()
        terms.set(CommunityTerms.version, forKey: CommunityTerms.acceptedVersionKey)
        let moderation = CommunityModerationStore(defaults: defaults, myAccount: { "_me" },
                                                  notifications: NotificationCenter(), now: { self.now })
        let suspensions = SuspensionService(store: NoSuspensions(), moderation: moderation, now: { self.now },
                                            refreshAccount: {}, termsDefaults: terms)
        let store = InMemoryRaceRecordStore(account: "_me")
        let service = RaceService(store: store, suspensions: suspensions, moderation: moderation,
                                  claimName: { "BraveOtter42" }, defaults: defaults)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Europe/London"))
        let labels = RaceLabelStore(defaults: defaults)
        let coordinator = RaceSyncCoordinator(
            service: service, steps: NoSteps(),
            notifications: NotificationService(center: FakeNotificationCenter(status: .provisional), defaults: defaults),
            defaults: defaults, labels: labels, clock: { self.now })
        let env = RaceEnvironment(
            service: service, steps: NoSteps(), labels: labels, coordinator: coordinator,
            isMyRace: { moderation.isMine($0.author) }, myName: { "BraveOtter42" },
            markDeleted: { _ in }, requestDeletion: { _, _ in .sent },
            askHealthAccess: {}, now: { self.now }, calendar: calendar)
        let old = try race(start: now.addingTimeInterval(-9 * day), days: 5, target: 35_000, title: "Lunch league")

        let model = RaceRematchModel(env: env)
        let made = try #require(await model.start(from: old, racerEmoji: "🦉"))
        #expect(model.failure == nil)
        #expect(made.title == "Lunch league" && made.emoji == "🏁" && made.targetSteps == 35_000)
        #expect(RaceRematch.lengthDays(made) == 5)
        #expect(made.startDate == RaceCreateModel.defaultStart(now: now, calendar: calendar))
        #expect(service.joinedRaceNames.contains(made.recordName))
        // The rematch goes through the normal create, so the coordinator knows it (didJoin).
        #expect(coordinator.memory.record(made.recordName) != nil)
        let mine = try await service.fetchEntries(for: made, now: now)
        #expect(mine.map(\.emoji) == ["🦉"])
        #expect(RaceFinishMemory(defaults: defaults).rematch(of: old.recordName) == made.recordName)
        // The invitation carries the new link, as every race's does.
        #expect(RaceShareMessage.text(for: made, isCreator: true).contains("/r/?id=\(made.recordName)"))

        // Still there: kept.
        #expect(!(await model.forgetMissingRematch(of: old)))
        #expect(RaceFinishMemory(defaults: defaults).rematch(of: old.recordName) == made.recordName)
        // Cancelled, but this phone is offline: a failed fetch is no answer, so kept.
        try await service.deleteRace(made, now: now)
        store.failure = CKError(.networkUnavailable)
        #expect(!(await model.forgetMissingRematch(of: old)))
        #expect(RaceFinishMemory(defaults: defaults).rematch(of: old.recordName) == made.recordName)
        // Back online: definitely gone, so forgotten and Rematch is offered again.
        store.failure = nil
        #expect(await model.forgetMissingRematch(of: old))
        #expect(RaceFinishMemory(defaults: defaults).rematch(of: old.recordName) == nil)
    }

    private final class NoSuspensions: CommunitySuspensionStore {
        func suspensions() async throws -> [Suspension] { [] }
    }

    private struct NoSteps: RaceStepSource {
        func stepBuckets(from start: Date, to end: Date) async throws -> [StepBucket] { [] }
    }

    // MARK: Share card

    /// A final race I came 2nd in, against racers whose names, labels,
    /// emoji and totals must not reach the card.
    private func secondPlaceCard() throws -> (RaceShareCardContent, [RaceEntry]) {
        let r = try race(start: now.addingTimeInterval(-6 * day), days: 3, target: 20_000, title: "Office race")
        let labels = RaceLabelStore(defaults: Self.freshDefaults())
        labels.setLabel("Sam from work", for: "_BraveOtter42")
        let others = [
            entry("BraveOtter42", 20_450, in: r, finished: r.startDate.addingTimeInterval(day + 20 * hour), emoji: "🐢"),
            entry("CalmFinch8", 13_333, in: r, emoji: "🐝"),
            entry("Hidey", 11_111, in: r, hidden: true, emoji: "🦖")
        ]
        let me = entry("Me", 20_000, in: r, finished: r.startDate.addingTimeInterval(2 * day + 3 * hour), emoji: "🦊")
        let built = build(r, others + [me], labels: labels)
        let result = try #require(built.result)
        let card = try #require(RaceShareCardContent.make(result: result, race: r, standings: built.standings, now: now))
        return (card, others)
    }

    @Test func shareCardHasMyNumbersAndNoOtherRacersData() throws {
        let (card, others) = try secondPlaceCard()
        #expect(card.place == 2 && card.racers == 4 && card.steps == 20_000 && card.target == 20_000)
        #expect(card.days == 3)
        #expect(card.headline == "2nd place!" && card.raceTitle == "Office race")
        let text = card.allText(locale: us).joined(separator: "\n")
        for other in others {
            #expect(!text.contains(other.displayName), "\(other.displayName) is on the card")
            #expect(!text.contains(other.emoji), "\(other.emoji) is on the card")
            #expect(!text.contains(other.steps.formatted(.number.locale(us))), "\(other.steps) is on the card")
        }
        #expect(!text.contains("Sam from work"))
        #expect(!text.contains("Hidden racer"))
    }

    @Test func shareCardWordingForEveryPlace() throws {
        let r = try race(start: now.addingTimeInterval(-6 * day))
        func card(_ mySteps: Int, _ others: [Int]) throws -> RaceShareCardContent {
            let entries = [entry("Me", mySteps, in: r)] + others.enumerated().map { entry("R\($0.offset)", $0.element, in: r) }
            let built = build(r, entries)
            let result = try #require(built.result)
            return try #require(RaceShareCardContent.make(result: result, race: r, standings: built.standings, now: now))
        }
        let won = try card(19_000, [12_000])
        #expect(won.headline == "I won!" && won.subline == "Out in front at the deadline")
        #expect(try card(12_000, [12_000]).headline == "Tied for 1st!")
        #expect(try card(10_000, [12_000, 11_000]).headline == "3rd place!")
        let fifth = try card(1_000, [12_000, 11_000, 9_000, 8_000])
        #expect(fifth.headline == "5th of 5" && fifth.subline == "Every step counted. Rematch?")
        // No finisher: the days are the whole race.
        #expect(fifth.days == 3)
    }

    @Test func shareImageRendersAtTheFixedSizeOnTheCardColour() throws {
        let (card, _) = try secondPlaceCard()
        let image = try #require(RaceShareCard.image(card))
        #expect(image.size == RaceShareCard.size)
        #expect(image.scale == RaceShareCard.renderScale)
        let cg = try #require(image.cgImage)
        #expect(cg.width == 1_080 && cg.height == 1_440)
        #expect(distinctColours(cg) > 2, "a blank or single-colour image is not a card")

        // In the 22 pt left padding, low on the card, beside the tiles: the
        // dark earthCard (the glow has faded out there).
        let dark = UIColor(Color.earthCard).resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark))
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        #expect(dark.getRed(&r, green: &g, blue: &b, alpha: &a), "fixture")
        let pixel = try #require(rgb(cg, x: Int(11 * RaceShareCard.renderScale), y: cg.height * 7 / 8))
        let tolerance = 3.0 / 255
        #expect(abs(pixel.r - Double(r)) <= tolerance && abs(pixel.g - Double(g)) <= tolerance
                && abs(pixel.b - Double(b)) <= tolerance,
                "background \(pixel) is the dark earthCard (\(r), \(g), \(b))")
    }

    /// One pixel's colour, 0...1, in device RGB.
    private func rgb(_ image: CGImage, x: Int, y: Int) -> (r: Double, g: Double, b: Double)? {
        var px = [UInt8](repeating: 0, count: 4)
        guard let ctx = CGContext(data: &px, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.draw(image, in: CGRect(x: -x, y: -(image.height - 1 - y), width: image.width, height: image.height))
        return (Double(px[0]) / 255, Double(px[1]) / 255, Double(px[2]) / 255)
    }

    private func distinctColours(_ image: CGImage) -> Int {
        let w = image.width, h = image.height
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        guard let ctx = CGContext(data: &pixels, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return 0 }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        var seen = Set<UInt32>()
        for y in stride(from: 0, to: h, by: 8) {
            for x in stride(from: 0, to: w, by: 8) {
                let i = (y * w + x) * 4
                seen.insert(UInt32(pixels[i]) << 16 | UInt32(pixels[i + 1]) << 8 | UInt32(pixels[i + 2]))
            }
        }
        return seen.count
    }

    // MARK: Finish moment

    @Test func celebrationPlaysOncePerRaceOnThisPhone() throws {
        let defaults = Self.freshDefaults()
        let memory = RaceFinishMemory(defaults: defaults)
        let r = try race(start: now.addingTimeInterval(-5 * day))
        let result = build(r, [entry("Me", 14_000, in: r), entry("Ann", 9_000, in: r)]).result
        #expect(RaceCelebration.isDue(result, recordName: r.recordName, memory: memory))
        memory.markCelebrated(r.recordName)
        #expect(!RaceCelebration.isDue(result, recordName: r.recordName, memory: memory))
        // A new memory on the same defaults (the next launch) remembers.
        #expect(!RaceCelebration.isDue(result, recordName: r.recordName, memory: RaceFinishMemory(defaults: defaults)))
        // Another race still celebrates.
        #expect(RaceCelebration.isDue(result, recordName: "another", memory: memory))
    }

    @Test func noCelebrationWithoutAResultOrWhenNotRacing() throws {
        let memory = RaceFinishMemory(defaults: Self.freshDefaults())
        let r = try race(start: now.addingTimeInterval(-3 * day), days: 4)
        // Nobody joined.
        #expect(!RaceCelebration.isDue(build(r, [entry("Me", 4_000, in: r)]).result,
                                       recordName: r.recordName, memory: memory))
        // Still running, not crossed.
        let running = try race(start: now.addingTimeInterval(-day))
        #expect(!RaceCelebration.isDue(build(running, [entry("Me", 4_000, in: running), entry("Ann", 3_000, in: running)]).result,
                                       recordName: running.recordName, memory: memory))
        // Looking at a race I'm not in.
        let ended = try race(start: now.addingTimeInterval(-5 * day))
        #expect(!RaceCelebration.isDue(build(ended, [entry("Ann", 4_000, in: ended), entry("Bo", 3_000, in: ended)]).result,
                                       recordName: ended.recordName, memory: memory))
    }
}
