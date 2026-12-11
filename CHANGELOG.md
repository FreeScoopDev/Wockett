# Changelog

All notable changes to Wockett are documented here.
Format follows [Keep a Changelog](https://keepachangelog.com/en/1.0.0/).

## [Unreleased]

## [1.22] - 2026-12-11

### Added
- Races: a step race between friends, joined only by its link. Community
  gains a Races card and a Races screen listing the races this phone is in
  (Running, Upcoming, Finished); there is no browsing or searching, so a race
  is only ever seen by people who were sent its link. Starting one takes a
  preset (Day dash, Weekend race, Week race, Long haul or Custom), a name, an
  emoji and a start time, then offers the share sheet. The race screen draws
  the course with each racer's emoji between the start line and the finish
  flag, the standings with when each racer last synced, and a headline saying
  your place and gap. Your steps are read from Health and uploaded when the
  screen opens, on pull to refresh and when the app comes to the front; a
  failure keeps the last standings and says so in one line.
- Private labels for racers ("Sam from work"), up to 20 characters, kept on
  this phone only and never uploaded or shared, because racers otherwise
  appear under generated names.
- Leave, cancel (creator, before the start), a delete request after the start
  (as for challenges), and Report for a race or a racer. Delete my data now
  removes race entries and the races you created that haven't started or
  only you are in.
- A race's track screen has "Mute updates for this race" / "Unmute" in its
  menu, and says when the race is muted. The "Race updates" switch in
  Settings still covers every race; this is for one noisy race.
- Races: the finish. The first time a race opens after you cross the line,
  or once an ended race's result can no longer change your place, a short
  celebration plays once (a still picture with Reduce Motion; VoiceOver's
  escape gesture closes it) and leads to the result. It waits for that
  because a provisional "You won!" could turn into 2nd when a late phone
  syncs, and it never plays twice. The result has a podium for 1st to 3rd
  (tied racers share a step) and the full order, your own row marked.
  Finishers were placed by how long they took, so their step on the podium
  shows that time and their row reads "Finished in 2 d 7 h 53 min · 23,100
  steps now"; everyone else was placed by steps and shows steps. Showing
  running totals beside places decided by time made 2nd look ahead of 1st. A
  provisional result says how many racers it is waiting for and updates when
  the phone syncs; "nobody joined" and a race nobody finished (the leader at
  the deadline wins) each say what happened. Racers who left show as left,
  hidden racers as "Hidden racer", and private labels show as everywhere.
- Rematch: one tap makes the same race again (same preset or custom target
  and length, same name), starting tomorrow at 8:00, and opens the share
  sheet with its link. Wockett can't invite people itself, so the screen
  says to send the link; the finished race then shows "Rematch started" with
  a way into the new one on this phone. If that rematch is cancelled or
  deleted, the next time the result opens or refreshes the line goes and
  Rematch is offered again (not when the phone is just offline).
- A share card of your own result: the race's name, your place, your steps,
  the target, how many raced and the days it took, in the Year in review
  card's style. It carries no other racer's name, label, emoji or total, is
  made on the phone and nothing is uploaded. It is offered once your place
  can't change any more (the result is final, or you finished and everyone
  has synced since).
- A race you left (on this or another phone) offers no celebration, share
  card or rematch.
- "Delete my community data" also clears what this iPhone keeps about races:
  private labels, celebrations shown and rematches started.
- The photo library permission text now covers any card you save, not only
  a walk's.
- The Races screen marks finished races with your place, gold, silver or
  bronze for 1st to 3rd.
- Races: reasons to race again. Eight Races badges join Streaks & Badges, in
  their own group, with the same pins, progress rings and celebration as
  the others: Off the Line (finish a race), First Win, Hat Trick (3 wins),
  Champion (10 wins), Podium Regular (top 3 five times, in races
  of 4 or more racers), Photo Finish (win
  by under 500 steps or 10 minutes), Comeback Kid (win after trailing the
  leader by a fifth of the target) and Full House (finish a race of 8).
- Your record against each racer, "You 3, BraveOtter42 1", counted over the
  final races you were both in by who placed higher (a tie counts for
  neither). It shows under the racer on a race's standings and on its
  result, with your private label when you set one; a hidden racer is only
  ever "Hidden racer".
- The Races screen gains "Your racing" (races won, races finished and your
  win streak once it reaches 2, with your best kept) and Rivals: everyone
  you have raced, most races together first, with your record. The You
  card on the Community hub already has its four numbers in a row, so races
  won are shown on the Races screen only.
- Pokes in races: from a racer's row on the track of a running race, send
  one of three presets (👋 "Catch me if you can", 🔥 "You're on fire",
  🐢 "Too slow!"). A little needling between friends with nothing to
  moderate: the record carries only a kind code, never text, emoji or an
  image. At most 3 a race day to one racer, none to yourself, none before
  the start or after the end, and none from a suspended account. The
  sender's phone keeps the count and also checks its own pokes in the
  cloud, so a reinstall doesn't reset it; the receiver counts again by
  the server's date and ignores anything outside the rules (an unknown
  kind, someone not in the race, a poke to someone else, a racer who left
  or is hidden or blocked). Pokes arrive on the race's usual sync, in
  front or in the background, as one local notification per sync ("3
  pokes from 2 racers"), never a remote push, so they can be an hour or
  more late and the words say so. They show on the track as a small mark
  on the sender's marker and a short "Pokes" list. No ping while you're
  looking at the race, with pokes muted for the race, the race muted, or
  "Race updates" off. Leaving a race deletes the pokes you sent in it,
  Delete my community data deletes all of them, and pokes are never read
  for a race whose result is final.
- A web page for race links (`wockett.app/r/?id=…`), built like the challenge
  page. Every race invite is a link, often to someone without the app, so the
  page has to explain the race and offer the App Store: it shows the race's
  emoji, title, step target, when it starts (or that it is under way or over),
  how many racers are in and whether joining is still open. It never shows a
  racer's name or step total. A record outside the app's bounds, a suspended
  author or a failed fetch leaves a generic "Wockett race" page, which is
  also what everyone sees until the Race record types are deployed to
  Production. The association file gains `/r/` so the link opens the app
  where it is installed (the app side comes with the race screens).
- The staff dashboard handles reports on races and on racers' entries, and a
  race creator's request to delete a race others have joined. Without it,
  race reports would pile up unseen and the app's promise that "the Wockett
  team removes it" would be false. A reported race shows its title, emoji,
  author, target, dates and entries; removing it also deletes its entries,
  one entry can be removed on its own, and an owner's request counts per day
  as a challenge's does. "Also remove their items" on Suspend now includes
  their races. Until the races release deploys `Race` and `RaceEntry` to the
  Production schema, the dashboard treats them as absent and everything else
  works as before.

### Changed
- The Terms sheet shown before a first community action is shown once more
  to everyone who agreed before 1.22, at their next community action, and
  has a new line about races: everyone with a race's link sees your
  community name and your steps from Apple Health, kept up to date until
  the race ends or you leave (`CommunityTerms.version` is now 2026-12-11).
  Sending a poke now brings up that sheet too when the Terms are not agreed
  to; it showed only an error line with no way to agree.
- The Health permission text now says steps are also read to count them in
  a race you join, where the other racers see them.
- Tapping a race ping opens that race, also when the tap launches the app,
  so a ping always leads somewhere.
- Creating or joining a race schedules its start and "ending soon" pings at
  once instead of at the next background sync; leaving or cancelling removes
  them, and "Delete my community data" forgets every race's pings, stored
  standings and mutes too.
- Race pings name a racer by the private label you gave them (never for a
  hidden racer), so "Mum has passed you" instead of a generated name.
- Delete my community data also clears your race history and race
  standings on this iPhone (cancelling any race pings still scheduled), and
  says so before it starts.
- The privacy policy covers what version 1.22 adds: races you join show your
  community name, emoji and step total to everyone with the race's link, and
  Save Image covers a race result card. The policy has to say what the app
  publishes before the version that publishes it ships. (Added at the release
  cut: #359 changed the policy without a `changelog.d/` entry.)
- The privacy policy and the Terms of Service then say it in full (#361): an
  Apple Health step total kept up to date after you join, what a race, a
  race entry and a poke hold, the race link page, what leaving and Delete my
  community data do, the race summary sent to the watch, race notifications
  and the race data kept on the phone. The Terms count races, race entries
  and pokes as Community Content. Both pages are dated December 11, 2026.

### Fixed
- A race you left after its deadline no longer comes back. Leaving a
  finished race does not mark your entry as left (the result stays for
  everyone), so the once-per-launch restore of your races found it again and
  the next sync uploaded to it. The phone now remembers the races it let go
  (`wkt_raceLetGo_v1`, cleared by Delete my community data once your race
  entries are confirmed gone).
- Leaving a finished race before its result is in your race record (the
  result can stay provisional for up to a day) now says so first: "The
  result isn't final yet, so this race won't count in your race record or
  badges." It silently never counted.
- A podium step shows a finisher's whole time, minutes included, so two
  finishers in the same hour past the first day no longer read the same.
- Opening a race from a link no longer leaves the Races screen redrawing
  without end and ignoring taps. The Races screen pushed the race while its
  own push was still animating; the navigation stack rebuilt the Races
  screen on every update during that animation, each rebuild changed it
  again, and the push never finished. The hub now pushes it through an
  Equatable wrapper, so a rebuild with the same link changes nothing. The
  race history is also covered by a test that the screens' refreshes and a
  background sync, all through the one coordinator, write a final race once,
  not at every refresh.

### Internal
- Groundwork for Races, step races between friends who join by link: the
  rules (presets, limits, the join window), the `Race` and `RaceEntry`
  public records with every number bounded, a racer's Apple Health step
  total and the moment it crossed the target (hand-entered steps left out),
  standings with provisional and final results, and the service that
  creates, joins, updates and leaves a race. Built first and on its own so
  the screens, background sync and rewards that follow share one tested set
  of rules. Nothing in this change is visible in the app yet.
- `RaceLink` builds and reads `https://wockett.app/r/?id=…` by the same rule
  as `ChallengeLink`, with hostile-input tests. A Debug launch argument
  (`-WKTRaceDemo`, `-WKTRaceDemoJoin`, `-WKTRaceDemoOpen <name>`) seeds races
  in memory for screenshots without iCloud or Health.
- Races keep moving while Wockett is closed: on the hourly Health step wake
  and the hourly background refresh, the phone uploads the racer's steps
  and the moment they crossed the target, reads the other racers, and
  remembers the standings it saw. Local notifications (never remote push)
  say when a race starts, when someone passes you (at most once every 3
  hours per race, several passers in one), when the first racer finishes,
  when you finish, 3 hours before the deadline (1 hour for a one-day race)
  and when the result is final. They arrive when the phone next wakes, so
  the words never claim they are live. A "Race updates" switch in Settings
  turns them all off and each race can be muted; sync carries on either
  way. Each wake does at most 3 races inside its own time limit, after the
  work that was already there, so steps, the widget and the other nudges
  are never held up. The screens that show races arrive separately.
  When Health can't be read (the phone is locked, which is when most
  wakes come), the phone skips its own upload but still reads the field:
  "someone finished" and "result final" still arrive, while a pass waits
  for the next wake that can read your steps (your last upload is usually
  behind your real total, so it would claim passes that never happened). A
  hidden racer is never named in a ping, not even by a private label, and
  a racer who has left never "passes" you. A wake that runs out of time
  stops before uploading or pinging, so nothing arrives late from it.
- One sync path for races: the screens' refresh (`RaceSync.refresh`) now
  calls `RaceSyncCoordinator.syncRace`, so a foreground refresh uploads,
  stores the standings and decides pings by the same rules as a background
  wake, and the next wake doesn't ping again for what the screen already
  showed. While a race's track screen is up (and the app in front), every
  sync of that race is quiet, whoever started it (the list, coming to the
  front, a Health wake): it stores the standings and marks finishes but
  raises no ping for a change the person is looking at. A per-call flag
  could not do that, because the track's refresh joins one the list already
  started. A cancelled coordinator sync no longer holds its race, so a hung
  Health read can't block later refreshes, and it no longer uploads, stores
  or pings when it comes back late (a newer save could have been overwritten
  by an older one, or a stale pass pinged); a screen meeting a background
  sync of the same race waits for it (or its cancellation) and then syncs
  again.
- `RaceResult` builds the result from the core's standings (it ranks
  nothing itself); `RaceRematch` reads a race's preset back from its target
  and length; `RaceFinishMemory` keeps, on this phone only, which races have
  celebrated and which rematch came from which race. The Debug seed gains a
  won race, a provisional one, one nobody finished and one nobody joined.
- Gold, silver and bronze are one design-system colour (`Color.podium`),
  used by challenges' leaderboards and races alike; race times share one
  day/hour/minute split (`RaceWording.split`).
- Rewards are counted from a race history kept on this phone only
  (`RaceHistoryStore`, written once per race when its result goes final,
  from both the screens' refresh and the background sync), because the
  public race records can be deleted later. Nothing new is uploaded: no
  record type, no field, no public record of wins. A provisional result
  never counts. Badge Hunter keeps counting only the badges it counted
  before, so its rule is unchanged. The Debug seed (`-WKTRaceDemo`) adds
  seven past races so the rewards show on a Simulator.
- Races reach the Apple Watch. After each race sync the phone works out the
  one race that matters most (the running race with the nearest deadline,
  else the next one to start) and adds a small summary of it to the watch
  glance: title, emoji, my steps, the target, my place (and whether it is
  shared), how many racers, and when the phone worked it out. It travels
  with the steps and pets through the same send policy and 15-minute
  complication budget, so it costs no new transfer. A new "Race"
  complication draws Wockett's own ring, steps over the target with my
  place in the middle ("2nd", "=2nd" on a tie), and the rectangular one adds
  the title and the time left; with no race it is a quiet flag that opens
  the app. The numbers are the phone's last sync, not live watch steps, so
  anything older than 3 hours is drawn dimmed with its age, and the Watch
  app's read-only Race row says "As of" the time. The summary is optional
  in the payload: watches and phones from before races read each other's
  payloads as before, and a race a watch cannot read never costs it the
  steps and pets.

## [1.21] - 2026-12-04

### Added
- Settings → Support → Help opens the Wockett help page (wockett.app/help.html)
  in your browser. Until now the app had no way to reach its own help: people had to
  know the website existed. A full in-app guide is planned for a later release;
  the help page is complete and kept current today.
- The website has three new pages. **What's new** (`whats-new.html`) lists
  every version that reached the App Store, newest first, with an anchor per
  version; it is made by `scripts/whats_new.py` from
  `docs/_data/releases.json`, the same way the help page is made, so a
  release drafter can propose an entry and `--check` (in the Staff dashboard
  tests job) catches a page that drifted or a help/support link to an anchor
  that no longer exists. The help page's "New in" markers now link to the
  matching version there. **Support** (`support.html`) asks what the problem
  is about and shows the two or three help answers that usually solve it,
  then an email to support pre-filled with the topic and the details we
  always have to ask for (app version, device, iOS version); without
  JavaScript it is a plain list of every topic. The header's Support link
  goes there instead of straight to email, so people try the answers first.
  **Press kit** (`press.html`) gives writers a fact sheet, descriptions, the
  icon and screenshots to download, and a contact, so a review needs no
  back-and-forth. The footer links What's new and Press on every page.
- Year in review (Health → Insights): a card of your year so far, last
  year, or any month that has activities: the distance, how many activities,
  active days, the longest streak of days in a row, the longest outing, the
  time, and up to three pets with their distance. Share sends it as a
  picture through the system share sheet, so a year of outings can be shown
  to friends in one image. It is built only from the activities already saved
  in Wockett, so nothing new is collected. The picture is made on the phone,
  has no map, place or time of day on it, and nothing is uploaded or
  attached. In January it opens on the year just finished. The totals follow
  Insights' rule, so rides are in the distance and the card says "activities",
  never "walked".

### Changed
- The website, the help page and What's new now use American spelling
  (color, kilometers, meters, favorite, license and so on) and American dates
  (August 26, 2026). Wockett's pages mixed British spelling with an American
  studio and storefront; one spelling across every page reads as one product.
  Ids, anchors, file names and links are unchanged, so nothing that points at
  a help answer breaks.
- The support page says, under every topic's email link: "Support is free, and
  always will be. We're a small team, so a real person reads every message and
  we reply as soon as we can." It promises a real reader without promising a
  reply time a one-person studio could miss.
- The home page and the press kit use Apple's official "Download on the App
  Store" badge (black, US English, unmodified, from Apple's App Store
  marketing tools) as their download button; the header keeps its compact
  Download link. Apple asks for its own artwork rather than a homemade button,
  and people recognize the badge at a glance.
- American spelling in the app's wording: "license" in the Community terms,
  "Prioritize sleep" in Recovery, "Theater" among nearby places and
  "Kilometers" in Activity History, to match the website and help page, which
  moved to American spelling at the same time.
- The privacy policy now matches what version 1.20 actually does, checked
  against the app's code. It no longer mentions "street-level previews", which
  the app never had. It says location is also used for Home's weather and route
  suggestions, and that tracking carries on with the screen locked during a
  walk. It says elevation lookups carry the IP address and the standard app
  line every internet request does. It says badges and streaks are worked out
  again on each device, while the best streak and Wocketts given stay on one
  device. It lists everything that syncs through private iCloud: the full
  walk-history fields, saved routes and bookmarked locations. It lists
  everything published to the community (challenges you create, achievement
  messages, likes and Wocketts, your community name), and says the challenge
  link page shows a challenge's title to anyone with the link. It credits
  OpenStreetMap as the trail data source. Email is now the only contact: the
  policy no longer points privacy questions at the public GitHub repository,
  where anything written is visible to everyone.
- The privacy policy covers what version 1.21 adds. The Apple Watch row now
  says the iPhone also sends the watch the last activity it finished and
  saved, so the watch can show its summary, and that the watch keeps two
  start times in its own settings so a summary appears only once. The Photos
  row names the Year in review card beside the walk card for Save Image.
  Nothing in these additions leaves your own devices, so they change no
  App Store privacy answer (the one answer to check for this version is
  Device ID, under Fixed); the policy has to say what the app does before
  the version ships.

### Fixed
- Apple Watch: finishing from the watch no longer saves the activity and then
  shows the start screen with "iPhone not reachable" and no summary. The
  summary showed only if Finish's own reply arrived; the iPhone now sends the
  last saved activity with its state too, so the watch shows the summary
  either way, once, with one tap on the wrist. An activity finished on the
  iPhone, indoor ones included, now shows its summary on a watch that was
  showing it.
- Apple Watch: "iPhone not reachable" now appears only when the watch's
  connection says the iPhone is out of reach. A command that got an error or
  no answer in time says "No answer from your iPhone. Try again." instead,
  and keeps what the watch was showing.
- Apple Watch: opening the watch app no longer shows an old activity still
  counting. Each state from the iPhone carries when it was sent; one more
  than two minutes old is not shown as running until the iPhone answers.
- Apple Watch: when the iPhone cannot save on Finish, the watch says
  "Couldn't save. Finish on your iPhone." instead of only "Paused". Nothing
  is discarded.
- The app's privacy manifest no longer declares a Device ID. Versions 1.14
  and 1.15 wrote a per-install ID on each challenge entry; since 1.16 every
  entry carries the same placeholder instead, so the app sends no device
  identifier, and the manifest should not say it does. The App Store privacy
  answers need the same change if they still list Device ID.

### Internal
- Website (wockett.app): the help page is now made by `scripts/help_page.py` from one file, `Help/HelpGuide.json`, instead of being written by hand. The hand-written page once sat three versions behind the app; a structured file can be drafted, checked and later bundled by the app for in-app help. `--check` runs in the `Staff dashboard tests` job, so a page that disagrees with the file fails CI. The visible text, every id, link and screenshot are unchanged (compared by script). Readers gain a search field that filters articles, tips and questions as you type (inline script, nothing sent or stored, hidden without JavaScript), a "Still stuck?" email link under every article and answer with its title as the subject, "New in 1.20" on the Apple Watch articles, and FAQ structured data for search engines.
- The help page's screenshots retake themselves: `scripts/help_screenshots.sh`
  runs new opt-in UI tests (`HelpScreenshotTests`, skipped unless
  `WKT_HELP_SHOTS=1`) that drive to each screen from the seeded demo data on
  a simulator of its own, then shrinks, places and size-checks every image
  and rebuilds the page. A filter retakes one screenshot or one section.
  Until now every retake was done by hand, so the images went stale after
  each release. The few screens the demo data cannot reach are listed under
  "Still manual" in `docs/help/SCREENSHOTS.md`.
- Website (wockett.app): the public pages show Safari's Smart App Banner, so a visitor on iPhone or iPad gets a one-tap route to the App Store page. The home page header and footer link to the App Store, as the other pages' footers already did. A mistyped or stale link now lands on a 404 page with the site's header and links to Home, Help and email support, instead of GitHub's default page. `sitemap.xml` and `robots.txt` tell search engines which four pages to index.
- Website (wockett.app): every page now shares the home page's frame: the sticky wordmark header with Help, Support and Download, the same two-line footer, `Page | Wockett` titles, and the home page's type and spacing. Help, the Privacy Policy and the Terms of Service used an older centred look with no way to the rest of the site, and each page's footer was different. Each Help card and FAQ question now has its own `id`, so a link can point straight at one, and a link to a question opens its answer. Help screenshots carry their size so the page doesn't jump as they load and links land in the right place. Help and the legal pages gained canonical and share tags. Rules in `assets/site.css` that no page uses any more are gone. No help or legal wording changed.
- CI's UI smoke tests retry a failing test once, and the unit tests run on one pre-booted simulator instead of parallel clones. On Xcode 27.2 every UI run failed on exactly one of 57 tests, a different one each time, and three of five unit runs on `main` failed because a simulator clone's test runner never connected. No app code had changed since the last green run. The UI job's timeout goes from 75 to 90 minutes and the unit job's from 45 to 60, because runs are slower on 27.2.
- UI smoke tests tap the first match of an alert button. On iOS 27 a permission alert lists each button twice, one nested in the other, so an exact lookup failed with "Multiple matching elements": 46 of 57 UI tests failed on the first Xcode 27 CI run, all at the Motion & Fitness prompt. Tests only; the app is unchanged.
- The watch's connection decisions moved into `WatchRemoteLink`
  (WatchWalkLink.swift, compiled into both apps), so the unit tests cover
  them: double delivery of a finish, stale states at the limit, decoding
  between 1.20 and this build, and the notices. `WatchSessionModel` keeps
  only the WatchConnectivity plumbing. Every wire change is an optional
  field, so a 1.20 watch and this iPhone app (and the reverse) still read
  each other.
- CI runs on Xcode 27.2 (GitHub's `xcode-27` image), and both Xcode Cloud workflows are pinned to Xcode 27.2 with it. From April 2027 Apple accepts only uploads built with the iOS 27 SDK (ITMS-90725). CI and the release build move together so the tests keep checking the toolchain that ships.
- The watch app's privacy manifest now lists the reason for reading the app's own settings store (CA92.1) beside the shared one. Since this version the watch remembers which finished-activity summary it has already shown there, so the manifest has to say so. Found by the release check.

## [1.20] - 2026-11-24

### Added
- Wockett on Apple Watch. The watch shows the walk, run or ride your iPhone
  is recording: the time ticking, the distance in your units, and pace (or
  speed on a ride). Pause, resume and finish it from your wrist, with a tap
  on pause, resume, finish and each mile or kilometre. Finish is a press and
  hold followed by a question, so a brush of the wrist can't end a walk, and
  the watch then shows the distance and time your iPhone saved. You can
  start a walk, run, ride or indoor walk from the watch while Wockett is open
  on your iPhone; with the phone locked the watch asks you to open Wockett
  there first, because iOS only lets an app that uses your location "while
  using" begin tracking when it is in front. Your iPhone still does all the
  tracking, saving and Health work, so nothing about how a walk is recorded
  changes. If the watch loses touch with your iPhone it says so, keeps the
  last numbers it had and greys out the buttons until the link comes back;
  a button pressed while out of reach is never saved up to run later. The
  watch uses your iPhone's words for the session, so a hike says hike, and
  if your iPhone takes a start from the watch but can't begin it (a question
  waiting on its screen, say) the watch tells you instead of quietly giving
  up. A walk you end on your iPhone, from the Lock Screen or the mini tile,
  leaves the watch at once with a tap on the wrist.
- Wockett complications for Apple Watch. Put today's steps on your watch
  face as a ring, a corner gauge, a line of text or a rectangle with your
  goal and percentage; show your pets' steps today (the top pet in the
  small spots, the top two in the rectangle); or add a Start button that
  opens Wockett on the watch ready to pick a walk, run, ride or indoor walk.
  They are in the Smart Stack too. Your iPhone sends the numbers, so the
  watch reads nothing from Health and the complications keep up while the
  Watch app is closed. To save the watch's battery the iPhone wakes it at
  most every 15 minutes for small changes, but at once when you reach your
  goal, change it, or a new day starts. A new day shows 0 steps at the time
  your iPhone starts counting a new day, even if the iPhone has not sent
  anything yet, so the watch never shows yesterday's count as today's. Until
  your iPhone has sent anything, the watch says to open Wockett there rather
  than showing a 0 that isn't real. With no pets yet, the pets complication
  says how to add one. Tapping Start only opens the app: nothing starts
  until you press Start in it.

