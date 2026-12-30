#!/bin/bash
# Checks the app's accessibility. Run it from the project's folder.
#
#   scripts/check-accessibility.sh quick    SwiftLint and the colour contrast tests. Runs before each push.
#   scripts/check-accessibility.sh iphone   Apple's audit of every main screen, on an iPhone simulator.
#   scripts/check-accessibility.sh ipad     The same on an iPad simulator.
#
# GitHub runs all three on every pull request.
set -euo pipefail
cd "$(dirname "$0")/.."

# The newest simulator of that kind, as each Mac has different ones.
simulator() {
    xcrun simctl list devices available --json | /usr/bin/python3 -c '
import json, re, sys
found = []
for system, devices in json.load(sys.stdin)["devices"].items():
    version = re.search(r"\.iOS-(\d+)-(\d+)", system)
    if version:
        found += [(tuple(map(int, version.groups())), d["udid"]) for d in devices if d["name"].startswith(sys.argv[1])]
if not found: sys.exit(f"No {sys.argv[1]} simulator is installed. Add one in Xcode > Settings > Components.")
newest = max(version for version, _ in found)
print(next(udid for version, udid in found if version == newest))' "$1"
}

run_tests() {
    local device=$1
    shift
    local id
    id=$(simulator "$device")
    # The full log is thousands of lines, so this shows only what went wrong.
    local log=.build/accessibility-$device.log
    mkdir -p .build
    if ! xcodebuild test -project Stadiums.xcodeproj -scheme Stadiums -destination "id=$id" -derivedDataPath .build/dd "$@" > "$log" 2>&1; then
        grep -E "error: |\*\* .* FAILED|xcodebuild: error" "$log" | sort -u >&2 || tail -40 "$log" >&2
        echo "Accessibility checks failed. Full log: $log" >&2
        exit 1
    fi
}

audit=(-only-testing:StadiumsUITests/AccessibilityTests
       -only-testing:StadiumsUITests/DarkModeAccessibilityTests
       -only-testing:StadiumsUITests/LargestTextAccessibilityTests)

case "${1:-quick}" in
    quick)
        if ! command -v swiftlint > /dev/null; then
            echo "SwiftLint isn't installed. Run: brew install swiftlint" >&2
            exit 1
        fi
        swiftlint lint --strict --quiet --no-cache
        run_tests iPhone -only-testing:StadiumsTests/ContrastTests
        ;;
    iphone) run_tests iPhone "${audit[@]}" ;;
    ipad) run_tests iPad "${audit[@]}" ;;
    *) echo "Choose quick, iphone or ipad." >&2; exit 2 ;;
esac
echo "Accessibility checks passed."
