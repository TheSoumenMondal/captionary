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
dist_dir="dist"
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

mkdir -p "$stage_dir"
ditto "$app" "$stage_dir/Captionary.app"
ln -s /Applications "$stage_dir/Applications"
cp "$icon" "$stage_dir/.VolumeIcon.icns"

rm -f "$dmg_path"

# Prefer modern 'diskutil image' (macOS 27+) to avoid hdiutil deprecation warnings.
if diskutil image --help >/dev/null 2>&1; then
  diskutil image create from --format RAW --volumeName "Captionary" "$stage_dir" "$raw_dmg" >/dev/null
  mount_dir="$work_dir/mount"
  mkdir -p "$mount_dir"
  diskutil image attach --nobrowse --mountPoint "$mount_dir" "$raw_dmg" >/dev/null
  if command -v SetFile >/dev/null 2>&1; then
    SetFile -c icnC "$mount_dir/.VolumeIcon.icns" >/dev/null 2>&1 || true
    SetFile -a C "$mount_dir" >/dev/null 2>&1 || true
  fi
  sync
  diskutil eject "$mount_dir" >/dev/null
  mount_dir=""

  diskutil image create from --format UDZO "$raw_dmg" "$dmg_path" >/dev/null
  hdiutil verify "$dmg_path" >/dev/null

  mount_dir="$work_dir/verify"
  mkdir -p "$mount_dir"
  diskutil image attach --readOnly --nobrowse --mountPoint "$mount_dir" "$dmg_path" >/dev/null
else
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
  sync
  hdiutil detach "$mount_dir" >/dev/null
  mount_dir=""

  hdiutil convert "$raw_dmg" -format UDZO -imagekey zlib-level=9 -ov -o "$dmg_path" >/dev/null
  hdiutil verify "$dmg_path" >/dev/null

  mount_dir="$work_dir/verify"
  mkdir -p "$mount_dir"
  hdiutil attach "$dmg_path" -readonly -noverify -nobrowse -mountpoint "$mount_dir" >/dev/null
fi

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
if diskutil image --help >/dev/null 2>&1; then
  diskutil eject "$mount_dir" >/dev/null
else
  hdiutil detach "$mount_dir" >/dev/null
fi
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
