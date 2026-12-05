import Testing
import Foundation
import SwiftData
import CoreLocation
@testable import PoCSquat

/// The iPhone side of the Watch walk remote: each watch command reaches the
/// store through the app's existing paths, state goes out throttled, and a
/// Start that could not track is refused. Each test builds its own store,
/// inbox and fake sink; nothing touches WatchConnectivity.
@MainActor
struct WatchBridgeTests {

    final class FakeSink: WatchStateSink {
        var sent: [WatchWalkState] = []
        func send(_ state: WatchWalkState) { sent.append(state) }
    }

    final class Clock {
        var now = Date(timeIntervalSince1970: 1_800_000_000)
    }

    struct Rig {
        let bridge: WatchBridge
        let store: ActiveWalkStore
        let inbox: WalkIntentInbox
        let history: WalkHistoryStore
        let sink: FakeSink
        let clock: Clock
    }

    /// `withHistory: false` gives the store nowhere to save: every save fails.
    private func rig(canStart: Bool = true, usesMiles: Bool = false, withHistory: Bool = true) throws -> Rig {
        let config = ModelConfiguration(schema: AppModelContainer.schema, isStoredInMemoryOnly: true,
                                        cloudKitDatabase: .none)
        let container = try ModelContainer(for: AppModelContainer.schema, configurations: config)
        let history = WalkHistoryStore(context: ModelContext(container))
        let store = ActiveWalkStore(historyStore: withHistory ? history : nil, isAppActive: { false })
        let suite = "wkt.tests.watch.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        let inbox = WalkIntentInbox(store: defaults)
        let clock = Clock()
        let bridge = WatchBridge(store: store, inbox: inbox, canStart: { _ in canStart },
                                 isAppActive: { false }, usesMiles: { usesMiles },
                                 now: { clock.now }, startWait: 0)
        let sink = FakeSink()
        bridge.sink = sink
        return Rig(bridge: bridge, store: store, inbox: inbox, history: history, sink: sink, clock: clock)
    }

    /// A free session as the walk screen begins one, without its sensors.
    @discardableResult
    private func beginFree(_ rig: Rig, mode: ActivityMode = .walking,
                           isHike: Bool = false) throws -> NavigationSessionManager {
        var stub = NavigableRoute(name: "Free", waypoints: [], lapCount: 1, isLoop: false, totalDistance: 0,
                                  isCustomRoute: true, isCommunityRoute: false, activityMode: mode, customRouteId: nil)
        stub.isHike = isHike
        let session = try #require(rig.store.beginSession(route: stub))
        session.writesSnapshots = false
        rig.store.markStarted()
        return session
    }

    private func phase(_ reply: WatchReply) -> WatchWalkPhase? {
        if case .state(let state) = reply { return state.phase }
        return nil
    }

    // MARK: - Commands

    @Test func pauseAndResume_actOnTheSession_andReplyWithItsState() async throws {
        let rig = try rig()
        let session = try beginFree(rig)

        #expect(phase(await rig.bridge.handle(.pause)) == .paused)
        #expect(session.isPaused)
        // A second Pause never toggles it back.
        #expect(phase(await rig.bridge.handle(.pause)) == .paused)
        #expect(session.isPaused)

        #expect(phase(await rig.bridge.handle(.resume)) == .running)
        #expect(!session.isPaused)
        #expect(phase(await rig.bridge.handle(.resume)) == .running)
        #expect(!session.isPaused)
    }

    @Test func finish_savesThroughTheStore_andRepliesWithTheSummary() async throws {
        let rig = try rig()
        let session = try beginFree(rig, mode: .running)
        session.totalDistanceCovered = 2_400
        session.elapsedTime = 900

        let reply = await rig.bridge.handle(.finish)

        #expect(rig.history.sessions.count == 1, "saved once, through ActiveWalkStore.end(.save)")
        #expect(rig.store.session == nil)
        guard case .state(let state) = reply else { Issue.record("expected a state, got \(reply)"); return }
        #expect(state.phase == .ended)
        #expect(state.mode == .running)
        #expect(state.summary == WatchWalkSummary(distanceMeters: 2_400, movingSeconds: 900))
        // Finish again: nothing left to end.
        #expect(await rig.bridge.handle(.finish) == .noActiveSession)
        #expect(rig.history.sessions.count == 1)
    }

