import SwiftUI
import MapKit

// MARK: - Community Hub View
//
// A dashboard since 2026-09-26 (the "A+" mockup): your progress, your challenge,
// the next badge, your crew's week, the latest posts, top community routes
// and official trails nearby. Every section is Home's card with Home's
// section heading above it (`wktCard`, `WktSection`), so the tab reads as
// the same app. Before, it was four menu rows and three of them said the same thing
// whatever was happening. The decisions are in `CommunityHubSummary`, the
// CloudKit reads in `CommunityHubModel`.

struct CommunityHubView: View {
    @EnvironmentObject private var tabRouter: TabRouter
    @EnvironmentObject private var historyStore: WalkHistoryStore
    @EnvironmentObject private var petStore: PetStore
    @EnvironmentObject private var routeManager: RouteManager
    @EnvironmentObject private var routeStore: CustomRouteStore
    @EnvironmentObject private var stepManager: StepManager
    @Environment(CommunityRoutesModel.self) private var communityRoutesModel
    @Environment(\.dynamicTypeSize) private var typeSize

    var streakStore: StreakStore = .shared

    @State private var model = CommunityHubModel()
    /// The report in progress from any hub row. Hosted here, not on the row:
    /// a row can leave the screen mid-alert (a refresh, a location fix that
    /// reorders the top routes) and would take the alert with it.
    @State private var hubReport: CommunityReport?
    @State private var hubDeletion: CommunityDeletionRequest?
    @State private var hubChallengeDeletion: WalkChallenge?
    /// Holds a community action until the Terms are agreed to (CommunityTermsGate).
    @State private var termsGate = CommunityTermsGate()
    @State private var trailFinder = TrailFinder()

    @State private var pushBadges       = false
    @State private var pushFeed         = false
    @State private var pushChallenges   = false
    @State private var pushNewChallenge = false
    @State private var pushRoutes       = false
    @State private var pushMyRoutes     = false
    @State private var pushPets         = false
    @State private var pushLinkedChallenge = false
    @State private var pushRaces        = false
    @State private var pushNewRace      = false
    @State private var pushLinkedRace   = false
    /// The race a link asked for, opened by the Races screen it pushes.
    @State private var linkedRace: LinkedChallengeRequest?
    /// The challenge a link asked for, opened by the Challenges list it pushes.
    @State private var linkedChallenge: LinkedChallengeRequest?

    private var sessions: [WalkSession] { historyStore.sessions }
    private var currentStreak: Int { streakStore.currentStreak }

