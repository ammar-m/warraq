#!/bin/bash
# Builds "أدوات PDF.app" into the project folder:
#   app/*.swift            -> the SwiftUI interface
#   src/*.py               -> the engine the interface runs (compress, merge, split, pages)
# Usage: ./build.sh
set -euo pipefail
cd "$(dirname "$0")"

APP="أدوات PDF.app"
PY=/usr/bin/python3

# pypdf is copied into the app so it runs with no extra installs.
if [ ! -d vendor/pypdf ]; then
  echo "Installing pypdf into vendor/ ..."
  "$PY" -m pip install --quiet --no-compile --target vendor -r requirements.txt
fi

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
BUNDLE="$WORK/$APP"
RES="$BUNDLE/Contents/Resources"
mkdir -p "$BUNDLE/Contents/MacOS" "$RES/lib"

echo "Compiling the interface ..."
swiftc -O -swift-version 5 -target "$(uname -m)-apple-macos14.0" -parse-as-library \
  app/*.swift -o "$BUNDLE/Contents/MacOS/PDFCompress"

cp app/Info.plist "$BUNDLE/Contents/Info.plist"
cp src/*.py "$RES/"
cp -R vendor/pypdf "$RES/lib/pypdf"
cp vendor/typing_extensions.py "$RES/lib/"
find "$RES/lib" -name __pycache__ -prune -exec rm -rf {} +

"$PY" -B tools/make_icon.py "$WORK/AppIcon.iconset"
iconutil -c icns "$WORK/AppIcon.iconset" -o "$RES/AppIcon.icns"

codesign --force --deep -s - "$BUNDLE" 2>/dev/null
codesign -v "$BUNDLE"

rm -rf "./$APP"
mv "$BUNDLE" "./$APP"
echo "Built: $PWD/$APP"
