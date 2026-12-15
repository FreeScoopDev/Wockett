# CI — what runs, where, and why

Written 2026-09-07. Correct it when it goes stale.

Wockett's CI is split across two providers on purpose. This file exists because
the Xcode Cloud half is configured in App Store Connect and **cannot be
expressed as a file in this repo** — Xcode Cloud has no workflow-as-code format.
Without this document, the definition of what gates `main` lives in one web UI
and nowhere else.

## The required checks on `main`

`main` is protected: no direct pushes, no force-push, no deletion, and these five
checks must pass before a PR can merge. `.claude/app.json` → `requiredChecks` is
the list; `~/.claude/toolkit/bin/repo-check.sh .` confirms the ruleset matches it.

**The protection is a repository *ruleset*, not legacy branch protection.** This
matters when checking it: `gh api repos/FreeScoopDev/Wockett/branches/main/protection`
returns **404 "Branch not protected"** even though `main` very much is. That 404
was read as "protection was removed" on 2026-09-08. Use this instead:

    gh api repos/FreeScoopDev/Wockett/rulesets
    gh api repos/FreeScoopDev/Wockett/rulesets/<id from the line above>

| Required check | Provider | Runner | Bills at |
| --- | --- | --- | --- |
| `Unit tests (iOS)` | GitHub Actions | `xcode-27` (Xcode 27.2) | Free: public repository |
| `Language-consistency guard` | GitHub Actions | `ubuntu-latest` | 1× |
| `SwiftLint` | GitHub Actions | `ubuntu-latest`, `ghcr.io/realm/swiftlint` container | 1× |
| `Critic verdict` | GitHub Actions | `ubuntu-latest` | 1× |
| `Staff dashboard tests` | GitHub Actions | `ubuntu-latest`, Node 22 | 1× |

Anything else reported on a PR is advisory and does not gate the merge.

## GitHub Actions — `.github/workflows/guards.yml`

Cheap repo guards that need no Apple toolchain. The macOS jobs were removed from
here on 2026-09-04 because they billed at 10× on a private repository; they came
back as `tests.yml` on 2026-09-28 (below), free now that the repository is public.

| Job | Required? | What it does |
| --- | --- | --- |
| `language-guard` | **Yes** | Greps `Views/`, `Intents/` and `WocketWidget` for hardcoded walk-specific copy (`"End Walk"`, `"Walk History"`, …). Fails the build if any reappear — user-facing copy must read the session's `ActivityMode`. |
| `swiftlint` | **Yes** (since 2026-09-09) | Runs SwiftLint 0.65.1 (the image tag pinned in `guards.yml`; 0.57.0 until 2026-09-26) from `ghcr.io/realm/swiftlint` against `.swiftlint.yml`. Fails on any error-severity violation. |
| `staff-dashboard` | **Yes** (since 2026-10-15) | `node --test` on `tests/staff/` and `tests/c/`: the moderator dashboard's rules (`docs/staff/logic.js`, `actions.js`) and the challenge link page's (`docs/c/link.js`). Required because the dashboard acts on live CloudKit data: a wrong rule removes or misreports real users' content. |

### Reading the SwiftLint result

The job fails on any error-severity violation and is a required check, so red
is red. Warnings do not fail it; read the `Found N violations, M serious` line
in the job log for those. (Until 2026-09-09 the job ran with
`continue-on-error` and its green tick meant nothing — that caveat is gone.)

**Current, as of 2026-11-04** (SwiftLint 0.65.1, `scripts/lint.sh`):

```
140 violations, 0 at error severity
```

The 32 error-severity violations that stood on 2026-09-08 (26 `force_unwrapping`,
3 `large_tuple`, 1 `function_parameter_count`, 1 `force_try`, 1 `force_cast`)
were cleared in #17 and `continue-on-error` removed the same day. `large_tuple`
and `function_parameter_count` were disabled rather than fixed — style rules from
the same family as the four size rules already off. The remaining 140 are
warnings and do not fail the job.

