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
for screen in first today plans timer review edit settings log studio palette motion immersive library export backup magic save help; do
  xcrun simctl launch --terminate-running-process "$device" art.lumaloom.studio -AppleLanguages '(zh-Hans)' -AppleLocale zh_CN -preview "$screen"
  if [[ "$screen" == first ]]; then sleep 10; else sleep 5; fi
  for attempt in 1 2 3 4; do
    xcrun simctl io "$device" screenshot "Screens/$screen.png"
    if [[ $(stat -f%z "Screens/$screen.png") -gt 90000 ]]; then break; fi
    sleep 4
  done
  test "$(stat -f%z "Screens/$screen.png")" -gt 90000
done
;;
package)
xcodebuild "${base[@]}" -configuration Release -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO -quiet build
mkdir Payload
cp -R Build/Build/Products/Release-iphoneos/Loom.app Payload/
test "$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Payload/Loom.app/Info.plist)" = "$version"
test ! -d Payload/Loom.app/_CodeSignature
ditto -c -k --keepParent Payload "Loom-$version.ipa"
unzip -tq "Loom-$version.ipa"
;;
esac
