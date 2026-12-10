import CloudKit
import Foundation
import HealthKit

// Races (slice R2): what the race screens run on, and the one refresh they
// share. `RaceSync.refresh` reads my steps, uploads my entry and fetches the
// others; it shows nothing and schedules nothing, so the background-sync slice
// can call it as it is.

/// Everything the race screens need from outside, in one place, so tests and
/// the Debug seed (`RaceDemo`, `-WKTRaceDemo`) hand in fakes.
struct RaceEnvironment {
    var service: RaceServicing
    var steps: RaceStepSource
    var labels: RaceLabelStore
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
}

@MainActor
enum RaceSync {
    /// The refresh running for each race (keyed by service and record name),
    /// with a token so a finished refresh clears only its own slot.
    private static var inFlight: [String: (token: UUID, task: Task<RaceRefreshSnapshot, Error>)] = [:]

    /// Reads my steps, uploads my entry, fetches everyone's. No UI, no
    /// notification. A Health read that fails skips the upload and still
    /// fetches the others; a CloudKit failure throws, and the caller keeps
    /// what it showed before. A refresh asked for while one for the same race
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
        let slot = key(race, env)
        if let running = inFlight[slot] {
            if !fresh { return try await running.task.value }
            _ = try? await running.task.value
            // Anything running now started after the caller's change.
            if let newer = inFlight[slot], newer.token != running.token { return try await newer.task.value }
        }
        let token = UUID()
        let task = Task { @MainActor in
            defer { if inFlight[slot]?.token == token { inFlight[slot] = nil } }
            return try await bounded(env, .sharedRefresh) { try await refreshNow(race, env: env) }
        }
        inFlight[slot] = (token, task)
        return try await task.value
    }

    /// Whether a refresh of `race` holds its slot now (for tests).
    static func isRefreshing(_ race: Race, env: RaceEnvironment) -> Bool {
        inFlight[key(race, env)] != nil
    }

    private static func key(_ race: Race, _ env: RaceEnvironment) -> String {
        "\(ObjectIdentifier(env.service).hashValue)/\(race.recordName)"
    }

    private static func refreshNow(_ race: Race, env: RaceEnvironment) async throws -> RaceRefreshSnapshot {
        let now = env.now()
        var tally: RaceTally?
        if env.service.joinedRaceNames.contains(race.recordName), now > race.startDate {
            tally = try? await RaceProgress.myTally(race: race, source: env.steps, now: now)
            if let tally {
                _ = try await env.service.updateMyEntry(in: race, steps: tally.steps, finishedAt: tally.finishedAt,
                                                        syncedAt: now, now: now)
            }
        }
        let entries = try await env.service.fetchEntries(for: race, now: now)
        let standings = RaceStandings.compute(race: race, entries: entries, now: now,
                                              isMine: env.service.isMine)
        return RaceRefreshSnapshot(race: race, entries: entries, standings: standings, myTally: tally)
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
    var errorDescription: String? { RaceWording.timedOut }
}
