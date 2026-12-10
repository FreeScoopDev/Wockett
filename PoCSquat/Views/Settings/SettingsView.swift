import SwiftUI
import UserNotifications
import UIKit

// MARK: - Settings View

struct SettingsView: View {
    @EnvironmentObject private var stepManager: StepManager
    var bannerStore: BannerStore = .shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @State private var isAddingAffirmation = false
    @State private var newAffirmation = ""

    @AppStorage("notif_weeklySummary")     private var weeklySummaryEnabled = true
    @AppStorage("notif_hydration")         private var hydrationEnabled = true
    @AppStorage("notif_streakProtection")  private var streakProtectionEnabled = true
    @AppStorage("notif_petNudge")          private var petNudgeEnabled = true
    @AppStorage("notif_untrackedWalk")     private var untrackedWalkEnabled = false
    @AppStorage(RaceNotificationSettings.raceUpdatesKey) private var raceUpdatesEnabled = true
    @AppStorage("walk_breakPromptMinutes") private var breakPromptMinutes = 3
    @State private var notifAuthorized = false
    @State private var notifQuiet = false
    @State private var notifDenied = false
    // False until the first status read, so the line under the chip never
    // shows the "not asked yet" text to someone who has notifications on.
    @State private var notifStatusKnown = false
    @State private var showScheduleSheet = false
    @State private var showGoalSheet = false
    // Set when a legacy calendar-reminder delete could not do what the user asked.
    @State private var legacyRemovalProblem: LegacyReminderRemoval?

    #if DEBUG
    @EnvironmentObject private var petStore:      PetStore
    @EnvironmentObject private var historyStore:  WalkHistoryStore
    @EnvironmentObject private var routeStore:    CustomRouteStore
    @State private var devSeedMessage: String? = nil
    #endif

