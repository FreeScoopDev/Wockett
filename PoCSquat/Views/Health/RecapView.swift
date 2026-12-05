import SwiftUI
import UIKit

// MARK: - Year in review
//
// Health → Insights → Year in review. The numbers are `RecapSummary`'s (see
// there for what counts); this file draws them. The card on screen is the
// image that is shared: one view, drawn at a fixed size in the dark palette,
// so the picture is the same whatever the phone's text size or appearance.
// Nothing is uploaded and no link is attached: the share sheet gets the
// image alone.

// MARK: Card

/// Pure value view, no environment objects, so `ImageRenderer` can draw it.
///
/// Like `ActivitySummaryCard`, it keeps fixed point sizes on purpose: the
/// type scale grows with Dynamic Type, and this card is a fixed-size picture.
/// Colours are the design system's, resolved in the dark appearance.
struct RecapCard: View {
    static let size = CGSize(width: 360, height: 480)
    /// The shared image is 1080 × 1440 pixels.
    static let renderScale: CGFloat = 3

    let stats: RecapStats
    let periodLabel: String

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            brand
            Spacer(minLength: 0)
            Text(periodLabel)
                .font(Self.rounded(22, .heavy))
                .foregroundColor(.earthCream)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(RecapText.distance(stats.distanceMeters, metric: stats.metric))
                .font(Self.rounded(54, .heavy))
                .foregroundColor(.earthGreen)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .padding(.top, 2)
            Text(RecapText.across(stats))
                .font(Self.rounded(15))
                .foregroundColor(.earthMuted)
            Spacer(minLength: 0)
            tiles
            if !stats.pets.isEmpty {
                Spacer(minLength: 0)
                pets
            }
            Spacer(minLength: 0)
        }
        .padding(22)
        .frame(width: Self.size.width, height: Self.size.height, alignment: .topLeading)
        .background(Color.earthCard)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Color.earthStroke, lineWidth: 1))
        .environment(\.colorScheme, .dark)
    }

    private static func rounded(_ size: CGFloat, _ weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }

    /// The one place the card names the app.
    private var brand: some View {
        HStack(spacing: 8) {
            WockettMarkView()
                .frame(width: 26, height: 26)
            Text("Wockett")
                .font(Self.rounded(15, .heavy))
                .foregroundColor(.earthCream)
        }
    }

    private var tiles: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                tile("Active days", stats.activeDays.formatted())
                tile("Longest streak", RecapText.days(stats.longestStreakDays))
            }
            HStack(spacing: 8) {
                tile("Longest outing", RecapText.distance(stats.longestOutingMeters, metric: stats.metric))
                tile("Active time", InsightsText.duration(stats.duration))
            }
        }
    }

    private func tile(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(Self.rounded(20, .heavy))
                .foregroundColor(.earthCream)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(label)
                .font(Self.rounded(12, .bold))
                .foregroundColor(.earthMuted)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(Color.earthRaised, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var pets: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(stats.pets.prefix(RecapText.petLimit).enumerated()), id: \.offset) { _, pet in
                HStack(spacing: 8) {
                    Text(pet.emoji).font(Self.rounded(15))
                    Text(pet.name)
                        .font(Self.rounded(15, .heavy))
                        .foregroundColor(.earthCream)
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    Text(RecapText.petDetail(pet, metric: stats.metric))
                        .font(Self.rounded(13, .bold))
                        .foregroundColor(.earthOrange)
                        .lineLimit(1)
                        .layoutPriority(1)
                }
            }
            if let more = RecapText.morePets(stats) {
                Text(more)
                    .font(Self.rounded(13, .bold))
                    .foregroundColor(.earthMuted)
            }
        }
    }

    /// The card as the image that is shared: the same view, at the fixed
    /// size, scale and appearance, whatever the phone's settings.
    @MainActor
    static func image(stats: RecapStats, periodLabel: String) -> UIImage? {
        let renderer = ImageRenderer(content: RecapCard(stats: stats, periodLabel: periodLabel)
            .environment(\.dynamicTypeSize, .large))
        renderer.scale = renderScale
        renderer.proposedSize = ProposedViewSize(size)
        return renderer.uiImage
    }
}

// MARK: Screen

