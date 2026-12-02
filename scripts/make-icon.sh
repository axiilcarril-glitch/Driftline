#!/bin/bash
# Turns a 1024×1024 PNG into Resources/AppIcon.icns (every size macOS asks for).
# Usage: scripts/make-icon.sh path/to/logo-1024.png
set -euo pipefail
SRC="$1"
SET="$(mktemp -d)/AppIcon.iconset"
mkdir -p "$SET"
for s in 16 32 128 256 512; do
  sips -z $s $s "$SRC" --out "$SET/icon_${s}x${s}.png" >/dev/null
  sips -z $((s*2)) $((s*2)) "$SRC" --out "$SET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$SET" -o Resources/AppIcon.icns
echo "==> Resources/AppIcon.icns"
