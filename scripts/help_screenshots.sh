#!/bin/bash
# Retakes the help page's screenshots from seeded demo data, with no tapping.
#
#   scripts/help_screenshots.sh                  # every scripted screenshot
#   scripts/help_screenshots.sh pets             # one section: start, pets, challenges, routes
#   scripts/help_screenshots.sh routes-trails-list   # one screenshot (its file name, without .jpg)
#   scripts/help_screenshots.sh --list           # what is scripted, and by which test
#
# Several filters may be given. A filter selects screenshots by file-name
# prefix; the UI test that takes them runs whole, but only the selected files
# are replaced. What it does (docs/help/SCREENSHOTS.md has the manual recipe):
#
#   1. Boots its own simulator, "$HELP_SIM" (default "Wockett Help iPhone 17",
#      an iPhone 17 on the newest iOS, created the first time), so it never
#      drives a simulator another run is using. Dark appearance, the 9:41
#      status bar, location and Motion granted, location moving along Central Park West.
#   2. Runs WockettUITests/HelpScreenshotTests with WKT_HELP_SHOTS=1. Each test
#      drives to its screens and attaches each capture to the result bundle.
#   3. Exports the captures, shrinks each one (sips -Z 1300, JPEG quality 80)
#      into docs/help/<file>.jpg, updates width/height in Help/HelpGuide.json
#      if they changed, then runs scripts/help_page.py and --check.
#
# Builds into a scratch folder that is deleted at the end (KEEP_BUILD=1 keeps
# it). Exits non-zero if any selected screenshot was not taken.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

HELP_SIM="${HELP_SIM:-Wockett Help iPhone 17}"
DEVICE_TYPE="com.apple.CoreSimulator.SimDeviceType.iPhone-17"
BUNDLE_ID="Scoops.PoCSquat"
TEST_CLASS="WockettUITests/HelpScreenshotTests"

# file (without .jpg)  ->  the test that takes it. Keep in step with
# HelpScreenshotTests.swift and the "Still manual" list in SCREENSHOTS.md.
SHOTS="
start-home-start-an-activity test_help_02_clean_start
start-walk-in-progress test_help_01_walk
start-finish-your-walk test_help_01_walk
start-walk-complete test_help_01_walk
pets-walk-more-panel-crew-on test_help_01_walk
routes-summary-save-as-custom-route test_help_01_walk
routes-route-name-prompt test_help_01_walk
pets-home-crew-add-your-dog test_help_02_clean_start
pets-add-a-pet-form test_help_02_clean_start
pets-home-crew-rings test_help_03_crew
pets-my-pets-list test_help_03_crew
pets-my-pets-toggles test_help_03_crew
pets-pet-detail-last-7-days test_help_03_crew
challenges-community-start-a-challenge test_help_04_challenge_form
challenges-new-challenge-form test_help_04_challenge_form
challenges-goal-options test_help_04_challenge_form
routes-home-my-routes test_help_05_saved_route
routes-saved-route-detail test_help_05_saved_route
routes-guided-walk-on-route test_help_05_saved_route
routes-build-route-map-with-waypoints test_help_06_build_route
routes-save-route-name-sheet test_help_06_build_route
routes-routes-tab-find-routes test_help_07_find_routes
routes-results-panel test_help_07_find_routes
routes-trails-list test_help_08_trails
"

if [[ "${1:-}" == "--list" ]]; then
    echo "$SHOTS" | sed '/^$/d' | awk '{printf "%-42s %s\n", $1, $2}'
    exit 0
fi
if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
    sed -n '2,25p' "$0" | sed 's/^# \{0,1\}//'
    exit 0
fi

