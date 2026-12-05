import Testing
import Foundation
@testable import PoCSquat

/// The watch's connection decisions (`WatchRemoteLink`, WatchWalkLink.swift):
/// what each context, reply, error, timeout and reachability change shows,
/// with no `WCSession`. Also that the wire stays readable both ways between
/// a 1.20 build and this one.
struct WatchRemoteLinkTests {

    static let walkStart = Date(timeIntervalSince1970: 1_800_000_000)
    static let now = walkStart.addingTimeInterval(1_800)

    private func state(_ phase: WatchWalkPhase, start: Date? = walkStart, sentAt: Date? = now,
                       distance: Double? = 500) -> WatchWalkState {
        var state = WatchWalkState(mode: .running, phase: phase, usesMiles: false)
        state.startDate = phase == .idle ? nil : start
        state.distanceMeters = distance
        state.sentAt = sentAt
        if phase == .ended { state.summary = WatchWalkSummary(distanceMeters: distance ?? 0, movingSeconds: 600) }
        return state
    }

    private func finished(start: Date = walkStart, at: Date = now) -> WatchFinishedWalk {
        WatchFinishedWalk(mode: .running, noun: "run", title: "Run", startDate: start, finishedAt: at,
                          usesMiles: false, summary: WatchWalkSummary(distanceMeters: 2_400, movingSeconds: 900))
    }

    /// The context the phone sends after a save: idle, with the finished walk.
    private func idleWithFinish(_ finish: WatchFinishedWalk? = nil) -> WatchWalkState {
        var idle = state(.idle)
        idle.lastFinished = finish ?? finished()
        return idle
    }

    private func finishReply() -> WatchReply {
        var ended = finished().endedState
        ended.sentAt = Self.now
        return .state(ended)
    }

    private func finishTaps(_ outcomes: [WatchRemoteLink.Outcome]) -> Int {
        outcomes.flatMap(\.taps).filter { $0 == .finished }.count
    }

    /// A watch showing a running walk, as after a fresh context.
    private func liveLink(memory: WatchSummaryMemory = WatchSummaryMemory()) -> WatchRemoteLink {
        var link = WatchRemoteLink(memory: memory)
        _ = link.context(state(.running), delivered: true, now: Self.now)
        return link
    }

    // MARK: - 1. The summary survives a lost Finish reply

    @Test func finishReplyLost_theContextStillShowsTheSummary_withOneTap() {
        var link = liveLink()
        link.beginFinish()
        let context = link.context(idleWithFinish(), delivered: true, now: Self.now)
        link.noAnswer(to: .finish)   // the reply never came
        #expect(link.display.screen == .summary)
        #expect(link.display.summary?.summary?.distanceMeters == 2_400)
        #expect(link.display.summary?.shownTitle == "Run")
        #expect(finishTaps([context]) == 1)
    }

    @Test func finishedOnThePhone_theWatchShowingItShowsTheSummary() {
        var link = liveLink()
        let context = link.context(idleWithFinish(), delivered: true, now: Self.now)
        #expect(link.display.screen == .summary)
        #expect(finishTaps([context]) == 1)
    }

    @Test func contextFirst_thenReply_oneSummary_oneTap() {
        var link = liveLink()
        link.beginFinish()
        let a = link.context(idleWithFinish(), delivered: true, now: Self.now)
        let b = link.replied(finishReply(), to: .finish, now: Self.now)
        #expect(finishTaps([a, b]) == 1)
        #expect(link.display.screen == .summary)
        link.dismissSummary()
        #expect(link.display.screen == .idle)
    }

    @Test func contextFirst_done_thenReply_doesNotShowItAgain() {
        var link = liveLink()
        link.beginFinish()
        let a = link.context(idleWithFinish(), delivered: true, now: Self.now)
        link.dismissSummary()
        let b = link.replied(finishReply(), to: .finish, now: Self.now)
        #expect(link.display.screen == .idle, "a summary already dismissed never comes back")
        #expect(finishTaps([a, b]) == 1)
    }

