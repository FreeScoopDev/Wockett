import CloudKit
import SwiftUI

// Races (slice R5): the rewards on the race screens. The Races screen's
// "Your racing" section (races won, the win streak, Rivals) and the record
// line under a racer on the standings and the result. Everything is read
// from this phone's race history (`RaceHistoryStore`, the sync
// coordinator's); nothing is fetched.

extension RaceEnvironment {
    /// This phone's race history: the store the coordinator writes, the one
    /// source every race screen reads.
    var history: RaceHistoryStore { coordinator.history }

    /// "You 3, BraveOtter42 1" under each racer row, by row id; no line for
    /// me, a racer with no account, or before any final race together. The
    /// history is read once for all rows: the track model keeps the result
    /// per refresh (`RaceTrackModel.recordLines`), never per row drawn.
    func raceRecordLines(for rows: [RaceRacerRow]) -> [String: String] {
        let past = history.entries
        var lines: [String: String] = [:]
        for row in rows {
            lines[row.id] = RaceRivals.recordLine(account: row.account, name: row.generatedName, isMine: row.isMine,
                                                  isHidden: row.isHidden, history: past, labels: labels)
        }
        return lines
    }
}

/// The record line under a racer's name; nothing when there is none.
struct RaceRecordLine: View {
    let line: String?

    var body: some View {
        if let line {
            Text(line)
                .font(.wktLabel.monospacedDigit())
                .foregroundColor(.earthMuted)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel("Your record: \(line)")
                .accessibilityIdentifier("race.record")
        }
    }
}

/// What the Races screen shows from the history.
struct RaceRewardsSummary: Equatable {
    let finished: Int
    let won: Int
    let streak: RaceWinStreak
    let rivals: [RaceRival]

    static func make(history: [RaceHistoryEntry], labels: RaceLabelStore,
                     isHiddenNow: (RaceHistoryOpponent) -> Bool) -> RaceRewardsSummary {
        RaceRewardsSummary(finished: history.count, won: history.filter(\.isWin).count,
                           streak: RaceWinStreak.from(history),
                           rivals: RaceRivals.make(history: history, labels: labels, isHiddenNow: isHiddenNow))
    }

    @MainActor
    static func make(env: RaceEnvironment) -> RaceRewardsSummary {
        let moderation = CommunityModerationStore.shared
        return make(history: env.history.entries, labels: env.labels) { opponent in
            moderation.shouldHide(id: CKRecord.ID(recordName: opponent.entryRecordName),
                                  author: CommunityAuthor(name: opponent.name, account: opponent.account))
        }
    }
}

/// The Races screen's rewards: races won and the streak, then Rivals.
/// Nothing before the first final race. Read again whenever `refresh`
/// changes (the screen's races after a load), outside the body: Community's
/// hide check reads observable state, which the body should not depend on.
struct RaceRewardsSection<Token: Equatable>: View {
    let env: RaceEnvironment
    let refresh: Token
    @State private var summary = RaceRewardsSummary(finished: 0, won: 0, streak: RaceWinStreak(current: 0, best: 0),
                                                    rivals: [])

    var body: some View {
        // The task sits on a view that is always there: on an empty `if`
        // it would never run, and the section would never appear.
        VStack(alignment: .leading, spacing: 0) {
            Color.clear.frame(height: 0)
                .task(id: refresh) { summary = .make(env: env) }
            content
        }
    }

    @ViewBuilder
    private var content: some View {
        if summary.finished > 0 {
            VStack(alignment: .leading, spacing: WktSpacing.betweenSections) {
                WktSection(title: "Your racing") {
                    VStack(spacing: WktSpacing.betweenCards) {
                        WktStatRow {
                            WktIconStatTile(value: "\(summary.won)", label: "Races won", symbol: .records,
                                            tint: .earthOrange)
                            WktIconStatTile(value: "\(summary.finished)", label: "Finished", symbol: .finish)
                        }
                        if let line = summary.streak.line {
                            HStack(spacing: 8) {
                                Image(wkt: .calories).wktIcon(.inline, tint: .earthOrange, filled: true)
                                    .accessibilityHidden(true)
                                Text(line).font(.wktBodyText).foregroundColor(.earthCream)
                                Spacer(minLength: 0)
                            }
                            .wktCard(padding: 12)
                            .accessibilityElement(children: .combine)
                            .accessibilityIdentifier("races.streak")
                        }
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("races.record")
                if !summary.rivals.isEmpty {
                    WktSection(title: "Rivals") {
                        VStack(spacing: 0) {
                            ForEach(Array(summary.rivals.enumerated()), id: \.element.id) { index, rival in
                                if index > 0 { WktDivider() }
                                rivalRow(rival)
                            }
                        }
                        .wktCard()
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("races.rivals")
                }
            }
        }
    }

    private func rivalRow(_ rival: RaceRival) -> some View {
        HStack(spacing: 12) {
            Group {
                if rival.isHidden {
                    Image(wkt: .person).wktIcon(.inline, tint: .earthMuted)
                } else {
                    Text(rival.emoji).font(.system(size: 20)) // the racer's emoji (data)
                }
            }
            .frame(width: 36, height: 36)
            .background(Color.earthRaised, in: Circle())
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(rival.name)
                    .font(.wktRowTitle)
                    .foregroundColor(.earthCream)
                    .fixedSize(horizontal: false, vertical: true)
                if let label = rival.label {
                    Text(label).font(.wktLabel).foregroundColor(.earthGreen)
                }
                Text("\(rival.record.races) race\(rival.record.races == 1 ? "" : "s") together")
                    .font(.wktLabel)
                    .foregroundColor(.earthMuted)
            }
            Spacer(minLength: 4)
            Text("\(rival.record.mine)–\(rival.record.theirs)")
                .font(.wktRowTitle.monospacedDigit())
                .foregroundColor(rival.record.mine > rival.record.theirs ? .earthGreen : .earthCream)
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(RaceRivals.recordLine(rival.record, name: rival.label.map { "\(rival.name) (\($0))" } ?? rival.name)
                            + ", \(rival.record.races) race\(rival.record.races == 1 ? "" : "s") together")
        .accessibilityIdentifier("races.rival")
    }
}
