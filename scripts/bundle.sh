#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
config=${1:-debug}
swift build -c "$config"
bin=$(swift build -c "$config" --show-bin-path)
app="$bin/Captionary.app"
mkdir -p "$app/Contents/"{MacOS,Resources}
install -m755 "$bin/Captionary" "$app/Contents/MacOS/Captionary"
cp Resources/Info.plist "$app/Contents/"
cp Resources/AppIcon.icns "$app/Contents/Resources/"
codesign --force --sign "${SIGN_IDENTITY:--}" --entitlements Resources/Captionary.entitlements --timestamp=none "$app"
codesign --verify --strict "$app"
echo "$app"
