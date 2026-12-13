set -euo pipefail
version="1.$GITHUB_RUN_NUMBER.$((GITHUB_RUN_ATTEMPT-1))"
base=(-project Loom.xcodeproj -scheme Loom -derivedDataPath Build "MARKETING_VERSION=$version" "CURRENT_PROJECT_VERSION=$GITHUB_RUN_NUMBER")
case "$1" in
setup)
xcodebuild -version
xcrun --sdk iphoneos --show-sdk-version
if ! command -v xcodegen >/dev/null; then
  HOMEBREW_NO_AUTO_UPDATE=1 brew install xcodegen
fi
mkdir -p App/Assets.xcassets/AppIcon.appiconset Generated Screens
echo '{"info":{"author":"xcode","version":1}}' > App/Assets.xcassets/Contents.json
echo '{"images":[{"filename":"Icon.png","idiom":"universal","platform":"ios","size":"1024x1024"}],"info":{"author":"xcode","version":1}}' > App/Assets.xcassets/AppIcon.appiconset/Contents.json
clang++ -IApp -std=c++17 -O3 App/Light.cpp ci/icon.cpp -o "$RUNNER_TEMP/icon"
"$RUNNER_TEMP/icon" | swift ci/icon.swift
xcodegen generate
device=$(xcrun simctl list devices available -j | python3 -c '
import json,sys
devices=json.load(sys.stdin)["devices"]
for runtime in sorted((k for k in devices if ".iOS-" in k),key=lambda k:tuple(map(int,k.split("iOS-")[1].split("-"))),reverse=True):
 phones=[p for p in devices[runtime] if p["name"].startswith("iPhone")]
 if phones:
  print(next((p for p in phones if p["name"].endswith(" Pro")),phones[0])["udid"])
  break')
test -n "$device"
echo "device=$device" >> "$GITHUB_ENV"
xcrun simctl boot "$device" || true
;;
compile)
xcodebuild "${base[@]}" -destination "platform=iOS Simulator,id=$device" -quiet build-for-testing
;;
test)
xcrun simctl terminate "$device" art.lumaloom.studio || true
xcodebuild "${base[@]}" -destination "platform=iOS Simulator,id=$device" -parallel-testing-enabled NO test-without-building
;;
screens)
app=Build/Build/Products/Debug-iphonesimulator/Loom.app
xcrun simctl install "$device" "$app"
xcrun simctl ui "$device" appearance light
xcrun simctl status_bar "$device" override --time "9:41" --batteryState charged --batteryLevel 100 || true
mkdir -p Review
failed=0
for screen in first welcome dawn book ledger nutrition report models capture newBill advisor account aiPicker aiEditor aiCloud aiStyle search calStats foodVoice foodLib foodGoal todo habit countdown clock findLedger island landscape tools chat photo price sky course postcard memory today plans timer fit review edit settings log studio palette motion immersive library export backup magic save help; do
  args=()
  case "$screen" in
    book) args=(-demo -book -tab 0);;
    ledger) args=(-demo -book -tab 1);;
    nutrition) args=(-demo -book -tab 4);;
    report) args=(-demo -book -tab 2);;
    search) args=(-demo -book -tab 1 -search);;
    calStats) args=(-demo -book -tab 4 -calStats);;
    foodVoice|foodLib|foodGoal) args=(-demo -book -tab 4 "-$screen");;
    aiPicker|aiEditor|aiStyle) args=(-demo -book -tab 3 -aiCenter "-$screen");;
    aiCloud) args=(-demo -book -tab 3 -aiCenter -aiScroll);;
    advisor) args=(-demo -aiChat);;
    capture) args=(-demo -capture);;
    newBill) args=(-demo -showAdd);;
    models|dawn|account|todo|habit|clock|countdown) args=(-demo);;
  esac
  ready=0
  for launch in 1 2; do
    run=$(xcrun simctl launch --terminate-running-process "$device" art.lumaloom.studio -AppleLanguages '(zh-Hans)' -AppleLocale zh_CN -preview "$screen" ${args[@]+"${args[@]}"})
    echo "$screen $run"
    pid=${run##* }
    if [[ "$screen" == first ]]; then sleep 12; else sleep 6; fi
    for attempt in 1 2 3 4 5 6 7 8; do
      xcrun simctl io "$device" screenshot "Screens/$screen.png"
      if ! ps -p "$pid" >/dev/null 2>&1; then echo "$screen exited"; break; fi
      if [[ $(stat -f%z "Screens/$screen.png") -gt 110000 ]]; then ready=1; break; fi
      sleep 4
    done
    if [[ "$ready" == 1 ]]; then break; fi
  done
  if [[ "$ready" == 0 ]]; then
    echo "::error::页面未能显示 $screen"
    failed=1
  fi
  sips --resampleWidth 720 -s format jpeg -s formatOptions 92 "Screens/$screen.png" --out "Review/$screen.jpg" >/dev/null
done
exit "$failed"
;;
package)
xcodebuild "${base[@]}" -configuration Release -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO -quiet build
mkdir Payload
cp -R Build/Build/Products/Release-iphoneos/Loom.app Payload/
test "$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Payload/Loom.app/Info.plist)" = "$version"
test ! -d Payload/Loom.app/_CodeSignature
test -s Payload/Loom.app/mlx-swift_Cmlx.bundle/default.metallib
test "$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' Payload/Loom.app/Info.plist)" = "art.lumaloom.studio"
ditto -c -k --keepParent Payload "Loom-$version.ipa"
unzip -tq "Loom-$version.ipa"
;;
esac
