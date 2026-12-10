import Foundation
import Observation
import WatchConnectivity
import WatchKit
import WidgetKit

/// Owns the Watch's `WCSession`, and only its plumbing: it moves messages
/// and timers, and hands every decision (what each context, reply, error,
/// timeout or reachability change shows) to `WatchRemoteLink`, whose rules
/// live in WatchWalkLink.swift where the app's tests cover them. The watch
/// tracks nothing itself: the phone owns every session.
@Observable @MainActor
final class WatchSessionModel: NSObject {
    private(set) var link = WatchRemoteLink(memory: WatchSummaryMemory.load(from: .standard))
    /// A command is on its way; the buttons wait for its reply.
    private(set) var isSending = false
    var selectedActivity: WatchActivity = .walking

    var display: WatchRemoteDisplay { link.display }
    /// The link notice to show, if any.
    var notice: WatchLinkNotice? { link.notices.shown }

    /// How long Start waits for the phone to show a running session.
    private static let startTimeout: Duration = .seconds(12)
    @ObservationIgnored private var startTimeoutTask: Task<Void, Never>?

    @ObservationIgnored private var activated = false

    func activate() {
        guard WCSession.isSupported(), !activated else { return }
        activated = true
        let session = WCSession.default
        session.delegate = self
        session.activate()
        #if DEBUG
        listenForDebugCommands()
        #endif
    }

    /// Changes the link and keeps its summary memory across launches.
    @discardableResult
    private func update<T>(_ change: (inout WatchRemoteLink) -> T) -> T {
        let before = link.display.memory
        let result = change(&link)
        if link.display.memory != before { link.display.memory.save(to: .standard) }
        return result
    }

    /// Plays the taps and asks for the state when the link says to.
    private func handle(_ outcome: WatchRemoteLink.Outcome) {
        play(outcome.taps)
        if outcome.askForState { send(.requestState) }
    }

    /// Ask the phone for its state; called when the app becomes active.
    func requestState() {
        let session = WCSession.default
        // Before activation there is nothing to ask yet; activation asks.
        guard session.activationState == .activated else { return }
        let context = WatchWire.decode(WatchWalkState.self, from: session.receivedApplicationContext)
        play(update { $0.context(context, delivered: false, now: Date()) }.taps)
        WatchGlanceStore.receive(WatchGlanceWire.decode(from: session.receivedApplicationContext))
        send(.requestState)
        // A stale context keeps asking until the phone answers.
        recoverIfNeeded()
    }

    var controlsEnabled: Bool {
        link.controlsEnabled && !isSending
    }

    func start() {
        update { $0.beginStart() }
        send(.start(selectedActivity))
        startTimeoutTask?.cancel()
        startTimeoutTask = Task { [weak self] in
            try? await Task.sleep(for: Self.startTimeout)
            guard !Task.isCancelled, let self else { return }
            self.update { $0.startTimedOut() }
        }
    }

    func togglePause() {
        send(display.state?.phase == .paused ? .resume : .pause)
    }

    func finish() {
        update { $0.beginFinish() }
        send(.finish)
    }

    func dismissSummary() {
        update { $0.dismissSummary() }
    }

    /// The Start launcher on the watch face opened the app: show the idle
    /// picker (a finished walk's summary steps aside; a live session stays
    /// on screen). It starts nothing.
    func openedFromStartLauncher() {
        if display.screen == .summary { dismissSummary() }
    }

    // MARK: - Background delivery

    /// `.backgroundTask(.watchConnectivity)`: the phone sent a context or a
    /// complication update while the app was not running. The data arrives
    /// through the delegate; per Apple's docs the task ends only once the
    /// session is activated and `hasContentPending` is false (bounded here).
    func finishBackgroundDelivery() async {
        activate()
        let deadline = ContinuousClock.now.advanced(by: .seconds(10))
        let session = WCSession.default
        while ContinuousClock.now < deadline,
              session.activationState != .activated || session.hasContentPending {
            try? await Task.sleep(for: .milliseconds(200))
        }
    }