    @Test func replyFirst_done_thenContext_doesNotShowItAgain() {
        var link = liveLink()
        link.beginFinish()
        let a = link.replied(finishReply(), to: .finish, now: Self.now)
        #expect(link.display.screen == .summary)
        link.dismissSummary()
        let b = link.context(idleWithFinish(), delivered: true, now: Self.now)
        #expect(link.display.screen == .idle)
        #expect(finishTaps([a, b]) == 1)
    }

    @Test func replyFirst_thenContext_whileShowing_staysOneSummary() {
        var link = liveLink()
        link.beginFinish()
        let a = link.replied(finishReply(), to: .finish, now: Self.now)
        let b = link.context(idleWithFinish(), delivered: true, now: Self.now)
        #expect(link.display.screen == .summary)
        #expect(finishTaps([a, b]) == 1)
    }

    /// The glance changes after Done: the same context comes again.
    @Test func theSameFinishAgain_afterDone_staysAway() {
        var link = liveLink()
        _ = link.context(idleWithFinish(), delivered: true, now: Self.now)
        link.dismissSummary()
        var repeated = idleWithFinish()
        repeated.sentAt = Self.now.addingTimeInterval(5)
        let again = link.context(repeated, delivered: true, now: Self.now.addingTimeInterval(5))
        #expect(link.display.screen == .idle)
        #expect(again.taps.isEmpty)
    }

    @Test func aDismissedSummary_neverReappearsOnLaunch() {
        var first = liveLink()
        _ = first.context(idleWithFinish(), delivered: true, now: Self.now)
        first.dismissSummary()
        // Relaunched: memory from defaults, the last context read again.
        var relaunched = WatchRemoteLink(memory: first.display.memory)
        let outcome = relaunched.context(idleWithFinish(), delivered: false, now: Self.now.addingTimeInterval(60))
        #expect(relaunched.display.screen == .idle)
        #expect(outcome.taps.isEmpty)
    }

    /// The app was closed while the walk it showed was finished: a recent
    /// summary appears at the next launch, once, with no tap.
    @Test func aSummaryNotYetShown_appearsAtLaunch_withoutATap() {
        let seenLive = liveLink().display.memory
        #expect(seenLive.lastLiveStart == Self.walkStart)
        var relaunched = WatchRemoteLink(memory: seenLive)
        let outcome = relaunched.context(idleWithFinish(), delivered: false, now: Self.now.addingTimeInterval(60))
        #expect(relaunched.display.screen == .summary)
        #expect(outcome.taps.isEmpty)
    }

    @Test func aSummaryOlderThanTheLimit_isNotShown_atTheLimitItIs() {
        let limit = WatchRemoteDisplay.summaryMaxAge
        let seenLive = liveLink().display.memory

        var atLimit = WatchRemoteLink(memory: seenLive)
        _ = atLimit.context(idleWithFinish(), delivered: false, now: Self.now.addingTimeInterval(limit))
        #expect(atLimit.display.screen == .summary)

        var past = WatchRemoteLink(memory: seenLive)
        _ = past.context(idleWithFinish(), delivered: false, now: Self.now.addingTimeInterval(limit + 1))
        #expect(past.display.screen == .idle)
    }

    @Test func aWatchThatNeverShowedTheWalk_showsNoSummary() {
        var link = WatchRemoteLink()
        _ = link.context(idleWithFinish(), delivered: true, now: Self.now)
        #expect(link.display.screen == .idle)
    }

    @Test func waitingOnFinish_showsTheSummary_evenWithoutTheLiveState() {
        var link = WatchRemoteLink()
        link.beginFinish()
        let outcome = link.context(idleWithFinish(), delivered: true, now: Self.now)
        #expect(link.display.screen == .summary)
        #expect(finishTaps([outcome]) == 1)
    }

    @Test func aLiveWalk_isNeverCoveredByAnOldFinish() {
        var link = WatchRemoteLink()
        link.beginFinish()
        var next = state(.running, start: Self.walkStart.addingTimeInterval(3_600))
        next.lastFinished = finished()
        _ = link.context(next, delivered: true, now: Self.now)
        #expect(link.display.screen == .live)
    }

