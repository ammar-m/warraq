#!/bin/bash
# Builds "ضغط PDF.app" from src/ into the project folder.
# Usage: ./build.sh
set -euo pipefail
cd "$(dirname "$0")"

APP="ضغط PDF.app"
PY=/usr/bin/python3

# pypdf is vendored into the app so it runs on a Mac with no extra installs.
if [ ! -d vendor/pypdf ]; then
  echo "Installing pypdf into vendor/ ..."
  "$PY" -m pip install --quiet --no-compile --target vendor -r requirements.txt
fi

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

# osacompile reads Arabic text reliably only from UTF-16.
iconv -f UTF-8 -t UTF-16 src/applet.applescript > "$WORK/applet.applescript"
osacompile -o "$WORK/$APP" "$WORK/applet.applescript"

RES="$WORK/$APP/Contents/Resources"
cp src/pdf_compress.py "$RES/"
mkdir "$RES/lib"
cp -R vendor/pypdf "$RES/lib/pypdf"
cp vendor/typing_extensions.py "$RES/lib/"
find "$RES/lib" -name __pycache__ -prune -exec rm -rf {} +

codesign --force --deep -s - "$WORK/$APP" 2>/dev/null
codesign -v "$WORK/$APP"

rm -rf "./$APP"
mv "$WORK/$APP" "./$APP"
echo "Built: $PWD/$APP"
