import SwiftUI
import UIKit

// Races (slice R4): the picture a racer shares of their own result. Rendered
// the way the Year in review card and `ActivitySummaryCard` are: one pure
// view at a fixed size, in the dark palette, with fixed point sizes, made
// into an image on this phone and handed to the share sheet alone (no
// caption, no link, no upload). It carries the viewer's own numbers only:
// no other racer's name, label, emoji or total.

// MARK: Content

/// Everything the card says, and nothing else: the card draws only these
/// fields, so a test on this value is a test on the picture's words.
struct RaceShareCardContent: Equatable {
    let raceTitle: String
    let raceEmoji: String
    let place: Int
    /// Another racer shares the viewer's place.
    let tied: Bool
    let racers: Int
    let steps: Int
    let target: Int
    /// Whole days from the start to the viewer's finish, or to the end of
    /// the race for a racer who didn't finish; at least 1.
    let days: Int
    let headline: String
    let subline: String

    var isPodium: Bool { place <= 3 }

    /// The card for the viewer of `result`, or nil when none is offered
    /// (`RaceResult.offersShareCard`).
    static func make(result: RaceResult, race: Race, standings: RaceStandings, now: Date) -> RaceShareCardContent? {
        guard result.offersShareCard, let mine = result.mine else { return nil }
        let tied = result.order.contains { !$0.isMine && $0.place == mine.place }
        let until = mine.timeTaken.map { race.startDate.addingTimeInterval($0) } ?? standings.endMoment ?? now
        let days = max(1, Int((until.timeIntervalSince(race.startDate) / 86_400).rounded(.up)))
        let headline: String
        let subline: String
        switch (mine.place, tied) {
        case (1, false):
            headline = "I won!"
            subline = result.kind == .noFinisher ? "Out in front at the deadline" : "First to the line"
        case (1, true):
            headline = "Tied for 1st!"
            subline = "Neck and neck to the end"
        case (2...3, _):
            headline = tied ? "Tied for \(RaceWording.ordinal(mine.place))!" : "\(RaceWording.ordinal(mine.place)) place!"
            subline = "Made the podium"
        default:
            headline = "\(RaceWording.ordinal(mine.place)) of \(result.order.count)"
            subline = "Every step counted. Rematch?"
        }
        return RaceShareCardContent(raceTitle: race.title, raceEmoji: race.emoji, place: mine.place, tied: tied,
                                    racers: result.order.count, steps: mine.steps, target: race.targetSteps,
                                    days: days, headline: headline, subline: subline)
    }

    /// The four tiles, label and value, in the card's order.
    func tiles(locale: Locale = .current) -> [(label: String, value: String)] {
        [("My steps", steps.formatted(.number.locale(locale))),
         ("Target", target.formatted(.number.locale(locale))),
         ("Racers", racers.formatted(.number.locale(locale))),
         (days == 1 ? "Day" : "Days", days.formatted(.number.locale(locale)))]
    }

    /// Every piece of text on the card.
    func allText(locale: Locale = .current) -> [String] {
        ["Wockett", raceEmoji, RaceWording.ordinal(place), headline, raceTitle, subline]
            + tiles(locale: locale).flatMap { [$0.label, $0.value] }
    }

    /// What VoiceOver says for the card preview.
    func spoken(locale: Locale = .current) -> String {
        let tiles = tiles(locale: locale).map { "\($0.label), \($0.value)" }.joined(separator: ". ")
        return "Share card. \(headline) \(raceTitle). \(subline). \(tiles)."
    }
}

// MARK: Card

/// Pure value view, no environment objects, so `ImageRenderer` can draw it.
/// Fixed point sizes on purpose, like `RecapCard`: it is a fixed-size picture.
struct RaceShareCard: View {
    static let size = CGSize(width: 360, height: 480)
    /// The shared image is 1080 × 1440 pixels.
    static let renderScale: CGFloat = 3

    let content: RaceShareCardContent

