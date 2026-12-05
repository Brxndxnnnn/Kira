#!/bin/sh
# Turns raw Simulator screenshots of the Shortcuts app into the setup guide's images.
#
# Usage: scripts/prepare-setup-screenshots.sh <folder of raw screenshots>
#
# Capture the raw screenshots on an iPhone Simulator (portrait, light appearance) with a clean
# status bar, walking through the automation set-up exactly as the guide describes:
#
#   xcrun simctl status_bar booted override --time 9:41 --batteryState charged --batteryLevel 100 \
#       --wifiBars 3 --cellularMode active --cellularBars 4
#   xcrun simctl io booted screenshot <folder>/<name>.png
#
# The file names below say which screen each one is. The guide crops each image and draws the
# highlight itself (SetupStep.screenshots), so a re-capture on another device size only needs
# those rectangles checked, not new images edited by hand.
set -eu

src=${1:?usage: $0 <folder of raw screenshots>}
dest="$(cd "$(dirname "$0")/.." && pwd)/Kira/Assets.xcassets/Setup"
mkdir -p "$dest"
printf '{ "info" : { "author" : "xcode", "version" : 1 } }\n' > "$dest/Contents.json"

# raw file name : asset name
for pair in \
    00-all-shortcuts-plus:SetupNewShortcut \
    01-new-shortcut:SetupEdit \
    02-editor-automation-chip:SetupAutomation \
    03-wallet-trigger:SetupWallet \
    12-trigger-options:SetupTriggerOptions \
    05-apps-list-kira:SetupFindKira \
    06-kira-actions:SetupKiraAction \
    07-action-added:SetupFieldAmount \
    08-select-variable:SetupSelectVariable \
    09-pick-transaction:SetupTransaction \
    10-transaction-properties:SetupTransactionProperty \
    11-fields-mapped:SetupFieldsMapped \
    13-show-when-run-off:SetupShowWhenRun
do
    raw=${pair%%:*}
    asset=${pair##*:}
    set="$dest/$asset.imageset"
    mkdir -p "$set"
    rm -f "$set"/*.jpg
    # 1080 px wide is enough for a full-width image at 3x; JPEG keeps the app small.
    sips -s format jpeg -s formatOptions 80 --resampleWidth 1080 "$src/$raw.png" --out "$set/$asset.jpg" >/dev/null
    cat > "$set/Contents.json" <<JSON
{
  "images" : [
    { "filename" : "$asset.jpg", "idiom" : "universal" }
  ],
  "info" : { "author" : "xcode", "version" : 1 }
}
JSON
    echo "$asset"
done
