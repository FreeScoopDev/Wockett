import Foundation

// MARK: - The Apple Watch walk remote's messages (feat/watch-walk-remote)
//
// Compiled into the iPhone app and the Watch app (a root file, like
// AppGroup.swift), so both sides read and write the same types and no key is
// typed twice. The phone owns every session: the watch sends commands and
// shows the state the phone sends back. Everything the watch decides from
// that state (what to show, when to tap the wrist) lives here too, so the
// app's unit tests cover it; the watch views only draw it.
//
// Foundation only: this file builds for watchOS. `nonisolated` because the
// app target defaults to the main actor and WatchConnectivity calls back on
// a background queue.

/// The four activities, with `ActivityMode`'s raw values (that type lives in
/// the iPhone app). `WatchBridge.mode(for:)` maps between them.
nonisolated enum WatchActivity: String, Codable, CaseIterable, Sendable {
    case walking, running, cycling, stationary

    /// Lowercase noun: "walk", "run", "ride", "indoor walk".
    var noun: String {
        switch self {
        case .walking:    return "walk"
        case .running:    return "run"
        case .cycling:    return "ride"
        case .stationary: return "indoor walk"
        }
    }

    /// Sentence-case noun for a title: "Walk", "Indoor walk".
    var title: String { noun.prefix(1).uppercased() + noun.dropFirst() }

    /// The picker row's short name.
    var displayName: String {
        switch self {
        case .walking:    return "Walk"
        case .running:    return "Run"
        case .cycling:    return "Ride"
        case .stationary: return "Indoor"
        }
    }

    /// A ride shows speed; a walk or run shows pace; indoor shows neither.
    var showsSpeed: Bool { self == .cycling }
    var showsPace: Bool { self == .walking || self == .running }
}

/// What the watch asks the phone to do. Sent with `sendMessage` and a reply
/// handler only: a command is never queued for later delivery.
nonisolated enum WatchCommand: Codable, Equatable, Sendable {
    case start(WatchActivity)
    case pause
    case resume
    case finish
    case requestState
}

nonisolated enum WatchWalkPhase: String, Codable, CaseIterable, Sendable {
    case idle, running, paused, ended
}

/// What the phone saved, for the watch's summary.
nonisolated struct WatchWalkSummary: Codable, Equatable, Sendable {
    var distanceMeters: Double
    /// Time moving: the walk's elapsed time without its pauses.
    var movingSeconds: TimeInterval
}

/// Why the phone could not finish a session the watch asked it to.
nonisolated enum WatchFinishFailure: String, Codable, Sendable {
    /// Walk History's write failed: nothing was discarded, the session is
    /// paused on the phone, which asks what to do.
    case notSaved
    /// A reason a later phone sends that this build does not know. Decoded
    /// as this rather than failing the whole state.
    case unknown

    init(from decoder: Decoder) throws {
        let raw = try? decoder.singleValueContainer().decode(String.self)
        self = raw.flatMap(WatchFinishFailure.init(rawValue:)) ?? .unknown
    }

    /// The watch's notice: only what is known to be true.
    var text: String {
        switch self {
        case .notSaved: return "Couldn't save. Finish on your iPhone."
        case .unknown:  return "Finish on your iPhone."
        }
    }
}

/// A walk the phone finished and saved, as the summary screen shows it. It
/// rides in every state the phone sends after the save (application context
/// and replies), so it reaches the watch even when Finish's reply does not.
nonisolated struct WatchFinishedWalk: Codable, Equatable, Sendable {
    var mode: WatchActivity
    var noun: String?
    var title: String?
    /// The session's start: which walk this is (the watch's live state
    /// carries the same date).
    var startDate: Date
    /// When the phone saved it (the phone's clock).
    var finishedAt: Date
    var usesMiles: Bool
    var summary: WatchWalkSummary

    /// The ended state the summary screen draws.
    var endedState: WatchWalkState {
        var state = WatchWalkState(mode: mode, phase: .ended, usesMiles: usesMiles)
        state.startDate = startDate
        state.distanceMeters = summary.distanceMeters
        state.summary = summary
        state.noun = noun
        state.title = title
        return state
    }

    /// Seconds since it was saved; a phone clock a little ahead counts as 0.
    func age(now: Date) -> TimeInterval { max(0, now.timeIntervalSince(finishedAt)) }
}