/// The rendered card, as the share sheet's item.
struct RecapShareImage: Identifiable {
    let id = UUID()
    let image: UIImage
}

struct RecapView: View {
    @EnvironmentObject private var historyStore: WalkHistoryStore
    @EnvironmentObject private var petStore: PetStore

    @State private var year: Int?
    @State private var month: Int?
    @State private var shareImage: RecapShareImage?

    private let calendar = Calendar.current
    private var now: Date { Date() }
    private var sessions: [WalkSession] { historyStore.sessions }

    private var selectedYear: Int {
        year ?? RecapSummary.defaultPeriod(sessions, now: now, calendar: calendar).year
    }

    private var period: RecapPeriod {
        if let month { return .month(year: selectedYear, month: month) }
        return .year(selectedYear)
    }

    var body: some View {
        let stats = RecapSummary.stats(sessions, pets: petStore.pets, period: period, calendar: calendar,
                                       metric: RouteElevation.defaultMetric)
        let label = RecapText.periodLabel(period, now: now, calendar: calendar)
        ZStack {
            Color.earthBg.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: WktSpacing.betweenSections) {
                    periodControls
                    if stats.isEmpty {
                        Text(RecapText.empty(period, now: now, calendar: calendar))
                            .font(.wktBodyText)
                            .foregroundColor(.earthMuted)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("recap.empty")
                    } else {
                        cardPreview(stats, label: label)
                        Text("From the walks, runs, hikes, rides and indoor walks recorded in Wockett. "
                             + "The picture is made on this phone.")
                            .font(.wktLabel)
                            .foregroundColor(.earthMuted)
                            .fixedSize(horizontal: false, vertical: true)
                        WktPrimaryButton(title: "Share", symbol: .share) {
                            shareImage = RecapCard.image(stats: stats, periodLabel: label).map(RecapShareImage.init)
                        }
                        .accessibilityLabel("Share \(label) as a picture")
                        .accessibilityIdentifier("recap.share")
                    }
                }
                .padding(.horizontal, WktSpacing.screen)
                .padding(.top, 8)
                .padding(.bottom, WktSpacing.betweenSections)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("recap.root")
        .navigationTitle("Year in review")
        .navigationBarTitleDisplayMode(.large)
        // `item:`, so the sheet is built with the image it was opened for.
        // The image alone: no caption, no link.
        .sheet(item: $shareImage) { ActivityShareSheet(activityItems: [$0.image]) }
    }

    // MARK: Period

    @ViewBuilder private var periodControls: some View {
        let years = RecapSummary.years(sessions, now: now, calendar: calendar)
        let months = RecapSummary.months(sessions, in: selectedYear, calendar: calendar)
        VStack(alignment: .leading, spacing: 12) {
            if years.count > 1 {
                WktSegmentedPicker(selection: Binding(get: { selectedYear },
                                                      set: { year = $0; month = nil }),
                                   options: years.map { .init(value: $0, title: RecapText.year(.year($0), calendar: calendar)) })
                    .accessibilityIdentifier("recap.year")
            }
            if !months.isEmpty {
                WktFlowRow {
                    WktChoiceChip(title: "Whole year", selected: month == nil) { month = nil }
                    ForEach(months, id: \.self) { m in
                        if case .month(_, let number) = m {
                            WktChoiceChip(title: RecapText.monthChip(m, calendar: calendar),
                                          selected: month == number) { month = number }
                                .accessibilityLabel(RecapText.name(m, calendar: calendar))
                        }
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("recap.months")
            }
        }
    }

    // MARK: Card

    /// The card scaled to the screen's width; VoiceOver reads it as one element.
    private func cardPreview(_ stats: RecapStats, label: String) -> some View {
        GeometryReader { geo in
            let scale = min(1, geo.size.width / RecapCard.size.width)
            RecapCard(stats: stats, periodLabel: label)
                .scaleEffect(scale, anchor: .topLeading)
                .frame(width: geo.size.width, height: RecapCard.size.height * scale, alignment: .topLeading)
        }
        .aspectRatio(RecapCard.size.width / RecapCard.size.height, contentMode: .fit)
        .frame(maxWidth: RecapCard.size.width)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(RecapText.accessibilityLabel(stats, now: now, calendar: calendar))
        .accessibilityIdentifier("recap.card")
    }
}
