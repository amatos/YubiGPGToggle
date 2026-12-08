#!/usr/bin/env bash
# Renders Design/AppIcon.svg into the macOS AppIcon asset set. Requires ImageMagick with librsvg.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
src="$root/Design/AppIcon.svg"
dest="$root/YubiGPG Toggle/Assets.xcassets/AppIcon.appiconset"
for s in 16 32 128 256 512; do
  magick -background none "$src" -resize "${s}x${s}" "$dest/icon_${s}x${s}.png"
  magick -background none "$src" -resize "$((s * 2))x$((s * 2))" "$dest/icon_${s}x${s}@2x.png"
done
