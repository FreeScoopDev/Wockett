import SwiftUI
import Combine
import CoreMotion
import HealthKit
import MapKit

// MARK: - Stationary Walk Manager

final class StationaryWalkManager: ObservableObject {
    @Published var steps: Int = 0
    @Published var elapsedSeconds: Int = 0
    @Published var isTracking = false

    private(set) var startDate = Date()
    private let pedometer = CMPedometer()
    private var timer: Timer?
    private var workoutWriter: HealthWorkoutWriter?

    var estimatedDistanceMeters: Double { Double(steps) * 0.762 }

    var distanceText: String {
        let f = MKDistanceFormatter(); f.unitStyle = .abbreviated
        return f.string(fromDistance: max(estimatedDistanceMeters, 0))
    }

    var elapsedText: String {
        let h = elapsedSeconds / 3600
        let m = (elapsedSeconds % 3600) / 60
        let s = elapsedSeconds % 60
        return h > 0
            ? String(format: "%d:%02d:%02d", h, m, s)
            : String(format: "%d:%02d", m, s)
    }

    var cadenceText: String {
        guard elapsedSeconds > 5 else { return "—" }
        let spm = Double(steps) / (Double(elapsedSeconds) / 60.0)
        return String(format: "%.0f spm", spm)
    }

    func start() {
        guard !isTracking, CMPedometer.isStepCountingAvailable() else { return }
        isTracking = true
        startDate  = Date()
        steps      = 0

        pedometer.startUpdates(from: startDate) { [weak self] data, error in
            guard let self, let data, error == nil else { return }
            DispatchQueue.main.async { self.steps = data.numberOfSteps.intValue }
        }

        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            guard let self else { return }
            DispatchQueue.main.async { self.elapsedSeconds = Int(Date().timeIntervalSince(self.startDate)) }
        }

        let capturedStart = startDate
        Task {
            let writer = HealthWorkoutWriter(activityType: .walking, isIndoor: true)
            await writer.start(at: capturedStart)
            DispatchQueue.main.async { self.workoutWriter = writer }
        }
    }

    func stop() {
        guard isTracking else { return }
        isTracking = false
        pedometer.stopUpdates()
        timer?.invalidate()
        timer = nil
    }

    /// A pet's share of an indoor walk, saved as its own entry
    /// (`WalkSession.isPetCreditEntry`: one pet, no time) once the walk is
    /// saved. Nil under 51 steps.
    nonisolated static func petCreditEntry(petId: UUID, name: String, sinceSteps: Int,
                                           currentSteps: Int, start: Date) -> WalkSession? {
        let deltaSteps = max(0, currentSteps - sinceSteps)
        guard deltaSteps > 50 else { return nil }
        return WalkSession(
            id: UUID(), routeName: "\(name)'s Indoor Walk",
            date: start, elapsedTime: 0,
            totalDistance: Double(deltaSteps) * 0.762,
            waypoints: [], lapCount: 1, isLoop: false,
            activePetIds: [petId], activityType: ActivityMode.stationary.rawValue
        )
    }

    /// The Health workout of an indoor walk that was never saved.
    func discardWorkout() {
        workoutWriter?.discard()
        workoutWriter = nil
    }

    /// The walk as Activity History keeps it. No route: an indoor walk has
    /// none (CLAUDE.md, "A walk with no route is an established shape").
    func completedSession() -> WalkSession {
        WalkSession(
            id: UUID(),
            routeName: "Indoor Walk",
            date: startDate,
            elapsedTime: TimeInterval(elapsedSeconds),
            totalDistance: estimatedDistanceMeters,
            waypoints: [],
            lapCount: 1,
            isLoop: false,
            activePetIds: [],
            activityType: ActivityMode.stationary.rawValue,
            steps: steps
        )
    }

    func finishWorkout() async {
        guard let writer = workoutWriter else { return }
        workoutWriter = nil
        await writer.finish(totalDistanceMeters: estimatedDistanceMeters, endDate: Date())
    }
}

// MARK: - Stationary Walk View

struct StationaryWalkView: View {
    @ObservedObject var historyStore: WalkHistoryStore
    var dailyGoal: Int = 10_000
    @EnvironmentObject var petStore: PetStore
    @Environment(\.dismiss) private var dismiss

    @StateObject private var manager = StationaryWalkManager()
    @State private var finished: FinishedIndoorWalk?
    @State private var finishedSaved = false
    @State private var didStart = false
    /// The pets' credit entries for the finished walk, added when it is saved.
    @State private var pendingPetCredit: [WalkSession] = []
    @State private var petActiveSinceSteps: [UUID: Int] = [:]

    /// Indoor's activity colour, for icons only: the step ring is the user's
    /// goal (orange, `WktGoalRing`) and Finish is the screen's one primary action.
    private let purple = Color.accentIndoor