    @Test func pauseResumeFinish_withNothingRunning_sayNoActiveSession() async throws {
        let rig = try rig()
        #expect(await rig.bridge.handle(.pause) == .noActiveSession)
        #expect(await rig.bridge.handle(.resume) == .noActiveSession)
        #expect(await rig.bridge.handle(.finish) == .noActiveSession)
        #expect(rig.history.sessions.isEmpty)
    }

    @Test func requestState_repliesWithTheCurrentState() async throws {
        let rig = try rig()
        #expect(phase(await rig.bridge.handle(.requestState)) == .idle)
        try beginFree(rig)
        #expect(phase(await rig.bridge.handle(.requestState)) == .running)
    }

    @Test(arguments: WatchActivity.allCases)
    func start_postsTheSameRequestSiriDoes(activity: WatchActivity) async throws {
        let rig = try rig(canStart: true)
        _ = await rig.bridge.handle(.start(activity))
        #expect(rig.inbox.pending == WalkIntentRequest(mode: WatchBridge.mode(for: activity)))
        #expect(rig.inbox.pending?.mode.rawValue == activity.rawValue)
    }

    @Test func start_thatThePhoneDidNotBeginInTime_saysSo() async throws {
        let rig = try rig(canStart: true)
        // Nothing begins a session here: the walk screen never opened.
        #expect(await rig.bridge.handle(.start(.walking)) == .notStarted)
    }

    @Test func start_thatCannotTrack_isRefused_andStartsNothing() async throws {
        let rig = try rig(canStart: false)
        #expect(await rig.bridge.handle(.start(.walking)) == .needsPhone)
        #expect(rig.inbox.pending == nil)
        #expect(rig.store.session == nil)
    }

    @Test func start_whileAWalkRuns_showsIt_andPostsNothing() async throws {
        let rig = try rig(canStart: true)
        try beginFree(rig, mode: .cycling)
        let reply = await rig.bridge.handle(.start(.running))
        guard case .state(let state) = reply else { Issue.record("expected a state"); return }
        #expect(state.mode == .cycling)
        #expect(state.phase == .running)
        #expect(rig.inbox.pending == nil)
    }

    @Test func canStartNow_onlyInFront_andOutdoorsOnlyWithLocation() {
        #expect(!WatchBridge.canStartNow(.walking, appIsActive: false, authorization: { .authorizedWhenInUse }))
        #expect(!WatchBridge.canStartNow(.stationary, appIsActive: false, authorization: { .authorizedWhenInUse }))
        #expect(WatchBridge.canStartNow(.walking, appIsActive: true, authorization: { .authorizedWhenInUse }))
        #expect(!WatchBridge.canStartNow(.cycling, appIsActive: true, authorization: { .denied }))
        #expect(!WatchBridge.canStartNow(.running, appIsActive: true, authorization: { .restricted }))
        #expect(WatchBridge.canStartNow(.stationary, appIsActive: true, authorization: { .denied }))
    }

    // MARK: - State

    @Test func rideSendsSpeed_walkAndRunSendPace() throws {
        let ride = try rig()
        let rideSession = try beginFree(ride, mode: .cycling)
        rideSession.totalDistanceCovered = 1_000
        rideSession.elapsedTime = 200
        let rideState = ride.bridge.currentState()
        #expect(rideState.mode == .cycling)
        #expect(rideState.averageSpeedMetersPerSecond == 5)
        #expect(rideState.averagePaceSecsPerKm == nil)

        let run = try rig()
        let runSession = try beginFree(run, mode: .running)
        runSession.totalDistanceCovered = 1_000
        runSession.elapsedTime = 300
        let runState = run.bridge.currentState()
        #expect(runState.mode == .running)
        #expect(runState.averagePaceSecsPerKm == 300)
        #expect(runState.averageSpeedMetersPerSecond == nil)
    }

    @Test func sendsTheUnitPreference() throws {
        #expect(try rig(usesMiles: true).bridge.currentState().usesMiles)
        #expect(try !rig(usesMiles: false).bridge.currentState().usesMiles)
    }

