#!/usr/bin/env bash
# Builds dist/Driftline.app (universal) and dist/Driftline-<version>.zip.
# Usage: scripts/build-app.sh [--release] [--local]
#   --local  build only for this Mac's CPU (much faster, for testing)
set -euo pipefail
cd "$(dirname "$0")/.."

CONFIG=debug
ARCHS=(arm64 x86_64)
for a in "$@"; do
  case "$a" in
    --release) CONFIG=release ;;
    --local) ARCHS=("$(uname -m)") ;;
  esac
done
IDENTITY="Driftline Self-Signed"
VERSION=$(sed -n 's/.*version = "\(.*\)".*/\1/p' Sources/DriftlineCore/DriftlineCore.swift)
APP=dist/Driftline.app

echo "==> Building Driftline $VERSION ($CONFIG, ${ARCHS[*]})"
TMP=$(mktemp -d)
BINS=()
for ARCH in "${ARCHS[@]}"; do
  swift build -c "$CONFIG" --product Driftline --triple "$ARCH-apple-macosx14.0" 2>&1 | grep -v "search path" | grep -E "error|warning: [^s]" || true
  BIN="$(swift build -c "$CONFIG" --product Driftline --triple "$ARCH-apple-macosx14.0" --show-bin-path)/Driftline"
  [[ "$(lipo -archs "$BIN")" == "$ARCH" ]] || { echo "Build for $ARCH failed"; exit 1; }
  cp "$BIN" "$TMP/Driftline-$ARCH"   # both triples write to the same path, so copy right away
  BINS+=("$TMP/Driftline-$ARCH")
done

mkdir -p dist && touch dist/.metadata_never_index .build/.metadata_never_index  # keep build copies out of Spotlight
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
lipo -create "${BINS[@]}" -output "$APP/Contents/MacOS/Driftline"
sed "s/__VERSION__/$VERSION/g" Resources/Info.plist > "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"

if security find-identity -v -p codesigning | grep -q "\"$IDENTITY\""; then
  echo "==> Signing with \"$IDENTITY\""
  codesign --force --options runtime --timestamp=none --sign "$IDENTITY" "$APP"
else
  echo "!!  \"$IDENTITY\" not found: signing ad-hoc."
  echo "!!  macOS will forget Accessibility/Screen Recording after every rebuild."
  echo "!!  Run scripts/make-signing-cert.sh once to fix that."
  codesign --force --sign - "$APP"
fi
codesign --verify --strict "$APP"

ZIP="dist/Driftline-$VERSION.zip"
rm -f "$ZIP"
ditto -c -k --keepParent "$APP" "$ZIP"
echo "==> $APP"
echo "==> $ZIP"