    // MARK: - Sending

    /// How often the watch asks for the phone's state while it is out of
    /// reach or a command went unanswered (a request for state changes
    /// nothing on the phone).
    private static let recoveryInterval: Duration = .seconds(10)
    @ObservationIgnored private var pendingCommand: UUID?
    @ObservationIgnored private var recoveryTask: Task<Void, Never>?

    /// `sendMessage` with a reply, or nothing: a command the phone cannot
    /// get now is dropped, never queued to run later.
    private func send(_ command: WatchCommand) {
        let session = WCSession.default
        guard session.activationState == .activated, session.isReachable else {
            update { $0.cannotSend(command) }
            recoverIfNeeded()
            return
        }
        let id = UUID()
        if command != .requestState {
            isSending = true
            pendingCommand = id
            // No reply in time: stop waiting, say so, and let the person
            // try again. A reply after this still shows the phone's state.
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(WatchRemoteLink.replyTimeout))
                guard let self, self.pendingCommand == id else { return }
                self.pendingCommand = nil
                self.isSending = false
                self.update { $0.noAnswer(to: command) }
                self.recoverIfNeeded()
            }
        }
        session.sendMessage(WatchWire.encode(command), replyHandler: { @Sendable message in
            let reply = WatchWire.decode(WatchReply.self, from: message)
            // The reply to a request for state carries the glance too.
            WatchGlanceStore.receive(WatchGlanceWire.decode(from: message))
            Task { @MainActor in self.received(reply, to: command, id: id) }
        }, errorHandler: { @Sendable _ in
            Task { @MainActor in self.failed(command, id: id) }
        })
    }

    private func finishedWaiting(for command: WatchCommand, id: UUID) {
        guard command != .requestState else { return }
        if pendingCommand == id { pendingCommand = nil }
        isSending = pendingCommand != nil
    }

    private func received(_ reply: WatchReply?, to command: WatchCommand, id: UUID) {
        finishedWaiting(for: command, id: id)
        handle(update { $0.replied(reply, to: command, now: Date()) })
        recoverIfNeeded()
    }

    private func failed(_ command: WatchCommand, id: UUID) {
        finishedWaiting(for: command, id: id)
        update { $0.noAnswer(to: command) }
        recoverIfNeeded()
    }

    /// While a notice is up, or a stale context waits for the real state
    /// (`WatchRemoteLink.needsRecovery`), asks for the state now and then
    /// until the phone answers (on a watch the system also reports the link coming
    /// back: `sessionReachabilityDidChange`). Stops once nothing is wrong.
    private func recoverIfNeeded() {
        guard link.needsRecovery else {
            recoveryTask?.cancel()
            recoveryTask = nil
            return
        }
        guard recoveryTask == nil else { return }
        recoveryTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: Self.recoveryInterval)
                guard let self, self.link.needsRecovery else {
                    self?.recoveryTask = nil
                    return
                }
                if WCSession.default.isReachable { self.send(.requestState) }
            }
        }
    }

    // MARK: - Wrist taps

    private func play(_ taps: [WatchHapticEvent]) {
        guard let tap = taps.last else { return }
        let device = WKInterfaceDevice.current()
        switch tap {
        case .paused:   device.play(.stop)
        case .resumed:  device.play(.start)
        case .finished: device.play(.success)
        case .marker:   device.play(.notification)
        }
    }

    #if DEBUG
    /// Debug builds press a button when a Darwin notification
    /// `wkt.watch.<start-walking|start-running|start-cycling|start-stationary|
    /// pause|resume|finish|done>` arrives, so paired simulators can be driven from
    /// the command line (`xcrun simctl spawn <watch> notifyutil -p
    /// wkt.watch.pause`); the watch simulator takes no scripted taps.
    /// Compiled out of release.
    static let debugCommands = ["start-walking", "start-running", "start-cycling", "start-stationary",
                                "pause", "resume", "finish", "done", "race"]

    private func listenForDebugCommands() {
        let center = CFNotificationCenterGetDarwinNotifyCenter()
        let observer = Unmanaged.passUnretained(self).toOpaque()
        for word in Self.debugCommands {
            CFNotificationCenterAddObserver(center, observer, { _, observer, name, _, _ in
                guard let observer, let name = name?.rawValue as String? else { return }
                let model = Unmanaged<WatchSessionModel>.fromOpaque(observer).takeUnretainedValue()
                let word = String(name.dropFirst("wkt.watch.".count))
                Task { @MainActor in model.pressForDebugCommand(word) }
            }, "wkt.watch.\(word)" as CFString, nil, .deliverImmediately)
        }
    }

    private func pressForDebugCommand(_ word: String) {
        switch word {
        case "pause", "resume": togglePause()
        case "finish": finish()
        case "done": dismissSummary()
        // As the Race complication's tap: scroll to the Race row (feat/races-watch).
        case "race": WatchRaceModel.shared.openedFromComplication()
        default:
            guard word.hasPrefix("start-"),
                  let activity = WatchActivity(rawValue: String(word.dropFirst("start-".count))) else { return }
            selectedActivity = activity
            start()
        }
    }
    #endif

    /// Seeds reachability from the session: reachable now, or unknown for
    /// a moment (the link to the phone can come up just after activation;
    /// `sessionReachabilityDidChange` says so). Still unknown after that,
    /// and the session says not reachable: the phone is out of reach.
    fileprivate func activated(reachable: Bool) {
        update { $0.activated(reachable: reachable) }
        requestState()
        guard !reachable else { return }
        Task { [weak self] in
            try? await Task.sleep(for: Self.reachabilityGrace)
            guard let self else { return }
            self.update { $0.activationGraceEnded(sessionReachable: WCSession.default.isReachable) }
            self.recoverIfNeeded()
        }
    }

    private static let reachabilityGrace: Duration = .seconds(3)

    /// A context from the phone: it clears the notices. A glance-only
    /// change carries the same walk state again, possibly older than a
    /// reply already shown: skipped.
    fileprivate func contextArrived(_ state: WatchWalkState?) {
        handle(update { $0.context(state, delivered: true, now: Date()) })
        recoverIfNeeded()
    }

    fileprivate func reachabilityChanged(_ reachable: Bool) {
        handle(update { $0.reachabilityChanged(reachable) })
        recoverIfNeeded()
    }
}

