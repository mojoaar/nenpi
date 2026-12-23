#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
cd "$ROOT"

VERSION="$(tr -d '[:space:]' < version.txt)"
APP="dist/Nenpi.app"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
STAGE="$TMP/Nenpi.app"
STAGED_ZIP="$TMP/Nenpi-$VERSION.zip"

rm -rf "$APP" "dist/Nenpi-$VERSION.zip"
mkdir -p "$STAGE/Contents/MacOS" "$STAGE/Contents/Resources/locales"

for arch in arm64 x86_64; do
  swift build -c release --package-path apps/macos --arch "$arch"
  bin_dir="$(swift build -c release --package-path apps/macos --arch "$arch" --show-bin-path)"
  mkdir -p "$TMP/$arch"
  cp "$bin_dir/Nenpi" "$TMP/$arch/Nenpi"
done

lipo -create "$TMP/arm64/Nenpi" "$TMP/x86_64/Nenpi" -output "$STAGE/Contents/MacOS/Nenpi"

sed "s/__VERSION__/$VERSION/g" apps/macos/Resources/Info.plist > "$STAGE/Contents/Info.plist"
cp apps/macos/Resources/MenuBarIcon.pdf "$STAGE/Contents/Resources/MenuBarIcon.pdf"
cp apps/macos/Resources/AppIcon.icns "$STAGE/Contents/Resources/AppIcon.icns"
cp shared/locales/*.json "$STAGE/Contents/Resources/locales/"

find "$STAGE" -name '._*' -delete
codesign --force --deep --sign - "$STAGE"
codesign --verify --deep --strict "$STAGE"

COPYFILE_DISABLE=1 ditto -c -k --norsrc --noextattr --noacl --keepParent "$STAGE" "$STAGED_ZIP"
if zipinfo -1 "$STAGED_ZIP" | grep -q '\._'; then
  echo "ERROR: archive contains AppleDouble files" >&2
  exit 1
fi

mkdir -p dist
cp "$STAGED_ZIP" "dist/Nenpi-$VERSION.zip"
ditto "$STAGE" "$APP"
find "$APP" -name '._*' -delete
codesign --verify --deep --strict "$APP"

echo "dist/Nenpi-$VERSION.zip"
