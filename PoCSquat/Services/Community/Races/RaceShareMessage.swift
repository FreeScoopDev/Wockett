import Foundation

/// Races (slice R2): the invitation a race is shared with. Its title, target
/// and start, and its link (`RaceLink`); never a racer's name or total, and
/// never a private label. Plain text, because the system share sheet sends it
/// to Messages, Mail and social apps alike.
enum RaceShareMessage {
    /// `isCreator` says "my" race to the one who made it, "the" to anyone else
    /// sharing it. `locale` and `timeZone` pick the number and date format;
    /// tests pass fixed ones. `now` decides whether the start shows its year.
    static func text(for race: Race, isCreator: Bool, now: Date = Date(), locale: Locale = .current,
                     timeZone: TimeZone = .current) -> String {
        let target = race.targetSteps.formatted(.number.locale(locale))
        let invitation = """
        Join \(isCreator ? "my" : "the") "\(race.title)" step race on Wockett: \
        first to \(target) steps wins. It starts \(startText(race.startDate, now: now, locale: locale, timeZone: timeZone)).
        """
        // The link on a line of its own, with nothing after it: Messages would
        // fold trailing punctuation into the link.
        if let link = RaceLink.url(for: race.recordName) {
            return "\(invitation)\n\n\(link.absoluteString)"
        }
        // A record name no link can carry (none so far): the App Store alone.
        return "\(invitation)\n\nGet Wockett: \(AppStoreLink.page)"
    }

    /// "Sat, Dec 13 at 8:00 AM" in the reader's own words for a date; the
    /// year only when it isn't this year. The join screen and the invitation
    /// both say the start this way.
    static func startText(_ date: Date, now: Date = Date(), locale: Locale = .current,
                          timeZone: TimeZone = .current) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        var day = Date.FormatStyle(locale: locale, timeZone: timeZone).weekday(.abbreviated).month(.abbreviated).day()
        if calendar.component(.year, from: date) != calendar.component(.year, from: now) {
            day = day.year()
        }
        let time = Date.FormatStyle(date: .omitted, time: .shortened, locale: locale, timeZone: timeZone)
        return "\(date.formatted(day)) at \(date.formatted(time))"
    }
}
