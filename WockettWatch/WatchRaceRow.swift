import SwiftUI
import Observation

// The Race row on the Watch app's main screen (feat/races-watch). Read-only:
// place, steps, target and time left, "as of" the phone's last race sync.
// The words and the stale rule are `WatchRaceDisplay` (WatchGlance.swift),
// covered by the app's unit tests; this file only draws them.

/// The race summary from the newest glance the watch keeps.
@Observable @MainActor
final class WatchRaceModel {
    static let shared = WatchRaceModel()

    private(set) var race: WatchRaceSummary?
    /// Goes up each time the Race complication opens the app: the main
    /// screen scrolls to the row.
    private(set) var openRequests = 0

    init() {
        reload()
    }

    /// Reads the stored glance again; `WatchGlanceStore` calls it after
    /// storing a newer one.
    func reload() {
        let stored = WatchGlanceStorage.load(from: AppGroup.defaults)?.race
        if stored != race { race = stored }
    }

    func openedFromComplication() {
        reload()
        openRequests += 1
    }
}

/// Shown only while a summary exists.
struct WatchRaceRow: View {
    let race: WatchRaceSummary

    var body: some View {
        TimelineView(.everyMinute) { context in
            let now = context.date
            let moment = WatchRaceDisplay.moment(race, now: now)
            let dim = WatchRaceDisplay.isStale(race, now: now) || moment == .ended
            VStack(alignment: .leading, spacing: 4) {
                Label("Race", systemImage: WS.race)
                    .font(.wktLabel)
                    .foregroundStyle(Color.earthMuted)
                Text("\(race.emoji) \(race.title)")
                    .font(.wktRowTitle)
                    .foregroundStyle(Color.earthCream)
                    .lineLimit(2)
                if moment != .upcoming, let place = WatchRaceDisplay.placeLine(race) {
                    Text(place)
                        .font(.wktBodyText)
                        .foregroundStyle(Color.earthCream)
                }
                Text(WatchRaceDisplay.stepsLine(race))
                    .font(.wktLabel)
                    .foregroundStyle(Color.earthCream)
                ProgressView(value: WatchRaceDisplay.fraction(steps: race.steps, target: race.target))
                    .tint(.earthGreen)
                Text(WatchRaceDisplay.timeLine(race, now: now))
                    .font(.wktLabel)
                    .foregroundStyle(Color.earthMuted)
                Label(WatchRaceDisplay.asOfLine(race, now: now), systemImage: WS.iPhone)
                    .font(.wktLabel)
                    .foregroundStyle(dim ? Color.earthOrange : Color.earthMuted)
            }
            .opacity(dim ? 0.7 : 1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
            .background(Color.earthRaised, in: RoundedRectangle(cornerRadius: 12))
            .accessibilityElement(children: .combine)
        }
    }
}
