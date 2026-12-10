import SwiftUI

// Races (slice R4): the end of a race. The result screen (podium, the full
// order, provisional or final), the share card, Rematch, the track's way in
// (`RaceResultLink`), the finish moment over the track (`raceFinishMoment`)
// and the place mark on the Races screen's finished rows. Everything reads
// the track's own model, so a refresh on either screen updates both.

// MARK: - Model glue

extension RaceTrackModel {
    /// The result to show, or nil before there is one (`RaceResult.make`).
    var result: RaceResult? {
        guard let race, let standings else { return nil }
        return RaceResult.make(race: race, standings: standings, rows: rows, labels: env.labels, now: env.now())
    }

    /// This phone's memory of finished races, beside the private labels.
    var finishMemory: RaceFinishMemory { RaceFinishMemory(defaults: env.labels.defaults) }

    /// The viewer's share card, when one is offered.
    var shareCard: RaceShareCardContent? {
        guard let race, let standings, let result else { return nil }
        return RaceShareCardContent.make(result: result, race: race, standings: standings, now: env.now())
    }
}

/// Starts a rematch through the create screen's own model, so the core's
/// validation, the Health ask and the failure wording are the same as a race
/// started by hand.
@MainActor
@Observable
final class RaceRematchModel {
    private(set) var isSaving = false
    var failure: String?
    @ObservationIgnored let env: RaceEnvironment

    init(env: RaceEnvironment) {
        self.env = env
    }

    /// The create model filled in from `race` (`RaceRematch.draft`).
    static func createModel(from race: Race, racerEmoji: String, env: RaceEnvironment) -> RaceCreateModel {
        let draft = RaceRematch.draft(from: race, now: env.now(), calendar: env.calendar)
        let model = RaceCreateModel(env: env)
        model.preset = RaceRematch.preset(for: race)
        model.customTarget = draft.targetSteps
        model.customDays = draft.lengthDays
        model.title = draft.title
        model.emoji = draft.emoji
        model.racerEmoji = RaceRules.isSingleEmoji(racerEmoji) ? racerEmoji : RaceCreateModel.racerEmojis[0]
        model.startDate = draft.startDate
        return model
    }

    /// Makes the rematch and remembers it against `race` on this phone.
    /// Nil, with the reason in `failure`, when it fails.
    func start(from race: Race, racerEmoji: String) async -> Race? {
        guard !isSaving else { return nil }
        isSaving = true
        defer { isSaving = false }
        let create = Self.createModel(from: race, racerEmoji: racerEmoji, env: env)
        guard let made = await create.create() else {
            failure = create.failure ?? RaceWording.fallback
            return nil
        }
        failure = nil
        RaceFinishMemory(defaults: env.labels.defaults).setRematch(made.recordName, of: race.recordName)
        return made
    }

    /// Forgets the rematch remembered for `race` when its race is definitely
    /// gone (deleted or cancelled: the fetch finds nothing), so Rematch is
    /// offered again. A failed fetch (offline) keeps it. True when it forgot.
    func forgetMissingRematch(of race: Race) async -> Bool {
        let memory = RaceFinishMemory(defaults: env.labels.defaults)
        guard let name = memory.rematch(of: race.recordName) else { return false }
        let found: Race?
        do {
            found = try await env.service.fetchRace(recordName: name)
        } catch {
            return false
        }
        // Only the entry that was checked, and only when nothing was found.
        guard found == nil, memory.rematch(of: race.recordName) == name else { return false }
        memory.clearRematch(of: race.recordName)
        return true
    }
}

// MARK: - Result screen

struct RaceResultView: View {
    let model: RaceTrackModel

    @State private var rematch: RaceRematchModel
    @State private var termsGate = CommunityTermsGate()
    @State private var confirmRematch = false
    @State private var shareItem: RaceShareItem?
    @State private var openRematch: RaceOpen?
    /// Bumped after a rematch so the "Rematch started" line reads memory again.
    @State private var memoryTick = 0
    @Environment(\.dynamicTypeSize) private var typeSize

    init(model: RaceTrackModel) {
        self.model = model
        _rematch = State(initialValue: RaceRematchModel(env: model.env))
    }

