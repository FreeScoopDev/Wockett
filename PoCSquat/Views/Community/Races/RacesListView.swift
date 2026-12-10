import SwiftUI

/// Races (slice R2): the races this phone is in, grouped Running, Upcoming and
/// Finished, newest first. There is no browse or search: a race is joined only
/// through its link. Opened from the Community hub, or by a race link.
struct RacesListView: View {
    @State private var model: RacesListModel
    /// A race link: open this race once the screen is up.
    private let openRaceID: String?
    private let startCreating: Bool

    @Environment(\.scenePhase) private var scenePhase
    @State private var opened: RaceOpen?
    @State private var creating = false
    @State private var didHandleStart = false
    /// "That race isn't available", for a link to a race that is gone.
    @State private var notice: String?

    init(env: RaceEnvironment = .live, openRaceID: String? = nil, startCreating: Bool = false) {
        _model = State(initialValue: RacesListModel(env: env))
        self.openRaceID = openRaceID
        self.startCreating = startCreating
    }

    var body: some View {
        ZStack {
            Color.earthBg.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: WktSpacing.betweenSections) {
                    if let notice {
                        RaceNoticeBanner(symbol: .info, tint: .earthOrange, text: notice)
                            .accessibilityElement(children: .contain)
                            .accessibilityIdentifier("races.notice")
                    }
                    if let failure = model.failure {
                        RaceNoticeBanner(symbol: .cloudError, tint: .earthOrange, text: failure)
                    }
                    if model.items.isEmpty {
                        if model.didLoad {
                            WktEmptyState(symbol: .finish, tint: .earthGreen, title: "No races yet",
                                          message: "A race is a step race between friends: first to the target wins. Start one and send the link to the people you want to race.",
                                          actionTitle: "Start a race") { creating = true }
                                .frame(maxWidth: .infinity)
                                .padding(.top, 40)
                        } else {
                            ProgressView().tint(.earthGreen).frame(maxWidth: .infinity).padding(.top, 40)
                        }
                    } else {
                        group("Running", model.running)
                        group("Upcoming", model.upcoming)
                        group("Finished", model.finished)
                    }
                    RaceRewardsSection(env: model.env, refresh: model.items.map(\.id) + [model.didLoad ? "loaded" : "", model.historyMark])
                }
                .padding(.horizontal, WktSpacing.screen)
                .padding(.vertical, 8)
            }
            .refreshable {
                // A link that failed to open is tried again only here, never
                // because the screen reappeared (`RacesListModel.openLink`).
                await openLink(retry: true)
                await model.load()
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("races.root")
        .navigationTitle("Races")
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { creating = true } label: { Image(wkt: .add).wktIcon(.row, tint: .earthGreen) }
                    .accessibilityLabel("Start a race")
                    .accessibilityIdentifier("races.start")
            }
        }
        .navigationDestination(item: $opened) { open in
            RaceTrackView(recordName: open.recordName, race: open.race, env: model.env,
                          justCreated: open.justCreated) { gone in model.remove(gone) }
                .id(open.id)
        }
        .sheet(isPresented: $creating) {
            NavigationStack {
                RaceCreateView(env: model.env) { race in
                    creating = false
                    opened = RaceOpen(recordName: race.recordName, race: race, justCreated: true)
                }
            }
        }
        .task {
            if startCreating, !didHandleStart {
                didHandleStart = true
                creating = true
            }
            await openLink(retry: false)
            await model.load()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await model.load() } }
        }
    }

    private func openLink(retry: Bool) async {
        guard let openRaceID else { return }
        switch await model.openLink(openRaceID, retry: retry) {
        case .open(let race)?:
            notice = nil
            opened = RaceOpen(recordName: openRaceID, race: race, justCreated: false)
        case .notice(let text)?: notice = text
        case nil: break
        }
    }

    @ViewBuilder
    private func group(_ title: String, _ items: [RacesListModel.Item]) -> some View {
        if !items.isEmpty {
            WktSection(title: title) {
                VStack(spacing: 0) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                        if index > 0 { WktDivider() }
                        Button {
                            opened = RaceOpen(recordName: item.id, race: item.race, justCreated: false)
                        } label: {
                            raceRow(item)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("races.row")
                    }
                }
                .wktCard()
            }
        }
    }

    private func raceRow(_ item: RacesListModel.Item) -> some View {
        let now = model.env.now()
        let standings = item.snapshot.standings
        let rows = RaceRacerRow.rows(from: standings, isMine: model.env.service.isMine, labels: model.env.labels)
        return HStack(spacing: 12) {
            RaceEmojiTile(emoji: item.race.emoji)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.race.title)
                    .font(.wktRowTitle)
                    .foregroundColor(.earthCream)
                    .fixedSize(horizontal: false, vertical: true)
                Text(RaceWording.headline(rows: rows, standings: standings, race: item.race, now: now))
                    .font(.wktLabel)
                    .foregroundColor(.earthCream)
                    .fixedSize(horizontal: false, vertical: true)
                Text(RaceWording.timeLine(race: item.race, standings: standings, now: now))
                    .font(.wktLabel)
                    .foregroundColor(.earthMuted)
            }
            Spacer(minLength: 4)
            RaceFinishedPlaceMark(standings: standings)
            Image(wkt: .chevronRight).wktIcon(.inline, tint: .earthMuted).accessibilityHidden(true)
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
    }
}

/// The Races screen as the Community hub pushes it. Equatable, so a run of
/// the hub's destination closure with the same link builds nothing new.
/// The stack runs that closure again on every update while a push is
/// animating, and a new `RacesListView` value (its model is made in `init`)
/// always differs from the last, so its body ran, which updated the stack,
/// which ran the closure again. A race link pushes the race from the Races
/// screen as soon as it has it, during the Races screen's own push (at once
/// from the Debug seed): the push never finished, the screen redrew without
/// end and stopped taking taps (2026-12-10).
struct RacesListDestination: View, Equatable {
    var openRaceID: String?
    var startCreating = false

    var body: some View {
        RacesListView(openRaceID: openRaceID, startCreating: startCreating)
    }
}

/// One race to open. Its own `id`, so the same race opened twice is a new push.
struct RaceOpen: Identifiable, Hashable {
    let id = UUID()
    let recordName: String
    let race: Race?
    let justCreated: Bool

    static func == (lhs: RaceOpen, rhs: RaceOpen) -> Bool { lhs.id == rhs.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

// MARK: - Hub card

/// The Races card on the Community hub, beside Challenges. Reads only what
/// this phone remembers (no network), so the hub loads no faster or slower.
struct RacesHubCard: View {
    let joinedCount: Int
    let onOpen: () -> Void
    let onStart: () -> Void

    var body: some View {
        WktSection(title: "Races", actionTitle: "All", action: onOpen, actionIdentifier: "races.all") {
            HStack(spacing: 12) {
                WktIconBadge(symbol: .finish, tint: .earthOrange)
                VStack(alignment: .leading, spacing: 2) {
                    Text(joinedCount == 0 ? "Race your friends" : "You're in \(joinedCount) race\(joinedCount == 1 ? "" : "s")")
                        .font(.wktRowTitle)
                        .foregroundColor(.earthCream)
                    Text("First to the step target wins. Friends join by your link.")
                        .font(.wktLabel)
                        .foregroundColor(.earthMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
                if joinedCount == 0 {
                    WktPillButton(title: "Start", action: onStart)
                } else {
                    Image(wkt: .chevronRight).wktIcon(.inline, tint: .earthMuted).accessibilityHidden(true)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture(perform: onOpen)
            .wktCard()
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("races.card")
    }
}
