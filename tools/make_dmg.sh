#!/bin/bash
# Packs Warraq.app into a disk image that people can download: they open it and
# drag the app onto the Applications shortcut inside.
#
# Build the self-contained app first:  ./build.sh --standalone
# Usage: tools/make_dmg.sh
set -euo pipefail
cd "$(dirname "$0")/.."

APP="Warraq.app"
if [ ! -x "$APP/Contents/Resources/python/bin/python3" ]; then
  echo "$APP is missing or was built without its own Python." >&2
  echo "Run  ./build.sh --standalone  first: a disk image of the small build would not work on other Macs." >&2
  exit 1
fi

VERSION="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$APP/Contents/Info.plist")"
DMG="Warraq-${VERSION}-$(uname -m).dmg"

STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"

rm -f "$DMG"
hdiutil create -quiet -volname "Warraq" -srcfolder "$STAGE" -format ULMO "$DMG"
echo "Made: $PWD/$DMG ($(du -h "$DMG" | cut -f1))"
