#!/bin/bash
set -euo pipefail
bash Core/build.sh
brew install xcodegen
xcodegen generate
xcodebuild -project Drift.xcodeproj -scheme Drift -configuration Release -destination 'generic/platform=iOS' -derivedDataPath Build CODE_SIGNING_ALLOWED=NO build
mkdir -p Payload
cp -R Build/Build/Products/Release-iphoneos/Drift.app Payload/
for bundle in Payload/Drift.app Payload/Drift.app/PlugIns/Tunnel.appex; do
  test "$(plutil -extract MinimumOSVersion raw "$bundle/Info.plist")" = "18.0"
  test -f "$bundle/$(plutil -extract CFBundleExecutable raw "$bundle/Info.plist")"
done
ditto -c -k --keepParent Payload Drift-unsigned.ipa
shasum -a 256 Drift-unsigned.ipa
