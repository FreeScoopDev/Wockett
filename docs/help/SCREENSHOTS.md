# Help page screenshots (Wockett)

Every screenshot on the help page is listed in `Help/HelpGuide.json`, the file `scripts/help_page.py` makes `docs/help.html` from: each article's `shots` gives the file in `docs/help/`, its alt text and its size. This file lists them so a session on a Mac can retake them in one pass. It is excluded from the website (`docs/_config.yml`).

## Retake them: one command

```bash
scripts/help_screenshots.sh
```

It retakes every scripted screenshot below from seeded demo data, with no tapping: it boots a simulator of its own ("Wockett Help iPhone 17", an iPhone 17 created the first time), sets dark appearance and the 9:41 status bar, grants location and walks it along Central Park West, runs the opt-in UI tests in `WockettUITests/HelpScreenshotTests.swift`, shrinks each capture into `docs/help/`, updates its size in `Help/HelpGuide.json` if it changed, and finishes with `python3 scripts/help_page.py` and `--check`. A full run takes about 10 minutes: a minute or two to build, then about 8 for the tests (measured 2026-12-03).

- **One section or one screenshot:** `scripts/help_screenshots.sh pets`, or `scripts/help_screenshots.sh routes-trails-list` (a file name without `.jpg`). Any file-name prefix works; several may be given. `--list` shows what is scripted and by which test.
- **Before committing,** look at every image it replaced. The tests check they reached the right screen, not that it looks right.
- It refuses to start while another `xcodebuild` is running, builds into a scratch folder it deletes, and exits non-zero if any selected screenshot was not taken (the file is then left as it was).
- A new screenshot needs a capture in `HelpScreenshotTests.swift` and a line in the script's `SHOTS` list, or a row under "Still manual".

### Still manual

The demo data cannot reach these, so they keep the existing image until someone retakes them by hand (recipe below):

| File | Why |
| --- | --- |
| `help/challenges-challenges-list.jpg` | needs a challenge in CloudKit's public database: creating one needs a simulator signed in to iCloud, and the demo data has none |
| `help/challenges-challenge-detail-with-leaderboard.jpg` | same |
| `help/challenges-share-button.jpg` | same |
| `help/challenges-share-sheet.jpg` | same, and the share sheet is system UI |

## By hand (fallback)

- **Demo data:** run a Debug build on an iPhone 17 simulator with the launch argument `-WKTUITest`. It seeds the screenshot demo data, skips the splash and permission prompts, and turns off animations. Watch for the known issue where the seeded dashboard can look zoomed or cut off; retake if it does.
- **Appearance:** Dark, to match wockett.app.
- **Health:** the Simulator has no Health app, so step rings read 0 unless the demo data covers them.
- **Status bar:** `xcrun simctl status_bar booted override --time 9:41 --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3`
- **Capture:** `xcrun simctl io booted screenshot raw-ID.png`
- **Shrink** (keeps the page light): `sips -Z 1300 -s format jpeg -s formatOptions 80 raw-ID.png --out docs/help/ID.jpg`
- **Place it:** overwrite `docs/help/ID.jpg`. A new screenshot goes in the article's `shots` in `Help/HelpGuide.json` as `{"file": "ID.jpg", "alt": "…", "width": 598, "height": 1300}`. Never edit `docs/help.html` by hand.
- **Done when** `python3 scripts/help_page.py` runs clean (it fails if a file is missing or its size differs from the JSON's), `python3 scripts/help_page.py --check` passes, and every image loads. Check the page at phone width before opening the pull request.
- Show no real names, phone numbers or addresses: demo data only.

## The list


### Getting started

| File | Screen |
| --- | --- |
| `help/start-home-start-an-activity.jpg` | Home, "Start an activity" |
| `help/start-walk-in-progress.jpg` | walk in progress |
| `help/start-finish-your-walk.jpg` | "Finish your walk?" |
| `help/start-walk-complete.jpg` | "Walk complete!" |

### Walking your dog

| File | Screen |
| --- | --- |
| `help/pets-home-crew-add-your-dog.jpg` | Home, Crew "Add your dog" |
| `help/pets-add-a-pet-form.jpg` | "Add a Pet" form |
| `help/pets-my-pets-list.jpg` | "My Pets" list |
| `help/pets-my-pets-toggles.jpg` | My Pets toggles |
| `help/pets-walk-more-panel-crew-on.jpg` | walk "More" panel, "Crew on this walk" |
| `help/pets-home-crew-rings.jpg` | Home crew rings |
| `help/pets-pet-detail-last-7-days.jpg` | pet detail, "Last 7 days" |

### Challenges

| File | Screen |
| --- | --- |
| `help/challenges-community-start-a-challenge.jpg` | Community, "Start a challenge" |
| `help/challenges-new-challenge-form.jpg` | "New Challenge" form |
| `help/challenges-goal-options.jpg` | goal options |
| `help/challenges-challenges-list.jpg` | Challenges list |
| `help/challenges-challenge-detail-with-leaderboard.jpg` | challenge detail with Leaderboard |
| `help/challenges-share-button.jpg` | challenge screen, "Share Challenge" |
| `help/challenges-share-sheet.jpg` | share sheet with the invitation |

### Making routes

| File | Screen |
| --- | --- |
| `help/routes-home-my-routes.jpg` | Home, "My Routes" |
| `help/routes-build-route-map-with-waypoints.jpg` | "Build Route" map with waypoints |
| `help/routes-save-route-name-sheet.jpg` | "Save Route" name sheet |
| `help/routes-summary-save-as-custom-route.jpg` | summary, "Save as Custom Route" |
| `help/routes-route-name-prompt.jpg` | route name prompt |
| `help/routes-saved-route-detail.jpg` | saved route detail |
| `help/routes-guided-walk-on-route.jpg` | guided walk on route |
| `help/routes-routes-tab-find-routes.jpg` | Routes tab, "Find Routes" |
| `help/routes-results-panel.jpg` | results panel |
| `help/routes-trails-list.jpg` | Trails list |
