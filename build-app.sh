#!/bin/bash
# ./build-app.sh preview   a copy to try, with a pretend server
# ./build-app.sh mine      the real app with the real server, for this Mac only. Needs nimble.config.
# ./build-app.sh free      the copy customers get without an Apple Developer account, as dist/Nimble.dmg. They click Open Anyway once. Updates keep their permissions.
# ./build-app.sh release   the copy customers get, as dist/Nimble.dmg. Needs nimble.config.
set -euo pipefail
cd "$(dirname "$0")"
KIND=${1:-preview}
FLAGS=()
STAGE=
. ./signing.sh
trap 'close_signing; [ -z "$STAGE" ] || rm -rf "$STAGE"' EXIT
if [ "$KIND" = release ] || [ "$KIND" = mine ] || [ "$KIND" = free ]; then
  [ -f nimble.config ] || { echo "Copy nimble.config.example to nimble.config and fill it in first."; exit 1; }
  set -a; . ./nimble.config; set +a
  case "$NIMBLE_SERVER$NIMBLE_PUBLIC_KEY$NIMBLE_SITE$NIMBLE_BUNDLE_ID" in *YOUR-*|*...*) echo "nimble.config still has example values."; exit 1;; esac
  case "$NIMBLE_PUBLIC_KEY" in sb_publishable_*) ;; *) echo "NIMBLE_PUBLIC_KEY must be the publishable key. Never put a secret key in the app."; exit 1;; esac
  NAME=Nimble
  CHATGPT=on
  PATTERN='Developer ID Application'; [ "$KIND" = mine ] && PATTERN='[0-9]+\)'
  IDENTITY=$(security find-identity -v -p codesigning | awk "/$PATTERN/ {print \$2; exit}")
  [ "$KIND" = free ] && open_signing # Sets IDENTITY to a certificate that says only "Nimble".
  [ -n "$IDENTITY" ] || { echo "No signing certificate for this on this Mac."; exit 1; }
elif [ "$KIND" = preview ]; then
  NAME=${NIMBLE_TEST_NAME:-Nimble Preview}; FLAGS=(-Xswiftc -DNIMBLE_PREVIEW); CHATGPT=on
  NIMBLE_SERVER=https://preview.nimble.invalid; NIMBLE_PUBLIC_KEY=preview; NIMBLE_SITE=https://nimble.invalid
  NIMBLE_BUNDLE_ID=${NIMBLE_TEST_ID:-local.nimble.preview}; NIMBLE_VERSION=${NIMBLE_TEST_VERSION:-1.0}; NIMBLE_CHATGPT_CLIENT=
  IDENTITY=$(security find-identity -v -p codesigning | awk '/[0-9]+\)/ {print $2; exit}')
else echo "Use mine, free, release or preview."; exit 1; fi