    private var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—"
    }
    private var buildNumber: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "—"
    }

    var body: some View {
        ZStack {
            Color.earthBg.ignoresSafeArea()
            List {

                // ── Tracking ──────────────────────────────────────
                Section {
                    // The only way into the goal editor. Its Home tile went in the
                    // 2026-09-01 de-clutter, which left 1.10–1.12 with no way to
                    // change the goal, the weekly schedule or the tags.
                    Button {
                        showGoalSheet = true
                    } label: {
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Daily step goal").foregroundColor(.earthCream)
                                Text(stepManager.useCustomSchedule
                                     ? "Weekly schedule · \(stepManager.currentGoal.formatted()) today"
                                     : "\(stepManager.currentGoal.formatted()) steps")
                                    .font(.wktLabel).foregroundColor(.earthMuted)
                            }
                        } icon: { Image(wkt: .target).wktIcon(.row, tint: .earthGreen) }
                    }
                    .accessibilityIdentifier("settings.stepGoal")
                    .listRowBackground(Color.earthCard)

                    VStack(alignment: .leading, spacing: 10) {
                        Text("Data source")
                            .foregroundColor(.earthCream)
                        WktSegmentedPicker(selection: $stepManager.trackingMode,
                                           options: StepManager.TrackingMode.allCases.map { .init(value: $0, title: $0.rawValue) })
                        .onChange(of: stepManager.trackingMode) { _, m in stepManager.switchTrackingMode(to: m) }
                        Text(stepManager.trackingMode == .healthKit
                             ? "Steps are pulled from Apple Health. HealthKit permission required."
                             : "Steps are counted by this app using the device's motion sensor.")
                            .font(.wktLabel).foregroundColor(.earthMuted)
                    }
                    .padding(.vertical, 4)
                    .listRowBackground(Color.earthCard)

                    if stepManager.trackingMode == .healthKit {
                        Button {
                            if let url = HealthExtrasAccess.healthAppURL { UIApplication.shared.open(url) }
                        } label: {
                            Label { Text("Open Apple Health") } icon: { Image(wkt: .openHealth).wktIcon(.row, tint: .earthGreen) }
                                .foregroundColor(.earthGreen)
                        }
                        .listRowBackground(Color.earthCard)
                    }

                    // Was outside any Section, so it floated between Tracking
                    // and Notifications with no heading.
                    VStack(alignment: .leading, spacing: 6) {
                        Stepper(
                            "Break prompt after \(breakPromptMinutes) min",
                            value: $breakPromptMinutes,
                            in: 1...15
                        )
                        .foregroundColor(.earthCream)
                        Text("Shows a \"still moving?\" check-in when no movement is detected for this long during an active session.")
                            .font(.wktLabel).foregroundColor(.earthMuted)
                    }
                    .padding(.vertical, 4)
                    .listRowBackground(Color.earthCard)
                } header: { WktListHeader(title: "Tracking") }

                // ── Notifications ─────────────────────────────────
                Section {
                    HStack {
                        Label { Text("Status") } icon: { Image(wkt: .notifications).wktIcon(.row, tint: .earthCream) }
                            .foregroundColor(.earthCream)
                        Spacer()
                        WktStatusChip(text: NotificationStatusText.chip(authorized: notifAuthorized, quiet: notifQuiet),
                                      dot: notifAuthorized ? .earthGreen : notifQuiet ? .earthMuted : .earthOrange)
                    }
                    .listRowBackground(Color.earthCard)

                    // The switches below keep their position whatever iOS allows,
                    // so this says what will actually arrive.
                    if notifStatusKnown, let explanation = NotificationStatusText.explanation(authorized: notifAuthorized,
                                                                            quiet: notifQuiet,
                                                                            denied: notifDenied) {
                        Text(explanation)
                            .font(.wktLabel).foregroundColor(.earthMuted)
                            .accessibilityIdentifier("settings.notifications.status")
                            .listRowBackground(Color.earthCard)
                    }

                    if !notifAuthorized {
                        if notifDenied {
                            // Only iOS Settings can reverse a denial.
                            Button {
                                if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                                    UIApplication.shared.open(url)
                                }
                            } label: {
                                Label { Text("Enable in iOS Settings") } icon: { Image(wkt: .openExternal).wktIcon(.row, tint: .earthGreen) }
                                    .foregroundColor(.earthGreen)
                            }
                            .listRowBackground(Color.earthCard)
                        } else {
                            // Never asked, or quiet delivery only: Wockett can prompt from here.
                            Button {
                                Task { await promptForAlerts() }
                            } label: {
                                Label { Text("Turn On Alerts") } icon: { Image(wkt: .notifications).wktIcon(.row, tint: .earthGreen) }
                                    .foregroundColor(.earthGreen)
                            }
                            .listRowBackground(Color.earthCard)
                        }
                    }

                    Toggle(isOn: $weeklySummaryEnabled) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Weekly activity summary")
                                .foregroundColor(.earthCream)
                            Text("Sunday evening recap of steps, distance, and streak")
                                .font(.wktLabel).foregroundColor(.earthMuted)
                        }
                    }
                    .tint(.earthGreenFill)
                    .disabled(!(notifAuthorized || notifQuiet))
                    .listRowBackground(Color.earthCard)

                    Toggle(isOn: $hydrationEnabled) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Post-walk hydration reminder")
                                .foregroundColor(.earthCream)
                            Text("Reminds you to drink water 5 minutes after finishing a walk")
                                .font(.wktLabel).foregroundColor(.earthMuted)
                        }
                    }
                    .tint(.earthGreenFill)
                    .disabled(!(notifAuthorized || notifQuiet))
                    .listRowBackground(Color.earthCard)

                    Toggle(isOn: $streakProtectionEnabled) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Streak protection nudge")
                                .foregroundColor(.earthCream)
                            Text("4:30 PM reminder when you're still short of today's step goal")
                                .font(.wktLabel).foregroundColor(.earthMuted)
                        }
                    }
                    .tint(.earthGreenFill)
                    .disabled(!(notifAuthorized || notifQuiet))
                    .listRowBackground(Color.earthCard)

                    Toggle(isOn: $petNudgeEnabled) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Pet walk nudge")
                                .foregroundColor(.earthCream)
                            Text("9 AM reminder when a pet hasn't been on a walk in a couple of days")
                                .font(.wktLabel).foregroundColor(.earthMuted)
                        }
                    }
                    .tint(.earthGreenFill)
                    .disabled(!(notifAuthorized || notifQuiet))
                    .listRowBackground(Color.earthCard)

                    Toggle(isOn: $untrackedWalkEnabled) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Untracked walk nudge")
                                .foregroundColor(.earthCream)
                            Text("When you've walked without tracking it.")
                                .font(.wktLabel).foregroundColor(.earthMuted)
                        }
                    }
                    .tint(.earthGreenFill)
                    .disabled(!(notifAuthorized || notifQuiet))
                    .listRowBackground(Color.earthCard)

                    Toggle(isOn: $raceUpdatesEnabled) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Race updates")
                                .foregroundColor(.earthCream)
                            Text("Starts, passes, finishes and results in races you've joined")
                                .font(.wktLabel).foregroundColor(.earthMuted)
                        }
                    }
                    .tint(.earthGreenFill)
                    .disabled(!(notifAuthorized || notifQuiet))
                    .listRowBackground(Color.earthCard)
                } header: {
                    WktListHeader(title: "Notifications")
                } footer: {
                    // Was the untracked-walk switch's own caption, three lines long.
                    Text("Wockett checks for untracked activity and race progress a few times a day, so those arrive afterwards, sometimes an hour or more later.")
                        .font(.wktLabel).foregroundColor(.earthMuted)
                }

                // ── Walk Reminders ────────────────────────────────
                Section {
                    let notifications = NotificationService.shared
                    if notifications.walkReminders.isEmpty {
                        Text("Get a notification when it's time to walk — once, daily, or on a chosen day each week.")
                            .font(.wktLabel).foregroundColor(.earthMuted)
                            .listRowBackground(Color.earthCard)
                    } else {
                        ForEach(notifications.walkReminders) { reminder in
                            HStack {
                                Label {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(reminder.title).foregroundColor(.earthCream)
                                        Text(reminder.scheduleSummary())
                                            .font(.wktLabel).foregroundColor(.earthMuted)
                                    }
                                } icon: { Image(wkt: .calendarClock).wktIcon(.row, tint: .earthCream) }
                                Spacer()
                                Button {
                                    notifications.removeWalkReminder(id: reminder.id)
                                } label: {
                                    Image(wkt: .discard)
                                        .wktIcon(.inline, tint: .red.opacity(0.7))
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Delete \(reminder.title) reminder")
                            }
                            .listRowBackground(Color.earthCard)
                        }
                    }
                    Button {
                        showScheduleSheet = true
                    } label: {
                        Label { Text("Add Walk Reminder") } icon: { Image(wkt: .calendarAdd).wktIcon(.row, tint: .earthGreen) }
                            .foregroundColor(.earthGreen)
                    }
                    .listRowBackground(Color.earthCard)
                } header: { WktListHeader(title: "Walk reminders") }

                // Reminders an earlier version put in the user's Calendar. Shown only
                // while any remain, so they can still be deleted from here.
                let legacy = WalkSchedulerService.shared
                if !legacy.scheduledWalkEventIDs.isEmpty {
                    Section {
                        ForEach(Array(legacy.scheduledWalkEventIDs.enumerated()), id: \.element) { idx, eventID in
                            HStack {
                                Label { Text("Calendar Reminder \(idx + 1)") } icon: { Image(wkt: .calendar).wktIcon(.row, tint: .earthCream) }
                                    .foregroundColor(.earthCream)
                                Spacer()
                                Button {
                                    Task {
                                        let outcome = await legacy.removeWalk(eventID: eventID)
                                        if outcome == .accessDenied || outcome == .failed {
                                            legacyRemovalProblem = outcome
                                        }
                                    }
                                } label: {
                                    Image(wkt: .discard)
                                        .wktIcon(.inline, tint: .red.opacity(0.7))
                                        // A 16pt glyph is the visual; the tap
                                        // target has to be 44pt regardless.
                                        .frame(minWidth: 44, minHeight: 44)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Delete calendar reminder \(idx + 1)")
                            }
                            .listRowBackground(Color.earthCard)
                        }
                    } header: {
                        WktListHeader(title: "Calendar reminders")
                    } footer: {
                        Text("Added to your Calendar by an earlier version of Wockett. New reminders are notifications; these stay until you delete them. Deleting one needs access to your calendar, so the first tap will ask.")
                            .font(.wktLabel).foregroundColor(.earthMuted)
                    }
                }

                // ── Motivational Quotes ───────────────────────────
                Section {
                    if bannerStore.userAffirmations.isEmpty && !isAddingAffirmation {
                        Text("Add personal affirmations to show on Home alongside the built-in quotes.")
                            .font(.wktLabel).foregroundColor(.earthMuted)
                            .listRowBackground(Color.earthCard)
                    }
                    ForEach(bannerStore.userAffirmations, id: \.self) { affirmation in
                        Text(affirmation)
                            .font(.wktBodyText).foregroundColor(.earthCream)
                            .listRowBackground(Color.earthCard)
                    }
                    .onDelete { bannerStore.delete(at: $0) }

                    if isAddingAffirmation {
                        HStack(spacing: 8) {
                            TextField("Your affirmation…", text: $newAffirmation)
                                .foregroundColor(.earthCream)
                                .submitLabel(.done)
                                .onSubmit {
                                    bannerStore.add(newAffirmation)
                                    newAffirmation = ""
                                    isAddingAffirmation = false
                                }
                            Button("Add") {
                                bannerStore.add(newAffirmation)
                                newAffirmation = ""
                                isAddingAffirmation = false
                            }
                            .foregroundColor(.earthGreen)
                            .disabled(newAffirmation.trimmingCharacters(in: .whitespaces).isEmpty)
                        }
                        .listRowBackground(Color.earthCard)
                    } else {
                        Button {
                            isAddingAffirmation = true
                        } label: {
                            Label { Text("Add Affirmation") } icon: { Image(wkt: .add).wktIcon(.row, tint: .earthGreen) }
                                .foregroundColor(.earthGreen)
                        }
                        .listRowBackground(Color.earthCard)
                    }
                } header: { WktListHeader(title: "Motivational quotes") }

                // ── Community ─────────────────────────────────────
                CommunitySettingsSection()

                // ── Support ───────────────────────────────────────
                Section {
                    // The website's help page, in the browser like Privacy
                    // Policy and Terms. A full in-app guide is for later.
                    Button {
                        if let url = SupportContact.helpURL { openURL(url) }
                    } label: {
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Help")
                                Text("How-tos and answers on wockett.app.")
                                    .font(.wktLabel).foregroundColor(.earthMuted)
                            }
                        } icon: {
                            Image(wkt: .help).wktIcon(.row, tint: .earthGreen)
                        }
                        .foregroundColor(.earthGreen)
                    }
                    .accessibilityIdentifier("settings.help")
                    .listRowBackground(Color.earthCard)

                    NavigationLink {
                        TipJarView()
                    } label: {
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Support Wockett")
                                Text("Optional tip jar. Unlocks nothing that's free today.")
                                    .font(.wktLabel).foregroundColor(.earthMuted)
                            }
                        } icon: {
                            Image(wkt: .supportHeart).wktIcon(.row, tint: .earthGreen)
                        }
                        .foregroundColor(.earthGreen)
                    }
                    .listRowBackground(Color.earthCard)

                    // Always here, unlike the system rating prompt, which iOS
                    // shows at most three times a year and never in TestFlight.
                    // Opens the App Store's write-a-review page directly.
                    Button {
                        if let url = URL(string: AppStoreLink.writeReview) {
                            openURL(url)
                        }
                    } label: {
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Rate Wockett")
                                Text("A rating or a few words on the App Store helps other walkers find it.")
                                    .font(.wktLabel).foregroundColor(.earthMuted)
                            }
                        } icon: {
                            Image(wkt: .rateApp).wktIcon(.row, tint: .earthGreen)
                        }
                        .foregroundColor(.earthGreen)
                    }
                    .accessibilityIdentifier("settings.rateApp")
                    .listRowBackground(Color.earthCard)
                } header: { WktListHeader(title: "Support") }

                // ── About ─────────────────────────────────────────
                Section {
                    HStack {
                        Text("Version").foregroundColor(.earthCream)
                        Spacer()
                        Text("\(appVersion) (\(buildNumber))").font(.wktBodyText).foregroundColor(.earthMuted)
                    }
                    .listRowBackground(Color.earthCard)

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Troubleshooting").foregroundColor(.earthCream)
                        Group {
                            Text("• Steps not updating? Try switching Data Source to App Only and back to Apple Health.")
                            Text("• If Health permission was denied, go to Settings → Privacy → Health → Wockett to re-enable.")
                            Text("• Walk history syncs between your own devices through your private iCloud. Wockett never sees it.")
                        }
                        .font(.wktLabel).foregroundColor(.earthMuted)
                    }
                    .padding(.vertical, 4)
                    .listRowBackground(Color.earthCard)

                    Button {
                        if let url = SupportContact.mailURL(subject: "Wockett Feedback") {
                            openURL(url)
                        }
                    } label: {
                        Label { Text("Send Feedback") } icon: { Image(wkt: .envelope).wktIcon(.row, tint: .earthGreen) }
                            .foregroundColor(.earthGreen)
                    }
                    .listRowBackground(Color.earthCard)

                    // Guideline 5.1.1(i) wants the policy reachable from inside
                    // the app, not only from the App Store listing. Same URL as
                    // App Store Connect should hold; the site is GitHub Pages
                    // serving `docs/` under the wockett.app CNAME.
                    Button {
                        if let url = CommunityTerms.privacyURL { openURL(url) }
                    } label: {
                        Label { Text("Privacy Policy") } icon: { Image(wkt: .lock).wktIcon(.row, tint: .earthGreen) }
                            .foregroundColor(.earthGreen)
                    }
                    .listRowBackground(Color.earthCard)

                    // The Terms a first community action asks the user to agree
                    // to (CommunityTermsSheet), readable at any time.
                    Button {
                        if let url = CommunityTerms.termsURL { openURL(url) }
                    } label: {
                        Label { Text("Terms of Service") } icon: { Image(wkt: .terms).wktIcon(.row, tint: .earthGreen) }
                            .foregroundColor(.earthGreen)
                    }
                    .listRowBackground(Color.earthCard)

                    TrailDataCreditsView()

                    NavigationLink {
                        TrailRegionsView()
                    } label: {
                        Label { Text("Trail Regions") } icon: { Image(wkt: .cloudDownload).wktIcon(.row, tint: .earthGreen) }
                            .foregroundColor(.earthGreen)
                    }
                    .listRowBackground(Color.earthCard)
                } header: { WktListHeader(title: "About") }



                #if DEBUG
                // ── Developer ─────────────────────────────────────
                Section {
                    Button {
                        DevSeedStore.seedScreenshotDemo(
                            history: historyStore, pets: petStore, routes: routeStore)
                        devSeedMessage = "Seeded. Dismiss Settings to see changes."
                    } label: {
                        Label { Text("Seed Screenshot Demo") } icon: { Image(wkt: .camera).wktIcon(.row, tint: .earthGreen) }
                            .foregroundColor(.earthGreen)
                    }
                    .listRowBackground(Color.earthCard)

                    Button {
                        DevSeedStore.clearScreenshotDemo(
                            history: historyStore, pets: petStore, routes: routeStore)
                        devSeedMessage = "Demo data cleared."
                    } label: {
                        Label { Text("Clear Demo Data") } icon: { Image(wkt: .discard).wktIcon(.row, tint: .red.opacity(0.75)) }
                            .foregroundColor(.red.opacity(0.75))
                    }
                    .listRowBackground(Color.earthCard)

                    Button {
                        DevSeedStore.seedWalkSessions(into: historyStore)
                        devSeedMessage = "Seeded [TEST] streak data."
                    } label: {
                        Label { Text("Seed [TEST] Streak Data") } icon: { Image(wkt: .calories).wktIcon(.row, tint: .earthMuted) }
                            .foregroundColor(.earthMuted)
                    }
                    .listRowBackground(Color.earthCard)

                    Button {
                        DevSeedStore.clearTestSessions(from: historyStore)
                        DevSeedStore.clearTestRoutes(from: routeStore)
                        devSeedMessage = "Cleared [TEST] data."
                    } label: {
                        Label { Text("Clear [TEST] Data") } icon: { Image(wkt: .discard).wktIcon(.row, tint: .red.opacity(0.55)) }
                            .foregroundColor(.red.opacity(0.55))
                    }
                    .listRowBackground(Color.earthCard)

                    if let msg = devSeedMessage {
                        Text(msg)
                            .font(.wktLabel)
                            .foregroundColor(.earthMuted)
                            .listRowBackground(Color.earthCard)
                    }
                } header: { WktListHeader(title: "Developer") }
                #endif

            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            // Rows without their own font take the row-title size.
            .font(.wktRowTitle)
            .labelStyle(WktRowLabelStyle())
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("settings.root")
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.large)
        .sheet(isPresented: $showScheduleSheet) { WalkReminderSheet() }
        .sheet(isPresented: $showGoalSheet) { GoalEditorSheet(stepManager: stepManager) }
        .alert(
            legacyRemovalProblem == .accessDenied ? "Calendar access needed" : "Could not delete reminder",
            isPresented: Binding(
                get: { legacyRemovalProblem != nil },
                set: { if !$0 { legacyRemovalProblem = nil } }
            )
        ) {
            if legacyRemovalProblem == .accessDenied,
               let url = URL(string: UIApplication.openSettingsURLString) {
                // Only iOS Settings can reverse a denial.
                Button("Open Settings") { UIApplication.shared.open(url) }
            }
            Button("OK", role: .cancel) {}
        } message: {
            if legacyRemovalProblem == .accessDenied {
                Text("Wockett needs full calendar access to find and remove this reminder. Allow it in iOS Settings, or delete the event in the Calendar app.")
            } else {
                Text("The reminder may still be in your Calendar. You can delete it from the Calendar app.")
            }
        }
        .task {
            NotificationService.shared.pruneExpiredWalkReminders()
            await refreshNotificationStatus()
        }
        .onChange(of: scenePhase) { _, phase in
            // The denied line sends people to iOS Settings; read the status
            // again when they come back, or the line contradicts what they did.
            if phase == .active { Task { await refreshNotificationStatus() } }
        }
        .onChange(of: [weeklySummaryEnabled, hydrationEnabled, streakProtectionEnabled, petNudgeEnabled,
                       raceUpdatesEnabled]) { old, new in
            // A toggle switched on while delivery is only quiet is the user asking
            // for alerts — the moment for the real prompt.
            if zip(old, new).contains(where: { !$0 && $1 }) { Task { await promptForAlerts() } }
        }
        .onChange(of: raceUpdatesEnabled) { _, isOn in
            // Off removes every race's scheduled pings; on puts them back.
            Task { await RaceSyncCoordinator.shared.raceUpdatesChanged(isOn: isOn) }
        }
        .onChange(of: untrackedWalkEnabled) { _, isOn in
            guard isOn else { return }
            Task {
                await promptForAlerts()
                // The untracked-walk check reads Core Motion history in the
                // background, where it cannot ask. Launch no longer asks either,
                // so this switch is the moment. After the alert prompt, not
                // alongside it, so the two never stack.
                await ActivityDetectionService.shared.requestAccessIfNeverAsked()
            }
        }
    }

    private func refreshNotificationStatus() async {
        let svc = NotificationService.shared
        await svc.refreshStatus()
        notifAuthorized = svc.isFullyAuthorized
        notifQuiet      = svc.authorizationStatus == .provisional
        notifDenied     = svc.authorizationStatus == .denied
        notifStatusKnown = true
    }

    private func promptForAlerts() async {
        guard !notifAuthorized else { return }
        await NotificationService.shared.requestFullAuthorization()
        await refreshNotificationStatus()
    }
}