The pre-tuning baseline was **863 violations, 33 serious**, of which 669 were
`comma` + `colon` — in this codebase almost entirely deliberate column alignment
in property blocks. Those two rules were disabled in the 2026-09-08 config pass,
which is what took the count to 191.

> An earlier version of this file predicted 127 rather than 191. That figure was
> measured with `swiftlint --config /tmp/…`, which silently disabled the
> `excluded:` paths and linted `WockettTests` as well. Always measure with
> `scripts/lint.sh`, which refuses to report numbers unless it can prove the
> exclusions took effect.

### Do not run `swiftlint --fix` on this codebase without verifying the build

Tried on 2026-09-07. It broke compilation twice, on two different rules:

- **`redundant_discardable_let`** rewrote `let _ = f.unitStyle = .abbreviated`
  to `_ = f.unitStyle = .abbreviated` inside a `@ViewBuilder`. `let _ =` is a
  declaration the builder skips; bare `_ =` is a statement of type `()` that it
  tries to render → `type '()' cannot conform to 'View'`.
- **`empty_count`** rewrote `alert.buttons.count > 0` to
  `!alert.buttons.isEmpty` in the UI tests. `XCUIElementQuery` has no `isEmpty`.

The second one mattered beyond autofix: `empty_count` was an opt-in rule set to
`error`, and at least one of its violations **could not be fixed the way the
rule wants**, so it would have gated merges on correct code the moment the job
stopped being advisory. It was dropped from `opt_in_rules` in the 2026-09-08
config pass, along with `colon`, `comma` and `redundant_discardable_let`.

Autofix is not free here. Any run needs a full build and test afterwards.

### When CI fails and local passes

First compare versions: `swiftlint version` locally against the image tag in
`guards.yml`. On 2026-09-09 macOS said 0 error-severity violations and CI said
1, at `HomeWeatherView.swift:91`, a `URL(string: "https://…")!`. This section
used to call that a macOS/Linux difference at 0.65.1, but CI was pinned to
0.57.0 at the time. Tested on 2026-09-26 with a probe commit on #83 and locally:
0.65.1 exempts a force-unwrapped `URL(string:)` whose argument is a plain string
literal, on both macOS and the Linux image, and flags an interpolated or
variable URL and every other force-unwrap; 0.57.0 flags the literal as well. CI
now pins 0.65.1, so local and CI agree. CI is the arbiter.

Finding the line: the job log shows `##[error]Force unwrapping should be
avoided` with **no file or line**, and fetching the raw log through the API
does not restore them. The **check-run annotations** do:

    gh api repos/FreeScoopDev/Wockett/check-runs/<job id>/annotations \
      --jq '.[] | select(.annotation_level=="failure") | "\(.path):\(.start_line) \(.message)"'

The job id is the `id` of the check run on the commit
(`gh api repos/FreeScoopDev/Wockett/commits/<sha>/check-runs`).

Fixing it: remove the unwrap. Do not add a `swiftlint:disable` comment — an
annotation is precisely the thing two SwiftLint runs may honor differently,
and it was the wrong first guess here.

## GitHub Actions — `.github/workflows/critic-verdict.yml`

Added 2026-10-09. Fails a major PR (a `feat/` branch, or more than
`criticMinLines` changed lines of Swift outside `WockettTests` and
`WockettUITests`, from `.claude/app.json`) whose description records no critic
verdict, or a BLOCK one. The shared PROCESS.md makes the critic a step on every
major change; this checks the step happened, not that the review was good. A
workflow of its own because it re-runs when the description is edited. Not
required until it has posted on a PR. **Required since 2026-10-09**, after it
posted on #158 and failed a deliberate break (#159: a `feat/` PR with no
verdict went red).

## GitHub Actions — `.github/workflows/tests.yml`