    var body: some View {
        ZStack {
            Color.earthBg.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: WktSpacing.betweenSections) {
                    youCard
                    challengeCard
                    RacesHubCard(joinedCount: RaceEnvironment.live.service.joinedRaceNames.count,
                                 onOpen: { pushRaces = true }, onStart: { pushNewRace = true })
                    badgeCard
                    crewCard
                    feedCard
                    routesSection
                    trailsCard
                }
                .padding(.horizontal, WktSpacing.screen)
                .padding(.top, 8)
                .padding(.bottom, WktSpacing.betweenSections)
            }
            .refreshable {
                await model.load(sessions: sessions, force: true)
                await communityRoutesModel.load(force: true)
                refreshTrails()
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("community.root")
        .navigationTitle("Community")
        .navigationBarTitleDisplayMode(.large)
        .likeErrorAlert($model.likeError)
        .communityTermsSheet($termsGate)
        .communityReporting($hubReport) { report in
            model.hide(report.recordID)
            communityRoutesModel.routes.removeAll { $0.id == report.recordID }
        }
        .challengeDeleting($hubChallengeDeletion) { deleted in model.hide(deleted.id) }
        .communityDeleting($hubDeletion) { deleted in
            model.hide(deleted.recordID)
            communityRoutesModel.routes.removeAll { $0.id == deleted.recordID }
        }
        .navigationDestination(isPresented: $pushBadges) { BadgesContentView() }
        .navigationDestination(isPresented: $pushFeed) { AchievementFeedContentView() }
        .navigationDestination(isPresented: $pushChallenges) { ChallengesContentView() }
        .navigationDestination(isPresented: $pushNewChallenge) { ChallengesContentView(startCreating: true) }
        .navigationDestination(isPresented: $pushRoutes) { CommunityRoutesView() }
        .navigationDestination(isPresented: $pushLinkedChallenge) {
            // A new identity per link: a second link while the first one's
            // screen is still open builds a fresh list that opens the new one,
            // instead of reusing the old list, which has already opened its own.
            if let linkedChallenge {
                ChallengesContentView(openChallengeID: linkedChallenge.recordName)
                    .id(linkedChallenge.id)
            }
        }
        .navigationDestination(isPresented: $pushRaces) { RacesListDestination() }
        .navigationDestination(isPresented: $pushNewRace) { RacesListDestination(startCreating: true) }
        .navigationDestination(isPresented: $pushLinkedRace) {
            if let linkedRace {
                RacesListDestination(openRaceID: linkedRace.recordName)
                    .id(linkedRace.id)
            }
        }
        .navigationDestination(isPresented: $pushMyRoutes) {
            CustomRoutesListView(store: routeStore, historyStore: historyStore)
        }
        .navigationDestination(isPresented: $pushPets) {
            PetManagementView(historyStore: historyStore, defaultGoal: stepManager.currentGoal)
        }
        // `initial`: a link that switches to this tab can set the destination
        // before this view exists, and onChange alone only sees later changes.
        .onChange(of: tabRouter.pendingCommunityDestination, initial: true) { _, dest in
            guard let dest else { return }
            switch dest {
            case .badges:          pushBadges     = true
            case .achievementFeed: pushFeed       = true
            case .challenges:      pushChallenges = true
            case .communityRoutes: pushRoutes     = true
            case .challenge(let recordName):
                // Whatever the Community tab was showing gives way to the link.
                pushBadges = false; pushFeed = false; pushChallenges = false; pushNewChallenge = false
                pushRoutes = false; pushMyRoutes = false; pushPets = false
                pushRaces = false; pushNewRace = false; pushLinkedRace = false
                linkedChallenge     = LinkedChallengeRequest(recordName: recordName)
                pushLinkedChallenge = true
            case .races:           pushRaces      = true
            case .race(let recordName):
                pushBadges = false; pushFeed = false; pushChallenges = false; pushNewChallenge = false
                pushRoutes = false; pushMyRoutes = false; pushPets = false
                pushLinkedChallenge = false; pushRaces = false; pushNewRace = false
                linkedRace     = LinkedChallengeRequest(recordName: recordName)
                pushLinkedRace = true
            }
            tabRouter.pendingCommunityDestination = nil
        }
        .onChange(of: routeManager.lastLocation) { _, _ in refreshTrails() }
        .task { await CommunityNameService.shared.refreshDisplayName() }
        .task {
            refreshTrails()
            await model.load(sessions: sessions)
            await communityRoutesModel.load()
            if routeManager.lastLocation == nil, !isWKTUITestMode {
                routeManager.lastLocation = await routeManager.fetchCurrentLocation()
            }
        }
    }

    // MARK: - You

