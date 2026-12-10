import CloudKit
import Foundation
import HealthKit

// Races (slice R2): what the race screens run on, and the one refresh they
// share. `RaceSync.refresh` is the screens' wrapper around the environment's
// `RaceSyncCoordinator.syncRace` (the one sync path, background wakes
// included): it adds one in-flight refresh per race, `fresh`, the deadline,
// and turns the coordinator's result into what a screen shows.

/// Everything the race screens need from outside, in one place, so tests and
/// the Debug seed (`RaceDemo`, `-WKTRaceDemo`) hand in fakes.
struct RaceEnvironment {
    var service: RaceServicing
    var steps: RaceStepSource
    var labels: RaceLabelStore
    /// The one sync path: uploads, stored standings, pings. Built on the same
    /// service (the Debug seed and tests give it a notification center that
    /// delivers nothing).
    var coordinator: RaceSyncCoordinator
    /// Whether this account created `race`.
    var isMyRace: (Race) -> Bool
    /// The name this phone races under, for the join screen; nil before one is known.
    var myName: () -> String?
    /// Marks a record deleted so every list drops it at once.
    var markDeleted: (CKRecord.ID) -> Void
    /// Sends the creator's "please delete" request.
    var requestDeletion: (Race, Int) async -> ChallengeDeletion.RequestOutcome
    /// Asks for Health step access the way the step ring does (no new type).
    var askHealthAccess: () async -> Void
    var now: () -> Date = Date.init
    var calendar: Calendar = .current
    /// How long one refresh may take before the screen says so.
    var deadline: Duration = .seconds(20)
    /// How `deadline` is waited out, told which bound it is (a test steps
    /// each by hand, and tells them apart by kind, not by start order).
    var sleep: @MainActor (RaceDeadlineKind, Duration) async throws -> Void = { try await Task.sleep(for: $1) }

    @MainActor
    static let live: RaceEnvironment = {
        #if DEBUG
        if let demo = RaceDemo.environmentIfRequested() { return demo }
        #endif
        let moderation = CommunityModerationStore.shared
        let underTests = AppModelContainer.isRunningUnderTests || isWKTUITestMode
        return RaceEnvironment(
            service: RaceService.shared,
            steps: HealthKitRaceStepSource(),
            labels: RaceLabelStore(),
            coordinator: .shared,
            isMyRace: { moderation.isMine($0.author) },
            myName: { CommunityNameService.shared.displayName },
            markDeleted: { moderation.markDeleted($0) },
            requestDeletion: { await RaceDeletion.request($0, others: $1) },
            askHealthAccess: { if !underTests { await RaceHealthAccess.ask() } })
    }()
}

/// Step access, asked for the way the step ring asks: read step count, a type
/// Wockett already reads. iOS shows nothing when it was asked before.
enum RaceHealthAccess {
    static func ask() async {
        guard HKHealthStore.isHealthDataAvailable() else { return }
        try? await HKHealthStore().requestAuthorization(toShare: [], read: [HKQuantityType(.stepCount)])
    }
}

/// One race as last seen: its entries, standings and my own total.
struct RaceRefreshSnapshot {
    let race: Race
    let entries: [RaceEntry]
    let standings: RaceStandings
    /// Nil when this phone isn't racing, before the start, or when Health couldn't be read.
    let myTally: RaceTally?

    init(race: Race, entries: [RaceEntry], standings: RaceStandings, myTally: RaceTally?) {
        self.race = race
        self.entries = entries
        self.standings = standings
        self.myTally = myTally
    }

    init(_ view: RaceSyncView) {
        self.init(race: view.race, entries: view.entries, standings: view.standings, myTally: view.myTally)
    }
}

@MainActor
enum RaceSync {
    /// The refresh running for each race (keyed by service and record name),
    /// with a token so a finished refresh clears only its own slot.
    private static var inFlight: [String: (token: UUID, task: Task<RaceRefreshSnapshot, Error>)] = [:]

