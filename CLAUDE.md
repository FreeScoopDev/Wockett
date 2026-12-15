# Wockett — project memory

Read this first. It exists so each session doesn't re-derive the same facts.
Written 2026-09-05. Correct it when it goes stale — a wrong note is worse than none.

## What this is

**Wockett** — iOS walking/running/cycling app with pet step tracking. Live on the
App Store (Apple ID 6794364736), free, for iPhone and iPad (`iosUniversal`).
Sold in the US, Canada, GB, IE, DE, FR, ES, IT, NL, AT, CH, BE, SE and DK as of
2026-11-10; the public pages name no countries, so they don't go stale. Check a
storefront with `curl -s 'https://itunes.apple.com/lookup?id=6794364736&country=gb'`
(`resultCount` 1 means it is sold there). Solo project; Joe is not a
developer by trade and asks for the reasoning, not just the command.

**The repo is called `PoCSquat`, and so are the app target and the scheme.** The
product is Wockett. This is legacy naming from a prototype. Renaming would risk
signing, entitlements, the widget bundle ID and the App Store record for zero
user benefit — scored and deliberately declined. Don't "fix" it.

| Thing | Name |
| --- | --- |
| GitHub repo | `FreeScoopDev/Wockett` |
| Local folder | `~/Desktop/Apps/PoCSquat` (was `~/Desktop/PoCSquat` until 2026-09-26) |
| App target / scheme | `PoCSquat` |
| Widget + Live Activity | `WocketWidgetExtension` (one `t`) |
| Apple Watch app | `WockettWatch` (bundle ID `Scoops.PoCSquat.watchkitapp`, scheme `WockettWatch`) |
| Watch complications | `WockettWatchWidgets` (bundle ID `Scoops.PoCSquat.watchkitapp.widgets`, built by the `WockettWatch` scheme) |
| Unit tests | `WockettTests` |
| UI tests | `WockettUITests` |

Zero third-party dependencies — every import is an Apple framework. Keep it that
way unless there's a strong reason; adding the first one is a real decision.

## Non-obvious things that have already cost time

- **The Apple Watch app is a remote; the phone owns every session**
  (`feat/watch-walk-remote`, 2026-11-20). `WatchBridge`
  (`PoCSquat/Services/`) owns the iPhone's `WCSession` and
  `WatchSessionModel` (`WockettWatch/`) the watch's; both speak the Codable
  types in the root file `WatchWalkLink.swift` (one JSON blob under one key),
  which also holds the watch's display and haptic rules so `WockettTests`
  covers them. The watch tracks nothing (no location, HealthKit or workout
  there yet). Watch commands go through the existing paths only: Start posts
  to `WalkIntentInbox` like Siri, Pause/Resume as the Live Activity toggle,
  Finish is `ActiveWalkStore.end(.save)`. **Start from the watch works only
  while Wockett is in front on the iPhone**: a When In Use app cannot begin
  location from the background, and a watch message wakes the phone in the
  background (checked 2026-11-20:
  https://developer.apple.com/documentation/corelocation/handling-location-updates-in-the-background ,
  https://developer.apple.com/documentation/watchconnectivity/wcsession/sendmessage(_:replyhandler:errorhandler:)),
  so otherwise the phone replies `needsPhone` and nothing half-starts; a
  Start the phone took but did not begin within 5 s replies `notStarted`.
  `WatchBridge` observes `ActiveWalkStore` (`withObservationTracking`), so
  every end path reaches the watch at once, not only on the 1 s check. The
  watch says the phone's own words (`SessionWording`, sent in
  `WatchWalkState.noun`/`title`: a hike says "hike"); `WatchActivity` is for
  icons and the picker only. Commands are `sendMessage` with a
  reply, never queued (`transferUserInfo` is out: a stale Finish would end a
  walk nobody meant to end). State goes by `updateApplicationContext` on each
  phase change and at most every 5 s for distance; the watch runs its own
  timer. Indoor walks live in `StationaryWalkView`, not `ActiveWalkStore`,
  so the screen reports them to `WatchBridge.indoorWalk` and the watch shows
  them without Pause or Finish. `WatchBridge.activate()` does nothing under
  tests or `-WKTUITest`. **Driving it on paired simulators:** the watch
  simulator takes no scripted taps, so Debug watch builds press a button on
  a Darwin notification: `xcrun simctl spawn <watch> notifyutil -p
  wkt.watch.pause` (also `resume`, `finish`, `done`, `start-walking`,
  `start-running`, `start-cycling`, `start-stationary`). Install the watch
  app (`…/PoCSquat.app/Watch/WockettWatch.app`) on the watch *before* the
  iPhone app on the phone, or `WCSession` on the phone reports the watch app
  not installed; `simctl terminate` of the watch app can flip that too.
  Shutting the phone simulator down is how to see "iPhone not reachable".
  **The watch's connection decisions are `WatchRemoteLink`**
  (`fix/watch-link-honesty`, 2026-12-04; in WatchWalkLink.swift, pure, tested
  in `WatchRemoteLinkTests`); `WatchSessionModel` only moves messages and
  timers. "iPhone not reachable" comes only from `WCSession`; an error, an
  undecodable reply or the 10 s timeout is "No answer from your iPhone. Try
  again." (`WatchLinkNotice`), and anything heard from the phone clears both.
  Every state the phone sends is stamped `sentAt`; a live context older than
  `staleStateAge` (2 min, or with no stamp: a 1.20 phone) is not shown as
  running and the watch asks for state instead (replies are always current).
  Every state after a save carries `lastFinished` (found in Walk History when
  a session stops being live; indoor walks report it through
  `WatchBridge.indoorWalkSaved`), so the summary survives a lost Finish
  reply; the watch shows it once, only for a session it showed live (or
  while Finish waits), within `summaryMaxAge` (15 min), remembered across
  launches in `WatchSummaryMemory`. A failed save on Finish replies the
  paused state with `finishFailure: .notSaved`. All three fields are
  optional: 1.20 and later builds decode each other.