/// The phone's walk as the watch shows it.
nonisolated struct WatchWalkState: Codable, Equatable, Sendable {
    var mode: WatchActivity
    var phase: WatchWalkPhase
    /// When the session began; nil while idle.
    var startDate: Date?
    /// Time paused so far, a pause in progress included (as the Live
    /// Activity sends it), so the watch's timer is
    /// `startDate + pausedDuration ... pauseTime: pausedAt`.
    var pausedDuration: TimeInterval = 0
    /// When this state was made, while paused: the timer's frozen end.
    var pausedAt: Date?
    /// Nil when the phone has no distance (an indoor walk before steps).
    var distanceMeters: Double?
    var currentPaceSecsPerKm: Double?
    var averagePaceSecsPerKm: Double?
    /// A ride's average speed, metres per second.
    var averageSpeedMetersPerSecond: Double?
    /// The person's unit: miles in the US, kilometres elsewhere.
    var usesMiles: Bool
    /// Whether the watch may pause and finish this session. False for an
    /// indoor walk, which has no pause and finishes on the phone.
    var controllable: Bool = true
    /// Set when `phase` is `.ended`.
    var summary: WatchWalkSummary?
    /// What the phone calls this session (`SessionWording`): "hike",
    /// "run", "walk" (an indoor walk too). The watch says these words; `mode` is only
    /// for its icon. Nil from a sender that did not set them.
    var noun: String?
    /// The sentence-case name: "Hike", "Walk", "Indoor walk".
    var title: String?
    /// When the phone sent this state (the phone's clock). The watch does
    /// not show a live state older than `WatchRemoteLink.staleStateAge` as
    /// running. Nil from a sender before this field (1.20): of unknown age.
    var sentAt: Date?
    /// The last walk the phone finished and saved, so a watch whose Finish
    /// reply was lost (or whose walk was finished on the phone) still shows
    /// its summary. Nil from a sender before this field, or before any save.
    var lastFinished: WatchFinishedWalk?
    /// Set only in Finish's reply when the phone could not save: the
    /// session is still there, to finish on the phone.
    var finishFailure: WatchFinishFailure?

    static func idle(usesMiles: Bool) -> WatchWalkState {
        WatchWalkState(mode: .walking, phase: .idle, usesMiles: usesMiles)
    }

    var isLive: Bool { phase == .running || phase == .paused }

    /// The phone's noun, or the activity's when it sent none.
    var shownNoun: String { noun ?? mode.noun }
    /// The phone's title, or the activity's when it sent none.
    var shownTitle: String { title ?? mode.title }

    /// The start the elapsed-time text counts from: pauses moved out of it.
    var timerStart: Date? { startDate.map { $0.addingTimeInterval(pausedDuration) } }
}

/// The phone's answer to a command.
nonisolated enum WatchReply: Codable, Equatable, Sendable {
    /// The state after acting (or the current one for `requestState`).
    case state(WatchWalkState)
    /// The phone cannot start a session that tracks from here (it is not in
    /// front, or location is off): "Open Wockett on your iPhone to start."
    case needsPhone
    /// Pause, resume or finish with nothing running.
    case noActiveSession
    /// Start was accepted, but the phone did not begin the session in time
    /// (a question on its screen, say): "Your iPhone didn't start it."
    case notStarted
}

// MARK: - Wire format

