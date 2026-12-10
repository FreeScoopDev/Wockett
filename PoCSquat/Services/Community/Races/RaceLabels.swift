import Foundation

/// Races (slice R2): a private label a person gives another racer ("Mum",
/// "Sam from work"), so a generated name like BraveOtter42 is someone they
/// recognise. Kept on this phone only, in UserDefaults, keyed by the racer's
/// account (CloudKit's creator of their entry), so it follows that racer into
/// every race on this phone. Never uploaded and never in a share message.
struct RaceLabelStore {
    /// [account: label].
    static let key = "wkt_raceLabels_v1"
    static let maxLength = 20

    var defaults: UserDefaults = .standard

    /// The label for `account`; nil without one, or for an unknown account.
    func label(for account: String?) -> String? {
        guard let account, !account.isEmpty else { return nil }
        return all[account]
    }

    /// Trims spaces and new lines and keeps the first 20 characters. An empty
    /// label removes it. An unknown account can't carry one.
    func setLabel(_ text: String, for account: String?) {
        guard let account, !account.isEmpty else { return }
        let cleaned = Self.cleaned(text)
        var labels = all
        labels[account] = cleaned.isEmpty ? nil : cleaned
        defaults.set(labels, forKey: Self.key)
    }

    func removeLabel(for account: String?) {
        setLabel("", for: account)
    }

    static func cleaned(_ text: String) -> String {
        let oneLine = text.components(separatedBy: .newlines).joined(separator: " ")
        return String(oneLine.trimmingCharacters(in: .whitespaces).prefix(maxLength))
            .trimmingCharacters(in: .whitespaces)
    }

    /// "BraveOtter42 (Mum)", or the name alone without a label.
    func displayName(_ name: String, account: String?) -> String {
        guard let label = label(for: account) else { return name }
        return "\(name) (\(label))"
    }

    private var all: [String: String] {
        defaults.dictionary(forKey: Self.key) as? [String: String] ?? [:]
    }
}