swift build -c release --scratch-path ".build/$KIND" ${FLAGS[@]+"${FLAGS[@]}"}
swift build --scratch-path .build/tools -Xswiftc -DNIMBLE_TOOLS
APP="dist/$NAME.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" art/Nimble.iconset
.build/tools/debug/Nimble --art "$PWD/art"
mv art/icon_*.png art/Nimble.iconset/
iconutil -c icns art/Nimble.iconset -o "$APP/Contents/Resources/Nimble.icns"
cp ".build/$KIND/release/Nimble" "$APP/Contents/MacOS/Nimble"
[ -z "$(ls Resources 2>/dev/null)" ] || cp Resources/* "$APP/Contents/Resources/"
# The program that runs Nimble's AI: llama.cpp b13876, from its page on GitHub. The AI itself is downloaded later, so the app stays small.
[ -x runner/llama-server ] || { echo "Put llama.cpp in runner/ first. See README.md."; exit 1; }
AI="$APP/Contents/Helpers/ai"; mkdir -p "$AI"
cp runner/llama-server runner/*.dylib "$AI/"
cp runner/LICENSE "$APP/Contents/Resources/llama.cpp-LICENSE.txt"
P="$APP/Contents/Info.plist"
put() { plutil -replace "$1" -string "$2" "$P"; }
plutil -create xml1 "$P"
put CFBundleIdentifier "$NIMBLE_BUNDLE_ID"; put CFBundleName "$NAME"; put CFBundleExecutable Nimble; put CFBundleIconFile Nimble
put CFBundlePackageType APPL; put CFBundleShortVersionString "$NIMBLE_VERSION"; put CFBundleVersion "$NIMBLE_VERSION"
put LSMinimumSystemVersion 26.0; put NSMicrophoneUsageDescription "Nimble listens for your spoken commands."
put NSAudioCaptureUsageDescription "Nimble listens to what your Mac plays only to ignore it, so music and videos don't set it off. Nothing is saved or sent."
put NSRemindersFullAccessUsageDescription "Nimble adds the reminders you ask for."
put NSSpeechRecognitionUsageDescription "Nimble turns your speech into commands on this Mac."
put NimbleServer "$NIMBLE_SERVER"; put NimblePublicKey "$NIMBLE_PUBLIC_KEY"; put NimbleSite "$NIMBLE_SITE"
put NimbleChatGPTClient "${NIMBLE_CHATGPT_CLIENT:-}"; put NimbleChatGPT "$CHATGPT"
put NimbleDeveloperCode "${NIMBLE_DEVELOPER_CODE:-}"
# Holds Nimble's AI on a server of our own one day. Empty means the address in ModelStore.swift.
put NimbleAIFiles "${NIMBLE_AI_FILES:-}"
LINK=nimble; [ "$KIND" != preview ] || LINK=nimble-test
plutil -replace CFBundleURLTypes -json "[{\"CFBundleURLName\":\"$NIMBLE_BUNDLE_ID\",\"CFBundleURLSchemes\":[\"$LINK\"]}]" "$P"
plutil -replace NSAppTransportSecurity -json '{"NSAllowsLocalNetworking":true}' "$P" # Only for the AI on this Mac.
# The hardened runtime stops other programs from loading code into Nimble and borrowing its permissions.
STAMP=--timestamp=none; [ "$KIND" = release ] && STAMP=--timestamp
for part in "$AI"/*.dylib; do codesign --force --options runtime $STAMP --sign "${IDENTITY:--}" "$part"; done
# Without an Apple team in the certificate, the Mac won't let the AI program load its own files. Only that program gets this, never Nimble itself.
LOOSE=(); [ "$KIND" = release ] || LOOSE=(--entitlements ai-runner.entitlements)
codesign --force --options runtime $STAMP ${LOOSE[@]+"${LOOSE[@]}"} --sign "${IDENTITY:--}" "$AI/llama-server"
codesign --force --options runtime $STAMP --entitlements Nimble.entitlements --sign "${IDENTITY:--}" "$APP"
codesign --verify --strict --deep "$APP"
"$AI/llama-server" --version >/dev/null 2>&1 || { echo "The AI program in this app does not start."; exit 1; }
echo "Built $PWD/$APP"
[ "$KIND" = release ] || [ "$KIND" = free ] || exit 0

STAGE=$(mktemp -d)
cp -R "$APP" "$STAGE/"; ln -s /Applications "$STAGE/Applications"
rm -f dist/Nimble.dmg
hdiutil create -volname Nimble -srcfolder "$STAGE" -format UDZO -quiet dist/Nimble.dmg
if [ "$KIND" = release ]; then
codesign --sign "$IDENTITY" --timestamp dist/Nimble.dmg
# Apple checks the app, so Macs open it without a warning. Run once first: xcrun notarytool store-credentials nimble
xcrun notarytool submit dist/Nimble.dmg --keychain-profile nimble --wait
xcrun stapler staple dist/Nimble.dmg
fi
printf '{"version":"%s"}\n' "$NIMBLE_VERSION" > dist/version.json
echo "Ready: dist/Nimble.dmg and dist/version.json go in site/download/"
