#!/usr/bin/env bash
# Captures marketing / App Store screenshots of the real app in demo mode (no account or network needed).
#   scripts/capture-screenshots.sh [output-dir]
# Runs RookUITests/MarketingScreenshots with a clean 9:41 status bar and writes numbered PNGs.
# App Store Connect (2026) requires the "iPhone with Dynamic Island (medium display)" set:
#   SIMULATOR="iPhone 16 Pro" scripts/capture-screenshots.sh out-6.3   # 1206x2622 (required)
# The default iPhone 16 Pro Max gives the optional large-display set (1320x2868), also used by the website.
# Use a simulator with no other apps installed: the home-screen shot shows every icon on the first page.
set -euo pipefail
cd "$(dirname "$0")/.."

OUT="${1:-build/screenshots}"
mkdir -p "$OUT"
OUT="$(cd "$OUT" && pwd)"
DEVICE_NAME="${SIMULATOR:-iPhone 16 Pro Max}"
UDID="$(xcrun simctl list devices available | grep -F "$DEVICE_NAME (" | head -1 | sed -E 's/.*\(([0-9A-F-]{36})\).*/\1/')"
[ -n "$UDID" ] || { echo "No simulator named '$DEVICE_NAME'"; exit 1; }

xcrun simctl boot "$UDID" 2>/dev/null || true
xcrun simctl bootstatus "$UDID" -b >/dev/null
xcrun simctl status_bar "$UDID" override --time "9:41" --dataNetwork wifi --wifiMode active --wifiBars 3 \
  --cellularMode active --cellularBars 4 --operatorName "" --batteryState charged --batteryLevel 100
xcrun simctl ui "$UDID" appearance dark

make generate >/dev/null
TEST_RUNNER_ROOK_SCREENSHOT_DIR="$OUT" xcodebuild test -project Rook.xcodeproj -scheme Rook \
  -destination "id=$UDID" -only-testing:RookUITests/MarketingScreenshots \
  -skipPackagePluginValidation -skipMacroValidation -quiet || echo "warning: test reported failures; check $OUT"

# A clean home screen for the site: remove the UI-test runner's icon, relaunch Rook once (which ends the
# test's Live Activity and refreshes the widget), then return to the home screen.
xcrun simctl uninstall "$UDID" com.rookfitness.app.uitests.xctrunner 2>/dev/null || true
xcrun simctl launch "$UDID" com.rookfitness.app -RookDemoMode >/dev/null
sleep 8
xcrun simctl terminate "$UDID" com.rookfitness.app
sleep 3
xcrun simctl io "$UDID" screenshot --type=png "$OUT/home-clean.png" >/dev/null

xcrun simctl status_bar "$UDID" clear
ls -1 "$OUT"