extension WatchSessionModel: WCSessionDelegate {
    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState,
                             error: Error?) {
        let reachable = session.isReachable
        Task { @MainActor in self.activated(reachable: reachable) }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        // One context carries both: the walk state and the glance.
        WatchGlanceStore.receive(WatchGlanceWire.decode(from: applicationContext))
        let state = WatchWire.decode(WatchWalkState.self, from: applicationContext)
        Task { @MainActor in self.contextArrived(state) }
    }

    /// A complication update (`transferCurrentComplicationUserInfo`).
    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any]) {
        WatchGlanceStore.receive(WatchGlanceWire.decode(from: userInfo))
    }

    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        let reachable = session.isReachable
        Task { @MainActor in self.reachabilityChanged(reachable) }
    }
}

// MARK: - The complications' copy (feat/watch-complications)

/// Keeps the newest glance from the phone in the watch's App Group, where
/// the widget extension reads it, and asks the complications to redraw.
/// The rules (newest by `madeAt`) are `WatchGlanceStorage`'s, in the shared
/// WatchGlance.swift.
nonisolated enum WatchGlanceStore {
    static func receive(_ snapshot: WatchGlanceSnapshot?) {
        guard let snapshot, WatchGlanceStorage.save(snapshot, to: AppGroup.defaults) else { return }
        WidgetCenter.shared.reloadAllTimelines()
        Task { @MainActor in WatchRaceModel.shared.reload() }
    }
}
