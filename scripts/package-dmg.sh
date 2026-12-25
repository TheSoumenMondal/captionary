#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."

plist="Resources/Info.plist"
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
dist_dir="dist"
mkdir -p "$dist_dir"
dmg_path="$dist_dir/$dmg_name"
checksum_path="$dist_dir/SHA256SUMS.txt"

work_dir=$(mktemp -d)
mount_dir=""
rw_dmg="$work_dir/Captionary-rw.dmg"
stage_dir="$work_dir/stage"

cleanup() {
  if [[ -n "$mount_dir" && -d "$mount_dir" ]]; then
    hdiutil detach "$mount_dir" -quiet >/dev/null 2>&1 || hdiutil detach "$mount_dir" -force -quiet >/dev/null 2>&1 || true
  fi
  rm -rf "$work_dir"
}
trap cleanup EXIT

mkdir -p "$stage_dir"
ditto "$app" "$stage_dir/Captionary.app"
ln -s /Applications "$stage_dir/Applications"
cp "$icon" "$stage_dir/.VolumeIcon.icns"

# Create a temporary read-write disk image to apply the custom volume icon cleanly.
hdiutil create \
  -volname "Captionary" \
  -srcfolder "$stage_dir" \
  -fs HFS+ \
  -format UDRW \
  -ov \
  "$rw_dmg" >/dev/null

mount_dir="$work_dir/mount"
mkdir -p "$mount_dir"
hdiutil attach "$rw_dmg" -readwrite -noverify -nobrowse -mountpoint "$mount_dir" >/dev/null

if command -v SetFile >/dev/null 2>&1; then
  SetFile -c icnC "$mount_dir/.VolumeIcon.icns" >/dev/null 2>&1 || true
  SetFile -a C "$mount_dir" >/dev/null 2>&1 || true
fi

sync
hdiutil detach "$mount_dir" >/dev/null
mount_dir=""

# Convert to compressed, read-only UDZO image suitable for distribution.
rm -f "$dmg_path"
hdiutil convert "$rw_dmg" -format UDZO -imagekey zlib-level=9 -ov -o "$dmg_path" >/dev/null

# Verify DMG integrity.
hdiutil verify "$dmg_path" >/dev/null

# Mount read-only and verify packaged app, symlink, version, and code signature.
mount_dir="$work_dir/verify"
mkdir -p "$mount_dir"
hdiutil attach "$dmg_path" -readonly -noverify -nobrowse -mountpoint "$mount_dir" >/dev/null

if [[ ! -d "$mount_dir/Captionary.app" ]]; then
  echo "Error: Captionary.app is missing from the DMG." >&2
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