Added 2026-09-28. Runs the two test targets as **two parallel jobs** on
GitHub's `xcode-27` runner (`macos-26` until 2026-11-25) for every pull request and every push to `main`,
each through the shared toolkit's `bin/test.sh` (checked out at a pinned
commit), so CI and a local `scripts/test.sh` judge a run by the same three
signals. The runner image ships Xcode 27.2 (27B52), the build Xcode Cloud
gets from `Latest Release` today (2026-12-15; that will move ahead of this runner when Apple releases a newer Xcode, see Xcode Cloud below), and each job selects it explicitly. GitHub calls the `xcode-27` image a
preview; if it misbehaves, `macos-26` with Xcode 26.6 is the way back until
April 2027, when Apple stops accepting uploads built without the iOS 27 SDK
(ITMS-90725, first seen on another upload 2026-11-25).

Why it exists: on 2026-09-28 the Xcode Cloud usage page showed 18 h 19 m of
the 25 included hours used this period, 150 `CI Tests` builds at 7 minutes
each against 14 minutes for six Release Flow archives. When the hours run out, the required check never
reports and every PR sits at "Expected" until the month resets. The repository
is public, so GitHub-hosted runners, macOS included, are free; the 2026-09-04
reason for leaving GitHub Actions (10x billing on a private repo) is gone.

