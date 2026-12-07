#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_NAME="${APP_NAME:-Unfound}"
VERSION="${VERSION:-0.1.0}"
DIST_DIR="${DIST_DIR:-$ROOT_DIR/dist}"
APP_BUNDLE="${APP_BUNDLE:-$DIST_DIR/$APP_NAME.app}"

if [[ ! -d "$APP_BUNDLE" ]]; then
  echo "Error: $APP_BUNDLE not found. Run ./scripts/bundle.sh first." >&2
  exit 1
fi

# Auto-detect architecture label from the compiled binary
BIN_FILE="$APP_BUNDLE/Contents/MacOS/$APP_NAME"
if [[ -z "${ARCH_LABEL:-}" ]]; then
  ARCHS="$(lipo -archs "$BIN_FILE" 2>/dev/null || uname -m)"
  if [[ "$ARCHS" == *"arm64"* && "$ARCHS" == *"x86_64"* ]]; then
    ARCH_LABEL="universal"
  else
    ARCH_LABEL="$(echo "$ARCHS" | awk '{print $1}')"
  fi
fi

VOL_NAME="$APP_NAME $VERSION"
FINAL_DMG="$DIST_DIR/${APP_NAME}-${VERSION}-${ARCH_LABEL}.dmg"
CHECKSUM_FILE="$DIST_DIR/SHA256SUMS.txt"

WORK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/unfound-dmg.XXXXXX")"
STAGING_DIR="$WORK_DIR/staging"
RW_DMG="$WORK_DIR/${APP_NAME}-rw.dmg"
MOUNT_POINT=""

cleanup() {
  if [[ -n "$MOUNT_POINT" && -d "$MOUNT_POINT" ]]; then
    hdiutil detach "$MOUNT_POINT" -quiet -force 2>/dev/null || true
  fi
  rm -rf "$WORK_DIR"
}
trap cleanup EXIT

echo "==> Preparing DMG staging directory..."
mkdir -p "$STAGING_DIR/.background"
cp -R "$APP_BUNDLE" "$STAGING_DIR/$APP_NAME.app"
ln -s /Applications "$STAGING_DIR/Applications"

echo "==> Generating Retina DMG background..."
swift "$ROOT_DIR/scripts/generate_dmg_bg.swift" "$STAGING_DIR/.background/background.png" "$VERSION"

if [[ -f "$APP_BUNDLE/Contents/Resources/AppIcon.icns" ]]; then
  cp "$APP_BUNDLE/Contents/Resources/AppIcon.icns" "$STAGING_DIR/.VolumeIcon.icns"
fi

# Calculate image size with generous headroom for HFS+ metadata and .DS_Store
APP_KB="$(du -sk "$STAGING_DIR" | awk '{print $1}')"
DMG_MB="$(( (APP_KB / 1024) + 32 ))"

echo "==> Creating temporary read-write DMG (${DMG_MB}MB)..."
hdiutil create \
  -srcfolder "$STAGING_DIR" \
  -volname "$VOL_NAME" \
  -fs HFS+ \
  -fsargs "-c c=64,a=16,e=16" \
  -format UDRW \
  -size "${DMG_MB}m" \
  "$RW_DMG" >/dev/null

echo "==> Mounting read-write DMG for layout styling..."
ATTACH_OUTPUT="$(hdiutil attach -readwrite -noverify -noautoopen "$RW_DMG")"
MOUNT_POINT="$(echo "$ATTACH_OUTPUT" | awk -F'\t' '/\/Volumes\// {print $NF; exit}')"

if [[ -n "$MOUNT_POINT" && -d "$MOUNT_POINT" ]]; then
  # Enable custom volume icon bit if SetFile is available
  if [[ -f "$MOUNT_POINT/.VolumeIcon.icns" ]] && command -v SetFile >/dev/null 2>&1; then
    SetFile -a C "$MOUNT_POINT" 2>/dev/null || true
    SetFile -a V "$MOUNT_POINT/.VolumeIcon.icns" 2>/dev/null || true
  fi
  if command -v SetFile >/dev/null 2>&1; then
    SetFile -a V "$MOUNT_POINT/.background" 2>/dev/null || true
  fi

  # Apply Finder icon-view layout (window size, background image, icon positions)
  if [[ "${SKIP_FINDER_STYLE:-0}" != "1" ]]; then
    echo "==> Styling Finder window layout..."
    osascript <<APPLESCRIPT 2>/dev/null || echo "Note: Skipped interactive Finder styling (headless/sandboxed environment)."
tell application "Finder"
  tell disk "$VOL_NAME"
    open
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    set the bounds of container window to {200, 140, 860, 540}
    set viewOptions to the icon view options of container window
    set arrangement of viewOptions to not arranged
    set icon size of viewOptions to 112
    set text size of viewOptions to 13
    set background picture of viewOptions to file ".background:background.png"
    set position of item "$APP_NAME.app" of container window to {180, 200}
    set position of item "Applications" of container window to {480, 200}
    close
    open
    update without registering applications
    delay 1
    close
  end tell
end tell
APPLESCRIPT
  fi

  # Clean Finder/Spotlight noise files before finalizing
  rm -rf "$MOUNT_POINT/.fseventsd" "$MOUNT_POINT/.Trashes" 2>/dev/null || true
  sync
  echo "==> Detaching temporary DMG..."
  hdiutil detach "$MOUNT_POINT" -quiet
  MOUNT_POINT=""
fi

echo "==> Compressing final DMG (UDZO zlib-level=9)..."
rm -f "$FINAL_DMG"
hdiutil convert "$RW_DMG" \
  -format UDZO \
  -imagekey zlib-level=9 \
  -o "$FINAL_DMG" >/dev/null

echo "==> Verifying DMG integrity..."
hdiutil verify "$FINAL_DMG" >/dev/null

echo "==> Writing SHA256 checksum..."
(cd "$DIST_DIR" && shasum -a 256 "$(basename "$FINAL_DMG")" > "$CHECKSUM_FILE")

DMG_SIZE="$(ls -lh "$FINAL_DMG" | awk '{print $5}')"
echo "==> DMG ready!"
echo "    File     : $FINAL_DMG ($DMG_SIZE)"
echo "    SHA-256  : $(cat "$CHECKSUM_FILE")"
