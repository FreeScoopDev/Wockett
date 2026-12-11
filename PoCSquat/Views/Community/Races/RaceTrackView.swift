import SwiftUI

/// Races (slice R2): one race. The join screen until this phone is in it, then
/// the track: headline, time, the course, the standings, and what a racer (or
/// the creator) can do. Progress refreshes when it appears, on pull to
/// refresh and when the app comes to the front.
struct RaceTrackView: View {
    @State private var model: RaceTrackModel
    /// Just created here: offer the share sheet at the top.
    private let justCreated: Bool
    /// Left, cancelled or deleted: the Races screen drops it.
    var onGone: (String) -> Void = { _ in }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase

    @State private var selected: String?
    @State private var termsGate = CommunityTermsGate()
    @State private var report: CommunityReport?
    @State private var joinEmoji = RaceCreateModel.racerEmojis[0]
    @State private var confirmLeave = false
    @State private var confirmDeletion: RaceDeletion.Plan?
    @State private var labelling: RaceRacerRow?
    @State private var labelText = ""
    @State private var poking: RaceRacerRow?

    init(recordName: String, race: Race? = nil, env: RaceEnvironment, justCreated: Bool = false,
         onGone: @escaping (String) -> Void = { _ in }) {
        _model = State(initialValue: RaceTrackModel(recordName: recordName, env: env, race: race))
        self.justCreated = justCreated
        self.onGone = onGone
    }

