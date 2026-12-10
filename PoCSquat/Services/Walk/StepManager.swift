import SwiftUI
import Combine
import HealthKit
import CoreMotion
import UserNotifications
import UIKit
import WidgetKit

// MARK: - Calendar Day Model

struct CalendarDay: Identifiable {
    let id: Date
    let date: Date
    let weekday: Int
    let goal: Int
    let steps: Int?
    let tag: String?
    let tagEmoji: String?
    let tagColor: Color?

    var isToday: Bool  { Calendar.current.isDateInToday(date) }
    var isFuture: Bool { date > Calendar.current.startOfDay(for: Date()) && !isToday }
    var progress: Double {
        guard let s = steps else { return 0 }
        return min(1.0, Double(s) / Double(max(1, goal)))
    }
    var goalMet: Bool? {
        guard let s = steps, !isFuture else { return nil }
        return s >= goal
    }
}

// MARK: - Activity Tag Config

struct ActivityTagConfig: Identifiable, Codable, Hashable {
    var id: String
    var name: String
    var emoji: String
    var colorIndex: Int

    // Light values are the original fixed palette; dark values are lifted so custom
    // activity tags don't go muddy in dark mode, matching the treatment already used
    // for pet accent colors.
    static let palette: [Color] = [
        Color(UIColor { tc in tc.userInterfaceStyle == .dark
            ? UIColor(red: 0.55, green: 0.72, blue: 0.95, alpha: 1)
            : UIColor(red: 0.40, green: 0.60, blue: 0.90, alpha: 1) }),  // blue
        Color(UIColor { tc in tc.userInterfaceStyle == .dark
            ? UIColor(red: 0.48, green: 0.78, blue: 0.58, alpha: 1)
            : UIColor(red: 0.35, green: 0.65, blue: 0.45, alpha: 1) }),  // green
        Color(UIColor { tc in tc.userInterfaceStyle == .dark
            ? UIColor(red: 0.95, green: 0.58, blue: 0.35, alpha: 1)
            : UIColor(red: 0.90, green: 0.45, blue: 0.20, alpha: 1) }),  // orange
        Color(UIColor { tc in tc.userInterfaceStyle == .dark
            ? UIColor(red: 0.78, green: 0.60, blue: 0.44, alpha: 1)
            : UIColor(red: 0.62, green: 0.45, blue: 0.30, alpha: 1) }),  // brown
        Color(UIColor { tc in tc.userInterfaceStyle == .dark
            ? UIColor(red: 0.95, green: 0.48, blue: 0.48, alpha: 1)
            : UIColor(red: 0.85, green: 0.30, blue: 0.30, alpha: 1) }),  // red
        Color(UIColor { tc in tc.userInterfaceStyle == .dark
            ? UIColor(red: 0.72, green: 0.55, blue: 0.92, alpha: 1)
            : UIColor(red: 0.55, green: 0.35, blue: 0.80, alpha: 1) }),  // purple
    ]

    var color: Color { Self.palette[colorIndex % Self.palette.count] }

    static let defaults: [ActivityTagConfig] = [
        ActivityTagConfig(id: "Rest",   name: "Rest",   emoji: "🛋️",  colorIndex: 0),
        ActivityTagConfig(id: "Walk",   name: "Walk",   emoji: "🚶",  colorIndex: 1),
        ActivityTagConfig(id: "Run",    name: "Run",    emoji: "🏃",  colorIndex: 2),
        ActivityTagConfig(id: "Hike",   name: "Hike",   emoji: "⛰️", colorIndex: 3),
        ActivityTagConfig(id: "Cardio", name: "Cardio", emoji: "❤️‍🔥", colorIndex: 4),
        ActivityTagConfig(id: "Bike",   name: "Bike",   emoji: "🚴", colorIndex: 5),
    ]
}

// MARK: - Step Manager

@MainActor
final class StepManager: ObservableObject {
    @Published var todaySteps: Int = 0
    @Published var todayDistanceMeters: Double = 0   // actual HealthKit walking+running distance
    @Published var trackingMode: TrackingMode = .healthKit
    @Published var isLoading = false
    @Published var permissionDenied = false

