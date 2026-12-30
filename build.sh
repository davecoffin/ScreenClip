#!/bin/bash
# Builds, signs and installs ScreenClip.app to /Applications.
set -euo pipefail
cd "$(dirname "$0")"
APP=build/ScreenClip.app
rm -rf build && mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
swiftc -O -swift-version 5 -target arm64-apple-macosx15.0 *.swift -o "$APP/Contents/MacOS/ScreenClip"
cp Info.plist "$APP/Contents/"
cp icon/AppIcon.icns "$APP/Contents/Resources/"
# A stable signature keeps the Screen Recording permission across rebuilds.
codesign --force --options runtime --sign "Developer ID Application" "$APP"
[ "${1:-}" = "--no-install" ] && exit 0
pkill -x ScreenClip || true
rm -rf /Applications/ScreenClip.app
cp -R "$APP" /Applications/
open /Applications/ScreenClip.app
