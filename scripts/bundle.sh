#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."

config=${1:-debug}
if [[ "$config" != "debug" && "$config" != "release" ]]; then
  echo "Usage: $0 [debug|release]" >&2
  exit 1
fi

arch=$(uname -m)
if [[ "$config" == "release" && "$arch" != "arm64" ]]; then
  echo "Error: Captionary release builds require Apple Silicon (arm64); detected $arch." >&2
  exit 1
fi

plist="Resources/Info.plist"
entitlements="Resources/Captionary.entitlements"
icon="Resources/AppIcon.icns"

for required in "$plist" "$entitlements" "$icon"; do
  if [[ ! -f "$required" ]]; then
    echo "Error: Required file missing: $required" >&2
    exit 1
  fi
done

plutil -lint "$plist" >/dev/null
plutil -lint "$entitlements" >/dev/null

executable=$(plutil -extract CFBundleExecutable raw "$plist")
bundle_id=$(plutil -extract CFBundleIdentifier raw "$plist")
short_version=$(plutil -extract CFBundleShortVersionString raw "$plist")
build_version=$(plutil -extract CFBundleVersion raw "$plist")
min_os=$(plutil -extract LSMinimumSystemVersion raw "$plist")

if [[ -z "$executable" || -z "$bundle_id" || -z "$short_version" || -z "$build_version" || -z "$min_os" ]]; then
  echo "Error: Info.plist is missing required bundle metadata." >&2
  exit 1
fi

echo "Building Captionary $short_version ($build_version) [$config, min macOS $min_os]..."
swift build -c "$config"

bin=$(swift build -c "$config" --show-bin-path)
app="$bin/Captionary.app"
rm -rf "$app"
mkdir -p "$app/Contents/"{MacOS,Resources}

install -m755 "$bin/$executable" "$app/Contents/MacOS/$executable"
# SwiftPM links Sparkle next to its executable. Embed the whole framework,
# including its updater and installer XPC service, in the distributed bundle.
framework="$app/Contents/Frameworks/Sparkle.framework"
mkdir -p "$app/Contents/Frameworks"
sparkle=(.build/artifacts/*/Sparkle)
ditto "${sparkle[0]}/Sparkle.xcframework/macos-arm64_x86_64/Sparkle.framework" "$framework"
cp "${sparkle[0]}/LICENSE" "$app/Contents/Resources/Sparkle-LICENSE"
install_name_tool -add_rpath '@executable_path/../Frameworks' "$app/Contents/MacOS/$executable"
cp "$plist" "$app/Contents/Info.plist"
cp "$icon" "$app/Contents/Resources/AppIcon.icns"

if [[ -n "${APP_VERSION:-}" ]]; then
  plutil -replace CFBundleShortVersionString -string "$APP_VERSION" "$app/Contents/Info.plist"
fi
if [[ -n "${APP_BUILD:-}" ]]; then
  plutil -replace CFBundleVersion -string "$APP_BUILD" "$app/Contents/Info.plist"
fi
plutil -lint "$app/Contents/Info.plist" >/dev/null

# Verify architecture and absence of developer-machine paths in release builds.
bin_info=$(file "$app/Contents/MacOS/$executable")
echo "Binary: $bin_info"
if [[ "$config" == "release" && "$bin_info" != *"arm64"* ]]; then
  echo "Error: Release binary is not arm64: $bin_info" >&2
  exit 1
fi

if [[ "$config" == "release" ]]; then
  if strings "$app/Contents/MacOS/$executable" | grep -qE "^/Users/"; then
    echo "Error: Release binary contains a hardcoded /Users/ path." >&2
    exit 1
  fi
fi

# Keep the verified Sparkle signatures for ad-hoc builds. Re-sign inside out for a custom identity.
sign_identity="${SIGN_IDENTITY:--}"
sign_flags=(--force --sign "$sign_identity" --timestamp=none)

if [[ "$sign_identity" != "-" ]]; then
  for child in "$framework"/XPCServices/*.xpc "$framework/Autoupdate" "$framework/Updater.app"; do
    codesign "${sign_flags[@]}" --preserve-metadata=entitlements "$child"
  done
  codesign "${sign_flags[@]}" "$framework"
fi
codesign --verify --deep --strict "$framework"

# Sign the app bundle itself with entitlements (ad-hoc by default).
codesign "${sign_flags[@]}" --entitlements "$entitlements" "$app"

# Verify code signature integrity and entitlements.
codesign --verify --deep --strict --verbose=2 "$app"
codesign -d --entitlements - "$app" >/dev/null 2>&1 || {
  echo "Error: Failed to read entitlements from signed bundle." >&2
  exit 1
}

echo "$app"