# --- Select ---------------------------------------------------------------
selected=()
tests=()
while read -r file test; do
    [[ -z "$file" ]] && continue
    keep=0
    if [[ $# -eq 0 ]]; then keep=1; fi
    for f in "$@"; do
        [[ "$file" == "$f"* ]] && keep=1
    done
    if [[ $keep -eq 1 ]]; then
        selected+=("$file")
        [[ " ${tests[*]-} " == *" $test "* ]] || tests+=("$test")
    fi
done <<< "$SHOTS"
if [[ ${#selected[@]} -eq 0 ]]; then
    echo "No scripted screenshot matches: $*  (see --list; the rest are manual, SCREENSHOTS.md)" >&2
    exit 2
fi
echo "Retaking ${#selected[@]} screenshot(s) with ${#tests[@]} test(s): ${tests[*]}"

if pgrep -x xcodebuild >/dev/null; then
    echo "Another xcodebuild is running; wait for it to finish (one build at a time)." >&2
    exit 3
fi

# --- Simulator ------------------------------------------------------------
udid="$(xcrun simctl list devices available -j | python3 -c '
import json, sys
name = sys.argv[1]
for runtime, devices in json.load(sys.stdin)["devices"].items():
    for d in devices:
        if d["name"] == name:
            print(d["udid"]); raise SystemExit
' "$HELP_SIM")"
if [[ -z "$udid" ]]; then
    runtime="$(xcrun simctl list runtimes -j | python3 -c '
import json, sys
ios = [r for r in json.load(sys.stdin)["runtimes"] if r["platform"] == "iOS" and r["isAvailable"]]
print(sorted(ios, key=lambda r: [int(x) for x in r["version"].split(".")])[-1]["identifier"])')"
    udid="$(xcrun simctl create "$HELP_SIM" "$DEVICE_TYPE" "$runtime")"
    echo "Created simulator \"$HELP_SIM\" ($udid)"
fi
xcrun simctl boot "$udid" 2>/dev/null || true
xcrun simctl bootstatus "$udid" -b >/dev/null
xcrun simctl ui "$udid" appearance dark
xcrun simctl status_bar "$udid" override --time 9:41 --dataNetwork wifi --wifiMode active --wifiBars 3 \
    --cellularMode active --cellularBars 4 --batteryState charged --batteryLevel 100

# --- Run ------------------------------------------------------------------
SCRATCH="$(mktemp -d "${TMPDIR:-/tmp}/wockett-help-shots.XXXXXX")"
cleanup() {
    xcrun simctl location "$udid" clear 2>/dev/null || true
    xcrun simctl status_bar "$udid" clear 2>/dev/null || true
    xcrun simctl shutdown "$udid" 2>/dev/null || true
    if [[ "${KEEP_BUILD:-0}" == "1" ]]; then echo "Kept $SCRATCH"; else rm -rf "$SCRATCH"; fi
}
trap cleanup EXIT

only=()
for t in "${tests[@]}"; do only+=("-only-testing:$TEST_CLASS/$t"); done

started=$SECONDS
common=(-project PoCSquat.xcodeproj -scheme PoCSquat -destination "id=$udid"
        -derivedDataPath "$SCRATCH/DerivedData")
if ! xcodebuild build-for-testing "${common[@]}" > "$SCRATCH/build.log" 2>&1; then
    grep -E "error:" "$SCRATCH/build.log" | head -20 >&2 || true
    echo "Build failed; log: $SCRATCH/build.log (kept)" >&2
    KEEP_BUILD=1
    exit 1
fi
echo "Built in $(( (SECONDS - started) / 60 )) min"

# Installed and granted before the tests run, so no location or Motion &
# Fitness prompt lands in a capture (a grant before the app's first install does nothing).
xcrun simctl install "$udid" "$SCRATCH/DerivedData/Build/Products/Debug-iphonesimulator/PoCSquat.app"
xcrun simctl privacy "$udid" grant location "$BUNDLE_ID"
xcrun simctl privacy "$udid" grant motion "$BUNDLE_ID"
# Walking pace up and down Central Park West, near the seeded Central Park
# Loop, so a walk records distance and a line the summary can save.
cpw="40.7685,-73.9817 40.7745,-73.9776 40.7810,-73.9730 40.7745,-73.9776"
xcrun simctl location "$udid" start --speed=3 $cpw $cpw $cpw $cpw $cpw $cpw $cpw $cpw

set +e
TEST_RUNNER_WKT_HELP_SHOTS=1 xcodebuild test-without-building "${common[@]}" \
    -resultBundlePath "$SCRATCH/shots.xcresult" \
    -parallel-testing-enabled NO \
    "${only[@]}" > "$SCRATCH/xcodebuild.log" 2>&1
status=$?
set -e
echo "xcodebuild finished in $(( (SECONDS - started) / 60 )) min (exit $status)"
if [[ ! -d "$SCRATCH/shots.xcresult" ]]; then
    tail -40 "$SCRATCH/xcodebuild.log" >&2
    exit 1
fi
if [[ $status -ne 0 ]]; then
    grep -E "error:|failed|Failing tests" "$SCRATCH/xcodebuild.log" | grep -v "^ld:" | head -20 >&2 || true
fi

# --- Place ----------------------------------------------------------------
xcrun xcresulttool export attachments --path "$SCRATCH/shots.xcresult" --output-path "$SCRATCH/attachments" >/dev/null
missing=0
for file in "${selected[@]}"; do
    png="$(python3 - "$SCRATCH/attachments" "$file" <<'PY'
import json, os, sys
folder, name = sys.argv[1], "help-" + sys.argv[2]
for test in json.load(open(os.path.join(folder, "manifest.json"))):
    for a in test.get("attachments", []):
        label = a.get("suggestedHumanReadableName", "")
        if label == name or label.startswith(name + "_") or label.startswith(name + "."):
            print(os.path.join(folder, a["exportedFileName"]))
            raise SystemExit
PY
)"
    if [[ -z "$png" ]]; then
        echo "NOT TAKEN: $file (its test failed before this screen; see the log above)" >&2
        missing=$((missing + 1))
        continue
    fi
    sips -Z 1300 -s format jpeg -s formatOptions 80 "$png" --out "docs/help/$file.jpg" >/dev/null
    w="$(sips -g pixelWidth "docs/help/$file.jpg" | awk '/pixelWidth/ {print $2}')"
    h="$(sips -g pixelHeight "docs/help/$file.jpg" | awk '/pixelHeight/ {print $2}')"
    # Rewrite only this shot's sizes, leaving the rest of the file's layout alone.
    python3 - "$file.jpg" "$w" "$h" <<'PY'
import re, sys
name, w, h = sys.argv[1], sys.argv[2], sys.argv[3]
path = "Help/HelpGuide.json"
text = open(path, encoding="utf-8").read()
pattern = re.compile(r'(\{"file": "' + re.escape(name) + r'"[^}]*?"width": )\d+(, "height": )\d+')
new, count = pattern.subn(lambda m: m.group(1) + w + m.group(2) + h, text)
if count != 1:
    sys.exit(f"{name}: expected one shots entry in {path}, found {count}")
if new != text:
    open(path, "w", encoding="utf-8").write(new)
    print(f"  {name}: size now {w}x{h} in {path}")
PY
    echo "Placed docs/help/$file.jpg (${w}x${h})"
done

python3 scripts/help_page.py
python3 scripts/help_page.py --check
echo "Done in $(( (SECONDS - started) / 60 )) min: $(( ${#selected[@]} - missing )) of ${#selected[@]} retaken."
[[ $missing -eq 0 && $status -eq 0 ]]
