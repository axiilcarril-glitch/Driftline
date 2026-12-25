#!/usr/bin/env bash
# Builds dist/Driftline.app (universal) and dist/Driftline-<version>.zip.
# Usage: scripts/build-app.sh [--release] [--local] [--install]
#   --local    build only for this Mac's CPU (much faster, for testing)
#   --install  replace /Applications/Driftline.app with the new build
# The app is assembled and signed in a temporary folder: iCloud-synced folders (like Documents)
# add file attributes that break code signatures.
set -euo pipefail
cd "$(dirname "$0")/.."

CONFIG=debug
ARCHS=(arm64 x86_64)
INSTALL=0
for a in "$@"; do
  case "$a" in
    --release) CONFIG=release ;;
    --local) ARCHS=("$(uname -m)") ;;
    --install) INSTALL=1 ;;
  esac
done
IDENTITY="Driftline Self-Signed"
VERSION=$(sed -n 's/.*version = "\(.*\)".*/\1/p' Sources/DriftlineCore/DriftlineCore.swift)
STAGE=$(mktemp -d "${TMPDIR:-/tmp}/driftline-build.XXXXXX")
APP="$STAGE/Driftline.app"

echo "==> Building Driftline $VERSION ($CONFIG, ${ARCHS[*]})"
TMP=$(mktemp -d)
BINS=()
for ARCH in "${ARCHS[@]}"; do
  if ! swift build -c "$CONFIG" --product Driftline --triple "$ARCH-apple-macosx14.0" > "$STAGE/build-$ARCH.log" 2>&1; then
    grep -E "error:" "$STAGE/build-$ARCH.log" | head -20
    echo "!!  Build failed for $ARCH. Nothing was installed."
    exit 1
  fi
  BIN="$(swift build -c "$CONFIG" --product Driftline --triple "$ARCH-apple-macosx14.0" --show-bin-path)/Driftline"
  [[ "$(lipo -archs "$BIN")" == "$ARCH" ]] || { echo "Build for $ARCH failed"; exit 1; }
  cp "$BIN" "$TMP/Driftline-$ARCH"   # both triples write to the same path, so copy right away
  BINS+=("$TMP/Driftline-$ARCH")
done

mkdir -p dist && touch dist/.metadata_never_index .build/.metadata_never_index  # keep build copies out of Spotlight
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
lipo -create "${BINS[@]}" -output "$APP/Contents/MacOS/Driftline"
# Debug symbols hold this Mac's folder names, so the user's name: never ship them.
strip -S -x "$APP/Contents/MacOS/Driftline"
if LC_ALL=C grep -q -a -F "$HOME" "$APP/Contents/MacOS/Driftline"; then
  echo "!!  The app still contains this Mac's home folder name. Nothing was built."; exit 1
fi
BUILD="$(date +%Y%m%d.%H%M)-$(git rev-parse --short HEAD 2>/dev/null || echo local)"
sed -e "s/__VERSION__/$VERSION/g" -e "s/__BUILD__/$BUILD/g" Resources/Info.plist > "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"
[ -f Resources/AppIcon.icns ] && cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"   # the app icon (logo)

# Finder info / resource forks break strict signature checks (and updates): strip them first.
xattr -cr "$APP"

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
ditto -c -k --keepParent --norsrc --noextattr "$APP" "$ZIP"
echo "==> $ZIP"

if [[ $INSTALL -eq 1 ]]; then
  osascript -e 'tell application "Driftline" to quit' >/dev/null 2>&1 || true
  sleep 1
  rm -rf /Applications/Driftline.app
  ditto --norsrc --noextattr "$APP" /Applications/Driftline.app
  codesign --verify --strict /Applications/Driftline.app
  echo "==> installed /Applications/Driftline.app (build $BUILD)"
  # Keep exactly one Driftline: send every other copy of this app to the Trash.
  mdfind 'kMDItemCFBundleIdentifier == "io.github.driftline.app"' 2>/dev/null | while IFS= read -r other; do
    [[ "$other" == "/Applications/Driftline.app" || "$other" == */.Trash/* || "$other" == "$STAGE"* ]] && continue
    osascript -l JavaScript -e 'function run(a){return $.NSFileManager.defaultManager.trashItemAtURLResultingItemURLError($.NSURL.fileURLWithPath(a[0]),null,null)}' "$other" >/dev/null \
      && echo "==> moved old copy to Trash: $other"
  done
  open /Applications/Driftline.app
fi
rm -rf "$STAGE"
