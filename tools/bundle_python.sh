#!/bin/bash
# Prepares a private Python (with Pillow and pypdf) in vendor/python-build, so the
# app can carry its own interpreter and run on a Mac that has no Python at all.
#
# The interpreter comes from the python-build-standalone project and is checked
# against a pinned SHA-256 before use. Everything is cached in vendor/, so the
# download happens once.
#
# Usage: tools/bundle_python.sh          (called by ./build.sh --standalone)
set -euo pipefail
cd "$(dirname "$0")/.."

PBS_RELEASE="20261215"
PYTHON_VERSION="3.12.16"

case "$(uname -m)" in
  arm64)
    PBS_ARCH="aarch64"
    PBS_SHA256="608715a9847420a9928bdf8d2fb8138b85fdd688880a5f957c25513160597255"
    ;;
  *)
    echo "The standalone build is only set up for Apple Silicon (arm64) for now." >&2
    echo "On an Intel Mac use the plain ./build.sh, which uses the system Python." >&2
    exit 1
    ;;
esac

NAME="cpython-${PYTHON_VERSION}+${PBS_RELEASE}-${PBS_ARCH}-apple-darwin-install_only_stripped.tar.gz"
URL="https://github.com/astral-sh/python-build-standalone/releases/download/${PBS_RELEASE}/${NAME//+/%2B}"
CACHE="vendor/cache"
ARCHIVE="$CACHE/python-${PYTHON_VERSION}-${PBS_ARCH}.tar.gz"
DEST="vendor/python-build"
STAMP="$DEST/.ready-${PYTHON_VERSION}-${PBS_RELEASE}"

if [ -f "$STAMP" ]; then
  exit 0
fi

mkdir -p "$CACHE"
if [ ! -f "$ARCHIVE" ]; then
  echo "Downloading Python ${PYTHON_VERSION} (about 22 MB) ..."
  curl --fail --location --silent --show-error --output "$ARCHIVE.part" "$URL"
  mv "$ARCHIVE.part" "$ARCHIVE"
fi

ACTUAL="$(shasum -a 256 "$ARCHIVE" | cut -d' ' -f1)"
if [ "$ACTUAL" != "$PBS_SHA256" ]; then
  echo "Checksum mismatch for $ARCHIVE" >&2
  echo "  expected $PBS_SHA256" >&2
  echo "  got      $ACTUAL" >&2
  echo "Delete the file and run again; if it still fails, do not use it." >&2
  exit 1
fi

rm -rf "$DEST" "$CACHE/unpack"
mkdir -p "$CACHE/unpack"
tar -xzf "$ARCHIVE" -C "$CACHE/unpack"
mv "$CACHE/unpack/python" "$DEST"
rm -rf "$CACHE/unpack"

echo "Installing Pillow and pypdf into the private Python ..."
"$DEST/bin/python3" -m pip install --quiet --no-compile --only-binary=:all: \
  --disable-pip-version-check -r requirements-standalone.txt

touch "$STAMP"
echo "Ready: $DEST"