### Internal
- The project has an Apple Watch app target, `WockettWatch`, embedded in the
  iPhone app (#325). It began as a placeholder screen so the walk remote and
  the complications could each be built on a real watch target in their own
  branch; both are in this release. It shares `DesignSystem.swift` with the
  app and widget (watchOS is always dark, so it gets each colour's dark value
  from the same palette) and takes its version and build number from
  `Versions.xcconfig`, so the watch app can never ship with numbers that
  differ from the iPhone app's.
- The language-consistency guard now scans the Apple Watch app (`WockettWatch/`)
  as well as the phone's views, intents and the widget. The Watch remote drives
  runs and rides too, so a hardcoded "End Walk" there would be the same bug the
  guard already catches everywhere else.

## [1.19] - 2026-11-12

### Added
- Once you have chosen a starting place (with location off or restricted),
  from Routes or from Trails, Trails lists the trails around that place
  instead of saying it has no location. The headings name it ("Trails near
  Pullen Park", "Featured near Pullen Park") and a trail's detail says how far
  it is "from Pullen Park", so that distance doesn't read as if it were from
  where you are.
  Directions to a trail, how much of it there is to walk to reach it, and the
  walk plan still start from your own location only, since a route that
  begins somewhere you aren't can't be walked from here; with location off
  the trail's page keeps saying so.
- The weather on a route search from a chosen starting place says "Near
  <place>" instead of "Where you are", since it was fetched there.
- With location off or restricted, Routes offers **Choose a starting place**:
  search for an address, a park or a station, and Find Routes, Try nearby
  loops, Search a place and Nearby places all plan from there. Until now the
  only thing that worked without a location was tapping out a route by hand,
  and the route builder opened on a view of the whole continent. The panel
  says "Starting from <place>" in full, with Change, and Use my location once
  location is back on. Weather and the map follow the chosen place, and the
  map no longer frames routes together with a blue dot that may be far away.
  Plan on the map now opens the builder around the chosen place, and is a
  text link rather than a button in Routes and Trails: at the largest text
  sizes a third button left no room for the new one's title. The place is
  kept until the app quits, and never stands in for where you are: Community
  "near you" and trail directions still use your own location only. Recording
  a walk with location off is unchanged. Trails follows in a separate change.

### Changed
- Walking health only gives a gait status ("On track", "Watch", "Check in")
  when the metric has data on at least 4 of the last 7 days, on its card, on
  its detail page and as "Gait: …" on the Recovery card. Before, a single day
  of data was enough, and one day says little about how someone walks. With
  fewer days the card shows the average and "3 days of data" instead. People
  whose Watch or iPhone records gait only now and then will see fewer
  verdicts than before. The thresholds and their wording are unchanged.
- The 7-day and 30-day averages say how many days they are based on ("based
  on 5 of the last 7 days"), because an average of one day looked the same as
  an average of seven.
- The change against the week before shows only when both weeks have data on
  at least 3 days, and it is no longer green or orange: a gait number going up
  or down is not by itself good or bad news.
- "Personal best" is now "Highest recorded" or "Lowest recorded" over the last
  30 days, since a gait extreme is not an achievement, and the improvement
  tips on a gait metric's page are collapsed under "Tips" until opened.
- With fewer than 4 days of gait data in the last week, the chart's dots and
  the day-of-week bars are grey, and the dashed "Good" line is hidden. They
  were green, the same green as "On track", under a line labelled "Good", so
  a page that withheld its verdict still looked like a good one.
- The Health tab now starts with your own activity: Insights and Activity
  History under "Your activity", then the week and 30-day trend, then "Sleep
  and recovery", Walking health, the fun facts and the disclaimer. Recovery
  used to come first, so the tab opened on an interpretation (readiness from
  sleep and heart rate, which needs a Watch) before the steps and activities
  it is meant to sit beside; someone without a Watch met a row of dashes
  before anything of theirs. The fun facts now follow the real statistics.
- With no step data for 30 days, the trend now offers a "Check Health access"
  button that opens the Health app, and its hint says to check Wockett's
  access there (it said "in Settings", while the app's own row opens Health).
  iOS shows its Health access sheet only once, so the app cannot ask again:
  the Health app is the one place a person can change it.
- The privacy policy now says trail reports older than about 12 months are deleted by our moderators by hand, so one can stay a little longer. It said "we delete" with no mention of how, but nothing deletes them on its own: a moderator presses "Delete reports older than 12 months" in the staff dashboard. The policy should describe what actually happens.
- The privacy policy said Wockett writes "completed walks and rides" to
  Apple Health. It also writes runs (and, since 1.17, hikes as hiking
  workouts), as its Health permission text already says, so the policy now
  names all four.
- The privacy policy's "What We Access and Why" now lists the add-only Photos
  permission that Save Image on the walk card's share sheet uses (added in
  1.17). It only adds the image you choose to save; the App cannot read the
  photo library.
- A saved route's page now answers "can I do this, and how do I start?" first.
  Start sits in a bar at the foot of the screen with the activity picker, so
  it is always in reach without scrolling; before, it came after a fixed
  320 pt map, the weather and the elevation chart, at y 1030 on an iPhone 17e
  at the default text size and y 1478 at Accessibility 2, both below the
  fold. The map is now 240 pt and scrolls away with the page. Under the
  route's name, one card gives the distance, the time (labelled "About N min
  walking", because the estimate assumes walking whichever activity is
  picked), the steps, the climb and the difficulty, with one line saying
  what decided it ("Hard because of 320 m of climb"). The label never said
  what it was based on. Saying it also shows a weakness the rule already
  had: the demo's half-mile, nearly flat city loop reads "Hard because one
  part is 17 % steep", which is probably elevation noise over a very short
  stretch, not a real slope. The rule is unchanged here; fixing it is a
  separate decision.
- On the Routes results, Start now sits in a bar under the route list once a
  route is picked, so it is always in view. Before, it was the last thing in
  the scrolling list, after every route card and the elevation chart, so a
  person who had picked a route had to scroll to find the button they came
  for: on an iPhone 17e it was at y 1228 at the default text size and y 1828
  at Accessibility 2 with real routes, on an 844 pt screen. The list gives
  the bar its height (with a floor, so it stays usable at the largest text
  sizes), so the panel covers no more of the map than before.
  Open in Apple Maps stays in the list. The saved route's Start bar and this
  one now share one style. A trail's Start, shown when you are at the trail,
  moves into the same kind of bar: it was already on screen, but at
  Accessibility 2 on an iPhone 17e it cleared the tab bar by 4.7 pt under a
  two-line trail name, so a longer name hid it. The Distance | Time choice
  and the line describing the walk stay in the scrolling details.
- An empty Route History now says why and offers a way on. When finished
  walks on the route are left out (excluded from route stats, or flagged as a
  trip in a vehicle), it says how many, where before it looked as if none had
  been walked. It says "activities", not the route's own word, because a
  walking route can be started as a run or a ride. **Start this route** opens the same mode picker and Start as
  the route's own page, in a sheet, so nothing records until Start is tapped
  there; **Back to route** returns to the route. The route page and the sheet
  share one start bar, so the two cannot drift.
- A route's weather opens as its one-line summary on every screen, the saved
  route included. The row already says whether conditions are good; the hours
  are a tap away, so the route itself is what fills the first screen.
- The hourly forecast now says where it is for, which hours it covers and
  when it was updated ("Near the middle of this route" / "Today, 3 PM – 8 PM
  · Updated 2:41 PM"). Six bare hours crossing midnight read as a
  list of numbers, with no day, place or time to judge them by.
- Sharing a route to the Community now opens one review screen, from a saved
  route and from a suggested route alike, with everything that decides what
  goes public above the Share button: who can see it ("Anyone using Wockett
  can see this route"), the name it is posted under, the warning about routes
  that start or end at home, a map of exactly the path that will be
  published, Hide start and finish, and the length that will be shared.
  Before, the warning and the Hide start and finish switch sat under the
  button, so the choice came after the tap, and there was no map of what
  would be published. The map draws the same prepared path the button sends,
  so the preview and the post cannot differ.
- Hide start and finish is now on for everyone who never chose. Most walks
  start and end at home, and a public route that shows where someone lives
  is hard to take back, so the safer choice is the default. Anyone who turned
  it off keeps it off: the choice is stored only when the switch is changed,
  so a stored "off" is a deliberate one and is left alone.
- When hiding the start and finish makes the shared route shorter, the
  screen says so in one sentence ("Start and end are left off, so the shared
  route is 5.8 mi, not 6.0 mi") instead of showing two lengths and leaving
  the difference to be guessed.
- wockett.app said Wockett was "Free for iPhone, in the US and Canada", and
  the Help FAQ said the same. It is also sold in the UK, Ireland and ten
  European countries, and runs on iPad, so both now say it is free on the App
  Store for iPhone and iPad, without a country list that would go stale.
- The Help page described 1.15: Share a challenge still said "Coming in the
  next update" (it shipped in 1.16), the FAQ sent people to Settings →
  Troubleshooting for Data source (it is under Settings → Tracking), and What's
  new stopped at 1.15. It now matches 1.18, with What's new for 1.16, 1.17 and
  1.18.
- Trails has one **Filters** button in place of the "Grouped" / "Sections"
  menu, whose label never said what it did. It reads "Filters (2)" when two
  things are on, so a short list explains itself, and opens a sheet with every
  filter and list option in plain words: Loops only, surface, Under 2 mi,
  "Exclude trails marked no dogs", combine or show trail segments, and short
  paths. **Reset** puts the list back as it first appears, and an empty list
  caused by filters offers "Reset filters" right there. The filters
  themselves are unchanged: trails that say nothing about dogs still stay in
  the list, and only a posted rule is ever shown on a trail.
- Trail regions, where offline trail data lives, can now be opened from the
  Trails list (a "Trail regions and offline data" link under the list, and a
  button when no trails are nearby) and from a saved route's detail. Until now
  it was only under Settings → About, and the empty Trails message sent people
  there by a path they had to find themselves.
- The Trail Regions screen lists the states on this phone first, under "On
  this phone", then the rest under "Available", each alphabetical. Downloaded
  and bundled states show the date of their data, read from the pack on the
  phone, and a download shows its download size; nothing shows a number the
  app does not know, and opening the screen fetches nothing new beyond the
  catalogue refresh it already did. The footer now says what a download
  actually keeps offline (trail lines and details) and what still needs a
  connection (the map, directions and weather), so nobody heads out expecting
  an offline map that Wockett does not provide.

- The Help page and wockett.app describe 1.19: Start in the bar under the
  route list and at the foot of a saved route, Trail regions reached from the
  Trails list and what a download keeps offline, Filters, a "Routes says my
  location is off" answer, and What's new for 1.19.
- The privacy policy says that, from 1.19, weather can be fetched for a
  starting place you chose, and that sharing a route opens one review screen
  with Hide start and finish on unless you turned it off. Both are what 1.19
  does; the policy described 1.18.

### Fixed
- The month calendar with no steps for the month now says so ("No step data
  for this month.", with the same hint) instead of showing a bare grid. It
  says nothing until that month's steps have loaded, so a month with steps
  never flashes "no data", and a failed query reads "Step history is
  unavailable right now.", as the 30-day trend does.
- The pet profile's owner name and phone now say where they are kept: on your devices and in your private iCloud, never sent to us. They said "Stored only on this device", but pet profiles have always synced through the private iCloud database with the rest of your data. The help page said the same, and the privacy policy did not mention pet profiles or an owner's details at all; both are corrected.
- Readiness now gives a level (Push, Active or Recover) only when it has all
  three of: last night's sleep, an HRV reading from the last 48 hours, and HRV
  on at least 7 of the last 30 days for the personal baseline. Before, one
  signal alone could produce "Push", an HRV reading weeks old fed today's
  answer, a missing baseline fell back to fixed HRV thresholds nobody had
  justified, and a baseline built on a day or two of data counted as
  "personal". Readiness should not claim more than the readings support. The
  scoring itself is unchanged: with the same numbers it gives the same level.
  As a result, people who wear their Watch only now and then, or who have a
  new Watch, will see "–" (not enough data) more often than before. The
  Recovery card and the Readiness detail now say what is missing ("No HRV in
  the last 2 days", "Not enough HRV history yet: 3 of 7 days"); the card
  stays quiet only when there is no sleep or HRV at all. Readiness treats
  a night with only In Bed or Awake time as no sleep, not as 0 hours slept.
- The readiness hints describe the readings ("HRV above your 30-day average;
  slept 7h 20m") instead of telling people what to do ("push a little harder
  today", "Light activity recommended"). The score breakdown no longer labels
  HRV High, Normal or Low from fixed thresholds when there is no baseline; it
  shows the number, and it compares against the baseline only once that
  baseline has the 7 days readiness itself needs.
- A route's difficulty no longer turns Hard or Expert because of a few metres
  of map noise on a short, flat route. Steepness is now measured over at least
  100 m, the scale the elevation data can actually resolve: it gives one
  whole-metre height per ~90 m square, so two points a few metres apart with a
  1 m difference read as a 12-17 % slope, and the demo's flat half-mile loop
  said "Hard because one part is 17 % steep". Real steep stretches well over 100 m
  still count as before; a steep part only about 100 m long can read a few
  points lower than it did. The climb figure and the difficulty thresholds
  are unchanged.
- With location turned off for Wockett, Routes now says so before you search,
  instead of letting you tap Find Routes and only then showing "Unable to get
  your location". Find Routes is greyed out, and the panel offers what can
  still work: Open Settings (left out when location is restricted on the
  iPhone, which the person usually can't change) and Plan on the map, which
  opens the route builder, where a route is made from points tapped on the
  map rather than from where you are. "Search a place" and "Nearby places"
  are hidden then, because each starts from where you are and failed the
  same way. Trails gives the same explanation and actions, and shows no
  trails around a location the app no longer has. While an allowed phone is
  still waiting for its first fix, Trails says "Finding your location…"
  rather than telling someone whose location is on to turn it on.
- "Try nearby loops instead" no longer appears after a search failed for
  want of a location (including a location error with permission allowed),
  since it needs the same location and failed the same way.
- The first route search on a fresh install waits for the answer to the
  location prompt. It used to check the permission on the line after asking,
  see "not decided yet", and fail behind the prompt (read from the source;
  not reproduced on a simulator).
- Start on a route planned from a chosen place now asks first when the route begins far from where you are. Before, planning a route in another town and tapping Start began recording a walk that started a long way from you, with nothing to say so. The question says how far away the start is and offers Start anyway, directions to the start in Apple Maps, or Cancel. Routes planned from your own location are unchanged, and with location off or no fix there is nothing to compare, so Start behaves as before. While it checks, the Start button says "Checking location…"; a location too vague to tell (Precise Location off, an old Wi-Fi fix) starts without asking rather than claim a route is far when it may not be, and leaving the route, switching Walk/Run or opening Trails during the check cancels it, so a late answer can never start the wrong activity or ask over another screen.
- While Start checks your location for a route planned from a chosen place, the community routes below it wait, and leaving the app cancels the check. A community card's Report or Delete, its own Start, or Open in Apple Maps could otherwise be on screen when the check answered, and a guided walk could begin behind a sheet, or the "starts far from you" question could appear from under one or while you were in Maps. After leaving, tap Start again.
- Routes and Trails no longer keep an old position when a fresh location fix genuinely fails. Two location requests at the same moment (Routes opening, Start's check) used to answer the earlier one "no location", so the screens learned to ignore a failed answer, and with that they also ignored real failures: after travelling with location off, Trails could still centre on where you had been. Every request waiting at once now gets the same answer, so a failure is a failure again.
- Heights on the Routes screens now follow the app's unit rule, the one its
  distances use: feet in the US, metres everywhere else. The elevation
  chart's gain, loss and axis, a saved route's climb and the line saying why
  it is rated as it is ("Moderate because of 395 ft of climb"), and the
  route result cards all said metres, so a US walker read "2.1 mi" beside
  "+98m".
  The result cards used Apple's distance formatter, which follows the region
  instead of the app's rule: in the UK it said "130 yd" for a 120 m climb,
  and in the US it rounded to "400 ft". Every height now goes through the
  summary's formatter, which rounds to the nearest whole metre or foot, so a
  98.6 m climb reads "99 m" where the chart used to cut it to "98m". The
  chart's shape is unchanged; only the numbers on its axis change. Heights are
  still stored in metres. A route result card's distance moves onto the
  same rule, so on a device set to UK units the card no longer reads miles
  beside a climb in metres (a saved route's own page still uses the
  region's distance unit there).
- The "already active" alert on a saved route's Start says "session", not
  "walk": the route can be started as a run or a ride.
- Forecast hours follow the phone's 12/24-hour setting on Routes and Home.
  They used a fixed "3PM" format, which a US phone with 24-Hour Time on
  did not ask for.
- The weather row's advisory ("Good conditions") takes a second line instead
  of being cut to "Good conditi…" on a small phone at the default text size.
- A route's hourly weather and the Home weather chip start at the current
  hour. WeatherKit's hourly forecast can begin 10-11 hours before now, and
  the strip showed its first six hours, so a morning forecast started the
  previous evening ("Yesterday 10 PM – today 3 AM") and the rain status
  described an hour that was already over. A walker deciding whether to go
  out needs the next few hours, so past hours are now left out and the rain
  chance is the current hour's.
- The "Hide no-dog trails" chip was cut off at the right edge of the filter
  row ("Hid…" on an iPhone 17 and 17e). It now lives in the Filters sheet as
  "Exclude trails marked no dogs", where it has room and an explanation.

### Internal
- docs/ci.md: the SwiftLint violation count is current (140, all warnings).
- docs/ci.md lists the UI tests that skip or relax a check on the CI runner, and why.
- The challenge link page (wockett.app/c) now has a Content Security Policy, like the staff dashboard since #313. Anyone can open a challenge link, and the page shows a title someone else typed, so the browser should refuse any script, style, image or connection the page does not need: only its own files, Apple's CloudKit JS and the CloudKit API are allowed. The staff page's policy had to prove itself with CloudKit JS first; it has.
- The condition for taking a fresh fix before Start (a chosen place and location already allowed) is now one tested function, so widening it to a state that would raise the location prompt fails a test.
- The difficulty of a profiled route is decided by one function,
  `RouteDifficulty.classify`, which `ElevationService.buildProfile` calls, so
  the thresholds exist once and the why-line comes from the same rule that
  picks the level. Thresholds and outcomes are unchanged
  (`RouteDifficultyTests`). The saved route's Start has the identifier
  `routes.detailStart`, and a smoke test checks its frame is on the first
  screen at both sizes before any swipe.
- `-WKTUITest -WKTLocationOff` (debug builds only) makes Routes behave as if
  location were denied, so a UI test can reach that panel.
- `-WKTUITest -WKTLocationOff -WKTChosenStart` (debug builds only) starts with
  "Test Place" chosen, so a UI test can reach the chosen-place panel.
- GitHub Actions workflows declare a read-only token and pin every action to
  a commit (the version in a comment), as PlowR's already did: a moved tag
  can't change what runs, and no job can push or comment. `.gitignore` keeps
  Apple signing keys and profiles out of git. The staff dashboard page carries
  a Content Security Policy, so a script that ever slipped into it could not
  load code from, or send data to, anywhere but Apple's CloudKit.
- The public repository has a README: what Wockett is, links to wockett.app,
  the App Store and the privacy policy, and the support address. Someone
  landing on the repo from the website or a search had nothing to read.

## [1.18] - 2026-10-30

### Added
- Activity History has a **search** field (route names and notes, ignoring
  case and accents) and a **filter** menu for activity, period (this week,
  this month, last 7 days) and pet. The list was every activity ever
  recorded with no way to find one. The menu shows how many filters are on
  and has a Reset; a search or filter that matches nothing says "No
  activities match" with **Clear filters**, which is a different state from
  having no history at all. Nothing is hidden by default: short,
  zero-distance and possibly-driven records stay listed unless the person
  filters them out. Filters are not saved.
- The Insights daily chart tells VoiceOver its total and best day before it
  reads the bars one by one, so the numbers are available without stepping
  through every day.

### Changed
- Home now opens on **Start an activity**, with **Recent activity** under it
  and the step goal card below both. A runner or a cyclist opened the app on a
  walking goal and had to scroll past it to start, and a saved activity could
  only be reached through Health → Activity History. The step card keeps
  everything it showed (ring, distance to go, crew, streak, pinned badges);
  it has only moved.
- Recent activity lists the three newest saved activities, worded exactly as
  Activity History words them, and each opens the same summary History opens.
  "All activities" opens History. With nothing saved the section is not shown
  at all, rather than an empty card pushing the rest down.
- Home's Recent activity no longer lists a pet's own credit entry ("Nala's
  Indoor Walk"). An indoor walk with two pets saves the walk plus one entry
  per pet at the same time, so those three filled every row and pushed an
  earlier run or ride off Home. Activity History still lists every entry, and
  nothing stored changes. With only credit entries saved, Home shows no
  Recent activity section, as with no history at all.
- Activity History rows have one **More** menu with **Edit details**,
  **Repeat** and **Share**, instead of two unlabelled circles. The circular
  arrow began a walk the moment it was touched, so a stray tap while
  scrolling started one, and the only way to change an activity's type was
  hidden behind a note icon. The details sheet now says "Edit details" above
  the type picker and the note.
- **Repeat** shows what it would start first: the activity, route, distance
  and time of the one being repeated, and which pets would get credit. Only
  **Start** begins it; Cancel or a swipe down begins nothing. If a walk is
  already in progress, the same "Walk Already Active" alert appears and the
  review stays open, since nothing started. A hike repeats as a walk on the
  same route, and the sheet says so. An indoor walk has no route to follow,
  so its review explains that indoor walks start from Home and offers no
  Start.
- The History header shows totals for **All activities** (how many, how far,
  how long, and how many this week) instead of lifetime averages. The
  averages mixed rides with zero-distance records and did not say what they
  covered; the totals are the sums of the rows listed below them.
- The History header's count, distance, time and "this week" follow the
  search and filters, and its title names the scope ("This month · Run"),
  so the figures are always the sums of the rows listed beneath them.
- Finishing an outing no longer looks like losing it. Red now means lose,
  not save: the Hold to finish button beside Pause was red outline, red text
  and a red fill while held, and in the confirmation that follows "Finish
  and save" was a red outline next to a red "Discard this walk", so the way
  to keep the outing and the way to throw it away looked alike. The hold
  button now has the look of the quieter secondary buttons (raised fill,
  the same text colour, a thin grey outline so it still reads as something
  to press) and fills green as you hold it; it still looks nothing like the
  filled green Pause. In the confirmation, "Finish and save" is the filled
  main button at the top, "Keep walking" (or running, riding…) is the
  quieter button under it, and only Discard is red. The one-second hold,
  the confirmation itself, the haptics and what VoiceOver says and does are
  unchanged.
- "This week" now means the same seven days everywhere: your calendar week
  (Sunday to Saturday in the US, Monday to Sunday where weeks start on
  Monday), the week Insights has always used. One pet could show 3 walks
  "this week" in Insights, 9 in Community and 10 on its own page, because
  each screen counted a different window under the same words. **Home's
  week strip changed with it**: it used to show three days either side of
  today, and now shows the calendar week, so early in the week most of it is
  days still to come. The Health tab's week calendar shows the same days and
  now names them ("Oct 25 – 31"); the arrows move a whole calendar week.
- "Last 7 days" now means today plus the six calendar days before it, on the
  pet page, the step detail sheet and the Community crew card, instead of
  the last 168 hours (which cut today's earlier walks off a week ago and
  counted wrongly across a daylight-saving change). The crew card counted
  those days already but said "this week"; it now says "last 7 days". A
  pet's "Walks this week" tile counts the calendar week, as Insights does,
  so it can differ from its "Last 7 days" list. The gait detail's 7-day
  average says "last 7 days", which is what it averages. Totals never count
  an activity dated after now. No saved activity is changed.
- A pet's page now shows the pet's own share of each outing. Its "Last 7
  days" rows printed the whole outing's distance and your steps, while the
  totals above them counted only the distance the pet was on, so a dog that
  joined halfway had rows that did not add up to its own total. Each row now
  leads with the distance credited to the pet, adds "full outing 2.0 mi" when
  the pet was on only part of it, and the list shows every outing in the
  last 7 days so the rows add up to the Distance tile. Total walks and Total
  distance come first; the step figures follow them.
- Pet steps are called estimates, because pets carry no step counter: every
  pet "step" is distance credited to the pet divided by 0.762 m, which the
  page now says under its tiles. "Steps today" is "Est. steps today", a goal
  reads "Goal: 8,000 est. steps", and the breed suggestion in the pet editor
  says it is a starting point you can change, not a health target.
- The My Pets switch has a name. It was a switch with no label, so VoiceOver
  read nothing about what it does; it now says "Include Nala on outings",
  explains that pets switched on join an outing when it starts (during an
  outing, add or remove a pet on the outing screen, which is where credit
  starts and stops), and the row says "Joins your outings" or "Not joining"
  in words.
- Home names the pets that will join under the Start button ("With Nala and
  Beef · Change"), so you know who gets credit before you start; "Change"
  opens My Pets. With no pet switched on there is no line. No credit rule,
  saved activity or Community or Insights number changed.
- The You card on the Community tab says "Your progress" instead of "Your
  week in Wockett". None of its four figures is weekly: the day streak and
  the badge count are all-time, the rank is for your current challenge, and
  Wocketts is a running total, so "week" misdescribed every one of them.
- A line under the You card's figures now says what Wocketts are: votes on
  the routes you've shared from this phone, one per walker. The number had no
  visible definition, and that is exactly what it counts (your own vote on
  your own route included, routes shared from another phone not).
- The Next badge card shows what is left as well as the percentage, for
  badges that count something: "0.4 mi to go", "2 days to go", "3 indoor
  walks to go", in your distance units and rounded up. A percentage alone
  gave no concrete next step. Badges that are simply done or not (Early Bird,
  Cartographer, …) show no remainder. The remainder and the percentage come
  from the same totals, so they cannot disagree.
- The Community personal record that showed your longest distance is now
  called "Longest outing" instead of "Longest walk". It has always taken the
  longest of every activity, rides included, so a 40 km ride appeared as your
  longest "walk". The record still counts every activity and shows the same
  distance and date; only its name changed, so it now says what it measures.
  The per-activity records (Longest walk, Longest run, Longest ride) are
  unchanged.
- Settings' Notifications section now says, under the status, what will
  actually arrive. The reminder switches keep their on position whatever iOS
  allows, so with notifications off, or never allowed, they looked like
  reminders that would come. Off says to turn them on in iOS Settings and that
  the choices are saved; never allowed says reminders can't arrive until you
  allow them; quiet says reminders arrive in Notification Center without
  banners or sounds. The quiet chip reads "Quiet delivery" instead of "Quiet —
  no alerts", which was not true: quiet notifications are delivered, just
  silently. No switch, reminder or permission request changed.
- The untracked-walk switch's three-line caption is now one line, and the
  rest (why the nudge arrives afterwards) sits under the section. The status
  is read again when you come back from iOS Settings, so the line follows
  what you changed there.
- The Community tab now shows two people instead of a paw print, and the
  Settings tab a gear instead of sliders. The paw print is the pets' symbol
  elsewhere in the app, so Community looked like a pet screen, and sliders
  read as "filter" rather than "settings". Tab names and order are unchanged.
- The wockett.app homepage said trails were "North Carolina for now", but
  since 1.15 the app downloads trails for more states, as the Help page says.
  A visitor reading only the homepage would think Wockett was useless outside
  North Carolina. It now says North Carolina is built in and more states can
  be downloaded.
- The homepage now wraps its content in a `<main>` landmark and gives the
  feature cards an `<h2>` (hidden visually) so screen-reader users get a
  proper page outline instead of a jump from `<h1>` to `<h3>`.
- The wockett.app homepage explained the app entirely in words and emoji. It
  now shows three real screenshots (route suggestions, a walk in progress,
  pet progress), reused from the Help page so there is nothing new to keep in
  step.
- The homepage now has a canonical URL and Open Graph tags with a 1200x630
  share card built from the app icon, so a shared link shows Wockett's icon
  instead of a bare URL.

### Fixed
- A walk, run or ride whose save fails is no longer lost while the screen says
  it was saved. Walk History wrote with `try?`: a write that threw left the walk
  in the list on screen but not on disk, and ending the walk then deleted the
  crash checkpoint, the only other copy, ended the Live Activity and finished
  the Health workout. Now a save counts only once it is on disk. If it fails,
  the walk keeps going with its checkpoint, Live Activity and Health workout,
  paused while an alert asks "Couldn't save your walk" with **Try again** and
  **Keep going** (Discard stays in the Finish sheet). It appears wherever the
  walk was ended: the walk screen, the mini tile, the Live Activity's End or a
  route completed while minimised. Try again finishes the Health workout at the
  time Finish was pressed, once.
- An indoor walk whose save fails is not marked saved: its summary says so and
  its Save button tries again, and its pets' credit is saved with it or not at
  all. A logged past walk keeps its sheet open with a message. The "Save walk"
  notification's walk is kept until it is saved: a failed save shows the same
  alert, and the next launch tries again (it used to be forgotten before the
  save was attempted). Activity History opens only once it is saved. A
  stale or finished walk recovered at launch keeps its checkpoint until it is
  saved, instead of deleting it first.
- Editing a walk's notes, type or route-stats setting, or deleting it, puts the
  old state back on screen when the write fails, so the list never shows what
  is not on disk. A failed delete no longer waits in the database to be carried
  out by the next save.
- A community route or challenge with an impossible size (a distance of
  `1e30` metres, say) can no longer crash the app for everyone who opens the
  Community tab. Public records are written by anyone with an iCloud account
  and a modified client, and the distance, pace and step conversions trapped
  on a value that large, so one bad record kept crashing every launch until a
  moderator deleted it. Such records are now refused when they are read
  (routes over 2,000 km, challenge goals over 10,000 km), and the conversions
  themselves no longer trap.
- Tapping Undo, adding a point or closing the loop while the route builder is
  still working out directions could crash it ("Index out of range") or file a
  leg under the wrong point. The builder now finishes the calculation before
  taking the next edit, and Undo ignores taps while it works.
- Ending a walk within the first moments of starting it no longer loses its
  Apple Health workout. The workout writer was only remembered once Health had
  answered, so a walk saved or discarded before then found nothing to finish,
  and the workout that started afterwards stayed open. The end now waits for
  the start. The workout's end time is also the moment the walk ended, not the
  moment cleanup finished.
- Repeat in Activity History no longer starts a walk that never records. A
  walk with no saved route (logged as a Past Walk, an Untracked Walk, a free
  walk that never got a GPS fix, or an old pet-credit entry) gave Repeat
  nothing to follow, so the walk screen opened with a timer stuck at 0:00 and
  nothing was saved. Its Repeat review now says it has no route to follow and
  offers no Start, the way indoor walks already did, and Repeat stays in the
  menu so the reason can be found. Activities with a route repeat as before.
- Insights no longer counts a ride as steps. A ride's "steps" were only its
  distance divided by a 0.762 m stride (the pedometer never runs on a bike),
  so a 14 km ride added about 18,000 steps to the week. Rides still count in
  Insights' activities, distance, time and active days; the Steps tile now
  says "estimated · rides excluded". Steps for a person's total now come from
  one rule, `ActivitySummaryContent.humanSteps`, the same one the summary,
  day, step and pet screens already used to hide a ride's steps.
- The Health tab's "Your journey in perspective" card now uses recorded
  activities only. It used to add today's Health steps on top of every
  recorded session, so a walk recorded today was counted twice; it gave rides
  distance-derived steps; and it kept sessions flagged as possible driving,
  which Insights leaves out. Its wording also overclaimed: "marathons
  completed" was really total distance, and "up the Empire State Building"
  presented ordinary steps as stairs. It now reads "Distance equal to N
  marathons" and "Step count equal to N Empire State climbs", says which
  figures are recorded distance across all activities and which are estimated
  steps from walks and runs. No saved activity is changed.
- Rides no longer count as steps in the step streak, the month calendar, the
  Home week strip (App Only tracking) or the Sunday "Your week in review"
  notification. A ride's "steps" were only its distance divided by a 0.762 m
  stride (the pedometer never runs on a bike), so a 14 km ride counted as
  about 18,000 steps and could keep a 10,000-step streak alive on its own.
  These totals now use the same rule Insights and the summary screens already
  use, `ActivitySummaryContent.humanSteps`. **A current streak that a ride day
  was holding up will be shorter after updating, possibly 0**, because the
  streak is worked out from history each time. The longest streak is kept.
  Streak badges follow the current streak, as they always have, so one can
  show as not yet earned until the streak is built back up (badges already
  celebrated are not celebrated again). A week of rides only now gets "This week: N km.
  Keep it up!" in the summary instead of "A new week starts today". Calendars
  in Apple Health mode are unchanged: they come from Health. No saved
  activity is changed.
- The "Best day" personal record in Community no longer counts rides as
  steps. A ride's "steps" are only its distance divided by a 0.762 m stride
  (the pedometer never runs on a bike), so a 20 km ride day could become
  your Best day with about 26,000 steps nobody walked, on a day the App Only
  calendar shows as 0. Best day now totals each day with the same rule the
  calendars use, `ActivitySummaryContent.humanSteps(on:in:calendar:)`, so the
  two cannot disagree. If you have only ever ridden, the Best day row is
  hidden rather than showing "0 steps" as a record. When two days tie, the
  more recent one is shown (before, either could appear). Longest walk and
  Best pace are unchanged, and no saved activity is changed.
- The Health tab's "Last 30 days" and the month calendar's "This month" now
  say which days their numbers are based on: "18 of 30 days have steps". The
  average and the goals count were always taken over days with steps only,
  and nothing said so; with no Health data the card read "0/0 Goals" beside
  a flat line. Apple Health cannot tell a day you did not move from a day
  with no step data, and never says whether Wockett may read your steps, so
  the average is now labelled "avg on recorded days", goals read "3 of 18",
  and the month notes say "recorded days". With no steps at all the card
  says so in a sentence ("No step data for the last 30 days", with a pointer
  to Health access in Settings, or "No recorded activities" in App Only
  mode) instead of zeros, and a Health query that fails says "Step history
  is unavailable right now" instead of looking like an empty month. The
  30-day card's goals count now judges each day against that day's own goal,
  as the week strip and month calendar already did, instead of today's. In App
  Only mode the 30-day card now reads your recorded activities, as the week
  strip and month calendar already did, instead of Apple Health. The day
  cells and the week strip are unchanged, and the charts look as before
  whenever there are steps to draw.
- At the largest text sizes (Accessibility 3 to 5), Wockett's text now stops
  growing at Accessibility 2, as the app already said it did. The limit on
  the tab view only reached system-styled text: Wockett's own fonts work out
  their point size before SwiftUI applies it, so they kept growing, and at
  the largest size an audit found seven blocked actions and fourteen cut-off
  values
  ("Hold… / 1 second" on the Finish button, the route Save and Share buttons
  off-screen, the WeatherKit attribution cut to "Wea"). The fonts now clamp
  themselves to their Accessibility 2 size in one place. Nothing changes at
  Accessibility 2 or smaller, which covers the widget at its usual sizes.
  This is a floor, not the end: the screens can still be made to work at
  every size, and the limit raised once they do.
- At the accessibility text sizes the walk screen now reads in full. Even
  with the text capped at Accessibility 2, the Finish button showed
  "Hold to fi…" and the stats "Current pa…": Finish was a fixed 140 pt
  beside Pause, and three stats shared one row. This is the screen people
  look at while moving, so a cut-off instruction there matters most. At
  those sizes Pause now sits above a full-width Finish (still a one-second
  hold), the stats use two columns, and their labels may take two lines.
  The pulled-up panel also scrolls in a shorter space, so it no longer
  reaches over the map's North up control. Nothing changes at the normal
  text sizes.
- A paused walk no longer covers the map's North up button at the largest
  text sizes. At those sizes the "Walk paused" banner wrapped onto several
  lines with its own Resume pill, which made the bottom panel about 100 pt
  taller: on an iPhone 17e at Accessibility 2 it reached 80 pt over North up
  (84 pt pulled up), and 36 pt on an iPhone 17. A one-line banner without the
  pill was tried first and still reached 40 pt over on the 17e, so at the
  accessibility sizes the panel's header now says "Paused" (a guided walk's
  progress line gives way to it while paused) and the banner row is gone.
  The pill only repeated the main button, which already says Resume while
  paused and is full width at those sizes, so there is now one Resume.
  VoiceOver still hears "Walk paused". Normal text sizes are unchanged.
- Buttons read in full at the accessibility text sizes. Every main and
  secondary button kept its title to one line, so at Accessibility 2 they were
  cut off: "Connect Apple He…" on Health, "Schedule this walk a…" on a walk's
  summary, and on the Community You card, two to a row, "Start a c…" /
  "Share a r…". At the accessibility sizes a title now takes as many lines as
  it needs (a "Start the … hike" button carries a trail's full name, so two
  lines are not always enough), and two buttons that share a row stack, the
  main action on top, each the full width: the You card's pair and the route
  builder's Save Route / Undo. The normal text sizes look exactly as before.
  Both rows use one shared `WktButtonRow`, so the rule cannot drift between
  screens.
- At the accessibility text sizes a button no longer changes size while it
  works. Each busy state ("Finding routes…", "Creating…", "Syncing…",
  "Sharing…", and the spinners on Share Route's and Share Achievement's Post
  and the walk card's Share) was drawn by hand in a 56 pt button, while the
  idle buttons grow with the text: at Accessibility 2 "Post & Save to My
  Routes" is two lines and 90 pt, so the button shrank the moment it was
  tapped and everything below it jumped up. The busy state now draws over the
  idle button's own space, so the size cannot change. The normal text sizes
  look exactly as before.
- The Routes results fit the screen at the largest text sizes. One row was
  the cause: the weather tile kept the temperature, the status and Apple's
  Weather attribution side by side at a fixed size, which added up to more
  than the screen, and that one row made the whole results panel wider than
  the window (401 pt on a 390 pt iPhone 17e; with the tile taken out the
  panel was exactly 390). Nothing was cut off yet, but it is how Save and
  Share went off-screen before the type scale stopped at Accessibility 2, so
  any more text would have hidden something. At the accessibility sizes the
  attribution now has a line of its own, where it stays whole and tappable
  (WeatherKit's terms require it wherever its data is shown), and the
  weather status wraps, so "Good conditions" reads in full instead of a
  check mark and a clipped letter.
- At those sizes "New search" reads whole instead of "New / searc / h": the
  button no longer sits in a fixed 110 pt slot, and the panel's grabber
  moves above it. Route cards stack distance above time, so each value keeps
  its unit ("6.3 mi", "2h 17m") instead of one character a line. The default
  text size is unchanged.
- At the largest text sizes, Repeat in Activity History opens with Start and
  Cancel on the screen. The review opened at half height, which left Start
  half below the bottom edge on an iPhone 17e (its bottom at 858 pt on an
  844 pt screen) and Cancel out of sight on every phone, so the one thing the
  sheet is for needed a drag nobody would know to make. At the accessibility
  sizes it now opens full height, as the finish-walk sheet already does; at
  the standard sizes it opens at half height as before.
- Health's "This week" header shows its dates in full at the largest text
  sizes. Beside the title there was room only for "Oct 2…", so the header
  named no week at all. At the accessibility sizes the dates sit under the
  title and may wrap; at the standard sizes they stay beside it on one line.
- Rows of stats read in full at the accessibility text sizes. Three or four
  stats side by side each had a third or a quarter of the width, so at
  Accessibility 2 the labels were cut or broken mid-word: "Distanc / e" on a
  walk's summary, "This w…" in Activity History's header, "Day str…",
  "Challe…" and "Wocke…" on the Community You card, "Goal str…",
  "Apple a…" and "Best str…" on Streaks & Badges (three zeros nobody could
  tell apart), and on a trail's detail the values themselves, "About 29…"
  and "~3,…". At the accessibility sizes these rows now go two to a row, as
  the pet detail already did and read cleanly, and a label may take a second
  line, broken between words; values stay on one line. The normal text sizes
  look exactly as before. All five follow one shared rule (`WktStatColumns`,
  laid out by `WktStatRow`), so it cannot drift between screens.
- Trail and route names read in full at the accessibility text sizes. The
  name is the point of these rows, but each had one line beside something
  else: at Accessibility 2 Community's Trails near you showed "Little R…",
  "Rocky…" and "Walnut…" next to their Official chips, the Top community
  routes cards cut their details to "9.1 mi · Hard · 1…", and Home's two
  Routes cards, half the width each, read "Find a Ro…" and "Recommend…". At
  the accessibility sizes the Official chip now sits under the trail's name,
  names and details take as many lines as they need (broken between words,
  and never between a number and its unit, so "0.4 mi" stays together), the
  route cards grow taller instead of cutting, and Home's Routes cards stack
  one above the other. The normal text sizes look exactly as before. The
  rule lives in one place (`WktNameLayout`) so the rows cannot drift apart.
- Status chips, activity rows, community names and pet rows read in full at
  the accessibility text sizes. Each kept one line, or split a line in the
  wrong place, in a space that was too narrow. At Accessibility 2 Insights
  said "Nothing last week to…", the Next badge chips said "Warming…" and
  "On a Roll…", History and Home's recent activity split "0.7 / mi" and
  "12m / 58s" across lines, the community feed's round initials showed
  "C…", a username broke mid-word ("GentleMos / s earned"), and My Pets
  showed "0 / walks" with the breed's dot floating beside it. Now the status
  chip wraps between words and becomes a rounded rectangle (every screen that
  uses it changes together), the Next badge chips flow onto new lines, a
  distance and a time stack rather than break, the initials shrink to fit
  their circle, and the breed goes under the pet's name without the dot.
  A username is one word, so in the community feed, the You card, route and
  challenge cards and the leaderboard it is never broken: it moves to a line
  of its own, shrinks a little if it is too wide for it, and only a name that
  still does not fit is cut with "…". The normal text sizes look as before.
- At the accessibility text sizes the last few places that still cut words
  or hid an action now read in full. The Share Route sheet scrolls and puts
  its tiles two to a row, because the fixed form ran past the sheet: Cancel
  sat on the tiles, "Distance" read "Distan…" and the Post button was cut to
  "Post & Save to My Rou…". Share Achievement and the Home weather sheet open
  full height, because at half height Post to Community fell below the
  screen and "Open Apple Weather" was cut short. Settings rows keep their
  title beside the icon instead of wrapping back under it, a personal
  record's pace reads "19:52/mi" instead of breaking after the slash, with
  its date moved under the value, and the Insights month chart labels the
  1st, 8th, 15th and 22nd rather than ending in a "…". Normal text sizes are
  unchanged.
- At the accessibility text sizes, the places a re-check found still cut or
  broken now read in full. A community route card puts its stats one above
  the other and Start Walk on its own line, because side by side its only
  action read "Start…" and its values split as "9.1 / mi". The route
  elevation chart is twice as tall, because its axis labels used up all of
  its 110 points: the plot was 7 points high, so the climb drew as a flat
  line under overlapping labels. Its difficulty chip moves under the stats
  instead of breaking as "Mode / rate". Trail Regions puts Download under the
  state's name instead of breaking both mid-word ("Connectic / ut",
  "Downl / oad"). Badges go two to a row, and a one-word name too wide for
  its column shrinks instead of splitting ("Maratho / ner"). Share
  Achievement scrolls, and with the keyboard up it scrolls Post into view,
  so its heading is no longer cut and Post is not covered. Saved routes keep
  "0.5 mi" whole and New Challenge's Duration chips go two to a row. Normal
  text sizes are unchanged.
- At the accessibility text sizes the finish confirmation opens full height
  instead of at its fixed height, which cut its title short ("Finish
  you…"); the title now wraps, centred.

### Internal
- `CustomRouteBuilder` takes its directions lookup as a parameter, so tests
  can hold a calculation open and edit the route while it waits.
- Swipe-to-delete in History deletes by the activity's identity, not its
  position. It deleted by offset into the whole history, which was only
  safe while the screen showed the whole history: in a filtered list the
  same offset is a different activity, so filtering without this would have
  deleted the wrong one. A delete whose write fails still puts the activity
  back, as before.
- Activity History's row text and layout are now `ActivityRowText` and
  `ActivityRowContent`, shared with Home, so the two lists cannot describe
  one walk differently. `WktSection` takes an optional `actionIdentifier` for
  its link. The Recent card is rebuilt when its rows change: updated in
  place, its accessibility tree kept a newly logged walk below the one it
  sits above, so VoiceOver read them out of order.
- `WktBusyLabel` is the one way to give a shared button a busy state, and
  `wktButtonTitleLayout()` is the title rule both the button and its busy
  state use. `-WKTUITest -WKTHoldBusy` holds every busy state on, so the new
  UI test can measure them (always off in release builds).
- A UI test opens the Repeat review at Accessibility 2 and checks that Start
  and Cancel are inside the window. It failed on `main` (Start's bottom at
  858 pt on the 17e; Cancel at 919 pt on the 874 pt iPhone 17) and fails the
  same way when the half-height detent comes back at those sizes.
- A UI test opens Routes at Accessibility 2 and checks that the results
  panel, the first card's Save and Share, and the weather attribution are
  inside the window. It failed on `main` (panel 401 pt on the 390 pt 17e,
  404 pt on the 402 pt 17) and fails again when the attribution goes back
  into the fixed-size row. Cut-off or one-character lines are not in the
  accessibility tree, so screenshots are the evidence for those.
- A `-WKTDemo` launch argument starts a debug build with the state the how-to
  videos need: one finished walk that can be saved as a custom route, one
  saved route under My Routes, and a fixed location (downtown Raleigh) that
  Find Routes and Trails search from. The Routes map leaves out the
  simulator's own location in demo mode, which would otherwise pull the
  framing across the world. The videos are recorded from UI tests on
  a fresh simulator, which has none of that, so each recording would otherwise
  start from a different, mostly empty screen. The seed lives in an in-memory
  store with CloudKit off, never the user's store, and Home skips the Health
  and notification requests, the badge celebration and the resume-walk alert
  so a recording starts clean. Nothing from a demo session outlives it: a walk
  recorded in demo mode writes no checkpoint (so a later launch cannot resume
  it or save it to the real store), and streaks and seen badges stay in
  memory. It is compiled only into debug builds, only the launch argument
  turns it on, and `-WKTUITest` on its own is unchanged.
- Recording tests should launch with `["-WKTDemo"]` alone, not through the
  smoke tests' launch helper, which adds `-WKTUITest` and with it no splash and
  no animations. If both flags are passed, `-WKTDemo` wins for the data and the
  location: its seed instead of the screenshot seed, its Raleigh location and
  real routes instead of Times Square and the stub "Test Route".
- `WockettUITests/HowToVideoTests.swift` drives the screens of each batch-1
  how-to video, one test per video (`test_video_<nn>_<slug>`), from the
  `-WKTDemo` starting state. The videos are recorded on the simulator by a
  script that wraps `simctl io booted recordVideo` around one test at a time,
  so the screens have to be walked the same way on every run rather than by
  hand. Each step waits for the screen it is about to act on first, so a
  wrong screen fails before a recording is wasted. The tests are skipped
  unless `WKT_HOW_TO_RECORD=1` reaches the test runner, so CI and an ordinary
  test run report them as skipped and never spend runner time on them.
  Videos 5 and 6 need the simulator's location to be moving, which the
  recording script supplies. Video 6 is skipped from the demo location, which
  is about 650 m from the nearest trail (a trail walk starts only within
  150 m). Video 10 is skipped on a simulator that is not signed in to iCloud.

## [1.17] - 2026-10-16

### Added
- My contributions (Settings > Community, and a button on the nomination
  thank-you): every trail you nominated from this device, the day you sent it,
  and Sent or Featured. Until now a nomination got "Thanks for the tip" and
  nothing ever came back, and people keep contributing when they can see it
  mattered. There is no "not chosen" status: a nomination that isn't featured
  stays Sent. The list is kept on this device and in its backups, not synced
  through iCloud, so it starts empty and a reinstall without a restore loses
  it (no new iCloud data). Pull to refresh; it also asks whenever it opens.
- When the Wockett team features a trail you nominated, the Trails list says
  so once ("Your nomination of Lake Loop was featured by the Wockett team").
  If the app finds out in the background first (the background refresh that
  already looks for untracked walks, so it can be hours late), one local
  notification says it as well; if it finds out while you are using it, the
  banner is the only announcement. Each nomination is announced once on the
  Trails list, and at most once by notification. No remote push: the phone
  asks, nobody tells it. It never asks for notification permission; quiet
  delivery counts, and with notifications off the banner still shows.

- Wockett Staff: featuring a nominated trail now tells its nominators. For
  each nomination that carries a claim token (a random code the app will
  send with new nominations), the dashboard writes a world-readable
  `ContributionStatus` named after the token's SHA-256, saying only that the
  trail was featured and when, so the nominator's phone can show "Featured"
  in My contributions (the app part follows in a later PR). The status
  record's name comes from the token alone, so it can't be worked out from
  anyone's public account id; the token and the nominator never reach a
  status record, History or the page. (The nomination record's own name is
  still derived from the account and the trail; the app PR changes that.)
  Unfeature withdraws the statuses, with the count in its confirm. Schema:
  `ContributionStatus` (read by everyone, written only by a Moderator) and
  `claimToken` on `TrailNomination`. Both must be imported into Development
  before the Development dashboard features a trail and before any app build
  sends `claimToken`, or CloudKit creates them with its default grants. The
  dashboard checks the type exists before writing a status.

- **Hikes.** A walk started from a trail in the Trails list is now a hike: the trail's button reads **Start Hike**, and the walk screen, the Lock Screen and Dynamic Island, the summary ("Hike complete!") and Activity History all say "Hike". Apple Health saves it as a Hiking workout instead of Walking. Someone looking for hikes found none, because no word in the app said hike or hiking, and the walks they took on trails were saved to Health as walking. A trail counts as a hike only when the map data says so: an unpaved surface, or a hiking difficulty grade. Trails mapped as paved or as bike paths (unpaved ones included) stay walks, and so does a path with no surface information and no difficulty, so a paved greenway or an untagged city footpath never says "Start Hike". In the bundled North Carolina trails that makes 2,249 of 4,688 trails hikes. Wockett itself still counts a hike as a walk (history filters, challenges, badges and the widget's numbers are unchanged), and a run or ride on a trail keeps its own name. Whether a walk is a hike is decided when it starts and saved with it, not guessed later from its name; every walk saved before this stays a walk. A walk to a trail that carries on along it also stays a walk, because its Health workout has already started as one. Saved as a new field on the walk record in iCloud (`CD_isHike`), which must be deployed to CloudKit Production before 1.17 ships, alongside the climb and splits fields.

- Trail regions for Vermont (probe: Burlington), New Hampshire (Manchester), Maine (Portland), Massachusetts (Boston), Connecticut (Hartford) and Rhode Island (Providence) in `tools/regions.json`, so `make_region.sh` can build them. All six passed the release gates on 2026-10-14 with builder 1.5.0, built as v1 with `LIVE_VERSION=0` because the CloudKit token had expired and none of them has been published. Coverage (cities and towns with a named trail within 3 miles): Vermont 97%, New Hampshire 95%, Maine 95%, Massachusetts 98%, Connecticut 94%, Rhode Island 97%. Published as v1 to Development, checked on the simulator in each probe city and one small town per state (Middlebury, Littleton, Bar Harbor, Northampton, Willimantic, Westerly), then published to Production on 2026-10-14 with Joe's go-ahead; they download from Settings → Trail Regions without an app release. Seen in the check and left for the builder backlog: the Freedom Trail lists as a 0.3 mi piece rather than the whole trail, and "Childs Park Road B" (a park road) tops Northampton's list.
- **Save Image** on the walk card's share sheet, so a walk card can go straight to Photos. iOS only offers Save Image to an app that explains why it adds to the photo library, and Wockett had no such text, so the option was simply missing (Copy, Save to Files and the rest were there). It now says: "Wockett saves your walk card to your photo library when you choose Save Image." This entry first said the change stopped a crash; checked on the simulator on 2026-10-14, the 1.16 build never offers Save Image at all, not even under Edit Actions, and the build with this text offers it, asks for photo access, and saves the card.
- **Current pace** on walks and runs, beside the average. The one pace a walk or run showed was its average since the start, and the voice cue called that average "current pace". Instant pace is the figure runners complain about most when it jumps with GPS noise (research for the Run plan, 2026-10-14), so current pace is smoothed: moving time over distance across the last 45 seconds, from fixes the app already trusts, and blank ("--:--") when there is too little to go on or you have stopped for 15 seconds. The live screen glances at current pace; pulled up, it shows "current pace" and "avg pace". Rides keep their one average speed. The 45 s window is a starting value to tune on a real run.
- **Splits on every outdoor walk and run**, per mile in the US and per kilometre elsewhere. Until now a free run, most runs, had none; only guided routes recorded checkpoint times. Each split's time is worked out at the exact crossing, between the two GPS fixes either side of it, and a last part-mile of at least a tenth is kept ("0.43 mi"). Splits are saved with the activity, so the summary shows them right after finishing and again from Activity History, and they survive the app being closed mid-run. Saved as a new field on the walk record in iCloud.
- The **Live Activity** shows both paces for a walk or run: current pace with "Avg 9:20" beneath on the Lock Screen and in the Dynamic Island, and "9:05 · avg 9:20" on the Apple Watch Smart Stack (not yet measured on a real watch).

- **Trail facts** on a trail's detail screen: how hard the path is ("Walking path", "Rough mountain path", "Steep, demanding path", "Alpine route, experienced hikers"), how smooth the surface is, how well it is marked, whether it is mapped as wheelchair accessible, whether it is lit at night, and who maintains it. Every trail pack already carried these from the map data and no screen showed them; more about each trail was Joe's first want, and this costs no pack rebuild, no iCloud change and no download. A fact appears only when the map data states it, so many trails show no card at all (of the named trails in the published state packs, from about one in eight in New Hampshire and Rhode Island to over four in ten in North Carolina state at least one): a hidden fact is better than a guessed one, and nothing is inferred from a trail's length. A line under the card says the facts are from the map data, not a current report.
- A trail made of several sections is judged by length, so one short section cannot speak for a long trail: a good thing ("Smooth", "Well marked") is said plainly only when sections covering 80% of the trail say so, "in places" from 25%, and not at all below that; a warning ("Rough", "Faint or unmarked", "May be impassable") shows when any section states it, "in places" unless it covers 80%, and an "intermediate" grade always reads "Uneven in places" or "Faint or unmarked in places"; a harder grade on part of a trail reads "Includes rough mountain path"; wheelchair access and lighting need 80% of the trail and no section saying otherwise, so a 20 km mountain path partly mapped "no" is never called accessible. Walnut Creek Trail in Raleigh, smooth on one of its 16 sections, does not read "Smooth".
- A **cycleway** shows no path type, which read as "no bikes" beside its Bike path chip. Where the map data says walkers may use it, it says "Shared with cyclists" when walking or running and "Shared with walkers" when riding; with no such tag it says nothing about walkers.
- "Maintained by" is left out when the map data holds a code rather than a name ("btc", "TVA", "private").

- After a hike or a walk on a named trail, the summary may ask "Help the next
  walker": one-tap answers about dogs, stroller and wheelchair access, the
  surface, and whether you liked it. The map data states these facts on only
  6-15% of trails, and someone who has just walked one knows. Each answer is
  optional and sends only the trail, the question and the answer (no name, no
  free text, no location, not the walk) as a report only the Wockett team can
  read. It asks at most once per trail and once a week, never during a walk,
  never for a trail already answered, and never after "Don't ask again"
  (also a switch in Settings > Community). The first answer gets a thank-you.
  A walk on a trail restored after the app was closed mid-walk does not ask:
  the trail is held only in memory, so nothing new is stored on the walk or
  synced. Each report gets a random record name, so nobody can test from
  public ids whether someone reported on a trail.
- The Trail facts card has a "Walkers say" section below the map facts, with
  one line per answer the Wockett team has published once at least 3 walkers
  agree, such as "Dogs on leash (4 walkers)". It is kept apart from the map
  data with its own caption, cached for offline use and refreshed at most
  once a day. "How was it?" answers are collected but never shown.
- Settings > Community > Delete my community data shows your identifier, with
  a Copy button, and the removal email includes it on its own line: trail
  reports can't be deleted from the app (only the Wockett team can read
  them), and the staff dashboard finds them by that identifier.

- Wockett Staff has a Walker reports tab, ready for the app's "Help the next
  walker" card (a later release). Walkers who just finished a trail know
  what the map data rarely says (dogs, stroller, wheelchair, surface), but
  their answers can't be world-readable: grouped by creator they would list
  the trails one account walked. So each answer is a `TrailFactReport` only
  a moderator can read, the tab counts them per trail and fact (each walker
  once), and Joe publishes a `TrailFactSummary` only when at least 3 walkers
  gave the same answer and they are at least 2 in 3 of those who answered; a
  tie or split publishes nothing. A summary holds the trail, the fact, the
  answer, how many walkers gave it and when, never who, so "(3 walkers)" in
  the app always means three said so. Un-publish withdraws one. "How was
  it?" is counted but not published until Joe decides how to use it. Reports
  older than 12 months can be deleted from the tab, with a count and a
  confirm, and so can one walker's reports when they email asking: the
  privacy text will offer that, so the tab finds a person's reports by the
  identifier the app will show them, counts them, and deletes them on
  confirm. The facts and answers are written down once, in
  `docs/staff/walker-facts.js`, for the app to mirror. History records each
  publish, un-publish and deletion.

- **Climb** on outdoor walks, runs and rides: how far up you went, with how far down beneath it, on the summary and again from Activity History, in feet in the US and metres elsewhere. A hiker's first question after a walk is "how much climbing was that?", and Wockett could not answer it: nothing read the altitude every GPS fix already carries. It is worked out on the phone during the activity from those same fixes, so it works offline and costs no extra battery (no new location request, no higher accuracy, no barometer yet). Fixes with an unknown altitude or one worse than 15 m are ignored, the altitude is averaged over the last five fixes, and a change counts only once it passes 3 m, so GPS altitude jittering on a flat walk should add little or nothing (without the average, ±2.5 m of jitter could add up to a hundred metres of made-up climb; how noisy a real iPhone's altitude is has not been measured yet); after a gap in fixes the level starts again rather than counting the jump. The figure is final when the activity ends: nothing "corrects" it afterwards against a map, which is what people report doubling their gain in other apps. The tile appears only from 5 m of climb; an activity with no usable altitude shows none, so "no data" never reads as "flat". The climb so far survives the app being closed mid-walk. Saved as a new field on the walk record in iCloud (`CD_elevationData`), which must be deployed to CloudKit Production before 1.17 ships, alongside the splits field. Measured only in tests and the simulator, which has no real altitude; a walk up a real hill is still owed.
- Wockett Staff: a Trail suggestions tab, and the schema for trail
  suggestions (Phase 2, Feature B, first of five PRs). The app does not send
  suggestions yet; this is where Joe will review them once it does, so the
  review tool and the record's shape are settled first. A `TrailSuggestion`
  (name, note, region, the Feature A fact chips, the trimmed and simplified
  line as an encoded polyline, its point count and length, and a claim
  token) can be created by any signed-in iCloud user and read only by a
  Moderator, like a nomination: a suggested line is a place someone walked.
  The tab groups suggestions of the same path by how much their lines
  overlap rather than by name, because two walkers rarely name an unmapped
  path alike; draws the lines; links the start to Maps and the
  OpenStreetMap editor; warns about very short or very long paths,
  straight-line GPS gaps and anything over the size caps the app will
  enforce (re-checked here, since anyone can write a record); and offers
  Accept, Decline and a GPX download made on the page. Accept tells each
  device that suggested the path through the same `ContributionStatus`
  mechanism as featured nominations (kind `suggestion`, status `added`; the
  status carries no name, since anyone can read it), and publishes nothing
  else: accepted paths reach other walkers only in a later
  PR, after a collect-only trial (Joe, 2026-10-16). Decline tells no one,
  because there is no negative status. A removal request can be met by
  deleting one person's suggestions by the identifier the app shows them.
  No claim token, account or status name reaches History or the page.

### Changed
- Each nomination now carries a random claim token, readable only by the
  Wockett team like the rest of the nomination. When a trail is featured the
  staff dashboard publishes a status named after a hash of that token, holding
  no account and no token, so only the phone that sent it can find its own.
- Nominations get a random record name instead of a hash of the trail and the
  account. Both of those are public, so anyone could work out the old name for
  someone else and learn from a refused save whether that account had
  nominated that trail. This device still sends each trail once; the staff
  dashboard keeps one nomination per person per trail.
- The nomination thank-you says what happens next: "If it is featured you will
  see it here, in My contributions."
- One nomination per trail is now kept by this device rather than by
  CloudKit. A second device can nominate the same trail again; only the newest
  nomination is told when it is featured for now (a staff dashboard change to
  tell every one is a follow-up).

- Activity History rows and the walk screen's progress line now start with the activity's name ("Hike · …", "Walk · …", "Run · …"), because both titles are the route's name and nothing said which activity it was. A finished guided walk, run or ride now announces "Run complete!" or "Ride complete!" rather than always "Walk complete!".
- The **voice cue** says each split and names each pace for what it is: "Mile 2. Time 18 minutes 40 seconds. Last mile 9 minutes 12 seconds. Average pace 9 minutes 20 seconds per mile." A ride hears its average speed instead of a pace it never showed. The cue now follows the split, so a run restored after the app was closed doesn't repeat a mile.
- A guided route's checkpoint times on the summary are titled "Checkpoints", so the new per-mile "Splits" are the only section of that name.

- Tapping an activity in a calendar day now opens its full summary, the same
  screen Activity History opens, so the day view is no longer a dead end.

- The Trail facts card now words each fact from how much of the whole trail
  the map data says it about, not from one OSM way per section. A pack row is
  often several ways joined together, and until trail builder 1.6.0 it kept
  only the first way's tags, so a long trail could read "Smooth" because of a
  short smooth stretch: the 24.6 km American Tobacco Trail row said
  "Smooth" and "Lit at night" from ways covering 2% of it (it now reads
  "Uneven in places", and no lighting line, since part of it is mapped unlit),
  and a 21.8 km Appalachian Trail row said "Walking path" from 0.9% of it
  and "Mapped as wheelchair accessible" from 0.3% (now "Rough mountain
  path", and no access line). Lower
  Piney Trail reads "Includes rough mountain path": 12% of it is graded
  mountain_hiking. Joe's rules and thresholds are unchanged; only their input
  is. A trail with any section from a pack built before 1.6.0 keeps the old
  per-section reading, so a missing share is never taken as silence. The
  bundled North Carolina pack is rebuilt with builder 1.6.0 from the same
  extract (only `tags_json` and two meta values differ; +0.63 MB). Downloaded
  states gain this when they are republished.
- "Trail suggestions" in the delete screen is now "trail nominations", the
  name the privacy policy will use, so "trail suggestions" can mean the later
  "suggest a missing trail" feature without a clash.

- The Terms of Service and the privacy policy describe what 1.17 adds to community
  data, scoped "from version 1.17" so they stay true in the days before the App
  Store approves it. Terms section 5 now covers trail reports (answers to a few
  optional questions after a hike or a walk on a trail) as Community Content,
  shown to others only as combined counts once at least three walkers agree. The
  privacy policy gains rows for trail reports and trail nominations (what is sent,
  who can read it, the claim code and status record behind My contributions, that
  Delete my community data does not remove either, and the 12 month deletion), and
  its summary no longer says the only thing others ever see is content you publish,
  since a combined count is worked out from reports. "Trail suggestions" is now
  "trail nominations" so the old name is free for the later suggest-a-missing-trail
  feature. The agreement version (`CommunityTerms.version`) is not bumped: it is
  bumped once, with that later feature, so people agree once rather than twice in two
  releases; until then section 15 (continued use) is the only cover for the new
  trail reports licence sentence for people who agreed before. A lawyer still needs
  to read both pages.
- Wockett Staff counts each person once per reported item, keeping their
  first report, and at most two of a challenge owner's requests to delete per
  UTC day (the app allows one per local day, and a local day spans at most
  two UTC days, so a request the next morning, after a dismissal, still
  reopens the challenge). The app now names reports randomly, so a person
  reporting from a second device, or after a reinstall, leaves a second
  record that CloudKit used to refuse; without this, one account could
  inflate an item's count, or reopen an item it had already reported after a
  dismissal.

### Fixed
- Wockett Staff: Feature and Suspend always failed with "Unknown length:
  undefined" since they were added (#178, #180), so no trail could be
  featured and no account suspended from the dashboard. The dialogs read
  their "length" choice as `form.elements.length`, which is the number of
  controls in the form. Found while running the new Feature step against a
  fake CloudKit; both now work there.
- On iOS 26, End on the minimised walk tile now asks to save or discard the
  walk. Before, it did nothing. The question was attached inside the tile, which
  sits in the tab bar's bottom accessory, and iOS 26.5 never shows a dialog
  from there (iOS 27 does). It now comes from the app's root, so it appears on
  both. Found by the `testMiniTileSaveAndEndShowsTheSummary` smoke test, which
  failed on every CI run (iOS 26.5) and passed locally (iOS 27).
- A cycleway's "Shared with cyclists" / "Shared with walkers" line is no
  longer hidden by a stretch tagged `foot=destination` or `foot=permissive`.
  Those values still let walkers on, so they are not the map "saying
  otherwise"; only an explicit `foot=no` (or `foot=private`, as before)
  hides the line. They do not count toward the 80% of the trail that must
  say `yes` or `designated` either. Walnut Creek Trail in Raleigh had lost
  the line over 54 m of `foot=destination` in 14.5 km, and is the one North
  Carolina trail that gets it back. Wheelchair, lighting and every other
  fact are unchanged.
- Wockett Staff: featuring a nominated trail now tells each device that
  nominated it, not only each person's newest nomination. The dashboard
  counts one nomination per person per trail so that one account can't
  outvote everyone, and the Feature step reused that list. Each claim token
  belongs to the device that sent it, so once the app names nominations
  randomly (the contribution-status app release; until then a second
  device's nomination from the same account is refused), someone who
  nominated a trail from two devices would have been told on one and seen
  Sent on the other for good. Each person counts for at most 5 devices per
  trail, because anyone can create nominations with tokens of their
  choosing, and without a cap one account could make Feature write
  thousands of public records. The Feature confirm now counts nominations
  (from the same query Feature writes from, on both the Nominations and
  Featured tabs) and says a person's other devices are included; Unfeature
  and History count nominations too. Unfeature already withdrew every
  status of the trail and still does. Statuses still hold no token or
  nominator, so telling every device costs no privacy. The nomination queue
  still counts each person once. Comments that said CloudKit refuses a
  second walker report or nomination from one account are corrected: the
  app names walker reports randomly, and nominations from the
  contribution-status app release.
- Rides no longer show a step count on the live ride screen or in the day,
  Your Progress and pet sheets, and the Your Progress 7-day steps total leaves
  rides out. A ride's "steps" were only its distance divided by a walking
  stride (a 14 km ride read as 18,000 steps); the summary stopped showing them
  in the last change, and these screens now follow the same rule.

- Wockett Staff no longer prints the word "null" under some lists (an empty
  queue's hint, the "showing the newest" note) when there was nothing to show.
- A report of a post, route or challenge, and a challenge owner's request to
  delete one, is now saved under a random name. The name used to be worked
  out from the item and the reporter's account, both of which anyone can see,
  so anyone could work it out and use it to tell whether that account had
  reported the item. The phone now remembers
  what it has sent itself: reporting the same item again from it still says
  "You've already reported this", and asking to delete the same challenge
  twice in a day still says you've asked today, without saving a second
  record. A report from another device is saved, and the staff dashboard
  counts each person once per item. A save that fails for any reason now
  offers the email, rather than reading a name clash as "already reported".

### Internal
- The status vocabulary is mirrored from `docs/staff/contribution-status.js`
  and the status name from the dashboard's test vector; tests read both
  files. A Debug build checks that `ContributionStatus` exists in the CloudKit
  container before it saves a nomination with a claim token, so a test build
  can't add the field to Development before the schema is imported.
- Release: `TrailNomination.claimToken` and `ContributionStatus` must be
  deployed to CloudKit Production as a Console step before Start Build.
  Without the field, every nomination from a Release build is refused and the
  person sees the usual "check your connection" message (the log names the
  likely cause).
- "Staff dashboard tests" is now a required check on `main` (since 2026-10-15), with `.claude/app.json`, `CLAUDE.md` and `docs/ci.md` listing it. It guards the moderator dashboard, which acts on live CloudKit data, so a broken rule there (which reports group together, what gets snapshotted before a removal) should stop a merge rather than only show a red cross. `docs/ci.md` also listed three required checks when there were four; it now names all five.
- The Live Activity's paces come from one place, `NavigationSessionManager.liveActivityState`. Nine callers each recomputed the pace before, with two different distance thresholds, and four sent no pace at all after a restore, a head-back or the start of a trail.
- `RollingPace` and `SplitTracker` (`RunPacing.swift`) are plain values fed numbers, with 52 tests (`RunPacingTests`).
- The Community hub badge tests use a fresh UserDefaults suite. Badges read
  counters such as `wkt_manualEntries_count` from defaults, so leftover
  simulator state could change which badges counted and fail the suite.
- Trail pack builder 1.6.0 keeps what every piece of a trail says about the
  facts the trail card shows (path grade, surface quality, marking,
  wheelchair, lighting, walkers on cycleways, maintainer), as the share of
  the trail's length stating each value. Until now, when the builder joined
  several map pieces into one trail it kept only one piece's tags: a 216 m
  stretch of Lower Piney Trail graded "mountain" stood for all 1.8 km, and
  21.8 km of the Appalachian Trail read "hiking" from 0.9% of its length.
  The shares sit inside the existing tags, so apps already on phones ignore
  them and the pack format stays the same. The trail card starts reading
  them in a later change; no pack is republished by this one.
- `TrailFacts` (`Services/Trails/TrailFacts.swift`) turns a trail's pack rows into the facts as a plain function, with the 80% and 25% thresholds and all wording in one place, and its own tests (`TrailFactsTests`), including real rows read from the bundled North Carolina pack.
- Trail data standards (`scripts/trail-pack/STANDARDS.md`) now include the fact checks for builder 1.6.0's length shares, because a pack without them still shows a Trail facts card (the older per-section rule) and nothing on screen says the shares are missing. Adding or republishing a state now confirms builder 1.6.0 and `fact_shares=1` in the pack's meta, prints per state how many named trails the map data gives a fact (a ceiling: the card's rules show fewer), and checks two real cards on the simulator after the Development publish: one long trail merged from many ways, one with several graded sections. The page also records that the live states gain shares only when republished, that republishing waits for 1.17, the release that reads them, and that each Production publish needs Joe's go-ahead and a fresh cktool token. The per-state share of trails that would show a fact on the card has no tool yet; the page says what to write (a test that runs the app's own rules on a given pack) rather than a copy of the rules that would drift. No gate or threshold changed.
- The answer vocabulary is mirrored from `docs/staff/walker-facts.js`, and a
  test compares the two. A Debug build checks that `TrailFactReport` already
  exists in the CloudKit container before its first save, so a test build
  can't create the type with CloudKit's default, world-readable grants.
- `cloudkit/schema.ckdb` gains `TrailFactReport` (create: any signed-in
  user; read and write: Moderator; its creator is QUERYABLE, so one
  person's reports can be found) and `TrailFactSummary` (read: everyone;
  create and write: Moderator). Not yet in CloudKit: they need importing to
  Development and deploying to Production before the app version that writes
  reports ships. A test reads the schema file and fails if a report becomes
  readable by anyone but a moderator.
- `cloudkit/schema.ckdb` now lists the walk record's `CD_elevationData`,
  `CD_elevationData_ckAsset`, `CD_isHike` and `CD_unitSplitsData` fields. The
  file lacked them although Development already held three, so importing it
  (the release's first CloudKit step) would have tried to drop them.
  `cloudkit-schema-check.sh` passes on the file.
- Three contribution-status tests can no longer fail a correct build on a
  busy CI runner. Each had a one-minute time limit, and two waited for a
  held fetch by yielding the main actor in a loop. On CI a test's clock
  also counts the time it queues behind every other main-actor test, which
  is how the same limit failed the walker-report test twice (#252). The fake
  store now tells the test when the fetch is held, and the limits are
  five-minute hang guards.

## [1.16] - 2026-10-13

### Added
- Wockett Staff, a moderation dashboard at wockett.app/staff. Signed in with
  the moderator Apple ID, it lists reported posts, routes and challenges
  grouped by item (with the reasons, notes and a route's shape), removes an
  item for everyone or dismisses its reports, browses recent community
  content by author, counts the last 7 and 30 days of activity, and keeps a
  history of every action with a snapshot of what was removed. Until now a
  report was an email, and acting on it meant finding the raw record in
  CloudKit Console. It is a static page with no server and no secret:
  CloudKit's Moderator role decides what the signed-in Apple ID may do, and
  the snapshot is saved before anything is deleted. User-written text is
  only ever shown as text, never run as page code.
- A moderator can now suspend an account. While it is suspended, its posts,
  shared routes, challenges and leaderboard entries are hidden for everyone
  else, and it can't post, share a route, create or join a challenge, or give
  a Wockett: those say "Your community access is paused" (with the end date,
  unless it is permanent) and that walking and tracking still work. Removing
  one item at a time didn't stop someone who posted again a minute later.
  Suspensions are public `Suspension` records only a Moderator can write,
  holding just the account and when it ends; the reason stays in the
  Moderator-only history. Each phone refreshes the list before a community
  load (at most every 10 minutes, waiting no more than 3 seconds) and keeps
  it for offline use. Your own content is never hidden from you.
- Wockett Staff can suspend an account: "Suspend author" on any reported or
  browsed item asks for 7 days, 30 days or permanent, a reason and a note,
  and can also remove that account's posts, routes and challenges. A new
  Suspensions tab lists who is suspended, until when, and their items, with
  Lift. The history records every suspension and lift. As with removals,
  the history entry is written before anything changes, and taken back if
  the change fails. "Their items" only ever includes what the suspended
  account itself created, never another account using the same name.
- "Nominate this trail" on a named trail's details: walkers tell the Wockett
  team which trails are worth it, with an optional note. One nomination per
  person per trail; it carries the trail (its key, name, one point on it and
  its length) and nothing about the person beyond CloudKit's own creator
  reference, and only a moderator can read it.
- "Featured near you" at the top of the Trails list: trails the team
  features, with a short note on why, when they are within the list's
  10 miles. They also stay in "Trails near you". The list of features is
  fetched at most every 30 minutes, never holds the list up for more than
  3 seconds, and is kept for offline use.
- Wockett Staff has Nominations and Featured tabs. Nominations groups the
  trails people nominate in the app, most nominated first, with their notes
  and a link to the trail in Maps; Feature puts a trail under "Featured near
  you" for 30 days, 90 days or until unfeatured, with a note the app shows,
  and Dismiss clears it until it is nominated again. Featured lists what is
  featured, with Unfeature. History records each, written before the
  change and taken back if it fails. Who nominated a trail is never shown.
- You can delete your own shared routes, feed posts and challenge entries:
  long-press one and choose "Delete from Community". It asks first ("This
  removes it for everyone. Routes other people already saved stay with
  them.") and then removes the public record, so it is gone from every
  phone. Until now the only way was to email support@wockett.app. It is
  offered only on content your iCloud account created (the same check that
  hides Report on your own items), and it works even while your community
  access is paused. Wocketts other people gave a deleted item stay as their
  own records but are never shown.
- The Health screen, each walking-steadiness detail screen and the Sleep,
  Readiness and Calories details end with one line: "For general information, not medical advice. Wockett isn't a
  medical device." It came out of the liability review: the gait numbers
  (walking speed, step length, asymmetry, double support) read like
  clinical measures, and the screens should say plainly what they are. It
  is ordinary text VoiceOver reads, with nothing to dismiss.
- You can delete a challenge you created: long-press it and choose "Delete
  from Community". If nobody else has joined, it is deleted for everyone,
  with your entry. If others have joined, deleting it would take their
  progress with it, so you send the Wockett team a request instead ("Ask to
  delete this challenge?"); it appears in the staff dashboard's Reports
  queue as "Owner asked to delete it", where Remove for everyone deletes
  the challenge and every entry. Follows on from deleting your own routes,
  posts and entries.
- **Share a challenge.** A challenge's screen has a Share Challenge button
  that sends an invitation through the iOS share sheet (Messages, Mail,
  social apps): the challenge's name, its goal and length in plain words
  ("run 10 km in 7 days", "3 runs at 8:00/km pace or faster in 14 days"),
  and the challenge's link (see Challenge links). Until now the only way
  into a challenge was to come across it in the list, so a challenge could
  not be used to invite friends. Distance and pace use the sharer's units,
  and the message says "my" challenge only to the person who created it.
- **Challenge links.** A shared challenge now carries a link,
  `https://wockett.app/c/?id=…`, that opens the challenge in Wockett, or,
  for someone without the app, a page on wockett.app with the challenge's
  name and a Get Wockett button. Until now the invitation could only say
  "find it in Community → Challenges", which a friend installing the app
  for the first time had to remember. A challenge that has ended, was
  removed, or is hidden by a block opens the Challenges list with a
  message instead; no signal says so and offers Try Again, rather than
  calling the challenge gone. A second link opens its own challenge even
  while the first one's screen is still up. The page reads the name from
  the challenge itself, never from the link, so a link cannot make
  wockett.app show words of its own, and it shows no name for a suspended
  author's challenge, which the app hides too.
- wockett.app has a Help & Tips page (`help.html`, linked from the home page): getting started, walking your dog, challenges (including sharing one, marked as coming in the next update), making routes, quick tips, an FAQ and what's new. Every step names the buttons and screens as the app shows them, traced from the code, so people can find answers without writing in. Each step has screenshots of the app with the demo data (`docs/help/`), so people can match what they see; `docs/help/SCREENSHOTS.md`, which the site doesn't publish, says how to retake them. On a phone the screenshots sit two to a row, because one per row made each a full screen tall and pushed the step's instructions several screens down.
- A walk, run or ride now has a layout made for Apple Watch. Since watchOS 11
  the iPhone's Live Activity also appears in the paired Watch's Smart Stack,
  but Wockett had no layout for that size, so the watch showed only the
  Dynamic Island's icon and distance under the app's name. It now shows the
  walk itself: the activity, distance,
  the running time (frozen while paused), pace or speed for a ride, and a
  Pause/Resume button. Ending stays a hold-to-finish on the phone, where a
  stray tap can't end the walk. The phone still does all the tracking; this
  is the first step of the Apple Watch plan and needs no Watch app.
- Both Share Route buttons now warn that a route which starts or ends at
  home shows where you live, and offer **Hide start and finish**. It is off
  until you turn it on, and Wockett remembers your choice for the next
  share. Anyone can read a shared route, and most walks start at home, but
  many shared routes start at a trailhead or a park, so hiding is a choice
  rather than forced on every route. With it on, everything within at least
  200 m of the start and finish is left off. The hidden area is a circle
  whose centre is moved 50-150 m in a random direction by a private offset
  made once for you and kept in your own iCloud, so it is the same on all
  your devices; without it, a few loops from the same door would point
  straight at it. If iCloud can't be reached, a hidden share waits rather
  than making a different offset on this phone, with a Try again button.
  A route that would have
  less than 400 m (or a quarter of it) left can't be shared hidden, and a
  hidden loop is published as an open route so no app draws the missing
  ends back in. This hides the door, not the neighbourhood.
- Settings > Community > Delete my community data removes everything your
  iCloud account shared in Community in one go: shared routes, achievement
  posts, challenge entries, challenges only you are in, your likes and
  Wocketts, and your community name. It asks once, shows what it is
  deleting, and says plainly per kind what was deleted and what failed.
  Until now routes, posts, entries and challenges went one at a time, and
  your name and votes could only go by email (audit 2026-10-12, finding
  15). A challenge other people joined is not deleted, since that would
  take their progress: the Wockett team is asked to remove it, as with
  Delete on the challenge itself. Reports and trail suggestions you sent
  can't be deleted from the app (only the Wockett team can read them), so
  the screen says so and offers an email that carries the account ID a
  moderator needs. Your walks, pets and routes are not touched.
- Settings > Community > Blocked people lists everyone you blocked, with
  Unblock. There was no way to unblock before.
- Settings → About has a Terms of Service row next to the Privacy Policy.
- Before your first community action (sharing a route, posting an
  achievement, creating, joining or syncing a challenge, liking a post or
  giving a route a Wockett), Wockett shows a short sheet: what you share is
  public and under your community name, a shared route can show where it
  starts and finishes, the content rules, and links to the Terms and the
  Privacy Policy. Agree carries on with what you tapped; Cancel leaves it
  undone. The agreement is stored on the phone only and is not asked again
  until the Terms version changes. Why: the Terms were never shown or agreed
  to in the app, so a user whose content was removed could say they never saw
  the rules or the content licence, and App Review looks for agreement to
  terms where users publish content (2026-10-12 audit, finding 6). Reporting
  and blocking need no agreement.

### Changed
- Reporting a post, shared route or challenge now asks why (spam, offensive,
  unsafe, personal info or something else, with an optional note) and sends
  the report straight to the Wockett team as a private CloudKit record, instead
  of opening an email the reporter had to send. Reports used to depend on the
  reporter finishing that email, and each one had to be found by hand in
  CloudKit Console; as records, the new staff dashboard can list them by item
  and act on them. Only a Moderator can read a report, and it carries nothing
  about the reporter beyond CloudKit's own creator reference. If the report
  can't be saved (signed out of iCloud, offline, any CloudKit error), the sheet
  offers the old email, prefilled with the reason and note, so a report still
  always reaches us. A reported item stays hidden even if Wockett is closed
  while the reporter is in Mail. Report is no longer offered on your own posts, routes
  or challenges: it could only hide them from you for good.
- The grey used for secondary text (`earthMuted`) is slightly darker in light
  mode, everywhere it appears: footnotes, captions, status chips, icons,
  calendar and chart labels, the widget and the Live Activity. Directly on the
  page background it measured 4.46:1, just under the 4.5:1 that WCAG AA asks
  of normal-size text, so footnotes like the gait "Measured by iPhone
  sensors…" line and the Health disclaimer were marginally too faint. On the
  grey status chips it was 4.19:1. It is now 4.94:1 on the page, 5.43:1 on a
  card and 4.63:1 on a chip. Dark mode is unchanged (6.90:1 on the page).
- The Terms of Service (§5) and the privacy policy now describe community
  content as it works since in-app deletion and in-app reports: you delete
  your own routes, posts and challenge entries in the app (a challenge
  others have joined goes to the team as a request), and a report reaches
  Scoops Dev as a private record only moderators can read, holding the
  item, its author's display name, an excerpt, the reason and any note,
  with email as the fallback. The Terms also say an account's community
  access can be suspended. Both pages still said removal and reports went
  by email and that a report "is not sent to us", which stopped being true
  with those features; a policy that understates what is sent is the kind
  a review or a user can hold against us.
- Wockett asks for each permission when you use what it is for, not all at
  once on first launch. A new user used to see three system prompts in the
  first seconds: Motion & Fitness (for a small Home banner), a Health sheet of
  about sixteen switches, and Location (for the Home weather chip). That read
  as an app grabbing data before showing anything. Now:
  - **Motion & Fitness** is asked when you start your first walk, run or
    ride, where it tells moving from driving and resumes a paused session, or when you turn on
    the untracked-walk nudge, which needs it in the background.
  - **Health** at first launch asks only for steps and distance, and to save
    your walks. Sleep, heart rate, HRV, calories, floors and the four gait
    measures are asked from the Health tab, behind a card that says what is
    read and why, when you tap **Connect Apple Health**. Anyone already asked
    sees the Health tab exactly as before.
  - **Location** is asked when you start a walk, run or ride, or when you tap Home's
    **Weather** chip, whichever comes first. Routes asks as it always has.
    Home no longer shows "Location off" before you were ever asked.
- A future day's **Remind me** in Health's calendar sets a Wockett walk
  reminder (a notification at 8 AM, listed and deletable in Settings) instead
  of adding an item to the Reminders app. Adding one item needed full access
  to every reminder you have, and walk reminders have been notifications
  everywhere else since 1.11. Wockett no longer asks for Reminders access at
  all.
- wockett.app's home page now links to the App Store and to support, and
  describes the app as it is in 1.14: loops from your door sized to your
  step goal or a spare 20, 30 or 45 minutes, a daily goal for every pet,
  trails (North Carolina for now), walk, run, ride or indoor, and step
  challenges. The page had no way to get the app and still described an
  older version (the 2026-10-12 design audit, finding 4). Every feature line
  is taken from the live App Store description.
- The privacy policy and Terms of Service now describe the live 1.14 app,
  not the next build. They had said you can delete your own community posts
  in the app and that a report reaches Scoops Dev; neither is in 1.14, so
  those sentences now say "from version 1.15" (an emailed report) or "from
  version 1.16" (in-app deletion, in-app reports). Terms section 6 is
  tips-only: Wockett Pro has no way to buy it and tips are consumable, so
  "Restore Purchases" pointed at nothing. The policy now says that a step
  challenge entry publishes your Apple Health step total, that weather is
  fetched for an exact location rather than an approximate one, and adds the
  data it was missing: motion, calendar (only to delete old reminders), the
  per-install identifier saved on challenge entries, and the copy kept when
  a moderator removes an item. From the 2026-10-12 security audit (findings
  3, 14 and 22). A lawyer still needs to read both pages.
- The privacy policy describes what 1.16 changes about community content:
  a shared route is published without its first and last 200 m, a step
  challenge total comes from walks recorded in Wockett rather than Apple
  Health, and challenge entries no longer carry a per-install device
  identifier (an older entry loses it when next synced). The 1.14 and 1.15
  behaviour is still described for those versions, which are what people on
  the App Store have today. From the 2026-10-12 security audit (findings 1,
  2, 3 and 22). A lawyer still needs to read the page.
- Step challenges count the steps of walks and runs recorded in Wockett since
  the challenge began, the way distance and pace challenges already count
  Wockett's own walks, instead of the step total from Apple Health. A
  challenge entry is public, and publishing a Health figure contradicted the
  privacy policy and Apple's rule against health data in iCloud (2026-10-12
  audit, finding 2). Rides never count toward steps, and a step challenge no
  longer carries a leftover activity choice from the create sheet, which
  never offers one for steps. Each challenge's sync
  button now says where its total comes from and that it is public.
- Challenge entries no longer publish a per-install device identifier, which
  let anyone link one install's entries across challenges (audit finding 22).
  The field holds the same placeholder on every install, because 1.14 and
  1.15 skip an entry without it,
  and an existing entry of yours loses its old value the next time you sync
  it. Your own entry is recognised by your iCloud account instead, as every
  other kind of community content already is.
- wockett.app (home, Help, Privacy Policy, Terms of Service and the challenge
  link page) uses the app icon's colours: forest green, cream and waypoint
  orange, copied exactly from `DesignSystem.swift`, the same palette
  scoopsdevstudios.com now uses. The pages had drifted into three looks
  (black with Apple blue, plain white, and a green button on the challenge
  page); they now share one stylesheet, `docs/assets/site.css`, the same
  footer and the same cream button, so a colour changes in one place. Every
  text colour clears WCAG AA contrast; the bright orange stays decorative
  because it is too low-contrast for text on the green. Page wording is
  unchanged. The staff moderation tool keeps its own styles.
- Every wockett.app page has the icon's contour lines across its top, the
  same texture as scoopsdevstudios.com's header, so the site carries the
  icon's map look and not just its colours. The lines fade into the
  background within the first screen, so they never sit behind the Privacy
  Policy, Terms or Help text.
- Every wockett.app page shows the Wockett app icon: large above the title
  on Home and Help, and small beside "Wockett" as the link home on the
  Privacy Policy, Terms and challenge pages. It is also each page's browser
  tab icon and the icon iPhone uses when someone adds the site to their
  Home Screen; until now the site had none, so browsers showed a blank
  page icon. The images are resized from the app's own icon file, so they
  match what people see on their phone.
- A shared route publishes the path it follows (the recording, or the
  walking directions for a planned route), drawn every 10 m, never the few
  points it was planned from: a suggested loop's points are corners around
  where it was planned. Other phones follow it as a recorded line. The
  published distance is the length of what is published; a saved
  multi-lap suggestion used to publish every lap's distance for one lap.
  A route too long for one shared record (over about 120 km) is refused
  with a message instead of failing to save. In My Routes the button waits until the route's directions have loaded,
  and says so if they couldn't be.
- The privacy policy now describes how 1.16 actually shares a route. Hiding
  the start and finish is a choice, off unless you turn it on, so the policy
  no longer says every shared route is trimmed. It now says a route is
  published as drawn unless you turn on Hide start and finish, and that with
  it on the start and finish are hidden inside a privacy area of at least
  200 m whose centre is moved by a private random offset unique to you, kept
  in your own iCloud and never published. A lawyer still needs to read the
  page.
- Blocks now sync through your private iCloud, so the people you blocked
  stay blocked after a reinstall and on your other devices. They lived only
  on the phone before. Blocks made on this phone move over on first launch.
  Two devices' lists are merged person by person, with the newer change
  winning, so a block made on one appears on the other and an unblock is not
  undone by an older block elsewhere.
- The privacy policy describes two 1.16 changes to community data: your
  block list is also kept in your private iCloud database, so it survives a
  reinstall and follows you to your other devices (Scoops Dev cannot read
  it), and Settings > Community > Delete my community data removes
  everything you published at once, except reports and trail suggestions,
  which only moderators can read and which go by email. It also says, for
  1.14 and 1.15, that blocks were kept only on the device. From the
  2026-10-12 security audit, finding 15. Retention periods are still for Joe
  and the lawyer to decide.
- Settings has a large title like Health and Community, so the heading no longer
  changes size when you move between tabs.
- Cancel on the Add Walk Reminder sheet is grey like Cancel on every other sheet
  (it was the only green one).
- Every activity ends on the same full-screen summary, and any past activity
  can open it again. An indoor walk used to end on a half sheet with three
  tiles and no Share or records, a walk ended from the mini tile showed
  nothing, and history only had a notes sheet; now indoor walks, mini-tile
  ends and a guided route finished while minimised all show the summary, and
  tapping a row in Activity History opens it with its route map, the records
  it set at the time, and Share. Activities with no route (indoor, logged by
  hand, saved untracked walks) show no map rather than an empty one, and
  their share card drops the Map option. Joe's decision, 2026-10-13 (design
  audit finding 22).
- The summary shows the figures that make sense for the activity: a ride
  shows speed and no step count (it used to claim about 1,300 steps per
  kilometre ridden), and an indoor walk shows steps, time, cadence and an
  estimated distance, never a pace worked out from that estimate, on the summary or on the live
  indoor screen, whose Distance now says "Est. distance". The share
  card and its caption follow the same rules ("Just rode…", "Just walked
  4,000 steps indoors…").
- Personal records are kept per activity: Longest walk, run or ride and
  Fastest pace (a ride's is a speed) compare only with the same activity, so
  a first ride no longer announces a "Longest Walk". Indoor walks set Most
  steps and Longest indoor walk (by time), and no distance or pace record,
  because without GPS their distance is only steps times a stride.
- An indoor walk of 100 steps or fewer that is not saved no longer leaves its
  pets' credit entries in Activity History on its own: they are saved with
  the walk.

### Fixed
- The 13-mile and 62-mile distance challenges no longer read "12 mi" and
  "61 mi". The options are stored as 20,921 m and 99,779 m, a hair under 13
  and 62 miles, and the goal text cut the fraction off instead of rounding it,
  so the goal, progress and leaderboard all showed one mile less. Goals now
  round to the nearest mile or kilometre. Progress still rounds down until the
  goal is reached, so 12.6 of 13 miles reads "12 mi / 13 mi" rather than
  looking finished early, the same rule as the percentages. A distance just
  under ten (9.96 mi) now reads "10 mi" rather than "10.0 mi".
- A challenge you create now appears in the Challenges list as soon as the
  New Challenge sheet closes. The list reloaded straight away, but iCloud's
  search takes a few seconds to include a new challenge, so it showed only
  after leaving the screen and coming back (found testing challenge links,
  2026-10-12). The list now keeps the one you just made until iCloud's
  answer includes it.
- Tapping Done on a walk's summary could close the app (seen once on
  2026-10-12, after "Save as Custom Route" on a free walk with a pet in the
  crew). The walk screen read its walk and route from the store with a
  force-unwrap, on the belief that its `body` always checked the store
  first. SwiftUI can update one row of a list on its own, without running
  `body` again: a crew-row pet button was updated after Done had cleared the
  store, read the route that was no longer there, and trapped. The walk is
  saved before the summary appears, so the crash lost the app, not the walk.
  The screen now gets the walk and route as values, handed in only while
  both exist, so there is no unwrap left to fail.
- Choosing Distance when creating a challenge in US units now highlights
  "6 mi" instead of showing five options with none selected. The default was
  10,000 m in every locale, which is "10 km" in metric but matches none of the
  mile options (3, 6, 13, 26, 62), so tapping Create without picking made a
  6.2-mile challenge the user never chose and could not see selected. The
  default now comes from the option list itself, so it is always one of the
  choices shown; metric still starts on 10 km.
- Ending a guided walk from the Live Activity while its screen is open now
  takes you back to Home. Until now the walk was saved, but the walk screen
  then started a new free walk in its place, with its own timer, Live
  Activity and Health workout, so the person was still "walking". The walk
  screen only remembered having a session if it had started a free walk
  itself; a guided walk, or any walk reopened from the mini tile, looked to
  it like a screen that had not started yet. It now remembers any session it
  has shown, and Home also closes the walk screen whenever the walk ends. A
  UI test presses the real Live Activity End button and fails on the old
  code.
- Locking the phone during a walk, run or ride no longer switches off the
  driving check and auto-resume. Both read Core Motion's activity updates,
  and Home stopped those updates whenever the app went to the background, to
  save battery, with no exception for a session in progress. A session spends
  most of its time in a pocket, so a walk that auto-paused at a coffee stop
  stayed paused after you set off again unless you opened the app, and a
  drive in the middle of a walk was only caught from GPS speed. Updates now
  keep running in the background while a session is on, and stop as before
  once it ends.
- Someone you blocked no longer appears on your challenge leaderboards. Block
  already hid their posts, routes and challenges everywhere else, but the
  leaderboard only filtered out suspended accounts and deleted entries, so a
  blocked person's name and steps stayed on any challenge you shared. As with
  everything Block hides, it only changes what you see: your place on the
  board can move up by the blocked people who were ahead of you, and they
  still see the full board. Your own entry is never hidden.
- US walkers now see miles in four places that were fixed to kilometres: the
  Fastest Pace personal record, the indoor walk's pace tile, the elevation
  chart's distance axis, and the milestone markers on the navigation map
  (now one per mile, matching the spoken cues). The release is US and Canada
  only, so a per-km pace beside miles everywhere else read as a bug. Both
  pace strings use the app's existing pace formatter, so they read `9:39/mi`
  like every other pace instead of `6'00"/km`; in Canada they now read
  `6:00/km` for the same reason. Elevation stays in metres.
- Posting a route from a route card while community access is paused no longer
  leaves the Post button spinning: the sheet shows the message and lets you
  close it.
- A shared route is only opened when it has no more points than the app
  ever publishes (12,000, the cap `SharedRouteTrim` applies when sharing),
  and any point that is not a real coordinate is dropped. Anyone with an
  iCloud account can write a public route record, so a crafted one with
  millions of points could otherwise slow or hang a walk that started it.
- Trail data credits and a map result's "Visit Website" open only `http`
  and `https` links. A tampered trail pack or map entry could otherwise make
  a tap start a call (`tel:`), a text (`sms:`) or open another app.
  (2026-10-12 security audit, finding 21.)
- Hiding a shared route's start and finish gives the same path every time.
  It measured distances with `CLLocation.distance(from:)`, which keeps one
  process-wide cache of the scale at a latitude and reuses it for any point
  within 0.005° of it, so its answer depended on whatever distance any other
  part of the app had measured last. The share preview and the record
  `CommunityRouteService` publishes are trimmed separately, and could differ
  by centimetres, or by a whole point where the 10 m spacing or a privacy
  zone's edge fell between the two answers. `SharedRouteTrim.distance` is
  now its own WGS 84 calculation, within 0.1 mm of an exact geodesic up to
  1 km. Found when `SharedRouteTrimTests/publicRecord()` failed in CI on
  2026-10-13 with every published point 1-3 cm from a direct trim of the
  same route, because tests running alongside it moved that cache.
- Nothing reaches the community without agreement to the current Terms of
  Service, even if a screen forgets to ask. Until now the agreement was only
  checked by the sheet each screen shows before its community action, so a
  button wired around that sheet would have published without agreement, and
  no test would have noticed (a test audit of #222 found exactly that gap).
  The check every public write already passes through on its way to CloudKit,
  the one that refuses suspended accounts, now also refuses one that hasn't
  agreed, and says so. It covers creating and joining challenges, posting
  achievements, sharing routes, likes and Wocketts. Trail nominations are
  left out on purpose: only moderators ever read them, and the Terms sheet
  is about what everyone can see.
- At the largest text sizes the Health and Home screens no longer break. The
  Home step ring showed "0..." instead of "0%", the Health weekly strip wrapped
  its dates ("1" over "0") and cut weekdays to "T...", the Sleep, Readiness and
  Active cal labels were cut off, and the month calendar's cells overlapped each
  other. These screens use fixed-size layouts, so their text now stops growing at
  the largest ordinary size (a new `wktDense` font) instead of overflowing. This
  covers the weekly strip and month calendar (including their chart labels), the
  Home ring and the Health metric row.
- Future days in the month calendar are easier to read: their dates and goal
  labels were drawn at half strength, which is faint enough to be unreadable. They
  now use the same grey as future days in the weekly strip.
- Walks with your pets now count toward personal records. Since 1.7 a walk
  with a pet on it could never set Longest walk or Fastest pace, so for most
  people in a dog-walking app records never appeared (and nor did the
  rating prompt that follows one). A rule from 1.6, meant to skip each pet's
  own credit entry, kept matching the person's walk once 1.7 put the pets on
  it. Those per-pet entries (an indoor walk still saves one per pet) still
  never set or block a record.

### Internal
- Tests: "Two writes at once share one claim" no longer depends on how fast the machine is. It failed on GitHub Actions on 2026-10-10 (PR #175, which doesn't touch community names) after hitting its 1-minute time limit. The test yielded the main actor a fixed 10,000 times before letting the held claim go, and every one of those yields waits behind every other main-actor test Swift Testing is running at the same moment. It now waits for what it needs: the first write held at the store, then the second write started, which, everything being on the main actor, means it has already joined the claim in flight. Each wait is capped in main-actor turns, so a broken claim fails instead of hanging. The time limit is gone, as in the vote tests (#171), because it also counts the time spent queued. It also now checks that the account was looked up once: one claim ran, not one per write. With sharing removed from the service on purpose, that check and the existing one-claim check each failed in 20 of 20 runs.
- `cloudkit/schema.ckdb` is the public database schema as CloudKit exports it,
  now kept in the repo. It adds the `Moderator` role, the `CommunityReport` and
  `ModerationAction` record types, Moderator read/write on the community types
  (so a moderator can remove anyone's item), and the creation-time and
  record-ID indexes the dashboard sorts and looks up by. Imported into
  Development on 2026-10-10; Joe deploys it to Production.
- `node --test tests/staff/*.test.mjs` covers the dashboard's rules, run in CI as
  "Staff dashboard tests" on the Linux runner. Each rule was break-checked.
- Wockett Staff has its CloudKit JS API tokens (Development and Production),
  so wockett.app/staff can sign in. They are public by design: a CloudKit JS
  token only names the container and environment, and works only from its
  allowed origins.
- `cloudkit/schema.ckdb` adds the `Suspension` record type (READ for
  everyone; READ, CREATE, WRITE for Moderator). Imported into Development on
  2026-10-10; deploy to Production before a build with this ships.
- `cloudkit/schema.ckdb` adds `TrailNomination` (create: any signed-in
  user; read and write: Moderator) and `FeaturedTrail` (read: everyone;
  write: Moderator). Imported into Development on 2026-10-10.
- The Trails UI smoke test waits for the trail's directions button instead
  of checking it the instant the detail opens. It failed on CI with no
  change to the screen (a docs-only commit on main, then PR 181).
- Two tests no longer fail on a slow CI machine. The featured-trails
  deadline test dropped its one-minute time limit (it counted time queued
  behind other tests) and now fails by itself if the deadline is removed;
  the Health disclaimer UI test waits 30 seconds for the Health screen, like
  the other tabs. Both failed on PR 186 with no change to the code they test.
- The suspension and featured-trail "slow fetch still lands" tests wait for
  the events themselves (the fetch being held, then finishing) instead of
  polling with yields, which lost the race on a loaded CI machine (PR 186).
  Both services gain `fetchInFlight()`, used only by these tests.
- `TrailNominationSubmission.submit` no longer builds a warning. The app's
  code runs on the main actor by default, and a default argument is
  evaluated in the caller's context, so two of its defaults touched the main
  actor from a nonisolated one (Swift 6 makes both errors): the CloudKit
  store's initializer and the `deadline` constant. The nomination sheet now
  owns the store and passes it in, the way the report sheet already does,
  and `deadline` is `nonisolated`, like the other constants used that way.
- Wockett's App Store link is one constant (`AppStoreLink`), used by the
  challenge invitation, the activity share card and Settings' Write a
  Review, instead of three hand-copied strings that could drift apart.
- Associated Domains (`applinks:wockett.app`) and
  `docs/.well-known/apple-app-site-association` for `/c/` paths only. The
  link's id is checked by the same rule in the app (`ChallengeLink`) and the
  page (`docs/c/link.js`), and the page's rules run in CI with the staff
  dashboard's Node tests.
- The featured-trails deadline test no longer fails on a slow CI machine. Its
  one-minute hang guard counted time spent queued behind other tests, and on
  PR 196 it fired on a correct build while every deadline test took over two
  minutes. The deadline itself was already driven without waiting, so the
  guard only has to tell a hang from a slow machine; it is now five minutes.
  Removing the deadline from the code still turns the test red.
- The suspension "slow fetch still lands" test now fails instead of hanging if
  the suspension list's deadline is ever removed. It waited on the load
  directly, so a missing deadline would have stalled the unit-test job until
  its 45-minute timeout with no failure to read. It gets the same five-minute
  guard as its featured-trails twin, long enough not to fire on a slow CI
  machine.
- The staff dashboard (`docs/staff/`) refuses to run inside another site's
  frame and tries to break out to its own tab. GitHub Pages cannot send the
  header that forbids framing, so a hostile page could otherwise load the
  dashboard invisibly and trick a signed-in moderator into clicking Remove
  or Suspend (2026-10-12 security audit, finding 30). A Content-Security-Policy
  meta tag was left out: browsers ignore `frame-ancestors` in a meta tag, and
  a wider policy risks breaking Apple sign-in.
- Deleted code nothing called, found by the 2026-10-12 audit and re-checked
  with `git grep -w` across the app, widget and both test targets:
  `RouteMapView` (a near-copy of the live navigation map, so a fix could land
  in the wrong one), `RouteFeedbackStore` and its three types (holding the
  repo's only TODO), five TipKit tips that no view ever showed plus the
  `Tips.configure` call that served only them, four sheet wrappers kept "so
  existing callers compile" after their callers had gone (`BadgesView`,
  `ChallengesView`, `AchievementFeedView`, `GaitMetricDetailSheet`), the
  `RouteFinderView` wrapper, `POIEmojiLoader` and `CornerFoldShape`. About
  450 lines that every session read and reasoned about.
- `CLAUDE.md` gave about 164 raw `.font(.system(size:))` sites; there are 27,
  so the migration is nearly done rather than barely started.
- The critic now checks every PR for a Restore button or `AppStore.sync`
  offered for consumable tips, the reason 1.14 was rejected under 3.1.1.
- Ending a walk is now tested for the two steps users would notice first if
  they broke: the Health workout and the Live Activity. A saved walk finishes
  its workout once, a discarded one throws it away once, and the Live Activity
  ends once either way, even if a second path tries to end the walk again.
  Before this, deleting those lines left every test green (checked on
  2026-10-13), and those were the steps that went missing when seven screens
  each ended walks their own way. The Live Activity and the workout writer
  now sit behind two small protocols so a test can count the calls; the app
  still uses the same objects as before.
- Three CI failures on correct builds are gone. A UI test's tab tap could be
  swallowed when a system alert (a location prompt) arrived at the same
  moment: XCTest answered the alert, lost the tap, and the test timed out
  waiting for a screen it never opened. That was every failure of the Health
  disclaimer test (6) and some of the Live Activity test's. Tabs are now
  selected through one helper that taps again only when an alert took the
  tap; a tab that ignores a tap with nothing in the way still fails.
  The Pro entitlement test's 30 s wait is a five-minute hang guard, because
  on a loaded runner the wait counts every other test queued ahead of it.
  The community-name tests listened for iCloud account changes on the
  app-wide notification centre, where the system itself posts one while the
  simulator settles; a name claim held open in a test was then dropped as
  "account changed". Each test now has its own notification centre.
- The Live Activity UI test is skipped on GitHub's runner only, where driving
  Notification Centre is unreliable (it failed 6 of 15 UI jobs, passing the
  other 9); it still runs locally. The UI job sets `TEST_RUNNER_WOCKETT_CI` for this.
- Every community service a unit test builds (votes, moderation, suspension,
  blocks, reports, deletion, challenge links and the share-privacy offset) now
  listens on its own `NotificationCenter`, as `CommunityNamesTests` has since
  #213. The test host is the app, and the system posts `.CKAccountChanged` on
  `.default` when the simulator's iCloud state settles; a service listening
  there forgets its cached user or account mid-test, which is how
  `concurrentWritesShareClaim` flaked on CI. `SharePrivacyOffsetStore` gains
  the same `notifications:` parameter the other services have, defaulting to
  `.default`, so the app behaves exactly as before. Checked by posting
  `.CKAccountChanged` on `.default` between two votes in `voteSaves`: red
  (two user lookups) with the service on `.default`, green with its own centre.
- `cloudkit/schema.ckdb`: new private type `CommunityBlockList` (one
  `entries` string), and `___createdBy` QUERYABLE on `SharedRoute`,
  `WocketAchievement`, `ChallengeEntry`, `Challenge` and `CommunityVote`,
  which the delete needs to find your records. Imported to Development;
  Production needs a deploy before 1.16. Until then the delete still removes
  what the phone remembers creating and reports the rest as not found.
- CLAUDE.md notes that `CLLocation.distance(from:)` depends on distances measured earlier in the process, and why `SharedRouteTrim` keeps its own distance (#224).
- The Terms gate's tests now fail when the gate is wired wrong, not only when
  its logic is. A test audit of #222 found four broken versions that stayed
  green: Agree calling Cancel, a Terms sheet that never presents (every
  community button a dead tap), a sheet on a different view in the same file
  as the gate, and an action run outside the gate. The source scan now
  counts gates and sheets per type rather than per file; the sheet's two
  buttons are `Binding` helpers with unit tests; and a new UI smoke test
  creates a challenge with the Terms not agreed to, checks Cancel leaves the
  form untouched and Agree runs the save. That one name is over the length
  limit, so the save stops before CloudKit and the test runs offline. An
  action run outside the gate on some other screen is still not caught.

## [1.15] - 2026-10-09

### Added
- Health → Insights: weekly and monthly trends from the walks, runs and rides recorded in Wockett, the first piece of the Premium bundle Joe approved on 2026-10-08. Free, as decided on 2026-09-15 ("a user's own week is their own data"): the period's distance, compared with the same stretch of last week or month (Wednesday noon against last Wednesday noon, so a week in progress is not always "down"), a day-by-day chart, and activities, active time, estimated steps and active days. The depth that `ProFeature.advancedAnalytics` will gate: the last 8 weeks or 6 months, the walk/run/ride mix, the busiest weekday and usual time, and each pet's distance and walks. Pro gating is still off, so everyone sees all of it until the paywall ships. Weeks follow the person's calendar (Sunday in the US), sessions flagged as possible driving are left out, and the numbers come from session history, so they match Activity History and work without Health access.
- Settings → Support → **Rate Wockett**, which opens the App Store's write-a-review page for Wockett. The system rating prompt added in 1.14 only appears when iOS allows it (at most three times a year, never in TestFlight), and with four ratings on the listing, a way to rate that is always there matters. Checked with a UI test that finds the row and confirms tapping it hands the review link to the system; the simulator has no App Store, so the final hop to the review page needs a phone (on the next QA card).
- Trail regions for Florida (probe: Orlando), Alabama (Birmingham), Kentucky (Louisville), West Virginia (Charleston) and Maryland (Baltimore) in `tools/regions.json`, so `make_region.sh` can build them. All five passed the release gates on 2026-10-08 with builder 1.3.2: Florida 70,546 trails (23 MB), Alabama 24,641, Kentucky 15,293, West Virginia 15,682, Maryland 19,632.

### Changed
- The launch splash is the app icon come to life: the icon's forest green with its contour lines, and the icon's W drawing itself — the cream road and its dashed centre line along the line, the two orange waypoints settling onto the road as the drawing reaches them, and the rounded arrowhead last. Joe, 2026-10-08: the splash's W ("a thin dashed line with the dots sitting low like saggy rain pillows") did not match the icon. The W is now traced from the 1024 px icon (road 100 px with a 3 px edge, corner radii 57/48/62, waypoints on the centre line, arrowhead corners measured) into one shared `WockettMarkView`, so the splash and the App Store artwork draw the same mark; the contour lines come from `ContourLinesView`, a fixed procedural terrain traced with marching squares (3 ms in a release build). The launch screen (`LaunchBackground`) is the same forest green, so launch → splash is seamless; the splash fades into Home. The icon's palette is in `DesignSystem.swift` as `brandForest`, `brandRoad`, `brandContour`, `brandDash` and `brandWaypoint`, fixed in light and dark. With Reduce Motion on, the W appears already drawn. Checked from simulator recordings.
- The tip jar no longer promises future paid features to big tippers. It said "If Wockett ever adds paid features, supporters who've tipped roughly the Big Supporter amount in total will get them at no charge", and after a Big Supporter-sized tip the thank-you and status card repeated it. Joe dropped that promise on 2026-10-06 when premium features became a real plan; no one had tipped, so no one is owed it. The footer now reads "Every tip goes toward what Wockett costs to run. Thank you." Tips are still recorded (`SupporterLedger`); whether a big tipper still gets Pro when it launches (`hasEarnedPro`) is left for the premium launch to decide, and Pro is switched off until then.
- Trail pack builder 1.3.2, from building Florida, Alabama, Kentucky, West Virginia and Maryland (2026-10-08):
  - A military installation's name on the ways inside it is not a trail name. Eglin Air Force Base was 193 tracks, 369 km, listed as one trail; most carry no access tag, so the name is the only signal. Such ways are kept as unnamed paths, since parts of some bases are open with a permit.
  - Ways tagged `access=military` are dropped, as `private` and `no` already are.
  - A name with no letter or digit ("???", 29 trails across the batch) counts as unnamed.
  - More descriptions count as unnamed: "Multi-Modal Path" (86 pieces in one Florida county, and misspelt "Multi-Model Path" in the next), "Tunnel", "Farm Road", "Forest Road", "National Forest Road", "Power Line Road", "Tram Road".
  - 1 new builder test; removing the installation rule or the no-letters rule each turns it red.
- Trail pack builder 1.4.0 decides which ways are worth listing. Measured over 1,563 towns in the ten published states (2026-10-08), 50-77% of a town's Trails list was unnamed paths or dirt roads, and 80% of the long unnamed rows were `highway=track`: farm, logging and forest roads, much of it on private land OSM does not mark private. Joe's rules, 2026-10-08:
  - An unnamed dirt road is left out unless the map says it is open (foot, bicycle, horse or access yes/permissive/designated), or it comes within 100 m of an official trailhead (`highway=trailhead`, now exported by `make_region.sh`).
  - A dirt road with a street name ("Tranquil Drive Southeast", "Holly", "Holly Way") is left out on the same terms. One with a trail-like name ("Bear Creek Trail") stays: dirt roads can be trails.
  - A bike path is walkable unless it says `foot=no`. The old default marked every `highway=cycleway` without a foot tag as closed to walkers: about 2,600 rail trails and greenways across the ten packs, Florence's Rail Trail among them. A bike-only path stays in the pack for Ride.
  - A way closed to both walking and riding is left out.
  - Effect on the rebuilt packs: Virginia 91,214 rows to 20,320, North Carolina 34,422 to 17,253, the bundled NC pack 8,407 to 6,373; every state still passes its gates.
  - 5 new builder tests. Removing each rule (dirt roads, the trailhead exemption, "way" as a street word, the bike-path default, the closed-way rule) turned its test red.
- Trail pack builder 1.5.0, the second clean-up round, from the review lists the 1.4.0 builds printed (2026-10-09):
  - One trail, one name. Kentucky listed one trail as "Sheltowee Trace", "Sheltowee Trace Trail", "Sheltowee Trace #100" and "Sheltowee Trace Trail #100". Names that differ only by case, spacing or a trailing "Trail" (when two words remain) are now one trail's name. A trailing trail number stays part of the identity: "Loop #1" and "Loop #2", Florida's Beach Access #1 to #14 and Kentucky's Limestone #109 and its spurs #109A-D stay separate trails, never joined, even through an unnamed-number piece between them.
  - A trail's pieces carry one name: the spelling covering most of its length, counted over the original ways even after they are joined, and written properly ("High Falls Loop", not "HIgh Falls Loop"; "Croatan", not "croatan"; single-spaced; "Raider Camp Trail" over a 437 m "Raider Camp").
  - A connector named for what it reaches ("Beltline Access Line", 63 ways averaging 92 m in Atlanta) is unnamed. Names ending "Access Trail" keep their names: real trails carry them ("Hazel Creek Access Trail", 1.1 km).
  - A critic review caught the first version joining differently numbered trails (Florida's Beach Access #1-#4 relabelled "#0") before any of it was published; fixed, and each case checked in the rebuilt packs.
  - Coverage is unchanged in every state against the published baseline. The bundled North Carolina pack is rebuilt with it (6,354 rows).
  - 14 new builder tests; each rule, removed, turned one red. Two critic runs found the naming problems above in the packs before anything was published.
- Trails read more like trails and less like map data (pack builder 1.3.0, and the bundled North Carolina pack rebuilt with it). Joe, 2026-10-08: "I don't want there to be a bunch of trail segments for one trail listed as individual trails." Measured on the NC download pack (59,902 rows before), each rule with its own tests and a deliberate break that turned them red:
  - **Pieces of one trail across short gaps join.** Most pieces of a long trail did not touch — a bridge, boardwalk or road crossing between them is tagged as a different way — so end-to-end merging never saw them (of Neuse River Trail's piece ends, 22 sat within 50 m of the next piece and 2 within 1 m). Two ends of the same name now join when they are within 50 m, face each other, and the gap runs the way the trail is heading; never into a ring. 446 joins statewide; Neuse River Trail 29 → 19 pieces.
  - **A trail carries straight on through a spur.** Where three or more pieces of one name meet, the two that continue nearly straight (under 45°, and at least 15° straighter than any other way there) join; a symmetric Y is a fork and is not guessed. 259 joins.
  - **Every piece of a named trail carries a trail key** (`trails.trail_key`: the region and the trail's smallest source ref), grouping the pieces the app groups (same name within 400 m), so the app can show a whole trail rather than the pieces near you. Additive column; the pack schema stays 1 and older apps read packs by column name.
  - **Generic names count as unnamed**: "Trail", "Service Road", "Connector", "Public Beach Access" and 30 other names that say what a path is, not which. 332 rows; they join the unnamed corridors or take a road's name instead.
  - **Unnamed stubs under 150 m are dropped** (loops kept; after road-derived names, so nothing that earned a name goes): 24,900 rows, most of the "38% of unnamed pieces under 100 m".
  - Result on the NC download pack: 59,902 → 34,422 rows, 19.1 → 12.6 MB; named trails in pieces 16% → 13%; pieces under 100 m 34% → 3%. The bundled named-only pack: 9,328 → 8,407 rows; in Routes → Trails near Raleigh, Little Rock Trail 8 → 4 sections, Rocky Branch Trail 10 → 6. Remaining splits are mostly mountain-bike networks (Sherman Branch) and gaps over 50 m, which the trail key ties together.
- Tests look real trails up by source ref (`BundledTrailSource.trail(sourceRef:)`), not by row id, which every rebuild renumbers; the app itself never stored row ids (saved and crash-restored trail walks carry the trail's geometry).
- Trail pack builder 1.3.1 treats names that describe a path rather than name it as unnamed: "abandoned track", "abandoned road", "Logging Road", "WMA Road", "Jeep Trail", "Tank Trail", "Field Road", "Access Road", "Forest Service Road", "Fire Road", "Wildlife Planting", "Shortcut" and "Cut Through". Found building the first South Carolina, Virginia, Tennessee and Georgia packs (2026-10-08): "abandoned track" was 46 rows in Georgia and "Logging Road" 37 across four states, each listed as if it were a trail to choose. As unnamed paths they join the corridors beside them, take a road-derived name where one fits, and fall under "Other paths" when short. Exact matches only, so "Logging Road Trail" keeps its name. North Carolina's live pack has 4 such rows and is not rebuilt for this. 1 new builder test; without the new names it goes red.
- Walking part of a long trail. A line trail's Start Walk used to plan the walk to the trail's farther end: on a long greenway, a 10 or 30 mile one-way route that ended far from the car, so people would stop partway and leave a route they never finished. Joe, 2026-10-09: "we can't expect the users to complete the entire trail if they are long… It should be somewhat seamless."
  - A line trail is now walked out and back, ending where it began. The trail screen offers Distance | Time: round trips of 1, 2, 3 or 5 mi (2, 3, 5 or 8 km), or 20, 30, 45 or 60 minutes at the person's own recent pace (the median of their last 20 walks long enough to judge, within sensible bounds; a typical pace until there are some), and "End and back" for the whole trail. A loop offers the full loop and the same round trips. The last choice is remembered, and also used when someone navigates to a trail and starts it on arrival.
  - At the turnaround the walk says so: "Turn around here", with the distance back, as a spoken cue and a notification.
  - "Head back now", on the way out of an out-and-back walk, turns the rest of the walk into the trail back to where it started, in the same session, after a confirmation. It is one walk throughout: the progress bar, the 20/40/60/80% markers and the Live Activity carry on. It is never offered on the way back, live or restored, nor on a full loop or a recorded route.
  - Loops up to 5 mi (8 km) still start on the full loop, as before; longer ones start on the usual round trip. "30 min" means the same distance when a walk starts on arrival at a trail as on the trail screen.
  - The turnaround survives a crash-and-restore with the walk; older snapshots restore without one.
  - 28 new tests, including one that walks a session past the turnaround with GPS fixes. Each rule, removed, turns a test red. Two critic runs and a test audit found: Head back offered again on the way back, a checkpoint registering on the way out instead of the way back (a retraced path has every point twice; placing checkpoints now takes the earlier of two points within a millimetre), a run's pace timing a walk, and tests that could not fail. All fixed.
- The Trails list is named places only. Measured over 1,563 towns in the ten published states (2026-10-08), 50-77% of a town's list was unnamed paths or dirt roads, mostly long ones that #146's half-mile rule kept in view. Every unnamed path now sits under "Other paths" ("3 paths with no name"), whatever its length. Joe agreed 2026-10-08.
- A bike path says "Bike path" on its card instead of "Bikes OK" (Joe: "if it is specifically a bike path, we should list it as such"). Walk mode leaves out paths mapped as closed to walkers; Ride still lists them. This relies on packs built with builder 1.4.0, which stops marking every bike path without a foot tag as closed to walkers; the bundled North Carolina pack in this change is rebuilt with it.
- One trail listed twice nearby is one row. The pack builder keys a trail's pieces within 400 m, so a trail with a longer gap arrived as two rows (Greenville's Swamp Rabbit Trail Green Line, Cary's Chapel Hill Road Path). Rows of one name within 1.5 km in the same list now merge; two parks' trails of one name further apart stay separate.
- Short paths with no name are gathered under one "Other paths" card at the end of the Trails list, closed until tapped. A downloaded state pack carries every unnamed path, and near downtown Raleigh North Carolina v3 listed "Footpath 0.3 mi", "Footpath 0.7 mi", "Footpath 0.3 mi" between the named trails. Joe, 2026-10-08: fine to group short unnamed paths under "Other paths". "Short" is under half a mile (800 m metric), judged on the row's whole length, so a chain of pieces that makes a long unnamed greenway stays in the main list, as does any path with a name, including one named from the road alongside. The card reads "3 short paths with no name, under 0.5 mi", so it is clear nothing named is tucked away.
- A trail in the Trails list is one trail, whole. Joe, 2026-10-08: "I don't want there to be a bunch of trail segments for one trail listed as individual trails." Using the trail keys the 1.3.0 packs carry (#141):
  - The list groups a trail's pieces by its key, the pack builder's grouping over the whole region, so pieces of one trail are one row however far apart they are; packs without keys group by name and distance as before.
  - A row is completed with the rest of its trail (`TrailDataSource.trails(key:)`), so its length and map are the whole trail, not just the pieces within the 10-mile search; the length filters judge that whole length.
  - Cards read "3.9 mi · 0.9 mi away" instead of "3.9 mi · 6 sections · 0.9 mi away", and a trail's detail no longer lists "Section 1 … Section 6" or calls a trail in several pieces "6 sections". The list's "List sections separately" option still shows the pieces.
  - The same path from two neighbouring state packs (Geofabrik extracts keep ways that cross the state line) is listed once, the nearest copy.
  - Settings → Trail Regions no longer reads as North Carolina only: "North Carolina's named trails come with Wockett. Download a state for all of its trails, unnamed paths included."
  - 9 new tests; disabling key grouping, completion, de-duplication, or restoring the sections wording each turned theirs red. All 155 trail tests pass.
- Community names are now unique. They stay random and anonymous (like MistyOak42: two words and two digits, 136,000 names), but the first account to use a name keeps it, so no two people share one. One person has the same name on every device. Existing users keep their current name if nobody else holds it, and otherwise get a new one the next time they share; things already posted keep the name they show.

### Fixed
- Community: likes on achievement posts and Wocketts on shared routes now count for everyone. Each is a small vote record the voter creates, counted per post or route, because CloudKit lets only a record's creator change it and every like or Wockett from anyone but the author was failing (likes silently, Wocketts with "Couldn't save your Wockett"). One vote per person per item, across their devices. A like or Wockett that fails to save is taken back on screen and says so. "Wocketts received" counts the votes on your shared routes.
- The Apple Health permission text now says what Wockett reads. It said only "Wockett reads your step count", but the app also reads walking distance, flights climbed, active calories, sleep, resting and walking heart rate, heart rate variability, and walking speed, step length and symmetry (Recovery and Walking health). App Review can reject a permission string that undersells what is accessed; the 1.14 release check flagged it. The write text now names runs as well as walks and rides. Every type listed was checked against the `readTypes` in `StepManager`, `RecoveryService` and `GaitHealthView`; the text makes no privacy claim, since joining a community challenge uploads your step totals.
- The privacy manifest now says what Community collects. Shared routes (their full GPS line), achievement posts, challenges and challenge entries (step totals, some read from HealthKit) are written to the CloudKit public database, which the developer can read, and each record carries the generated nickname, CloudKit's creator user record ID, and on challenge entries an app-made device ID. So Precise Location, Health and Fitness are linked to the person, and Other User Content, User ID and Device ID are collected, all for App Functionality. Tracking stays No: nothing goes to advertisers or data brokers. Found by an audit against the App Store label on 2026-10-08 (read from source); the App Store Connect label is changed to match, and its Usage Data and Diagnostics entries removed, since nothing sends either.
- Settings → Trail Regions lists each region once, at its newest version, even in the seconds a publish has two records for it.
- Community: Report on a shared route, post or challenge now opens an email to support@wockett.app naming the item, so a report reaches us and the item can be removed for everyone. Until now a report only hid the item on the reporter's own phone. Report is also on the Community hub's posts, top routes and challenges, which had none. The item is hidden for the reporter once the email is handed to a mail app; with no mail app set up, the app shows the address and a Copy Report button instead. The hub stops showing anything reported or blocked on another screen without needing a refresh. Send Feedback and reports share one address.
- Downloading a trail region no longer leaves its row stuck on "Downloading 100%…" after the pack has installed. The last progress update is delivered on a separate main-actor task, and it could run after the download finished and overwrite "installed" with "downloading". Seen on the first Development download of North Carolina v3 (2026-10-08): the pack was on disk and open, but the row never changed until the screen was reopened. A progress update now only applies while the region is still downloading. 1 new test, red without the fix.
- Trail regions: a region record whose code isn't a short lowercase code (like `nc`) is ignored, and a download checks the code again before writing anything. The code becomes the pack's file name, so only plain codes are used.
- The empty Trails list no longer says Wockett has trail data "for North Carolina so far". With South Carolina, Virginia, Tennessee and Georgia packs on the way (built and checked on 2026-10-08), someone in Atlanta with nothing downloaded would have been told their state isn't covered. It now reads "No trails within 10 miles. Download your state in Settings → Trail Regions to see its trails. More states are on the way."
- Community: Block now hides a person by their iCloud account instead of their display name. Display names were random and only 270 existed before this release, so blocking one hid everyone who shared it, and a blocked person could get past it under another name. A block hides all of that person's posts, routes and challenges straight away, everywhere. Blocks made before this keep working, but never hide your own content, and Block is no longer offered on your own posts, routes and challenges.
- VoiceOver reads the Insights charts bar by bar: each bar says its day, week or month and its distance ("Thursday, October 15, 1.2 mi, today"), and the current one says "today", "this week" or "this month", which until now only its brighter colour showed. Before, each chart was a single element labelled "Distance by day this week" with no numbers in it. Found by the 1.15 release check.

### Internal
- A "Critic verdict" check fails a major PR (a `feat/` branch, or more than `criticMinLines` changed lines of Swift outside the tests) whose description records no critic verdict, or a BLOCK one. The PR template gains Critic verdict and Spec lines.
- One command builds any trail region: `bash scripts/trail-pack/make_region.sh <region>`, from a row in `tools/regions.json` (name, Geofabrik path, a probe point at the main city, bundled or not). It replaces a hand-edited copy of `build_nc.sh` per state; `build_nc.sh` now calls `make_region.sh nc`. Joe, 2026-10-08: "figure out an efficient way to add new region packs easily". After the build, `tools/region_release.py` gates the pack (builder verify, trails inside the extract's bounds, named trails within 25 km of the probe city, at least 100 trails, a 150 MB budget) and writes the release manifest: every field of the CloudKit `TrailRegionPack` record computed from the pack instead of typed (`trailCount`, `sizeBytes`, `builtAt`, `schemaVersion`), the next `packVersion`, a sha256, the extract's md5, and a what-changed diff against the last published pack. The version and the extract's md5 are stamped into the pack's own `meta`, so a file now says which release it is. `tools/pack_quality.py` reports how a pack reads in the app: named share, named trails that arrive in several pieces (grouped as the app groups them, same name within 400 m), and short unnamed clutter. On today's NC pack: 7,336 named trails, 16% of them in pieces (Neuse River Trail in 29), and 84% of rows unnamed, 38% of those under 100 m — the baseline for the curation work next. Checked: `make_region.sh nc` on the 2026-09-09 extract runs in 40 s; its bundled pack is byte-identical to the old script's command, and its full pack's 59,902 trail rows hash identically to the published `nc-full-v2`. 10 new tests; disabling the gates turned 5 red, disabling the grouping turned 1 red.
- Trail region packs publish to CloudKit by command instead of by hand in CloudKit Console: `python3 tools/region_publish.py publish <region>` uploads the newest release manifest's pack as a `TrailRegionPack` record to the Development environment, and `--production --tested` sends it to the one users get, after a device has downloaded it from Development. Every field comes from the manifest; it refuses before touching CloudKit when the pack changed since its manifest was written, the version is not newer than every record already there, or Production is asked for without `--tested`. Replacing is create-then-delete (cktool cannot edit a record in place), and nothing is removed until the new record is visible. `make_region.sh` now numbers a release from the live Production version (`region_publish.py live-version`), not a local file: on 2026-10-08 the local record said nothing was published while v2 was live. Tokens are saved once with `xcrun cktool save-token --type management|user --method file` (the Keychain method did not take). First real run: North Carolina v3 (builder 1.3.0, 34,422 trails, 12.6 MB) built and uploaded to Development; Production still v2. 9 new tests against a fake cktool; removing each safeguard turned its test red.
- `tools/region_publish.py` no longer passes `--team-id` to `cktool delete-record`, which has no such option. The first Production publish (NC v3, 2026-10-08) uploaded v3, confirmed it was visible, then failed at removing v2, so both sat in Production until v2 was deleted by hand; users kept a working pack throughout. The tests missed it because their fake `cktool` accepted any option. It now refuses anything outside each command's real option list, copied from `cktool --help` and hardcoded so it cannot agree with the code by construction. With the old `--team-id` back, 2 tests go red.
- `tools/region_publish.py` waits up to about a minute for a record it just created to show up in CloudKit before giving up. On 2026-10-08 the South Carolina v1 upload stopped with "not visible" although the record was there a minute later; CloudKit's query index lags a create. The safety rule is unchanged: nothing older is removed until the new record is seen. 1 new test with a fake that lags like CloudKit; without the wait it goes red, and the not-visible test now also checks the whole wait happened.
- "Critic verdict" is now a required check on `main`, after it posted on a PR and failed a deliberate break.
- A region pack must now cover most of its state to ship: `region_release.py` fails the release when fewer than 50% of the state's cities and towns (`place=city,town`, exported by `make_region.sh`) have a named, walkable trail of at least a quarter mile, judged on the whole trail, within 3 miles. Joe, 2026-10-08: "If we can't deliver useful trails, we should hold off adding more." With builder 1.4.0 the ten published states measure Maryland 96%, Florida 87%, Virginia 84%, West Virginia 74%, North Carolina 73%, Georgia 70%, Alabama 61%, South Carolina 58%, Tennessee 58%, Kentucky 51%. The figure and the first towns without a trail print on every build. 4 new tests; removing the walkable check, the whole-trail length, or the gate itself turned its test red.
- Trail regions have written standards, `scripts/trail-pack/STANDARDS.md`, and the tools to hold each update to the last (Joe, 2026-10-09: the logic should improve with each update):
  - No coverage regression: a new version of a state may not cover more than 2 points fewer towns than the published one, unless shipped with `ACCEPT_REGRESSION="<why>"`, which is recorded.
  - Every build prints what to review before the next builder rule: one name on many separate trails (descriptions, name variants) and very long single "trails" (a place name painted on every way).
  - The published record keeps an archived copy of exactly what users have (`published/<region>-v<N>.wktpack`) and a history of each version's builder and coverage. Until now it pointed at the build folder's pack, which the next build overwrites, so "what changed against the published version" compared a new pack with itself. The ten live states were archived and their coverage recorded as the baseline on 2026-10-09 (each archive checked against the published sha256).
  - 5 new tests; removing the regression gate, the archive, the archive clean-up, or either review list turned its test red.
- Documented that only the `TrailPublisher` security role can create trail region packs in CloudKit, and that `cktool` runs as the developer, so it can't show whether a role blocks anyone.
- One Claude worktree per branch (`~/Desktop/Apps/Wockett-claude/<branch>`), so several sessions can work on Wockett at once.
- Tests: the vote deadline tests no longer depend on how fast the machine is. On GitHub Actions they failed twice on 2026-10-09 without anything being broken. Swift Testing starts every test at once, and on a busy runner a test can wait over a minute just to get onto the main actor. One test passed after 84 s, but its 1-minute time limit was counted from the start, so xcodebuild killed the test app and the run reported only 95 of its roughly 520 unit tests. Other runs failed the "finished in under 5 s" checks (7.7 s seen). The deadline now takes its sleep as a parameter, which defaults to `Task.sleep`, so the app's behaviour is unchanged. Each test passes the deadline when it chooses, waits for explicit signals, and caps every wait by main-actor turns rather than seconds, so a broken deadline fails instead of hanging. The time limits and the wall-clock checks are gone.

## [1.14] - 2026-10-08

### Added
- Directions to a trail inside Wockett. Joe, 2026-09-26: "we should also offer walking directions within the app before defaulting to launching the Maps app. If it's close, maybe the user will want to bike or walk to the listed trail." Until now a trail's detail had one button, which left the app for Apple Maps even when the trail was a ten-minute walk away. Now, when you are farther than the 150 m Start Walk radius, the detail shows **Get to the trail** directly under the trail's name, above its stats, so Start is on screen without scrolling (Start Walk at the trail moved up to the same place): two tiles, on foot (Walk, or Run in Run mode) and Ride, each with MapKit's time and distance to the trail's nearest point, the same point Maps was given. The chosen one is drawn on the Trails map as a dotted line in the activity's colour over a light casing, so it never reads as part of the solid green trail, and the map frames it with the trail above the panel, using the panel's measured height; it frames again when the directions make the panel taller, because a frame taken before they arrived put the route behind it. **Start Walk to Trail** (or Run, or Ride) starts an ordinary guided session to the trail, routed on streets by the session's own MKDirections legs like every other guided route. Within 150 m of the trail that session offers the trail itself — a banner, "You're at Rocky Branch Trail", with Start trail walk and Not now, a spoken line with voice cues on, and a notification when the phone is in a pocket; the offer also stays under More. It does not finish at the access point, as a two-waypoint route otherwise would. Saying yes turns the same session into the trail walk rather than ending one and starting another: one workout in Health, one entry in history, named for the trail, with the time, distance and steps from home included. The session already swaps its route in place when a loop is walked backwards, so this reuses that path (`onRouteReversed` is now `onRouteChanged`), and the 20/40/60/80% markers, the 1 km pins on the map and the distance left count from the trail, not from home. The way there's percentage splits are dropped at the switch, so the summary lists the trail's once. The Live Activity is restarted with the trail's name and a total of the way there plus the trail, because the widget shows total − covered as the distance left and covered includes the way there: with the trail's length alone, a walk there longer than the trail read 0 left from the start. The same total is used when a session is restored after a crash. The arrival notification has one fixed identifier and is withdrawn when the trail walk starts or the session ends. The trail travels with the session's route and its crash snapshot, so a session restored on the way there still offers the trail on arrival; if that part of a snapshot ever fails to decode (a later change to the trail model), the walk still restores without the offer instead of being lost. **Which option leads** depends on distance: on foot under 3 km (about 2 mi), the bike from there to 13 km (about 8 mi), and from 13 km a primary **Drive in Maps** with the two tiles below it. In Ride mode the bike leads at any distance under that, since the person is already on a bike. **Open in Apple Maps** stays under the Start button, in the chosen mode. Without location permission the detail shows the Maps button and says location is what the in-app directions need; when MapKit fails it says so plainly (offline, Apple Maps busy, or no route) with Try again, and Maps stays. MapKit is asked once per trail and place: the routes are kept across closing and reopening the trail and asked for again only for another trail or after moving more than 100 m, because MapKit throttles an app that asks often and the Trails screen redraws on every location update; a request in flight is cancelled when the detail closes. Opening a trail also asks for a fresh location (at most 30 s old): in Trails mode the location was otherwise read once when Routes opened, so the 100 m rule could never fire and Start would have routed from wherever the person was then. Changing Walk/Run/Ride with the detail open re-picks the leading option. Each tile is one VoiceOver element ("Walk to trail, 18 minutes, 0.9 miles"), and the tiles stack at accessibility text sizes. `MKDirectionsTransportType.cycling` has been in the SDK since iOS 14 (checked in the iOS 26.5 SDK headers), well under the 26.1 target, so it needs no availability check, but Apple's cycling directions do not cover everywhere; a tile with no route says so and the other still works. A run's time is estimated at 2.7 m/s (a 10-minute mile), because MapKit only estimates walking. Checked on the simulator from downtown Raleigh: Rocky Branch Trail offered Walk 27 min · 1.2 mi and Ride 8 min · 1.3 mi, each drawn on the map, in light and dark; the walk to it was routed down S Wilmington St on the streets; a replayed walk raised the "You're at Rocky Branch Trail" banner beside the trail without finishing, and Start trail walk turned the session into Rocky Branch Trail with its line on the map, keeping the 1.0 mi and 8 minutes already walked. The first cut drew the chosen tile a few points taller than the other, because only it laid out the tick; both reserve the space now. 13 unit tests in `TrailDirectionsTests` cover the thresholds, the recompute rule, the words, arrival and the switch, and the snapshot; each of seven deliberate breaks (the 3 km threshold, the Ride-mode rule, the 100 m rule, the plural, dropping the trail from the snapshot, finishing at the access point, and the distance left counting from home) turned its test red.
- Wockett asks for an App Store rating right after a personal record on the
  walk summary or a newly earned badge, at most once per version. The listing
  has a single rating, and ratings weigh on search placement more than any
  other change available this month. Asking when a walk has just gone well,
  and never mid-walk, is when a rating is most likely to reflect the app.
  Apple still decides whether the sheet appears (at most three times a year
  per device), and it never appears in TestFlight builds.
- A walk, run or ride that Wockett paused because you had stopped for a while
  now resumes by itself once you are moving again. Resuming needs 30 seconds
  of steady motion (cycling for a ride), and Wockett says so aloud and in a
  notification. Before, the session stayed paused until you opened the walk
  screen, so a coffee stop or a stretch of weak GPS under trees could leave
  the rest of the walk unrecorded. To hear the motion, Wockett keeps
  low-power location on for up to 30 minutes after an auto-pause (iOS
  suspends an app with no location running). After that the walk pauses
  fully, as before. A pause you tap yourself never resumes on its own.

### Changed
- The downloadable North Carolina trail pack joins unnamed paths into continuous corridors and names a sidepath after the road it runs beside (`tools/build_trail_pack.py` 1.2.0). On a walk on 2026-09-26 Joe found the paved path along NC 12 from Kitty Hawk into Duck listed as 58 separate "Unnamed Trail" rows of 30-300 m: OSM splits an unnamed path at every driveway and side street, and 1.1.0 could only chain ways that share a name. It is now three rows, all open to bikes: Ocean Boulevard Path (4.1 km), Duck Road Path (4.2 km), and Duck Road Path again (6.9 km) after the stretch through Duck village that OSM maps as sidewalk.
  - **Joining.** Unnamed ways chain where their ends meet (the same node, or within 3 m) if they are the same kind of way, and a chain never mixes paved and unpaved; boardwalks and untagged pieces are neutral. path, footway, cycleway, steps and pedestrian are one family, because one sidepath is tagged several of those ways; tracks and bridleways only join their own kind. Where three or more ways meet, the straightest pair joins, and only if it turns by 45° or less, so a sidepath runs straight past a beach access and the access stays its own row. A way that runs through the meeting point without being split there counts as two of those ways. A joined row takes the smallest member id, so ids stay stable across rebuilds, and the tags of its longest member.
  - **Crossings.** Road crossings are now kept in the extract: they are the only link between the halves of a sidepath either side of a side street (the Duck path broke at 12-18 m gaps without them). A crossing that joins nothing is dropped, including a named one, and crossings do not count toward the 30 m length floor, so a crosswalk cannot stitch two scraps into a "trail".
  - **Access on joined rows, named and unnamed.** Crossings do not vote on bike, foot or horse access, surface, difficulty or dogs. The first cut let them vote, and because a crosswalk is rarely tagged for bikes, it took bike access off the whole Duck sidepath (bicycle=designated cycleways) and 3.5 km of the Charlotte Rail Trail; cycleways marked no-bike went from 13 to 207. Among the other members, a mode is allowed when the members that allow it make up at least half the row's length (crossings excluded) and none forbids it outright (bicycle=no, or access=no without a yes for that mode). A member that says nothing, such as an untagged footway in a cycleway corridor, no longer takes access away, but a few metres that allow bikes do not make a long corridor a bike route either: without the half-length rule a 2.5 km corridor with 2 m of bicycle=designated, and the 1.9 km Bonterra Village Nature Trail boardwalk with a 10 m bicycle=yes footway, came out open to bikes. 1.1.0 required every member to allow a mode, so named trails change too: bike-allowed length is 3,291 km of named trails and 4,601 km in all, from 3,219 km and 4,498 km.
  - **Derived names.** A corridor of at least 100 m is named after a road ("Duck Road Path") only if one named road from the same extract runs within 40 m of it and within 30° of parallel for at least 60% of its length, so a road that crosses it never names it. Only paved shared-use paths qualify, because a plain footway beside a road is an untagged sidewalk and an unpaved path near one is a hiking trail (a forest trail was about to become "Blue Ridge Parkway Path"). A corridor that carries straight on (45° or less) out of a trail with a real name is that trail's unnamed end and gets no road name; 52 were withheld, such as a piece of Cross City Trail that would have been "Eastwood Road Path". Sidepaths on both sides of one road get the side in their name, "The Plaza Path (East Side)" and "(West Side)", because the app adds up same-named sections within 400 m and showed that road's path as 2.85 km (74 names). The side is on one compass axis per road, taken from the road's direction, and only rows on opposite sides are labelled. Judging each row by its own direction had labelled one piece "North Side" and the piece beside it "West Side". Two paths side by side on the same side of a road get no side (11 such pairs), so those still share a name. A road already called a path or trail gives "Sidepath" ("Virginia Dare Trail Sidepath"). Derived names carry `name_source: derived_road` in `tags_json`; the app does not read that yet and shows them like any other name.
  - **Sidewalks.** `highway=footway` + `footway=sidewalk` ways are dropped unless `--keep-sidewalks` is passed (then they are named "… Sidewalk"). The osmium recipe already removes all 144,858 of them, so this changes no rows today and guards inputs that skip that step.
  - **Result.** Statewide: 68,315 → 59,902 rows, unnamed 58,987 → 50,076, 634 derived names, 19.1 MB instead of 21.0 MB. The pack schema is still 1. `scripts/trail-pack/build_nc.sh` now builds the full pack too, keeps crossings, exports the named roads, reads its data from `~/Desktop/Apps/wockett-trails`, and filters `access=private,no`: the input of both shipped 1.1.0 packs reproduces byte for byte only with both values, though the script said `private` alone. 46 new builder tests (57 in all). Each rule was broken on purpose and its test went red, including row ids, a closed loop of unnamed ways (under a timer, so a broken loop fails instead of hanging), the longest member's tags, and the 15 m end-heading reading.
- Routes → Trails groups trails that have no name, names them for what they are, and walks a grouped path end to end. With the North Carolina pack installed, the paved path beside Duck Road from Kitty Hawk into Duck was dozens of separate "Unnamed Trail" rows (Joe, on a walk, 2026-09-26): OpenStreetMap splits a side path at every driveway, none of the pieces has a name, and the list only grouped sections that shared one. Now unnamed pieces of the same kind of path (the same title below, and the same foot and bike access) join one card where they chain end to end: an end of one within 30 m of an end of the next, and only where exactly two pieces meet. 30 m because the pack drops pieces under 30 m, which is what the driveway crossings are; along Duck Road the gaps measured 0 to 27 m, and at 15 m the longest chain was three pieces. "Exactly two" is the rule the pack builder already uses for named trails, and it matters: the first cut joined any two ends within 30 m, and on the real pack that made UNC's campus one 255-section, 19.8 km "Paved Footpath" at the top of Chapel Hill's list, turned downtown Raleigh's nearest card into a plaza's worth of crossing paths, and joined the two sides of a road into one card that counted the path twice (a review caught it before merge). At a crossroads, a T or a grid nothing joins through the junction, and a join that turns back on itself by more than 135° is refused, so a card is always one line or one ring. On the pack, Duck Road is still 30 pieces in one card, and the largest unnamed group within ten miles of downtown Raleigh, Durham, Chapel Hill or Charlotte is four pieces. A card with no name is titled from the data instead of "Unnamed Trail": "Paved Bike Path", "Footpath", "Unpaved Track", "Boardwalk", "Paved Loop", "Footpath Loop", from the surface and the OSM `highway` and `bicycle` tags, which the app now reads from the pack only for rows it keeps. A track with no surface is "Unpaved Track", not "Track", which read like a running track and was 65% of unnamed titles, and a cycleway closed to bikes is not called a bike path. "Unnamed Trail" and "Unnamed Loop" remain only where the data says nothing. Start on a grouped path walks the whole line: its pieces are joined in order, each turned to run the same way, and the walk goes from where you stand to the far end. Before this, Start on the 4.1 mi Duck Road card offered a 250 ft walk on the piece underfoot, and on some short pieces no walk at all. A named group whose sections don't form one line still walks the section you're at, and falls back to the next section in reach when that one is too short. Community's "Trails near you" card, which marks its rows "Official", now lists named trails only. Named grouping is unchanged, "List sections separately" still lists every piece, and the quarter-mile cutoff is judged on the chain's total. The pack-builder fix to join and name these paths is separate; this keeps the list readable with the pack already on phones, and a name the builder derives is treated as any other name. 17 unit tests cover the joins (a chain, 29 and 31 m gaps, kinds and access, a crossroads, a T, a ladder, two sides of a road), the titles, and walking a chain. Each went red when its rule was broken on purpose: a 150 m join distance, foot access or the one-partner rule or the doubling-back guard removed, a group titled by its nearest piece, no stitching, stitching without turning pieces round or with the join point repeated, no fallback to the next section, and each labelling rule. The first version of the distance test derived its gaps from the constant it guards and stayed green at 150 m; it now uses literal distances. The Community tab's "Trails near you", which marks rows Official, lists only trails whose name comes from the map data: not unnamed paths, and not names the pack builder derives from a road alongside (`name_source: derived_road`).
- The Siri "Start a Walk" shortcut no longer offers a Duration option. It
  was collected and never used; a free walk has no time target to set.
- Home is redesigned around one "Today" card: the date, GPS and weather
  chips, your step ring, your crew's progress and your streak now sit
  together. They used to be spread over a rotating tagline, a stat card, a crew
  card, a progress track with a dog on it and a weather card, which said the
  same things several times and pushed starting a walk below the fold.
- Starting an activity is now two steps: pick Walk, Run, Ride or Indoor, then
  press Start. The old tiles started a session on the first tap, so a stray
  tap began a walk.
- Routes are two equal cards (Find a Route, My Routes), and a new "This week"
  card shows seven days of steps, with today in green.
- Weather is a chip in the Today card instead of a card of its own. Tapping it
  opens the forecast, a link to Apple Weather and the Apple Weather
  attribution.
- The motivational quotes that rotated in the navigation bar now appear one
  at a time under your streak, and your own affirmations are still among them.
  Settings → Motivational Banner is now called Motivational Quotes.
- The app's colours, cards and section headings are updated everywhere, not
  just on Home: neutral greys instead of warm ones, white text instead of
  cream, brighter activity colours, cards with 22 pt corners and a hairline
  edge, and sentence-case section headings instead of small capitals. Shared
  pieces look the same on every screen.
- The Community tab and every screen it opens (Badges, Challenges, New
  Challenge, the Achievement Feed, Community Routes, the badge-earned
  celebration and the share sheet) now use the design Home moved to in the
  redesign. Section headings sit above their cards instead of inside them,
  labels are sentence case instead of small capitals, and buttons, tags and
  empty states look the same as they do on Home. Before, Community was the last
  tab still in the old style, so moving between it and Home felt like two
  apps.
- In New Challenge, the activity choice says "Ride" instead of "Bike", as it
  does everywhere else in the app.
- Like buttons on the Achievement Feed match the ones on the Community tab,
  and show their count even at zero.
- The Health tab and everything it opens (the recovery card, the week and
  month calendars, a day's detail, Sleep / Readiness / Active Calories,
  walking health and its four metrics, and Your Progress) now use the design
  Home and Community moved to. Section headings sit above their cards, labels
  are sentence case, and status, trend and goal tags are the shared chips.
  Health was the next tab still in the old style.
- The week view is one card with its seven days side by side, instead of a
  strip you could scroll sideways, with the week's name as the heading and
  previous, calendar and next beside it. The month calendar matches it.
- Your step ring is orange everywhere, as on Home. "Your Progress" and a day's
  detail still drew the old green-to-orange gradient.
- The walk session and the screens after it now use the design Home,
  Community and Health moved to: the live session panel, the finish
  confirmation, the summary, the share sheet, the mini tile shown while a
  session is minimised, and the indoor walk with its summary.
- The banners that appear mid-session (paused, off the trail, at the trail,
  "this looks faster than a walk", heat advisory) share one look, with their
  buttons on their own row so they keep their size at large text sizes.
- Pause is the session's primary button. Hold to finish keeps its red
  outline, now the same size and shape, so ending a session still never looks
  like pausing it.
- On the summary, Done is the one primary button; sharing and scheduling are
  the quieter buttons above it.
- The indoor walk's step ring is orange, as everywhere else your own goal is
  shown, and its Finish button is the green primary button. Indoor's purple is
  kept for its icons, like every activity colour.
- The shared summary image uses the new palette and SF Pro Rounded. Its text
  sizes stay fixed, because the image is drawn at a fixed size whatever text
  size the sharer uses.
- The Routes tab and everything it opens now use the design Home, Community,
  Health and the walk session moved to: the route search and results panels,
  route cards, weather and elevation, the Trails list, trail detail and the
  way to a trail, Nearby places and place search, My Routes and a saved
  route's detail, the route builder, sharing a route, and a route's history.
- Routes | Trails, Walk | Run | Ride and the trail filters use the same
  "pick one" controls as Home's activity picker.
- Starting a saved route is the green primary button, whatever the activity.
  It used to take the activity's colour, which is now kept for icons.
- Trail tags (dog rules, surface, bikes, loop) are the shared status chips and
  wrap onto a second line instead of running off the card.
- A difficulty of Moderate shows in the app's amber instead of system yellow,
  which was too faint to read on a light card.
- Activity History and the screens around it now use the design the rest of
  the app moved to: the history list and its stats, an activity's detail,
  Log a Past Walk, Schedule Walk, a pet's detail, My Pets and the pet editor.
- An activity's type is chosen with the same picker as everywhere else, and
  says Ride, not Bike, like the rest of the app.
- An empty Activity History says "No activities yet" rather than "No Walks
  Yet": the list holds runs, rides and indoor walks too. The detail's note
  hint and Share button name the activity's own type.
- Settings and the screens it opens (Add Walk Reminder, Support Wockett and
  Trail Regions) now use the design the rest of the app moved to: the shared
  section headings, type sizes and status chip, and the same "pick one"
  controls for the step data source and a reminder's repeat.
- A weekly reminder's day is picked from chips that wrap onto two lines
  instead of seven squeezed segments.
- The step goal editor (Settings → Tracking → Daily step goal, restored in
  #122) uses the same design: the shared picker for steps or distance, preset
  chips that wrap, and the weekly schedule and tags on the shared cards.
- The home screen widget and the Live Activity (lock screen and Dynamic
  Island) now match the app: SF Pro Rounded throughout, sentence-case labels
  instead of small capitals, and the step ring in orange on the track, as on
  Home's Today card. The small widget's header says "Today", as that card
  does, instead of repeating "Wockett", which iOS already shows under it.
- On the Live Activity, Pause is the green button and End is red, as on the
  session screen, where Pause is the main action and finishing is red. Before,
  Pause was orange and End was green, the opposite of the app.
- The launch splash moves onto the 2026-09-30 design: the app's own background (light or dark, with the phone), the dashed W in Wockett green with orange waypoints, "Wockett" in the shared heavy rounded type, and the tip of the day in a standard card with a "Tip of the day" label. The old forest-green splash was a hard cut on both sides: iOS first shows a blank launch screen (white or black), then the green splash, then a light or dark Home. The launch screen now has the same colour as the splash (`LaunchBackground`, matching `earthBg` in both modes), so opening Wockett is one surface from the first frame to Home. Joe chose this direction over keeping the green, 2026-10-06.
- The W draws itself more smoothly. It used to run on four separate timers (the line, each orange dot, the arrowhead), and trimming a dashed line revealed it a whole dash at a time, so the front jumped. Now one eased progress value drives everything: a small pen dot travels with the tip of the line, each waypoint settles in as the pen passes its valley (measured on the real path), and the arrowhead lands at the end. With Reduce Motion on, the W appears already drawn and the title and tip fade without moving. Checked from simulator recordings in light and dark, sampled every 0.1 s.
- The daily tips are rewritten. Several named things that no longer exist ("Recommend", "Explore", Free Walk mode, the ↑ ↓ elevation numbers on route cards, water-break reminders in Settings). Every tip that names a screen or control was checked against the app on 2026-10-06, and new ones cover Siri, the Control Center button, auto-resume, trail directions and the widget.
- The hourly forecast (the Home weather sheet and the Routes weather tile) and the Apple Weather credit use the shared type scale, so they grow with the phone's text size like the rest of the app. Until now they were fixed at 9–13 pt, the smallest text left in Wockett and the last parts of the weather screens the 2026-09-30 redesign had not reached. Each hour's symbol now sits in one fixed, text-size-aware height, and the rain percentage is always laid out (hidden below 30%), so every column's temperature lines up: a short cloud symbol had pushed its column a few points off its neighbours. Checked in light and dark on the simulator with a stubbed forecast.

### Fixed
- A downloaded trail pack that cannot be opened no longer takes the bundled North Carolina trails with it. At launch, an installed pack is opened on top of the bundled one, and opening a region closes whatever was open first. So a corrupt download, or one whose schema an older build cannot read, left North Carolina with no trails at all. Found on 2026-09-27 while testing #90: with a corrupt `nc` pack installed on the simulator, Routes → Trails listed nothing near Raleigh. Launch now reopens the bundled pack when an installed one fails. Download and Remove already did this. The download stays recorded as installed, and Settings → Trail Regions shows why it did not open, with a Download button to fetch it again. It used to say "Installed" and offer only Remove. The reason for the failure was never shown anywhere, although a comment said Settings showed it. One new unit test plants a corrupt installed pack. It fails if either the launch fallback or the regions-screen state is removed.
- Voice cues now count miles on a US phone. The milestone counter ticked
  every kilometre and only then named the unit by locale, so "1 mile
  completed" was spoken after 0.62 miles and the pace was always read per
  kilometre. Each whole mile (or kilometre elsewhere) is announced once, with
  the pace in the same unit.
- Music no longer stays quiet for a whole walk when voice cues are on. The
  audio session was activated at the first cue and never released, so other
  apps' audio was ducked until the walk ended. It is now activated for each
  cue and released once the cue has been spoken, so music comes back up
  between announcements.
- "Log a Past Walk" now asks for miles on a US phone and kilometres
  elsewhere, the rule every other screen uses. It asked everyone for
  kilometres and multiplied by 1000, so a US user typing their 3-mile walk
  logged 3 km (1.9 miles) and the history under-counted every walk entered
  by hand.
- "Hey Siri, start a walk with Wockett" and the Control Center "Start Walk"
  button now start a walk. Both set a flag that nothing in the app read, so
  they only opened Wockett. The app now acts on the request at launch and
  whenever it comes to the front: Home opens the walk screen in the mode
  asked for, or brings back a walk already in progress. A request older than
  five minutes is ignored, so a tap that never opened the app does not start
  a walk days later, and neither does the flag 1.13 left behind.
- "How many steps today in Wockett" asks Health for today's count (over the
  same 3 AM-to-now day as the Home ring) instead of reading a value nothing
  wrote there, which made Siri answer 0 every time. Siri now says the number
  as well as showing it. Without Health access it falls back to the count the
  widget shows, if that was refreshed today.
- The home-screen widget now updates without opening Wockett. The
  background refresh wrote today's steps under a name the widget never
  read, so the widget only changed when the app itself was opened; it now
  writes exactly what the widget shows and asks it to redraw. The app also
  registers for Health's background delivery of new step samples and
  acknowledges each one (the acknowledgement was missing, which makes
  Health stop delivering), so steps recorded by the Watch or the phone
  reach the widget within the hour.
- A guided walk that reaches its end is no longer lost if the walk screen
  was closed. Completion deleted the crash checkpoint before anything had
  saved the walk, and only the walk screen saved it, so a walk finished
  while minimised to the mini tile vanished if the app was then killed. The
  finished walk is now saved at once when the screen is not up, kept on
  disk until it is saved when it is, and a finished walk found at launch is
  saved rather than offered for resume.
- A finished guided walk no longer leaves a checkpoint behind. The write at
  the end of each waypoint ran after the checkpoint had been deleted and put
  it back, so the next launch asked to resume a walk that was already over,
  or, after four hours, saved it a second time.
- Free walks, runs and rides finished from the walk screen now reach Apple
  Health as workouts. Every session starts a Health workout, but the walk
  screen's Finish for a free walk never completed it, so only guided walks
  and walks ended from the mini tile or Live Activity were written to Health.
- Pets get credit for the whole walk however it ends. Their distances lived
  in the walk screen, so minimising it reset them, and ending from the mini
  tile or the Live Activity saved none. The "update the owner" message also
  counts the stretch in progress, not only finished ones.
- Water-break reminders stop the moment a walk ends. The walk screen
  cancelled them only when its summary was closed, so a phone pocketed on
  the summary kept reminding.
- Ending a guided walk from the "driving?" banner no longer announces a
  personal record or schedules the hydration nudge as if the route had been
  completed on foot, and ends the Live Activity once instead of twice.
- The Live Activity shows an auto-pause when it happens, not the next time
  the walk screen is opened.
- Wockett no longer asks the location service a blocking question on the main
  thread, where it could leave the app on a blank screen at launch. Three places
  read the location-permission status directly: the route manager as the app
  started, Home's "GPS READY" label on every redraw, and Home's weather tile.
  Each read waits for iOS's location service to answer, and nothing can be drawn
  while it waits. On 2026-09-28 a stack sample caught a Wockett launch on the
  simulator stuck in the route manager's read for more than 15 s, the same
  blank, never-idle launch that made `testAccessoryBar` fail with "Timed out
  while evaluating UI query". All three now use the status CoreLocation
  delivers to the delegate, which does not block. The test failure is rare
  and did not reproduce in 10 runs either side of the change, so this removes
  a known cause without proving it was the only one.
- Starting a walk no longer freezes the walk screen while Wockett checks
  whether it may save the workout to Health. That check waits for iOS's Health
  service to answer, and it ran on the main thread, so nothing on screen could
  move until the answer came. On 2026-09-28 a stack sample of a UI test caught
  the main thread waiting there for about 100 s right after Walk was tapped,
  which is why `testAccessoryBar` sometimes stalled or timed out after
  starting a session. The check now runs off the main thread, and a unit test
  fails if it moves back.
- The on-device fallback store really is on-device now. When the iCloud-synced
  store cannot open, Wockett falls back to a local one, but that fallback never
  said "no CloudKit", and SwiftData's default turns CloudKit sync on whenever
  the app has the iCloud entitlement. So the fallback still tried to sync, and
  so did every locally signed test run, which is meant to skip CloudKit
  entirely: on 2026-09-29, stack samples found CloudKit sync running in 4 of 5
  UI-test launches, where it could send the tests' demo walks to the
  simulator's iCloud account. The fallback now sets CloudKit off explicitly,
  and a unit test checks it.
- Bookmarked places now sync through iCloud on App Store and TestFlight
  builds, and long walks and large custom routes keep syncing as they grow.
  iCloud's live schema had never been given the bookmark record type, or the
  overflow fields a walk's or route's GPS track moves into once it is too big
  for the record itself, so those records could not upload. The fields were
  added and deployed in CloudKit Console on 2026-09-29; no app update was
  needed.
- Orange text in light mode, such as "3.3 mi to go", was too faint to read
  comfortably (3.6:1). It is now 4.9:1, above the 4.5:1 that small text needs.
- The in-memory SwiftData stores no longer try to sync with iCloud. A
  `ModelConfiguration` defaults to `cloudKitDatabase: .automatic`, so in any
  signed build the test stores in `SnapshotRestoreTests` and
  `CustomRouteStoreTests` got a CloudKit mirroring delegate. With no iCloud
  account on the simulator its setup failed, CoreData tore the store down
  mid-test, and the next save threw "No eligible connection available",
  crashing the test host and every test running beside it. That is why a local
  `scripts/test.sh` lost 2–7 tests a run while GitHub Actions, which builds
  unsigned, stayed green. The app's last-resort in-memory store in
  `AppModelContainer` had the same omission and now says `.none` as well,
  like the local store fixed on 2026-09-29.
- A route's history said "No Runs Yet" for every route, walking or cycling.
  It now names the route's own activity.
- In dark mode, the Save Route sheet showed its title in dark text on a dark
  background.
- The place list's "& Back" button now reads "There & Back", so it makes sense
  on its own, including to VoiceOver.
- My Pets showed each pet's built-in emoji even when the pet had a custom one,
  which every other screen used.
- In dark mode, the Schedule Walk sheet showed its title in dark text on a dark
  background.
- The daily step goal can be changed again, from Settings → Tracking → Daily Step Goal. Since 1.10 it could not be changed at all, and neither could the weekly goal schedule or the activity tags shown on the calendar. The goal editor was still in the app, but its only way in was a Home tile that went in the 2026-09-01 Home de-clutter (1169934). Nothing else opened it, so everyone stayed on the goal they had (10,000 for anyone who installed after that). The gap turned up on 2026-10-01 during a cleanup that was going to delete the editor as unused code. Nothing in the app set the goal, so deleting the editor would have removed the feature for good; this adds a way back in instead. The row shows today's goal, and says "Weekly schedule" when a per-day schedule is on. The editor is unchanged and still uses the old styling. Moving it onto the shared design pieces is left for the Settings conversion. (The 1.13 notes say this sheet was "opened from Home". It was not; nothing opened it then.) A new UI smoke test opens the editor from Settings and closes it with Cancel.
- "Break prompt after N min" sat outside every section, so it floated between
  Tracking and Notifications with no heading. It is now under Tracking.
- In light mode, Add Walk Reminder's time picker was forced dark, a dark pill
  on a light sheet.
- Two of the goal editor's preset chips had the wrong label: 5,000 steps read
  "5.5K" and 12,500 read "12K". They read "5K" and "12.5K".
- Walking speed and step length in Health → Walking health follow the phone's units: mph and inches on a US phone, km/h and cm elsewhere, like distance and pace everywhere else in Wockett. They were always km/h and cm, including the "Normal" ranges (now 2.2 – 3.4 mph and 22 – 31 in on a US phone) and the chart axes. The status thresholds are unchanged: Health stores metres per second and centimetres, and only the words change. Found while taking the 1.14 App Store screenshots. `GaitUnitsTests` covers both; making speed always km/h turned it red.
- Badges pinned on the Badges screen show on Home again, at the right of the streak row in the Today card: up to two, each as its emoji in a progress ring (green once earned). The Badges screen has always said "Pin up to 2 badges to your home screen" and kept saving the pins, but Home stopped showing them in the 2026-09-01 Home de-clutter (1169934), so pinning did nothing visible for a month. Found in the 2026-10-07 App Store listing audit, which had to drop "Pin your favorites to the home screen" from the description. The ring is now one shared piece (`WktBadgeRing`), so the Badges grid and Home draw a badge the same way. VoiceOver reads the pins with the streak row ("Pinned badges: First Steps, earned; Century Walk, 96 percent"). Checked on the simulator in light, dark and Accessibility Large text with one earned and one unearned pin.
- The privacy policy no longer says Apple Maps powers "street-level Look Around previews". Wockett has no Look Around feature (no `MKLookAround` code anywhere); the line now lists what MapKit is actually used for: route generation, directions, place search and nearby places, and directions to trails. Found in the 2026-10-07 App Store listing audit, which also drops the same claim from the store description, so the policy, listing and app agree before 1.14 goes to review.
- Goal and badge percentages now agree everywhere and never say 100% before the goal is met. Each screen did its own rounding: Home rounded and the pet detail truncated, so the same pet read 47% on Home and 46% in its detail; Community's "Next badge" rounded, so a badge at 99.6% read "100%" while still unearned. One rule now (`WktPercent`, in `DesignSystem.swift` so the widget shares it): round down, with a tiny epsilon so 0.29 is 29% and not 28%. Applied to Home's step ring and crew rows, the pet detail, the walk summary's pet rings, the day and week calendars, the step detail, Community's challenge and badge percentages, the widget, and the VoiceOver labels that read them. Found while taking the 1.14 App Store screenshots. `WktPercentTests` (4 tests) covers it; putting back the old rounding turned 2 red and plain truncation turned 1 red.
- The tip jar no longer has a "Restore tips" button. App Review rejected 1.14 build 182 on 2026-10-08 under guideline 3.1.1: the button called `AppStore.sync()`, which asks for the Apple Account password, and tips are consumable purchases, which cannot be restored that way. Tips are still remembered: the supporter ledger is rebuilt from StoreKit's own transaction history at every launch (`reconcileWithStoreKitHistory`, which needs no sign-in, thanks to `SKIncludeConsumableInAppPurchaseHistory`). `TipJarStore.restore()` is removed with the button so nothing can call the password prompt again. Checked with a UI test that opens Settings → Support Wockett and asserts the button is gone, plus the 27 TipJarStore and SupporterLedger tests.
- The Routes weather tile no longer cuts its condition down to one letter ("P…") when the row is narrow. With the larger Apple Weather credit, the condition is the first thing to go: the symbol already shows it and VoiceOver still reads it, so "Good conditions" stays readable in full.
- A guided walk opens full screen on iPad, like a free walk. It was presented as a sheet, which iPad shows as a small card over Home, leaving the map and controls cramped in the middle of the screen. Found while taking the 1.14 App Store screenshots. On iPhone nothing changes in use: the walk screen minimizes with its own button, as free walks always have.
- Routes frames the suggested loops above the results panel instead of partly behind it. The map left a fixed 420–440 pt at the bottom, but the results panel is about 560 pt tall on an iPhone 17 Pro Max and 710 pt on a 13" iPad, so the bottom of a loop sat under the panel. The panel's height is now measured, as the Trails panel's already was, and the map frames against it, again once the panel has settled, since it appears after the routes do. Found while taking the 1.14 App Store screenshots. Checked with before/after simulator screenshots on iPhone and iPad: before, the route ran under the panel; after, all of it is in view, for all routes and for a selected one.

### Internal
- `scripts/test.sh`, `scripts/lint.sh` and `scripts/ci_pick_simulator.sh` are now thin wrappers around a shared toolkit in `~/.claude/toolkit`, configured by the new `.claude/app.json`. The same hardened runner now serves Joe's other app too, and neither repo depends on the other. Usage is unchanged. `lint.sh` compares `app.json`'s exclusions with `.swiftlint.yml`'s and aborts when they differ, where it used to compare against a list hardcoded in the script. `test.sh` gained one check: a run of 0 tests is a failure, because a test filter that matches nothing still makes xcodebuild print TEST SUCCEEDED. `.gitignore` now keeps the rest of `.claude/` (local settings, stray worktrees) out of git. `app.json` also carries the review checklist the `critic` agent (formerly `wockett-critic`) applies to Wockett.
- `SmokeTests.testAccessoryBar` now says what was on screen when its last step fails, instead of only "Exceeded timeout of 10 seconds". That step, the mini tile going away after Done, failed once on Xcode Cloud (PR #87, 2026-09-27, a change with no app or test code) and passed on re-run. The cause is not known yet. Locally it passed 33 of 33: 20 repeats, 3 with 10× slower animations (which changed nothing, since the app turns animations off under `-WKTUITest`), and 10 on a freshly erased simulator, as Xcode Cloud uses. It also passed 5 of 5 with the app modified to end the session while the reopened session sheet was still up, which disproved the most likely theory, which was that the reopened sheet saw no session and quietly started a new Free Walk. Locally the tile is gone at the first check, about 1 s after Done, so a 10 s miss is a stuck state and a longer timeout would not fix it. On failure the test now attaches a screenshot and the accessibility tree, and the failure text lists which of summary, session, Home and Community are up, any alerts, the session timer, and the tile's label. That text reaches the GitHub check-run summary, so the next failure can be read with `gh api`. Checked by stopping the app from ending the session: the test failed with "summary.root=false session.root=false home.statCard=true … tile label 'Return to Free Walk'".
- Trail pack tests no longer depend on what is installed on the simulator. `TrailPackLibraryTests` read the app's real Application Support, so an "nc" pack left there by manual testing on 2026-09-27 made `loadBundled` open an extra region, and the tests failed twice on the shared simulator. Each test now gets its own empty packs directory, deleted when the test ends. Under `-WKTUITest` the app's shared library also uses a fresh, empty directory, so the smoke tests see only the bundled packs. `isWKTUITestMode` is compiled out of Release builds, so shipping behaviour is unchanged. Break-checked by planting an installed `nc` pack in the simulator's app container. With a copy of the bundled pack, the old tests failed 1 of 7 and the new ones passed 7 of 7. With a corrupt pack, the old code failed 4 of 7, including `testTrailsList` ("No trails listed near downtown Raleigh"), and the new code passed all 7.
- `docs/ci.md` no longer carries the App Store Connect team ID or the `main` ruleset's ID, and the website no longer serves it. The repo is public, and GitHub Pages was publishing the file at `wockett.app/ci.html` (HTTP 200 on 2026-09-26), so internal CI notes sat on the app's customer-facing site. Neither ID grants access on its own, but neither needs to be public: the ruleset ID is one `gh api` call away, and the team is the one App Store Connect opens to. A new `docs/_config.yml` excludes `ci.md` from the site; the privacy policy and home page are unaffected.
- Routine PRs merge themselves. Claude queues GitHub auto-merge when it opens a PR (`gh pr merge --auto --squash`), and GitHub squash-merges once the three required checks pass. Nothing about `main`'s protection changed. Joe asked for this on 2026-09-27. By the time he clicked Merge, the checks had already passed and he was not reviewing the code, so the click only added waiting. `main` is not what users get: a change reaches them only through a Release Flow build, TestFlight QA and Submit, which are still Joe's. The release PR is never auto-merged, because merging it is the decision to ship. "Hold #N" turns auto-merge off for one PR. If Claude Code's safety check refuses to queue it, Joe merges that PR by hand (added 2026-09-28, after it refused two PRs that day; a brief switch back to Joe merging everything was reverted once it turned out auto-merge had worked on 12 PRs). The repo's "Allow auto-merge" setting was turned on the same day.
- Changelog entries now go in their own file in `changelog.d/`, one per change, and the release PR gathers them into `CHANGELOG.md`. On 2026-09-27 three PRs in a row (#90, #91, #92) conflicted at the same line of `[Unreleased]`, because each open PR added its entry there. A conflicted PR cannot auto-merge, so auto-merge would have stalled on exactly that. `changelog.d/README.md` has the format.
- `CLAUDE.md`'s Process section now imports the shared `PROCESS.md` from the toolkit (`FreeScoopDev/app-toolkit`, at `~/.claude/toolkit`) and keeps only what is Wockett's: the required check names, the Ship Path link, the App Store lookup ID, the Slack channel, and the emergency-archive history. The process had just been edited separately here and in PlowR (#93, PlowR #20), and every future app would have needed a third copy. `CLAUDE.md` also tells a session to read the file directly if the import did not load. `.claude/app.json` gained `github` and `requiredChecks`, which `repo-check.sh` compares with GitHub's "Protect main" ruleset.
- Pull-request tests run on GitHub Actions (`.github/workflows/tests.yml`, job "Tests (iOS)") instead of Xcode Cloud. On 2026-09-28 the Xcode Cloud usage page showed 18 h 19 m of the 25 included hours used this period: 150 `CI Tests` builds at 7 minutes each, and 6 Release Flow builds totalling 14 minutes. When the hours run out the required check never reports and every PR sits at "Expected" until the month resets, with the manual archive from Joe's folder as the only release path left. The repository is public, so GitHub-hosted runners are free, macOS included, and the `macos-26` image ships the same Xcode 26.6 (17F113) that Xcode Cloud pins; that removes the 2026-09-04 reason for leaving GitHub Actions, which was 10x billing on a private repo. The job runs the full `PoCSquat` scheme through the shared toolkit's `bin/test.sh`, pinned to one toolkit commit, so CI and a local `scripts/test.sh` judge a run by the same three signals. Docs-only changes skip the macOS job: a job skipped by `if:` reports Success and still satisfies a required check, where a path filter on the trigger would leave the check "Expected" and block the merge. The classifier (`.github/scripts/classify_changes.sh`) runs the iOS job for anything it does not recognise, including an empty diff. Changes under `tools/` run the trail-pack builder's 57 Python tests on Linux, which nothing in CI ran before. Signing is left at its defaults: a simulator build is ad-hoc signed with its entitlements and needs no certificate, which is all a runner has. `CODE_SIGNING_ALLOWED=NO`, which the 2026-09-04 workflow used, was tried first and crashed the app at launch in the local run: `CKContainer(identifier:)` traps when the iCloud entitlement is missing, and since 1.12 `TrailPackLibrary.shared` creates one inside `SquatCounterApp.init()`. An unsigned build has no entitlements at all, so every unit test's host app and every UI test died before the first screen. The check is advisory in this change; it becomes required, and Xcode Cloud's `CI Tests` workflow is switched off, once a deliberately broken test has been seen to turn it red.
- `Unit tests (iOS)`, the GitHub Actions job that runs `WockettTests`, is the required test check on `main` in place of Xcode Cloud's `Wockett | CI Tests | Test - iOS`; `UI smoke tests (iOS)` runs `WockettUITests` beside it as a second, advisory job. The check was proven first: a throwaway PR with a deliberately broken unit test (#96) turned it red, and the failed run uploaded its log and xcresult bundle, because the toolkit's `bin/test.sh` now writes them under `TEST_OUTPUT_DIR` (Apple's `mktemp -t` ignores `TMPDIR`, which is why the first failure uploaded nothing). The UI job is advisory because three full-scheme runs on the free `macos-26` runner took 32 to 42 minutes against Xcode Cloud's 7 and the UI target misbehaved each time (a 324 s smoke test, a test runner that never started, a UI query timeout), while the unit target passed every time; `docs/ci.md` records the numbers and the rule for promoting it. `ProEntitlementStoreTests` polls for up to 30 s instead of 5, because the loaded runner missed the shorter window once. Xcode Cloud's `CI Tests` workflow now runs the full scheme once a day on `main` instead of on every pull request, so the 25 included compute hours a month go to that daily run and to Release Flow archives. `CLAUDE.md` and `docs/ci.md` describe the new shape.
- Tests that could not fail no longer count as coverage. On 2026-09-28 three test-auditor runs broke the production code one line at a time in a throwaway copy and watched which tests went red; 70 of 77 did, and the rest are fixed or gone here. `WalkPersistenceStore` and its eight tests are deleted: nothing in the app called the store (the auditor compiled the whole class out, and the app still built), so its tests guarded code no user path ran. `restoredPausedDuration_elapsedHonestyInvariant` recomputed its own answer and stayed green when the session stopped subtracting pauses from elapsed time; it now restores through `NavigationSessionManager.applySnapshot` and checks the elapsed time and the breadcrumbs that come back. `goalMet_nilForFutureDay` passed nil steps, so the future-day rule it names was never reached; it now gives the future day a step count. `progress_zeroForFutureDay` was a copy of another test and is gone. The colour-index test compared a value with itself; it compares with the palette. `deniedAddFailsAndStoresNothing` stayed green when either of its two guards was removed; it now checks that a denial returns before the center is touched, and a new test covers the other guard, a request the center refuses. The off-trail test's "pending request removed" line was satisfied by the two schedules above it, not by `withdraw`; it counts the cancels. Two ledger gaps are closed: `pointsToPro` cannot go negative past the threshold, and entries handed back out of order are sorted on load. Two force-unwraps in the snapshot tests are `try #require`, so a nil reads as a failed expectation instead of the test host crashing. Each rewrite was checked the same way the audit was: the auditor's mutation was applied again and the new test went red, then the code was restored.
- Every app-group key lives in one file compiled into both the app and the
  widget (`AppGroup.swift`, beside `DesignSystem.swift` and
  `ProEntitlement.swift`), so the two processes cannot disagree about a
  name again. `WidgetSnapshot` is the one writer of the widget's numbers.
- The Control Center request keys, the Siri steps fallback and the
  background refresh's day boundary now go through `AppGroup.swift` and
  `StepManager.trackingDayStart()` instead of their own copies of the
  strings and the 3 AM rule, finishing the widget-refresh change.
- A walk ends one way: `ActiveWalkStore.end(.save / .discard)`. The walk
  screen's Finish and Discard, the break prompt, the driving banner, route
  completion, the mini tile and the Live Activity each re-implemented the
  sequence, and each left something out.
- Measured, and left alone: the Live Activity calls at walk start (about 20 ms
  of main-thread waiting per walk under heavy load) and creating a
  `CKContainer` (4 ms across five launches). Both are synchronous system calls
  on the main thread, like the permission reads fixed in #111 and #112, but
  far too short to freeze the app.
- `CLAUDE.md` records why that gap happened (Production only gets what a
  Debug build synced to Development before a deploy) and how to catch it:
  run the toolkit's `cloudkit-schema-check.sh` against a fresh Production
  export whenever a release adds or changes a SwiftData model.
- New shared design pieces in `DesignSystem.swift` and `PoCSquat/Design/`: a
  named type scale (`wktMetric` … `wktLabel`), `WktSpacing`, the `earthRaised`,
  `earthTrack` and `earthStroke` colours, `WktStatusChip`, `WktPrimaryButton`
  and `WktIconBadge`. `wktCard`, `WktSectionHeader` and `WktProgressBar` were
  upgraded in place, so the roughly 15 screens that use them changed too.
- Removed code that only the old Home used: `JourneyTrackView` and its hourly
  step service, `BannerTitleView` and the timer that rotated it, and the three
  weather cards.
- The walk UI tests now select Walk, check that no session has started, then
  press `home.start`. Seeing them fail when the picker starts a session by
  itself was part of verifying this change.
- New shared pieces: `WktSection` (a heading over its cards), `WktDivider`,
  `wktChoiceBackground(selected:)` (one option in a set the user picks from),
  `WktSecondaryButton`, `WktPillButton` (a small action inside a row),
  `WktEmptyState`, and `WktPrimaryLabel` / `WktSecondaryLabel` for a
  `ShareLink` or other control that is not a plain `Button`. Home now uses
  `WktSection`, `WktDivider`, `WktPillButton` and `wktChoiceBackground` too, so
  the two tabs cannot drift apart.
- New shared pieces: `WktGoalRing` (now also on Home), `WktRoundIconButton`,
  and the metric-screen set in `Design/WktDetailPieces.swift` (`WktMetricHero`,
  `WktStatGrid`, `WktBulletList`, `WktNumberedList`, `WktInfoSection`).
  Recovery's detail sheet and the gait detail screen each drew their own copy
  of these. `WktIconBadge` takes a size and a model-supplied symbol name.
- `TodayHeroView.swift` is now `Health/RecoveryViews.swift`: since #115 it only
  held the Health tab's recovery card and its sheet. Its 17 hard-coded SF
  Symbol names, and 4 in `DayDetailSheet`, go through `WktSymbol` (new case:
  `.night`).
- New shared pieces: `WktBanner`, and a `tint` on `WktPillButton` (red to end
  something, cream for "Not now"). `WktSymbol` gains `.cadence`; the indoor
  walk's 9 hard-coded SF Symbol names go through `WktSymbol`.
- New shared pieces: `WktSegmentedPicker`, `WktChoiceChip`, `WktFlowRow` (wraps
  chips) and `WktIconStatTile`, which the walk summary, the indoor summary and
  Share Route now all use. `WktSymbol` gains `.hiking` and `.mountain`; route
  difficulty no longer names SF Symbols itself.
- A pet's detail ring is the shared `WktGoalRing`, which now takes a tint (a
  pet's own colour; the user's goal stays orange). The last hard-coded SF
  Symbol names in the app, in `PetDetailSheet`, go through `WktSymbol`, so
  there are none left.
- New shared piece: `WktListHeader`, a `WktSectionHeader` in a system List's
  section header slot.
- The v1.10 `wktDisplay` (Rounded Black) and `wktTechnical` (SF Mono, all caps)
  fonts are deleted from `DesignSystem.swift`. With the widget converted,
  nothing used them, and keeping them invited the old style back in.
- This completes the rollout of the 2026-09-30 design system to every screen
  (#115–#123).

## [1.13] - 2026-09-26

### Added
- The Community tab is a dashboard instead of four menu rows. Only one of those rows ever showed anything live; the other three said the same thing whatever was happening. Joe chose the layout ("A+") from mockups on 2026-09-26. From the top:
  - A You card: your community name, streak, badges earned, challenge rank and the wocketts your shared routes have received, plus Start a challenge and Share a route.
  - Your challenge: a progress ring, your rank, the time left, and a friendly nudge such as "A 40-minute walk puts you past SwiftFern into #3". Competitive on purpose. If you haven't joined one, it lists the running challenges instead.
  - The next badge, the one closest to done, with the two after it.
  - Walks with the crew: each pet's last 7 days as walks, distance and a bar per day, and how many walks the pets took together.
  - The three latest community milestones, with likes.
  - Top community routes as a sideways row: those starting within 25 miles first, ranked by wocketts, then the rest in the same order. Ranked by wocketts alone, the row opened on routes 168 miles away.
  - Official trails nearby, from the bundled packs. Tapping one opens it in Routes → Trails (new `RoutesDestination.trails`).

  Every section is Home's card with Home's small spaced-capitals label and green link, now shared as `wktCard()` and `WktSectionHeader`, so the tab looks like the rest of the app rather than an approximation of it. There is no new CloudKit data: opening the tab makes three public-database reads, cached until pull-to-refresh, and a section whose read fails hides without taking the rest down. The badge count now leaves out walks flagged as driven, as the Badges screen always did; the two counts could disagree before. Two icons joined `WktSymbol`, `wockett` and `like`. `CommunityHubSummaryTests` cover badge order, the flagged-walk count, rank and the nudge, the crew's week and route ranking, and each failed when the rule it guards was broken on purpose.
- Off-trail alerts and trail-aware progress on trail walks (Joe, 2026-09-24). If you are more than 50 m from the trail for 20 seconds, Wockett tells you: a banner ("You're off Tulip Poplar Trail — the trail is about 350 ft to the east"), a warning haptic, the same words spoken when voice cues are on, and a Time Sensitive notification when the phone is in a pocket. An arrow points the way back relative to where you face when that is known, and a dashed orange line on the map runs from you to the nearest point of the trail. Being back within 30 m for 5 seconds clears it with a spoken "Back on" and a success haptic; the gap between 50 and 30 m keeps it from flickering at the edge, and the thresholds are generous because trail data can sit tens of metres from the ground path. It can be switched off in the pulled-up panel. Progress on a trail walk is now measured along the trail: remaining distance and distance to the next checkpoint follow the trail's bends, and a checkpoint counts once your position along the trail has passed it, where before it had to be passed within 60 m and a missed one stalled the session. Where a trail doubles back beside itself, the stretch you are following is preferred over the nearer-looking one opposite, within a 250 m window; a wider window was tried first and took in the far side of a hairpin, the exact jump it exists to prevent. Progress does not move while you are off the trail, because the nearest point can then be a different stretch (on the simulator it was 35 m further along) and would tick off checkpoints never walked. Two bugs were found on the simulator before this shipped: the 20-second rule only ran on new location fixes, and someone who wanders off and stops gets none (the session asks for one every 5 m moved), so the check now also runs on the session's one-second timer; and the progress jump above. Checked on the simulator by replaying a walk along Tulip Poplar Trail, off it 99 m and back: the banner, arrow and dashed line appeared, and cleared on return. 14 unit tests, including the real bundled Tulip Poplar loop and a hairpin; breaking the window, the delay, or the off-trail progress hold turns them red. Prompts at forks ("keep left") are not here: they need the trail network's junctions, which is the routing-graph work, still to come.
- The session screen is redesigned (option B of the "Active Walk Screen" canvas, chosen by Joe on 2026-09-24). **The panel opens as a glance**: distance, time and pace in large type, a progress bar on a guided route, and Pause beside Finish, so the map keeps most of the screen. **More** (or a swipe up on the panel's header) shows every stat the session tracks — distance, remaining, time, pace, steps, steps per minute, distance to the next checkpoint, time left, stops — and each control as a labelled switch with a line saying what it does, where they used to be six unlabelled icons: voice cues, water breaks, checkpoint markers, the crew, and the owner update on a free walk. A guided walk never showed the distance already covered; it does now. **Finish is protected.** It takes a one-second press, with a fill that tracks the hold and a firm haptic when it completes, and then a confirmation whose default is Keep walking; Finish and save and Discard are the other two choices, plus saving the route to My Routes on a guided route that is not a trail. On a free walk the big Finish button and the red stop icon each ended the session on a single tap, with no confirmation. A quick tap now only explains how to finish. VoiceOver's activate goes straight to the confirmation. **A heading beam** on the user's dot, on guided and free walks alike, shows which way they face: the compass when it gives a reading within 45°, otherwise the direction of travel from the last few metres of the track, and nothing rather than a guess when standing still. MapKit only draws a heading in follow-with-heading mode, so the dot is Wockett's own. A **North up / Heading up** button turns the map with the person, a recentre button follows them again, two-finger rotation works, and the compass appears to get back to north. Checked on the simulator on a Tulip Poplar Trail walk: the glance and pulled-up panels, the beam following the replayed direction of travel, the heading-up switch, a quick tap on Finish doing nothing, and a one-second hold opening the confirmation. The simulator has no compass, so the map turning with a real heading needs a phone. The first cut drew the dot in a 96 pt annotation view, and MapKit hid the route's Start and checkpoint pins that collided with it when zoomed out; the view is now the size of the dot and the beam draws outside it. 6 unit tests cover the heading choice (compass validity, bearings, direction of travel, standing still, a turn showing at once). The walk UI tests now finish by holding and confirming, and assert that a plain tap on Finish neither ends nor asks to end the session — with the hold set to zero on purpose, that assertion goes red. The old end-of-walk alert, stats bar and stat cell are removed; nothing else used them.
- Start a walk on a trail. When you are within 150 m of a trail, its screen in Routes → Trails offers Start Walk (or Run or Ride, following the activity) in place of Directions. The session follows the trail's own line: it starts at the trail point nearest you, goes all the way round a loop or to the farther end of a line, and draws that line on the walk map. Every other guided route asks MKDirections for the way between its waypoints, which routes on Apple's street network and would have pulled a trail walk onto the roads beside it; a trail walk carries its geometry on `NavigableRoute.path`, and its waypoints are only checkpoints, about 800 m apart. A loop always gets at least two checkpoints past the start, because with only the start the session's first target would be where you stand and the lap would end at once. Trail walks use a 60 m arrival radius instead of 30 m: trail data and the ground can disagree by tens of metres (2026-09-24), and a missed checkpoint stalls a session. For a grouped trail, the section you are at is the one walked. The line is kept in the crash snapshot, so a resumed trail walk still follows the trail. Snapshots written before this still restore. History records a trail walk's checkpoints, like every guided walk, and not its full line: the summary's "Save as Custom Route" saves those points for MKDirections to join, and a trail's dozens of vertices would come back routed on streets, one request each. Keeping a trail's shape belongs with Save to My Routes. For the same reason the end-of-walk dialog leaves out "Save Route & End" on a trail walk; it would save the checkpoints as a street route. Checked on the simulator by standing at Tulip Poplar Trail, starting the walk and replaying a walk round the loop at 2.5 m/s. 11 unit tests, including a plan built from the bundled pack's real Tulip Poplar loop; removing the path from the snapshot, or dropping the loop's minimum checkpoints, turns them red. Save to My Routes is not in this change: saved routes sync through CloudKit, and keeping a trail's line there needs a new field and a Production schema deploy, which is its own decision.
- Routes → Trails. A Routes | Trails switch at the top of the Routes panel lists trails within 10 miles, nearest first, straight from the region packs on the phone, so the list appears instantly and works with no signal. It follows option A of the "Trails in Routes" design Joe chose on 2026-09-23. The filter chips are Loops, Paved, Unpaved, Under 2 mi (Under 3 km in metric locales) and Hide no-dog trails. The dog filter hides only trails tagged "no dogs" rather than showing only dog-friendly ones: 8,997 of the 9,328 bundled North Carolina trails say nothing about dogs, and none is tagged off-leash, so a "dog-friendly" filter would have emptied the list. A pack stores a long trail as several sections (Walnut Creek Trail is four inside ten miles of downtown Raleigh), so sections of one trail are grouped by default into one card with the total length. Sections join a group only when they share a name *and* lie within 400 m of each other, so the recurring "Main Trail" in two different parks stays two cards. "List sections separately" in the list's menu turns grouping off, and the setting is remembered. Paths under a quarter mile (400 m in metric) are hidden by default, judged on the grouped total so a short piece of a long trail still counts: on the simulator from downtown Raleigh the list opened on two City Cemetery drives (500 ft, 0.2 mi) and a 250 ft connector ahead of Rocky Branch Trail, and 304 of the 530 sections within ten miles are that short. Joe chose the cutoff on 2026-09-24; "Show short paths" in the same menu brings them back and is remembered. A trail's detail shows its length, walking time, steps and surface. Its dog rule is shown as fact only when the data tags it; otherwise it says the rules aren't listed and to check the signs at the trailhead. "Directions to the trail" opens Apple Maps at the trail's nearest point. The map draws every listed trail and highlights the chosen one, and a tap on a line opens that trail. In Trails mode Apple's base map is muted and each trail is a green line on a light casing. On the simulator Joe saw our lines running beside Apple's own path drawing; the pack matches OpenStreetMap to 0.6 m (Tulip Poplar Trail, checked against the source extract), so the gap is OSM and Apple disagreeing, and MapKit offers no way to snap to Apple's paths. The casing and muted base make that read as a highlighted trail rather than two competing lines. A new list (opening Trails, a filter, a new location) frames the five nearest rows and the person in the part of the map the panel leaves visible, because the map had stayed where it opened, behind the panel, and a filter's results could all be off screen. A chosen trail is framed the same way, using the panel's measured height (a fixed 480 pt cut a 1.1 mi loop off at the top), and Back returns the map to where it was. The detail's back button says "Back", not "All trails", which is a competitor's name. The OpenStreetMap credit under the list and the detail comes from the packs, never from copy. **Start Walk** and **Save to My Routes** are deliberately not here yet: every walk today is routed between waypoints by MKDirections, which would drag a trail walk onto the streets, so they came with trail-following navigation: Start Walk is the "Start a walk on a trail" entry above, and Save to My Routes is still to come. 18 unit tests cover grouping, the short-path cutoff, filters and the finder against the fixture pack, plus a UI smoke test that opens a real bundled trail from downtown Raleigh. Under `-WKTUITest` the Trails list searches from Raleigh, because RouteManager's stub location (Times Square) has no trail pack.

### Changed
- Routes, Trails, Nearby Places, Search a Place and My Routes now use the app's own type, colours, icons and cards, the ones Home and the Community hub use (following the Community hub redesign). Joe's standard is that shared components look the same everywhere they appear, and these screens still drew their own: system fonts, four different card corner radii (10, 12, 14, 16), stock orange and red, two hand-picked purples and blues, and a few icons named by string outside `WktSymbol`. Text is now Wockett's rounded type (`wktHeading` for titles, `wktBody` for labels and buttons), the Community Routes row, the trail cards, the trail's stat, dog-rule and sections panels, the nearby-category tiles and the route detail's info tiles sit on the shared `wktCard()`, and the trail's "N sections nearby" and My Routes' two list headings are the shared `WktSectionHeader`. A trail's Length / About / Steps tiles show their number in the Display type the Community hub's stat tiles use. A failed share is orange (`earthOrangeFill`) instead of red, since the app has no destructive red. Nothing behaves differently and the layout is the same apart from a card's padding changing by 2 pt here and there; every UI-test identifier is where it was. The large empty-state icons and the category emoji keep their sizes, because `.wktIcon` stops at 26 pt; the map's own line and marker colours are untouched.
- The Health tab, a gait metric's detail, the step-goal sheet opened from Home and Activity History now use the app's shared card, section label, fonts and icons, following the Community hub redesign. Each of these screens drew its own card (radius 10, 14 or 16 where Home uses 18), set its section titles three different ways, and used system fonts where the rest of the app uses Wockett's rounded and mono type, so moving from Home or Community into Health looked like a different app. Joe's standard is that shared components look the same everywhere they appear. Cards are now `wktCard()`, labels such as "30-Day Trend", "Last 7 Days", "Your Journey in Perspective" and the log-a-walk sections are `WktSectionHeader`, and text uses the `wkt` font tokens. The hardcoded icon names went into `WktSymbol`, which gained `arrowUp`, `arrowDown`, `arrowRightCircle`, `dotted` and `chartBar`; `GaitStatus` now names its icon as a `WktSymbol`, and RecoveryCard's `systemImage:` string is derived from it. Layout, data and behaviour are unchanged. Charts keep their own styling; only the fonts of their axis labels and "Good" marker moved to the tokens.
- The Community detail screens (Streaks & Badges, Achievement Feed, Challenges and a challenge's page, Community Routes) and the route cards now use the same pieces as the redesigned Community hub, because shared components should look the same everywhere they appear. Cards are the hub's `wktCard()`; section titles are its small spaced-capitals `WktSectionHeader`; progress bars are `WktProgressBar`; text uses the app's rounded type (`wktHeading`/`wktBody`/`wktTechnical`) instead of the system's; and icons come from `WktSymbol`, with emoji that were only decoration (streak tiles, personal records, empty states, goal types, leaderboard medals, which are now gold, silver and bronze rank chips) replaced by symbols. Emoji people choose, such as a badge's or a challenge's, stay.
  - A challenge now opens as a page pushed onto Challenges, like every other Community detail, rather than a sheet with its own Done button. Community Routes uses the small inline title, like the other three.
  - Error messages no longer show CloudKit Console instructions, raw error codes or system error text, and "Settings → [Your Name]" (a literal placeholder) is now "the Settings app". They say what happened in plain words and point to Retry.
  - `WktSymbol` gains `send`, `joinPerson` and `anyActivity`, the route cards turn the Health restyle's `arrowUp` for a route's compass heading, and `WktIconSize` gains `.hero` (44 pt) for empty and error states.
- The empty states of My Routes, Activity History, a route's run history and Search a Place draw their icon at the shared 44 pt `WktIconSize.hero`, like the Community screens' empty and error states, instead of hand-set sizes of 44 to 64 pt in a faded grey. Each screen had picked its own size, so the same kind of screen looked different depending on the tab. A route's run history also moves its two lines of text onto the app's type, as the other empty states did in the restyle, and the icons are hidden from VoiceOver, which reads the text below them.

### Fixed
- The "Goal" label on the Health tab's step charts (the week chart and "Last 30 Days") no longer sits on top of the "10K" axis label. It was drawn at the right-hand end of the dashed goal line, which is where the chart puts its step labels, so the two overlapped whenever the goal was a round number the axis also labels. It now sits just above the left end of the line.
- Home's step timeline shows "Now" on one line. Each hour gets a 1/24 slot of the width, narrower than the word, so it wrapped to "No" over "w". The hour labels now keep their natural width, and the empty slots beside them give way.
- Position on a trail walk or a recorded route is tracked as a sequence of fixes, not decided one fix at a time. On 1,233 simulated walks each way round 411 real North Carolina loops, from random starting points with ±5 m GPS wobble:
  - backward walks that never finished went from 185 to 4
  - walks that said "Walk complete" before halfway went from 17 to 0 (the worst on the previous code finished 1% of the way round)
  - a change of mind, a restore, or walking home on the "wrong" side failed in 18 of 33 probes on the previous code, and 3 now

  **How it works.** Several guesses of where the person is stay alive at once. Each fix scores every guess by how far the fix is from the line there, and by whether getting there means travelling along the line about as far as the person actually moved. A step backwards costs 2 plus 0.18 a metre. On a loop the long way round is scored as well as the short one, but only once enough time has passed to walk it: a walk's first fixes near another stretch of a small loop were being credited with most of the loop. The cheapest guess wins, and one that loses a fix can win the next. Progress is the distance walked along the line, not the nearest point on it, so being beside a loop's finish is not having walked there.

  **Turning round.** The route turns round when the likeliest guess has been 25 m behind the start for two fixes in a row, and also 25 m behind where that guess's own walk began. The planner starts a trail at its nearest data point, which can be 100 m from the person. On the reversed route the checkpoints start over.

  **Known limits.** These are in the simulations, not reports from users:
  - a GPS gap of more than about 70% of a small loop still reads as walking back (381 of 411 loops are fine at 70%; the previous code managed 389)
  - 35 of 1,233 backward walks turn round more than 60 m later than they should
  - 18 finish early, never before 55% of the way
  - walking home 20 m from the return line of a recorded out-and-back counts backwards

  **The session's steps are shared.** The checkpoint step (`WaypointStep`, which also builds the "WP n/N" label) and turning round (`TrailProgress.turnedRound`) are functions that `NavigationSessionManager` and the tests both call. A restore passes when the walk was saved, so a person who walked on while the app was closed is not read as walking back.

  **Reviews and testing.**
  - The design went through four adversarial reviews. Each found cases the previous round broke, and each is now a test that failed first: a never-15-m-forwards rule that stranded 138 of 1,035 backward walks, a shared origin that delayed turns by up to 920 m, the shorter-way-round rule turning a forward walker round after a long gap, crediting the long way round at the start, and a checkpoint label that read "WP 0/5".
  - The app's tests walk whole routes through the shared steps with realistic timing (a fix every 3.6 s):
    - out-and-backs with lapses and restores
    - changes of mind
    - starts before and after the planned start
    - gaps of 55% and 70% of a loop
    - restores followed by walking on
    - a small loop started 60 m behind its start
    - walking home on the outbound side
    - 36 random walks on Tulip Poplar, Jailbreak Loop and Rob Wallace Park
  - Seventeen deliberate breaks each turned a test red. One did not: taking the origin from the furthest-back guess instead of each guess's own, which the per-metre backward cost now makes behave the same.
  - Three tests dropped by mistake during the rebuild were restored.

- Leaving the trail while the walk is minimized to the mini tile now brings the "Off <trail>" notification. The notification used to go out only when Wockett was in the background, and the off-trail banner is only on the session screen. So someone who minimized the walk to look at another tab got a haptic and, if voice cues were on, a spoken line, but nothing to read. In-walk notifications already show while the app is open. The session now knows whether its screen is showing (`isSessionScreenVisible`), and the rule is one tested function, `shouldNotifyOffTrail`.
- A saved route's history button says "View History", and the screen it opens is "Route History". Both used to say "Run History", even on walking routes. The label is neutral rather than following the route's activity because a route's sessions can mix walks, runs and rides. The language guard in CI now also rejects "Run History", as it already rejects hard-coded "Walk" copy.
- Editing a saved route's waypoints in the route builder now sticks. The edit showed straight away, but `CustomRouteStore.update` saved only the name, distance, loop setting and activity to the database, never the points. So after the next launch the route came back with its old shape and the new distance, which no longer matched each other. It was found in the 2026-09-25 review of #66. The new `CustomRouteStoreTests` reopen the store from the same database, as a relaunch does, and failed before the fix.
- Walks saved to Apple Health now include their map. Wockett has built a GPS route for every walk since Health saving arrived, and the Health permission text promises one, but the app never asked Health for permission to save workout routes. Each route was refused when the walk finished, the refusal went only to a log line, and the workout reached Health without a map. The release audit for 1.13 found it. Workout routes are now in the permission request. People who already allowed Health access see one prompt, for just this, the next time Wockett asks.
- A trail walk, or a walk on a recorded route, no longer ends as "Walk complete" the moment it starts. On a loop, and on a recording that ends at the door it began at, the start is also the finish, and the first GPS fix was placed on the nearest stretch of the line anywhere: when that was the closing stretch, every checkpoint counted at once and the walk finished on the spot, saving a near-zero walk to History and Health. The 2026-09-25 review of #65 and #66 found it, and a simulation of a loop that ends at its start put about a third of starts on the finish; the tests had missed it because each one began exactly on the first point of the line. Position along the line now only moves by being walked. It starts at the start of the line and follows on from where the person was. When two stretches are about equally near (within 15 m), the one nearest where the person should be by now wins: their last position plus the distance moved since. That keeps a loop's start from reading as its finish, and it counts an out-and-back's way home once the person is past the turn. A fix on some other stretch counts only after three fixes agree. So does a step forward longer than the person could have walked, such as one fix drifting toward a switchback's next leg 30 m away. A shortcut or a start in the middle still works, but GPS noise cannot move anyone across the line. The finish never counts on the same fix as another checkpoint.
- After a gap in fixes (lost signal, a detour off the trail, walking on while paused), an out-and-back no longer jumps to its way home and ticks off checkpoints early. The look-ahead widens by twice the straight-line distance moved since the last counted position; it does not widen with time, so someone standing at the start of a loop cannot reach its finish. A walk restored after a crash picks up at its saved position along the line (`ActiveWalkSnapshot.trailAlong`, optional so older snapshots still load; for those it uses the last checkpoint passed) instead of from the nearest stretch.
- Setting off round a loop the other way works. The route used to follow whichever direction the trail data happens to be stored in, with nothing telling the person which that was. Going the other way counted every checkpoint within 30 m, then "remaining" grew as they walked, and the walk never finished. Now, if the person is still within 15 m of the start and three fixes agree they are in the line's far half, the session turns the route round (`NavigableRoute.reversedAlongLine`). The map redraws its checkpoint pins in the order they will now be walked. This covers recorded routes that come home as well as trail loops.
- A walk on a recorded route that was cut short by a crash, and not reopened for four hours, is saved to Past Walks as the line walked. The crash salvage used to save only the route's 2–5 checkpoints, so the walk's share card drew a triangle, and restarting it had too few points to be recognised as a recording and was routed on streets. Every place a walk is saved now uses one rule, `NavigableRoute.historyWaypoints`. It had been written out by hand in two places, which is how the third was missed.
- The off-trail alert no longer goes off wrongly after a pause. The 20-second clock carried on across a pause, and the first tick after resuming used the distance from before it. Someone 55 m off for 10 s who paused, walked back and resumed got "You've left…". Pause and resume now start the clock over.
- Turning off-trail alerts off clears the banner within a second. Before, it stayed until the person moved 5 m.
- Poor-accuracy fixes no longer count toward leaving the trail. Under tree cover a fix can be 40 m out, and 20 seconds of those drifting past 50 m raised the alert on someone standing on the trail. Leaving is now judged on the distance minus the fix's uncertainty. Coming back is judged as measured.
- "Off the trail" notifications no longer pile up on the lock screen. Each used a new identifier and none was ever removed. Now there is one (`NotificationKind.offTrail`): a new one replaces the last, and it is withdrawn from the lock screen when the person is back on the trail, when they pause off it, and when the walk ends.
- The off-trail arrow turns the short way. Going from facing 355° to 5° with the trail due east made it spin 350° the long way round (`ArrowTurn`).
- A walk saved with "Save as Custom Route" draws and walks as the line you walked. The route keeps every point the walk recorded, one per ~5 m (the location filter has been 5 m in every version), and My Routes and the walk screen then asked MKDirections for the way between each consecutive pair. Apple refuses an app more than 50 requests in 10 seconds: on the simulator a replayed 1-mile walk saved 311 points, and opening it sent 310 requests, 260 of them refused in the same second. The map drew a line for the first few hundred metres under a cloud of numbered pins, Start Walk drew nothing, and opening the walk screen had another 260 refused. Such a route is now followed as its own line, the way a trail walk is (`NavigableRoute.path`), with checkpoints about 800 m apart. Checked the same way after the fix: a replayed walk saved as a route (325 points) opens with the whole loop drawn and pinned at 3 checkpoints, Start Walk follows it, and Apple throttled nothing. (Its log records only refusals; that no request is sent at all is from the code, which has no MKDirections call on this path.) The route is recognised by its points (`RecordedRoute`: at least 10, median spacing 15 m or less) rather than marked when saved, and that was chosen over a new stored field. A field would need a CloudKit Production schema deploy in both the private database and the public Community one, and would leave every route already saved unmarked. Recognising the points fixes routes people have already saved, recorded routes shared to Community, and Past Walks started again, because every guided walk starts in `ActiveWalkStore.beginSession`, which is where the conversion happens. Nothing stored changes, so 1.12 reads the same data it did. The 15 m limit allows a fast ride (15 m between once-a-second fixes is 54 km/h) and stays tight because a hand-built route traced densely along a footpath would otherwise be misread as a recording and lose the builder. Hand-built and generated routes are a few taps, usually hundreds of metres apart, and are routed on streets as before (checked on the simulator with Central Park Loop). One change touches them too: the detail map now zooms to fit the drawn legs as well as the pins, so a leg that detours outside its pins is no longer cut off. Walking a recorded route saves its whole line to Past Walks, not its checkpoints as a trail walk does, so the share card draws the route and starting it again from Past Walks follows it again. "Save Route & End" saves that line too. A new in-memory flag, `pathIsRecording`, tells a recording from a trail's line and is kept in the crash snapshot; older snapshots read as a trail. Because the route now has a line, the trail guidance from the off-trail alerts change applies to it as well: progress is measured along the line, and leaving it by more than 150 ft raises an alert. For a recorded route that guidance says "route" rather than "trail" ("The route is about 0.2 mi to the northeast", "Off-route alerts"); checked on the simulator by standing 0.2 mi off a restarted recorded walk. The pencil on a recorded route now renames it: the route builder asks MKDirections for every leg, so it would have hit the same limit and could never have saved. The detail screen works out whether a route is a recording when it opens, not when My Routes draws each row, because a long ride is thousands of points. One case is left: a walk on a recorded route started under 1.12 and resumed after updating mid-walk keeps its old waypoints for that one walk. Converting a resumed walk would misplace its checkpoint progress. 10 unit tests, seven of them on the real 311-point recording as a fixture. Each of eight deliberate breaks turned at least one red: the spacing limit at 10 m or 20 m, the minimum at 2 or 11 points, the flag not set, History ignoring it, the snapshot dropping it, and the guidance always saying "trail". Removing the conversion from `beginSession` turned one red as well, on the first version of these tests.

### Internal
- The checkpoint logic that used to live only inside `NavigationSessionManager` is now `TrailProgress.checkpointsToAdvance`, a pure function with tests. Eight new tests cover the start of a loop, a short loop, a gap on an out-and-back, a jump needing agreement, a loop walked backwards, the finish needing its own fix, and the snapshot position. Six deliberate breaks each turned the intended test red: no start at the start, jumps accepted at once, no tie-break, no widening after a gap, the finish counting with others, and no reverse detection. `checkpointsByProgress` now walks up from the start rather than beginning 470 m along, which the new rule treats as a jump to confirm.
- These came from the 2026-09-25 review of #65 and #66. There are six new tests, and seven deliberate breaks each turned the intended one red: accuracy ignored, alerts-off keeping the state, a reset that does nothing, the arrow not unwound, salvage keeping checkpoints, a random off-trail identifier, and withdraw leaving the lock screen.
- CI's SwiftLint job runs 0.65.1, the version on Joe's Mac, instead of 0.57.0. `docs/ci.md` and `CLAUDE.md` had said CI ran 0.65.1 since 2026-09-09, but the image was pinned to 0.57.0 when the job was restored (#10) and never bumped. Their note that macOS and Linux disagreed "at the same version" is corrected: tested with a probe commit, 0.65.1 exempts `URL(string: "literal")!` on both platforms and 0.57.0 does not, which is what the 2026-09-09 disagreement was. 0.65.1 still flags an interpolated or variable URL and every other force-unwrap. Locally, 0.65.1 reports 0 error-severity violations on `main`.
- `CLAUDE.md`: the local folder is now `~/Desktop/Apps/PoCSquat`, and Claude's worktrees sit beside it in `~/Desktop/Apps`. Moving the Desktop out of iCloud sync on 2026-09-26 left the old checkout's git data incomplete, so it was re-cloned from GitHub; the new note says why repos stay out of iCloud-synced folders and what the damage looks like.
- A second review, of #67 and #68 as merged, found two problems in #67 before either shipped. Both were confirmed by failing tests on `main`, and both are fixed.
  - A recorded out-and-back never finished. #67's tie rule chose the stretch nearest the *previous* position, which on the way home is always the way-out side just behind the person, so "done" counted backwards. Ties now go to the expected position.
  - A loop under about 350 m walked backwards ticked every checkpoint. Its closing stretch is inside the look-ahead from the start, so the turn-round check never ran. "Set off backwards" is now one explicit rule, `isSettingOffBackward`, which always needs three agreeing fixes.
  - The same pass made four smaller changes:
    - The off-trail notification is withdrawn however the state clears (a `didSet` on `trailProgress`), including when alerts are switched off and when the route is turned round.
    - A pause forgets the last distance as well as the clock.
    - A turn-round the session declines is forgotten (`declineReverse`), so position can move again.
    - Fixes too far apart for anyone to have walked need agreement.
  - New tests:
    - out-and-backs of 400 m and 1 km at 3, 6 and 12 m between the two sides
    - round loops of 150–1000 m walked both ways
    - a switchback drift
    - a declined turn
    - a pause with no fix after it
  - Five deliberate breaks each turned the intended test red: tie-break by previous position, no leap rule, backwards only via jumps, a declined turn remembered, and a pause keeping the old distance.
  - A review of that fix found one more #67 problem. A short recorded route that comes home, under about 270 m (a dog walk to the end of the street and back, or round a block), said "Walk complete" about a third of the way round. `TrailProgress.init` placed checkpoints through the walking rules' tie-break, which put the finish beside the start. Checkpoints are points on the line, so each is now placed at its exact nearest point at or after the one before (`TrailGuide.nearestAlong`).
  - Two smaller changes came with it: a declined turn-round is not requested again, and the first fix after a crash restore gets the leap check.
  - Six new tests cover this: 60–125 m out-and-backs, a block walk, a declined turn followed by walking on, and a leap after a restore. Three deliberate breaks each turned the intended test red.
- `docs/ci.md` records Release Flow's new **TestFlight Internal Testing** post-action, which Joe added on 2026-09-23. Release Flow had no post-action before, so a finished build reached App Store Connect but not the internal testers' TestFlight app. Step 4 of the ship path, testing on a phone, depends on it. This closes one of the two "Still unrecorded" items.
- The release process is simpler, after 1.12 took eight PRs and a manual archive that shipped without a merged fix. Joe's part is now one click per change (Merge) and five steps per release: merge the release PR, do any console step it lists, start Release Flow, test on a phone, submit. Claude does the git work and the bookkeeping. Release Flow is the only release path because Joe changed its Distribution Preparation from "TestFlight (Internal Testing Only)" to "TestFlight and App Store" today. The old setting is why 1.11 never reached the public App Store (live went 1.10 → 1.12), and why 1.12 was a manual archive that built from a working tree Claude moved mid-archive. With manual archives emergency-only, `Versions.xcconfig`'s build number is no longer bumped after each release: Release Flow ignores it. Claude now pushes branches and release tags (Joe still merges every PR), never stacks PRs because `CI Tests` only builds PRs based on `main`, and records the release check in the release PR instead of the Notion SOP Usage Log. `CLAUDE.md` → Process has the steps; `docs/ci.md` has the corrected Release Flow setting.
- `CLAUDE.md`: Claude never changes what is checked out in Joe's `~/Desktop/PoCSquat` and does branch work in a separate worktree, because a manual Xcode archive builds whatever is on disk there. On 2026-09-23 a fast-forward landed 14 s into the 1.12 archive, and build 84 shipped without #53. Also: anything Joe has to do is written as numbered steps, not as a caution to remember.
- The trail-pack download's progress callback no longer reads a captured `var` from concurrent code — the one compiler warning in the 1.12 Release build (`TrailPackLibrary.swift`, an error under Swift 6). `[weak self]` sat on the outer `@Sendable` closure, which makes `self` a captured variable, and the inner main-actor `Task` then read it; the weak capture now belongs to the `Task` itself. Same behaviour, and the build is back to zero warnings. Merged for 1.12 but not in its build: build 84 was archived from the commit before it (see `Versions.xcconfig`), so it ships in the next version.
- `Versions.xcconfig` build number 85. 1.12 went to App Store review as build 84 from a manual Xcode archive, which took the file's value verbatim, so 84 is now taken in App Store Connect. The file's comment records where the build came from (`337f39c`, without #53, confirmed from the archive's dSYM), after 1.10's build number had no recorded origin.
- `docs/ci.md` records a third case of Xcode Cloud never receiving a PR event (#55, 2026-09-23; re-fired by close/reopen, `pending` in 8 s) and corrects two things. Opening a PR within seconds of the push is not the cause on its own: #52 was opened the same way and got `pending` in 15 s. And the earlier advice to check Settings → Webhooks led nowhere: the repository has no webhooks, because Xcode Cloud connects as a GitHub App (`xcode-cloud[bot]`) whose delivery log only Apple can see. It also records the look-alike that is not a fault: a stacked PR whose base is not `main` gets no Xcode Cloud status by design (#53, #54) until it is retargeted.

## [1.12] - 2026-09-23

### Fixed
- Deleting a legacy calendar reminder from Settings actually deletes it now. Versions 1.7–1.10 added walk reminders to the user's Calendar and asked for *write-only* access — which lets an app add events but not read them back. The delete button called `event(withIdentifier:)`, a read, without ever requesting access of any kind, so under write-only it got nil, dropped the row from Settings, and left the event in the Calendar. Carried over from the 1.11 Security & PII scan. The first delete tap now asks for full calendar access (the only level that can find an event), removes it, and says so if access is refused — keeping the row in that one case so the user can grant access in iOS Settings and try again. `WalkSchedulerService` sits behind a `CalendarEventStoring` seam with eight tests, in the same shape as `NotificationService`.
- The calendar usage strings no longer promise that Wockett "can add recurring walk reminders to your calendar" — it has not done that since 1.11. `NSCalendarsWriteOnlyAccessUsageDescription` is gone (nothing requests write-only any more) and `NSCalendarsFullAccessUsageDescription` is added with copy that says what the access is for: finding and deleting reminders an earlier version created. The pre-iOS-17 `NSCalendarsUsageDescription` key is kept with the same wording, as was done for the Reminders keys in 1.11.
- The widget extension has its own privacy manifest. It reads the shared app group through `UserDefaults(suiteName:)` (`WocketWidget.swift`, `WocketWidgetControl.swift`), a required-reason API, but only the app bundle carried a `PrivacyInfo.xcprivacy`, and Apple checks each bundle on its own (ITMS-91053). `WocketWidget/PrivacyInfo.xcprivacy` declares UserDefaults with reason `1C8F.1`, which covers data shared within an App Group. `CA92.1` is left out because it covers only an app's own private defaults, which the widget never touches. It collects no data and does no tracking; the app's manifest is unchanged.

### Added
- Settings → Trail Regions. Region packs are published as `TrailRegionPack` records in the CloudKit public database — already in the stack, so no new account, key or third-party service — and this screen lists them against what is on the device: the bundled home region, installed downloads, updates, and packs this build cannot read ("needs a newer version of Wockett", refused before a byte is fetched). Downloads land in Application Support, excluded from iCloud backup because they can always be fetched again, and replace the bundled trimmed pack for the same region while installed; removing one puts the bundled pack back so the home region never goes dark. A download is opened and checked before it replaces anything — a bad file is discarded and reported, and the previous pack stays. The catalogue is fetched only when the screen opens, never at launch. Verified on the simulator against the real record type: the query succeeds with zero records, and a deliberately wrong record-type name shows CloudKit's "Did not find record type" on screen — so an empty list is a real answer, not a swallowed error. 7 tests through a `TrailRegionRemote` seam, because CI has neither network nor an iCloud entitlement.
- Wockett ships with North Carolina's named trails. `PoCSquat/Trails/nc.wktpack` is the trimmed home-region pack — 9,328 named trails in 4.3 MB, built by `scripts/trail-pack/build_nc.sh` from the Geofabrik extract with private-access ways dropped and same-named ways merged — so a first launch has trail data with no network, which is the decision recorded on 2026-09-16. Nothing browses it yet; that is the next branch. What a user can see today is Settings → About, which now credits the data: the region, trail count and data date from the pack's own metadata (so stale data is visible, not hidden), and the licence line each source requires — "© OpenStreetMap contributors · ODbL 1.0" with a link — rendered from `TrailAttributionRegistry`, never typed into the view. ODbL attribution is a legal obligation and OSMF's guidelines accept exactly this placement for mobile apps.

### Internal
- `ProEntitlementStoreTests` no longer races the clock. Three tests slept a fixed 250 ms and then asserted that the debounced (50 ms) ledger refresh had landed; on a loaded Xcode Cloud runner it sometimes hadn't, which failed PR #53 in code it never touched. They now poll for the expected state for up to 5 s, and a quiet period follows only where a test asserts an exact count, where a short wait can miss an extra refresh but never fail a correct build. Verified both ways: with the store's debounce raised to 400 ms, the old tests reproduced CI's three failures exactly and the new ones pass; with the debounce removed, or the ledger disconnected, the new tests still go red.
- The trail-data date in Settings → About is formatted in UTC. The builder stamps `built_at` at UTC midnight, and a local-time format showed "Sep 15" for a Sep 16 pack on the US east coast — a data date is a calendar day, not an instant.
- `ProProduct.lifetime`, `ProGating.isEnabled` and `ProEntitlementSnapshot` are `nonisolated`. The StoreKit entitlement reader is a nonisolated closure, the flag is read as a default argument (evaluated nonisolated), and the snapshot is a plain value the widget's timeline provider reads; under the project's MainActor default isolation each was actor-isolated — three build warnings, each an error in Swift 6 mode. The project keeps strict-concurrency findings at zero (2026-09-08), so this is fixed rather than left as a warning.
- `NSLocationAlwaysAndWhenInUseUsageDescription` removed from `Info.plist`. Nothing has ever called `requestAlwaysAuthorization`: tracking continues with the screen off through When-In-Use permission plus `allowsBackgroundLocationUpdates` and the `location` background mode, which is the supported pattern and needs only the When-In-Use string. "Always" was considered and rejected on 2026-09-09, so the key was a declared capability with no code behind it — the shape App Review reads as a claim. Carried over from the 1.11 Security & PII scan.
- `TrailPackLibrary` owns every open region pack: opens the bundled regions at launch (milliseconds — SQLite reads a header and two small tables), registers each pack's attribution with the region as the token and withdraws it on close, and records rather than throws when a pack cannot be opened, because no trails is a poorer screen, not a crash. 5 tests, one of which opens the pack the app actually ships from `Bundle.main` and runs a Raleigh query against it, so a broken bundled pack fails in CI rather than on a first launch. A sixth UI smoke test navigates to Settings and finds the credits, verified to go red when the launch-time load is removed.
- `tools/build_trail_pack.py` 1.1.0 merges same-named ways. OSM maps a long trail as many ways — the Appalachian Trail was 181 rows, the Mountains-to-Sea Trail 265 — and a directory that lists a trail 181 times is not a directory. Ways chain wherever exactly two same-named ways share an endpoint and split at junctions, so a park's branching network keeps its branches while the main line of a long trail merges past a same-named spur; the first cut refused any group containing a junction, and on real data one spur left the MST in 151 pieces. The 30 m length floor now applies *after* merging, because a 12 m connector way is exactly what joins two long pieces — dropping it first left 246 of the MST's 300 endpoints touching nothing. North Carolina: 11,813 ways → 2,598 trails; AT 181 → 15, American Tobacco Trail 28 → 10, MST 265 → 124 (the rest is road-walk segments the osmium trail filter never admits; relation-aware merging is a follow-up). Row ids are assigned in input order when a way is read, before merging, and a merged row takes its smallest member id, so a trail's id does not depend on write order or on whether it was merged. `--named-only` builds the trimmed pack the app will bundle (NC: 9,328 trails, 4.3 MB), `--built-at` pins the timestamp so a rebuild from unchanged input is byte-identical (verified: two builds, one hash), and the test fixture is rebuilt that way so it never churns. 11 builder tests in `tools/tests/` (`python3 -m unittest discover -s tools/tests`).
- `docs/ci.md` records a third Xcode Cloud failure signature, met twice on 2026-09-16 (#42, #44): the PR event never reaches Xcode Cloud, so no parent status is posted at all — not even `pending` — while the two GitHub checks finish in seconds and a neighbouring PR gets its `pending` immediately. Distinct from the retired-pin shape, which posts a parent status and fails it. Fix is to re-fire the event by closing and reopening the PR, which both times produced `pending — queued` within seconds. Cause unestablished; the note says what to check next time.
- The Pro entitlement layer exists, feature-flagged off. `ProEntitlementStore` (`Services/Purchases`) is the single place that decides whether a user is Pro, from the two things that can make them so: `wockett.pro.lifetime` in the Apple Account's current entitlements, and `SupporterLedger.hasEarnedPro` — the promise the tip jar made in 1.11, now kept in code. It reads StoreKit at launch, listens on `Transaction.updates` for the product and on the ledger for a tip that crosses the threshold, refreshes after the existing "Restore tips" sync, and writes the answer to the app group as a `ProEntitlementSnapshot`. Fail open, stated precisely: StoreKit 2 serves `currentEntitlements` from its on-device cache, so being offline does not empty it and an empty verified answer is a confirmed "not owned"; what StoreKit cannot do is vouch for a transaction whose signature it could not verify (clock skew is the usual cause), and an unverified result for the Pro product keeps the last confirmed answer rather than being read as "not owned" — the first cut read it that way, which would have been a lockout the day the flag flips, and review caught it. "No answer" with nothing known is still not Pro. The `Transaction.updates` listener finishes the Pro product's own transactions, verified or not, so they are not redelivered on every launch; ledger writes are debounced so the launch reconcile of N tips costs one StoreKit read, not 2N; and a refresh that started earlier cannot overwrite one that finished later. `ProEntitlement.swift` at the repo root is compiled into both the app and `WocketWidgetExtension`, like `DesignSystem.swift`, so the widget reads the snapshot and never re-derives entitlement: it holds `ProFeature` (the one list of what Pro gates, with the free tier's 10-route / 3-pet limits as the only copy of those numbers), `ProGating.isEnabled` (the flag, `false`), and the snapshot. `gate(_:)` and `canAddAnother(_:current:)` exist and are called by nothing yet; while the flag is off they allow everything. `Wockett.storekit` gains the $9.99 non-consumable, Family Sharing on. No paywall, no App Store Connect product, no UI — those come with the flag flip in 1.13, once two or three Pro features are genuinely good. 20 tests, including ones verified to go red when fail-open or the debounce is broken. Follow-up for the 1.13 flag flip: the "Restore tips" row is now also the Pro restore path and its copy only mentions tips.
- The app can read a trail region pack. `Services/Trails` holds the data layer for Trails: `TrailFeature` (one normalized shape whatever the source), `DogAccess` with its `DogAccessProvenance` (a tagged value is shown confidently, an inferred one cautiously, a default not at all), the `TrailDataSource` protocol, and `BundledTrailSource`, which opens a `.wktpack` read-only through the SQLite that ships in iOS — R\*Tree included, verified on the simulator — with no wrapper library. Queries are "near a point" (a full R\*Tree scan of the search box, then ranked by point-to-segment distance — a bounding-box hit is not a distance, a capped scan in index order loses the nearest trails in any city, and nearest-vertex distance puts a user standing on a 3 km greenway's midpoint 1.5 km away because simplification leaves it two points; all three were caught in review against the real North Carolina pack), "in a viewport", and "by id", each with the same filter set: dog access, length, surface, bike, loops, name. Every value is bound, never interpolated; `%` and `_` in a name search are literal. A pack whose `schema_version` this build does not list is refused, not guessed at. `TrailAttributionRegistry` collects each source's licence line from the pack itself so no attribution string is ever typed into a view — ODbL makes that a legal obligation, not a courtesy. Nothing in the UI uses any of this yet; the bundled pack and the About-screen credits come with delivery. `EncodedPolyline` decodes the builder's precision-5 geometry and is pinned to Google's reference vector, which the builder reproduces byte-for-byte. 21 tests run against a six-trail fixture pack that `scripts/trail-fixture/build_fixture.sh` builds with the real `tools/build_trail_pack.py` (which lands with #43), because a hand-made fixture is what hid two builder bugs on 2026-09-10; the two ranking bugs above each have a test that goes red when the bug is reintroduced. `.gitattributes` marks `.wktpack` and `.wktgraph` binary so git never tries to merge one textually.
- `tools/` holds the two offline data-pipeline builders for Trails, written and run on 2026-09-10 but until now living only on one Mac. `build_trail_pack.py` bakes public trail data (OSM via osmium, USGS National Digital Trails, NPS, state GIS) into a versioned SQLite region pack with an R*Tree index and its attribution stored in the pack; `build_routing_graph.py` builds the node/edge walkable network a future on-device router will search. They exist because no third-party API is allowed on the runtime path — every free tier is a ceiling shared by every user — so everything the app needs is baked here. Both are standard-library-only Python, and both were run against real North Carolina data: a 23 MB pack of 73,959 trails and a 40 MB Raleigh routing graph verified by routing 69 km across it. Nothing in the app reads a pack yet; that is the next branch. `.gitignore` gains a Python section because `__pycache__/` was sitting beside them.
- `coordAlong` — the helper that finds the coordinate a given fraction along a route line — is one function now, `MKPolyline.coordinate(atFraction:)` in `Services/Routes/PolylineGeometry.swift`, instead of byte-identical copies in `RouteFinderMapView` and `NavigationMapView`. The empty-polyline crash fixed in 1.11 existed in both, and a fix applied to only one would have left it live on the navigation path; the 2026-09-05 tech-debt audit scored this third-highest for exactly that reason. `PolylineGeometryTests` now exercise the single implementation.
- `Versions.xcconfig` build number reconciled to 84: 1.11 re-archived as build 82 (the TestFlight candidate, superseding 77), and the shared Xcode Cloud counter then reached 83 with #38's CI run.
- `docs/ci.md` and `CLAUDE.md` record that Xcode Cloud's build number is a single per-app counter shared by every workflow — each PR `CI Tests` run consumes one — which is why the 1.11 re-archive came out as build 82 rather than 78. Also records the merge-conflict failure signature (child check-run present, `action_required` in ~30 s) next to the retired-pin one, since both were met today.

## [1.11] - 2026-09-15

### Internal
- Removed the scheme's Archive pre-action that ran `agvtool next-version -all`. Added 2026-08-28, it bypassed `Versions.xcconfig` entirely: on every local Product → Archive it bumped the *test* targets' `CURRENT_PROJECT_VERSION` and hardcoded `CFBundleVersion` into `Info.plist`, leaving two dirty files that were twice mistaken for a hand edit on 2026-09-15. The archives it produced still carried the xcconfig number (25), so it never even did the one thing it was for. Build numbers come from `Versions.xcconfig` for manual archives and from Xcode Cloud for Release Flow, as documented in both places.
- `Versions.xcconfig` build number reconciled to 78 after 1.11 shipped as build 77 from Xcode Cloud (the file read 25). This is the post-release step the file's own comment prescribes, so a manual archive can never reuse a number App Store Connect already has.
- Xcode Cloud's pinned macOS (26.6.2) was retired by Apple, which made PR #28's `CI Tests` run fail in 14 seconds before compiling anything. Both workflows re-pinned to macOS 26.5.1 (Xcode 26.6 unchanged). `docs/ci.md` now records what that failure looks like from GitHub — parent status fails within seconds, child `Test - iOS` check-run never appears — so it is recognisable without opening App Store Connect. The pin was a deliberate 2026-09-08 decision so toolchain changes would be dated and revertible; this is the first time it has been moved.
- `SupporterLedger` records every tip and is the single place that answers whether someone has earned Pro. Consumables are consumed: StoreKit leaves finished consumable transactions out of `Transaction.currentEntitlements`, and out of `Transaction.all` too unless asked otherwise, so Apple's guidance is that tracking what a user is owed afterwards is the app's job. Two overlapping mechanisms cover it. `SKIncludeConsumableInAppPurchaseHistory` is now YES in `Info.plist`, which puts finished consumables back into `Transaction.all` — that history lives against the Apple Account, so it follows the user to a new phone or a fresh install for free. Every purchase is also written locally *before* the transaction is finished, which is the order Apple recommends and the order that matters: once `finish()` is called the consumable is gone, so a ledger write afterwards can lose a tip that was actually paid for. The two reconcile by transaction ID, so a tip seen from both sources counts once. Refunds are honoured too: StoreKit re-delivers a refunded transaction with `revocationDate` set, both live through `Transaction.updates` and in `Transaction.all` on every later launch, and either path removes the tip from the ledger — otherwise someone could tip the large amount, take the refund, and still be owed Pro when it ships. Deliberately chosen over the two alternatives: a SwiftData `@Model` would have meant a schema change to the CloudKit-mirrored store that holds walks, pets and routes, plus a CloudKit production schema deploy, on a release that is already staged; `NSUbiquitousKeyValueStore` would have needed a new entitlement registered on the App ID, the same signing surface that broke Xcode Cloud when the Time Sensitive entitlement was added by hand. This needs neither. 20 tests, including the four revocation cases verified to go red against a `revoke` that does nothing.
- `TipJarStore` owns everything StoreKit for tips — product loading, purchase, a `Transaction.updates` listener running for the process lifetime, and finishing transactions — the same single-owner shape as `NotificationService`. The listener has to outlive any individual purchase call, or a transaction that completes elsewhere (Ask to Buy approval, an interrupted purchase, a tip made on another device) is never seen. It knows nothing about Pro: tips attach no entitlement, and `ProEntitlementStore` will read the ledger in 1.12 rather than reaching in here. Empty product results are reported as unavailable rather than shown as an empty screen, since that state always means a misconfiguration — products missing in App Store Connect, or the Paid Applications Agreement not active.
- `Wockett.storekit` added so purchases are testable in Simulator without sandbox accounts.
- `scripts/test.sh` could not print *why* a test failed: the red-path failure printer had a Python quoting error inside an f-string, so on the first local failure since #20 it raised a `SyntaxError` instead of the assertion text (the fallback `grep` still named the test). It only runs when a test fails, which is why five green runs never exercised it — the same shape as an assertion that cannot fail. Rewritten with `%` formatting and verified against a fixture summary containing a failure.
- Notifications have an owner. `NotificationService` (`Services/Core`) is the single place that requests permission, registers categories, and schedules or cancels every notification the app sends, each behind a stable identifier from `NotificationKind`. Scheduling logic used to live in six files with three separate permission requests and two identifier strategies; hydration and route reminders were `UUID`s and could never be cancelled. The service sits behind a `NotificationCentering` seam so it is unit-tested against a fake center — the first tests this feature has had (13). The delegate now snapshots the Sendable fields of a delivered notification before hopping to the main actor, so no non-Sendable `UNNotificationContent` crosses an isolation boundary. No notification copy or timing changed.
- `scripts/test.sh` takes its pass/fail counts from the xcresult bundle (`xcrun xcresulttool get test-results summary`) instead of the xcodebuild log, and requires xcodebuild's exit code, its `** TEST SUCCEEDED **` line, and the bundle's result to agree. On 2026-09-09 a run of 146 with no failures was reported as 145: one test-result line in the log had lost its `passed` suffix. The first explanation, stderr interleaving, was disproved when it recurred with stderr split to its own file; the second, truncation of the final line, was disproved when it recurred on a line that was not last. What is established is narrower: during parallel testing xcodebuild can write session-level output mid-way through a result line, so the log is not a counter. The bundle is structured and is what Xcode Cloud reads. When the log's line count differs from the bundle the script says so as information, not alarm. stderr is still kept separate for readability.
- `CLAUDE.md` and `docs/ci.md` updated for the SwiftLint job becoming a required check: `main` now has three required checks, not two, and the job table and reading guidance no longer describe it as `continue-on-error`.
- Cleared all 32 error-severity SwiftLint violations and made the CI job blocking. Of the 26 force-unwraps, eleven were `Calendar` arithmetic (`date(byAdding:)!`, `range(of:in:for:)!`, `nextDate(...)!`) that only return nil under pathological calendar setups — each now falls back to the date it was computed from, identical in every real case and non-crashing in the impossible one. Two in `NavigationSession` were guaranteed by the line above (`if x == nil { x = now }` then `x!`); restructured so the compiler sees the guarantee instead of trusting it. Four in `NearbySearchViews` (`min()!`/`max()!` on a polyline's points) were already guarded by `ptCount > 1` but are now a `guard let` — an empty polyline is exactly the `coordAlong` crash class fixed earlier in this release, and the guard should be visible at the site. Two `cumulative.last!` in the share-card cropper now use a running total. Four `randomElement()!` on literal arrays got literal fallbacks. The two in `ActiveSessionView` are correct — `body` renders nothing unless `walkStore.session != nil`, and `ActiveWalkStore` writes and clears `session`/`activeRoute` together at every site — so they are annotated with that invariant rather than rewritten; it was real but had never been written down. The `force_cast` in the notification snooze path is now `as?` with `break`, which still reaches the `completionHandler()` iOS requires. The `force_try` on the final in-memory `ModelContainer` fallback is now an explicit `do/catch` + `fatalError` carrying the error: same trap, since a broken schema has no runtime recovery, but the crash log now says why. `large_tuple` and `function_parameter_count` were disabled in `.swiftlint.yml` — style rules from the same family as the four size rules already off, never opted in, four hits in dev seed data. The gate was break-tested before `continue-on-error` came off: a planted force-unwrap is reported as an error. Note the SwiftLint job is not yet in the ruleset's required checks, so it goes red but does not block a merge until it is added there. Follow-up the same day: CI reported exactly one remaining force-unwrap that a local run of the identical SwiftLint 0.65.1 could not reproduce, and the job log carries no file or line. The check-run annotations API does: `HomeWeatherView.swift:91`, `URL(string: "…")!` on the WeatherKit attribution link — the only line of that shape in the codebase. Made optional with an `if let`, keeping the attribution label present in the else branch since WeatherKit's terms require it. A first attempt wrongly blamed a `#Preview` lint-suppression comment in `BadgeEarnedView`; that change stays as an improvement (a plain `if let` needs no exemption) but was not the cause. Local and CI SwiftLint can disagree on this rule at the same version; CI is the arbiter, and the fix is to remove the unwrap, never to annotate it.
- Turned on `SWIFT_STRICT_CONCURRENCY = targeted` and cleared everything it reported. The project already sets `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` but compiled with no concurrency checking at all, so 89 unstructured `Task { }` sites across HealthKit callbacks, Core Motion, CloudKit and Live Activity updates were unverified by the compiler — the bug class that surfaces as rare, unreproducible corruption. Two fixes: three pure static helpers in `RecoveryService` (`asleepValueSet`, `sumAsleepSeconds`, `mergeAndSum`) are now `nonisolated`, since they touch no actor state and run from HealthKit query callbacks on a background queue; and `locationManagerDidChangeAuthorization` no longer captures the `CLLocationManager` itself inside a `@Sendable` closure — it reads `authorizationStatus` on the delegate's queue and sends only that value. The latter is an error rather than a warning under the Swift 6 language mode, and `didUpdateLocations` two methods above already did exactly this, so the file's own idiom had drifted in one place. Verified by reintroducing the bad capture on purpose and confirming the warning returns.
- Added `scripts/test.sh` and `scripts/lint.sh` as the canonical ways to run the suite and the linter, plus a `Verifying claims` section in `CLAUDE.md` and a PR template. These exist because several claims made during the 2026-09-06/07 review turned out to be wrong in the same way: a cheap check was available and reasoning was used instead. `xcodebuild test | tail` returns `tail`'s exit code, so a failed run reports success; the `PoCSquat` scheme runs `WockettUITests` as well as `WockettTests` and Xcode Cloud uses "Use Scheme Setting", so `-only-testing:WockettTests` is a smaller suite than CI; and SwiftLint resolves `excluded:` relative to the config file's own directory, so `--config` pointing elsewhere silently lints the excluded targets and inflates every count. `scripts/test.sh` runs the full scheme by default and checks for the literal `** TEST SUCCEEDED **`; `scripts/lint.sh` refuses to report numbers unless it can prove the exclusions took effect, with the expected list hardcoded rather than read from the config it is verifying — a check that derives its expectations from the thing it checks passes vacuously, which is the same failure as an assertion that cannot fail. Both guards were verified by breaking them on purpose.
- SwiftLint runs in CI again. `.swiftlint.yml` was added on 2026-08-30 with `force_unwrapping`, `force_cast` and `force_try` set to `error`, but the step that executed it lived in `tests.yml`, which the 2026-09-04 Xcode Cloud migration deleted along with the macOS jobs. From that date the config existed and nothing ran it, so the guard against the crash class it was written for was silently absent. It is back in `guards.yml` on the 1x Linux runner (SwiftLint needs a Swift toolchain, not Xcode, so it does not belong on a 10x macOS runner) and is deliberately non-blocking for now — the first runs are there to report the real force-unwrap count before the rule starts gating merges.
- Removed four `INFOPLIST_KEY_NS*UsageDescription` build settings from the app target. They duplicated keys that `PoCSquat/Info.plist` already defines, and two of them had drifted to different wording than the file — the build-setting location string omitted the disclosure that route coordinates are sent to opentopodata.org, and one was a leftover from the squat-counter prototype declaring a camera permission "to detect your body position and count squat and push-up reps". Verified against a built product that none of them were reaching the app: the target sets `GENERATE_INFOPLIST_FILE = NO`, so `INFOPLIST_KEY_*` settings are inert and `Info.plist` was always the source of truth — `NSCameraUsageDescription` does not appear in the built `Info.plist` at all. No shipped behaviour or permission prompt changes. This is the same duplicate-source problem that was diagnosed and fixed for the motion string during the 1.9 compliance pass, applied to the remaining four rather than one at a time.
- Added `docs/ci.md`, a written reference for what CI actually does. The Xcode Cloud half of the pipeline is configured in App Store Connect and has no workflow-as-code format, so since the 2026-09-04 migration the definition of what gates `main` has lived in a web UI and nowhere else — unreviewable, undiffable, and unrecoverable if edited. The file records both workflows (`CI Tests`, `Release Flow`), how to read the non-blocking SwiftLint result without misreading its green tick, and two SwiftLint autocorrect rules that break this codebase's build.
- Tuned `.swiftlint.yml` so the rules it exists for are actually visible. `colon` and `comma` were 669 of 863 violations and in this codebase almost all of them are deliberate column alignment in property blocks, so they buried everything else; `redundant_discardable_let` is wrong inside a `@ViewBuilder`, where `let _ = x` is a declaration the builder skips and the bare `_ = x` it wants is a statement of type `()` the builder tries to render; and `empty_count` flagged `alert.buttons.count > 0` in the UI tests, which cannot be rewritten as the rule asks because `XCUIElementQuery` has no `isEmpty` — at `error` severity that would have blocked merges on correct code. With those off the count is 191, and the 32 error-severity violations are the crash class the config was written for: 26 force-unwraps, 1 `force_try`, 1 `force_cast`, plus 3 `large_tuple` and 1 `function_parameter_count`. No source files were touched. Also documented that `excluded` paths resolve relative to the config file's own directory, which is why running SwiftLint with `--config` pointed elsewhere silently lints the test targets.

### Added
- A tip jar, under Settings → Support Wockett. Three one-off amounts, no subscription, and nothing that is free today moves behind them — the screen says so in as many words. This exists because Wockett's stated revenue goal is to cover the app's running costs and make the project feel like a real endeavour, not to earn side income, and a tip jar serves that without gating a single feature. Prices always come from StoreKit's `displayPrice` rather than any hardcoded figure, so they are correct in every storefront; with UK/AU/NZ/IE availability planned, a hardcoded "$2.99" would have been wrong almost everywhere.
- The tip jar carries a real commitment: tips are remembered, and anyone who has tipped roughly the Big Supporter amount in total — in one go or across several tips — gets any future paid features at no charge. Keeping that promise is the whole reason `SupporterLedger` exists — see Internal. The threshold is counted in points rather than currency because App Store prices are per-storefront and there is no sound way to convert them on-device, and because two medium tips is $9.98, which would miss a literal $9.99 line by a cent. The on-screen wording was rewritten before the first build shipped: an earlier draft named Wockett Pro, quoted "about ten dollars", and promised its pricing model. Consumable tips that buy a named durable entitlement read to App Review as a non-consumable sold through consumable SKUs, and copy about an unreleased product is "coming soon" content under guideline 2.3.1; the dollar figure also broke the no-hardcoded-currency rule the rest of the feature follows. The copy is now conditional and product-free, the "one more tip and…" nudge on the status card is gone, and a **Restore tips** row (`AppStore.sync()` then reconcile) gives guideline 3.1.1 the visible restore path it expects. The ledger and threshold are unchanged.
- The untracked walk nudge can save the walk. "Save it" on the notification files it in history with the distance, duration and step count the pedometer already recorded — the same routeless shape as an Indoor Walk or a manually added Past Walk, both of which have shipped since 1.7 — named "Untracked Walk" so a detail screen with no map is explained rather than puzzling. It carries the walk in the notification's `userInfo`, so a tap days later saves the walk that was described, not whatever was last measured, and a tap with no payload (a notification from before this shipped) saves nothing rather than a walk of zeroes. This is the answer to the delay that background refresh imposes: the walk is already over, so offering to keep it beats offering to start another.
- Untracked walk nudge, off by default. When Wockett is woken for background refresh it asks Core Motion what happened since the last check and the pedometer how far, and if that adds up to a real walk — ten minutes of high-confidence movement and at least 500 m, with no session running — it offers to track the next one, at most once a day. This is deliberately not real-time: knowing the moment a walk starts would mean continuous background location outside a session, which costs "Always" permission, battery and the persistent location indicator. Instead the copy is written for the delay ("About 1.8 km this morning, untracked"). The decision is a pure function over a summarised window, so the thresholds are unit-tested rather than only reasoned about.
- UI smoke test target (5 XCUITest tests) covering launch, tab navigation, walk lifecycle, the active-walk accessory, and Routes reachability; launch argument `-WKTUITest` enables deterministic mode (no animations, no permission dialogs, seeded demo data)
- CI runs the UI smoke tests in their own job, so a navigation/layout regression is distinguishable at a glance from a logic failure; the unit-test job is pinned to `WockettTests` so it stays fast

### Changed
- Walk reminders are notifications now, not calendar events. Settings' "Add Walk Reminder" (once, daily, or weekly on a chosen day) and the post-walk "Schedule this route" sheet share one mechanism in `NotificationService`, each reminder listed in Settings with its schedule and deletable there. The reminder fires at the chosen time with a Start Walk action, and asks for real alerts if delivery is only quiet — the user just asked for something. The 1.7 calendar integration wrote an `EKEvent` with a 10-minute alarm into the user's default calendar, which meant a Calendar permission prompt, a second app owning the reminder, and nothing Wockett could act on when it fired. Existing calendar events are left in place and still deletable from Settings under "Calendar Reminders" until none remain; `WalkSchedulerService` keeps only that. Duration is gone from the sheet — a notification has none. Adding the same route twice still keeps one reminder, at the later time; one-off reminders drop off the list once they have passed.
- In-walk notifications — water breaks, checkpoints, auto-pause, route events and the hydration nudge — are now delivered as Time Sensitive, so they break through a Focus mode. The user started the walk; a "drink now" or "you're off route" that waits until Focus ends is worthless. The streak nudge, pet nudge and route reminders stay at the normal level (that's Wockett interrupting, not the walk), and the weekly recap stays passive. The mapping is one exhaustive switch keyed on `NotificationKind`, so a future kind has to choose. Requires the entitlement from the previous change; without it iOS quietly delivers at the normal level.
- Time Sensitive Notifications entitlement added to the app target (`com.apple.developer.usernotifications.time-sensitive`). Added through Xcode's Signing & Capabilities with automatic signing, which also registers the capability on the App ID — adding the key to the plist by hand does not, and Xcode Cloud then fails to sign. No code sets `.timeSensitive` yet; the next notifications PR flips the in-session kinds (water breaks, checkpoints, auto-pause, route events) to it, and only those — it breaks through Focus, so it stays off the streak nudge and the weekly recap.
- Starting a guided session no longer shows the notification permission prompt. It asks for quiet delivery instead; the real prompt is reserved for moments the user asks for something — enabling water breaks, setting a route reminder, or a Settings toggle.
- Minimum iOS version lowered from 26.5 to 26.1. Nothing in the codebase required 26.5 — the highest floor any API actually imposes is `tabViewBottomAccessory(isEnabled:content:)`, which is iOS 26.1, and a build at 26.0 fails on that one call and nothing else. The previous value appears to have followed the installed SDK rather than a decision, and it excluded everyone on 26.1 through 26.4 who had not taken the latest point update. Verified by building the app and running the unit suite at 26.1.
- Routes results panel: the weather tile is now a single compact row — icon, temperature, condition and the conditions verdict — that expands to the hourly forecast on tap. The panel itself grew from 35% to 45% of screen height. Previously a fresh route search filled the panel with a full-height weather card and one partially visible route card, putting the route list and Start Walk below the fold on the screen whose entire purpose is picking a route. Apple's required WeatherKit attribution stays visible in the collapsed state.

### Fixed
- The tip jar no longer shows a partial price list as final. `Product.products(for:)` can answer with a subset of the products asked for and call it success — seen on 2026-09-15 against the local StoreKit configuration as "$2.99 / — / —", and reported against the App Store under load. `TipJarStore` now asks again, twice, with a growing pause (0.5s, then 1s), merging each answer into what it already has, before it believes a short list. Prices already on screen are never taken away by a flaky refetch, a thrown error with prices showing no longer replaces them with "unavailable", and the screen only refetches on appear while something is still missing — so the spinner-over-known-prices flash is gone too. The fetch is behind a seam; 5 tests, and the two that guard the retry loop were verified to go red with the loop disabled. Not in build 77.
- Two accessibility fixes from the 1.11 audit. The tip jar's price no longer collapses to "…" at accessibility text sizes — it was a plain `Text` after a freely wrapping blurb in an `HStack`, and "$19.99" has no break point, so the blurb won and the price lost; `fixedSize` plus `layoutPriority(1)` makes the blurb wrap instead. The legacy Calendar Reminder delete button was a 16pt glyph with a 16pt tap target; it now has a 44pt one. Also hid the decorative heart in each tip tier from VoiceOver, which was announcing "heart circle" before every row. Still open for 1.12, as a Testing/QA card: the hourly forecast row's fixed 9–13pt fonts and per-element VoiceOver stops, and the `earthMuted` caption contrast deferred since 08-30.
- Settings → About has a Privacy Policy link. There was none anywhere in the app — guideline 5.1.1(i) asks for one in the app as well as on the listing, and 1.10 shipped without it. It points at `https://wockett.app/privacy-policy.html`, which resolved to a 404 until today: DNS pointed at GitHub Pages but the Pages source was the repo root, so `docs/CNAME` was never read and the custom domain was never attached. Pages now serves `docs/`. Found by the App Store Submission Compliance pass. The troubleshooting line that said walk history is "stored on this device only" now says it syncs through the user's private iCloud, which is what the privacy policy has always said and what the app does.
- `NSRemindersFullAccessUsageDescription` added. The Health calendar's Reminder button calls `requestFullAccessToReminders()`, the iOS 17 API, but Info.plist carried only `NSRemindersUsageDescription`, which Apple deprecated at iOS 17 — the same shape as the calendar key that 1.7 had to add after review. Whether the old key still satisfies the new API on iOS 26 is not documented; found by the Security & PII Scan, and the key is one line, so it is added rather than argued about. The deprecated key stays for good measure. Same commit: `ITSAppUsesNonExemptEncryption = NO` so uploads stop pausing on the export-compliance question; `PrivacyInfo.xcprivacy` gains UserDefaults reason `1C8F.1`, because the widget reads the `group.com.scoops.wockett` suite the app writes and `CA92.1` covers only app-private defaults; and the privacy policy now names OpenTopoData, the one non-Apple service the app talks to — route coordinates have gone there for the elevation chart since 1.1 and the policy listed Apple services only.
- Notification actions were dropped when the app was not running. The app root only consumed a pending action through `onChange`, which fires on changes it observes — but a tap that launches the app runs the delegate before that view exists, so the change was never seen and "Start Walk" did nothing on a cold launch. Now consumed at launch as well, and the walk a "Save it" tap asks for is persisted rather than held in memory, so it cannot be lost to that race.
- The background refresh task never ran. `BackgroundTaskManager` registers `healthkit-refresh` at launch and each handler submits the next request, but nothing ever submitted the first one, so the rolling schedule had no start and today's step count was only refreshed while the app was open. Found while wiring the untracked walk nudge to the same wake-up. Now submitted at registration; re-submitting an identifier replaces its pending request, so doing it every launch is safe.
- **[Fix]** Weekly summary, streak nudge and pet nudge never fired for anyone who had not enabled water breaks
  - What was broken: all three ambient notifications bailed unless permission was already `.authorized`, and the only code that ever *asked* for permission was three in-session features (session start, water breaks, the route scheduler). Settings never asked — at `.notDetermined` it showed "Disabled" and linked to iOS Settings, where an app that has never requested may not be listed. On a fresh install, a user who didn't switch on water breaks never received a single ambient notification, and could not fix it from Settings.
  - What changed: the app requests quiet (`.provisional`) delivery once at first launch, so ambient nudges reach Notification Center silently by default; the ambient guards now accept provisional delivery; and Settings can prompt for full alerts itself — a "Turn On Alerts" row, and switching any notification toggle on while delivery is quiet triggers the real prompt. The iOS Settings link is now shown only after an actual denial, the one case it can help with.
  - Affected versions: since the weekly summary and streak nudge shipped (1.6); the pet nudge since it was added.
- The pet walk nudge can be switched off. Its `notif_petNudge` preference key existed but had no Settings toggle; it also had no notification category, so it carried no action buttons. Both added.
- Post-walk hydration reminders and "schedule this route" reminders are cancellable and replace themselves — they used random identifiers, so three walks in an hour stacked three hydration pings, and scheduling the same route twice queued two reminders.
- "Start Walk" on a streak or pet nudge now does something: it lands on Home and, if a session is already running, reopens it. It previously only foregrounded the app. "Done" on a water-break or hydration reminder now clears it and any snooze of it; it was styled as a destructive action and did nothing.
- Notifications that arrive while the app is open no longer banner over the dashboard unless they belong to the active session. The Sunday recap goes quietly to the list.
- `testRoutesReachable` no longer claims to guard against tab-bar clipping. Two successive versions of that assertion were written, and both passed green against a deliberately broken layout. Measured on an iPhone 17: every candidate element in both Routes panels sits 90–101pt above the tab bar with no scrolling at all, so `isHittable` is true whatever the padding does. The test now stops at the functional check — selecting a route reveals Start Walk — and states in a comment that the below-the-fold regression it was meant to catch is a visual problem requiring snapshot tests, not XCUITest. An assertion that cannot fail is worse than no assertion, because it gets counted as coverage.
- SwiftData no longer initialises CloudKit mirroring during test runs. `ModelContainer(...)` returns successfully and CoreData then sets CloudKit up *asynchronously*, trapping rather than throwing when no iCloud entitlement is present — which is the case in CI, where code signing is disabled. The existing `try?` fallbacks in `AppModelContainer` could not catch a trap on another queue, so the host app died ~3 s into every test run.
- Removed a phantom "tab-bar clipping" fix from both Routes panels. Each padded its content by the bottom safe-area inset *on top of* `.safeAreaInset(edge: .bottom)`, which already places its content inside the container's safe area even though the map beneath it calls `.ignoresSafeArea()` — the real fix for this shipped in 1.10 and was still working. Measured on an iPhone 17: with the extra inset the config panel's bottom row sat 101pt above the tab bar instead of 18pt, an empty band rather than a fix; on the results panel it had no measurable effect at all, because it sits below the content inside a scroll view and can only add trailing scroll space. Neither panel was ever clipped. What fixed the "cards cut off" report was the 45% panel height and the compact weather tile, both in the same commit.
- `WeatherWidget` no longer keeps `initiallyExpanded` as a stored property. It seeds `@State` once in `init` and is otherwise unread; SwiftUI `@State` initialised from a parameter does not track later changes to that parameter, so keeping it around read as live configuration while silently ignoring updates.
- Apple's required WeatherKit attribution now has higher layout priority than the conditions label in the collapsed weather row, so it is not the element that truncates at large Dynamic Type sizes.
- Marker views the UI tests rely on (`home.statCard`, the tab roots, session and summary roots, the Routes results panel) are now real accessibility containers via `.accessibilityElement(children: .contain)`. No change for VoiceOver users — children remain individually accessible — but without it a plain SwiftUI container carrying only an identifier never appears in the accessibility tree at all.
- CI now discovers an available iPhone simulator at runtime (`scripts/ci_pick_simulator.sh`) instead of hardcoding `name=iPhone 17`. The two jobs run on two different runner VMs whose simulator sets can differ, which is how the unit job passed and the UI job failed in 79 s on the identical destination specifier, before a single test ran.
- Two modal screens were silently blocking almost every UI test. The seeded demo history immediately awarded the "First Steps" badge, whose celebration is a `fullScreenCover` that covers the tab bar; and a test that terminates the app mid-walk leaves a checkpoint behind, so the next launch opened straight into the modal "Resume Your Activity?" alert. Underlying views still satisfy `exists` queries beneath a cover, which is why the tests failed on taps rather than on the assertions that came first. Under `-WKTUITest` the celebration is no longer presented and a stale checkpoint is discarded instead of prompted. Both guards compile out of release builds, so shipping behaviour is unchanged.
- `testRoutesReachable` asserted that the Start Walk button existed as soon as routes were generated. It never did: `startWalkButton` is gated on `selectedRoute`, which only a tap on a `RouteCard` sets, so the test was checking for behaviour the app was never designed to have. The test now selects a route first, and route cards carry a `routes.routeCard` identifier so it can. The trailing hittability check has since been removed; see below.
- Fixed a latent crash in `coordAlong`, the helper that finds a coordinate a given fraction along a route line (duplicated in `RouteFinderMapView` and `NavigationMapView`). Its fallback read `polyline.points()[0]`, and `points()` is an unchecked C array — on a polyline with zero points that reads past the end and traps the process rather than returning nil. `MKDirections` can return a degenerate route when there is no walkable path, the location fix is poor, or connectivity is bad, so this was reachable in ordinary use. Empty polylines now return nil, which every call site already handles. Covered by new unit tests in `PolylineGeometryTests`.
- The Routes smoke test is now deterministic and offline: under `-WKTUITest` route generation returns a fixed stub instead of calling MKDirections, and the community-routes fetch is skipped, so the test can't fail because a CI runner had flaky network. All five UI smoke tests now pass locally.
- Raised the UI smoke test timeouts that follow a map-bearing screen. The same commit passed 5/5 on a developer Mac while `testTabNavigation` failed 3/3 on a GitHub macOS runner waiting for the Community tab, and one `testAccessoryBar` attempt took 162 s — a shared CI VM is several times slower, and 10–15 s waits were marginal there rather than wrong. A smoke test should fail when a screen is broken, not when the machine is having a bad minute.
- UI smoke tests no longer fail on a stray notification banner. Since #19, starting a walk makes a silent `.provisional` request that the simulator grants, so the test build could render session banners — and the smoke tests' interruption monitor, written for permission alerts, tapped a banner that had already gone. Session start now skips the request under `-WKTUITest` (as launch already did) and the monitor ignores anything that isn't an alert. Before #19 the monitor answered the old prompt "Don't Allow", which is why this never showed up.

## [1.10] - 2026-09-01

### Added
- Five-slot tab bar (Health · Routes · Home · Community · Settings) with the Wockett waypoint as the custom Home tab icon (wkt.home.pin vector imageset)
- Routes tab: RouteFinderContentView is now a first-class tab root — no fullScreenCover or state juggling in StepCounterView; route discovery is always one tap away
- WktSymbol enum + `.wktIcon()` modifier as the single catalogue for every icon in the app; `Image(wkt:)` initializer dispatches to asset catalog or SF Symbols automatically
- Unified v1.10 design system, rolled out across the whole app: a 3-tier typography hierarchy (Display / Heading-Body / Technical, using SF Pro Rounded + tracked SF Mono) and per-activity accent colors (Run/Ride/Indoor, alongside the existing Walk green) now apply consistently to the Dashboard, Active Session, Badges, Settings, the Home Screen widget, and the Live Activity — previously only a handful of screens used the shared tokens and most call sites had their own one-off font/color choices
- Dashboard restructured to match the design: four direct-select activity tiles (Walk/Run/Ride/Indoor) replace the old action grid, a new dashed "Find a Route" tile folds in route discovery, the stat card shows goal progress/steps/distance/streak together, and pets are promoted to their own "Crew" card
- Map polylines and guided-route waypoint markers now color by the session's activity mode (previously only cycling had its own color; everything else silently drew as walking-green)
- Custom (built) routes now remember the activity mode they were built for; the Start screen shows a walk/run/ride chip row defaulted to that mode, changeable per-launch without altering the route's saved default
- App and widget/Live Activity now read colors and fonts from one shared `DesignSystem.swift` file (dual target membership) instead of the widget keeping its own separate, non-adaptive palette — incidentally fixes the widget's background being hardcoded dark regardless of system theme, and the Live Activity's progress bar/dividers being nearly invisible in light mode
- Bottom tab bar — Home, Health, Community, and Settings are now top-level tabs instead of everything living on one dashboard with a dozen pop-up sheets; the tab bar tucks away as you scroll on iPhone and adapts to a sidebar/top-tab layout on iPad
- Community hub: streaks & badges, the achievement feed, challenges, and community routes now have a permanent home in the Community tab, with the streak on the dashboard jumping straight to your badges
- Health hub: recovery metrics (sleep / readiness / active calories), gait detail, the weekly and monthly calendar, lifetime stats, and activity history now live in the Health tab

### Changed
- Activity icons updated to HealthKit-aligned SF Symbols: `figure.outdoor.cycle` for cycling, `figure.walk.treadmill` for indoor (previously `bicycle` / `figure.walk.motion`)
- Settings tab icon changed from `gearshape` to `slider.horizontal.3`; Community tab icon changed from `person.2` to `pawprint`
- Full WCAG contrast audit across every design-system color token, in both light and dark mode: fixed `accentNotice`'s illegible light-mode value, then — more substantially — split every accent color that's used as a solid button/toggle/marker fill into two variants: the original bright value for text and icons, and a new, separately-tuned "Fill" value for white content sitting on top of a solid fill. A single color value can't serve both roles well at once (bright enough to read as text, dark enough for white content on top to read well); this removes that trade-off everywhere it showed up — roughly 50 call sites across 20 files (buttons, selected chips, toggles, the guided-nav map's markers)
- Settings is a tab rather than a sheet behind the gear icon; the active-walk tile now floats above the tab bar and stays visible on every tab, and tapping it reopens the session from anywhere
- Dashboard trimmed to the at-a-glance hub: activity tiles, Find a Route, the stat card, the Crew, journey track, weather, and the close-the-gap card — sections that duplicated the new tabs were removed, along with leftover dead layout code from the earlier dashboard rebuild
- Shared data stores (steps, routes, history) are created once at app launch and shared across screens instead of each screen keeping its own copy — seeded demo data and edits now show up immediately without relaunching

### Fixed
- Routes tab bottom sheet no longer clipped by the tab bar: panels are presented via `.safeAreaInset(edge: .bottom)` on the map so the config and results sheets sit above the tab bar rather than beneath it
- Icon-only buttons now have VoiceOver labels (29 sites: navigation controls, toolbar actions, toggle buttons, route save/share, session controls)
- Text and icons now scale with the user's preferred text size; capped at Accessibility 2 so tiles and the tab bar remain usable at the largest sizes
- Blank capsule bar appearing when no walk is active — `tabViewBottomAccessory(isEnabled:)` completely hides the capsule when idle instead of leaving an empty slot
- Active walk tile chrome (background material, corner radius, shadow, outer padding) stripped — the system capsule provides the container; tile renders a compact inline form when the tab bar is minimised
- Several flat, non-adaptive color literals that had drifted from the shared design tokens over time — scattered across ~15 files (map pins, chip borders, a milestone-marker teal, POI category colors) — consolidated back onto the light/dark-adaptive tokens they were supposed to match
- Build error after custom routes gained a saved activity mode: `ActivityMode` needed to conform to `Codable` for `CustomRoute`'s automatic Encodable/Decodable synthesis to work
- The route-finder results panel sized itself against the physical device screen instead of its own window, which can misbehave in iPad multitasking (Split View, Slide Over, Stage Manager) where the app's window is smaller than the screen; now reads its actual container size
- Minor build-warning cleanup: three unused local values removed (no behavior change)
- Badges had lost their dedicated entry point in the dashboard rebuild (only reachable by tapping the streak number); they now have a proper home in the Community tab
- Community routes were unreachable until you ran a route search, and then sat at the bottom of the results panel; they're now a first-class screen in the Community tab, reachable on a fresh launch

## [1.9] - 2026-08-31

### Added
- Running is now a first-class activity mode alongside Walking, Cycling, and Indoor — wired through HealthKit workout logging, the activity tile/picker, and the pre-session "want to track this?" suggestion (which already detected running via Core Motion, just wasn't surfaced yet)
- Walks and runs started from a saved route are now linked to that route, with a new Route Detail screen showing every past attempt on it, sorted by date
- Stop-detection during guided sessions: a light "fewer stops than last time" encouragement line, plus a "Still walking?" prompt if you've been stationary for a while (default 3 minutes, adjustable 1–15 min in Settings) so a forgotten walk doesn't keep running in the background
- Driving-detection: sessions where sustained speed or Core Motion's automotive signal suggest you're in a vehicle now show an in-session "Still walking or driving?" banner; if unresolved, the session is flagged and excluded from personal records, route history, and challenge/badge progress (the walk itself is still saved, just not counted)
- Unified activity share card replacing the old pet-walk-only share image — choose Silhouette (route line only, default) or Map (real geography, cropped) style, with an optional App Store link toggle
- Run challenges now support distance and pace goals, not just step counts, with activity-type filtering — existing step-based challenges are unaffected
- One unified active-session experience for every activity — guided routes, free walks, runs, and rides now share a single session screen built on the guided-walk design (stats bar, pause control, end dialog, map), instead of two visibly different implementations; route guidance appears only when the route has waypoints, POI chips and the breadcrumb trail only on free sessions
- One end-of-activity summary for every in-app end path — Finish, End, Save Route & End, the inactivity prompt's End, and reaching a route's endpoint all show the same summary (stats, personal records, pet progress, share, Save as Route, Schedule Again); previously guided walks ended manually saved silently with no summary
- Activity-aware language everywhere — every card, banner, prompt, button, Live Activity label, and icon now speaks the selected activity's language ("Run Complete!", "Still Riding?", "End Run", running/cycling symbols) instead of hardcoded "walk"; "Walk History" is now "Activity History"
- Active walk sessions persist across the whole app instead of being tied to the map view — minimize any session (swipe down or tap the chevron) and keep tracking from a persistent mini tile visible on every screen, with tap-to-reopen and a stop control
- All four ways to start a session (Route Finder, the dashboard tile, My Routes, Activity History) present the same sheet-based screen with native swipe-to-minimize
- Live Activity / lock screen has interactive Pause, Resume, and End buttons that work without opening the app
- Resume-after-force-quit: if the app closes unexpectedly mid-session (crash, memory pressure, or a manual force-quit), a lightweight checkpoint written every ~15 seconds — now including the GPS breadcrumb trail — lets you pick the session back up on next launch via a "Resume Your Activity?" prompt, folding any downtime into paused duration so the numbers stay honest
- Checkpoints not resumed within 4 hours are automatically saved to Activity History as a completed activity (dated by start time, elapsed cut off honestly at the last checkpoint) instead of being discarded — delete it from history if you don't want it; sub-50m accidental starts are dropped
- Auto-pause: if the "Still walking?" inactivity prompt goes unanswered for ~5 minutes while you're still stationary, the session pauses itself (with a notification if the app is in the background) so a forgotten session doesn't inflate your time and pace; answering "Keep Tracking" resumes it
- Cycling sessions show speed (mph or km/h) instead of foot pace on the in-session stats, Lock Screen, Dynamic Island, share card, and Route Detail
- Free sessions gained Pause/Resume, working Live Activity buttons, minimize/reopen, resume-after-force-quit, and the "Still walking?" inactivity prompt — all of which previously existed only for guided routes

### Changed
- Activity type on a completed session (Walking/Running/Cycling/Indoor) can now be edited after the fact, in case of a mis-tap when starting
- Version and build numbers now come from a single `Versions.xcconfig` shared by the app, widget extension, and tests (the widget had drifted to reporting 1.0 while the app reported 1.9)
- Privacy policy updated to accurately describe private-iCloud sync of walk history, community content publishing, and silent sync signals; the walk-resume section now describes the save-to-history behavior
- Live Activity intents' Shortcuts-facing titles are now "End Activity" / "Pause or Resume Activity"
- Accessibility pass on the rebuilt session and summary screens: every icon-only control (stop, pause/resume, minimize, mini-tile reopen, audio/water/checkpoint toggles, pet and POI buttons, banner dismissals) now has a VoiceOver label; stat cells, summary tiles, pet rings, and PR cards read as single phrases; POI pins and filter chips meet the 44pt tap target

### Fixed
- **[Fix]** Phantom Live Activities survived a force-quit and could not be cleared with the End Walk button
  - What was broken: the Live Activity manager only tracked its in-memory reference; after a force-quit that reference was gone while the system still showed the banner, so End did nothing and each new session stacked another orphan on the lock screen.
  - What changed: all end/reap paths now work from the system's own activity list — at launch, in the End intent when no session exists, and before starting a new activity; resuming a checkpointed session starts a fresh, correctly-populated Live Activity.
  - Affected versions: since Live Activities were introduced (1.8.1); surfaced by the resume-after-force-quit QA pass.
- **[Fix]** Workouts ended from the Live Activity End button or the mini tile never reached Apple Health
  - What was broken: those two end paths stopped the session without finishing the HealthKit workout builder, silently abandoning the workout for every activity type. Only the in-screen Finish button saved to Health.
  - What changed: every save path finishes the workout; every discard path explicitly discards it (a first fix briefly wrote discarded walks to Health — corrected before release).
  - Affected versions: 1.8.1–1.9.
- **[Fix]** Walks ended manually (rather than by reaching the route's actual endpoint) were silently discarded instead of saved to history
  - What was broken: every manual "end early" path called `session.stop()` without writing the session to history; only completing a route saved anything.
  - What changed: every manual exit saves by default through one shared method, with an explicit "Discard" as the only way to lose data on purpose.
  - Affected versions: since guided walks were introduced; found in code review.
- **[Fix]** Live Activity Pause, Resume, and End buttons did nothing on a physical device
  - What was broken: `openAppWhenRun` needed to be `false`; a force-unwrap crash surfaced once buttons fired; the banner's state never refreshed outside SwiftUI's foreground render cycle; the elapsed timer briefly showed a year-4001 value (`Text(timerInterval:)` counts down by default) and then hugged the left edge.
  - What changed: intents push `ActivityContent` updates directly; the timer uses SwiftUI's native live-ticking text with `countsDown: false` and explicit centering.
  - Affected versions: since interactive buttons were added in 1.9.
- The walk-resume checkpoint file (which holds GPS breadcrumbs) is now excluded from iCloud backup, and write failures are logged instead of swallowed
- The motion-permission description had two conflicting sources (a stale build setting shadowing the correct Info.plist string); the stale copy is removed
- Live Activity's "remaining distance" stat, which showed a misleading "0 ft" for a free session, is hidden — the Dynamic Island shows live pace (or speed) in that slot instead
- Share button's loading spinner now has an accessibility label

### Internal
- Test suite grew from ~70 to 123 tests: snapshot/restore math, session logic, activity vocabulary, pace/speed formatting, auto-pause timing, breadcrumb thinning, personal records, and challenge progress/filtering are all unit-tested; CI gained a language-consistency guard and a report-only SwiftLint step
- Xcode-agent prompts are committed under `prompts/` as an audit trail; the pre-release security and accessibility audit is preserved under `audits/`

---

## [1.8.1] - 2026-08-26

### Added
- 17 new badges across 6 new categories — Rides (Two Wheels, Century Ride, Pedal Power, Cross Trainer, Road Warrior), Pets (First Walkies, Pack Leader, Paw Prints), Explorer (Cartographer, Community Builder, Trailblazer, Route Scout), Consistency (Rain Check), Collection (Note Taker, Historian, Wockett Giver), Social (Challenge Accepted)
- Live Activity on lock screen now appears during free walks and free rides, not just guided routes
- Tapping the weather chip opens Apple Weather for the full local forecast
- Report and block controls on community route cards, challenge cards, and achievement feed posts — flagged content disappears immediately
- Content filter on all community text (route names, challenge titles, feed messages) prevents profanity and enforces length limits before publishing to CloudKit
- Wocketts received counter — publishing a community route tracks how many upvotes it earns; visible on the badges screen

### Fixed
- Splash screen now appears instantly on cold launch; the dashboard no longer flashes before it
- Force-unwrap crashes removed in the custom route builder, weekly and monthly calendar views, and challenge scheduling
- CloudKit sync now triggers correctly on push notification (resolves a silent background sync failure)
- Control Center start-walk shortcut correctly signals the main app via shared App Group UserDefaults

### Changed
- "Century" badge renamed to "Century Walk" — earned state is preserved; "Century Ride" (100 km cycled) is now a separate badge
- Weather temperatures display as whole numbers throughout the app

---

## [1.7] - 2026-08-24

### Added
- Real step counting via CMPedometer during walks (replaces distance-estimated steps)
- Cadence display (steps/min) in walk HUD
- Hourly weather forecast strip (next 6 hours) on home screen weather chip and route finder weather widget
- `WalkSession.steps` field persists actual pedometer count; older sessions fall back to distance estimate automatically
- WocketWidget extension: home screen widget, Live Activity on lock screen during walks, Control Center shortcut (iOS 18+)
- `NSSupportsLiveActivities` and `NSSupportsLiveActivitiesFrequentUpdates` added to Info.plist — lock screen walk tracking now works
- Walk Reminders via EventKit: schedule recurring walk reminders from Settings
- Activity detection banner on home screen — suggests starting a walk when motion is detected
- Fun Stats card: total distance expressed as Golden Gate Bridge crossings, marathons, Empire State Building climbs, and % around Earth
- Milestone markers every 1 km on routed walks
- `PrivacyInfo.xcprivacy` privacy manifest

### Changed
- WeatherKit attribution link corrected to `weatherkit.apple.com/legal-attribution.html`
- Weather chip now shows denied / failed / retry states instead of silently disappearing
- Location permission requested on first launch so weather chip appears for new users
- Map zoom range expanded to 30 m – 50 km (was capped at 600 m)
- `NSMotionUsageDescription` updated to reflect CMPedometer usage
- `NSCalendarsWriteOnlyAccessUsageDescription` added (required for iOS 17+ calendar write access)
- Firebase removed — crash reporting and analytics now provided by App Store Connect and MetricKit natively; reduces binary size ~15–20 MB and simplifies privacy declarations

### Fixed
- Force unwrap crashes: `allCoords.last!`, `lens.last!`, `GaitMetricConfig.all.first!`, centroid division-by-zero on empty waypoints
- `BackgroundTaskManager`: replaced strong self and force casts (`as!`) with `[weak self]` and safe `as?` casts
- SwiftData `@Model` properties all have default values (CloudKit compatibility requirement)
- AppModelContainer: four-tier fallback (CloudKit → local → wipe+retry → in-memory); no more `try!` on non-memory paths
- Step dashboard now re-reads HealthKit after a walk completes
- `print()` statements wrapped in `#if DEBUG` to keep production logs clean

---

## [1.6] - 2026-08-10

### Added
- Walk HUD with live step count, distance, duration, and pace
- Walk pause / resume
- POI map during walks (nearby points of interest)
- Pet walk tracking — walk with pets, track their steps and streaks
- Personal records (PRs) — fastest pace, longest walk, most steps in a day
- Streak nudge notifications
- Background location tracking (screen-off)
- Crashlytics crash reporting (later removed in 1.7)

### Fixed
- Walk session persistence — interrupted walks can be resumed

---

## [1.5.1] - 2026-07-27

### Changed
- Route intelligence overhaul: elevation profiles, difficulty badges (Easy → Expert), weather widget in route finder

---

## [1.5] - 2026-07-27

### Added
- Walk session persistence and resume
- Look Around previews for route start points
- Monthly calendar heatmap
- Achievement feed

### Changed
- Splash screen updated to match app icon

---

## [1.4] - 2026-07-26

### Added
- Wocketts (collectible in-app items)
- Badge pinning — pin up to 2 badges to the home screen ring column
- Walk notes — add a note when saving a walk
- Indoor walk mode (stationary, no GPS)
- Animated splash screen (W letterform)

### Changed
- Action grid polish and spacing standardisation

---

## [1.3] - 2026-07-26

### Added
- Bike ride mode with distance and pace tracking
- HealthKit workout saving (distance, calories, GPS route) for walks and rides
- Rolling badge column on home screen cycles through unearned badges
- Map tile style toggle (standard / satellite)

### Fixed
- Smooth view transitions throughout the app
- Ride mode icon and history label

---

## [1.2] - 2026-07-25

### Added
- Streak system with streak badges
- Badge collection with earned/progress rings
- Revolving animated banner
- Manual walk entry
- Calendar week swipe navigation

### Fixed
- App display name shows "Wockett" instead of "PoCSquat"

---

## [1.1] - 2026-07-25

### Added
- Multi-pet support
- Walk navigation (turn-by-turn)
- Route intelligence: nearby route suggestions with distance, elevation, and difficulty
- Step calendar (weekly view with daily breakdown)
- Community route sharing via CloudKit
- Route bookmarking
- Free walk mode with live GPS tracking and walk summary
- 2×2 action grid replacing single start button

---

## [1.0] - 2026-07-24

### Added
- Daily step goal with animated progress ring (reads from Apple Health)
- WeatherKit current conditions on home screen
- Custom route builder with waypoints
- In-app map navigation
- Walk history
- Pet profiles with individual goals
- Privacy policy and App Store submission
