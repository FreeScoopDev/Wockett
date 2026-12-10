import Foundation

// Races (slice R1): the rules of a race, pure. Nothing here reads the clock;
// every function that needs the time takes `now`.

// MARK: - Limits

/// Every bound a race lives inside. Validation uses them when a race is made,
/// and record reading uses them again, because anyone with an iCloud account
/// can write a public record.
enum RaceRules {
    static let minTargetSteps = 5_000
    static let maxTargetSteps = 500_000
    static let minLengthDays = 1
    static let maxLengthDays = 30
    /// The start is at least this far after the moment the race is made…
    static let minStartLead: TimeInterval = 3_600
    /// …and at most this far.
    static let maxStartLead: TimeInterval = 14 * 86_400
    static let maxTitleLength = 40
    static let maxRacers = 8
    /// Readers fetch at most this many entry records for one race (or for
    /// one account when restoring joins) before reducing them to racers.
    static let maxEntriesRead = 200
    /// More steps than this per day since the start is a tampered entry.
    static let maxStepsPerDay = 100_000
    /// A result is final this long after the deadline, synced or not.
    static let resultGrace: TimeInterval = 86_400
    /// Day lengths move by an hour across a daylight-saving change, so a
    /// record's start-to-deadline span is read with this much slack.
    static let lengthSlack: TimeInterval = 3_600

    /// The deadline of a race `lengthDays` calendar days long, in the
    /// creator's calendar: a 1-day race that starts at 9:00 ends at 9:00 the
    /// next day, even across a daylight-saving change (23 or 25 hours).
    static func deadline(start: Date, lengthDays: Int, calendar: Calendar) -> Date? {
        calendar.date(byAdding: .day, value: lengthDays, to: start)
    }

    /// The instant halfway between start and deadline: joining closes here,
    /// and a race still alone here ends as "nobody joined".
    static func halfway(start: Date, deadline: Date) -> Date {
        start.addingTimeInterval(deadline.timeIntervalSince(start) / 2)
    }

    /// Whether a start-to-deadline span is one a valid race can have.
    static func isValidSpan(start: Date, deadline: Date) -> Bool {
        let span = deadline.timeIntervalSince(start)
        return span >= Double(minLengthDays) * 86_400 - lengthSlack
            && span <= Double(maxLengthDays) * 86_400 + lengthSlack
    }

    static func isValidTarget(_ steps: Int) -> Bool {
        (minTargetSteps...maxTargetSteps).contains(steps)
    }

    /// Exactly one character, and that character is an emoji. The first
    /// scalar is an emoji shown as an emoji by default, or an emoji followed
    /// by U+FE0F (so "❤️" and "1️⃣" pass, a bare "1", "#" or "©" does not),
    /// or a skin-tone modifier base followed by a skin tone.
    /// Later scalars may only be U+FE0F, the keycap U+20E3, a skin tone, a
    /// regional indicator (flags), tags (only after U+1F3F4 and ending in
    /// U+E007F: subdivision flags), or a ZWJ
    /// followed by an emoji. A digit plus a combining mark is one character
    /// but not an emoji. At most `maxEmojiScalars` scalars.
    static func isSingleEmoji(_ text: String) -> Bool {
        guard text.count == 1, let character = text.first else { return false }
        let scalars = Array(character.unicodeScalars)
        guard scalars.count <= maxEmojiScalars, let first = scalars.first, first.properties.isEmoji
        else { return false }
        // Tags only make a subdivision flag: after a black flag, ending in the cancel tag.
        if scalars.contains(where: { isTag($0.value) }) {
            guard first.value == 0x1F3F4, scalars.last?.value == 0xE007F else { return false }
        }
        let second = scalars.count > 1 ? scalars[1] : nil
        // A skin tone after a modifier base ("✌🏿", as keyboards type it)
        // also shows it as an emoji.
        let presented = first.properties.isEmojiPresentation || second == variationSelector16
            || (first.properties.isEmojiModifierBase && second.map { (0x1F3FB...0x1F3FF).contains($0.value) } == true)
        guard presented else { return false }
        for index in scalars.indices.dropFirst() {
            let scalar = scalars[index]
            if scalar == zeroWidthJoiner {
                // A joiner must join another emoji.
                guard index + 1 < scalars.count, scalars[index + 1].properties.isEmoji else { return false }
                continue
            }
            if scalars[index - 1] == zeroWidthJoiner { continue }   // checked at the joiner
            guard isModifier(scalar.value) || isTag(scalar.value) else { return false }
        }
        return true
    }

    private static let variationSelector16: Unicode.Scalar = "\u{FE0F}"
    private static let zeroWidthJoiner: Unicode.Scalar = "\u{200D}"
    /// The longest emoji accepted, in scalars (a subdivision flag is 7, a
    /// family with skin tones about 10).
    static let maxEmojiScalars = 16
    /// U+FE0F, the keycap, skin tones and regional indicators.
    private static func isModifier(_ value: UInt32) -> Bool {
        value == 0xFE0F || value == 0x20E3 || (0x1F3FB...0x1F3FF).contains(value)
            || (0x1F1E6...0x1F1FF).contains(value)
    }
    private static func isTag(_ value: UInt32) -> Bool { (0xE0020...0xE007F).contains(value) }

    /// The title as stored: trimmed of surrounding spaces and new lines.
    static func trimmedTitle(_ title: String) -> String {
        title.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Whether a title may be shown: 1 to 40 characters after trimming, and
    /// nothing `ContentFilter` refuses.
    static func titleProblem(_ title: String) -> RaceProblem? {
        let trimmed = trimmedTitle(title)
        if trimmed.isEmpty { return .titleEmpty }
        if trimmed.count > maxTitleLength { return .titleTooLong }
        if (try? ContentFilter.validate(name: trimmed)) == nil { return .titleNotAllowed }
        return nil
    }
}

// MARK: - Presets

enum RacePreset: String, CaseIterable, Identifiable {
    case dayDash
    case weekendRace
    case weekRace
    case longHaul
    case custom