    private var tint: Color { RaceMedal.tint(content.place) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                WockettMarkView()
                    .frame(width: 26, height: 26)
                Text("Wockett")
                    .font(Self.rounded(15, .heavy))
                    .foregroundColor(.earthCream)
                Spacer(minLength: 8)
                Text(content.raceEmoji)
                    .font(Self.rounded(20))
                    .frame(width: 40, height: 40)
                    .background(Color.earthRaised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            Spacer(minLength: 0)
            medal
                .frame(maxWidth: .infinity)
            Spacer(minLength: 0)
            Text(content.headline)
                .font(Self.rounded(32, .heavy))
                .foregroundColor(.earthCream)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(maxWidth: .infinity)
            Text(content.raceTitle)
                .font(Self.rounded(17, .bold))
                .foregroundColor(.earthGreen)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(maxWidth: .infinity)
                .padding(.top, 2)
            Text(content.subline)
                .font(Self.rounded(14))
                .foregroundColor(.earthMuted)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity)
                .padding(.top, 2)
            Spacer(minLength: 0)
            tiles
        }
        .padding(22)
        .frame(width: Self.size.width, height: Self.size.height, alignment: .topLeading)
        .background(background)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Color.earthStroke, lineWidth: 1))
        .environment(\.colorScheme, .dark)
    }

    private static func rounded(_ size: CGFloat, _ weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }

    /// The card, with a soft glow of the medal's colour behind the medal and,
    /// on the podium, a few still flecks of the app's colours.
    private var background: some View {
        ZStack {
            Color.earthCard
            RadialGradient(colors: [tint.opacity(content.isPodium ? 0.30 : 0.14), .clear],
                           center: UnitPoint(x: 0.5, y: 0.36), startRadius: 4, endRadius: 210)
            if content.isPodium {
                RaceFlecks(seed: content.place, count: 18)
                    .opacity(0.9)
            }
        }
    }

    private var medal: some View {
        ZStack {
            Circle()
                .fill(tint.opacity(0.18))
                .frame(width: 148, height: 148)
            Circle()
                .strokeBorder(tint, lineWidth: 5)
                .frame(width: 124, height: 124)
            VStack(spacing: -4) {
                Text(RaceWording.ordinal(content.place))
                    .font(Self.rounded(content.place < 100 ? 46 : 34, .black))
                    .foregroundColor(tint)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .frame(maxWidth: 104)
            }
        }
    }

    private var tiles: some View {
        let tiles = content.tiles()
        return VStack(spacing: 8) {
            HStack(spacing: 8) {
                tile(tiles[0])
                tile(tiles[1])
            }
            HStack(spacing: 8) {
                tile(tiles[2])
                tile(tiles[3])
            }
        }
    }

    private func tile(_ tile: (label: String, value: String)) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(tile.value)
                .font(Self.rounded(20, .heavy))
                .foregroundColor(.earthCream)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(tile.label)
                .font(Self.rounded(12, .bold))
                .foregroundColor(.earthMuted)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(Color.earthRaised, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    /// The card as the image that is shared: the same view, at the fixed
    /// size, scale and appearance, whatever the phone's settings.
    @MainActor
    static func image(_ content: RaceShareCardContent) -> UIImage? {
        let renderer = ImageRenderer(content: RaceShareCard(content: content)
            .environment(\.dynamicTypeSize, .large))
        renderer.scale = renderScale
        renderer.proposedSize = ProposedViewSize(size)
        return renderer.uiImage
    }
}

// MARK: Medal colours

/// Gold, silver and bronze from the app's palette, as the challenge
/// leaderboard uses them; muted past 3rd.
enum RaceMedal {
    static func tint(_ place: Int) -> Color {
        switch place {
        case 1: return .accentNotice
        case 2: return .earthMuted
        case 3: return .earthOrange
        default: return .earthMuted
        }
    }

    static func name(_ place: Int) -> String? {
        switch place {
        case 1: return "gold medal"
        case 2: return "silver medal"
        case 3: return "bronze medal"
        default: return nil
        }
    }
}

// MARK: Flecks

/// Small still pieces of confetti in the app's colours, placed by a fixed
/// pattern (the same picture every time for the same seed). Used still on
/// the card and, moving, by the finish celebration.
struct RaceFlecks: View {
    struct Fleck {
        let x: CGFloat
        let y: CGFloat
        let angle: Double
        let colour: Int
        let round: Bool
    }

    let seed: Int
    let count: Int
    var sidesOnly = false

    static let colours: [Color] = [.earthGreen, .earthOrange, .accentNotice, .accentHealth, .earthCream]

    /// A fixed spread over the unit square, kept to the edges so the middle
    /// (the medal and the words) stays clear.
    /// `sidesOnly` keeps every fleck to the left and right edges (a screen,
    /// where words run across the middle).
    static func flecks(seed: Int, count: Int, sidesOnly: Bool = false) -> [Fleck] {
        var state = UInt64(truncatingIfNeeded: seed &* 2_654_435_761 &+ 97)
        func next() -> Double {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Double(state >> 11) / Double(1 << 53)
        }
        return (0..<count).map { index in
            let edge = sidesOnly || index % 2 == 0
            let reach = sidesOnly ? 0.14 : 0.22
            let x = edge ? (next() < 0.5 ? next() * reach : 1 - reach + next() * reach) : next()
            let y = edge ? 0.13 + next() * 0.42 : 0.13 + next() * 0.06
            return Fleck(x: x, y: y, angle: next() * 360, colour: Int(next() * Double(colours.count)) % colours.count,
                         round: next() < 0.3)
        }
    }

    var body: some View {
        GeometryReader { geo in
            ForEach(Array(Self.flecks(seed: seed, count: count, sidesOnly: sidesOnly).enumerated()), id: \.offset) { _, fleck in
                Group {
                    if fleck.round {
                        Circle().fill(Self.colours[fleck.colour]).frame(width: 6, height: 6)
                    } else {
                        RoundedRectangle(cornerRadius: 1.5).fill(Self.colours[fleck.colour]).frame(width: 9, height: 4)
                    }
                }
                .rotationEffect(.degrees(fleck.angle))
                .position(x: geo.size.width * fleck.x, y: geo.size.height * fleck.y)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
