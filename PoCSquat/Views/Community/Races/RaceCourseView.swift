import SwiftUI

/// Races (slice R2): the course. A track from the start line to a chequered
/// finish under a flag, and a marker per racer (their emoji) standing over the
/// point they've reached, the viewer's in orange. Markers that would overlap
/// rise into lanes (`RaceTrackLayout`), so each stays tappable. VoiceOver
/// reads the course as the standings, one line per racer, not as shapes.
struct RaceCourseView: View {
    let rows: [RaceRacerRow]
    let target: Int
    let phase: RacePhase
    @Binding var selected: String?
    /// Races R6: entry record name → the emoji of a poke that racer sent
    /// recently, shown as a small mark on their marker.
    var marks: [String: String] = [:]

    @ScaledMetric(relativeTo: .body) private var marker: CGFloat = 38
    private let trackHeight: CGFloat = 16
    private let stem: CGFloat = 8

    /// The course's own width, measured; the lanes depend on it.
    @State private var width: CGFloat = 300

    var body: some View {
        let layout = markers(width: width)
        let lanes = CGFloat(RaceTrackLayout.laneCount(layout))
        let laneHeight = marker + 6
        let trackTop = lanes * laneHeight + stem
        ZStack(alignment: .topLeading) {
            track(width: width, leader: layout.map(\.fraction).max() ?? 0)
                .offset(y: trackTop)
            // Every stem first (from a marker down to its point on the track),
            // so no stem is drawn over another racer's marker.
            ForEach(layout) { item in
                if let row = rows.first(where: { $0.id == item.id }) {
                    let x = xPosition(item.fraction, width: width)
                    let y = (lanes - 1 - CGFloat(item.lane)) * laneHeight
                    Rectangle()
                        .fill(row.isMine ? Color.earthOrange : Color.earthStroke)
                        .frame(width: 2, height: trackTop - y - marker + trackHeight / 2)
                        .offset(x: x - 1, y: y + marker)
                }
            }
            ForEach(layout) { item in
                if let row = rows.first(where: { $0.id == item.id }) {
                    let x = xPosition(item.fraction, width: width)
                    let y = (lanes - 1 - CGFloat(item.lane)) * laneHeight
                    markerView(row)
                        .offset(x: x - marker / 2, y: y)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .frame(height: trackTop + trackHeight + 34, alignment: .top)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Course")
        .accessibilityValue(spokenStandings)
        .accessibilityIdentifier("race.course")
    }

    private func markers(width: CGFloat) -> [RaceTrackLayout.Marker] {
        let usable = max(1, width - marker)
        return RaceTrackLayout.markers(for: rows.map { .init(id: $0.id, steps: $0.steps) }, target: target,
                                       phase: phase, minSpacing: Double(marker / usable))
    }

    private func xPosition(_ fraction: Double, width: CGFloat) -> CGFloat {
        marker / 2 + CGFloat(fraction) * max(0, width - marker)
    }

    // MARK: Track

    private func track(width: CGFloat, leader: Double) -> some View {
        VStack(spacing: 8) {
            ZStack(alignment: .leading) {
                Capsule().fill(Color.earthTrack)
                // How far the leader has got.
                Capsule()
                    .fill(Color.earthGreen.opacity(0.35))
                    .frame(width: max(trackHeight, xPosition(leader, width: width) + trackHeight / 2))
                // The centre line.
                Path { path in
                    path.move(to: CGPoint(x: trackHeight, y: trackHeight / 2))
                    path.addLine(to: CGPoint(x: width - trackHeight * 2, y: trackHeight / 2))
                }
                .stroke(Color.earthCream.opacity(0.35), style: StrokeStyle(lineWidth: 1.5, dash: [6, 6]))
                // The start line.
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(Color.earthCream)
                    .frame(width: 3, height: trackHeight + 8)
                    .offset(x: marker / 2 - 1.5)
                chequered
                    .offset(x: width - marker / 2 - 9)
            }
            .frame(height: trackHeight)
            HStack(alignment: .firstTextBaseline) {
                Text("Start")
                Spacer()
                HStack(spacing: 4) {
                    Image(wkt: .finish).wktIcon(.inline, tint: .earthCream, filled: true)
                    Text(RaceWording.steps(target))
                }
            }
            .font(.wktLabel)
            .foregroundColor(.earthMuted)
        }
    }

    /// The finish: a small chequered block across the track.
    private var chequered: some View {
        let cell = trackHeight / 2
        return VStack(spacing: 0) {
            ForEach(0..<2, id: \.self) { rowIndex in
                HStack(spacing: 0) {
                    ForEach(0..<2, id: \.self) { column in
                        Rectangle()
                            .fill((rowIndex + column).isMultiple(of: 2) ? Color.earthCream : Color.earthBg)
                            .frame(width: cell + 1, height: cell)
                    }
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 2))
    }

    // MARK: Markers

    private func markerView(_ row: RaceRacerRow) -> some View {
        let isSelected = selected == row.id
        return Button {
            selected = isSelected ? nil : row.id
        } label: {
            ZStack {
                Circle()
                    .fill(row.isMine ? Color.earthOrangeFill : Color.earthRaised)
                Circle()
                    .strokeBorder(row.isMine ? Color.earthOrange : (isSelected ? Color.earthGreen : Color.earthStroke),
                                  lineWidth: row.isMine || isSelected ? 2.5 : 1.5)
                if row.isHidden {
                    Image(wkt: .person).wktIcon(.inline, tint: .earthMuted)
                } else {
                    Text(row.emoji)
                        .font(.system(size: marker * 0.5)) // the racer's emoji (data)
                }
            }
            .frame(width: marker, height: marker)
            .overlay(alignment: .topTrailing) {
                if let mark = marks[row.id], !row.isHidden {
                    Text(mark)
                        .font(.system(size: marker * 0.3)) // the poke's emoji (data)
                        .padding(2)
                        .background(Color.earthBg, in: Circle())
                        .offset(x: marker * 0.18, y: -marker * 0.18)
                }
            }
            .opacity(row.hasLeft ? 0.45 : 1)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
    }

    private var spokenStandings: String {
        rows.map { row in
            let who = row.isMine ? "You" : row.shownName
            let left = row.hasLeft ? ", left" : ""
            let poked = marks[row.id] != nil && !row.isHidden ? ", poked you" : ""
            return "\(RaceWording.ordinal(row.place)), \(who), \(RaceWording.steps(row.steps))\(left)\(poked)"
        }
        .joined(separator: "; ")
    }
}
