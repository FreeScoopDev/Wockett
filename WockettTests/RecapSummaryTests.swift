import Testing
import Foundation
import UIKit
import SwiftUI
@testable import PoCSquat

/// Year in review (`RecapSummary`, `RecapText`, `RecapCard`). Every case fixes
/// the calendar's time zone: CI runs in UTC, and the year's edges are where a
/// session in the wrong time zone lands in the wrong year.
@MainActor
struct RecapSummaryTests {

    /// Tokyo, nine hours ahead of UTC: 23:59 on 31 December there is still
    /// 31 December in UTC, and 00:00 on 1 January there is 31 December 15:00 UTC.
    private var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        c.locale = Locale(identifier: "en_US")
        return c
    }

    private func date(_ y: Int, _ m: Int, _ d: Int, hour: Int = 9, minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: hour, minute: minute))!
    }

    private func session(_ when: Date, meters: Double = 1_000, minutes: Double = 30,
                         activity: String = "walking", petIds: [UUID] = [], pets: [UUID: Double] = [:],
                         flagged: Bool = false) -> WalkSession {
        var s = WalkSession(id: UUID(), routeName: "Walk", date: when, elapsedTime: minutes * 60,
                            totalDistance: meters, waypoints: [], lapCount: 0, isLoop: false,
                            activePetIds: petIds, activityType: activity, petDistances: pets)
        s.flaggedPossibleVehicle = flagged
        return s
    }

    private func stats(_ sessions: [WalkSession], pets: [PetProfile] = [], _ period: RecapPeriod,
                       metric: Bool = true) -> RecapStats {
        RecapSummary.stats(sessions, pets: pets, period: period, calendar: calendar, metric: metric)
    }

    // MARK: Boundaries

    @Test("23:59 on 31 December is last year and 00:00 on 1 January is the new one, in the person's time zone")
    func yearBoundary() {
        let sessions = [
            session(date(2025, 12, 31, hour: 23, minute: 59), meters: 1_000),
            session(date(2026, 1, 1, hour: 0, minute: 0), meters: 2_000)
        ]
        #expect(stats(sessions, .year(2025)).distanceMeters == 1_000)
        #expect(stats(sessions, .year(2026)).distanceMeters == 2_000)
        #expect(stats(sessions, .month(year: 2025, month: 12)).sessions == 1)
        #expect(stats(sessions, .month(year: 2026, month: 1)).sessions == 1)
        #expect(RecapSummary.months(sessions, in: 2025, calendar: calendar) == [.month(year: 2025, month: 12)],
                "00:00 on 1 January is not a January chip under last year")
        #expect(RecapSummary.months(sessions, in: 2026, calendar: calendar) == [.month(year: 2026, month: 1)])
        var utc = calendar
        utc.timeZone = TimeZone(identifier: "UTC")!
        #expect(RecapSummary.stats(sessions, pets: [], period: .year(2025), calendar: utc, metric: true).sessions == 2,
                "fixture: in UTC both are still 31 December")
    }

    @Test("A month ends at midnight on its last day")
    func monthBoundary() {
        let sessions = [
            session(date(2026, 3, 31, hour: 23, minute: 59)),
            session(date(2026, 4, 1, hour: 0))
        ]
        #expect(stats(sessions, .month(year: 2026, month: 3)).sessions == 1)
        #expect(stats(sessions, .month(year: 2026, month: 4)).sessions == 1)
        #expect(RecapSummary.months(sessions, in: 2026, calendar: calendar)
                == [.month(year: 2026, month: 3), .month(year: 2026, month: 4)])
    }

    // MARK: Totals

    @Test("Totals: distance (rides included), activities, time, active days and the longest outing")
    func totals() {
        let sessions = [
            session(date(2026, 5, 2, hour: 8), meters: 3_000, minutes: 40),
            session(date(2026, 5, 2, hour: 18), meters: 2_000, minutes: 20),               // same day
            session(date(2026, 5, 9), meters: 14_000, minutes: 50, activity: "cycling"),   // rides count, as in Insights
            session(date(2026, 5, 10), meters: 1_500, activity: "stationary"),
            session(date(2026, 5, 11), meters: 50_000, flagged: true)                      // possibly driving: out
        ]
        let s = stats(sessions, .year(2026))
        #expect(s.sessions == 4)
        #expect(s.distanceMeters == 20_500)
        #expect(s.duration == (40 + 20 + 50 + 30) * 60)
        #expect(s.activeDays == 3, "two sessions on one day are one active day")
        #expect(s.longestOutingMeters == 14_000)
    }

    @Test("Pet-credit entries are not activities")
    func petCreditEntriesLeftOut() {
        let pet = UUID()
        let credit = session(date(2026, 6, 1), meters: 800, minutes: 0, activity: "stationary", petIds: [pet])
        #expect(credit.isPetCreditEntry, "fixture")
        let s = stats([session(date(2026, 6, 1), meters: 1_000), credit], .year(2026))
        #expect(s.sessions == 1)
        #expect(s.distanceMeters == 1_000)
        #expect(s.longestOutingMeters == 1_000)
        #expect(!RecapSummary.hasSessions([credit], in: .year(2026), calendar: calendar),
                "a period with only credit entries is empty")
    }

    // MARK: Streaks

    @Test("A streak counts only its days inside the period")
    func streakClippedToPeriod() {
        // 29 Dec 2025 – 3 Jan 2026: six days in a row across the new year.
        let sessions = (0..<6).map { session(calendar.date(byAdding: .day, value: $0, to: date(2025, 12, 29))!) }
        #expect(stats(sessions, .year(2025)).longestStreakDays == 3, "29, 30, 31 December")
        #expect(stats(sessions, .year(2026)).longestStreakDays == 3, "1, 2, 3 January")
        #expect(stats(sessions, .month(year: 2026, month: 1)).longestStreakDays == 3)
    }

    @Test("The longest streak is the longest run, not the latest; a gap breaks it")
    func longestRun() {
        let days = [1, 2, 3, 4, 6, 8, 9]
        let sessions = days.map { session(date(2026, 7, $0)) } + [session(date(2026, 7, 2, hour: 20))]
        let s = stats(sessions, .month(year: 2026, month: 7))
        #expect(s.longestStreakDays == 4)
        #expect(stats([session(date(2026, 7, 5))], .year(2026)).longestStreakDays == 1)
        #expect(RecapText.days(1) == "1 day")
    }

    // MARK: Pets

    @Test("Per-pet distance uses petDistances when present and the whole session when not")
    func petDistances() {
        let nala = PetProfile(name: "Nala"), rex = PetProfile(name: "Rex")
        let sessions = [
            session(date(2026, 2, 1), meters: 3_000, petIds: [nala.id, rex.id],
                    pets: [nala.id: 3_000, rex.id: 1_200]),                   // Rex joined partway
            session(date(2026, 2, 3), meters: 2_000, petIds: [nala.id])       // pre-1.7: no petDistances
        ]
        let s = stats(sessions, pets: [nala, rex], .year(2026))
        #expect(s.pets.map(\.name) == ["Nala", "Rex"])
        #expect(s.pets[0].distanceMeters == 5_000)
        #expect(s.pets[0].sessions == 2)
        #expect(s.pets[1].distanceMeters == 1_200)
        #expect(s.pets[1].sessions == 1)
    }

    @Test("Only pets that took part, and only pets still in the app")
    func petsThatTookPart() {
        let nala = PetProfile(name: "Nala"), stayedHome = PetProfile(name: "Bo")
        let removed = UUID()
        let sessions = [session(date(2026, 2, 1), meters: 1_000, petIds: [nala.id, removed])]
        let s = stats(sessions, pets: [nala, stayedHome], .year(2026))
        #expect(s.pets.map(\.name) == ["Nala"])
        #expect(stats([session(date(2026, 2, 1))], .year(2026)).pets.isEmpty, "no pets: no pet block")
    }

    @Test("A pet's line counts only its sessions inside the period")
    func petSessionsOutsidePeriod() {
        let nala = PetProfile(name: "Nala"), rex = PetProfile(name: "Rex")
        let sessions = [
            session(date(2025, 12, 31, hour: 23, minute: 59), meters: 9_000, petIds: [rex.id]),  // Rex: only last year
            session(date(2025, 6, 1), meters: 4_000, petIds: [nala.id]),                        // Nala: last year
            session(date(2026, 3, 1), meters: 1_500, petIds: [nala.id]),                        // and this year
            session(date(2027, 1, 1, hour: 0), meters: 7_000, petIds: [nala.id])                // and next year
        ]
        let s = stats(sessions, pets: [nala, rex], .year(2026))
        #expect(s.pets.map(\.name) == ["Nala"], "a pet whose only session is outside the period has no line")
        #expect(s.pets.first?.sessions == 1)
        #expect(s.pets.first?.distanceMeters == 1_500)
    }

    @Test("A pet-credit entry counts in its pet's line, not in the activities")
    func petCreditInPetLine() {
        let nala = PetProfile(name: "Nala")
        let credit = session(date(2026, 6, 1), meters: 800, minutes: 0, activity: "stationary", petIds: [nala.id])
        #expect(credit.isPetCreditEntry, "fixture")
        let s = stats([session(date(2026, 6, 2), meters: 1_000), credit], pets: [nala], .year(2026))
        #expect(s.sessions == 1, "the credit entry is not an activity")
        #expect(s.distanceMeters == 1_000)
        #expect(s.pets.map(\.name) == ["Nala"])
        #expect(s.pets.first?.sessions == 1)
        #expect(s.pets.first?.distanceMeters == 800)
    }

    @Test("The card names three pets, then 'and N more'")
    func morePets() {
        let pets = (1...5).map { PetProfile(name: "Pet \($0)") }
        let s = stats([session(date(2026, 2, 1), petIds: pets.map(\.id))], pets: pets, .year(2026))
        #expect(s.pets.count == 5)
        #expect(RecapText.morePets(s) == "and 2 more")
        let three = stats([session(date(2026, 2, 1), petIds: Array(pets.prefix(3)).map(\.id))],
                          pets: pets, .year(2026))
        #expect(RecapText.morePets(three) == nil)
    }

    // MARK: Empty and periods

    @Test("No sessions: an empty recap and a plain line")
    func emptyInput() {
        let s = stats([], .year(2026))
        #expect(s.isEmpty)
        #expect(s.distanceMeters == 0 && s.activeDays == 0 && s.longestStreakDays == 0 && s.pets.isEmpty)
        #expect(RecapSummary.months([], in: 2026, calendar: calendar).isEmpty)
        #expect(RecapText.empty(.year(2025), now: date(2026, 5, 1), calendar: calendar) == "Nothing recorded in 2025.")
        #expect(RecapText.empty(.year(2026), now: date(2026, 5, 1), calendar: calendar)
                == "Nothing recorded yet in 2026.")
    }

    @Test("In January the recap opens on last year; otherwise on this year so far")
    func defaultPeriod() {
        let lastYear = [session(date(2025, 8, 1))]
        #expect(RecapSummary.defaultPeriod(lastYear, now: date(2026, 1, 15), calendar: calendar) == .year(2025))
        #expect(RecapSummary.defaultPeriod(lastYear, now: date(2026, 2, 1), calendar: calendar) == .year(2026))
        #expect(RecapSummary.defaultPeriod([], now: date(2026, 1, 15), calendar: calendar) == .year(2026),
                "nothing last year: this year, not an empty card")
        #expect(RecapSummary.years(lastYear, now: date(2026, 1, 15), calendar: calendar) == [2026, 2025])
        #expect(RecapSummary.years([], now: date(2026, 1, 15), calendar: calendar) == [2026])
    }

    @Test("A period still running says so")
    func labels() {
        let now = date(2026, 12, 4)
        #expect(RecapText.periodLabel(.year(2026), now: now, calendar: calendar) == "2026 so far")
        #expect(RecapText.periodLabel(.year(2025), now: now, calendar: calendar) == "2025")
        #expect(RecapText.periodLabel(.month(year: 2026, month: 3), now: now, calendar: calendar) == "March 2026")
        #expect(RecapText.periodLabel(.month(year: 2026, month: 12), now: now, calendar: calendar)
                == "December 2026 so far")
    }

    @Test("A year is written in the person's calendar, not as a Gregorian number")
    func japaneseCalendarYear() {
        var japanese = Calendar(identifier: .japanese)
        japanese.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        japanese.locale = Locale(identifier: "en_US")
        let now = date(2026, 12, 4)
        let y = japanese.component(.year, from: now)
        let label = RecapText.periodLabel(.year(y), now: now, calendar: japanese)
        let f = DateFormatter()
        f.calendar = japanese
        f.timeZone = japanese.timeZone
        f.locale = japanese.locale
        f.setLocalizedDateFormatFromTemplate("Gy")
        let formatted = f.string(from: now)
        #expect(label != "\(y) so far", "the bare era year alone is ambiguous")
        #expect(label != "2026 so far")
        #expect(label == formatted + " so far")
        #expect(label.contains("Reiwa"))
    }

    // MARK: Wording and units

    @Test("Singular and plural, and the person's unit")
    func wording() {
        let one = stats([session(date(2026, 2, 1), meters: 1_609.344)], .year(2026), metric: false)
        #expect(RecapText.across(one) == "across 1 activity")
        #expect(RecapText.outings(1) == "1 outing")
        #expect(RecapText.distance(one.distanceMeters, metric: false).contains("mi"))
        #expect(RecapText.distance(5_000, metric: true).contains("km"))
        #expect(RecapText.activities(2) == "2 activities")
    }

    @Test("VoiceOver reads the card in its order, without a pet block when there are no pets")
    func accessibilityLabel() {
        let s = stats([session(date(2026, 2, 1), meters: 1_000)], .year(2026))
        let label = RecapText.accessibilityLabel(s, now: date(2026, 12, 4), calendar: calendar)
        #expect(label.hasPrefix("Wockett recap, 2026 so far. "))
        #expect(label.contains("across 1 activity"))
        #expect(label.contains("Longest streak, 1 day"))
        #expect(!label.contains("pets"))
    }

    // MARK: Share image

    @Test("The share image renders at the fixed size, and is not blank")
    func shareImage() throws {
        let nala = PetProfile(name: "Nala")
        let s = stats([session(date(2026, 2, 1), meters: 4_000, petIds: [nala.id])], pets: [nala], .year(2026))
        let image = try #require(RecapCard.image(stats: s, periodLabel: "2026 so far"))
        #expect(image.size == RecapCard.size)
        #expect(image.scale == RecapCard.renderScale)
        let cg = try #require(image.cgImage)
        #expect(cg.width == 1_080 && cg.height == 1_440)
        #expect(distinctColours(cg) > 2, "a blank or single-colour image is not a card")

        // The card's background, in its 22 pt left padding at mid-height:
        // away from the rounded corners, the border, the text and the tiles.
        let dark = UIColor(Color.earthCard).resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark))
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        #expect(dark.getRed(&r, green: &g, blue: &b, alpha: &a), "fixture")
        let pixel = try #require(rgb(cg, x: Int(11 * RecapCard.renderScale), y: cg.height / 2))
        let tolerance = 3.0 / 255
        #expect(abs(pixel.r - Double(r)) <= tolerance && abs(pixel.g - Double(g)) <= tolerance
                && abs(pixel.b - Double(b)) <= tolerance,
                "background \(pixel) is the dark earthCard (\(r), \(g), \(b))")
    }

    /// One pixel's colour, 0...1, in device RGB.
    private func rgb(_ image: CGImage, x: Int, y: Int) -> (r: Double, g: Double, b: Double)? {
        var px = [UInt8](repeating: 0, count: 4)
        guard let ctx = CGContext(data: &px, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        // Draw the image shifted so (x, y), counted from the top, lands on the one pixel.
        ctx.draw(image, in: CGRect(x: -x, y: -(image.height - 1 - y), width: image.width, height: image.height))
        return (Double(px[0]) / 255, Double(px[1]) / 255, Double(px[2]) / 255)
    }

    /// How many different colours a coarse grid of the image holds.
    private func distinctColours(_ image: CGImage) -> Int {
        let w = image.width, h = image.height
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        let space = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(data: &pixels, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return 0 }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        var seen = Set<UInt32>()
        for y in stride(from: 0, to: h, by: 8) {
            for x in stride(from: 0, to: w, by: 8) {
                let i = (y * w + x) * 4
                seen.insert(UInt32(pixels[i]) << 16 | UInt32(pixels[i + 1]) << 8 | UInt32(pixels[i + 2]))
            }
        }
        return seen.count
    }
}