    var id: String { rawValue }

    var name: String {
        switch self {
        case .dayDash:     return "Day dash"
        case .weekendRace: return "Weekend race"
        case .weekRace:    return "Week race"
        case .longHaul:    return "Long haul"
        case .custom:      return "Custom"
        }
    }

    /// Nil for Custom: the creator picks.
    var targetSteps: Int? {
        switch self {
        case .dayDash:     return 10_000
        case .weekendRace: return 20_000
        case .weekRace:    return 50_000
        case .longHaul:    return 100_000
        case .custom:      return nil
        }
    }

    /// Nil for Custom: the creator picks.
    var lengthDays: Int? {
        switch self {
        case .dayDash:     return 1
        case .weekendRace: return 3
        case .weekRace:    return 7
        case .longHaul:    return 14
        case .custom:      return nil
        }
    }
}

// MARK: - Validation

/// What a creator asks for, before it is a record.
struct RaceDraft: Equatable {
    var title: String
    var emoji: String
    var targetSteps: Int
    var lengthDays: Int
    var startDate: Date

    /// A preset's target and length; Custom needs both set by hand.
    init(title: String, emoji: String, preset: RacePreset, startDate: Date,
         customTargetSteps: Int = RaceRules.minTargetSteps, customLengthDays: Int = RaceRules.minLengthDays) {
        self.init(title: title, emoji: emoji,
                  targetSteps: preset.targetSteps ?? customTargetSteps,
                  lengthDays: preset.lengthDays ?? customLengthDays,
                  startDate: startDate)
    }

    init(title: String, emoji: String, targetSteps: Int, lengthDays: Int, startDate: Date) {
        self.title = title
        self.emoji = emoji
        self.targetSteps = targetSteps
        self.lengthDays = lengthDays
        self.startDate = startDate
    }
}

/// Why a race can't be made, or a racer can't use an emoji. One case per rule.
enum RaceProblem: LocalizedError, Equatable {
    case titleEmpty
    case titleTooLong
    case titleNotAllowed
    case emojiInvalid
    case targetTooLow
    case targetTooHigh
    case lengthTooShort
    case lengthTooLong
    case startTooSoon
    case startTooLate

    var errorDescription: String? {
        switch self {
        case .titleEmpty:      return "Give the race a name."
        case .titleTooLong:    return "Race names are \(RaceRules.maxTitleLength) characters or fewer."
        case .titleNotAllowed: return "That name contains language that isn't allowed."
        case .emojiInvalid:    return "Pick one emoji."
        case .targetTooLow:    return "The target is at least \(RaceRules.minTargetSteps.formatted()) steps."
        case .targetTooHigh:   return "The target is at most \(RaceRules.maxTargetSteps.formatted()) steps."
        case .lengthTooShort:  return "A race lasts at least \(RaceRules.minLengthDays) day."
        case .lengthTooLong:   return "A race lasts at most \(RaceRules.maxLengthDays) days."
        case .startTooSoon:    return "Start the race at least an hour from now."
        case .startTooLate:    return "Start the race within the next 14 days."
        }
    }
}

extension RaceDraft {
    /// Every rule this draft breaks, in the order a form shows them; empty
    /// when the race can be made.
    func problems(now: Date) -> [RaceProblem] {
        var found: [RaceProblem] = []
        if let title = RaceRules.titleProblem(title) { found.append(title) }
        if !RaceRules.isSingleEmoji(emoji) { found.append(.emojiInvalid) }
        if targetSteps < RaceRules.minTargetSteps { found.append(.targetTooLow) }
        if targetSteps > RaceRules.maxTargetSteps { found.append(.targetTooHigh) }
        if lengthDays < RaceRules.minLengthDays { found.append(.lengthTooShort) }
        if lengthDays > RaceRules.maxLengthDays { found.append(.lengthTooLong) }
        let lead = startDate.timeIntervalSince(now)
        if lead < RaceRules.minStartLead { found.append(.startTooSoon) }
        if lead > RaceRules.maxStartLead { found.append(.startTooLate) }
        return found
    }

    /// Throws the first rule this draft breaks.
    func validate(now: Date) throws {
        if let first = problems(now: now).first { throw first }
    }
}

// MARK: - Join window

/// Why this account can't join a race now. One case per rule.
enum RaceJoinRefusal: LocalizedError, Equatable {
    /// Past the halfway instant between start and deadline.
    case pastHalfway
    /// Already `RaceRules.maxRacers` racers.
    case full
    /// This account is already racing.
    case alreadyJoined

    var errorDescription: String? {
        switch self {
        case .pastHalfway:   return "This race is past halfway, so it's closed to new racers."
        case .full:          return "This race is full."
        case .alreadyJoined: return "You're already in this race."
        }
    }
}

enum RaceJoinWindow {
    /// Nil when joining is allowed: before the halfway instant, fewer than 8
    /// racers, and none of them this account.
    static func refusal(start: Date, deadline: Date, entryCount: Int, hasOwnEntry: Bool,
                        now: Date) -> RaceJoinRefusal? {
        if hasOwnEntry { return .alreadyJoined }
        if now >= RaceRules.halfway(start: start, deadline: deadline) { return .pastHalfway }
        if entryCount >= RaceRules.maxRacers { return .full }
        return nil
    }
}