    @Test func indoorWalk_isShown_butCannotBeControlledFromTheWatch() async throws {
        let rig = try rig()
        rig.bridge.indoorWalk = IndoorWalkReading(startDate: rig.clock.now, distanceMeters: 300)
        let state = rig.bridge.currentState()
        #expect(state.mode == .stationary)
        #expect(state.phase == .running)
        #expect(state.distanceMeters == 300)
        #expect(!state.controllable)
        #expect(await rig.bridge.handle(.pause) == .needsPhone)
        #expect(await rig.bridge.handle(.finish) == .needsPhone)
        #expect(rig.history.sessions.isEmpty)
    }

    // MARK: - Throttle

    @Test func distanceOnlyUpdates_areThrottledToFiveSeconds_phaseChangesAreNot() throws {
        let rig = try rig()
        let session = try beginFree(rig)
        rig.bridge.refresh()
        #expect(rig.sink.sent.count == 1)

        session.totalDistanceCovered = 20
        rig.clock.now += 1
        rig.bridge.refresh()
        #expect(rig.sink.sent.count == 1, "distance alone, 1 s after the last send")

        rig.clock.now += 4
        rig.bridge.refresh()
        #expect(rig.sink.sent.count == 2, "5 s on, the new distance goes")
        #expect(rig.sink.sent.last?.distanceMeters == 20)

        rig.clock.now += 1
        session.pause()
        rig.bridge.refresh()
        #expect(rig.sink.sent.count == 3, "a pause goes at once")
        #expect(rig.sink.sent.last?.phase == .paused)

        rig.clock.now += 1
        rig.bridge.refresh()
        #expect(rig.sink.sent.count == 3, "nothing changed")
    }

    @Test func throttle_decisions() {
        let t0 = Date(timeIntervalSince1970: 0)
        var running = WatchWalkState(mode: .walking, phase: .running, usesMiles: false)
        running.distanceMeters = 10
        var throttle = WatchSendThrottle()
        #expect(throttle.decide(running, now: t0) == .sendNow)
        throttle.didSend(running, at: t0)

        var moved = running
        moved.distanceMeters = 10.6
        #expect(throttle.decide(moved, now: t0 + 2) == .skip, "under a metre is not a change")
        moved.distanceMeters = 14
        #expect(throttle.decide(moved, now: t0 + 2) == .sendAt(t0 + 5))
        #expect(throttle.decide(moved, now: t0 + 5) == .sendNow)

        var paused = running
        paused.phase = .paused
        #expect(throttle.decide(paused, now: t0 + 1) == .sendNow)
    }

    // MARK: - Mapping and launch

    @Test func everyActivityMapsBothWays_withTheSameRawValue() {
        for activity in WatchActivity.allCases {
            let mode = WatchBridge.mode(for: activity)
            #expect(mode.rawValue == activity.rawValue)
            #expect(WatchBridge.watchActivity(for: mode) == activity)
            #expect(activity.noun == mode.noun || mode == .stationary)
        }
    }

    // MARK: - Wording

    @Test func hike_carriesThePhonesWords_liveAndInTheFinishSummary() async throws {
        let rig = try rig()
        try beginFree(rig, isHike: true)
        let live = rig.bridge.currentState()
        #expect(live.mode == .walking)
        #expect(live.noun == "hike")
        #expect(live.shownTitle == "Hike")

        let reply = await rig.bridge.handle(.finish)
        guard case .state(let ended) = reply else { Issue.record("expected a state"); return }
        #expect(ended.phase == .ended)
        #expect(ended.shownNoun == "hike")
        #expect(ended.title == "Hike")
    }

    @Test func plainWalk_andIndoor_sayTheirOwnWords() throws {
        let rig = try rig()
        rig.bridge.indoorWalk = IndoorWalkReading(startDate: rig.clock.now, distanceMeters: 0)
        // The phone's words for an indoor walk: "Indoor walk", "your walk".
        #expect(rig.bridge.currentState().shownTitle == "Indoor walk")
        #expect(rig.bridge.currentState().noun == "walk")
        rig.bridge.indoorWalk = nil
        try beginFree(rig)
        #expect(rig.bridge.currentState().noun == "walk")
    }

    // MARK: - Push on change

    /// Lets the observation's main-actor task run.
    private func settle(until done: () -> Bool) async {
        for _ in 0..<100 where !done() { await Task.yield() }
    }

