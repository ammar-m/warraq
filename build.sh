#!/bin/bash
# Builds Warraq.app (ورّاق) into the project folder:
#   ./build.sh               small app that uses this Mac's own Python (needs Pillow)
#   ./build.sh --standalone  self-contained app with its own Python, for any Apple Silicon Mac
#
#   app/*.swift            -> the SwiftUI interface
#   src/*.py               -> the engine the interface runs
set -euo pipefail
cd "$(dirname "$0")"

APP="Warraq.app"
STANDALONE=0
if [ "${1:-}" = "--standalone" ]; then
  STANDALONE=1
elif [ -n "${1:-}" ]; then
  echo "Usage: ./build.sh [--standalone]" >&2
  exit 1
fi

if [ "$STANDALONE" = 1 ]; then
  # The app carries its own Python: it runs on a Mac that has none (about 30 MB bigger).
  ./tools/bundle_python.sh
  PY="$PWD/vendor/python-build/bin/python3"
else
  # The app uses the system Python, which must have Pillow (small build, this Mac only).
  PY=/usr/bin/python3
  if ! "$PY" -c "import PIL" 2>/dev/null; then
    echo "Pillow is missing. Install it with:  $PY -m pip install --user pillow" >&2
    echo "Or build a self-contained app instead:  ./build.sh --standalone" >&2
    exit 1
  fi
  if [ ! -d vendor/pypdf ]; then
    echo "Installing pypdf into vendor/ ..."
    "$PY" -m pip install --quiet --no-compile --target vendor -r requirements.txt
  fi
fi

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
BUNDLE="$WORK/$APP"
RES="$BUNDLE/Contents/Resources"
mkdir -p "$BUNDLE/Contents/MacOS" "$RES"

echo "Compiling the interface ..."
swiftc -O -swift-version 5 -target "$(uname -m)-apple-macos14.0" -parse-as-library \
  app/*.swift -o "$BUNDLE/Contents/MacOS/Warraq"

cp app/Info.plist "$BUNDLE/Contents/Info.plist"
cp src/*.py "$RES/"

"$PY" -B tools/make_icon.py "$WORK/AppIcon.iconset"
iconutil -c icns "$WORK/AppIcon.iconset" -o "$RES/AppIcon.icns"

if [ "$STANDALONE" = 1 ]; then
  echo "Packing the private Python ..."
  cp -R vendor/python-build "$RES/python"
  "$PY" -B tools/prune_python.py "$RES/python"
  # Every binary inside the bundle must carry a signature or macOS refuses to load it.
  find "$RES/python" -type f \( -name "*.so" -o -name "*.dylib" -o -name "python3.12" \) -print0 |
    xargs -0 -n 20 codesign --force -s - 2>/dev/null
else
  mkdir "$RES/lib"
  cp -R vendor/pypdf "$RES/lib/pypdf"
  if [ -f vendor/typing_extensions.py ]; then  # only installed for older Pythons
    cp vendor/typing_extensions.py "$RES/lib/"
  fi
  find "$RES/lib" -name __pycache__ -prune -exec rm -rf {} +
fi

codesign --force --deep -s - "$BUNDLE" 2>/dev/null
codesign -v "$BUNDLE"

rm -rf "./$APP"
mv "$BUNDLE" "./$APP"
echo "Built: $PWD/$APP"