    @Published var dailyGoal: Int = 10_000 {
        didSet {
            UserDefaults.standard.set(dailyGoal, forKey: UDKey.dailyGoal)
            // Nil out unlocked weekday overrides so they inherit the new goal
            for wd in 1...7 where !lockedWeekdays.contains(wd) {
                weekdayGoals[wd] = nil
            }
        }
    }
    @Published var useCustomSchedule: Bool = false {
        didSet { UserDefaults.standard.set(useCustomSchedule, forKey: UDKey.useCustomSchedule) }
    }
    @Published var weekdayGoals: [Int: Int] = [:] {
        didSet { saveWeekdayGoals() }
    }
    @Published var lockedWeekdays: Set<Int> = [] {
        didSet { saveLockedWeekdays() }
    }
    @Published var weekdayTags: [Int: String] = [:] {
        didSet { saveWeekdayTags() }
    }
    @Published var tagConfigs: [ActivityTagConfig] = ActivityTagConfig.defaults {
        didSet { saveTagConfigs() }
    }
    @Published var historicalDayGoals: [String: Int] = [:] {
        didSet { saveHistoricalDayGoals() }
    }
    @Published var weeklyCalendar: [CalendarDay] = []

    enum TrackingMode: String, CaseIterable, Identifiable {
        case healthKit = "Apple Health"
        case appOnly   = "App Only"
        var id: String { rawValue }
    }

    /// Internal so tests can save and restore what they touch.
    enum UDKey {
        static let dailyGoal          = "stepDailyGoal"
        static let useCustomSchedule  = "stepUseCustomSchedule"
        static let weekdayGoals       = "stepWeekdayGoals"
        static let lockedWeekdays     = "stepLockedWeekdays"
        static let weekdayTags        = "stepWeekdayTags"
        static let tagConfigs         = "stepTagConfigs"
        static let historicalDayGoals = "stepHistoricalDayGoals"
    }

    private let healthStore = HKHealthStore()
    private let pedometer   = CMPedometer()
    private var observerQuery: HKObserverQuery?

    var currentGoal: Int {
        if useCustomSchedule {
            let wd = Calendar.current.component(.weekday, from: Date())
            return weekdayGoals[wd] ?? dailyGoal
        }
        return dailyGoal
    }

    /// A day's goal as the calendars judge it: a past day's frozen goal when
    /// one was stored, otherwise the schedule's goal for its weekday. Reads
    /// only: unlike `refreshWeeklyCalendar` it never stores a goal. The month
    /// calendar and the 30-day trend both count "goals met" with this, so
    /// they agree with the week strip's day cells.
    func goal(for date: Date, now: Date = Date(), calendar: Calendar = .current) -> Int {
        Self.goal(on: date, today: now, calendar: calendar, stored: historicalDayGoals[dayKey(date)],
                  useCustomSchedule: useCustomSchedule, weekdayGoals: weekdayGoals, dailyGoal: dailyGoal)
    }

    nonisolated static func goal(on date: Date, today: Date, calendar: Calendar, stored: Int?,
                                 useCustomSchedule: Bool, weekdayGoals: [Int: Int], dailyGoal: Int) -> Int {
        if calendar.startOfDay(for: date) < calendar.startOfDay(for: today), let stored { return stored }
        let weekday = calendar.component(.weekday, from: date)
        return (useCustomSchedule ? weekdayGoals[weekday] : nil) ?? dailyGoal
    }

    var remainingSteps:  Int    { max(0, currentGoal - todaySteps) }
    var remainingMeters: Double {
        let goalMeters = Double(currentGoal) * 0.762
        // Prefer actual HealthKit distance; fall back to step × avg stride when not yet loaded.
        if todayDistanceMeters > 0 {
            return max(0, goalMeters - todayDistanceMeters)
        }
        return Double(remainingSteps) * 0.762
    }
    var progress:        Double { min(1.0, Double(todaySteps) / Double(max(1, currentGoal))) }

    /// Tracking "day" starts at 3 AM local time (not midnight).
    var dayStart: Date { Self.trackingDayStart() }

    /// The start of the tracking day containing `now`: 3 AM local time, or
    /// the previous day's 3 AM before that. Static so the Siri steps intent
    /// counts over the same day as the Home ring.
    nonisolated static func trackingDayStart(now: Date = Date(), calendar cal: Calendar = .current) -> Date {
        var c = cal.dateComponents([.year, .month, .day], from: now)
        c.hour = 3; c.minute = 0; c.second = 0
        guard let t = cal.date(from: c) else { return cal.startOfDay(for: now) }
        return now < t ? t.addingTimeInterval(-86400) : t
    }

    init() {
        loadPersistedValues()
        // Register the observer at launch, not only after Home asks for
        // authorisation: Health's background delivery launches the app in the
        // background, where no view appears, and only a query registered by
        // then receives the update.
        if trackingMode == .healthKit, !isWKTUITestMode, !AppModelContainer.isRunningUnderTests {
            observeHealthKit()
        }
    }