- **The watch complications are drawn by `WockettWatchWidgets`**, a watchOS
  WidgetKit extension embedded in `WockettWatch.app/PlugIns`
  (`feat/watch-complications`, 2026-11-20; bundle ID
  `Scoops.PoCSquat.watchkitapp.widgets`): Steps, Pets and a Start launcher
  that only opens the app's idle picker (`WatchWidgetLink.start`). The phone
  builds a `WatchGlanceSnapshot` (root file `WatchGlance.swift`: steps from
  `WidgetSnapshot`, the goal from `StepManager`, up to 3 pets from
  `PetStore.todaySteps`; id, name, emoji, steps and goal only, never owner
  details) and `WatchBridge` sends it. **One application context carries
  both keys**: `WatchWire.key` (walk state) and `WatchGlanceWire.key`
  (glance), merged by `WatchApplicationContext` on every send, because each
  `updateApplicationContext` replaces the whole dictionary; neither may
  overwrite the other (`WatchApplicationContextTests`; `WCSessionLink`
  sends through `WatchContextSender`, `WatchContextSenderTests`). The watch
  shows a context's walk state only when it differs from the last
  context's (`WatchContextWalkState`): a glance-only context repeats it,
  possibly older than a reply already shown. The context goes on
  every change; `transferCurrentComplicationUserInfo` only while a
  complication is on the face with budget left (50 a day) and at most every
  15 min, except at once for a new day, a goal change or the goal first
  reached (`WatchGlanceSendPolicy`, kept across launches in standard
  defaults). The simulator does not support complication transfers, so on
  paired simulators the complications update from the context only. The
  Watch app (`WatchGlanceStore`) keeps the newest snapshot in **the watch's
  App Group** (`AppGroup.identifier` again: a group container is per device,
  so it is the watch's own; `WockettWatch.entitlements`,
  `WockettWatchWidgets.entitlements`, proved only once Release Flow signs it)
  and reloads the timelines; `.backgroundTask(.watchConnectivity)` lets that
  happen with the app closed. The extension reads only the group (no
  WatchConnectivity, no Health). The step day ends at the phone's 3 AM
  (`StepManager.trackingDayStart`) and pet steps at midnight, so the snapshot
  carries both ends and the timeline adds an entry at each. `AppGroup.swift`,
  `WatchGlance.swift`, `WatchWalkLink.swift`, `DesignSystem.swift` and
  `WockettWatch/WatchSymbols.swift` are compiled into the extension by
  membership. **Seeding on simulators:** Debug iPhone builds push made-up
  numbers on `xcrun simctl spawn <phone> notifyutil -p wkt.phone.glance.seed`
  (also `goal`, `nopets`, `more`, `real`).
- **The Watch app's icon is a copy** of
  `PoCSquat/Assets.xcassets/AppIcon.appiconset/icon.png` in
  `WockettWatch/Assets.xcassets/AppIcon.appiconset/`. Change both together.
- **`PoCSquat/Design/WockettMark.swift` is also compiled into `WockettWatch`**
  (a membership exception in `project.pbxproj`). Keep it to SwiftUI and
  `DesignSystem.swift`: an iOS-only API or `WktSymbol` there breaks the watch
  build.
- **`Versions.xcconfig` owns the version numbers.** Never edit them in
  per-target build settings. `MARKETING_VERSION` is bumped in the release PR.
  `CURRENT_PROJECT_VERSION` is read only by a manual Xcode archive (emergency
  only since 2026-09-23), so it is **not** bumped after releases any more. It
  must stay defined, because `Info.plist` resolves `CFBundleVersion` from it.
- **Product → Archive in Xcode must not touch the working tree.** Until
  2026-09-15 the shared scheme had an Archive pre-action running
  `agvtool next-version -all`; every local archive left `CFBundleVersion`
  hardcoded to `2` in `Info.plist` and bumped the test targets' numbers in
  `project.pbxproj` — twice mistaken for a hand edit. Removed. If those two
  files show up modified with no one editing them, check the scheme's
  pre-actions first (`xcshareddata/xcschemes/PoCSquat.xcscheme`).
- **Xcode Cloud's build number is one counter across all workflows.** Every
  PR `CI Tests` run consumes a number, so a Release Flow archive after a few
  PRs jumps by that many (77 → 82 on 2026-09-15). Never predict the next
  number; read it off the finished archive (Slack `#wockett_release_updates`
  or App Store Connect).
