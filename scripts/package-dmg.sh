#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."

icon="Resources/AppIcon.icns"
bin=$(swift build -c release --show-bin-path)
app="$bin/Captionary.app"

if [[ ! -d "$app" ]]; then
  echo "Error: Release app bundle not found at $app. Run 'make release' first." >&2
  exit 1
fi

app_version=$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")
version="${1:-v$app_version}"
version_no_v="${version#v}"

# Ensure version tags match the bundled app version.
if [[ "$version_no_v" != "$app_version" && "$version_no_v" != "$app_version-"* ]]; then
  echo "Error: Artifact version '$version' does not match CFBundleShortVersionString '$app_version'." >&2
  exit 1
fi

arch=$(uname -m)
if [[ "$arch" != "arm64" ]]; then
  echo "Error: Only Apple Silicon (arm64) DMG packaging is supported; detected $arch." >&2
  exit 1
fi

dmg_name="Captionary-${version}-${arch}.dmg"
dist_dir="${DIST_DIR:-dist}"
mkdir -p "$dist_dir"
dmg_path="$dist_dir/$dmg_name"
checksum_path="$dist_dir/SHA256SUMS.txt"

work_dir=$(mktemp -d)
mount_dir=""
raw_dmg="$work_dir/Captionary-rw.dmg"
stage_dir="$work_dir/stage"

cleanup() {
  if [[ -n "$mount_dir" && -d "$mount_dir" ]]; then
    diskutil eject "$mount_dir" >/dev/null 2>&1 || hdiutil detach "$mount_dir" -force -quiet >/dev/null 2>&1 || true
  fi
  rm -rf "$work_dir"
}
trap cleanup EXIT

style_finder_window() {
  if ! osascript - "$mount_dir" <<'APPLESCRIPT'
on run argv
  set mountPath to item 1 of argv
  set backgroundFile to (POSIX file (mountPath & "/.background/InstallerBackground.png")) as alias
  tell application "Finder"
    activate
    open (POSIX file mountPath as alias)
    delay 2
    set installerWindow to container window of disk "Captionary"
    set current view of installerWindow to icon view
    set bounds of installerWindow to {220, 160, 880, 580}
    set options to icon view options of installerWindow
    set arrangement of options to not arranged
    set icon size of options to 112
    set background picture of options to backgroundFile
    delay 3
    close front Finder window
  end tell
end run
APPLESCRIPT
  then
    echo "Warning: Finder could not configure the installer window; continuing with the standard DMG layout." >&2
  elif [[ ! -s "$mount_dir/.DS_Store" ]]; then
    echo "Warning: Finder did not save installer layout metadata; the DMG background may not appear." >&2
  fi
}

mkdir -p "$stage_dir/.background"
ditto "$app" "$stage_dir/Captionary.app"
ln -s /Applications "$stage_dir/Applications"
cp "$icon" "$stage_dir/.VolumeIcon.icns"
swift scripts/InstallerBackground.swift Resources/InstallerBackground.png
cp Resources/InstallerBackground.png "$stage_dir/.background/InstallerBackground.png"

rm -f "$dmg_path"

# HFS+ is required here: Finder did not persist the custom .DS_Store layout
# when the writable staging image was APFS, so the installer background vanished.
hdiutil create \
  -volname "Captionary" \
  -srcfolder "$stage_dir" \
  -fs HFS+ \
  -format UDRW \
  -ov \
  "$raw_dmg" >/dev/null
mount_dir="$work_dir/mount"
mkdir -p "$mount_dir"
hdiutil attach "$raw_dmg" -readwrite -noverify -nobrowse -mountpoint "$mount_dir" >/dev/null
if command -v SetFile >/dev/null 2>&1; then
  SetFile -c icnC "$mount_dir/.VolumeIcon.icns" >/dev/null 2>&1 || true
  SetFile -a C "$mount_dir" >/dev/null 2>&1 || true
fi
style_finder_window
sync
hdiutil detach "$mount_dir" >/dev/null
mount_dir=""

hdiutil convert "$raw_dmg" -format UDZO -imagekey zlib-level=9 -ov -o "$dmg_path" >/dev/null
hdiutil verify "$dmg_path" >/dev/null

mount_dir="$work_dir/verify"
mkdir -p "$mount_dir"
hdiutil attach "$dmg_path" -readonly -noverify -nobrowse -mountpoint "$mount_dir" >/dev/null

if [[ ! -d "$mount_dir/Captionary.app" ]]; then
  echo "Error: Captionary.app is missing from the DMG." >&2
  exit 1
fi
if [[ ! -s "$mount_dir/.DS_Store" || ! -f "$mount_dir/.background/InstallerBackground.png" ]]; then
  echo "Error: The styled Finder installer background is missing from the DMG." >&2
  exit 1
fi
if [[ ! -L "$mount_dir/Applications" || "$(readlink "$mount_dir/Applications")" != "/Applications" ]]; then
  echo "Error: Applications symlink is missing or incorrect in the DMG." >&2
  exit 1
fi

dmg_app_version=$(plutil -extract CFBundleShortVersionString raw "$mount_dir/Captionary.app/Contents/Info.plist")
if [[ "$dmg_app_version" != "$app_version" ]]; then
  echo "Error: Packaged app version ($dmg_app_version) does not match expected ($app_version)." >&2
  exit 1
fi

codesign --verify --strict --verbose=2 "$mount_dir/Captionary.app"
hdiutil detach "$mount_dir" >/dev/null
mount_dir=""

# Generate and verify SHA-256 checksums using basenames so users can verify directly.
(
  cd "$dist_dir"
  shasum -a 256 "$dmg_name" > "$(basename "$checksum_path")"
  shasum -a 256 -c "$(basename "$checksum_path")"
)

echo "Packaged and verified:"
echo "  DMG:      $dmg_path"
echo "  Checksum: $checksum_path"