    // MARK: - 2. "No reply" is not "out of reach"

    @Test func noReply_isItsOwnNotice_andKeepsTheWalkOnScreen() {
        for failure in [0, 1] {
            var link = liveLink()
            link.beginFinish()
            if failure == 0 {
                link.noAnswer(to: .finish)                                   // error handler or timeout
            } else {
                _ = link.replied(nil, to: .finish, now: Self.now)            // a reply that did not decode
            }
            #expect(link.notices.shown == .noReply)
            #expect(link.notices.reachable != false, "not out of reach: the session never said so")
            #expect(link.display.screen == .live, "the walk the watch had stays")
            #expect(link.controlsEnabled, "the person can try again")
        }
    }

    @Test func aRequestForState_thatGoesUnanswered_saysNothing() {
        var link = liveLink()
        link.noAnswer(to: .requestState)
        _ = link.replied(nil, to: .requestState, now: Self.now)
        #expect(link.notices.shown == nil)
    }

    @Test func outOfReach_onlyFromTheSession() {
        var link = liveLink()
        link.cannotSend(.pause)
        #expect(link.notices.shown == .outOfReach)
        #expect(!link.controlsEnabled)
        #expect(link.display.screen == .live)

        var changed = liveLink()
        _ = changed.reachabilityChanged(false)
        #expect(changed.notices.shown == .outOfReach)
    }

    @Test func aRequestForState_beforeTheLinkIsKnown_saysNothing() {
        var link = WatchRemoteLink()
        link.cannotSend(.requestState)
        #expect(link.notices.shown == nil)
        link.activationGraceEnded(sessionReachable: false)
        #expect(link.notices.shown == .outOfReach)

        var reachable = WatchRemoteLink()
        reachable.activated(reachable: true)
        reachable.activationGraceEnded(sessionReachable: false)
        #expect(reachable.notices.shown == nil, "the session said reachable at activation")
    }

    @Test func anyContextOrReply_clearsBothNotices() {
        var byContext = liveLink()
        byContext.cannotSend(.pause)
        byContext.noAnswer(to: .finish)
        // A context with nothing new still says the phone is there.
        _ = byContext.context(state(.running), delivered: true, now: Self.now)
        #expect(byContext.notices.shown == nil)
        #expect(!byContext.notices.needsRecovery)

        var byReply = liveLink()
        byReply.noAnswer(to: .pause)
        _ = byReply.replied(.state(state(.paused)), to: .requestState, now: Self.now)
        #expect(byReply.notices.shown == nil)

        var byOtherReply = liveLink()
        _ = byOtherReply.reachabilityChanged(false)
        _ = byOtherReply.replied(.noActiveSession, to: .pause, now: Self.now)
        #expect(byOtherReply.notices.shown == nil)
    }

    @Test func theLastContextReadAgainAtLaunch_isNotHearingFromThePhone() {
        var link = liveLink()
        _ = link.reachabilityChanged(false)
        _ = link.context(state(.paused), delivered: false, now: Self.now)
        #expect(link.notices.shown == .outOfReach)
    }

    @Test func reachableAgain_clearsOutOfReach_andAsksForTheState() {
        var link = liveLink()
        _ = link.reachabilityChanged(false)
        let back = link.reachabilityChanged(true)
        #expect(link.notices.shown == nil)
        #expect(back.askForState)
        #expect(!link.reachabilityChanged(true).askForState, "already reachable: nothing to ask")
    }

    @Test func outOfReach_outranksNoReply() {
        var link = liveLink()
        link.noAnswer(to: .pause)
        _ = link.reachabilityChanged(false)
        #expect(link.notices.shown == .outOfReach)
        _ = link.reachabilityChanged(true)
        #expect(link.notices.shown == .noReply, "the unanswered command is still unanswered")
    }

    @Test func noticeWords() {
        #expect(WatchLinkNotice.outOfReach.text == "iPhone not reachable")
        #expect(WatchLinkNotice.noReply.text == "No answer from your iPhone. Try again.")
    }