    var body: some View {
        ZStack {
            Color.earthBg.ignoresSafeArea()

            VStack(spacing: 0) {
                // Header
                HStack {
                    WktRoundIconButton(symbol: .dismiss, label: "Close") { manager.stop(); dismiss() }
                    Spacer()
                    HStack(spacing: 8) {
                        Image(wkt: .walkMotion).wktIcon(.row, tint: purple)
                        Text("Indoor Walk")
                            .font(.wktRowTitle)
                            .foregroundColor(.earthCream)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isHeader)
                    Spacer()
                    Color.clear.frame(width: 44, height: 44)
                }
                .padding(.horizontal, WktSpacing.screen)
                .padding(.top, 56)

                Spacer()

                // Step counter ring
                WktGoalRing(progress: Double(manager.steps) / Double(max(1, dailyGoal)), lineWidth: 18) {
                    VStack(spacing: 4) {
                        Text(manager.steps.formatted())
                            .font(.wktHeading(52))
                            .foregroundColor(.earthCream)
                            .minimumScaleFactor(0.6)
                        Text("steps")
                            .font(.wktBodyText)
                            .foregroundColor(.earthMuted)
                    }
                }
                .frame(width: 236, height: 236)
                .padding(.vertical, 32)
                .accessibilityElement(children: .combine)

                // Stats row
                HStack(spacing: 0) {
                    statCell(value: manager.elapsedText,    label: "Time",     icon: .time)
                    columnDivider
                    // No pace: indoor distance is only steps times a stride,
                    // so a pace from it would be invented (2026-10-13).
                    statCell(value: manager.distanceText,   label: SummaryStat.estimatedDistance.label,
                             icon: .distance)
                    columnDivider
                    statCell(value: manager.cadenceText,    label: "Cadence",  icon: .cadence)
                }
                .wktCard(padding: 14)
                .padding(.horizontal, WktSpacing.screen)

                Spacer()

                if !petStore.pets.isEmpty {
                    HStack(spacing: 8) {
                        ForEach(petStore.pets) { pet in
                            Button {
                                let willActivate = !pet.isActiveOnWalk
                                let currentSteps = manager.steps
                                petStore.setActive(pet.id, active: willActivate)
                                if willActivate {
                                    petActiveSinceSteps[pet.id] = currentSteps
                                } else {
                                    // Kept until the walk is saved, like the
                                    // ones built at Finish: an unsaved or
                                    // closed walk leaves none behind.
                                    if let since = petActiveSinceSteps[pet.id],
                                       let entry = StationaryWalkManager.petCreditEntry(
                                        petId: pet.id, name: pet.name, sinceSteps: since,
                                        currentSteps: currentSteps, start: manager.startDate) {
                                        pendingPetCredit.append(entry)
                                    }
                                    petActiveSinceSteps.removeValue(forKey: pet.id)
                                }
                            } label: {
                                // The session screen's crew chip: green when on this walk.
                                HStack(spacing: 6) {
                                    Text(pet.displayEmoji) // the pet's own emoji (data)
                                    Text(pet.name).font(.wktLabel)
                                }
                                .foregroundColor(pet.isActiveOnWalk ? .white : .earthCream)
                                .padding(.horizontal, 14)
                                .frame(height: 40)
                                .background(pet.isActiveOnWalk ? Color.earthGreenFill : Color.earthRaised, in: Capsule())
                                .animation(.spring(duration: 0.2), value: pet.isActiveOnWalk)
                            }
                            .accessibilityLabel(pet.isActiveOnWalk ? "Remove \(pet.name) from walk" : "Add \(pet.name) to walk")
                            .accessibilityAddTraits(pet.isActiveOnWalk ? .isSelected : [])
                        }
                    }
                    .padding(.vertical, 12)
                }

                // Finish button
                WktPrimaryButton(title: "Finish Workout", symbol: .success) { finishWalk() }
                .accessibilityIdentifier("indoor.finish")
                .padding(.horizontal, WktSpacing.screen)
                .padding(.bottom, 48)
            }
        }
        .onAppear {
            // Once per walk. A full-screen cover going away runs onAppear
            // again, and a second start would begin a second Health workout
            // that nothing ends.
            guard !didStart else { return }
            didStart = true
            manager.start()
            // The Watch shows an indoor walk's time and distance (WatchBridge).
            if manager.isTracking {
                WatchBridge.shared.indoorWalk = IndoorWalkReading(startDate: manager.startDate, distanceMeters: 0)
            }
            for pet in petStore.activePets {
                petActiveSinceSteps[pet.id] = 0
            }
        }
        .onDisappear {
            manager.stop()
            WatchBridge.shared.indoorWalk = nil
        }
        .onChange(of: manager.steps) { _, _ in
            guard manager.isTracking else { return }
            WatchBridge.shared.indoorWalk?.distanceMeters = manager.estimatedDistanceMeters
        }
        // The summary every activity ends on, full screen (until 2026-10-13
        // indoor had a half sheet of its own). Done closes it and this screen.
        .fullScreenCover(item: $finished, onDismiss: {
            if !finishedSaved { manager.discardWorkout() }
            dismiss()
        }) { walk in
            ActivitySummaryView(
                session: walk.session,
                records: walk.records,
                petIds: walk.petIds,
                onSave: walk.saved ? nil : { save(walk.session) },
                saveFailed: walk.saveFailed
            )
        }
    }

