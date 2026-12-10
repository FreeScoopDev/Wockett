import Foundation
import Observation

// MARK: - RaceLink
//
// Races (slice R2): a race's web link, https://wockett.app/r/?id=<recordName>.
// The same rule as `ChallengeLink` (a query item, not a path segment, because
// GitHub Pages serves files only), and the same id rule: a race is opened only
// by its record name, so the link is the only way in. The web page for /r/
// checks the id with this rule too; change one, change the other.

enum RaceLink {
    static let host = ChallengeLink.host
    static let path = "/r/"

    static func url(for recordName: String) -> URL? {
        guard isValid(recordName) else { return nil }
        var parts = URLComponents()
        parts.scheme = "https"
        parts.host = host
        parts.path = path
        parts.queryItems = [URLQueryItem(name: "id", value: recordName)]
        return parts.url
    }

    /// The race a link names, or nil when the URL is anything other than a
    /// well-formed race link. Everything in it is untrusted input.
    static func recordName(from url: URL) -> String? {
        guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
              parts.scheme?.lowercased() == "https",
              parts.host?.lowercased() == host,
              parts.path == path || parts.path == "/r",
              let items = parts.queryItems,
              items.filter({ $0.name == "id" }).count == 1,
              let id = items.first(where: { $0.name == "id" })?.value,
              isValid(id)
        else { return nil }
        return id
    }

    /// CloudKit's record names: letters, digits, `-` and `_`, 1 to 100 long.
    static func isValid(_ recordName: String) -> Bool {
        ChallengeLink.isValid(recordName)
    }
}

// MARK: - RaceLinkInbox
//
// Where an opened race link waits until the app can act on it. A link that
// launches the app arrives before the root view exists, so the App reads this
// from `.task` at launch as well as from `onChange` (the cold-launch rule in
// CLAUDE.md).

@MainActor
@Observable
final class RaceLinkInbox {
    static let shared = RaceLinkInbox()

    private(set) var pending: String?

    /// Holds the link's race. False, and nothing held, for any other URL.
    @discardableResult
    func post(_ url: URL) -> Bool {
        guard let recordName = RaceLink.recordName(from: url) else { return false }
        pending = recordName
        return true
    }

    func consume() -> String? {
        defer { pending = nil }
        return pending
    }

    /// A tap on a race ping: holds the race `notifications` kept for it (the
    /// same route as a link from here on). False, and nothing held, when no
    /// tap is pending. Called on `NotificationAction.openRace` and from
    /// `.task` at launch, because a tap that launches the app runs the
    /// delegate before the root view exists.
    @discardableResult
    func takePendingRace(from notifications: NotificationService) -> Bool {
        guard let recordName = notifications.consumePendingRace(), RaceLink.isValid(recordName) else { return false }
        pending = recordName
        return true
    }
}