| Job | What it does |
| --- | --- |
| `What changed` | Linux. Classifies the PR's changed paths with `.github/scripts/classify_changes.sh`. |
| `Unit tests (iOS)` | macOS. `WockettTests` (`--unit-only`), one pre-booted simulator, no parallel clones (since 2026-12-03: on Xcode 27.2 a clone's test runner often "hung before establishing connection"). **Required.** No retries. **Skipped** when every changed path is one the app build cannot see (docs, changelog entries, `prompts/`, `audits/`, `tools/`, the pack-build scripts, the guards workflow, lint config). A job skipped by `if:` reports Success and still satisfies a required check; a path filter on the trigger would leave the check "Expected" and block the merge. Anything unrecognized, and an empty diff, runs it. |
| `UI smoke tests (iOS)` | macOS. `WockettUITests` (`--ui-only`), one pre-booted simulator, no parallel clones. A failing test is retried once (`-retry-tests-on-failure -test-iterations 2`, since 2026-12-03) and fails the job only if it fails twice. **Advisory**, see below. Same skip rule. |
| `Trail pack builder tests` | Linux. `python3 -m unittest discover -s tools/tests`, only when `tools/` changed. |

**When the macOS jobs run (policy since 2026-10-25).** The two macOS jobs run
on a pull request only when it is **ready for review** and the change is not
docs-only. A **draft** pull request skips them, and so does a docs-only one;
mark the draft ready for review (the `ready_for_review` trigger) and they
start. A **push to `main` always runs everything**, drafts and the classifier
being irrelevant there. Both skips are job-level `if:` conditions, never
trigger filters, so the required `Unit tests (iOS)` check still reports
(skipped counts as passing). GitHub will not merge a draft anyway, so the
merge always follows a ready-for-review run. Converting a PR back to draft does not
cancel or restart anything.

A newer push to the same PR cancels the run in progress; a push to `main` is never canceled by the next merge (`cancel-in-progress` is on only for `pull_request` events), because that run is the only test of the merged state. A failing run uploads
the xcodebuild log, its stderr and the xcresult bundle as the `test-results`
artifact (7 days).

**No signing setup, and do not disable signing.** A simulator build is
ad-hoc signed with its entitlements and needs no certificate. The 2026-09-04
workflow passed `CODE_SIGNING_ALLOWED=NO`; tried again on 2026-09-28, that
crashed the app at launch, before any test ran (`EXC_BREAKPOINT` on the main
thread, in `CKContainer.init(identifier:)` under `TrailPackLibrary.shared`,
called from `SquatCounterApp.init()`). `CKContainer` traps when the app has
no iCloud entitlement, and an unsigned build has no entitlements at all. The
old workflow got away with it only because nothing created a container at
launch before 1.12.

**`Unit tests (iOS)` is required since 2026-09-28; `UI smoke tests (iOS)` is
advisory.** Proven the way `NEW-APP.md` part 4 asks: a throwaway PR with a
deliberately broken unit test (#96) turned the check red, and its failed run
uploaded the log and result bundle. `.claude/app.json`'s `requiredChecks`
then swapped `Wockett | CI Tests | Test - iOS` for `Unit tests (iOS)`,
`repo-check.sh --apply` updated the ruleset, and Joe changed Xcode Cloud's
`CI Tests` start condition (below).

Why the UI job is advisory: the runner is a 3-core M-series machine with no
build cache, and the three full-scheme runs on 2026-09-28 showed the UI
target cannot yet be trusted to it. Run 1 (#95): 32 min, `testAccessoryBar`
failed at 324 s. Run 2 (#97): 33 min, the UI test runner "timed out while
preparing to run tests" after all 393 unit tests had passed. Run 3 (#96): 42
min, the seven smoke tests took 42 to 684 s each, `testRoutesReachable`
timed out on a UI query, and one timing-sensitive unit test missed a 5 s
poll (now 30 s). The unit target passed every time. Until the UI job has
gone green on, say, five consecutive PRs, a red UI job is a signal to read,
not a block; run `scripts/test.sh` (the full scheme) locally before pushing
a change that touches the UI, as the process already asks. When it has
proven itself, add `UI smoke tests (iOS)` to `requiredChecks` and re-apply.

**What the UI job does not check.** The job sets `WOCKETT_CI=1`
(`TEST_RUNNER_WOCKETT_CI` in `tests.yml`), and these tests react to it or to
the runner's lack of outside services. All of them run on a local
`scripts/test.sh`, where `WOCKETT_CI` is not set (and on Xcode Cloud's daily
run when that workflow is enabled; found disabled on 2026-12-15, see below).

| Test (`WockettUITests`) | On the Actions runner | Why |
| --- | --- | --- |
| `testGuidedWalkEndedFromLiveActivityReturnsHome` (`SmokeTests`) | Skipped | The runner doesn't drive Notification Center reliably (flaky across runs, see the test's comment). |
| `testSavedRouteWeatherOpensCollapsed` (`SmokeTests`) | Skipped | Needs WeatherKit, which the runner may not reach. |
| `testRoutesResultsFitAtAccessibility2` (`SmokeTests`) | Runs, but doesn't require the weather tile | Same WeatherKit reason. |
| `testElevationChartAtAccessibility2` (`SmokeTests`) | Skips when the elevation service doesn't answer | Public elevation API; any run, not only CI. |
| `testTrailRegionsStackAtAccessibility2` (`SmokeTests`) | Skips when no region is listed | Needs CloudKit's public database and a network; any run. |
| `test_video_10_start_a_challenge_and_share_it` (`HowToVideoTests`) | Skips when Create Challenge errors | Needs a simulator signed in to iCloud; any run. |
| `testTrailStartIsOnTheFirstScreenAtAccessibility2` (`SmokeTests`) | Always skips | No `-WKTUITest` location is within 150 m of a trail, so trail Start never shows; any run. Checked by hand with a temporary radius change (spec fix/route-start-visible). |

## Xcode Cloud

Configured at App Store Connect → Wockett → Xcode Cloud → Manage Workflows.
Two workflows, both
pointed at `https://github.com/FreeScoopDev/Wockett.git` / `PoCSquat.xcodeproj`.

Neither has "Restrict Editing" enabled, so any team member can change them —
which is the other half of why this file exists.

### `CI Tests` — formerly the workflow that gated `main`

**Disabled as of 2026-12-15** (the App Store Connect API reports the workflow
as not enabled, last modified 2026-11-13), so there is currently no daily
Xcode Cloud run and the Actions UI job is the only automatic UI signal. The
description below is how it runs when enabled.

**Changed on 2026-09-28**: its *Pull Request Changes* start condition was
replaced by **On a Schedule for a Branch: `main`, daily at 2:00 AM Eastern
Time** (Joe set it in App Store Connect that day), so the full scheme still
runs once a day on Xcode Cloud's fast, reliable hardware (about 3.5 hours a
month) while PR tests run on GitHub Actions (`tests.yml`, above). A red daily
run is the UI regression signal while the Actions UI job is advisory. Each
run still consumes one build number. The rest of the workflow is described
here as it was.

| | |
| --- | --- |
| Start condition | **On a Schedule for a Branch** — branch `main`, daily at 2:00 AM Eastern Time (since 2026-09-28; was *Pull Request Changes*, source `Any Branches`, target `main`) |
| Auto-cancel | On. A newer push to the same source branch cancels the running build. |
| Action | **Test - iOS** — platform iOS, scheme `PoCSquat`, **Required to Pass**, Test Option `Test (Use Scheme Setting)`, 1 destination |
| Environment | **Xcode 26.6 (17F113) / macOS Tahoe 26.5.1**, pinned explicitly, as read from the App Store Connect API on 2026-12-15 (macOS 26.6.2 before 2026-09-15, see below). The workflow is disabled, so this was left alone when `Release Flow` moved to `Latest Release` that day; set it to match `Release Flow` before enabling it again. |
| Clean | **Off** — restores derived data and caches, so runs stay fast |
| Notifies | Slack `#ci_tests`, all successes and failures. No email recipients. |

This workflow used to be the source of the required `Wockett | CI Tests | Test - iOS` check; it is no longer required (since 2026-09-28, `Unit tests (iOS)` replaced it). Note
that "Use Scheme Setting" means **the `PoCSquat` scheme decides which test
targets run** — if a target is added to or removed from the scheme's Test
action, CI coverage changes with no visible edit to this workflow or to CI
config. Check the scheme, not this page, when asking "what does CI actually
run?"

### `Release Flow` — the only release path

Every Release Flow build since the 26.6 pin, including 230 to 232
(versions 1.20 to 1.22), was archived with Xcode 26.6. Uploads
need the iOS 27 SDK from April 2027 (ITMS-90725), which is why the
Environment row below moved off 26.6 on 2026-12-15. The first archive on
Xcode 27 is the next release; check that its upload shows no ITMS-90725
warning.

| | |
| --- | --- |
| Start condition | **Manual Start** only, restricted to **`main`**; Pull Request and Tag both **Not Enabled** |
| Action | **Archive - iOS** — platform iOS, scheme `PoCSquat`, Distribution Preparation **TestFlight and App Store** (changed by Joe 2026-09-23; was TestFlight (Internal Testing Only)) |
| Environment | Xcode **`Latest Release`** and macOS **`Latest Release`** (set by Joe 2026-12-15, confirmed from the App Store Connect API the same day; that day it meant Xcode 27.2 (27B52)). It was Xcode 26.6 / macOS Tahoe 26.5.1, pinned, from 2026-09-08 until then. It follows Apple's releases by itself, see "Xcode and macOS" below. |
| Clean | **On** — no cache restore, slower but reproducible. Correct for a release build. |
| Post-action | **TestFlight Internal Testing** to the internal tester group. Added by Joe 2026-09-23; before that there was none, so a finished build sat in App Store Connect without reaching the TestFlight app. Step 4 of the ship path (test on a phone) depends on it. |
| Notifies | Slack `#wockett_release_updates`, all successes and failures. No email recipients. |

Releases are therefore never automatic: nothing archives on a tag or a merge,
only when someone presses Start. Since 2026-09-23 this is the **only** release
path; the steps are in `CLAUDE.md` → Process → "Shipping a version".

**Until 2026-09-23 Release Flow could not produce an App Store build.**
Distribution Preparation "TestFlight (Internal Testing Only)" marks the build
as internal-only, and Apple never accepts such a build for App Store review or
external testing. So 1.11 (builds 77 and 82) never reached the public store,
which went from 1.10 to 1.12. It is also why 1.12 was a manual Xcode archive.
That archive built Joe's working tree, and a fast-forward 14 s into it left #53
out of build 84. A manual archive is now emergency-only (Xcode Cloud itself
down).

Joe named the setting "TestFlight and App Store" on 2026-09-23. A parallel
session reported the same change as "App Store Connect". Whatever the label,
the check that matters: a Release Flow build must appear under **Add Build** on
an App Store version page. Combined with Xcode Cloud's build-number
auto-increment, this is the most likely explanation for 1.10 shipping as build
24 while `Versions.xcconfig` read 23 — a manual Release Flow run took the next
number from App Store Connect and the file was never reconciled.

### The build number is one counter for the whole app

Xcode Cloud's "Build N" is a single sequence per app, shared by **every**
workflow. A `CI Tests` run on a pull request consumes a number exactly as a
`Release Flow` archive does, and so does a run that fails in 14 seconds.
The archive's `CFBundleVersion` is whatever number Release Flow happened to
draw. On 2026-09-15 build 77 shipped to TestFlight; the re-archive for the
same version, after two PRs (four CI runs) and one local archive attempt,
came out as **82**. Nothing was wrong.

Consequences:

- "The next build will be N" is never a safe statement. Read the number off
  the finished archive (Slack `#wockett_release_updates` or App Store Connect)
  and give it to Claude, which writes it into the Notion Releases row.
  `Versions.xcconfig` is **not** updated: Release Flow ignores its build
  number, and only an emergency manual archive reads it.
- Gaps in the TestFlight build list are normal and carry no information.
- The three failure signatures are still recognizable regardless of number:
  parent status fails in seconds with no child check-run → environment pin
  retired; child check-run appears, `action_required` in ~30 s, message
  "conflict with changes made on the pull request target branch" → merge
  `main` into the branch and push (seen on #33 and #36); **no parent status
  at all** — see the next section.

### Xcode Cloud never received the pull-request event

The third shape, met three times: #42 and #44 on 2026-09-16, #55 on
2026-09-23. The two GitHub Actions checks run within seconds of the PR
opening, and Xcode Cloud posts **nothing**: no `Wockett | CI Tests` parent
status, not even `pending`, and no `Test - iOS` child check-run. The PR sits
at "1 expected, 2 successful checks" indefinitely — 51 minutes on #42,
1 h 47 m on #44, 5 m 20 s on #55 before it was re-fired — while other PRs
opened minutes either side get their `pending` status within seconds. The
workflow's start condition is *Pull Request Changes*, so no event means no
build.

**Not this: a PR whose base is not `main`.** (Stacked PRs are no longer
made, as of 2026-09-23, for exactly this reason.) The start condition's target is
`main`, so a stacked PR (base = another feature branch) gets no Xcode Cloud
status *by design*, and looks identical. #53 and #54 on 2026-09-23 were
stacked on `chore/cut-1.12` and stayed silent for over half an hour; each got
`pending` about 20 s after #52 merged and GitHub retargeted them to `main`.
Check the PR's base before re-firing anything.

Tell it apart from the pin failure by the parent status: the pin failure
*posts* a parent status and fails it; this one never posts. Tell it apart from
a slow queue by comparing with a neighboring PR: a queued run still shows
`pending — queued` immediately.

Fix: re-fire the event. Closing and reopening the PR is enough and adds no
commit — all three times the parent status appeared as `pending — queued`
within seconds of the reopen (8 s on #55). From a terminal:

    gh pr close <N> && gh pr reopen <N>

An empty commit (`git commit --allow-empty`) also works but leaves noise that
the squash merge has to absorb. Starting the build by hand in App Store
Connect works too, but only if someone notices; the point of writing this down
is that the wait itself is the symptom.

Cause not established, and not diagnosable from our side:

- **Opening the PR right after the push is not the cause on its own.** All
  three cases were PRs opened with `gh pr create` within about a minute of
  the branch push — #55 one second after it. But #52, opened by the same
  kind of command block within seconds of its push, got `pending` 15 s later.
  Fast opening happens on PRs that work fine too, so on today's evidence it
  may not matter at all.
- **There is no webhook to inspect.** The repository has no webhooks
  (`gh api repos/FreeScoopDev/Wockett/hooks` returns an empty list). Xcode
  Cloud is connected as a GitHub App — statuses are posted by
  `xcode-cloud[bot]` — and an App's delivery log is visible only to the App's
  owner, which is Apple. An earlier version of this section said to check
  Settings → Webhooks; there is nothing there.

So the defense is detection, not prevention: after opening a PR that targets
`main`, confirm a `Wockett | CI Tests` status appears within a couple of
minutes, and re-fire if it doesn't:

    gh api repos/FreeScoopDev/Wockett/commits/$(gh pr view <N> --json headRefOid -q .headRefOid)/status \
      -q '.statuses[] | "\(.context) \(.state)"'

### Two settings that were deliberately changed on 2026-09-08

1. **Xcode and macOS were pinned**, on both workflows. **Reversed for
   `Release Flow` on 2026-12-15**: it tracks `Latest Release` again, by Joe's
   choice, so the archive moves to each new Xcode with no manual step and no
   retired-pin failure. The cost is the one described next: the release
   toolchain can change with no commit here, and it can run ahead of the
   GitHub Actions jobs, which select Xcode 27.2 by name in `tests.yml`. When
   Apple releases a newer Xcode, move the `tests.yml` selection (and its
   runner image) to it so tests and the archive use the same compiler. The
   rest of this item is the 2026-09-08 reasoning and what happened under
   the pin; it still describes `CI Tests`, which is disabled and still
   pinned. They previously tracked
   `Latest Release`, which meant a new Xcode could change the CI toolchain with
   no commit in this repo — a build starts failing, or behavior shifts, and
   nothing in `git log` explains it. Pinned, a toolchain upgrade becomes a
   dated, revertible decision.

   The cost is that upgrades are now manual, and Apple retires older Xcode
   versions from Xcode Cloud periodically. Expect to move the pin forward a
   couple of times a year; worth folding into the weekly QA pass so it is not
   something to remember.

   **This happened on 2026-09-15.** PR #28's `CI Tests` run went queued →
   failed in 14 seconds, before the `Test - iOS` action check-run was ever
   created on GitHub — no source was compiled. Cause: the pinned macOS
   **26.6.2 (25G83)** was no longer offered by Xcode Cloud; 26.5.1 was the
   newest available. Both workflows were re-pinned to **macOS 26.5.1** (Xcode
   26.6 unchanged) and the build was re-run green.

   How to recognize it next time: the parent `Wockett | CI Tests` status
   fails within seconds of the PR event and the child `… | Test - iOS`
   check-run never appears. A real test or build failure creates the child
   check-run and takes minutes. GitHub carries no detail either way — the
   error is a banner on the build's Overview page in App Store Connect, and
   Xcode Cloud's Slack post in `#ci_tests` says only "Build N failed".

2. **`Release Flow` is restricted to `main`.** It previously accepted
   `Any Branches`, so a mis-click on the Start dialog could archive a feature
   branch straight to TestFlight internal testing. There is no longer a branch
   to pick but the one that ships.

### Still unrecorded

- The single test **destination** for `CI Tests` (simulator model / OS) is shown
  only as "1 destination" on the workflow page. Worth writing down here, since
  it determines what device CI actually tests on.

## Running the tests locally before pushing

Use the script. It runs the full scheme (unit + UI — the same suite CI runs)
and takes its pass/fail counts from the **xcresult bundle**, not the log. The
xcodebuild log is not a reliable counter: during parallel testing, session-level
output can be written mid-way through a test-result line and eat its verdict —
it happened on 2026-09-09 with stderr split off and to a line that was not last,
so neither of the obvious explanations holds. The bundle is what Xcode Cloud
reads; the log is for humans. The verdict requires xcodebuild's exit code, its
literal `** TEST SUCCEEDED **`, and the bundle's `result` to all agree:

    scripts/test.sh              # what CI runs
    scripts/test.sh --unit-only  # faster; NOT what CI runs

The raw invocation it wraps, for reference:

```
xcodebuild test -project PoCSquat.xcodeproj -scheme PoCSquat \
  -destination "id=$(bash scripts/ci_pick_simulator.sh)"
```

`scripts/ci_pick_simulator.sh` discovers an available iPhone simulator at
runtime rather than hardcoding a device name, because runner images drift and a
hardcoded `-destination` dies in ~60 s without running a test.

Pipe the output through nothing when you care about the result — `xcodebuild |
tail` returns `tail`'s exit code, not `xcodebuild`'s, and will report success on
a failed run. Check for `** TEST SUCCEEDED **` in the full log.