    func initialize() async {
        switch trackingMode {
        case .healthKit:
            // -WKTDemo too: the Health permission sheet would open over Home
            // at the start of every how-to recording.
            guard !isWKTUITestMode, !isWKTDemoMode else { break }
            await authorizeAndFetchHealthKit()
        case .appOnly:   startPedometer()
        }
    }

    func switchTrackingMode(to mode: TrackingMode) {
        pedometer.stopUpdates()
        trackingMode = mode
        Task { await initialize() }
    }

    func refresh() async {
        if trackingMode == .healthKit { await fetchHealthKitSteps() }
    }

    // MARK: - Weekly Calendar

    /// The calendar week `weekOffset` whole weeks from the one containing
    /// `now`: the strip's seven days.
    nonisolated static func stripWeek(weekOffset: Int, now: Date, calendar: Calendar) -> DateInterval {
        let thisWeek = InsightsSummary.calendarWeek(containing: now, calendar: calendar)
        guard weekOffset != 0,
              let start = calendar.date(byAdding: .weekOfYear, value: weekOffset, to: thisWeek.start) else {
            return thisWeek
        }
        return InsightsSummary.calendarWeek(containing: start, calendar: calendar)
    }

    /// The week strip Home and Health share: the locale's calendar week
    /// containing `now` (`InsightsSummary.calendarWeek`), moved by
    /// `weekOffset` whole calendar weeks. Until 2026-10-27 it was three days
    /// either side of today, which Home and Health called "This week" while
    /// Insights' "This week" meant the calendar week.
    func refreshWeeklyCalendar(sessions: [WalkSession], weekOffset: Int = 0,
                               now: Date = Date(), calendar cal: Calendar = .current) async {
        let today = cal.startOfDay(for: now)
        let weekStart = Self.stripWeek(weekOffset: weekOffset, now: now, calendar: cal).start
        let dates = (0..<7).compactMap { cal.date(byAdding: .day, value: $0, to: weekStart) }

        // HealthKit counts for the window's past days only: from its first day
        // to the start of the day after its last, or to the start of today
        // when the window reaches today (today is `todaySteps`).
        let hkCounts: [Date: Int]
        if trackingMode == .healthKit, let first = dates.first, let last = dates.last, first < today {
            let afterLast = cal.date(byAdding: .day, value: 1, to: last) ?? last
            // nil (query failed) looks like no data here, as it always has.
            hkCounts = await fetchWeeklyStepCounts(from: first, to: min(afterLast, today)) ?? [:]
        } else {
            hkCounts = [:]
        }

        var days: [CalendarDay] = []
        for date in dates {
            let wd = cal.component(.weekday, from: date)

            // Past days use frozen historical goal; today/future always track current settings
            let computed = (useCustomSchedule ? weekdayGoals[wd] : nil) ?? dailyGoal
            let goal: Int
            if date < today {
                let key = dayKey(date)
                if let stored = historicalDayGoals[key] {
                    goal = stored
                } else {
                    historicalDayGoals[key] = computed
                    goal = computed
                }
            } else {
                goal = computed
            }

            let steps: Int?
            if date > today {
                steps = nil
            } else if date == today {
                steps = todaySteps
            } else if trackingMode == .healthKit {
                steps = hkCounts[date]
            } else {
                // App Only: recorded sessions' steps, rides excluded.
                steps = ActivitySummaryContent.humanSteps(on: date, in: sessions, calendar: cal)
            }

            let tag       = weekdayTags[wd]
            let tagConfig = tag.flatMap { id in tagConfigs.first { $0.id == id } }
            days.append(CalendarDay(
                id: date, date: date, weekday: wd, goal: goal, steps: steps,
                tag: tag, tagEmoji: tagConfig?.emoji, tagColor: tagConfig?.color
            ))
        }
        weeklyCalendar = days
    }

