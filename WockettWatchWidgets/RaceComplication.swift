import SwiftUI
import WidgetKit

// The Race complication (feat/races-watch): Wockett's own ring, since
// Apple's Activity rings cannot be drawn into. Ring = my steps over the
// target, centre = my place. The numbers are the phone's last race sync
// (`WatchGlanceSnapshot.race`), never live watch steps; what is shown when
// (no race, not started, ended, stale) is `WatchRaceDisplay`, in the shared
// WatchGlance.swift, which the app's unit tests cover. Tapping it opens the
// Watch app at its Race row.

struct RaceGlanceEntry: TimelineEntry {
    let date: Date
    let snapshot: WatchGlanceSnapshot?

    var glance: WatchRaceDisplay.Glance? { WatchRaceDisplay.glance(snapshot, now: date) }
}

/// Its own provider, so the Steps and Pets timelines stay as they were: this
/// one also moves on every 15 minutes (time left, age) and at the start,
/// the deadline and the moment the numbers go stale.
struct RaceProvider: TimelineProvider {
    func placeholder(in context: Context) -> RaceGlanceEntry {
        RaceGlanceEntry(date: Date(), snapshot: .raceSample(now: Date()))
    }

    func getSnapshot(in context: Context, completion: @escaping (RaceGlanceEntry) -> Void) {
        let now = Date()
        let stored = WatchGlanceStorage.load(from: AppGroup.defaults)
        let preview = context.isPreview && stored?.race == nil
        completion(RaceGlanceEntry(date: now, snapshot: preview ? .raceSample(now: now) : stored))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<RaceGlanceEntry>) -> Void) {
        let now = Date()
        let stored = WatchGlanceStorage.load(from: AppGroup.defaults)
        let dates = WatchRaceDisplay.entryDates(stored, now: now)
        let entries = dates.map { RaceGlanceEntry(date: $0, snapshot: stored) }
        completion(Timeline(entries: entries, policy: dates.count > 1 ? .atEnd : .never))
    }
}

extension WatchGlanceSnapshot {
    /// A clearly made-up race for the gallery and previews.
    static func raceSample(now: Date, place: Int? = 2, tied: Bool = false,
                           computedAt: Date? = nil) -> WatchGlanceSnapshot {
        let race = WatchRaceSummary(title: "Sample race", emoji: "🏁", steps: 31_200, target: 50_000,
                                    place: place, placeTied: tied, racers: 4, phase: .running,
                                    start: now.addingTimeInterval(-3 * 86_400),
                                    deadline: now.addingTimeInterval(2 * 86_400), computedAt: computedAt ?? now)
        return .make(steps: nil, goal: 10_000, pets: [], dayStart: Calendar.current.startOfDay(for: now),
                     now: now, race: race)
    }
}

struct RaceComplication: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WatchWidgetKind.race, provider: RaceProvider()) { entry in
            RaceComplicationView(entry: entry)
                .widgetURL(WatchWidgetLink.race)
                .containerBackground(for: .widget) { Color.earthBg }
        }
        .configurationDisplayName("Race")
        .description("Your place and steps in your race, as your iPhone last synced them.")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular])
    }
}

struct RaceComplicationView: View {
    let entry: RaceGlanceEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var mode

    var body: some View {
        if let glance = entry.glance {
            content(glance)
        } else {
            placeholder
        }
    }

    private var tint: Color { mode == .fullColor ? .earthGreen : .primary }

    @ViewBuilder private var placeholder: some View {
        switch family {
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Label("Race", systemImage: WS.race)
                    .font(.wktRowTitle)
                    .widgetAccentable()
                Text(WatchRaceDisplay.placeholderText)
                    .font(.wktLabel)
                    .foregroundStyle(GlanceTint(mode: mode).secondaryText)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        default:
            ZStack {
                AccessoryWidgetBackground()
                Image(systemName: WS.race)
                    .font(.wktRowTitle)
                    .foregroundStyle(GlanceTint(mode: mode).secondaryText)
            }
            .accessibilityLabel(WatchRaceDisplay.placeholderText)
        }
    }

    /// Stale or ended numbers are drawn dimmed, with their age.
    @ViewBuilder private func content(_ glance: WatchRaceDisplay.Glance) -> some View {
        let race = glance.race
        let dim = glance.stale || glance.moment == .ended
        let fraction = WatchRaceDisplay.fraction(steps: race.steps, target: race.target)
        let upcoming = glance.moment == .upcoming
        let label = accessibilityText(glance)
        switch family {
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                Text("\(race.emoji) \(race.title)")
                    .font(.wktLabel)
                    .lineLimit(1)
                    .foregroundStyle(GlanceTint(mode: mode).secondaryText)
                HStack(spacing: 6) {
                    Text(WatchRaceDisplay.rectangularHeadline(glance, now: entry.date))
                        .font(.wktRowTitle)
                        .lineLimit(1)
                    if !upcoming {
                        Gauge(value: fraction) { EmptyView() }
                            .gaugeStyle(.accessoryLinearCapacity)
                            .tint(tint)
                            .widgetAccentable()
                    }
                }
                Text(glance.stale ? WatchRaceDisplay.ageLine(race, now: entry.date)
                                  : upcoming ? WatchRaceDisplay.stepsLine(race)
                                             : WatchRaceDisplay.timeLine(race, now: entry.date))
                    .font(.wktLabel)
                    .lineLimit(1)
                    .foregroundStyle(GlanceTint(mode: mode).secondaryText)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .opacity(dim ? 0.55 : 1)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(label)
        default:
            Gauge(value: fraction) {
                Image(systemName: WS.race)
            } currentValueLabel: {
                if let centre = WatchRaceDisplay.circularCentre(glance, now: entry.date) {
                    Text(centre)
                } else {
                    Text(race.emoji)
                }
            }
            .gaugeStyle(.accessoryCircular)
            .tint(tint)
            .widgetAccentable()
            .opacity(dim ? 0.55 : 1)
            .accessibilityLabel(label)
        }
    }

    private func accessibilityText(_ glance: WatchRaceDisplay.Glance) -> String {
        let race = glance.race
        let parts = [race.title, WatchRaceDisplay.placeLine(race), WatchRaceDisplay.stepsLine(race),
                     WatchRaceDisplay.timeLine(race, now: entry.date), WatchRaceDisplay.ageLine(race, now: entry.date)]
        return parts.compactMap { $0 }.joined(separator: ", ")
    }
}

#Preview("Race, circular", as: .accessoryCircular) {
    RaceComplication()
} timeline: {
    RaceGlanceEntry(date: .now, snapshot: .raceSample(now: .now))
    RaceGlanceEntry(date: .now, snapshot: .raceSample(now: .now, tied: true))
    RaceGlanceEntry(date: .now, snapshot: .raceSample(now: .now, computedAt: .now.addingTimeInterval(-4 * 3_600)))
    RaceGlanceEntry(date: .now, snapshot: nil)
}

#Preview("Race, rectangular", as: .accessoryRectangular) {
    RaceComplication()
} timeline: {
    RaceGlanceEntry(date: .now, snapshot: .raceSample(now: .now))
    RaceGlanceEntry(date: .now, snapshot: .raceSample(now: .now, computedAt: .now.addingTimeInterval(-4 * 3_600)))
    RaceGlanceEntry(date: .now, snapshot: nil)
}