// MARK: - Schedule Walk Sheet

private struct WalkReminderSheet: View {
    @Environment(\.dismiss) private var dismiss

    @State private var title = "Morning Walk"
    @State private var startTime: Date = {
        Calendar.current.date(bySettingHour: 7, minute: 30, second: 0, of: Date()) ?? Date()
    }()
    @State private var repeatOption: RepeatOption = .daily
    /// `Calendar` weekday numbering: 1 = Sunday … 7 = Saturday.
    @State private var selectedWeekday = 2
    @State private var isScheduling = false
    @State private var scheduleFailed = false

    enum RepeatOption: String, CaseIterable, Identifiable {
        case once   = "Once"
        case daily  = "Daily"
        case weekly = "Weekly"
        var id: String { rawValue }
    }

    private let weekdays: [(String, Int)] = [
        ("Mon", 2), ("Tue", 3), ("Wed", 4), ("Thu", 5), ("Fri", 6), ("Sat", 7), ("Sun", 1)
    ]

    var body: some View {
        NavigationStack {
            ZStack {
                Color.earthBg.ignoresSafeArea()
                Form {
                    Section {
                        TextField("Title", text: $title)
                            .foregroundColor(.earthCream)
                            .listRowBackground(Color.earthCard)
                        // No forced .colorScheme(.dark): it drew a dark pill on the
                        // light sheet in light mode.
                        DatePicker("Time", selection: $startTime, displayedComponents: .hourAndMinute)
                            .tint(.earthGreen)
                            .listRowBackground(Color.earthCard)
                    } header: { WktListHeader(title: "Reminder") }

                    Section {
                        WktSegmentedPicker(selection: $repeatOption,
                                           options: RepeatOption.allCases.map { .init(value: $0, title: $0.rawValue) })
                            .listRowBackground(Color.earthCard)

                        if repeatOption == .weekly {
                            // Seven days don't fit one segmented row: chips that wrap.
                            WktFlowRow {
                                ForEach(weekdays, id: \.1) { label, day in
                                    WktChoiceChip(title: label, selected: selectedWeekday == day) { selectedWeekday = day }
                                }
                            }
                            .listRowBackground(Color.earthCard)
                        }
                    } header: { WktListHeader(title: "Repeat") }
                }
                .scrollContentBackground(.hidden)
                .font(.wktRowTitle)
            }
            .navigationTitle("Add Walk Reminder")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .foregroundColor(.earthMuted)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        Task { await schedule() }
                    } label: {
                        if isScheduling {
                            ProgressView().tint(.earthGreen)
                        } else {
                            Text("Add").bold().foregroundColor(.earthGreen)
                        }
                    }
                    .disabled(isScheduling || title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .alert("Could not add reminder", isPresented: $scheduleFailed) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Turn on notifications for Wockett in iOS Settings → Notifications.")
            }
        }
    }

    private func schedule() async {
        isScheduling = true
        let comps = Calendar.current.dateComponents([.hour, .minute], from: startTime)
        let hour = comps.hour ?? 7, minute = comps.minute ?? 30

        let schedule: WalkReminder.Schedule
        switch repeatOption {
        case .once:
            // The chosen time today, or tomorrow if that has already passed.
            var date = Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: Date()) ?? Date()
            if date < Date() { date = Calendar.current.date(byAdding: .day, value: 1, to: date) ?? date }
            schedule = .once(date)
        case .daily:
            schedule = .daily(hour: hour, minute: minute)
        case .weekly:
            schedule = .weekly(weekday: selectedWeekday, hour: hour, minute: minute)
        }

        let reminder = WalkReminder(title: title.trimmingCharacters(in: .whitespaces), schedule: schedule)
        let success = await NotificationService.shared.addWalkReminder(reminder)
        isScheduling = false
        if success { dismiss() } else { scheduleFailed = true }
    }
}
