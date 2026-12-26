#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
cd "$ROOT"

VERSION="$(tr -d '[:space:]' < apps/macos/version.txt)"
APP="dist/Nenpi.app"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
STAGE="$TMP/Nenpi.app"
STAGED_ZIP="$TMP/Nenpi-$VERSION.zip"

WIDGET_APPEX="$STAGE/Contents/PlugIns/NenpiWidget.appex"

rm -rf "$APP" "dist/Nenpi-$VERSION.zip"
mkdir -p "$STAGE/Contents/MacOS" "$STAGE/Contents/Resources/locales"
mkdir -p "$WIDGET_APPEX/Contents/MacOS" "$WIDGET_APPEX/Contents/Resources/locales"

for arch in arm64 x86_64; do
  swift build -c release --package-path apps/macos --arch "$arch"
  bin_dir="$(swift build -c release --package-path apps/macos --arch "$arch" --show-bin-path)"
  mkdir -p "$TMP/$arch"
  cp "$bin_dir/Nenpi" "$TMP/$arch/Nenpi"
  cp "$bin_dir/NenpiWidget" "$TMP/$arch/NenpiWidget"
done

lipo -create "$TMP/arm64/Nenpi" "$TMP/x86_64/Nenpi" -output "$STAGE/Contents/MacOS/Nenpi"
lipo -create "$TMP/arm64/NenpiWidget" "$TMP/x86_64/NenpiWidget" \
  -output "$WIDGET_APPEX/Contents/MacOS/NenpiWidget"

sed "s/__VERSION__/$VERSION/g" apps/macos/Resources/Info.plist > "$STAGE/Contents/Info.plist"
cp apps/macos/Resources/MenuBarIcon.pdf "$STAGE/Contents/Resources/MenuBarIcon.pdf"
cp apps/macos/Resources/AppIcon.icns "$STAGE/Contents/Resources/AppIcon.icns"
cp shared/locales/*.json "$STAGE/Contents/Resources/locales/"
sed "s/__VERSION__/$VERSION/g" apps/macos/Resources/NenpiWidget-Info.plist \
  > "$WIDGET_APPEX/Contents/Info.plist"
cp shared/locales/*.json "$WIDGET_APPEX/Contents/Resources/locales/"

find_xcode_dev() {
  local dev
  dev="$(xcode-select -p 2>/dev/null || true)"
  if [[ -x "$dev/Toolchains/XcodeDefault.xctoolchain/usr/bin/appintentsmetadataprocessor" ]]; then
    echo "$dev"
    return 0
  fi
  for candidate in /Applications/Xcode*.app/Contents/Developer; do
    if [[ -x "$candidate/Toolchains/XcodeDefault.xctoolchain/usr/bin/appintentsmetadataprocessor" ]]; then
      echo "$candidate"
      return 0
    fi
  done
  return 1
}

DEV_DIR="$(find_xcode_dev)" || {
  echo "ERROR: Xcode appintentsmetadataprocessor is required to build the widget" >&2
  exit 1
}
TOOLCHAIN_DIR="$DEV_DIR/Toolchains/XcodeDefault.xctoolchain"
CONST_VALS="$(find "$ROOT/apps/macos/.build" -path '*Release/NenpiWidget-p.build/Objects-normal/arm64/NenpiWidget-primary.swiftconstvalues' -print -quit)"
if [[ -z "$CONST_VALS" || ! -f "$CONST_VALS" ]]; then
  echo "ERROR: widget Swift const-values metadata not found" >&2
  exit 1
fi
find "$ROOT/apps/macos/Sources/NenpiWidget" -name '*.swift' | sort > "$TMP/widget-sources.txt"
printf '%s\n' "$CONST_VALS" > "$TMP/widget-const-vals.txt"
XCODE_VERSION="$(/usr/libexec/PlistBuddy -c 'Print :ProductBuildVersion' "$DEV_DIR/../version.plist" 2>/dev/null || echo 0)"
SDK_ROOT="$(xcrun --sdk macosx --show-sdk-path 2>/dev/null || true)"
if [[ -z "$SDK_ROOT" || ! -d "$SDK_ROOT" ]]; then
  SDK_ROOT="$DEV_DIR/Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk"
fi
"$TOOLCHAIN_DIR/usr/bin/appintentsmetadataprocessor" \
  --output "$WIDGET_APPEX/Contents/Resources" \
  --toolchain-dir "$TOOLCHAIN_DIR" \
  --module-name NenpiWidget \
  --sdk-root "$SDK_ROOT" \
  --xcode-version "$XCODE_VERSION" \
  --platform-family macos \
  --deployment-target 14.0 \
  --target-triple arm64-apple-macosx14.0 \
  --source-file-list "$TMP/widget-sources.txt" \
  --swift-const-vals-list "$TMP/widget-const-vals.txt"

find "$STAGE" -name '._*' -delete
codesign --force --sign - --entitlements apps/macos/Resources/NenpiWidget.entitlements "$WIDGET_APPEX"
codesign --force --sign - "$STAGE"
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