    @Test func aWalkEndedElsewhere_isSentAtOnce_withoutTheTimer() async throws {
        let rig = try rig()
        try beginFree(rig)
        rig.bridge.observeStore()
        rig.bridge.refresh()
        #expect(rig.sink.sent.last?.phase == .running)
        let before = rig.sink.sent.count

        // As the Live Activity's End or the mini tile: released at once.
        rig.store.end(.save, releaseSession: true)
        await settle { rig.sink.sent.count > before }
        #expect(rig.sink.sent.count == before + 1)
        #expect(rig.sink.sent.last?.phase == .idle)
    }

    @Test func aWalkEndedOnTheWalkScreen_isSentAtOnce_asEnded() async throws {
        let rig = try rig()
        try beginFree(rig)
        rig.bridge.observeStore()
        rig.bridge.refresh()
        let before = rig.sink.sent.count

        // The walk screen keeps the stopped session for its summary.
        rig.store.end(.save, releaseSession: false)
        await settle { rig.sink.sent.count > before }
        #expect(rig.sink.sent.last?.phase == .ended)
    }

    // MARK: - Honest link (fix/watch-link-honesty)

    @Test func everyStateSent_andEveryReply_carriesWhenItWasSent() async throws {
        let rig = try rig()
        try beginFree(rig)
        rig.bridge.refresh()
        #expect(rig.sink.sent.last?.sentAt == rig.clock.now)
        rig.clock.now += 30
        guard case .state(let replied) = await rig.bridge.handle(.requestState) else {
            Issue.record("expected a state"); return
        }
        #expect(replied.sentAt == rig.clock.now)
        guard case .state(let paused) = await rig.bridge.handle(.pause) else { Issue.record("expected a state"); return }
        #expect(paused.sentAt == rig.clock.now)
    }

    @Test func aWalkSavedOnThePhone_sendsItsSummary_inTheContext() throws {
        let rig = try rig()
        let session = try beginFree(rig, mode: .running)
        session.totalDistanceCovered = 2_400
        session.elapsedTime = 900
        rig.bridge.refresh()
        let start = try #require(rig.sink.sent.last?.startDate)

        rig.clock.now += 60
        rig.store.end(.save, releaseSession: true)   // the Live Activity's End, say
        rig.bridge.refresh()
        let sent = try #require(rig.sink.sent.last)
        #expect(sent.phase == .idle)
        let finished = try #require(sent.lastFinished)
        #expect(finished.startDate == start)
        #expect(finished.finishedAt == rig.clock.now)
        #expect(finished.mode == .running)
        #expect(finished.noun == "run")
        #expect(finished.summary == WatchWalkSummary(distanceMeters: 2_400, movingSeconds: 900))
    }

    @Test func aWalkSavedOnTheWalkScreen_sendsItsSummary_too() throws {
        let rig = try rig()
        try beginFree(rig)
        rig.bridge.refresh()
        rig.store.end(.save, releaseSession: false)
        rig.bridge.refresh()
        #expect(rig.sink.sent.last?.phase == .ended)
        #expect(rig.sink.sent.last?.lastFinished != nil)
        rig.store.endSession()
        rig.bridge.refresh()
        #expect(rig.sink.sent.last?.phase == .idle)
        #expect(rig.sink.sent.last?.lastFinished != nil, "still there once the phone's summary goes")
    }

    @Test func aDiscardedWalk_sendsNoSummary() throws {
        let rig = try rig()
        try beginFree(rig)
        rig.bridge.refresh()
        rig.store.end(.discard)
        rig.bridge.refresh()
        #expect(rig.sink.sent.last?.phase == .idle)
        #expect(rig.sink.sent.last?.lastFinished == nil)
    }

    /// Critic finding: Discard on the walk screen keeps the session for a
    /// moment (`releaseSession: false`); the watch gets no summary for it.
    @Test func aWalkDiscardedOnTheWalkScreen_goesOutIdle_withNoSummary() throws {
        let rig = try rig()
        try beginFree(rig)
        rig.bridge.refresh()
        rig.store.end(.discard, releaseSession: false)
        #expect(rig.store.session != nil, "held, as the walk screen does")
        rig.bridge.refresh()
        let sent = try #require(rig.sink.sent.last)
        #expect(sent.phase == .idle)
        #expect(sent.summary == nil)
        #expect(sent.lastFinished == nil)
    }

