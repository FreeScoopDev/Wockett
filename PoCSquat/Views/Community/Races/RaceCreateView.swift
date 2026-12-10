import SwiftUI

/// Races (slice R2): start a race. A preset (or Custom target and length), a
/// title, the race's emoji, the start, and the creator's own racer emoji. The
/// messages are the core's reasons (`RaceDraft.problems`). Creating asks for
/// the community Terms and for Health step access first.
struct RaceCreateView: View {
    @State private var model: RaceCreateModel
    let onCreated: (Race) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var termsGate = CommunityTermsGate()
    @State private var triedOnce = false

    init(env: RaceEnvironment, onCreated: @escaping (Race) -> Void) {
        _model = State(initialValue: RaceCreateModel(env: env))
        self.onCreated = onCreated
    }

    var body: some View {
        ZStack {
            Color.earthBg.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: WktSpacing.betweenSections) {
                    presetSection
                    nameSection
                    startSection
                    WktSection(title: "Your racer") {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Your marker on the course. Everyone in the race sees it with your community name and your steps.")
                                .font(.wktLabel).foregroundColor(.earthMuted)
                                .fixedSize(horizontal: false, vertical: true)
                            RaceEmojiGrid(options: RaceCreateModel.racerEmojis, selection: $model.racerEmoji)
                        }
                        .wktCard()
                    }
                    if let message = shownProblem {
                        Text(message)
                            .font(.wktBodyText)
                            .foregroundColor(.earthOrange)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("race.create.error")
                    }
                    WktPrimaryButton(title: model.isSaving ? "Starting…" : "Start Race", symbol: .finish) {
                        triedOnce = true
                        termsGate.perform {
                            Task {
                                if let race = await model.create() { onCreated(race) }
                            }
                        }
                    }
                    .disabled(model.isSaving)
                    .accessibilityIdentifier("race.create.submit")
                }
                .padding(.horizontal, WktSpacing.screen)
                .padding(.vertical, 8)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("race.create.root")
        .navigationTitle("New race")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }.foregroundColor(.earthMuted)
            }
        }
        .communityTermsSheet($termsGate)
    }

    /// The service's failure, else the first rule broken once Start was tapped.
    private var shownProblem: String? {
        if let failure = model.failure { return failure }
        guard triedOnce else { return nil }
        return model.problems.first?.errorDescription
    }

    private var presetSection: some View {
        WktSection(title: "Race") {
            VStack(alignment: .leading, spacing: 12) {
                WktFlowRow(spacing: 8) {
                    ForEach(RacePreset.allCases) { preset in
                        WktChoiceChip(title: preset.name, selected: model.preset == preset) { model.preset = preset }
                    }
                }
                if model.preset == .custom {
                    Stepper(value: $model.customTarget, in: RaceRules.minTargetSteps...RaceRules.maxTargetSteps,
                            step: 5_000) {
                        Text("Target \(RaceWording.steps(model.customTarget))")
                            .font(.wktBodyText).foregroundColor(.earthCream)
                    }
                    Stepper(value: $model.customDays, in: RaceRules.minLengthDays...RaceRules.maxLengthDays) {
                        Text("\(model.customDays) day\(model.customDays == 1 ? "" : "s")")
                            .font(.wktBodyText).foregroundColor(.earthCream)
                    }
                } else if let target = model.preset.targetSteps, let days = model.preset.lengthDays {
                    Text("First to \(RaceWording.steps(target)), within \(days) day\(days == 1 ? "" : "s").")
                        .font(.wktBodyText).foregroundColor(.earthCream)
                }
            }
            .wktCard()
        }
    }

    private var nameSection: some View {
        WktSection(title: "Name") {
            VStack(alignment: .leading, spacing: 12) {
                TextField("Race name", text: $model.title)
                    .font(.wktBodyText)
                    .foregroundColor(.earthCream)
                    .padding(12)
                    .background(Color.earthRaised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .accessibilityIdentifier("race.create.title")
                RaceEmojiGrid(options: RaceCreateModel.raceEmojis, selection: $model.emoji)
            }
            .wktCard()
        }
    }

    private var startSection: some View {
        WktSection(title: "Start") {
            VStack(alignment: .leading, spacing: 8) {
                DatePicker("Starts", selection: $model.startDate, in: model.startRange)
                    .font(.wktBodyText)
                    .foregroundColor(.earthCream)
                    .tint(.earthGreen)
                Text("Steps count from the start, for everyone, whenever they join.")
                    .font(.wktLabel).foregroundColor(.earthMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .wktCard()
        }
    }
}
