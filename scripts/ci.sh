#!/bin/bash
# Builds and tests Kira the same way CI does. Run it before opening a pull request:
#
#   scripts/ci.sh            # build + unit tests (Debug), then a Release build
#   scripts/ci.sh test       # build + unit tests only
#   scripts/ci.sh release    # Release build only
#
# Warnings fail the build. Set SIMULATOR_ID to choose a simulator; by default the
# newest available iPhone simulator is used.
set -euo pipefail
cd "$(dirname "$0")/.."

STEP="${1:-all}"
BUILD_DIR="${BUILD_DIR:-build}"
STRICT=(SWIFT_TREAT_WARNINGS_AS_ERRORS=YES GCC_TREAT_WARNINGS_AS_ERRORS=YES)

pick_simulator() {
  xcrun simctl list devices available --json | python3 -c '
import json, re, sys
best = None
for runtime, devices in json.load(sys.stdin)["devices"].items():
    match = re.search(r"iOS-(\d+)-(\d+)", runtime)
    if not match:
        continue
    version = (int(match.group(1)), int(match.group(2)))
    for device in devices:
        if device["name"].startswith("iPhone") and (best is None or version > best[0]):
            best = (version, device["udid"], device["name"])
if best is None:
    sys.exit("No available iPhone simulator found.")
print(best[1])
sys.stderr.write("Simulator: %s (iOS %d.%d)\n" % (best[2], best[0][0], best[0][1]))
'
}

run_tests() {
  local simulator="${SIMULATOR_ID:-$(pick_simulator)}"
  rm -rf "$BUILD_DIR/TestResults.xcresult"
  xcodebuild test \
    -project Kira.xcodeproj -scheme Kira \
    -destination "id=$simulator" \
    -derivedDataPath "$BUILD_DIR/DerivedData" \
    -resultBundlePath "$BUILD_DIR/TestResults.xcresult" \
    -quiet "${STRICT[@]}"
  xcrun xcresulttool get test-results summary --path "$BUILD_DIR/TestResults.xcresult" --compact \
    | python3 -c '
import json, sys
s = json.load(sys.stdin)
print("Tests: %s passed, %s failed, %s skipped (%s)" % (
    s.get("passedTests"), s.get("failedTests"), s.get("skippedTests"), s.get("result")))
sys.exit(0 if s.get("result") == "Passed" and s.get("passedTests", 0) > 0 else 1)
'
}

release_build() {
  xcodebuild build \
    -project Kira.xcodeproj -scheme Kira -configuration Release \
    -destination "generic/platform=iOS Simulator" \
    -derivedDataPath "$BUILD_DIR/DerivedData-Release" \
    -quiet "${STRICT[@]}"
  echo "Release build succeeded."
}

case "$STEP" in
  test) run_tests ;;
  release) release_build ;;
  all) run_tests; release_build ;;
  *) echo "Usage: scripts/ci.sh [test|release|all]" >&2; exit 2 ;;
esac