    // MARK: - 3. No old walk still ticking

    @Test func aLiveContext_atTheLimit_isShown_pastItIsNot() {
        let limit = WatchRemoteLink.staleStateAge
        var atLimit = WatchRemoteLink()
        let fresh = atLimit.context(state(.running, sentAt: Self.now.addingTimeInterval(-limit)),
                                    delivered: false, now: Self.now)
        #expect(atLimit.display.screen == .live)
        #expect(!fresh.askForState)

        var past = WatchRemoteLink()
        let stale = past.context(state(.running, sentAt: Self.now.addingTimeInterval(-limit - 1)),
                                 delivered: false, now: Self.now)
        #expect(past.display.screen == .idle, "not shown as a running timer")
        #expect(stale.askForState)
    }

    @Test func aLiveStateWithNoSentTime_isStale_anIdleOneIsNot() {
        #expect(WatchRemoteLink.isStale(state(.running, sentAt: nil), now: Self.now))
        #expect(WatchRemoteLink.isStale(state(.paused, sentAt: nil), now: Self.now))
        #expect(!WatchRemoteLink.isStale(state(.idle, sentAt: nil), now: Self.now))
        #expect(!WatchRemoteLink.isStale(state(.ended, sentAt: nil), now: Self.now))
    }

    @Test func aStaleContext_thenThePhonesAnswer_showsTheWalk() {
        var link = WatchRemoteLink()
        let stale = link.context(state(.paused, sentAt: nil), delivered: false, now: Self.now)
        #expect(stale.askForState)
        #expect(link.display.screen == .idle)
        // A reply is the phone's state now, whatever its stamp (a 1.20 phone sends none).
        _ = link.replied(.state(state(.paused, sentAt: nil)), to: .requestState, now: Self.now)
        #expect(link.display.screen == .live)
    }

    @Test func aStaleContext_doesNotTakeAwayAWalkAlreadyShown() {
        var link = liveLink()
        var old = state(.running, sentAt: Self.now.addingTimeInterval(-3_600), distance: 100)
        old.distanceMeters = 100
        _ = link.context(old, delivered: true, now: Self.now)
        #expect(link.display.state?.distanceMeters == 500)
    }

    /// Critic finding: a request for state a stale context sent, that then
    /// fails, is asked again until the phone answers.
    @Test func aStaleContext_thenTheRequestFails_keepsAsking() {
        var link = WatchRemoteLink()
        let stale = link.context(state(.paused, sentAt: nil), delivered: false, now: Self.now)
        #expect(stale.askForState)
        #expect(link.needsRecovery)
        link.noAnswer(to: .requestState)
        #expect(link.needsRecovery, "the error does not end the asking")
        _ = link.replied(nil, to: .requestState, now: Self.now)
        #expect(link.needsRecovery, "nor does a reply that did not decode")
        #expect(link.notices.shown == nil, "quietly: the person pressed nothing")
        _ = link.replied(.state(state(.paused)), to: .requestState, now: Self.now)
        #expect(!link.needsRecovery)
        #expect(link.display.screen == .live)
    }

    @Test func aFreshContext_endsTheAsking_too() {
        var link = WatchRemoteLink()
        _ = link.context(state(.paused, sentAt: nil), delivered: false, now: Self.now)
        _ = link.context(state(.paused), delivered: true, now: Self.now)
        #expect(!link.needsRecovery)
    }

    /// Critic finding: a running state on screen, then a newer context too
    /// old to show (the walk was paused 3 minutes ago): the old timer goes.
    @Test func aNewerStaleContext_stopsAnOlderRunningTimer() {
        var link = liveLink()
        #expect(link.display.state?.phase == .running)
        let pausedAt = Self.now.addingTimeInterval(60)
        let wokeAt = pausedAt.addingTimeInterval(WatchRemoteLink.staleStateAge + 1)
        let outcome = link.context(state(.paused, sentAt: pausedAt), delivered: true, now: wokeAt)
        #expect(outcome.askForState)
        #expect(outcome.taps.isEmpty, "not a finish")
        #expect(link.display.state == nil, "no ticking timer left on screen")
        #expect(link.display.screen == .idle)
        // The phone's answer brings the walk back, paused.
        _ = link.replied(.state(state(.paused, sentAt: wokeAt)), to: .requestState, now: wokeAt)
        #expect(link.display.screen == .live)
        #expect(link.display.state?.phase == .paused)
    }

