import SwiftUI

// Races (slice R4): the finish moment. Shown over the track once per race on
// this phone (`RaceCelebration.isDue`, `RaceFinishMemory`), the first time
// the track appears after the viewer crossed the line or the race ended. A
// medal that settles into place and a short fall of confetti in the app's
// colours; with Reduce Motion, the same picture standing still. It leads to
// the result screen.
struct RaceCelebrationView: View {
    let result: RaceResult
    let race: Race
    let onSeeResult: () -> Void
    let onClose: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    private var place: Int { result.mine?.place ?? 1 }
    private var tint: Color { RaceMedal.tint(place) }
    private var isPodium: Bool { place <= 3 && result.kind != .stillRacing }

    var body: some View {
        ZStack {
            Color.earthBg.ignoresSafeArea()
            RadialGradient(colors: [tint.opacity(0.22), .clear], center: UnitPoint(x: 0.5, y: 0.3),
                           startRadius: 10, endRadius: 320)
                .ignoresSafeArea()
                .accessibilityHidden(true)
            if isPodium || result.kind == .stillRacing {
                // Still flecks frame the medal; with motion allowed, more fall once.
                RaceFlecks(seed: place, count: 22, sidesOnly: true).ignoresSafeArea()
                if !reduceMotion {
                    RaceFallingFlecks(seed: place + 10, count: 40).ignoresSafeArea()
                }
            }
            GeometryReader { geo in
            ScrollView {
                VStack(spacing: 18) {
                    Spacer(minLength: 24)
                    medal
                    VStack(spacing: 8) {
                        Text(RaceResultWording.title(result))
                            .font(.wktMetric)
                            .foregroundColor(.earthCream)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(race.title)
                            .font(.wktSection)
                            .foregroundColor(.earthGreen)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(RaceResultWording.detail(result, race: race))
                            .font(.wktBodyText)
                            .foregroundColor(.earthMuted)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .opacity(shown || reduceMotion ? 1 : 0)
                    .offset(y: shown || reduceMotion ? 0 : 12)
                    VStack(spacing: 10) {
                        WktPrimaryButton(title: "See the Result", symbol: .records, action: onSeeResult)
                            .accessibilityIdentifier("race.celebration.result")
                        Button(action: onClose) {
                            Text("Back to the Course")
                                .font(.wktLabel.weight(.semibold))
                                .foregroundColor(.earthMuted)
                                .frame(minHeight: 44)
                        }
                        .accessibilityIdentifier("race.celebration.close")
                    }
                    .padding(.top, 8)
                    Spacer(minLength: 24)
                }
                .padding(.horizontal, WktSpacing.screen)
                .frame(maxWidth: .infinity, minHeight: geo.size.height)
            }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        // The two-finger scrub closes it, like any modal.
        .accessibilityAction(.escape, onClose)
        .accessibilityIdentifier("race.celebration")
        .sensoryFeedback(.success, trigger: shown)
        .onAppear {
            if reduceMotion {
                shown = true
            } else {
                withAnimation(.spring(response: 0.55, dampingFraction: 0.62).delay(0.1)) { shown = true }
            }
        }
    }

    private var medal: some View {
        ZStack {
            Circle()
                .fill(tint.opacity(0.16))
                .frame(width: 168, height: 168)
            Circle()
                .strokeBorder(tint, lineWidth: 6)
                .frame(width: 136, height: 136)
            if result.kind == .stillRacing {
                Image(wkt: .finish).wktIcon(.hero, tint: tint, filled: true)
            } else {
                Text(RaceWording.ordinal(place))
                    .font(.system(size: 48, weight: .black, design: .rounded)) // a picture, fixed like the share card
                    .foregroundColor(tint)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .frame(maxWidth: 112)
            }
        }
        .scaleEffect(shown || reduceMotion ? 1 : 0.4)
        .rotationEffect(.degrees(shown || reduceMotion ? 0 : -18))
        .accessibilityHidden(true)
    }
}

/// `RaceFlecks`, falling once from above the top edge to below the bottom,
/// each on its own delay. Only shown when Reduce Motion is off.
struct RaceFallingFlecks: View {
    let seed: Int
    let count: Int
    @State private var fallen = false

    var body: some View {
        GeometryReader { geo in
            let flecks = RaceFlecks.flecks(seed: seed, count: count)
            ForEach(Array(flecks.enumerated()), id: \.offset) { index, fleck in
                let drift = CGFloat((index % 7) - 3) * 14
                Group {
                    if fleck.round {
                        Circle().fill(RaceFlecks.colours[fleck.colour]).frame(width: 8, height: 8)
                    } else {
                        RoundedRectangle(cornerRadius: 2).fill(RaceFlecks.colours[fleck.colour]).frame(width: 12, height: 5)
                    }
                }
                .rotationEffect(.degrees(fallen ? fleck.angle + 540 : fleck.angle))
                .position(x: geo.size.width * fleck.x + (fallen ? drift : 0),
                          y: fallen ? geo.size.height + 40 : -20 - geo.size.height * 0.3 * fleck.y)
                .animation(.easeIn(duration: 2.2 + fleck.y * 1.6).delay(Double(index % 10) * 0.08), value: fallen)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task {
            // A frame on screen first, so the fall animates from the top.
            try? await Task.sleep(for: .milliseconds(50))
            fallen = true
        }
    }
}
