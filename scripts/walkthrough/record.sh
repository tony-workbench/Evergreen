#!/bin/sh
# Films the takes in app/EvergreenUITests/WalkthroughTakes.swift on a paired, unlocked iPhone and unpacks them:
# one <take>.mp4 and one <take>.json (what happened when) for each. The app is a copy under a bundle id of its own, on
# seeded, throwaway data, so an Evergreen already on the phone is not touched.
#
#   TEAM=<Apple team id> BUNDLE=<your.own.bundle.id> scripts/walkthrough/record.sh <iPhone UDID> <work folder> [take ...]
#
# Takes: testMeeting testRain testIndoors testAsk testHome testMemory (all of them by default). Look at every take before using it:
# one with a notification in it is thrown away.
set -eu
phone=${1:?the UDID of the iPhone}
work=${2:?a folder for the build and the takes}
shift 2
: "${TEAM:?your Apple team id}" "${BUNDLE:?a bundle id of your own}"
[ $# -gt 0 ] || set -- testMeeting testRain testIndoors testAsk testHome testMemory
cd "$(dirname "$0")/../.."
mkdir -p "$work"
work=$(cd "$work" && pwd)

rsync -a --delete app contract "$work/source/"
sed -i '' "s/com\.evergreentraining\.app/$BUNDLE/g" "$work/source/app/Evergreen.xcodeproj/project.pbxproj"
xcodebuild build-for-testing -quiet -project "$work/source/app/Evergreen.xcodeproj" -scheme Evergreen \
  -destination 'generic/platform=iOS' -derivedDataPath "$work/build" DEVELOPMENT_TEAM="$TEAM" -allowProvisioningUpdates

# Every test's screen is kept as a film, passed or not.
plan=$(ls "$work"/build/Build/Products/*.xctestrun)
plutil -replace EvergreenUITests.PreferredScreenCaptureFormat -string screenRecording "$plan"
plutil -replace EvergreenUITests.SystemAttachmentLifetime -string keepAlways "$plan"

for take in "$@"; do
  result="$work/$take.xcresult"
  rm -rf "$result" "$work/$take.files"
  TEST_RUNNER_WALKTHROUGH=1 xcodebuild test-without-building -quiet -xctestrun "$plan" -destination "id=$phone" \
    -only-testing:"EvergreenUITests/WalkthroughTakes/$take" -resultBundlePath "$result"
  xcrun xcresulttool export attachments --path "$result" --output-path "$work/$take.files"
  xcrun xcresulttool get test-results activities --path "$result" --test-id "WalkthroughTakes/$take()" >"$work/$take.json"
  film=$(find "$work/$take.files" -name '*.mp4' -print | head -1)
  [ -n "$film" ] || { echo "$take left no film"; exit 1; }
  mv "$film" "$work/$take.mp4"
  echo "$take: $work/$take.mp4"
done