    @Test func watchFinish_theReplyAndTheNextContextBothCarryTheSummary() async throws {
        let rig = try rig()
        let session = try beginFree(rig)
        session.totalDistanceCovered = 800
        rig.bridge.refresh()
        guard case .state(let ended) = await rig.bridge.handle(.finish) else { Issue.record("expected a state"); return }
        #expect(ended.phase == .ended)
        #expect(ended.sentAt == rig.clock.now)
        // handle() refreshes as it returns: that context is the reply's backup.
        let context = try #require(rig.sink.sent.last)
        #expect(context.phase == .idle)
        #expect(context.lastFinished?.startDate == ended.startDate)
        #expect(context.lastFinished?.summary == ended.summary)
    }

    @Test func theNextWalk_dropsTheLastSummary() throws {
        let rig = try rig()
        try beginFree(rig)
        rig.bridge.refresh()
        rig.store.end(.save)
        rig.bridge.refresh()
        #expect(rig.sink.sent.last?.lastFinished != nil)
        rig.clock.now += 600
        try beginFree(rig)
        rig.bridge.refresh()
        #expect(rig.sink.sent.last?.phase == .running)
        #expect(rig.sink.sent.last?.lastFinished == nil)
    }

    @Test func finish_whenTheSaveFails_saysWhy_andDiscardsNothing() async throws {
        let rig = try rig(withHistory: false)
        try beginFree(rig)
        let reply = await rig.bridge.handle(.finish)
        guard case .state(let state) = reply else { Issue.record("expected a state, got \(reply)"); return }
        #expect(state.finishFailure == .notSaved)
        #expect(state.phase == .paused, "the walk is still on, paused, on the phone")
        #expect(rig.store.isWalkInProgress)
        #expect(rig.store.saveFailure != nil)
        #expect(rig.sink.sent.last?.lastFinished == nil)
        #expect(rig.sink.sent.last?.finishFailure == nil, "only Finish's reply carries the reason")
    }

    @Test func anIndoorWalkSaved_reachesTheWatch_asASummary_inOneUpdate() throws {
        let rig = try rig()
        let start = rig.clock.now
        rig.bridge.indoorWalk = IndoorWalkReading(startDate: start, distanceMeters: 300)
        rig.bridge.refresh()
        #expect(rig.sink.sent.last?.mode == .stationary)
        let before = rig.sink.sent.count

        rig.clock.now += 600
        let walk = WalkSession(id: UUID(), routeName: "Indoor Walk", date: start, elapsedTime: 600,
                               totalDistance: 300, waypoints: [], lapCount: 1, isLoop: false,
                               activePetIds: [], activityType: ActivityMode.stationary.rawValue)
        // As StationaryWalkView: the save is reported, then the reading cleared.
        rig.bridge.indoorWalkSaved(walk)
        rig.bridge.indoorWalk = nil
        rig.bridge.refresh()

        #expect(rig.sink.sent.count == before + 1, "one update: ended, with its summary")
        let sent = try #require(rig.sink.sent.last)
        #expect(sent.phase == .idle)
        let finished = try #require(sent.lastFinished)
        #expect(finished.startDate == start)
        #expect(finished.mode == .stationary)
        #expect(finished.summary == WatchWalkSummary(distanceMeters: 300, movingSeconds: 600))
        #expect(finished.endedState.shownTitle == "Indoor walk")
    }

    @Test func throttle_sendsAFinishedWalkAtOnce() {
        let t0 = Date(timeIntervalSince1970: 0)
        let idle = WatchWalkState.idle(usesMiles: false)
        var throttle = WatchSendThrottle()
        throttle.didSend(idle, at: t0)
        var withFinish = idle
        withFinish.lastFinished = WatchFinishedWalk(mode: .stationary, noun: "walk", title: "Indoor walk",
                                                    startDate: t0, finishedAt: t0, usesMiles: false,
                                                    summary: WatchWalkSummary(distanceMeters: 1, movingSeconds: 1))
        #expect(throttle.decide(withFinish, now: t0 + 1) == .sendNow)
    }

    @Test func activate_underTests_leavesWatchConnectivityAlone() throws {
        let rig = try rig()
        rig.bridge.sink = nil
        rig.bridge.activate()
        #expect(rig.bridge.sink == nil)
    }
}