    private static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.locale     = Locale(identifier: "en_US_POSIX")
        return f
    }()

    private func dayKey(_ date: Date) -> String {
        Self.dayFormatter.string(from: date)
    }

    /// Health's step count for each day from `startDate` to `endDate`. Nil
    /// when Health is not available on this device or the query failed; an
    /// empty dictionary (or zeros) when it ran and found no samples. HealthKit
    /// never says whether read access was turned off: a denied read is an
    /// empty result, not nil.
    func fetchStepCounts(from startDate: Date, to endDate: Date) async -> [Date: Int]? {
        return await fetchWeeklyStepCounts(from: startDate, to: endDate)
    }

    private func fetchWeeklyStepCounts(from startDate: Date, to endDate: Date) async -> [Date: Int]? {
        guard HKHealthStore.isHealthDataAvailable() else { return nil }
        let cal       = Calendar.current
        let stepType  = HKQuantityType(.stepCount)
        let predicate = HKQuery.predicateForSamples(withStart: startDate, end: endDate)

        return await withCheckedContinuation { cont in
            let q = HKStatisticsCollectionQuery(
                quantityType: stepType,
                quantitySamplePredicate: predicate,
                options: .cumulativeSum,
                anchorDate: startDate,
                intervalComponents: DateComponents(day: 1)
            )
            q.initialResultsHandler = { _, results, error in
                guard let results else {
                    // Read access that was never asked for is not a failure:
                    // there is simply nothing Wockett may read yet.
                    if let hkError = error as? HKError, hkError.code == .errorAuthorizationNotDetermined {
                        cont.resume(returning: [:])
                    } else {
                        cont.resume(returning: nil)
                    }
                    return
                }
                var counts: [Date: Int] = [:]
                results.enumerateStatistics(from: startDate, to: endDate) { stats, _ in
                    let steps = stats.sumQuantity()?.doubleValue(for: .count()) ?? 0
                    counts[cal.startOfDay(for: stats.startDate)] = Int(steps)
                }
                cont.resume(returning: counts)
            }
            healthStore.execute(q)
        }
    }

    // MARK: - HealthKit

    /// Write types: workout records, their GPS route, distance samples, calories.
    /// The route is its own permission: HealthWorkoutWriter has always built
    /// one, but without this it was never allowed, finishRoute failed into
    /// a log line, and walks reached Health with no map (release audit,
    /// 2026-09-25). Existing users are asked once for just this type.
    static var coreShareTypes: Set<HKSampleType> {
        [
            .workoutType(),
            HKSeriesType.workoutRoute(),
            HKQuantityType(.distanceWalkingRunning),
            HKQuantityType(.distanceCycling),
            HKQuantityType(.activeEnergyBurned)
        ]
    }

    /// What the step ring and the rest of the app read. The Health tab's
    /// recovery and gait types are not here: they are asked for from that tab
    /// (`HealthExtrasAccess`), so the first-launch sheet stays short.
    static var coreReadTypes: Set<HKObjectType> {
        [HKQuantityType(.stepCount), HKQuantityType(.distanceWalkingRunning)]
    }

    private func authorizeAndFetchHealthKit() async {
        guard HKHealthStore.isHealthDataAvailable() else { return }
        do {
            try await healthStore.requestAuthorization(toShare: Self.coreShareTypes, read: Self.coreReadTypes)
            permissionDenied = false
            await fetchHealthKitSteps()
            observeHealthKit()
        } catch {
            permissionDenied = true
        }
    }

    private func fetchHealthKitSteps() async {
        let predicate = HKQuery.predicateForSamples(withStart: dayStart, end: Date())
        async let steps = fetchTodaySum(HKQuantityType(.stepCount),              unit: .count(),  predicate: predicate)
        async let dist  = fetchTodaySum(HKQuantityType(.distanceWalkingRunning), unit: .meter(),  predicate: predicate)
        let (s, d) = await (steps, dist)
        todaySteps          = Int(s)
        todayDistanceMeters = d
        writeWidgetData(steps: Int(s), distance: d)
    }

    private func writeWidgetData(steps: Int, distance: Double) {
        WidgetSnapshot.write(steps: steps, distanceMeters: distance, goal: currentGoal)
    }

    private func fetchTodaySum(_ type: HKQuantityType, unit: HKUnit, predicate: NSPredicate) async -> Double {
        await withCheckedContinuation { cont in
            let q = HKStatisticsQuery(quantityType: type, quantitySamplePredicate: predicate,
                                      options: .cumulativeSum) { _, result, _ in
                cont.resume(returning: result?.sumQuantity()?.doubleValue(for: unit) ?? 0)
            }
            healthStore.execute(q)
        }
    }

    /// Watches for new step samples, in the foreground and, with background
    /// delivery, while the app is not running. Safe to call more than once:
    /// enabling delivery again is a no-op and the query is registered once.
    private func observeHealthKit() {
        guard HKHealthStore.isHealthDataAvailable() else { return }
        let stepType = HKQuantityType(.stepCount)
        // Hourly is the finest frequency HealthKit allows for step counts.
        healthStore.enableBackgroundDelivery(for: stepType, frequency: .hourly) { _, _ in }
        guard observerQuery == nil else { return }
        let q = HKObserverQuery(sampleType: stepType, predicate: nil) { [weak self] _, completion, _ in
            Task { @MainActor [weak self] in
                await self?.fetchHealthKitSteps()
                // Races: after today's steps, bounded by its own time limit
                // and skipped within 15 minutes of the last pass.
                await RaceSyncCoordinator.shared.backgroundSync(trigger: .healthKitWake)
                // Tell HealthKit the delivery was handled. Until 1.14 this was
                // never called, which stops background deliveries after a few
                // misses.
                completion()
            }
        }
        observerQuery = q
        healthStore.execute(q)
    }

    // MARK: - Core Motion

    private func startPedometer() {
        guard CMPedometer.isStepCountingAvailable() else { return }
        pedometer.startUpdates(from: dayStart) { [weak self] data, error in
            guard let data, error == nil else { return }
            Task { @MainActor [weak self] in self?.todaySteps = data.numberOfSteps.intValue }
        }
    }

    // MARK: - Persistence

    private func loadPersistedValues() {
        let d = UserDefaults.standard
        // Load lockedWeekdays first so dailyGoal.didSet respects locks when it fires
        if let raw = d.array(forKey: UDKey.lockedWeekdays) as? [Int] {
            lockedWeekdays = Set(raw)
        }
        if let raw = d.dictionary(forKey: UDKey.weekdayTags) as? [String: String] {
            weekdayTags = Dictionary(uniqueKeysWithValues: raw.compactMap { k, v in Int(k).map { ($0, v) } })
        }
        if let data = d.data(forKey: UDKey.tagConfigs),
           let configs = try? JSONDecoder().decode([ActivityTagConfig].self, from: data) {
            tagConfigs = configs
        }
        if let raw = d.dictionary(forKey: UDKey.historicalDayGoals) as? [String: Int] {
            historicalDayGoals = raw
        }
        if d.object(forKey: UDKey.dailyGoal) != nil { dailyGoal = d.integer(forKey: UDKey.dailyGoal) }
        useCustomSchedule = d.bool(forKey: UDKey.useCustomSchedule)
        if let raw = d.dictionary(forKey: UDKey.weekdayGoals) as? [String: Int] {
            weekdayGoals = Dictionary(uniqueKeysWithValues: raw.compactMap { k, v in Int(k).map { ($0, v) } })
        }
    }

    private func saveWeekdayGoals() {
        let raw = Dictionary(uniqueKeysWithValues: weekdayGoals.map { ("\($0.key)", $0.value) })
        UserDefaults.standard.set(raw, forKey: UDKey.weekdayGoals)
    }

    private func saveLockedWeekdays() {
        UserDefaults.standard.set(Array(lockedWeekdays), forKey: UDKey.lockedWeekdays)
    }

    private func saveWeekdayTags() {
        let raw = Dictionary(uniqueKeysWithValues: weekdayTags.map { ("\($0.key)", $0.value) })
        UserDefaults.standard.set(raw, forKey: UDKey.weekdayTags)
    }

    private func saveTagConfigs() {
        if let data = try? JSONEncoder().encode(tagConfigs) {
            UserDefaults.standard.set(data, forKey: UDKey.tagConfigs)
        }
    }

    private func saveHistoricalDayGoals() {
        UserDefaults.standard.set(historicalDayGoals, forKey: UDKey.historicalDayGoals)
    }

    // MARK: - Streak Protection Notification

    /// Schedules a 4:30 PM nudge if the user is still short of their goal.
    /// Safe to call every time the app foregrounds — cancels itself if goal is met.
    func scheduleStreakNudge(currentStreak: Int) async {
        let notifications = NotificationService.shared
        // Cancel first so an early return below (goal met, window passed) still
        // clears an earlier pending nudge — the previous code did this too.
        notifications.cancel(.streakNudge)
        guard notifications.isEnabled(.streakNudge) else { return }

        let remaining = remainingSteps
        guard remaining > 500 else { return }

        // Don't schedule if the 4:30 PM window has already passed today
        let now = Date()
        var comps = Calendar.current.dateComponents([.year, .month, .day], from: now)
        comps.hour = 16; comps.minute = 30
        guard let fireDate = Calendar.current.date(from: comps), fireDate > now else { return }

        let walkMins = max(5, Int(Double(remaining) * 0.762 / 84))
        let title = currentStreak > 1
            ? "Keep your \(currentStreak)-day streak alive! 🔥"
            : "Don't break your streak today! 🔥"
        let body = "You're \(remaining.formatted()) steps away — a \(walkMins)-min walk closes the gap."

        let trigger = UNCalendarNotificationTrigger(
            dateMatching: Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate),
            repeats: false
        )
        await notifications.schedule(.streakNudge, title: title, body: body, trigger: trigger)
    }
}