- **Xcode Cloud ignores the file's build number** and auto-increments its own;
  a manual Xcode archive uses the file's value verbatim. That split is why
  post-release bookkeeping PRs existed (#35, #39, #57). With Release Flow as the
  only release path they are unnecessary. If an emergency manual archive is ever
  refused for a build number already used, raise `CURRENT_PROJECT_VERSION`
  above the latest in App Store Connect at that moment. The refusal is loud,
  not silent.
- **Release Flow could not ship to the App Store until 2026-09-23.** Its
  Distribution Preparation was "TestFlight (Internal Testing Only)", and Apple
  never accepts those builds for review. That is why 1.11 (builds 77, 82) only
  ever reached internal TestFlight, and why the public App Store went from 1.10
  straight to 1.12. It is also why 1.12 was a manual archive. Joe changed the
  setting to "TestFlight and App Store" that day. If Release Flow builds ever
  stop being offered under "Add Build" on an App Store version, check that
  setting first.
- **CloudKit traps, it doesn't throw.** `ModelContainer(...)` with a
  `cloudKitDatabase:` config returns fine, then CoreData sets CloudKit up
  *asynchronously* and traps on failure. `try?` cannot catch that. This killed
  every CI test run for days. `AppModelContainer.isRunningUnderTests` skips it.
  **A `ModelConfiguration` with no `cloudKitDatabase:` is not local**: the
  default is `.automatic`, which syncs whenever the app has the iCloud
  entitlement. The "local" fallback lacked `.none` until 2026-09-29, so every
  locally signed test run synced anyway (CI, unsigned, did not).
  `AppModelContainerTests` guards it, but only fails in a signed build.
- **`CKContainer(identifier:)` traps at creation without the iCloud entitlement**,
  and `TrailPackLibrary.shared` creates one inside `SquatCounterApp.init()`.
  A build with `CODE_SIGNING_ALLOWED=NO` has no entitlements at all, so the
  app dies before its first screen and every test in the scheme fails with
  "crashed before establishing connection". Simulator builds ad-hoc sign
  with their entitlements and need no certificate; leave signing alone in
  CI. Cost a full local run on 2026-09-28.
- **CloudKit Production only has what was deployed from Development**, and
  Development only gains a record type or field when a Debug build syncs a
  value for it. Production cannot add either by itself, so a model nobody
  exercised in Debug silently never syncs for users; the failure shows only in
  the device's sync logs. `CD_BookmarkedLocationRecord` was missing from
  Production for a month, along with the four `CD_<name>_ckAsset` fields a
  `Data` property overflows into when it is large (long walks, big custom
  routes); fixed by hand in Development and deployed on 2026-09-29. Check it:
  export Production (CloudKit Console → iCloud.Scoops.PoCSquat → Production →
  Schema → Export Schema…) and run
  `~/.claude/toolkit/bin/cloudkit-schema-check.sh <checkout> <export.ckdb>`;
  it exits 0 when Production has every field the SwiftData models need
  (verified to exit 1 on the pre-fix export). It covers only `CD_` types; the
  hand-written `CKRecord` types (SharedRoute, Challenge, …) are compared by
  hand. Deploying cannot be undone, so read the Deploy dialog's full list
  before confirming.
- **Public-database permissions are part of the schema, and `cktool` can't
  test them.** Since 2026-10-09 only the custom role `TrailPublisher` (given
  to Joe's user record in both environments) may create `TrailRegionPack`
  records; `_icloud` (any signed-in user) no longer can. The other public
  types keep CloudKit's defaults: any signed-in user creates, only the
  creator writes, everyone reads. `cktool` runs as the container's developer,
  which gets past security roles: a create without the role succeeded in
  Development and in Production. So a `cktool` run proves publishing works,
  never that a role blocks anyone; that needs an ordinary iCloud account
  (Console → Act As iCloud Account…), not yet done. Check the grants with
  `xcrun cktool export-schema … --environment production`.
- **`.safeAreaInset` already respects the safe area** even when the view it is
  attached to calls `.ignoresSafeArea()`. The modifier places its content inside
  the container's safe area regardless; `.ignoresSafeArea()` governs the view
  underneath. This entry previously claimed the opposite, and that wrong belief
  produced two commits of `padding(.bottom, 14 + geo.safeAreaInsets.bottom)` that
  double-counted the inset. Measured on an iPhone 17 (2026-09-05): the Routes
  panels' content already ends at y=791, exactly the top of the tab bar. Do not
  add the inset by hand. If a panel looks cut off, measure before theorising —
  the real cause in v1.10 was content below the fold in a 35%-height panel.
- **An assertion that cannot fail is worse than no assertion**, because it is
  counted as coverage. Two versions of the Routes "clipping" check passed green
  against a deliberately broken layout. Before claiming a test guards something,
  break the thing on purpose and watch the test go red. If it doesn't, the test
  is decorative — say so out loud rather than leaving it in place.
- **`isHittable` cannot see below-the-fold or visual-layout regressions.** Every
  element in both Routes panels sits 90-101pt above the tab bar with no
  scrolling, so hittability is true whatever the layout does. That class of bug
  needs snapshot testing (`fastlane snapshot`, still on the backlog).
- **Modal screens silently break UI tests.** A `fullScreenCover` still lets views
  beneath it satisfy `exists` queries — so tests fail on *taps*, not on the
  assertions that came first. Two of these (badge celebration, resume-walk
  alert) are suppressed under `-WKTUITest`.
- **Notification banners wake the UI-test interruption monitor.** The monitor
  exists for permission alerts; a banner also arrives there, and tapping one
  that has slid away fails the test at the tap, not at any assertion. The app
  must never hold notification authorization under `-WKTUITest` (launch and
  session start both skip the request), and the monitor ignores non-alerts.
  Cost a CI run on 2026-09-09.
- **A test's wall time includes its queue time for the main actor.** On the
  CI runner every main-actor test starts at once, so a test that waits for
  nothing can take 100 s, and `.timeLimit(.minutes(1))` failed correct builds
  (#186, #196, #252). Never set a `.timeLimit` (or any wall-clock hang guard)
  under 5 minutes, and never wait in a new test by polling with
  `Task.yield()` or short sleeps: each turn goes to the back of that queue
  (#252's test made 600). Have the fake signal instead, with a continuation
  the test awaits (a gate: `GatedStatuses.held()` in
  `ContributionStatusTests`). Added 2026-10-16.
- **`CLLocation.distance(from:)` is not a pure function.** For points within
  2° of each other it uses a flat projection whose scale is cached in one
  process-wide static and reused for any latitude within 0.005° (about
  550 m) of the cached one, so its answer depends on whatever distance any
  thread measured last (read from `_LocationEssentials`; reproduced on the
  iOS 26.5 and 27 simulators). The error is centimetres, which is harmless
  for display and navigation, but anything that must give the same answer
  twice cannot use it. `SharedRouteTrim.distance` has its own WGS 84
  calculation for this reason: two trims of one route disagreed by 1-3 cm in
  CI on 2026-10-13 (#224). Don't switch it back to `CLLocation`;
  `SharedRouteTrimTests/independentOfCoreLocationHistory` fails if you do.
- **The iOS Simulator has no Health app**, so HealthKit is always empty there.
  Step rings read 0. Expected, not a bug.

## Conventions

- **Trail regions follow `scripts/trail-pack/STANDARDS.md`**: the gates a
  pack must clear (coverage of at least 50% of a state's towns, and no
  coverage regression against the published version), what each build prints
  for review, the curation rules by builder version, and the loop for adding
  and improving states. A state that cannot clear the bar waits (Joe,
  2026-10-08). Update the page when a rule changes.
- **Icons** go through `WktSymbol` + `.wktIcon()`. No hardcoded `systemName:`
  or `systemImage:` strings. Variable-driven `systemName:` from a model
  property is fine and intended. There are zero again since 2026-10-01; keep
  it that way. This entry said "currently zero" on 2026-09-30 while five
  files had them, because the search missed
  `Label(…, systemImage: cond ? "a" : "b")`: search for both spellings.
- **Colours and fonts** come from `DesignSystem.swift`, which has dual target
  membership so the widget can't drift. 27 raw `.font(.system(size:))`
  sites remain in 14 files (2026-10-13, `git grep -c -E
  '\.font\(\.system\(size:' -- '*.swift'`; the widget has none), mostly
  emoji glyphs and the calendar views; fix opportunistically, don't sweep.
  The figure here was "~164" until then.
- **App-group keys live in `AppGroup.swift`** (repo root, dual target
  membership like `DesignSystem.swift`), and `WidgetSnapshot` is the one
  writer of the widget's numbers. No `"group.com.scoops.wockett"` or
  `"wkt_widget_*"` literals elsewhere: until 2026-09-28 the background
  refresh wrote `bg_todaySteps`, the widget read `wkt_widget_steps`, and the
  widget only changed when the app was opened. A new root file needs the
  four `project.pbxproj` entries `ProEntitlement.swift` has (file reference,
  two build files, root group, both Sources phases); the synchronized
  folders only cover their own target.
- **Shared UI components look the same everywhere they appear.** Joe's explicit
  standard (2026-09-04). If a component gains a variant, roll it to every screen
  that uses it rather than keeping two.
- **Screens are built from the shared design pieces** (2026-09-30 Home redesign):
  `DesignSystem.swift` for colours, the type scale (`wktMetric` … `wktLabel`,
  sentence case, no SF Mono) and `WktSpacing`; `PoCSquat/Design/` for
  `wktCard`, `WktSection` (heading above its cards, never inside),
  `WktDivider`, `WktProgressBar`, `WktStatusChip` (status is a chip, never a
  card), `WktPrimaryButton` (one per screen) / `WktSecondaryButton`,
  `WktPillButton`, `WktIconBadge`, `wktChoiceBackground` and `WktEmptyState`.
  A metric screen uses `Design/WktDetailPieces.swift`; a step ring is
  `WktGoalRing`; a mid-session notice is a `WktBanner`; pick-one controls
  are `WktSegmentedPicker` / `WktChoiceChip`; tags that may not fit one line
  go in a `WktFlowRow`; a system List's section heading is `WktListHeader`.
  Every screen, the widget and the Live Activity are converted (2026-10-01),
  and the old all-caps `wktTechnical` / Rounded Black `wktDisplay` fonts are
  deleted. The widget target shares only `DesignSystem.swift`: it uses the
  type scale and colours but not `PoCSquat/Design/` or `WktSymbol`, so it
  keeps its own short `WS` symbol list. The Watch target (`WockettWatch`)
  shares `DesignSystem.swift` (dark values only; watchOS has no trait
  collections) and `Design/WockettMark.swift`, and keeps its own `WS` list. The share card
  (`ActivitySummaryCard`) keeps fixed point sizes on purpose: it is drawn into
  a fixed-size image. New screens build from these pieces from the start.
- **Year in review** (Health → Insights → Year in review, `RecapView.swift`)
  draws a calendar year or month as a card and shares it as an image. The
  numbers are `RecapSummary` (pure, takes `now` and a `Calendar`): Insights'
  inclusion rule (`InsightsSummary.counted`) minus pet-credit entries, so
  rides are in the distance and the card says "activities", never "walked";
  pet lines are `InsightsSummary.pets`. In January it opens on last year when
  that has activities. `RecapCard` keeps fixed point sizes and the dark
  palette like `ActivitySummaryCard`, and Share renders that same view at
  1080 × 1440 px with the image alone: no caption, no link, no upload.
- **Races** (step races between friends, joined by link only) live in
  `PoCSquat/Services/Community/Races/`. R1 (2026-12-10) is the core, no
  screen: `RaceRules.swift` (presets, limits, `RaceDraft.problems(now:)`,
  `RaceJoinWindow`), `RaceRecords.swift` (`Race`, `RaceEntry`: defensive
  reading; an entry above 100,000 steps a day since the start is dropped),
  `RaceSteps.swift` (`RaceStepTally`, the crossing moment, `RaceStepSource`
  and `HealthKitRaceStepSource`, the only Health read Races makes: 5-minute
  cumulative-sum buckets from the race start, hand-entered samples left
  out), `RaceStandings.swift` (places, ties, provisional and final result,
  "nobody joined") and `RaceService.swift` (`RaceServicing`, on a
  `RaceRecordStore`; `InMemoryRaceRecordStore` is the fake and what
  `RaceService.shared` uses under tests). Everything takes `now`. There is
  no query that lists races: one is opened only by its record name.
  Every reader takes the racers through `RaceRoster.racers` (one entry per
  account, the first 8 by creation time). Hidden racers (`isHidden`) and
  racers who left a started race (`leftAt`) stay in the standings, so every
  viewer sees the same result; a joined race lost to a reinstall comes back
  through `restoreJoins()` or by adoption on the next update.
  R2 (2026-12-10) adds the screens, in `PoCSquat/Views/Community/Races/`
  (`RacesListView` with `RacesHubCard`, `RaceCreateView`, `RaceTrackView`
  with the join screen, `RaceCourseView`) on three view models in
  `RaceModels.swift` (`RacesListModel`, `RaceTrackModel`, `RaceCreateModel`):
  the one layer between the service's rows and the views is
  `RaceRacerRow` (`RaceWording.swift`, which also holds every sentence the
  screens say). Everything a screen needs comes in a `RaceEnvironment`
  (`RaceSync.swift`; `.live` in the app). **There is one sync path:**
  `RaceSync.refresh(_:env:)` is the screens' wrapper (one in-flight refresh
  per race, `fresh`, the 20 s bound, results as `RaceRefreshSnapshot`)
  around `env.coordinator.syncRace(named:)`; never add a second
  upload or fetch path. No ping for what the person is looking at: the
  track screen calls `beginLooking`/`endLooking` on appear/disappear
  (counted), and while the app is active (`sceneIsActive`, set by the app
  root's scene phase) every sync of that race, whoever started it, stores
  the standings without pinging. Never a per-call flag: refreshes join. A
  sync checks its token after every await (`isCurrent`), so a cancelled or
  replaced one never uploads, stores or pings. The Debug
  seed and tests give the environment its own coordinator on a
  notification center that delivers nothing (or records). Links are `RaceLink`
  (`/r/?id=`, same rule as `ChallengeLink`) through `RaceLinkInbox`, handled
  in `.task` as well as `onChange` like challenge links, into
  `CommunityDestination.race`. Private labels are `RaceLabelStore`
  (UserDefaults `wkt_raceLabels_v1`, account → label, never uploaded).
  **Debug seed:** `-WKTRaceDemo` (in-memory races, no iCloud or Health;
  `RaceDemo.swift`), `-WKTRaceDemoJoin` (opens the unjoined one as a link),
  `-WKTRaceDemoOpen demo-running|demo-upcoming|demo-finished|demo-join`.
  Relaunch with `simctl launch --terminate-running-process`: a plain
  `launch` after `terminate` can foreground a copy iOS already relaunched
  in the background, without the arguments.
  R3 (2026-12-10) adds background sync and pings: `RaceSyncCoordinator`
  is the one code path (HealthKit step observer wake, the hourly refresh
  task, and the screens' foreground refresh via `syncRace(named:)` /
  `syncAll(trigger: .foreground)`). Per background wake: at most
  `maxRacesPerWake` (3) races, running first, then ended-not-final, then
  upcoming within a day (a cancelled race is noticed); inside its own time
  limit (`RaceTimeLimit`), after the wake's existing work; nothing at all
  with no joined live race; HealthKit wakes under 15 minutes apart are
  skipped. `RaceSyncMemory` keeps the last standings per race
  (`RaceSnapshot`) and a done list, which is what makes "result final"
  ping once. Pings are decided by the pure `RacePingDecision.decide`
  (passed at most once per 3 h, first finisher only, nothing on the first
  sync or while muted/off) and worded by `RacePingCopy` (never "just
  now"). `RaceNotificationSettings`: the "Race updates" switch
  (`notif_raceUpdates`, default on) and per-race mutes; muted or off, sync
  still runs. Joining never prompts for notification permission (quiet
  delivery from first launch; the full prompt stays with Settings). A tap
  on a race ping leaves `NotificationService.pendingRaceRecordName`
  (persisted, `NotificationAction.openRace`), which the app root hands to
  `RaceLinkInbox.takePendingRace(from:)` on that action and from `.task`.
  Create/join call `didJoin`, leave/cancel `didLeave`, the track menu's
  per-race mute `setMuted`, data deletion `forgetAll()`; `labelFor` reads
  `RaceLabelStore`.
  R4 (2026-12-10) adds the finish. `RaceResult.swift` (`RaceResult.make`,
  built from the core's standings and `RaceRacerRow`s; podium steps, the
  full order, `offersShareCard` once the viewer's place is settled,
  `RaceResultWording`), `RaceRematch.swift` (`RaceRematch.draft`: the
  preset read back from target and length, start tomorrow 8:00;
  `RaceFinishMemory`: UserDefaults `wkt_raceCelebrated_v1` and
  `wkt_raceRematches_v1`, on the labels' defaults; `RaceCelebration.isDue`)
  and, in the views folder, `RaceResultView.swift` (the result screen,
  `RaceRematchModel` on top of `RaceCreateModel`, `RaceResultLink` on the
  track, the `raceFinishMoment` modifier, `RaceMedalMark`,
  `RaceFinishedPlaceMark` on the Races screen), `RaceCelebrationView.swift`
  and `RaceShareCard.swift` (`RaceShareCardContent`, the card drawn only from
  it; rendered like `RecapCard`, 1080 × 1440, image alone). A race "went
  final" when `RaceStandings.isFinal` turns true (`RaceResult.isFinal`).
  Seed races `demo-won`, `demo-provisional`, `demo-nofinish`, `demo-alone`
  (`RaceDemoFinish.swift`). Identifiers: `race.result` (the track's link),
  `race.result.root`, `.title`, `.status`, `.podium`, `.row`, `.card`,
  `.share`, `.rematch`, `.rematchOpen`, `race.celebration` (with `.result`
  and `.close`) and `races.place`.
  R5 (2026-12-10) adds rewards, all counted from **`RaceHistoryStore`**
  (`RaceHistory.swift`; UserDefaults `wkt_raceHistory_v1`, on the sync
  coordinator's defaults, `.standard` in the app, never uploaded; every race
  screen reads it through `RaceEnvironment.history`, which is
  `coordinator.history`, never a store of its own, and the badges, outside a
  race environment, read the standard store as the shared coordinator
  does, via `RaceHistoryStore.forBadges`): one `RaceHistoryEntry` per race, written once
  by `observe` when `RaceStandings.isFinal` turns true (never provisional,
  never "nobody joined"), and kept when the race record is gone. The one
  caller is `RaceSyncCoordinator.record` (every sync, the screens' through
  `syncRace`, quiet ones too), for a sync that is still current. "Trailed by a
  fifth of the target" is noted (`wkt_raceTrailed_v1`) only at a running
  sync that read my own steps. `RaceBadges.swift`: `WalkBadgeType.race(
  RaceBadgeRule)`, the `raceBadges` group (ids `firstrace`, `firstwin`,
  `hattrick`, `tenwins`, `podium5`, `photofinish`, `comeback`,
  `fullhouse`) appended to `walkBadges`; Badge Hunter does not count them
  (`isRaceBadge`). `RaceRivals.swift`: `RaceHeadToHead` (who placed higher,
  ties for neither), `RaceRivals` (keyed by account; hidden then or now is
  "Hidden racer", no label) and `RaceWinStreak` (by end date; a loss or a
  tie for 1st breaks it). Views: `RaceRivalsView.swift`
  (`RaceRewardsSection` on the Races screen, `RaceRecordLine` under a racer
  on the standings and the result). The You card keeps its four stats;
  races won are on the Races screen only. Delete my community data calls
  `RacePhoneData.clear` (history and trailed list only) and the
  coordinator's `forgetAll()` (pings, standings, mutes); never clear
  `RaceSyncMemory` directly, or scheduled pings can't be found to cancel.
  A left race is never recorded; a podium counts only with 4+ racers
  (`RaceHistory.podiumMinRacers`); history capped at the newest 500, and an
  unreadable stored history is never overwritten. Seed:
  `RaceDemoRewards.swift` (seven past races; the badges read the seed's
  defaults under `-WKTRaceDemo` via `RaceHistoryStore.forBadges`).
  Identifiers: `races.record`, `races.streak`, `races.rivals`,
  `races.rival`, `race.record`.
  **The hub pushes the Races screen through `RacesListDestination`**
  (Equatable). A plain `RacesListView` there made a race link loop: the
  Races screen pushes the race during its own push, the stack re-runs the
  destination closure on every update while a push animates, and a new
  `RacesListView` (model made in `init`) always differs, so its body ran
  again without end and the screen stopped taking taps.
  R6 (2026-12-10) adds pokes (`RacePokes.swift`, views in
  `RacePokeViews.swift`): three presets (`RacePokeKind`, the record holds
  only the code), `RacePoke` records (queryable on `raceRecordName`,
  `toEntryRecordName` and `___createdBy`; the receive read filters by my
  entry, the sender's cloud count and the leave cleanup by creator and race
  (`myPokes`), each newest 200). No Poke offered or sent once the standings
  leave `.running` (everyone finished ends a race before its end date), and
  no strip or marks on a final race. The receiver trusts nothing:
  `RacePokeRules.accepted` drops unknown kinds, senders with no entry in the
  race (matched by account) or hidden or left, self-pokes, pokes not to my
  entry, pokes outside the race window, and past 3 per sender per receiver
  per race day (24 h blocks from the start, by the server's date, so both
  sides count the same days). The sender counts on the phone and in the
  cloud. `RacePokeService` hangs off the coordinator (`pokes`; nil means no
  pokes): `receive` runs after `record` in `syncNow`, so foreground and
  background are one path; never for a final race, before the start, or
  when not racing. `didJoin` and an upcoming sync, before the start only,
  create the race's poke state already checked, so the first read after the
  start pings; a joined race with no state (reinstall, data deletion, or a
  reinstall rejoining a running race through the link: "already joined"
  calls `didJoin` too) gets a quiet first read. New = not in the handled names (bounded by the read) and made after
  the last handled date minus 5 min (late index). Then one collapsed
  `.race(.poke, name)` ping per sync, none while looked at, muted (pokes or
  race) or with "Race updates" off. Phone state per race (last handled,
  recent, sent) in `wkt_racePokes_v1`, poke mutes in
  `wkt_racePokesMuted_v1`; the coordinator's `finish` forgets both. `didLeave` deletes my sent pokes (remembered +
  queried); Delete my community data has a `racePokes` kind and calls
  `pokes?.forgetAll()`. The staff dashboard doesn't list pokes yet.
  R7 (feat/races-watch) puts the race that matters on the watch:
  `RaceSyncCoordinator.onRaceView` (set at launch) hands every race view,
  and every race it lets go through `finish` (nil), with whether my steps
  were read, to `RaceWatchFeed`, which keeps one `WatchRaceSummary` per
  joined race in standard defaults; `forgetAll` (data deletion) calls
  `onForgetAll` instead, which empties the feed. With Health unreadable
  (locked) a stored summary is kept with its real `computedAt` (an ended
  race still goes), and a sync that changed nothing keeps the stored
  summary until it is 30 minutes old (`unchangedRefreshAge`);
  `RaceWatchPick.choose` takes the running race with the nearest deadline,
  else the upcoming one starting soonest, judged by the dates at `now`.
  The summary rides `WatchGlanceSnapshot.race` (optional; the snapshot's
  decoder drops a race it cannot read rather than the whole glance) through
  the unchanged send policy. `WatchRaceDisplay` (WatchGlance.swift, pure)
  decides what the Race complication (`WockettWatchWidgets/
  RaceComplication.swift`, its own `RaceProvider` so the Steps and Pets
  timelines are untouched) and the Watch app's Race row
  (`WockettWatch/WatchRaceRow.swift`, below Start; the complication's
  `wockettwatch://race` link scrolls to it) show: stale after 3 h, "=2nd"
  on a tie, "As of" wording, never live steps. Seed on simulators with
  `notifyutil -p wkt.phone.glance.race` (also `racetie`, `racestale`,
  `racesoon`, `norace`); `notifyutil -p wkt.watch.race` on the watch
  scrolls to the Race row as the complication's tap does.
- **The website's help page is generated.** Edit `Help/HelpGuide.json` (copy, ids,
  screenshots, What's new), run `python3 scripts/help_page.py`, and commit both;
  never hand-edit `docs/help.html`. `--check` fails if they disagree, and runs in
  the `Staff dashboard tests` job (`guards.yml`). Never rename an id: links point at them.
- **The changelog entry ships with the change**, in the same commit, explaining
  *why* — not just what. Since 2026-09-27 it goes in its own file in
  `changelog.d/`, not in `CHANGELOG.md`. `changelog.d/README.md` has the format.
  The release PR gathers the files into `CHANGELOG.md`. Two open PRs that both
  edited `[Unreleased]` conflicted every time, and a conflicted PR cannot
  auto-merge.
- **Accessibility identifiers** on marker views need
  `.accessibilityElement(children: .contain)` or they never reach the
  accessibility tree. UI tests depend on: `home.statCard`, `home.tile.walk`
  (selects only), `home.start` (starts the selected activity), `session.root`, `session.minimize`, `session.finish` (hold 1 s, then
  `session.confirmFinish`), `summary.root`,
  `summary.done`, `accessory.miniTile`, `health.root`, `community.root`,
  `settings.root`, `routes.findRoutes`, `routes.resultsPanel`,
  `routes.routeCard`, `routes.startWalk`, `routes.startFarAnyway` (Start
  anyway, in the question a route that starts over 1 km away asks),
  `routes.weatherTile`,
  `terms.sheet`, `terms.agree`, `terms.cancel`, `challenge.create.name`,
  `challenge.create.submit`, `challenge.create.error`, `home.tile.indoor`,
  `indoor.finish`, `home.recent` (Home's Recent activity; absent with no
  saved activity), `home.recent.row` (opens that activity's summary, newest
  first), `home.recent.all` (opens Activity History),
  `history.row` (opens the activity's summary),
  `community.wockettsHelp` (the You card's line saying what Wocketts count),
  `history.more` (a row's More menu: Edit details, Repeat, Share),
  `history.repeat.start` (the Repeat review's Start; absent when the
  activity can't be repeated), `history.repeat.reason` (why it can't),
  `history.filter` (the Filters menu), `history.header` (the totals; its
  label reads them), `history.noMatch` (a search or filter matching nothing),
  `settings.notifications.status` (the line under Settings' notification
  status saying what will arrive; absent when fully enabled),
  `routes.chooseStart` (opens the starting-place search; Routes and Trails,
  with location off and no place chosen), `routes.startingFrom` (the "Starting
  from <place>" line; its label names the place), `routes.changeStart`,
  `routes.useMyLocation` (only when location is usable) and
  `routes.trailNoLocation` (a trail's no-location directions text), and for
  Races `races.card`, `races.all`, `races.root`, `races.start`,
  `races.row`, `races.notice`, `race.root`, `race.course` (its value reads
  the standings), `race.headline`, `race.row`, `race.share`, `race.leave`,
  `race.delete`, `race.mute`, `race.muted`, `race.poke` (a row menu's
  Poke), `race.poke.picker`, `race.poke.option`, `race.pokes` (the strip),
  `race.pokes.mute`, `race.pokes.muted`, `race.join`, `race.create.root`, `race.create.title`,
  `race.create.submit` and `race.create.error`. Launch with
  `-WKTUITest -WKTLocationOff -WKTChosenStart` to start with "Test Place" chosen.
- **Tab bar buttons are addressed by visible title**, not identifier — iOS 26
  discards `.accessibilityIdentifier` on `Tab`.
- **Notifications go through `NotificationService`.** It owns permission,
  categories, and every schedule/cancel, each behind a stable identifier in
  `NotificationKind` (kinds: weekly summary, streak, pet, hydration,
  auto-pause, route events, checkpoints, water breaks, walk reminders,
  untracked walk, contribution featured, and `race(RaceNotice, recordName)`:
  start, passed, finisher, you-finished, ending-soon, final, poke).
  Don't call `UNUserNotificationCenter` directly outside it;
  the one exception is the delegate assignment at launch. Quiet (`.provisional`)
  delivery is requested once at first launch. The real prompt belongs to moments
  the user asks for something — a Settings toggle, water breaks, a route
  reminder. Any guard on delivery must accept `.provisional`, or quiet delivery
  is a no-op; that was the dead-end fixed on 2026-09-09.
- **Walk reminders are notifications** (`WalkReminder`, owned by
  `NotificationService`), not calendar events — since 2026-09-09.
  `WalkSchedulerService` exists only to delete the `EKEvent`s that 1.7–1.10
  created; it must never add one.
- **The app cannot detect activity while suspended.** `ActivityDetectionService`
  streams Core Motion only while Wockett has CPU time, and iOS suspends it
  seconds after it leaves the foreground; the only background lifetime it has is
  during a session, via `allowsBackgroundLocationUpdates`. Anything "detect and
  notify" therefore runs in the background-refresh task after the fact
  (`UntrackedWalkDetector`), on iOS's schedule — a few times a day, not on
  demand. Real-time would need continuous background location outside a session:
  "Always" permission, battery, the location indicator. Considered and rejected
  2026-09-09. Write the copy for the delay.
- **A notification tap that launches the app runs the delegate before the app
  root exists**, so `onChange` never sees what it set. Anything a tap leaves
  pending must be consumed in `.task` at launch as well, and anything the user
  would lose by the race (a walk they asked to save) persisted, not held in
  memory. Cost: "Start Walk" silently did nothing on a cold launch until
  2026-09-09.
- **A walk ends through `ActiveWalkStore.end(.save / .discard)`**, whoever
  ends it. It saves with pet credit (kept on the session, not the walk
  screen), finishes or discards the Health workout, stops tracking, deletes
  the checkpoint, cancels water breaks and ends the Live Activity. Until
  2026-09-28 seven places re-implemented that and each left something out;
  free walks never reached Health. The walk screen passes
  `releaseSession: false` and releases the session when its summary goes.
- **A walk with no route is an established shape**, not a special case:
  `waypoints: []` ships as Indoor Walks (`StationaryWalkView`) and manually
  added Past Walks (`WalkHistoryView`), and now saved untracked walks. Give it a
  `routeName` that explains itself — a detail screen with no map should not look
  broken.

## Process

@~/.claude/toolkit/PROCESS.md

The process is shared by every app and lives in the toolkit
(`FreeScoopDev/app-toolkit`, checked out at `~/.claude/toolkit`): every
change, auto-merge, `changelog.d/`, the release PR and Joe's five release
steps, git rules. **If you cannot see its "Every change: no Joe step"
section, the import did not load: read `~/.claude/toolkit/PROCESS.md` now,
before any git work.** Change the process there, not here.

Wockett's specifics:

- **Required checks** on `main` (`.claude/app.json` → `requiredChecks`):
  `Unit tests (iOS)` (GitHub Actions, since 2026-09-28),
  `Language-consistency guard`, `SwiftLint` (required since 2026-09-09, once
  its error-severity backlog reached zero), `Critic verdict` (since
  2026-10-09; fails a major PR with no critic verdict or a BLOCK one), and
  `Staff dashboard tests` (since 2026-10-15; it guards the moderator
  dashboard, which acts on live CloudKit data). `~/.claude/toolkit/bin/repo-check.sh .`
  confirms GitHub still matches. `UI smoke tests (iOS)` runs on every PR but
  is advisory until the runner has proven it can run the UI target
  (`docs/ci.md` has the numbers and the rule for promoting it).
- **The picture** is the "Wockett Ship Path" artifact
  (https://claude.ai/artifact/7XiSmyWHE78VkVhrajyzR7). The process was
  simplified on 2026-09-23, after 1.12 took a changelog cut, two stacked PRs
  (#53, #54, which got no CI until retargeted), a flaky-test PR, a missed CI
  event, a manual archive that missed a merged fix, and a build-number PR.
- **Release**: What's New is checked against the live version at
  `https://itunes.apple.com/lookup?id=6794364736`. Release Flow reports to
  Slack `#wockett_release_updates`. Tags are lightweight, like `v1.9` to
  `v1.11`. There is no post-release `Versions.xcconfig` PR.
  If the release adds or changes a SwiftData model property, the release
  PR runs `cloudkit-schema-check.sh` against a fresh Production export, and
  any missing field goes on the Ship Card as a Console step before Start
  Build.
- **An emergency manual archive** builds whatever is on disk in
  `~/Desktop/Apps/PoCSquat`, which is how build 84 went out without #53.
- **CI** is GitHub Actions since 2026-09-28: `tests.yml` runs `WockettTests`
  and `WockettUITests` as two parallel jobs on GitHub's `xcode-27` image (Xcode 27.2
  since 2026-11-25; Xcode Cloud's Release Flow is on `Latest Release` since 2026-12-15, so move this pin when Apple releases a newer Xcode, see `docs/ci.md`) through the toolkit's `bin/test.sh`, free because the
  repository is public; docs-only changes skip both. The runner is slow: a
  full-scheme run took 32 minutes against Xcode Cloud's 7, and the UI target
  was flaky on it, which is why only the unit job is required. Xcode Cloud
  runs the full scheme once a day on `main` (when `CI Tests` is enabled; found disabled on 2026-12-15) and Release Flow archives, which
  keeps its 25 included hours a month. The macOS jobs had been removed on
  2026-09-04 because they billed at 10x on a private repo.

## Verifying claims

Every mistake worth writing down here so far has the same shape: a cheap check
was available and reasoning was used instead. Before stating a finding, ask what
would make it false and whether that can be checked in under two minutes. It
usually can.

**State how a claim is known.** These are not equivalent, and the weakest one is
where the errors live:

| Level | Worth |
| --- | --- |
| Read the source | A hypothesis. Say so. |
| Inspected the built artifact | Real, for anything about what ships |
| Ran it | Real, for behaviour |
| Broke it on purpose and watched it fail | The only proof a guard guards anything |

Real examples of the first level going wrong, all on 2026-09-06/07: a "crash" in
`ActiveSessionView` that a `guard` 35 lines below the force-unwraps already
prevented; a "declared camera permission" that `GENERATE_INFOPLIST_FILE = NO`
made inert and that does not appear in the built `Info.plist` at all.

**Before reporting, try to disprove the strongest finding.** Not as an attitude —
as a step. A coherent story starts attracting corroboration: a redundant `if let`
got read as "someone already fixed one of three doors" when it was simply
redundant.

**An assertion that cannot fail is worse than none.** This applies to guards and
scripts, not just tests. A check that derives its expectations from the same
thing it is verifying passes vacuously — `scripts/lint.sh` takes its expected
exclusion list from `.claude/app.json`, a separate file from `.swiftlint.yml`, for
exactly this reason, and aborts when the two disagree (verified 2026-09-27 by
removing one entry from `.swiftlint.yml` only).

## Running things

Use the scripts. They exist because the obvious invocations are wrong in
non-obvious ways. Since 2026-09-27 each is a thin wrapper around Joe's shared
toolkit in `~/.claude/toolkit/bin/`, configured by `.claude/app.json`; the same
runner serves his other app without either repo depending on the other. CI does
not call them, so a clone without the toolkit still builds and passes CI.
`scripts/test.sh` also treats a run of 0 tests as a failure.

    scripts/test.sh              # full scheme (unit + UI) — what CI runs
    scripts/test.sh --unit-only  # faster, but NOT what CI runs
    scripts/lint.sh              # SwiftLint with verified exclusions

- **`xcodebuild test | tail` reports the exit code of `tail`.** A failed run
  looks green. Never pipe when the exit code matters; check for the literal
  `** TEST SUCCEEDED **`.
- **The `PoCSquat` scheme runs `WockettTests` *and* `WockettUITests`.** CI
  runs each target as its own job through the same `bin/test.sh`, and only
  the unit job blocks a merge, so a UI regression can reach `main` if nobody
  reads the advisory job. Run `scripts/test.sh` (the full scheme) locally
  before pushing anything that touches the UI; `--unit-only` will not catch
  what the smoke tests catch.
- **SwiftLint resolves `excluded:` relative to the config file's own directory.**
  `swiftlint --config /tmp/x.yml` silently lints the excluded test targets and
  inflates every count, with output that looks completely normal.
- **CI's SwiftLint version is pinned in `guards.yml`; keep it equal to the
  local one.** On 2026-09-09 macOS reported 0 error-severity violations and CI
  reported 1 (`HomeWeatherView.swift:91`, a `URL(string:)!`). This file called
  that a platform difference "at the same version", but CI was running 0.57.0
  (pinned since #10) against 0.65.1 locally. Tested 2026-09-26: 0.65.1 exempts
  `URL(string: "literal")!` (a plain string literal) on macOS and on the Linux
  CI image alike, and flags every other force-unwrap, including an interpolated
  or variable URL; 0.57.0 flagged the literal too. CI now pins 0.65.1, so the
  two runs agree. CI is the arbiter. To find the line, read the check-run
  **annotations** — `gh api repos/FreeScoopDev/Wockett/check-runs/<id>/annotations`
  — because the job log, and the raw log via the API, both strip `file=`/`line=`
  from the reporter's output. Never fix a CI-only lint failure with a
  `swiftlint:disable` comment: two runs that disagree are exactly what may
  treat those differently. Remove the unwrap.
- **`swiftlint --fix` has broken this build twice** — `redundant_discardable_let`
  inside a `@ViewBuilder`, and `empty_count` against `XCUIElementQuery`. Both
  rules are disabled now. Any autofix run must be followed by `scripts/test.sh`.
- **An Xcode Cloud run that fails in seconds is the environment pin, not
  the code.** The `Wockett | CI Tests` status goes queued → failed before the
  `… | Test - iOS` child check-run exists on GitHub; nothing compiled. Apple
  had retired the pinned macOS (2026-09-15: 26.6.2 gone, re-pinned to 26.5.1
  on both workflows; since 2026-12-15 Release Flow is on `Latest Release` and
  cannot fail this way, the disabled `CI Tests` still can). Fix it in App Store Connect → Xcode Cloud → Manage
  Workflows → Environment, on *both* workflows, then Rebuild. Details in
  `docs/ci.md`.
- **In multi-step shell, `set -euo pipefail`.** A guard script that fails does not
  stop a `&&` chain on the next line; this shipped a commit without its changelog
  entry, twice.
- **Branch from `origin/main` after a `git fetch`, never from a local `main`.**
  A local `main` goes stale, and a branch cut from it silently omits merged
  work. That once nearly reverted a shipped build setting.
- **`-only-testing:` can match nothing and still pass.** Swift Testing tests
  are not addressed by their function name alone, so
  `-only-testing:WockettTests/TrailGuideTests/someTest` ran 0 tests and printed
  `** TEST SUCCEEDED **` during a break-check on 2026-09-24. Filter to the
  suite (`WockettTests/TrailGuideTests`) instead, and confirm the count in the
  bundle (`xcrun xcresulttool get test-results summary`) before believing a
  green result.
- **Never count tests from the xcodebuild log.** During parallel testing it
  can write session-level output mid-way through a result line and eat the
  verdict; on 2026-09-09 that undercounted a clean run by one, and two
  plausible explanations (stderr, last-line truncation) were each disproved
  by the next run. `scripts/test.sh` counts from the xcresult bundle via
  `xcrun xcresulttool get test-results summary`. The verdict is xcodebuild's
  exit code, its `** TEST SUCCEEDED **` line, and the bundle's result, together.

## Working with Joe

- Give the reasoning alongside the instruction; he's learning the system, not
  just operating it.
- Terminal commands as one complete copy-paste block, with a plain-English note
  on what it does.
- **Claude commits, pushes branches, queues auto-merge and pushes release
  tags; Joe merges only the release PR.** Agreed 2026-09-23, auto-merge added
  2026-09-27. A routine PR merges itself once the required checks pass. A merge
  on `main` reaches users only through Joe's Release Flow build, QA and Submit.
  Claude never pushes to `main`, never force-pushes, never merges past a
  failing or missing check, and never auto-merges the release PR. Joe no
  longer runs git commands for routine work.
- **Never move what is checked out in `~/Desktop/Apps/PoCSquat`.** That folder is
  Joe's; git there is read-only with `--no-optional-locks`, because past
  sessions left `.git/index.lock` files behind. Do all branch work in a
  worktree of its own per branch, at `~/Desktop/Apps/Wockett-claude/<branch>`
  with the slash as a dash (`git worktree add -b fix/x
  ~/Desktop/Apps/Wockett-claude/fix-x origin/main`, shared PROCESS.md step 1),
  so several sessions can work on Wockett at once, and remove it once the PR
  merges. No `switch`, `checkout`,
  `merge`, `pull` or `commit` in Joe's folder. If it needs updating before an
  emergency archive, give Joe the command instead. Cost: on
  2026-09-23 a fast-forward landed 14 s into Joe's 1.12 archive, and build 84
  shipped without #53. It was proved from the archive's dSYM; see
  `Versions.xcconfig`.
- **Keep repos out of iCloud-synced folders.** On 2026-09-26 the Desktop,
  then synced by iCloud's Desktop & Documents, was moved to a local
  `~/Desktop/Apps`. Only the files iCloud had downloaded made the move: the
  repos lost `.git/HEAD`, most refs and 30 tracked files, and git no longer
  recognised them. Wockett was re-cloned from GitHub with nothing lost, because
  every change was pushed. Pushing every branch is what made that true; a repo
  with no remote (SqwatrApp) had no such copy. If a git command here says "not
  a git repository", check for a missing `.git/HEAD` before anything else.
- **Anything Joe has to do is written as numbered steps**: where to click,
  what to type, what he should see, and what to do if he doesn't. "Be careful
  when X" is not a step. If a risk can be removed on Claude's side instead,
  remove it rather than handing Joe a rule to remember.
- Tracking lives in Notion, "Scoops Dev Command Center": **Releases** and
  **Testing/QA** are the two Joe uses. Claude can search a data source, fetch
  a page (including its QA-card relations) and update a page's properties.
  Only filtered `query-data-sources` calls need the Business plan, so find rows
  with search plus fetch instead. The SOP Usage Log is no longer written as of
  2026-09-23; the release PR's Ship Card is the record.