    /// More than 100 steps saves the walk on Finish, the rule the old summary
    /// sheet had; fewer leaves the choice to the summary's Save button.
    private func finishWalk() {
        // A second tap before the cover is up must not build a second walk.
        guard finished == nil else { return }
        let crew = petStore.activePets.map(\.id)
        // The pets' credit is saved with the walk, never on its own: an
        // unsaved walk of 100 steps or fewer leaves nothing in history.
        pendingPetCredit += petCreditEntries()
        manager.stop()
        let session = manager.completedSession()
        if manager.steps > 100, let records = save(session) {
            finished = FinishedIndoorWalk(session: session, records: records, saved: true, petIds: crew)
        } else {
            // 100 steps or fewer, or a save that failed: the summary offers
            // its Save button, and after a failure says so first.
            finished = FinishedIndoorWalk(session: session, records: [], saved: false, petIds: crew,
                                          saveFailed: manager.steps > 100)
        }
        // After the save, so a saved walk reaches the watch as its summary
        // in the same update that ends it (`indoorWalkSaved`), not after an
        // idle one.
        WatchBridge.shared.indoorWalk = nil
    }

    /// Saves to Activity History, finishes the Health workout, and returns
    /// the records the walk set against the history before it. Nil when the
    /// write failed: nothing is saved, the pets' credit waits for the next
    /// try, and the workout stays open (closing the summary throws it away).
    @discardableResult
    private func save(_ session: WalkSession) -> [PRType]? {
        guard !finishedSaved else { return [] }
        guard let records = Self.saveIndoorWalk(session, petCredit: pendingPetCredit, to: historyStore)
        else { return nil }
        pendingPetCredit = []
        finishedSaved = true
        Task { await manager.finishWorkout() }
        // The watch shows the saved walk's summary, as for any other walk.
        WatchBridge.shared.indoorWalkSaved(session)
        return records
    }

    /// The walk and its pets' credit, saved together: all or none. Returns
    /// the records the walk set against the history before it, or nil when
    /// the write failed. In the order one `add` each used to leave them in
    /// `sessions`, the walk on top: they share its date, and the sort keeps
    /// equal dates in order.
    static func saveIndoorWalk(_ session: WalkSession, petCredit: [WalkSession],
                               to history: WalkHistoryStore) -> [PRType]? {
        let previous = history.sessions
        guard history.addAll([session] + petCredit.reversed()) else { return nil }
        return checkNewPRs(newSession: session, against: previous)
    }

    /// Each pet still on the walk at Finish, as its own credit entry
    /// (`WalkSession.isPetCreditEntry`). Not saved here: `save` adds them.
    private func petCreditEntries() -> [WalkSession] {
        let currentSteps = manager.steps
        var entries: [WalkSession] = []
        for (petId, sinceSteps) in petActiveSinceSteps {
            guard let pet = petStore.pets.first(where: { $0.id == petId }),
                  let entry = StationaryWalkManager.petCreditEntry(
                    petId: pet.id, name: pet.name, sinceSteps: sinceSteps,
                    currentSteps: currentSteps, start: manager.startDate) else { continue }
            entries.append(entry)
        }
        petActiveSinceSteps.removeAll()
        return entries
    }

    private var columnDivider: some View {
        Rectangle().fill(Color.earthTrack).frame(width: 1, height: 44)
    }

    private func statCell(value: String, label: String, icon: WktSymbol) -> some View {
        VStack(spacing: 4) {
            Image(wkt: icon).wktIcon(.inline, tint: purple)
            Text(value)
                .font(.wktRowTitle.monospacedDigit())
                .foregroundColor(.earthCream)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(label)
                .font(.wktLabel)
                .foregroundColor(.earthMuted)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Finished indoor walk

/// What the indoor summary is shown for.
struct FinishedIndoorWalk: Identifiable {
    let id = UUID()
    let session: WalkSession
    let records: [PRType]
    let saved: Bool
    /// The pets on the walk; their credit is saved as entries of their own.
    let petIds: [UUID]
    /// Saving it on Finish failed: the summary says so and offers Save.
    var saveFailed = false
}