    var body: some View {
        ZStack {
            Color.earthBg.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: WktSpacing.betweenSections) {
                    if let race = model.race, let standings = model.standings, let result = model.result {
                        hero(result, race: race, standings: standings)
                        if let failure = model.failure {
                            RaceNoticeBanner(symbol: .cloudError, tint: .earthOrange, text: failure)
                        }
                        if !result.podium.isEmpty {
                            podiumSection(result)
                        }
                        orderSection(result)
                        shareSection(result)
                        if result.offersRematch {
                            rematchSection(race)
                        }
                    } else {
                        WktEmptyState(symbol: .finish, message: "The result shows here once the race ends.")
                            .frame(maxWidth: .infinity)
                            .padding(.top, 40)
                    }
                }
                .padding(.horizontal, WktSpacing.screen)
                .padding(.vertical, 8)
            }
            .refreshable {
                await model.refresh()
                await checkRematch()
            }
        }
        .task(id: model.race?.recordName) { await checkRematch() }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("race.result.root")
        .navigationTitle("Result")
        .navigationBarTitleDisplayMode(.inline)
        .communityTermsSheet($termsGate)
        .sheet(item: $shareItem) { ActivityShareSheet(activityItems: [$0.item]) }
        .navigationDestination(item: $openRematch) { open in
            RaceTrackView(recordName: open.recordName, race: open.race, env: model.env)
                .id(open.id)
        }
        .alert("Start a rematch?", isPresented: $confirmRematch) {
            Button("Start Rematch") { startRematch() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(rematchSummary)
        }
        .alert("Rematch", isPresented: Binding(get: { rematch.failure != nil },
                                               set: { if !$0 { rematch.failure = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(rematch.failure ?? "")
        }
    }

    // MARK: Hero

    private func hero(_ result: RaceResult, race: Race, standings: RaceStandings) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                RaceEmojiTile(emoji: race.emoji)
                VStack(alignment: .leading, spacing: 2) {
                    Text(race.title)
                        .font(.wktRowTitle)
                        .foregroundColor(.earthCream)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("First to \(RaceWording.steps(race.targetSteps))")
                        .font(.wktLabel)
                        .foregroundColor(.earthMuted)
                }
                Spacer(minLength: 0)
            }
            WktDivider()
            Text(RaceResultWording.title(result))
                .font(.wktCardTitle)
                .foregroundColor(result.mine?.place == 1 && result.kind != .stillRacing ? .accentNotice : .earthCream)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("race.result.title")
            Text(RaceResultWording.detail(result, race: race))
                .font(.wktBodyText)
                .foregroundColor(.earthCream)
                .fixedSize(horizontal: false, vertical: true)
            if let status = RaceResultWording.status(result, standings: standings) {
                WktStatusChip(text: status, dot: result.isFinal ? .earthGreen : .earthOrange)
                    .accessibilityIdentifier("race.result.status")
            }
        }
        .wktCard()
    }

    // MARK: Podium

    private func podiumSection(_ result: RaceResult) -> some View {
        WktSection(title: "Podium") {
            Group {
                if typeSize.isAccessibilitySize {
                    // At the largest sizes the three columns can't hold a
                    // name: one step per line instead.
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(result.podium) { step in
                            HStack(alignment: .top, spacing: 12) {
                                RaceMedalMark(place: step.place, size: 44)
                                VStack(alignment: .leading, spacing: 2) {
                                    ForEach(step.racers) { racer in
                                        Text("\(racer.isHidden ? "" : racer.emoji + " ")\(racer.name)")
                                            .font(.wktRowTitle)
                                            .foregroundColor(racer.isMine ? .earthOrange : .earthCream)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                    Text(RaceResultWording.podiumFigure(step))
                                        .font(.wktLabel.monospacedDigit())
                                        .foregroundColor(.earthMuted)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                    }
                } else {
                    HStack(alignment: .bottom, spacing: 8) {
                        ForEach(podiumOrder(result.podium)) { step in
                            podiumColumn(step)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .wktCard()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Podium. " + RaceResultWording.spokenPodium(result.podium))
            .accessibilityIdentifier("race.result.podium")
        }
    }

    /// 2nd on the left, 1st in the middle, 3rd on the right.
    private func podiumOrder(_ steps: [RacePodiumStep]) -> [RacePodiumStep] {
        let byPlace = Dictionary(steps.map { ($0.place, $0) }, uniquingKeysWith: { first, _ in first })
        return [2, 1, 3].compactMap { byPlace[$0] }
    }

    private func podiumColumn(_ step: RacePodiumStep) -> some View {
        let tint = RaceMedal.tint(step.place)
        let height: CGFloat = step.place == 1 ? 96 : (step.place == 2 ? 70 : 52)
        return VStack(spacing: 6) {
            HStack(spacing: -8) {
                ForEach(step.racers.prefix(3)) { racer in
                    Group {
                        if racer.isHidden {
                            Image(wkt: .person).wktIcon(.inline, tint: .earthMuted)
                        } else {
                            Text(racer.emoji).font(.system(size: step.place == 1 ? 30 : 24)) // racer emoji (data)
                        }
                    }
                    .frame(width: step.place == 1 ? 52 : 44, height: step.place == 1 ? 52 : 44)
                    .background(racer.isMine ? Color.earthOrangeFill : Color.earthRaised, in: Circle())
                    .overlay(Circle().strokeBorder(Color.earthCard, lineWidth: 2))
                }
            }
            VStack(spacing: 1) {
                ForEach(step.racers.prefix(3)) { racer in
                    Text(racer.name)
                        .font(.wktLabel.weight(.semibold))
                        .foregroundColor(racer.isMine ? .earthOrange : .earthCream)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                }
                if step.racers.count > 3 {
                    Text("+\(step.racers.count - 3) more").font(.wktLabel).foregroundColor(.earthMuted)
                }
                Text(RaceResultWording.podiumFigure(step))
                    .font(.wktLabel.monospacedDigit())
                    .foregroundColor(.earthMuted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            ZStack(alignment: .top) {
                UnevenRoundedRectangle(topLeadingRadius: 12, topTrailingRadius: 12, style: .continuous)
                    .fill(LinearGradient(colors: [tint.opacity(0.7), tint.opacity(0.25)],
                                         startPoint: .top, endPoint: .bottom))
                Text(RaceWording.ordinal(step.place))
                    .font(.wktSection.monospacedDigit())
                    .foregroundColor(.earthCream)
                    .padding(.top, 8)
            }
            .frame(height: height)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: Order

    private func orderSection(_ result: RaceResult) -> some View {
        WktSection(title: result.kind == .nobodyJoined ? "Racers" : "Full order") {
            VStack(spacing: 0) {
                ForEach(Array(result.order.enumerated()), id: \.element.id) { index, racer in
                    if index > 0 { WktDivider() }
                    orderRow(racer, tied: result.order.contains { $0.id != racer.id && $0.place == racer.place })
                }
            }
            .wktCard()
        }
    }

    private func orderRow(_ racer: RaceResultRacer, tied: Bool) -> some View {
        HStack(spacing: 12) {
            Text(RaceWording.ordinal(racer.place))
                .font(.wktLabel.monospacedDigit().weight(.semibold))
                .foregroundColor(racer.place <= 3 ? RaceMedal.tint(racer.place) : .earthMuted)
                .frame(minWidth: 32, alignment: .leading)
            Group {
                if racer.isHidden {
                    Image(wkt: .person).wktIcon(.inline, tint: .earthMuted)
                } else {
                    Text(racer.emoji).font(.system(size: 20)) // the racer's emoji (data)
                }
            }
            .frame(width: 36, height: 36)
            .background(racer.isMine ? Color.earthOrangeFill : Color.earthRaised, in: Circle())
            .opacity(racer.hasLeft ? 0.5 : 1)
            VStack(alignment: .leading, spacing: 2) {
                Text(racer.name)
                    .font(.wktRowTitle)
                    .foregroundColor(racer.isMine ? .earthOrange : .earthCream)
                    .fixedSize(horizontal: false, vertical: true)
                if let label = racer.label {
                    Text(label).font(.wktLabel).foregroundColor(.earthGreen)
                }
                RaceRecordLine(line: model.env.raceRecordLine(forRowID: racer.id, in: model.rows))
                Text(RaceResultWording.racerDetail(racer))
                    .font(.wktLabel.monospacedDigit())
                    .foregroundColor(.earthMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 4)
            if racer.hasFinished {
                Image(wkt: .finish).wktIcon(.inline, tint: .earthGreen, filled: true)
            }
        }
        .padding(.vertical, 8)
        .padding(.horizontal, racer.isMine ? 8 : 0)
        .background(racer.isMine ? Color.earthOrange.opacity(0.10) : .clear,
                    in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(RaceResultWording.spoken(racer, tied: tied))
        .accessibilityValue(model.env.raceRecordLine(forRowID: racer.id, in: model.rows).map { "Your record: \($0)" } ?? "")
        .accessibilityIdentifier("race.result.row")
    }

    // MARK: Share card

    @ViewBuilder
    private func shareSection(_ result: RaceResult) -> some View {
        if let card = model.shareCard {
            WktSection(title: "Share your result") {
                VStack(alignment: .leading, spacing: 12) {
                    cardPreview(card)
                    Text("Only your own place and steps are on the picture. It's made on this phone.")
                        .font(.wktLabel)
                        .foregroundColor(.earthMuted)
                        .fixedSize(horizontal: false, vertical: true)
                    WktPrimaryButton(title: "Share Card", symbol: .share) {
                        if let image = RaceShareCard.image(card) { shareItem = RaceShareItem(item: image) }
                    }
                    .accessibilityLabel("Share your result as a picture")
                    .accessibilityIdentifier("race.result.share")
                }
            }
        } else if let mine = result.mine, !mine.hasLeft, result.kind != .nobodyJoined {
            RaceNoticeBanner(symbol: .info, tint: .accentInfo,
                       text: "Your share card is ready once your place can't change.")
        }
    }

    /// The card scaled to the screen's width; VoiceOver reads it as one element.
    private func cardPreview(_ card: RaceShareCardContent) -> some View {
        GeometryReader { geo in
            let scale = min(1, geo.size.width / RaceShareCard.size.width)
            RaceShareCard(content: card)
                .scaleEffect(scale, anchor: .topLeading)
                .frame(width: geo.size.width, height: RaceShareCard.size.height * scale, alignment: .topLeading)
        }
        .aspectRatio(RaceShareCard.size.width / RaceShareCard.size.height, contentMode: .fit)
        .frame(maxWidth: RaceShareCard.size.width)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(card.spoken())
        .accessibilityIdentifier("race.result.card")
    }

    // MARK: Rematch

    private func rematchSection(_ race: Race) -> some View {
        let started = memoryTick >= 0 ? model.finishMemory.rematch(of: race.recordName) : nil
        return WktSection(title: "Rematch") {
            VStack(alignment: .leading, spacing: 12) {
                if let started {
                    Button {
                        openRematch = RaceOpen(recordName: started, race: nil, justCreated: false)
                    } label: {
                        HStack(spacing: 12) {
                            WktIconBadge(symbol: .loop, tint: .earthGreen)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Rematch started")
                                    .font(.wktRowTitle)
                                    .foregroundColor(.earthCream)
                                Text("Open it to send the link again.")
                                    .font(.wktLabel)
                                    .foregroundColor(.earthMuted)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 4)
                            Image(wkt: .chevronRight).wktIcon(.inline, tint: .earthMuted).accessibilityHidden(true)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("race.result.rematchOpen")
                } else {
                    Text("Same race, starting tomorrow at 8:00. Wockett can't invite anyone for you: send the new link to the racers you want back.")
                        .font(.wktBodyText)
                        .foregroundColor(.earthCream)
                        .fixedSize(horizontal: false, vertical: true)
                    WktSecondaryButton(title: rematch.isSaving ? "Starting…" : "Rematch", symbol: .loop) {
                        confirmRematch = true
                    }
                    .disabled(rematch.isSaving)
                    .accessibilityIdentifier("race.result.rematch")
                }
            }
            .wktCard()
        }
    }

    private var rematchSummary: String {
        guard let race = model.race else { return "" }
        let draft = RaceRematch.draft(from: race, now: model.env.now(), calendar: model.env.calendar)
        let days = "\(draft.lengthDays) day\(draft.lengthDays == 1 ? "" : "s")"
        let start = RaceShareMessage.startText(draft.startDate, now: model.env.now(), timeZone: model.env.calendar.timeZone)
        return "\"\(draft.title)\": first to \(RaceWording.steps(draft.targetSteps)) within \(days), starting \(start). Then send the link to the racers you want back."
    }

    /// A rematch deleted or cancelled since: forget it, offer Rematch again.
    private func checkRematch() async {
        guard let race = model.race, await rematch.forgetMissingRematch(of: race) else { return }
        memoryTick += 1
    }

    private func startRematch() {
        guard let race = model.race else { return }
        let myEmoji = model.result?.mine?.emoji ?? RaceCreateModel.racerEmojis[0]
        termsGate.perform {
            Task {
                guard let made = await rematch.start(from: race, racerEmoji: myEmoji) else { return }
                memoryTick += 1
                shareItem = RaceShareItem(item: RaceShareMessage.text(for: made, isCreator: true))
            }
        }
    }
}

/// What the share sheet is opened with: the card image, or a rematch's invitation.
struct RaceShareItem: Identifiable {
    let id = UUID()
    let item: Any
}

// MARK: - The track's way in

/// On the track once there is a result: the viewer's place and a way to the
/// result screen.
struct RaceResultLink: View {
    let model: RaceTrackModel

    var body: some View {
        if let result = model.result {
            NavigationLink {
                RaceResultView(model: model)
            } label: {
                HStack(spacing: 12) {
                    if let place = result.mine?.place, result.kind != .nobodyJoined {
                        RaceMedalMark(place: place, size: 44)
                    } else {
                        WktIconBadge(symbol: .finish, tint: .earthGreen, size: 44)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(RaceResultWording.title(result))
                            .font(.wktRowTitle)
                            .foregroundColor(.earthCream)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(result.kind == .nobodyJoined ? "See the result" : "See the podium and the full order")
                            .font(.wktLabel)
                            .foregroundColor(.earthMuted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 4)
                    Image(wkt: .chevronRight).wktIcon(.inline, tint: .earthMuted).accessibilityHidden(true)
                }
                .contentShape(Rectangle())
                .wktCard()
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("race.result")
        }
    }
}

// MARK: - The finish moment

extension View {
    /// The celebration over the track, once per race on this phone, leading
    /// to the result screen.
    func raceFinishMoment(_ model: RaceTrackModel) -> some View {
        modifier(RaceFinishMoment(model: model))
    }
}

struct RaceFinishMoment: ViewModifier {
    let model: RaceTrackModel
    @State private var celebrating: RaceResult?
    @State private var showingResult = false

    func body(content: Content) -> some View {
        content
            .overlay {
                if let result = celebrating, let race = model.race {
                    RaceCelebrationView(result: result, race: race,
                                        onSeeResult: { celebrating = nil; showingResult = true },
                                        onClose: { celebrating = nil })
                        .transition(.opacity)
                }
            }
            .toolbar(celebrating == nil ? .automatic : .hidden, for: .navigationBar)
            .animation(.easeOut(duration: 0.25), value: celebrating == nil)
            .navigationDestination(isPresented: $showingResult) { RaceResultView(model: model) }
            .onChange(of: model.standings, initial: true) { check() }
            .onChange(of: model.state) { check() }
    }

    private func check() {
        guard celebrating == nil, !showingResult, model.state == .racing else { return }
        let result = model.result
        let memory = model.finishMemory
        guard RaceCelebration.isDue(result, recordName: model.recordName, memory: memory) else { return }
        memory.markCelebrated(model.recordName)
        celebrating = result
    }
}

// MARK: - Medal mark

/// A place in a disc: gold, silver or bronze for 1st to 3rd, muted after.
struct RaceMedalMark: View {
    let place: Int
    var size: CGFloat = 32

    var body: some View {
        let tint = RaceMedal.tint(place)
        Text(RaceWording.ordinal(place))
            .font(.system(size: size * 0.36, weight: .heavy, design: .rounded)) // fixed inside its disc
            .foregroundColor(tint)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .padding(4)
            .frame(width: size, height: size)
            .background(tint.opacity(place <= 3 ? 0.18 : 0.10), in: Circle())
            .overlay(Circle().strokeBorder(tint.opacity(place <= 3 ? 1 : 0.4), lineWidth: place <= 3 ? 2 : 1))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(RaceWording.ordinal(place))\(RaceMedal.name(place).map { ", \($0)" } ?? "")")
    }
}

/// The Races screen's finished row: the viewer's place, with a medal for
/// 1st to 3rd. Nothing when the race has no result or the viewer isn't in it.
struct RaceFinishedPlaceMark: View {
    let standings: RaceStandings

    var body: some View {
        if standings.phase == .ended, !standings.nobodyJoined, let place = standings.myPlace {
            RaceMedalMark(place: place, size: 36)
                .accessibilityIdentifier("races.place")
        }
    }
}
