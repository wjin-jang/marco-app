#!/usr/bin/env bash
# Builds Marco for the iOS Simulator, runs the page self-test on a simulated iPhone Pro Max, and
# fails unless it passes. The result line is saved to selftest-result.txt.
# Usage: scripts/selftest-sim.sh
set -euo pipefail
cd "$(dirname "$0")/.."

DERIVED="${DERIVED_DATA:-.build/DerivedData}"
BUNDLE_ID="com.wjinjang.Marco"

TYPE=$(xcrun simctl list devicetypes -j | python3 -c '
import json, re, sys
names = {t["name"]: t["identifier"] for t in json.load(sys.stdin)["devicetypes"] if t["name"].startswith("iPhone")}
def generation(name):
    match = re.search(r"\d+", name)
    return int(match.group()) if match else 0
pro_max = [n for n in names if n.endswith("Pro Max")]
print(names[max(pro_max or names, key=generation)])')
# Plain iOS runtimes only (some images also carry device-specific ones such as iOS-27-2-iPhone19-4).
RUNTIME=$(xcrun simctl list runtimes -j | python3 -c '
import json, re, sys
runtimes = [r["identifier"] for r in json.load(sys.stdin)["runtimes"]
            if r["platform"] == "iOS" and r["isAvailable"] and re.search(r"iOS-[0-9]+-[0-9]+$", r["identifier"])]
print(runtimes[-1])')
echo "› Simulator: $TYPE on $RUNTIME"
UDID=$(xcrun simctl create "Marco self-test" "$TYPE" "$RUNTIME")
cleanup() {
  xcrun simctl shutdown "$UDID" >/dev/null 2>&1 || true
  xcrun simctl delete "$UDID" >/dev/null 2>&1 || true
}
trap cleanup EXIT

echo "› Build Marco (Debug, simulator)"
xcodebuild -project Marco.xcodeproj -scheme Marco -configuration Debug -destination "id=$UDID" \
  -derivedDataPath "$DERIVED" build CODE_SIGNING_ALLOWED=NO -quiet

echo "› Boot and install"
xcrun simctl boot "$UDID"
xcrun simctl bootstatus "$UDID" -b >/dev/null
xcrun simctl install "$UDID" "$DERIVED/Build/Products/Debug-iphonesimulator/Marco.app"

echo "› Run the page self-test"
LOG=$(mktemp)
set +e
# macOS has no `timeout`; perl's alarm stops a hung run after 5 minutes.
perl -e 'alarm shift; exec @ARGV' 300 \
  xcrun simctl launch --console-pty "$UDID" "$BUNDLE_ID" -MarcoSelfTest YES -MarcoSelfTestExit YES | tee "$LOG"
set -e

LINE=$(tr -d '\r' <"$LOG" | grep -m1 '^MARCO-SELFTEST' || true)
if [[ -z "$LINE" ]]; then
  echo "The self-test printed no result." >&2
  exit 1
fi
echo "$LINE" >selftest-result.txt
[[ "$LINE" == "MARCO-SELFTEST PASS"* ]]