    /// Reads my steps, uploads my entry, fetches everyone's, through the
    /// coordinator (which stores the standings and decides pings; none for a
    /// race whose track screen is open, see `beginLooking`). A Health
    /// read that fails skips the upload and still fetches the others; a
    /// CloudKit failure throws, and the caller keeps what it showed before; a
    /// race that is gone throws `RaceSyncError.vanished`. A refresh asked for while one for the same race
    /// is running joins it (pull to refresh, coming to the front and the
    /// Races list can overlap), so overlapping callers read and save once.
    /// Not a lock: a refresh that timed out has freed its slot but may still
    /// be saving when the next one starts.
    ///
    /// `fresh`: the caller just changed something (joined, created, left), so
    /// a refresh that started before the change won't do: wait for it to end,
    /// then run a new one (or join one that started after the change).
    ///
    /// The environment's deadline bounds the shared refresh itself, and the
    /// refresh frees its slot when it ends, timed out included: a hung call
    /// can't make every later refresh join it.
    static func refresh(_ race: Race, env: RaceEnvironment, fresh: Bool = false) async throws -> RaceRefreshSnapshot {
        try await refresh(named: race.recordName, env: env, fresh: fresh)
    }

    static func refresh(named name: String, env: RaceEnvironment, fresh: Bool = false) async throws
        -> RaceRefreshSnapshot {
        let slot = key(name, env)
        if let running = inFlight[slot] {
            if !fresh { return try await running.task.value }
            _ = try? await running.task.value
            // Anything running now started after the caller's change.
            if let newer = inFlight[slot], newer.token != running.token { return try await newer.task.value }
        }
        let token = UUID()
        let task = Task { @MainActor in
            defer { if inFlight[slot]?.token == token { inFlight[slot] = nil } }
            return try await bounded(env, .sharedRefresh) { try await refreshNow(name, env: env) }
        }
        inFlight[slot] = (token, task)
        return try await task.value
    }

    /// Whether a refresh of `race` holds its slot now (for tests).
    static func isRefreshing(_ race: Race, env: RaceEnvironment) -> Bool {
        inFlight[key(race.recordName, env)] != nil
    }

    private static func key(_ name: String, _ env: RaceEnvironment) -> String {
        "\(ObjectIdentifier(env.service).hashValue)/\(name)"
    }

    /// One coordinator sync, as a screen sees it. A background sync of the
    /// same race already running is waited for, then a new one runs (it may
    /// have started before the caller's change). A race this account is no
    /// longer in (left on another phone) is read again as a visitor.
    private static func refreshNow(_ name: String, env: RaceEnvironment) async throws
        -> RaceRefreshSnapshot {
        let now = env.now()
        for _ in 0..<3 {
            switch await env.coordinator.syncRace(named: name, now: now) {
            case .synced(let view), .stepsUnreadable(let view), .upcoming(let view), .notJoined(let view):
                return RaceRefreshSnapshot(view)
            case .vanished:
                throw RaceSyncError.vanished
            case .failed(let error):
                throw error
            case .notRacing:
                continue
            case .busy:
                await env.coordinator.waitForSync(named: name)
                try Task.checkCancellation()
            }
        }
        // Another sync of this race kept starting first: too long for a screen.
        throw RaceSyncError.timedOut
    }

    /// `work`, or `RaceSyncError.timedOut` after the environment's deadline.
    /// `kind` only labels the deadline for `env.sleep`.
    static func bounded<T>(_ env: RaceEnvironment, _ kind: RaceDeadlineKind = .call,
                           _ work: @escaping @MainActor () async throws -> T) async throws -> T {
        let sleep = env.sleep
        guard let value = try await OptimisticVote.withDeadline(env.deadline, sleep: { try await sleep(kind, $0) },
                                                                work) else {
            throw RaceSyncError.timedOut
        }
        return value
    }
}

/// Which bound a `RaceEnvironment.sleep` is waiting out.
enum RaceDeadlineKind: Equatable {
    /// The one shared refresh run in `RaceSync.refresh`.
    case sharedRefresh
    /// Any other single call a screen bounds (load, join, leave, …).
    case call
}

enum RaceSyncError: LocalizedError, Equatable {
    case timedOut
    /// Deleted, cancelled or hidden.
    case vanished

    var errorDescription: String? {
        switch self {
        case .timedOut: RaceWording.timedOut
        case .vanished: RaceWording.missing
        }
    }
}
