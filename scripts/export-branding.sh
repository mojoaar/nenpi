#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

BRAND="shared/branding"
RESOURCES="apps/macos/Resources"
RSVG="${RSVG_CONVERT:-rsvg-convert}"

command -v "$RSVG" >/dev/null || { echo "rsvg-convert is required" >&2; exit 1; }
command -v iconutil >/dev/null || { echo "iconutil is required" >&2; exit 1; }
command -v python3 >/dev/null || { echo "python3 is required" >&2; exit 1; }

mkdir -p "$RESOURCES"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

"$RSVG" -w 1024 -h 1024 "$BRAND/nenpi-mark.svg" -o "$BRAND/nenpi-mark-1024.png"
"$RSVG" -w 512 -h 512 "$BRAND/nenpi-mark.svg" -o "$BRAND/nenpi-mark-512.png"
"$RSVG" -w 64 -h 64 "$BRAND/nenpi-mark.svg" -o "$BRAND/nenpi-mark-64.png"
"$RSVG" -w 32 -h 32 "$BRAND/nenpi-mark.svg" -o "$BRAND/nenpi-mark-32.png"

for size in 16 32 48; do
  "$RSVG" -w "$size" -h "$size" "$BRAND/nenpi-mark.svg" -o "$tmp/favicon-$size.png"
done
python3 - "$BRAND/favicon.ico" "$tmp/favicon-16.png" "$tmp/favicon-32.png" "$tmp/favicon-48.png" <<'PY'
import struct
import sys

out, *sources = sys.argv[1:]
images = []
for path in sources:
    with open(path, "rb") as f:
        data = f.read()
    width = struct.unpack(">I", data[16:20])[0]
    height = struct.unpack(">I", data[20:24])[0]
    images.append((width, height, data))

header = struct.pack("<HHH", 0, 1, len(images))
offset = len(header) + 16 * len(images)
entries = b""
payload = b""
for width, height, data in images:
    entries += struct.pack("<BBBBHHII", width % 256, height % 256, 0, 0, 1, 32, len(data), offset)
    payload += data
    offset += len(data)

with open(out, "wb") as f:
    f.write(header + entries + payload)
PY

"$RSVG" -w 1280 -h 640 "$BRAND/social-preview.svg" -o "$BRAND/social-preview.png"

"$RSVG" -f pdf -d 72 -p 72 -w 20 -h 20 "$BRAND/nenpi-menubar.svg" -o "$RESOURCES/MenuBarIcon.pdf"

iconset="$tmp/AppIcon.iconset"
mkdir -p "$iconset"
for size in 16 32 128 256 512; do
  double=$((size * 2))
  "$RSVG" -w "$size" -h "$size" "$BRAND/nenpi-mark.svg" -o "$iconset/icon_${size}x${size}.png"
  "$RSVG" -w "$double" -h "$double" "$BRAND/nenpi-mark.svg" -o "$iconset/icon_${size}x${size}@2x.png"
done
iconutil -c icns -o "$RESOURCES/AppIcon.icns" "$iconset"

mkdir -p site/assets
cp "$BRAND/nenpi-mark.svg" site/assets/nenpi-mark.svg
cp "$BRAND/nenpi-mark-32.png" site/assets/nenpi-mark-32.png
cp "$BRAND/nenpi-mark-512.png" site/assets/nenpi-mark-512.png
cp "$BRAND/favicon.ico" site/assets/favicon.ico
cp "$BRAND/social-preview.png" site/assets/social-preview.png

echo "Branding assets exported."