    var body: some View {
        ZStack {
            Color.earthBg.ignoresSafeArea()
            content
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("race.root")
        .navigationTitle(model.race?.title ?? "Race")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbarMenu }
        .communityTermsSheet($termsGate)
        .communityReporting($report) { reported in
            if reported.kind == .race {
                onGone(model.recordName)
                dismiss()
            } else {
                model.hideRacer(reported.recordID)
            }
        }
        .onAppear { model.appeared() }
        .onDisappear { model.disappeared() }
        .task { await model.load() }
        .raceFinishMoment(model)
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await model.refresh() } }
        }
        .alert("Leave this race?", isPresented: $confirmLeave) {
            Button("Leave", role: .destructive) { Task { await leave() } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(leaveMessage)
        }
        .alert(deletionTitle, isPresented: Binding(get: { confirmDeletion != nil },
                                                   set: { if !$0 { confirmDeletion = nil } }),
               presenting: confirmDeletion) { plan in
            switch plan {
            case .cancel, .delete:
                Button(plan == .cancel ? "Cancel Race" : "Delete", role: .destructive) { Task { await deleteRace() } }
                Button("Keep", role: .cancel) {}
            case .request(let others):
                Button("Send Request") { Task { await model.requestDeletion(others: others) } }
                Button("Cancel", role: .cancel) {}
            }
        } message: { plan in
            switch plan {
            case .cancel: Text(RaceDeletion.cancelMessage)
            case .delete: Text(RaceDeletion.deleteMessage)
            case .request(let others): Text(RaceDeletion.requestMessage(others: others))
            }
        }
        .alert("Race", isPresented: Binding(get: { model.actionMessage != nil },
                                            set: { if !$0 { model.actionMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.actionMessage ?? "")
        }
        .alert("Label for \(labelling?.generatedName ?? "racer")", isPresented: Binding(
            get: { labelling != nil }, set: { if !$0 { labelling = nil } })) {
            TextField("Up to \(RaceLabelStore.maxLength) characters", text: $labelText)
            Button("Save") { if let row = labelling { model.setLabel(labelText, for: row) } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Only you see it, on this iPhone. It's never shared.")
        }
        .sheet(item: $poking) { row in
            if let pokes = model.env.coordinator.pokes, let race = model.race {
                RacePokePicker(pokes: pokes, race: race, entries: model.snapshot?.entries ?? [], target: row,
                               now: model.env.now)
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch model.state {
        case .loading:
            ProgressView().tint(.earthGreen)
        case .missing:
            WktEmptyState(symbol: .finish, message: RaceWording.missing)
        case .failed(let text):
            WktEmptyState(symbol: .cloudError, message: text, actionTitle: "Retry") {
                Task { await model.load() }
            }
        case .joining:
            ScrollView { joinScreen.padding(.horizontal, WktSpacing.screen).padding(.vertical, 8) }
                .refreshable { await model.refresh() }
        case .racing:
            ScrollView { trackScreen.padding(.horizontal, WktSpacing.screen).padding(.vertical, 8) }
                .refreshable { await model.refresh() }
        }
    }

    // MARK: - Track

    private var trackScreen: some View {
        VStack(alignment: .leading, spacing: WktSpacing.betweenSections) {
            if justCreated, model.joiningOpen, let race = model.race {
                WktBanner(symbol: .share, tint: .earthGreen, title: "Race created",
                          detail: "Send the link so friends can join. Only people with the link can.") {
                    shareButton(race, compact: true)
                }
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            headerCard
            RaceResultLink(model: model)
            notices
            if let standings = model.standings, let race = model.race {
                WktSection(title: "Course") {
                    VStack(alignment: .leading, spacing: 10) {
                        RaceCourseView(rows: model.rows, target: race.targetSteps, phase: standings.phase,
                                       selected: $selected,
                                       marks: standings.isFinal ? [:] : model.env.coordinator.pokes?.marks(
                                           raceRecordName: race.recordName, entries: model.snapshot?.entries ?? [],
                                           now: model.env.now()) ?? [:])
                        if let row = model.rows.first(where: { $0.id == selected }) {
                            Text("\(row.isMine ? "You" : row.shownName): \(RaceWording.ordinal(row.place)), \(RaceWording.steps(row.steps))")
                                .font(.wktLabel)
                                .foregroundColor(.earthCream)
                        }
                    }
                    .wktCard()
                }
                // No pokes on a final race (the next sync forgets them too).
                if !standings.isFinal, let pokes = model.env.coordinator.pokes {
                    RacePokeStrip(pokes: pokes, raceRecordName: race.recordName, rows: model.rows,
                                  now: model.env.now())
                }
                standingsSection
            }
            actions
        }
    }

    private var headerCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let race = model.race {
                HStack(spacing: 14) {
                    RaceEmojiTile(emoji: race.emoji, large: true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("First to \(RaceWording.steps(race.targetSteps))")
                            .font(.wktRowTitle)
                            .foregroundColor(.earthCream)
                        WktStatusChip(text: model.timeLine, dot: chipTint)
                    }
                    Spacer(minLength: 0)
                }
                WktDivider()
                Text(model.headline)
                    .font(.wktSection)
                    .foregroundColor(.earthCream)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("race.headline")
                if let standings = model.standings, let line = RaceWording.resultLine(standings) {
                    Text(line)
                        .font(.wktLabel)
                        .foregroundColor(standings.isFinal ? .earthGreen : .earthMuted)
                }
            }
        }
        .wktCard()
    }

    private var chipTint: Color {
        switch model.phase {
        case .running?: return .earthGreen
        case .upcoming?: return .accentInfo
        default: return .earthMuted
        }
    }

    @ViewBuilder
    private var notices: some View {
        if let failure = model.failure {
            noticeLine(.cloudError, failure, tint: .earthOrange)
        }
        if model.showsHealthHint {
            noticeLine(.openHealth, RaceWording.healthHint, tint: .accentHealth)
        }
        if model.isMuted && model.isJoined {
            noticeLine(.notificationsOff, RaceWording.mutedNotice, tint: .earthMuted)
                .accessibilityIdentifier("race.muted")
        }
        if model.isJoined, let pokes = model.env.coordinator.pokes {
            RacePokeMutedNotice(pokes: pokes, raceRecordName: model.recordName)
        }
    }

    private func noticeLine(_ symbol: WktSymbol, _ text: String, tint: Color) -> some View {
        RaceNoticeBanner(symbol: symbol, tint: tint, text: text)
    }

    private var standingsSection: some View {
        WktSection(title: "Standings") {
            VStack(spacing: 0) {
                ForEach(Array(model.rows.enumerated()), id: \.element.id) { index, row in
                    if index > 0 { WktDivider() }
                    standingRow(row)
                }
            }
            .wktCard()
        }
    }

    private func standingRow(_ row: RaceRacerRow) -> some View {
        let now = model.env.now()
        let label = row.isHidden || row.isMine ? nil : model.env.labels.label(for: row.account)
        return HStack(spacing: 12) {
            Text(RaceWording.ordinal(row.place))
                .font(.wktLabel.monospacedDigit())
                .foregroundColor(row.place == 1 ? .earthOrange : .earthMuted)
                .frame(minWidth: 30, alignment: .leading)
            Group {
                if row.isHidden {
                    Image(wkt: .person).wktIcon(.inline, tint: .earthMuted)
                } else {
                    Text(row.emoji).font(.system(size: 20)) // the racer's emoji (data)
                }
            }
            .frame(width: 36, height: 36)
            .background(row.isMine ? Color.earthOrangeFill : Color.earthRaised, in: Circle())
            .opacity(row.hasLeft ? 0.5 : 1)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(row.isMine ? "You" : (row.isHidden ? RaceRacerRow.hiddenName : row.generatedName))
                    .font(.wktRowTitle)
                    .foregroundColor(row.isMine ? .earthOrange : .earthCream)
                    .fixedSize(horizontal: false, vertical: true)
                if let label {
                    Text(label).font(.wktLabel).foregroundColor(.earthGreen)
                }
                RaceRecordLine(line: model.recordLines[row.id])
                Text(detailLine(row, now: now))
                    .font(.wktLabel.monospacedDigit())
                    .foregroundColor(.earthMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 4)
            if !row.isMine && !row.isHidden {
                rowMenu(row)
            }
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("race.row")
    }

    /// "22,640 steps · synced 2 h ago", with "left" for a racer who left.
    private func detailLine(_ row: RaceRacerRow, now: Date) -> String {
        // Each part kept on one line: "synced 2 h ago" never breaks inside.
        let synced = RaceWording.synced(row.syncedAt, now: now).replacingOccurrences(of: " ", with: "\u{00A0}")
        var parts = [RaceWording.steps(row.steps), synced]
        if row.hasLeft { parts.insert("left", at: 1) }
        return parts.joined(separator: " · ")
    }

    private func rowMenu(_ row: RaceRacerRow) -> some View {
        Menu {
            RacePokeMenuButton(model: model, row: row) { poking = row }
            if row.account != nil {
                Button {
                    labelText = model.env.labels.label(for: row.account) ?? ""
                    labelling = row
                } label: {
                    Label { Text(model.env.labels.label(for: row.account) == nil ? "Add a label" : "Edit label") }
                        icon: { Image(wkt: .edit) }
                }
                if model.env.labels.label(for: row.account) != nil {
                    Button {
                        model.setLabel("", for: row)
                    } label: {
                        Label { Text("Remove label") } icon: { Image(wkt: .dismiss) }
                    }
                }
            }
            if let race = model.race {
                CommunityReportButton("Report Racer", author: row.entry.author) {
                    report = CommunityReport(racer: row.entry, in: race)
                }
            }
        } label: {
            Image(wkt: .more).wktIcon(.row, tint: .earthMuted)
                .frame(width: 36, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("More for \(row.shownName)")
    }

    // MARK: - Actions

    @ViewBuilder
    private var actions: some View {
        if let race = model.race {
            VStack(spacing: 10) {
                if model.joiningOpen && !justCreated {
                    shareButton(race, compact: false)
                }
                if model.isCreator, let plan = model.deletionPlan {
                    WktSecondaryButton(title: plan == .cancel ? "Cancel Race" : "Delete Race", symbol: .discard) {
                        confirmDeletion = plan
                    }
                    .accessibilityIdentifier("race.delete")
                } else if model.isJoined {
                    WktSecondaryButton(title: "Leave Race", symbol: .close) { confirmLeave = true }
                        .accessibilityIdentifier("race.leave")
                }
            }
            .disabled(model.isBusy)
        }
    }

    private func shareButton(_ race: Race, compact: Bool) -> some View {
        ShareLink(item: RaceShareMessage.text(for: race, isCreator: model.isCreator, now: model.env.now()),
                  subject: Text(race.title)) {
            if compact {
                Text("Send Invite").font(.wktLabel.weight(.semibold)).foregroundColor(.earthGreen)
                    .frame(minHeight: 44)
            } else {
                WktSecondaryLabel(title: "Send Invite", symbol: .share)
            }
        }
        .accessibilityIdentifier("race.share")
    }

    @ToolbarContentBuilder
    private var toolbarMenu: some ToolbarContent {
        if let race = model.race, model.state == .racing || model.state == .joining {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    if model.isJoined {
                        Button(model.isMuted ? RaceWording.unmute : RaceWording.mute) {
                            Task { await model.setMuted(!model.isMuted) }
                        }
                        .accessibilityIdentifier("race.mute")
                        if let pokes = model.env.coordinator.pokes {
                            RacePokeMuteButton(pokes: pokes, raceRecordName: race.recordName)
                        }
                    }
                    CommunityReportButton("Report Race", author: race.author) { report = CommunityReport(race: race) }
                    if model.isJoined && model.isCreator {
                        Button("Leave Race", role: .destructive) { confirmLeave = true }
                    }
                } label: {
                    Image(wkt: .more).wktIcon(.row, tint: .earthCream)
                }
                .accessibilityLabel("More")
            }
        }
    }

    private var leaveMessage: String {
        RaceWording.leaveMessage(race: model.race, now: model.env.now(),
                                 recorded: model.race.map { model.env.history.entry(for: $0.recordName) != nil } ?? false)
    }

    private var deletionTitle: String {
        switch confirmDeletion {
        case .cancel?: return RaceDeletion.cancelTitle
        case .delete?: return RaceDeletion.deleteTitle
        case .request?: return RaceDeletion.requestTitle
        case nil: return ""
        }
    }

    private func leave() async {
        if await model.leave() {
            onGone(model.recordName)
            dismiss()
        }
    }

    private func deleteRace() async {
        switch await model.deleteRace() {
        case .deleted:
            onGone(model.recordName)
            dismiss()
        case .askInstead(let others):
            // Someone joined since this screen last looked: ask instead.
            confirmDeletion = .request(others: others)
        case .failed:
            break
        }
    }

    // MARK: - Join

    private var joinScreen: some View {
        VStack(alignment: .leading, spacing: WktSpacing.betweenSections) {
            if let race = model.race {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 14) {
                        RaceEmojiTile(emoji: race.emoji, large: true)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(race.title).font(.wktCardTitle).foregroundColor(.earthCream)
                                .fixedSize(horizontal: false, vertical: true)
                            Text("by \(race.authorName)").font(.wktLabel).foregroundColor(.earthMuted)
                        }
                    }
                    WktDivider()
                    joinFact(.target, "First to \(RaceWording.steps(race.targetSteps))")
                    joinFact(.calendarClock, "Starts \(RaceShareMessage.startText(race.startDate, now: model.env.now()))")
                    joinFact(.communityFill, racersLine)
                }
                .wktCard()

                if let refusal = model.joinRefusal {
                    noticeLine(.info, refusal.errorDescription ?? RaceWording.fallback, tint: .accentInfo)
                } else {
                    WktSection(title: "Your racer") {
                        VStack(alignment: .leading, spacing: 12) {
                            if let name = model.env.myName() {
                                Text("You'll race as \(name). Everyone in the race sees this name and your steps.")
                                    .font(.wktBodyText).foregroundColor(.earthCream)
                                    .fixedSize(horizontal: false, vertical: true)
                            } else {
                                Text("Everyone in the race sees your community name and your steps.")
                                    .font(.wktBodyText).foregroundColor(.earthCream)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            RaceEmojiGrid(options: RaceCreateModel.racerEmojis, selection: $joinEmoji)
                        }
                        .wktCard()
                    }
                    if let failure = model.failure {
                        noticeLine(.cloudError, failure, tint: .earthOrange)
                    }
                    WktPrimaryButton(title: model.isBusy ? "Joining…" : "Join Race", symbol: .joinPerson) {
                        termsGate.perform { Task { await model.join(emoji: joinEmoji) } }
                    }
                    .disabled(model.isBusy)
                    .accessibilityIdentifier("race.join")
                }
            }
        }
    }

    private var racersLine: String {
        let rows = model.rows
        guard !rows.isEmpty else { return "No racers yet" }
        let emojis = rows.filter { !$0.isHidden }.map(\.emoji).joined(separator: " ")
        return "\(rows.count) of \(RaceRules.maxRacers) racers in  \(emojis)"
    }

    private func joinFact(_ symbol: WktSymbol, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(wkt: symbol).wktIcon(.row, tint: .earthGreen).frame(width: 24).accessibilityHidden(true)
            Text(text).font(.wktBodyText).foregroundColor(.earthCream)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// A grid of emoji to pick one from; the race's and the racer's.
struct RaceEmojiGrid: View {
    let options: [String]
    @Binding var selection: String

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 48), spacing: 8)], spacing: 8) {
            ForEach(options, id: \.self) { emoji in
                Button { selection = emoji } label: {
                    Text(emoji)
                        .font(.system(size: 26)) // emoji choices (data)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .wktChoiceBackground(selected: selection == emoji)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(emoji)
                .accessibilityAddTraits(selection == emoji ? .isSelected : [])
            }
        }
    }
}

/// The race's emoji on its green tile: the Races list (regular) and the
/// race's header and join screen (large).
struct RaceEmojiTile: View {
    let emoji: String
    var large = false

    var body: some View {
        Text(emoji)
            .font(.system(size: large ? 30 : 24)) // the race's emoji (data)
            .frame(width: large ? 56 : 44, height: large ? 56 : 44)
            .background(Color.earthGreen.opacity(0.16),
                        in: RoundedRectangle(cornerRadius: large ? 16 : 12, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// A one-line notice on the race screens (a failed refresh, the Health hint,
/// why joining is closed, a link to a race that's gone): a `WktBanner`.
struct RaceNoticeBanner: View {
    let symbol: WktSymbol
    let tint: Color
    let text: String

    var body: some View {
        WktBanner(symbol: symbol, tint: tint, title: text) { EmptyView() }
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}