/// WatchConnectivity carries property-list dictionaries. Each message is one
/// JSON blob under one key, so the Codable types above are the only schema.
nonisolated enum WatchWire {
    static let key = "wockett.watch.v1"

    static func encode<T: Encodable>(_ value: T) -> [String: Any] {
        guard let data = try? JSONEncoder().encode(value) else { return [:] }
        return [key: data]
    }

    static func decode<T: Decodable>(_ type: T.Type, from message: [String: Any]) -> T? {
        guard let data = message[key] as? Data else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
}

/// The one application context the phone sends. Each update replaces the
/// last whole dictionary, so it carries both the walk state (`WatchWire.key`)
/// and the glance snapshot (`WatchGlanceWire.key`), and setting one keeps the
/// other. Anything else in a context it starts from is dropped.
nonisolated struct WatchApplicationContext {
    private(set) var dictionary: [String: Any] = [:]

    init(_ existing: [String: Any] = [:]) {
        for key in [WatchWire.key, WatchGlanceWire.key] {
            if let value = existing[key] { dictionary[key] = value }
        }
    }

    mutating func set(_ state: WatchWalkState) {
        dictionary.merge(WatchWire.encode(state)) { _, new in new }
    }

    mutating func set(_ glance: WatchGlanceSnapshot) {
        dictionary.merge(WatchGlanceWire.payload(glance)) { _, new in new }
    }
}

/// The watch's filter for the walk state in an application context. The
/// phone sends a new context whenever the glance changes, and it carries the
/// last walk state again, unchanged. That state can be older than a reply
/// the watch already shows (a request for state answered in between), so
/// showing it again would step the distance back and tap a km or mile marker
/// twice. Only a walk state that differs from the last one read from a
/// context is new. Pure, for the tests.
nonisolated struct WatchContextWalkState: Sendable {
    private var last: WatchWalkState?

    /// The context's walk state if it is new, nil if it has none or the same
    /// one as the last context.
    mutating func fresh(from context: [String: Any]) -> WatchWalkState? {
        fresh(WatchWire.decode(WatchWalkState.self, from: context))
    }

    /// The same, for a walk state already decoded from a context.
    mutating func fresh(_ state: WatchWalkState?) -> WatchWalkState? {
        guard let state, state != last else { return nil }
        last = state
        return state
    }
}

// MARK: - How often the phone sends

/// The phone sends its state on every phase change, and at most every
/// `minimumInterval` while only the distance changes, so a long walk does
/// not flood the link. Pure, for the tests.
nonisolated struct WatchSendThrottle: Equatable {
    static let minimumInterval: TimeInterval = 5

    enum Decision: Equatable {
        case sendNow
        /// Distance moved inside the interval: send at this time.
        case sendAt(Date)
        case skip
    }

    private(set) var lastSent: WatchWalkState?
    private(set) var lastSentAt: Date?

    func decide(_ state: WatchWalkState, now: Date) -> Decision {
        guard let last = lastSent, let at = lastSentAt else { return .sendNow }
        if last.phase != state.phase || last.mode != state.mode
            || last.controllable != state.controllable || last.usesMiles != state.usesMiles
            || last.startDate != state.startDate || last.noun != state.noun
            || last.lastFinished != state.lastFinished {
            return .sendNow
        }
        guard Self.metres(last.distanceMeters) != Self.metres(state.distanceMeters) else { return .skip }
        let due = at.addingTimeInterval(Self.minimumInterval)
        return now >= due ? .sendNow : .sendAt(due)
    }

    mutating func didSend(_ state: WatchWalkState, at now: Date) {
        lastSent = state
        lastSentAt = now
    }

    /// Whole metres: GPS noise below a metre is not a change worth sending.
    private static func metres(_ value: Double?) -> Int? { value.map { Int($0.rounded(.down)) } }
}

// MARK: - What the watch shows

nonisolated enum WatchWalkFormat {
    static let metresPerMile = 1609.344

    /// "1.25 mi" or "2.01 km".
    static func distance(_ meters: Double, usesMiles: Bool) -> String {
        let value = max(0, meters) / (usesMiles ? metresPerMile : 1000)
        return String(format: "%.2f %@", value, usesMiles ? "mi" : "km")
    }

    /// "9:12 /mi" or "5:43 /km"; "--:--" without one.
    static func pace(secsPerKm: Double?, usesMiles: Bool) -> String {
        guard let secsPerKm, secsPerKm.isFinite, secsPerKm > 0 else { return "--:--" }
        let total = Int((usesMiles ? secsPerKm * metresPerMile / 1000 : secsPerKm).rounded())
        return String(format: "%d:%02d /%@", total / 60, total % 60, usesMiles ? "mi" : "km")
    }

    /// "12.4 mph" or "19.9 km/h"; "--" without one.
    static func speed(metersPerSecond: Double?, usesMiles: Bool) -> String {
        guard let mps = metersPerSecond, mps.isFinite, mps > 0 else { return "--" }
        let perHour = mps * 3600 / (usesMiles ? metresPerMile : 1000)
        return String(format: "%.1f %@", perHour, usesMiles ? "mph" : "km/h")
    }

    /// "42:07" or "1:02:07".
    static func duration(_ seconds: TimeInterval) -> String {
        let s = max(0, Int(seconds.rounded()))
        return s >= 3600
            ? String(format: "%d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60)
            : String(format: "%d:%02d", s / 60, s % 60)
    }
}

// MARK: - Wrist taps

/// A tap on the wrist while the watch app is open.
nonisolated enum WatchHapticEvent: Equatable, Sendable {
    case paused, resumed, finished
    /// The walk passed a whole mile or kilometre (the count passed).
    case marker(Int)
}

nonisolated enum WatchHaptics {
    /// What changed between the state the watch had and the one it got.
    /// Nothing for a first state (opening the app mid-walk taps nothing).
    static func events(from old: WatchWalkState?, to new: WatchWalkState) -> [WatchHapticEvent] {
        guard let old else { return [] }
        var events: [WatchHapticEvent] = []
        switch (old.phase, new.phase) {
        case (.running, .paused): events.append(.paused)
        case (.paused, .running): events.append(.resumed)
        // Ended on the phone with no summary (the Live Activity's End, the
        // mini tile) arrives as idle: still a finish.
        case (.running, .ended), (.paused, .ended), (.running, .idle), (.paused, .idle):
            events.append(.finished)
        default: break
        }
        // Markers only within one session, never from an old walk's distance.
        if old.isLive, new.isLive, old.startDate == new.startDate,
           let before = old.distanceMeters, let after = new.distanceMeters {
            let unit = new.usesMiles ? WatchWalkFormat.metresPerMile : 1000
            let passed = Int(after / unit)
            if passed > Int(before / unit), passed > 0 { events.append(.marker(passed)) }
        }
        return events
    }
}

// MARK: - The watch's screen

/// What the watch remembers across launches about summaries, so a finished
/// walk's summary is shown once: after Done (or once shown) it never comes
/// back, and only a walk this watch showed live gets one. Kept by
/// `WatchSessionModel` in the watch's standard defaults.
nonisolated struct WatchSummaryMemory: Codable, Equatable, Sendable {
    /// The start of the last live session this watch showed.
    var lastLiveStart: Date?
    /// The start of the last finished walk whose summary was shown.
    var shownFinish: Date?

    static let defaultsKey = "watch.summaryMemory"

    static func load(from defaults: UserDefaults) -> WatchSummaryMemory {
        guard let data = defaults.data(forKey: defaultsKey),
              let memory = try? JSONDecoder().decode(WatchSummaryMemory.self, from: data) else { return .init() }
        return memory
    }

    func save(to defaults: UserDefaults) {
        guard let data = try? JSONEncoder().encode(self) else { return }
        defaults.set(data, forKey: Self.defaultsKey)
    }
}

/// What the watch shows, worked out from what the phone has sent and what
/// the watch is waiting for. `WatchRemoteLink` holds one and the views
/// draw it; the rules are here so the app's tests cover them.
nonisolated struct WatchRemoteDisplay: Equatable, Sendable {
    enum Screen: Equatable, Sendable { case idle, starting, live, summary }

    /// How long after the phone saved a walk its summary may still appear
    /// (from the application context, say after the app was relaunched).
    static let summaryMaxAge: TimeInterval = 15 * 60

    /// The latest state from the phone (application context or a reply).
    private(set) var state: WatchWalkState?
    /// Start was sent and the phone has not shown a running session yet.
    private(set) var isStarting = false
    /// Finish was sent and its reply has not come.
    private(set) var isFinishing = false
    /// The ended walk the summary shows until Done.
    private(set) var summary: WatchWalkState?
    /// The phone could not start: "Open Wockett on your iPhone to start."
    private(set) var needsPhone = false
    /// The phone took Start but did not begin a session in time.
    private(set) var notStarted = false
    /// Finish reached the phone but it could not finish (save) the session:
    /// it is still there, paused, to finish on the phone.
    private(set) var finishProblem: WatchFinishFailure?
    private var notSavedSession: Date?
    var finishNotSaved: Bool { finishProblem != nil }
    /// Kept across launches (`WatchSummaryMemory`).
    private(set) var memory: WatchSummaryMemory
    /// The start date of the session the watch last tapped "finished" for.
    /// A watch Finish reaches the watch twice or three times (the idle
    /// context, its finished walk and Finish's own reply), in any order;
    /// this keeps it to one tap.
    private var finishTappedFor: Date?
    /// The start date of the last live session this watch saw in this run.
    private var lastLiveStart: Date?

    init(memory: WatchSummaryMemory = WatchSummaryMemory()) {
        self.memory = memory
    }

    var screen: Screen {
        if summary != nil { return .summary }
        if state?.isLive == true { return .live }
        return isStarting ? .starting : .idle
    }

    /// A new state from the phone. Returns the wrist taps it calls for.
    mutating func receive(_ new: WatchWalkState, now: Date = Date()) -> [WatchHapticEvent] {
        // A walk that goes live again (resumed after the phone relaunched)
        // gets its own finish tap later.
        if new.isLive, state?.isLive != true { finishTappedFor = nil }
        var taps = finishOnce(WatchHaptics.events(from: state, to: new), session: state?.startDate)
        if new.isLive {
            lastLiveStart = new.startDate
            memory.lastLiveStart = new.startDate
        }
        // An ended walk is shown only if this watch saw it running: an old
        // application context read at launch is not a walk just finished.
        if new.phase == .ended, new.summary != nil, state?.isLive == true {
            show(new)
        }
        if new.isLive {
            isStarting = false
            needsPhone = false
            notStarted = false
            summary = nil
        }
        // "Couldn't save" lasts while that session waits, paused, on the phone.
        if finishNotSaved, !(new.phase == .paused && new.startDate == notSavedSession) {
            finishProblem = nil
            notSavedSession = nil
        }
        state = new
        if let finished = new.lastFinished { taps += offer(finished, now: now) }
        return taps
    }

    /// The phone's last finished walk, from a state it sent. Shown once, and
    /// only for the session this watch showed live (or while Finish waits
    /// for its reply), and only while recent.
    private mutating func offer(_ finished: WatchFinishedWalk, now: Date) -> [WatchHapticEvent] {
        guard state?.isLive != true,
              summary?.startDate != finished.startDate,
              memory.shownFinish != finished.startDate,
              finished.age(now: now) <= Self.summaryMaxAge else { return [] }
        let sawItLive = lastLiveStart == finished.startDate
        guard isFinishing || sawItLive || memory.lastLiveStart == finished.startDate else { return [] }
        show(finished.endedState)
        // A summary found at launch is not a walk finished just now: no tap.
        return isFinishing || sawItLive ? finishOnce([.finished], session: finished.startDate) : []
    }

    private mutating func show(_ ended: WatchWalkState) {
        summary = ended
        if let start = ended.startDate { memory.shownFinish = start }
    }

    /// Drops a second "finished" tap for a session that already had one.
    private mutating func finishOnce(_ taps: [WatchHapticEvent], session: Date?) -> [WatchHapticEvent] {
        guard taps.contains(.finished) else { return taps }
        if let session, session == finishTappedFor {
            return taps.filter { $0 != .finished }
        }
        finishTappedFor = session
        return taps
    }

    /// Start was pressed.
    mutating func beginStart() {
        isStarting = true
        needsPhone = false
        notStarted = false
        summary = nil
    }

    /// Finish was confirmed and sent.
    mutating func beginFinish() {
        isFinishing = true
        finishProblem = nil
        notSavedSession = nil
    }

    /// The phone's answer to a command. Returns the wrist taps it calls for.
    mutating func receive(reply: WatchReply, to command: WatchCommand, now: Date = Date()) -> [WatchHapticEvent] {
        if command == .finish { isFinishing = false }
        switch reply {
        case .state(let new):
            // Finish's own reply shows the summary even if the watch never
            // got the running state (it opened after the last update).
            if command == .finish, new.phase == .ended, new.summary != nil {
                let taps = state?.isLive == true
                    ? receive(new, now: now)
                    : finishOnce([.finished], session: new.startDate ?? lastLiveStart)
                if summary != nil, summary?.startDate == new.startDate {
                    summary = new
                } else if new.startDate == nil || new.startDate != memory.shownFinish {
                    // Not if the context already showed it and Done was pressed.
                    show(new)
                }
                return taps
            }
            let taps = receive(new, now: now)
            if command == .finish, let failure = new.finishFailure, new.isLive {
                finishProblem = failure
                notSavedSession = new.startDate
            }
            return taps
        case .needsPhone:
            if case .start = command {
                isStarting = false
                needsPhone = true
            }
            return []
        case .notStarted:
            if case .start = command, state?.isLive != true {
                isStarting = false
                notStarted = true
            }
            return []
        case .noActiveSession:
            isStarting = false
            if let state { _ = receive(.idle(usesMiles: state.usesMiles), now: now) }
            return []
        }
    }

    /// The command got no answer, or Start waited too long. What the watch
    /// already shows stays.
    mutating func commandFailed() {
        isStarting = false
        isFinishing = false
    }

    /// The live state on screen is known to be out of date (a newer one
    /// arrived too old to show): forget it, with no tap, so no old timer
    /// keeps counting. The phone's answer brings the walk back.
    mutating func dropLiveState() {
        guard state?.isLive == true else { return }
        state = nil
        finishProblem = nil
        notSavedSession = nil
    }

    /// Done on the summary.
    mutating func dismissSummary() {
        summary = nil
    }

    /// The last state is kept while the phone is out of reach; only the
    /// buttons change (disabled), and a notice says so.
    static func controlsEnabled(state: WatchWalkState?, isReachable: Bool) -> Bool {
        isReachable && (state?.controllable ?? true)
    }
}

// MARK: - The link's notices

/// A notice about the link to the phone, at most one at a time.
nonisolated enum WatchLinkNotice: Equatable, Sendable {
    /// `WCSession` says the phone is out of reach.
    case outOfReach
    /// A command got an error, a reply that did not decode, or no reply in
    /// `WatchRemoteLink.replyTimeout`: the phone may be there, it did not answer.
    case noReply

    var text: String {
        switch self {
        case .outOfReach: return "iPhone not reachable"
        case .noReply:    return "No answer from your iPhone. Try again."
        }
    }
}

/// What the watch knows about the link. "Not reachable" comes only from
/// `WCSession`; a command that got no answer is a separate notice. Anything
/// heard from the phone clears both.
nonisolated struct WatchLinkNotices: Equatable, Sendable {
    /// Nil until known: a cold launch says nothing before it knows.
    private(set) var reachable: Bool?
    private(set) var noReply = false

    /// The notice to show: out of reach first, it says more.
    var shown: WatchLinkNotice? {
        if reachable == false { return .outOfReach }
        return noReply ? .noReply : nil
    }

    /// Whether the watch should keep asking for the phone's state.
    var needsRecovery: Bool { reachable == false || noReply }

    /// What `WCSession` says about reachability.
    mutating func session(reachable: Bool) {
        self.reachable = reachable
    }

    /// A reply arrived: `sendMessage` only answers while the phone is in
    /// reach, so this one does say it is.
    mutating func heardFromPhone() {
        reachable = true
        noReply = false
    }

    /// A context arrived. It clears both notices, but says nothing about
    /// reach now (one queued before launch arrives with the phone away), so
    /// reachability goes back to unknown, never to reachable: only
    /// `WCSession` says that.
    mutating func contextArrived() {
        if reachable == false { reachable = nil }
        noReply = false
    }

    mutating func gotNoReply() {
        noReply = true
    }
}

// MARK: - The watch's connection decisions

/// Everything the watch decides about its link to the phone, without
/// `WCSession`: what each context, reply, error, timeout and reachability
/// change does to the screen, the notices and the wrist. `WatchSessionModel`
/// only moves messages and calls these; the app's unit tests cover them.
nonisolated struct WatchRemoteLink: Equatable, Sendable {
    /// A live state older than this when it arrives is not shown as
    /// running: the watch asks the phone for its state instead. Long enough
    /// for a context that is merely late, short against an old walk.
    static let staleStateAge: TimeInterval = 2 * 60
    /// How long a command waits for the phone's reply before the watch says
    /// there was no answer. Longer than the phone's 5 s wait for a walk to
    /// start.
    static let replyTimeout: TimeInterval = 10

    /// What a message did besides changing the screen.
    struct Outcome: Equatable, Sendable {
        var taps: [WatchHapticEvent] = []
        /// Ask the phone for its current state.
        var askForState = false
    }

    private(set) var display: WatchRemoteDisplay
    private(set) var notices = WatchLinkNotices()
    /// A context was too old to show and the phone has not answered the
    /// request for state since: keep asking (quietly) until it does.
    private(set) var awaitingState = false
    /// Skips a context whose walk state the watch already had from a context.
    private var contexts = WatchContextWalkState()

    init(memory: WatchSummaryMemory = WatchSummaryMemory()) {
        display = WatchRemoteDisplay(memory: memory)
    }

    static func == (lhs: WatchRemoteLink, rhs: WatchRemoteLink) -> Bool {
        lhs.display == rhs.display && lhs.notices == rhs.notices && lhs.awaitingState == rhs.awaitingState
    }

    /// Whether the watch should keep asking the phone for its state: a
    /// notice is up, or a stale context still waits for the real state.
    var needsRecovery: Bool { notices.needsRecovery || awaitingState }

    /// Whether a state is too old to show as running. A state with no
    /// `sentAt` (a 1.20 phone) is of unknown age: stale if live.
    static func isStale(_ state: WatchWalkState, now: Date) -> Bool {
        guard state.isLive else { return false }
        guard let sentAt = state.sentAt else { return true }
        return now.timeIntervalSince(sentAt) > staleStateAge
    }

    var controlsEnabled: Bool {
        WatchRemoteDisplay.controlsEnabled(state: display.state, isReachable: notices.reachable != false)
    }

    // MARK: From the phone

    /// An application context. `delivered` is true when the session just
    /// delivered it, false for the last one read again at launch (heard
    /// before, so it says nothing about the link now).
    mutating func context(_ state: WatchWalkState?, delivered: Bool, now: Date) -> Outcome {
        if delivered { notices.contextArrived() }
        guard let state = contexts.fresh(state) else { return Outcome() }
        if Self.isStale(state, now: now) {
            // Not shown as running. A live state on screen that is older
            // than this one is out of date too: it goes, rather than keep
            // ticking. The idle picker shows until the phone answers.
            if let shown = display.state, shown.isLive, let newer = state.sentAt,
               shown.sentAt.map({ $0 < newer }) ?? true {
                display.dropLiveState()
            }
            awaitingState = true
            return Outcome(askForState: true)
        }
        awaitingState = false
        return Outcome(taps: display.receive(state, now: now))
    }

    /// The phone's reply to a command; nil when it did not decode.
    mutating func replied(_ reply: WatchReply?, to command: WatchCommand, now: Date) -> Outcome {
        guard let reply else {
            noAnswer(to: command)
            return Outcome()
        }
        notices.heardFromPhone()
        if case .state = reply { awaitingState = false }
        return Outcome(taps: display.receive(reply: reply, to: command, now: now))
    }

    /// `sendMessage`'s error handler ran, or the reply did not come within
    /// `replyTimeout`. A request for state the person did not press stays
    /// quiet (one a stale context sent is asked again: `needsRecovery`).
    /// Nothing the watch shows is taken away.
    mutating func noAnswer(to command: WatchCommand) {
        guard command != .requestState else { return }
        notices.gotNoReply()
        display.commandFailed()
    }

    // MARK: From WCSession

    /// The session finished activating.
    mutating func activated(reachable: Bool) {
        if reachable { notices.session(reachable: true) }
    }

    /// Still unknown a moment after activation, and the session says the
    /// phone is not reachable: it is out of reach.
    mutating func activationGraceEnded(sessionReachable: Bool) {
        if notices.reachable == nil, !sessionReachable { notices.session(reachable: false) }
    }

    /// `sessionReachabilityDidChange`.
    mutating func reachabilityChanged(_ reachable: Bool) -> Outcome {
        let was = notices.reachable
        notices.session(reachable: reachable)
        return Outcome(askForState: reachable && was != true)
    }

    /// A command could not go: the session is not activated or says the
    /// phone is not reachable. A request for state before the link is
    /// known says nothing; a command the person pressed says why.
    mutating func cannotSend(_ command: WatchCommand) {
        if command == .requestState, notices.reachable == nil { return }
        notices.session(reachable: false)
        if command != .requestState { display.commandFailed() }
    }

    // MARK: From the person

    mutating func beginStart() { display.beginStart() }
    mutating func beginFinish() { display.beginFinish() }
    mutating func dismissSummary() { display.dismissSummary() }

    /// Start waited too long for a running session.
    mutating func startTimedOut() {
        if display.screen == .starting { display.commandFailed() }
    }
}