    /// Critic finding: a context queued before launch says nothing about
    /// reach now; only WCSession does.
    @Test func aDeliveredContext_doesNotSayThePhoneIsInReach() {
        var link = WatchRemoteLink()
        _ = link.context(state(.idle), delivered: true, now: Self.now)
        #expect(link.notices.reachable == nil)
        link.activationGraceEnded(sessionReachable: false)
        #expect(link.notices.shown == .outOfReach, "the grace check still fires")

        var away = liveLink()
        _ = away.reachabilityChanged(false)
        _ = away.context(state(.paused), delivered: true, now: Self.now)
        #expect(away.notices.shown == nil, "a context still clears the notice")
        #expect(away.notices.reachable == nil, "back to unknown, not to reachable")
    }

    // MARK: - 4. A failed save says so

    @Test func finishNotSaved_saysSo_withTheSessionStillThere() {
        var link = liveLink()
        link.beginFinish()
        var paused = state(.paused)
        paused.finishFailure = .notSaved
        let outcome = link.replied(.state(paused), to: .finish, now: Self.now)
        #expect(link.display.finishNotSaved)
        #expect(link.display.screen == .live)
        #expect(outcome.taps.filter { $0 == .finished }.isEmpty)

        // The phone's next state, still paused, keeps the notice.
        _ = link.context(state(.paused, sentAt: Self.now.addingTimeInterval(1)), delivered: true, now: Self.now)
        #expect(link.display.finishNotSaved)
        // Keep going on the phone: the notice goes.
        _ = link.context(state(.running, sentAt: Self.now.addingTimeInterval(2)), delivered: true, now: Self.now)
        #expect(!link.display.finishNotSaved)
    }

    @Test func finishNotSaved_goesWhenTheWalkEnds_orFinishIsTriedAgain() {
        var paused = state(.paused)
        paused.finishFailure = .notSaved

        var ended = liveLink()
        _ = ended.replied(.state(paused), to: .finish, now: Self.now)
        _ = ended.context(idleWithFinish(), delivered: true, now: Self.now)
        #expect(!ended.display.finishNotSaved)
        #expect(ended.display.screen == .summary)

        var retried = liveLink()
        _ = retried.replied(.state(paused), to: .finish, now: Self.now)
        retried.beginFinish()
        #expect(!retried.display.finishNotSaved)
    }

    /// Critic finding: a reason from a later phone must not fail the state.
    @Test func anUnknownFailureReason_decodes_andSaysOnlyWhatIsKnown() throws {
        for reason in [#""phoneOnFire""#, "42"] {
            let json = #"{"mode":"running","phase":"paused","startDate":800000000,"pausedDuration":0,"# +
                #""usesMiles":false,"controllable":true,"finishFailure":"# + reason + "}"
            let decoded = try JSONDecoder().decode(WatchWalkState.self, from: Data(json.utf8))
            #expect(decoded.phase == .paused)
            #expect(decoded.finishFailure == .unknown)
        }
        var link = liveLink()
        var paused = state(.paused)
        paused.finishFailure = .unknown
        _ = link.replied(.state(paused), to: .finish, now: Self.now)
        #expect(link.display.finishProblem?.text == "Finish on your iPhone.")
        #expect(WatchFinishFailure.notSaved.text == "Couldn't save. Finish on your iPhone.")
        #expect(WatchWire.decode(WatchWalkState.self, from: WatchWire.encode(paused))?.finishFailure == .unknown)
    }

    @Test func theFailureField_onAnythingButFinish_isIgnored() {
        var link = liveLink()
        var paused = state(.paused)
        paused.finishFailure = .notSaved
        _ = link.replied(.state(paused), to: .pause, now: Self.now)
        #expect(!link.display.finishNotSaved)
    }