    private var youCard: some View {
        let earned = CommunityHubSummary.earnedCount(walkBadges, sessions: sessions, currentStreak: currentStreak)
        let name = CommunityNameService.shared.displayName
        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                avatar(name, size: 48, tint: .earthGreenFill, filled: true)
                VStack(alignment: .leading, spacing: 2) {
                    WktUsernameText(name: name)
                        .font(.wktCardTitle)
                        .foregroundColor(.earthCream)
                    // Not "your week": the streak and badges are all-time,
                    // the rank is the current challenge, Wocketts a total.
                    Text("Your progress")
                        .font(.wktBodyText)
                        .foregroundColor(.earthMuted)
                }
            }
            // Rows of two at the accessibility sizes: four to a row cut the
            // labels to "Day str…", "Challe…", "Wocke…".
            WktStatRow(spacing: 0, rowSpacing: 8) {
                youStat(value: "\(currentStreak)", label: "Day streak") { pushBadges = true }
                youStat(value: "\(earned)", label: "Badges") { pushBadges = true }
                youStat(value: model.visibleStanding.map { "#\($0.rank)" } ?? "–", label: "Challenge") { pushChallenges = true }
                youStat(value: model.receivedWocketts.map { "\($0)" } ?? "–", label: "Wocketts") { pushRoutes = true }
            }
            // What `CommunityRouteService.fetchReceivedWocketts` counts: votes
            // on the routes in this phone's published list, one per voter,
            // the author's own included.
            Text("Wocketts are votes on the routes you've shared from this phone, one per walker.")
                .font(.wktLabel.weight(.regular))
                .foregroundColor(.earthMuted)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("community.wockettsHelp")
            WktButtonRow {
                WktPrimaryButton(title: "Start a challenge") { pushNewChallenge = true }
            } secondary: {
                WktSecondaryButton(title: "Share a route") { pushMyRoutes = true }
            }
        }
        .wktCard()
    }

    private func youStat(value: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Text(value)
                    .font(.wktCardTitle)
                    .foregroundColor(.earthCream)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(label)
                    .font(.wktLabel)
                    .foregroundColor(.earthMuted)
                    .lineLimit(WktStatColumns.labelLineLimit(typeSize))
                    .multilineTextAlignment(WktStatColumns.labelAlignment(typeSize))
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(BounceButtonStyle(scale: 0.95))
        .accessibilityElement(children: .combine)
    }

    // MARK: - Challenge

    @ViewBuilder
    private var challengeCard: some View {
        if let challenge = model.visibleYourChallenge {
            yourChallengeCard(challenge)
        } else {
            WktSection(title: "Challenges", actionTitle: "All", action: { pushChallenges = true }, content: {
              VStack(alignment: .leading, spacing: 12) {
                if !model.visibleChallenges.isEmpty {
                    ForEach(model.visibleChallenges.prefix(2)) { challenge in
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(challenge.title)
                                    .font(.wktRowTitle)
                                    .foregroundColor(.earthCream)
                                Text("\(challenge.goalText) · \(challenge.timeRemainingText)")
                                    .font(.wktLabel)
                                    .foregroundColor(.earthMuted)
                            }
                            Spacer()
                            WktPillButton(title: "Join") { pushChallenges = true }
                        }
                        .contentShape(Rectangle())
                        .contextMenu {
                            CommunityReportButton("Report Challenge", author: challenge.author) { hubReport = CommunityReport(challenge: challenge) }
                            CommunityDeleteButton(author: challenge.author) { hubChallengeDeletion = challenge }
                        }
                    }
                } else if model.didLoad {
                    // The You card above already offers Start a challenge.
                    Text(model.challengesFailed
                         ? "Challenges couldn't load. Pull down to try again."
                         : "No challenges running right now. Start one and invite other walkers.")
                        .font(.wktBodyText)
                        .foregroundColor(.earthMuted)
                } else {
                    loadingRow
                }
              }
              .wktCard()
            })
        }
    }

    private func yourChallengeCard(_ challenge: WalkChallenge) -> some View {
        let progress = challenge.progress(for: model.yourValue)
        return WktSection(title: "Your challenge", actionTitle: "All", action: { pushChallenges = true }, content: {
          VStack(alignment: .leading, spacing: 14) {
            Button { pushChallenges = true } label: {
                HStack(spacing: 16) {
                    ZStack {
                        Circle().stroke(Color.earthTrack, lineWidth: 9)
                        Circle()
                            .trim(from: 0, to: progress)
                            .stroke(Color.earthGreen, style: StrokeStyle(lineWidth: 9, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        Text(WktPercent.text(progress))
                            .font(.wktHeading(17))
                            .foregroundColor(.earthCream)
                    }
                    .frame(width: 76, height: 76)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(challenge.title)
                            .font(.wktRowTitle)
                            .foregroundColor(.earthCream)
                        Text(challenge.progressDisplay(for: model.yourValue))
                            .font(.wktLabel)
                            .foregroundColor(.earthMuted)
                        HStack(spacing: 6) {
                            if let standing = model.visibleStanding {
                                chip("#\(standing.rank) of \(standing.total)", tint: .earthGreen)
                            }
                            chip(challenge.timeRemainingText, tint: .earthOrange)
                        }
                        .padding(.top, 2)
                    }
                    Spacer(minLength: 0)
                }
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            if let standing = model.visibleStanding,
               let nudge = CommunityHubSummary.nudge(goal: challenge.goalType, gap: standing.gapToAhead,
                                                     aheadName: standing.aheadName, rank: standing.rank,
                                                     activity: challenge.activityFilter) {
                Text(nudge)
                    .font(.wktBodyText)
                    .foregroundColor(.earthGreen)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.earthGreen.opacity(0.10), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            } else if model.visibleStanding?.rank == 1 {
                Text("You're in the lead. Keep it up.")
                    .font(.wktBodyText)
                    .foregroundColor(.earthGreen)
            }
          }
          .wktCard()
        })
    }

    // MARK: - Badges

    private var badgeCard: some View {
        let next = CommunityHubSummary.nextBadges(walkBadges, sessions: sessions, currentStreak: currentStreak)
        let remaining = next.first.flatMap {
            BadgeRemaining.text(for: $0.badge, sessions: sessions, currentStreak: currentStreak)
        }
        return WktSection(title: "Next badge", actionTitle: "All badges", action: { pushBadges = true }, content: {
          VStack(alignment: .leading, spacing: 12) {
            if let first = next.first {
                Button { pushBadges = true } label: {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 12) {
                            WktIconBadge(symbol: .badges, tint: .earthOrange)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(first.badge.name)
                                    .font(.wktRowTitle)
                                    .foregroundColor(.earthCream)
                                Text(first.badge.description)
                                    .font(.wktLabel)
                                    .foregroundColor(.earthMuted)
                            }
                            Spacer()
                            Text(WktPercent.text(first.progress))
                                .font(.wktRowTitle)
                                .foregroundColor(.earthOrange)
                        }
                        WktProgressBar(value: first.progress, tint: .earthOrange)
                        if let remaining {
                            Text(remaining)
                                .font(.wktLabel)
                                .foregroundColor(.earthMuted)
                                .frame(maxWidth: .infinity, alignment: .trailing)
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                if next.count > 1 {
                    // At the accessibility sizes the chips wrap to new lines
                    // instead of sharing one ("Warming…", "On a Roll…").
                    let row = WktNameLayout.stacks(typeSize)
                        ? AnyLayout(WktFlowRow(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
                    row {
                        ForEach(next.dropFirst(), id: \.badge.id) { item in
                            chip("\(item.badge.name) · \(WktPercent.text(item.progress))", tint: .earthMuted)
                        }
                    }
                }
            } else {
                Text("Every badge earned. All \(walkBadges.count) of them.")
                    .font(.wktBodyText)
                    .foregroundColor(.earthMuted)
            }
          }
          .wktCard()
        })
    }

    // MARK: - Crew

    private var crewCard: some View {
        let pets = petStore.pets
        return WktSection(title: "Crew walks, last 7 days", actionTitle: "Manage", action: { pushPets = true }, content: {
          VStack(alignment: .leading, spacing: 14) {
            if pets.isEmpty {
                HStack(spacing: 12) {
                    WktIconBadge(symbol: .pets)
                    Text("Add your pets to see the walks you take together.")
                        .font(.wktBodyText)
                        .foregroundColor(.earthMuted)
                }
            } else {
                let week = CommunityHubSummary.crewWeek(pets: pets.map { ($0.id, $0.name) }, sessions: sessions)
                ForEach(week) { pet in
                    crewRow(pet, tint: pets.first { $0.id == pet.id }?.accentColor ?? .earthOrange)
                }
                if pets.count >= 2 {
                    let together = CommunityHubSummary.walksTogether(petIDs: pets.map(\.id), sessions: sessions)
                    WktDivider()
                    Text(together == 1 ? "1 walk together in the last 7 days"
                                       : "\(together) walks together in the last 7 days")
                        .font(.wktBodyText)
                        .foregroundColor(.earthCream)
                }
            }
          }
          .wktCard()
        })
    }

    private func crewRow(_ pet: CommunityHubSummary.CrewWeek, tint: Color) -> some View {
        let peak = max(pet.daily.max() ?? 0, 1)
        let distance = MKDistanceFormatter.abbreviated.string(fromDistance: pet.meters)
        return HStack(spacing: 12) {
            avatar(pet.name, size: 40, tint: tint, filled: false)
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(pet.name)
                        .font(.wktRowTitle)
                        .foregroundColor(.earthCream)
                    Spacer()
                    Text("\(pet.walks) walk\(pet.walks == 1 ? "" : "s") · \(distance)")
                        .font(.wktLabel)
                        .foregroundColor(.earthMuted)
                }
                HStack(alignment: .bottom, spacing: 4) {
                    ForEach(Array(pet.daily.enumerated()), id: \.offset) { _, meters in
                        Capsule()
                            .fill(meters > 0 ? tint : Color.earthTrack)
                            .frame(height: meters > 0 ? max(6, 24 * meters / peak) : 4)
                            .frame(maxWidth: .infinity)
                    }
                }
                .frame(height: 24, alignment: .bottom)
                .accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: - Feed

    @ViewBuilder
    private var feedCard: some View {
        if !model.posts.isEmpty || (model.didLoad && !model.feedFailed) {
            WktSection(title: "From the community", actionTitle: "See all", action: { pushFeed = true }, content: {
                VStack(alignment: .leading, spacing: 4) {
                    if model.visiblePosts.isEmpty {
                        Text("No milestones shared yet. Earn a badge and share it.")
                            .font(.wktBodyText)
                            .foregroundColor(.earthMuted)
                    }
                    ForEach(Array(model.visiblePosts.enumerated()), id: \.element.id) { index, post in
                        if index > 0 { WktDivider() }
                        feedRow(post)
                    }
                }
                .wktCard()
            })
        }
    }

    private func feedRow(_ post: AchievementPost) -> some View {
        let liked = model.isLiked(post.id)
        let when = Self.relative(post.createdAt)
        // At the accessibility sizes the name takes a line of its own and the
        // Like button goes under the text, giving the name the row's width.
        let stacked = WktNameLayout.stacks(typeSize)
        return HStack(spacing: 12) {
            avatar(post.authorName, size: 40, tint: Self.nameTint(post.authorName), filled: false)
            VStack(alignment: .leading, spacing: 2) {
                if stacked {
                    VStack(alignment: .leading, spacing: 0) {
                        WktUsernameText(name: post.authorName)
                        Text("earned \(post.badgeName)")
                    }
                    .font(.wktRowTitle)
                    .foregroundColor(.earthCream)
                    .accessibilityElement(children: .combine)
                } else {
                    Text("\(post.authorName) earned \(post.badgeName)")
                        .font(.wktRowTitle)
                        .foregroundColor(.earthCream)
                }
                Text(post.message.isEmpty ? when : "\u{201C}\(post.message)\u{201D} · \(when)")
                    .font(.wktLabel)
                    .foregroundColor(.earthMuted)
                    .lineLimit(2)
                if stacked { likeButton(post, liked: liked) }
            }
            Spacer(minLength: 0)
            if !stacked { likeButton(post, liked: liked) }
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .contextMenu {
            CommunityReportButton("Report Post", author: post.author) { hubReport = CommunityReport(post: post) }
            CommunityDeleteButton(author: post.author) { hubDeletion = CommunityDeletionRequest(kind: .post, recordID: post.id) }
        }
    }

    private func likeButton(_ post: AchievementPost, liked: Bool) -> some View {
        Button { termsGate.perform { model.markLiked(post) } } label: {
            HStack(spacing: 4) {
                Image(wkt: .like).wktIcon(.inline, tint: .accentRun, filled: liked)
                Text("\(post.likes)")
                    .font(.wktLabel)
                    .foregroundColor(.earthCream)
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 30)
            .background(Color.earthRaised, in: Capsule())
            .padding(.vertical, 7)
            .contentShape(Rectangle())
        }
        .buttonStyle(BounceButtonStyle(scale: 0.93))
        .disabled(liked)
        .accessibilityLabel(liked ? "Liked, \(post.likes) likes" : "Like, \(post.likes) likes")
    }

    // MARK: - Community routes

    @ViewBuilder
    private var routesSection: some View {
        let top = CommunityHubSummary.topRoutes(communityRoutesModel.visibleRoutes, near: routeManager.lastLocation)
        if !top.isEmpty {
            WktSection(title: "Top community routes", actionTitle: "See all", action: { pushRoutes = true }, content: {
                ScrollView(.horizontal, showsIndicators: false) {
                    // Top-aligned: at the accessibility sizes the cards can
                    // differ in height.
                    HStack(alignment: .top, spacing: WktSpacing.betweenCards) {
                        ForEach(Array(top.enumerated()), id: \.element.id) { rank, route in
                            routeTile(route, rank: rank + 1)
                        }
                    }
                    .padding(.horizontal, WktSpacing.screen)
                }
                .padding(.horizontal, -WktSpacing.screen)
            })
        }
    }

    private func routeTile(_ route: SharedRoute, rank: Int) -> some View {
        let away = CommunityHubSummary.distanceToStart(of: route, from: routeManager.lastLocation)
        let detail = [route.distanceText, route.difficulty.rawValue,
                      away.map { "\(MKDistanceFormatter.abbreviated.string(fromDistance: $0)) away" }]
            .compactMap { $0 }.joined(separator: " · ")
        return Button { pushRoutes = true } label: {
            VStack(alignment: .leading, spacing: 0) {
                ZStack(alignment: .topLeading) {
                    RouteShape(points: route.waypoints)
                        .stroke(Color.earthGreen, style: StrokeStyle(lineWidth: 3.5, lineCap: .round, lineJoin: .round))
                        .padding(18)
                        .frame(height: 104)
                        .frame(maxWidth: .infinity)
                        .background(Color.earthGreen.opacity(0.10))
                    HStack(spacing: 4) {
                        Image(wkt: .wockett).wktIcon(.inline, tint: .white, filled: true, onFill: true)
                        Text("#\(rank) · \(route.wocketts)")
                            .font(.wktLabel)
                            .foregroundColor(.white)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.accentRideFill)
                    .clipShape(Capsule())
                    .padding(10)
                }
                // The card grows taller at the accessibility sizes rather
                // than cut the detail to "9.1 mi · Hard · 1…".
                VStack(alignment: .leading, spacing: 3) {
                    Text(route.name)
                        .font(.wktRowTitle)
                        .foregroundColor(.earthCream)
                        .lineLimit(WktNameLayout.lineLimit(typeSize))
                    Text(WktNameLayout.keepingUnits(detail))
                        .font(.wktLabel)
                        .foregroundColor(.earthMuted)
                        .lineLimit(WktNameLayout.lineLimit(typeSize))
                    // A username is one word: never broken, cut only if it
                    // alone is wider than the card.
                    Text("by \(route.authorName)")
                        .font(.wktLabel)
                        .foregroundColor(.earthMuted)
                        .lineLimit(WktNameLayout.authorLineLimit(typeSize))
                }
                .padding(WktSpacing.cardPadding)
            }
            .frame(width: 220, alignment: .leading)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .wktCardBackground()
        }
        .buttonStyle(BounceButtonStyle(scale: 0.97))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(route.name), number \(rank), \(route.wocketts) wocketts, \(detail)")
        .contextMenu {
            CommunityReportButton("Report Route", author: route.author) { hubReport = CommunityReport(route: route) }
            CommunityDeleteButton(author: route.author) { hubDeletion = CommunityDeletionRequest(kind: .route, recordID: route.id) }
        }
    }

    // MARK: - Trails

    @ViewBuilder
    private var trailsCard: some View {
        // Named trails only: this card calls them "Official", and a path titled
        // by what it is ("Paved Footpath") is not an official trail.
        let nearby = Array(trailFinder.items.filter(\.isOfficial).prefix(3))
        if !nearby.isEmpty {
            WktSection(title: "Trails near you", actionTitle: "Open Trails", action: { openTrails(nil) }, content: {
              VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(nearby.enumerated()), id: \.element.id) { index, trail in
                    if index > 0 { WktDivider() }
                    Button { openTrails(trail.id) } label: {
                        // At the accessibility sizes the chip goes under the
                        // name: beside it, it cut the name to "Little R…".
                        let stacked = WktNameLayout.stacks(typeSize)
                        HStack(spacing: 12) {
                            WktIconBadge(symbol: trail.isLoop ? .loop : .routeTrail)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(trail.name)
                                    .font(.wktRowTitle)
                                    .foregroundColor(.earthCream)
                                    .lineLimit(WktNameLayout.lineLimit(typeSize))
                                Text(WktNameLayout.keepingUnits(trailDetail(trail)))
                                    .font(.wktLabel)
                                    .foregroundColor(.earthMuted)
                                    .lineLimit(WktNameLayout.lineLimit(typeSize))
                                if stacked {
                                    chip("Official", tint: .earthGreen)
                                        .padding(.top, 4)
                                }
                            }
                            Spacer(minLength: 0)
                            if !stacked {
                                chip("Official", tint: .earthGreen)
                            }
                        }
                        .padding(.vertical, 8)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .combine)
                }
                TrailCreditLine()
                    .padding(.top, 6)
              }
              .wktCard()
            })
        }
    }

    private func trailDetail(_ trail: TrailListItem) -> String {
        let length = MKDistanceFormatter.abbreviated.string(fromDistance: trail.lengthMeters)
        var parts = [trail.isLoop ? "\(length) loop" : length]
        if let surface = trail.surfaceKind { parts.append(surface == .paved ? "Paved" : "Unpaved") }
        parts.append("\(MKDistanceFormatter.abbreviated.string(fromDistance: trail.distanceMeters)) away")
        return parts.joined(separator: " · ")
    }

    private func refreshTrails() {
        trailFinder.refresh(near: routeManager.lastLocation?.coordinate, grouped: true, cycling: false,
                            usesMiles: Locale.current.measurementSystem == .us)
    }

    private func openTrails(_ id: String?) {
        tabRouter.pendingRoutesDestination = .trails(openTrailID: id)
        tabRouter.selected = .routes
    }

    // MARK: - Pieces

    private func avatar(_ name: String, size: CGFloat, tint: Color, filled: Bool) -> some View {
        // At the accessibility sizes both letters shrink to fit the circle
        // rather than show "C…" (F5 audit C6).
        let fits = WktNameLayout.stacks(typeSize)
        return Text(CommunityHubSummary.initials(name))
            .font(.wktHeading(size * 0.34))
            .foregroundColor(filled ? .white : tint)
            .lineLimit(fits ? 1 : nil)
            .minimumScaleFactor(fits ? 0.4 : 1)
            .padding(.horizontal, fits ? size * 0.12 : 0)
            .frame(width: size, height: size)
            .background(filled ? tint : tint.opacity(0.14))
            .clipShape(Circle())
            .accessibilityHidden(true)
    }

    /// A tag on a row ("#3 of 12", "2 days left", "Official"): the shared
    /// status chip, led by a dot in the tag's colour.
    private func chip(_ text: String, tint: Color) -> some View {
        WktStatusChip(text: text, dot: tint)
    }

    private var loadingRow: some View {
        HStack(spacing: 8) {
            ProgressView().tint(.earthGreen)
            Text("Loading…")
                .font(.wktBodyText)
                .foregroundColor(.earthMuted)
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
    }

    /// One of four tints per name, the same every launch (String.hashValue is not).
    static func nameTint(_ name: String) -> Color {
        let tints: [Color] = [.earthGreen, .accentRide, .accentIndoor, .earthOrange]
        return tints[name.unicodeScalars.reduce(0) { $0 + Int($1.value) } % tints.count]
    }

    static func relative(_ date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .short
        return formatter.localizedString(for: date, relativeTo: Date())
    }
}

// MARK: - Route shape

/// A route's outline, scaled into the tile, for the carousel: cheaper than a
/// map snapshot per tile, and the shape is what tells routes apart.
private struct RouteShape: Shape {
    let points: [WaypointCoord]

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard points.count >= 2 else { return path }
        let lats = points.map(\.latitude), lons = points.map(\.longitude)
        guard let minLat = lats.min(), let maxLat = lats.max(),
              let minLon = lons.min(), let maxLon = lons.max() else { return path }
        let cosLat = cos(((minLat + maxLat) / 2) * .pi / 180)
        let width = max((maxLon - minLon) * cosLat, 1e-9), height = max(maxLat - minLat, 1e-9)
        let scale = min(rect.width / width, rect.height / height)
        let offsetX = rect.minX + (rect.width - width * scale) / 2
        let offsetY = rect.minY + (rect.height - height * scale) / 2
        for (i, p) in points.enumerated() {
            let point = CGPoint(x: offsetX + (p.longitude - minLon) * cosLat * scale,
                                y: offsetY + (maxLat - p.latitude) * scale)
            if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        return path
    }
}

/// One opened challenge link. Its own `id`, so the same challenge linked twice
/// is still a new request.
private struct LinkedChallengeRequest: Identifiable {
    let id = UUID()
    let recordName: String
}
