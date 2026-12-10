import CloudKit
import Foundation

// Races (slice R2): what the creator's Cancel / Delete does. Before the start
// a race is the creator's to cancel, whoever has joined: nobody has raced
// yet. From the start on it follows the challenge rule (`ChallengeDeletion`,
// Joe 2026-10-11): a race only the creator is in is theirs to delete; once
// others are in, deleting would take their race away, so the creator asks
// and a moderator removes it. The ask is a `CommunityReport` on the race with
// reason "ownerRequest", the same as a challenge's.

enum RaceDeletion {
    enum Plan: Equatable {
        /// Before the start: delete the race for everyone.
        case cancel
        /// Started, and nobody else is in: delete it.
        case delete
        /// Started, and others are in: ask the Wockett team.
        case request(others: Int)
    }

    static let cancelTitle = "Cancel this race?"
    static let cancelMessage = "This deletes the race for everyone who joined. It hasn't started, so nobody loses any steps."
    static let deleteTitle = "Delete this race?"
    static let deleteMessage = "This removes the race and your entry for everyone."
    static let requestTitle = "Ask to delete this race?"
    static let requestSent = ChallengeDeletion.requestSent
    static let requestAlreadySent = ChallengeDeletion.requestAlreadySent

    static func requestMessage(others: Int) -> String {
        let who = others == 1 ? "1 other racer is" : "\(others) other racers are"
        return "\(who) in this race, so the Wockett team removes it, with their entries. Send them a request?"
    }

    /// `isMine` says which entries are the viewer's. An entry whose account is
    /// unknown counts as someone else's: when in doubt, ask rather than delete.
    static func plan(race: Race, entries: [RaceEntry], isMine: (RaceEntry) -> Bool, now: Date) -> Plan {
        if now < race.startDate { return .cancel }
        let others = entries.filter { !isMine($0) }.count
        return others == 0 ? .delete : .request(others: others)
    }

    /// The request: a report on the race, reason "ownerRequest", nothing about
    /// the sender but CloudKit's own creator reference.
    static func requestRecord(for race: Race, others: Int) -> CKRecord {
        var report = CommunityReport(race: race)
        report.note = "The person who created it asked to delete it. \(others) other \(others == 1 ? "racer is" : "racers are") in it."
        let record = CommunityReports.record(for: report)
        record["reason"] = ChallengeDeletion.requestReason
        return record
    }

    /// One request per race per day from this phone, as for challenges.
    static func requestEntry(for race: Race, on day: Date, timeZone: TimeZone) -> String {
        let stamp = day.formatted(Date.ISO8601FormatStyle(timeZone: timeZone).year().month().day())
        return CommunityReportLedger.requestEntry(challenge: race.recordName, day: stamp)
    }

    @MainActor
    static func request(_ race: Race, others: Int,
                        store: CommunityReportStore = CloudKitCommunityReportStore(),
                        ledger: CommunityReportLedger = CommunityReportLedger(),
                        on day: Date = Date(), timeZone: TimeZone = .current) async -> ChallengeDeletion.RequestOutcome {
        let entry = requestEntry(for: race, on: day, timeZone: timeZone)
        if ledger.contains(entry) { return .alreadySent }
        do {
            let saved: Bool? = try await OptimisticVote.withDeadline(ChallengeDeletion.deadline) {
                try await store.save(requestRecord(for: race, others: others))
                return true
            }
            guard saved != nil else { return .failed(ChallengeDeletion.timedOut) }
            ledger.record(entry)
            return .sent
        } catch {
            return (error as? CKError)?.code == .notAuthenticated
                ? .failed("Sign in to iCloud in the Settings app to send it.")
                : .failed("Couldn't send the request. Check your connection and try again.")
        }
    }
}

// MARK: - Reports

extension CommunityReport {
    init(race: Race) {
        self.init(kind: .race, recordID: race.id, author: race.authorName,
                  content: "\(race.emoji) \(race.title)")
    }

    /// A racer, reported from a race's standings. Only what everyone in the
    /// race sees: the generated name and emoji, never a private label.
    init(racer entry: RaceEntry, in race: Race) {
        self.init(kind: .racer, recordID: entry.id, author: entry.displayName,
                  content: "\(entry.emoji) \(entry.displayName) in \(race.title)")
    }
}