    // MARK: - 7. Wire: 1.20 and this build read each other

    /// A walk state exactly as a 1.20 phone encodes it (JSONEncoder's
    /// default: dates in seconds since 2001).
    static let state120 = #"""
    {"mode":"running","phase":"running","startDate":800000000,"pausedDuration":12,
     "distanceMeters":1500,"usesMiles":true,"controllable":true,"noun":"run","title":"Run"}
    """#

    @Test func aStateFrom120_decodes_asOfUnknownAge() throws {
        let decoded = try JSONDecoder().decode(WatchWalkState.self, from: Data(Self.state120.utf8))
        #expect(decoded.phase == .running)
        #expect(decoded.distanceMeters == 1500)
        #expect(decoded.sentAt == nil)
        #expect(decoded.lastFinished == nil)
        #expect(decoded.finishFailure == nil)
        #expect(WatchRemoteLink.isStale(decoded, now: Self.now))
    }

    @Test func aReplyFrom120_decodes() throws {
        let replyJSON = #"{"state":{"_0":"# + Self.state120 + "}}"
        let message: [String: Any] = [WatchWire.key: Data(replyJSON.utf8)]
        let reply = try #require(WatchWire.decode(WatchReply.self, from: message))
        guard case .state(let decoded) = reply else { Issue.record("expected a state"); return }
        #expect(decoded.noun == "run")
        let needsPhone: [String: Any] = [WatchWire.key: Data(#"{"needsPhone":{}}"#.utf8)]
        #expect(WatchWire.decode(WatchReply.self, from: needsPhone) == .needsPhone)
    }

    /// The fields a 1.20 watch reads, nothing more: what its decoder sees.
    struct State120: Decodable {
        var mode: String
        var phase: String
        var startDate: Date?
        var pausedDuration: TimeInterval
        var pausedAt: Date?
        var distanceMeters: Double?
        var usesMiles: Bool
        var controllable: Bool
        var summary: Summary120?
        var noun: String?
        var title: String?
        struct Summary120: Decodable { var distanceMeters: Double; var movingSeconds: TimeInterval }
    }

    enum Reply120: Decodable {
        case state(State120)
        case needsPhone, noActiveSession, notStarted
    }

    @Test func thisBuildsStates_decodeOnA120Watch() throws {
        var paused = state(.paused)
        paused.finishFailure = .notSaved
        paused.lastFinished = finished(start: Self.walkStart.addingTimeInterval(-7_200))
        let data = try #require(WatchWire.encode(paused)[WatchWire.key] as? Data)
        let old = try JSONDecoder().decode(State120.self, from: data)
        #expect(old.phase == "paused", "a 1.20 watch shows the paused walk, as today")
        #expect(old.distanceMeters == 500)

        let replyData = try #require(WatchWire.encode(WatchReply.state(paused))[WatchWire.key] as? Data)
        guard case .state(let inReply) = try JSONDecoder().decode(Reply120.self, from: replyData) else {
            Issue.record("expected a state"); return
        }
        #expect(inReply.phase == "paused")

        let idle = idleWithFinish()
        let idleData = try #require(WatchWire.encode(idle)[WatchWire.key] as? Data)
        #expect(try JSONDecoder().decode(State120.self, from: idleData).phase == "idle")
    }

    @Test func theNewFields_roundTrip() {
        var full = state(.paused)
        full.lastFinished = finished()
        full.finishFailure = .notSaved
        #expect(WatchWire.decode(WatchWalkState.self, from: WatchWire.encode(full)) == full)
    }

    // MARK: - Memory

    @Test func summaryMemory_keepsAcrossLaunches() throws {
        let suite = "wkt.tests.watchMemory.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        #expect(WatchSummaryMemory.load(from: defaults) == WatchSummaryMemory())
        let memory = WatchSummaryMemory(lastLiveStart: Self.walkStart, shownFinish: Self.walkStart)
        memory.save(to: defaults)
        #expect(WatchSummaryMemory.load(from: defaults) == memory)
    }
}
