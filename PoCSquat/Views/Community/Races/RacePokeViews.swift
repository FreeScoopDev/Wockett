import CloudKit
import SwiftUI

// Races (slice R6): the poke pieces of the track screen. The strip of recent
// pokes, the picker a racer's row opens, and the menu entries. Each reads the
// environment coordinator's `RacePokeService`; with none (no pokes) they show
// nothing.

/// "Pokes": the newest pokes this phone received in the race, one line each.
/// A sender hidden since (reported, blocked, suspended) is left out.
struct RacePokeStrip: View {
    let pokes: RacePokeService
    let raceRecordName: String
    let rows: [RaceRacerRow]
    let now: Date
    /// The poke's emoji grows with the text size.
    @ScaledMetric(relativeTo: .body) private var emojiSize: CGFloat = 20

    private var lines: [(activity: RacePokeActivity, row: RaceRacerRow)] {
        pokes.recent(raceRecordName: raceRecordName).compactMap { activity in
            guard let row = rows.first(where: { $0.account == activity.senderAccount && !$0.isMine }),
                  !row.isHidden else { return nil }
            return (activity, row)
        }
    }

    var body: some View {
        let lines = lines
        if !lines.isEmpty {
            WktSection(title: "Pokes") {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(lines.enumerated()), id: \.element.activity.id) { index, line in
                        if index > 0 { WktDivider() }
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text(line.activity.kind.emoji)
                                .font(.system(size: emojiSize)) // the poke's emoji (data)
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(RacePokeCopy.line(name: line.row.shownName, kind: line.activity.kind))
                                    .font(.wktBodyText)
                                    .foregroundColor(.earthCream)
                                    .fixedSize(horizontal: false, vertical: true)
                                Text(RacePokeCopy.ago(line.activity.createdAt, now: now))
                                    .font(.wktLabel)
                                    .foregroundColor(.earthMuted)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.vertical, 8)
                        .accessibilityElement(children: .combine)
                    }
                }
                .wktCard()
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("race.pokes")
        }
    }
}

/// "Poke" in a racer's row menu, when the race is on and both are in it.
struct RacePokeMenuButton: View {
    let model: RaceTrackModel
    let row: RaceRacerRow
    let action: () -> Void

    var body: some View {
        if model.env.coordinator.pokes != nil, let race = model.race,
           RacePokeRules.offersPoke(race: race, target: row.entry, entries: model.snapshot?.entries ?? [],
                                    isMine: model.env.service.isMine, now: model.env.now()) {
            Button(action: action) {
                Label { Text("Poke") } icon: { Image(wkt: .tap) }
            }
            .accessibilityIdentifier("race.poke")
        }
    }
}

/// "Mute pokes" / "Unmute pokes" in the track's menu, for a joined race.
struct RacePokeMuteButton: View {
    let pokes: RacePokeService
    let raceRecordName: String

    var body: some View {
        let muted = pokes.isMuted(raceRecordName: raceRecordName)
        Button(muted ? RacePokeCopy.unmute : RacePokeCopy.mute) {
            pokes.setMuted(!muted, raceRecordName: raceRecordName)
        }
        .accessibilityIdentifier("race.pokes.mute")
    }
}

/// The one-line notice while pokes are muted for the race.
struct RacePokeMutedNotice: View {
    let pokes: RacePokeService
    let raceRecordName: String

    var body: some View {
        if pokes.isMuted(raceRecordName: raceRecordName) {
            RaceNoticeBanner(symbol: .notificationsOff, tint: .earthMuted, text: RacePokeCopy.mutedNotice)
                .accessibilityIdentifier("race.pokes.muted")
        }
    }
}

/// The poke picker: three presets, no text. Sending says so on the sheet;
/// the receiver gets it at their phone's next sync.
struct RacePokePicker: View {
    let pokes: RacePokeService
    let race: Race
    let entries: [RaceEntry]
    let target: RaceRacerRow
    let now: () -> Date

    @Environment(\.dismiss) private var dismiss
    @State private var sending: RacePokeKind?
    @State private var sent: RacePokeKind?
    @State private var failure: String?
    /// Holds a poke until the Terms are agreed to (CommunityTermsGate): sending
    /// one checks the Terms, and without the gate that showed only as an error.
    @State private var termsGate = CommunityTermsGate()
    /// The emoji grow with the text size.
    @ScaledMetric(relativeTo: .title3) private var racerEmojiSize: CGFloat = 26
    @ScaledMetric(relativeTo: .title3) private var racerCircle: CGFloat = 48
    @ScaledMetric(relativeTo: .body) private var pokeEmojiSize: CGFloat = 28

    private var left: Int {
        max(0, RacePokeRules.maxPerDay - pokes.sentToday(race: race, to: target.id, now: now()))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: WktSpacing.betweenSections) {
                    HStack(spacing: 12) {
                        Text(target.emoji)
                            .font(.system(size: racerEmojiSize)) // the racer's emoji (data)
                            .frame(width: racerCircle, height: racerCircle)
                            .background(Color.earthRaised, in: Circle())
                            .accessibilityHidden(true)
                        Text("Send \(target.shownName) a poke")
                            .font(.wktCardTitle)
                            .foregroundColor(.earthCream)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    VStack(spacing: 10) {
                        ForEach(RacePokeKind.allCases) { kind in
                            option(kind)
                        }
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        if let sent {
                            Text("\(RacePokeCopy.sentNote) \(sent.emoji)")
                                .font(.wktBodyText.weight(.semibold))
                                .foregroundColor(.earthGreen)
                        }
                        if let failure {
                            Text(failure)
                                .font(.wktBodyText)
                                .foregroundColor(.earthOrange)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Text(RacePokeCopy.left(left))
                            .font(.wktLabel)
                            .foregroundColor(.earthMuted)
                        Text(RacePokeCopy.delayNote)
                            .font(.wktLabel)
                            .foregroundColor(.earthMuted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.horizontal, WktSpacing.screen)
                .padding(.vertical, 12)
            }
            .background(Color.earthBg.ignoresSafeArea())
            .navigationTitle("Poke")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .communityTermsSheet($termsGate)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("race.poke.picker")
    }

    private func option(_ kind: RacePokeKind) -> some View {
        Button {
            termsGate.perform { Task { await send(kind) } }
        } label: {
            HStack(spacing: 14) {
                Text(kind.emoji)
                    .font(.system(size: pokeEmojiSize)) // the poke's emoji (data)
                    .accessibilityHidden(true)
                Text(kind.phrase)
                    .font(.wktRowTitle)
                    .foregroundColor(.earthCream)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if sending == kind {
                    ProgressView().tint(.earthGreen)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
            .wktChoiceBackground(selected: sent == kind)
        }
        .buttonStyle(.plain)
        .disabled(sending != nil || left == 0)
        .opacity(left == 0 && sent != kind ? 0.5 : 1)
        .accessibilityIdentifier("race.poke.option")
    }

    private func send(_ kind: RacePokeKind) async {
        guard sending == nil, let entry = entries.first(where: { $0.id.recordName == target.id }) else { return }
        sending = kind
        defer { sending = nil }
        do {
            try await pokes.send(kind, to: entry, race: race, entries: entries, now: now())
            sent = kind
            failure = nil
        } catch {
            sent = nil
            failure = (error as? RacePokeRefusal)?.errorDescription ?? RaceWording.failure(error)
        }
    }
}
