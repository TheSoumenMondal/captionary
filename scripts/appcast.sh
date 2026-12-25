#!/bin/bash
# Sign the exact DMG and the feed Sparkle will read from the latest GitHub release.
set -euo pipefail
cd "$(dirname "$0")/.."
plist=Resources/Info.plist
dist=${DIST_DIR:-dist}
sparkle=(.build/artifacts/*/Sparkle)
signer="${sparkle[0]}/bin/sign_update"
version=$(plutil -extract CFBundleShortVersionString raw "$plist")
build=$(plutil -extract CFBundleVersion raw "$plist")
minimum=$(plutil -extract LSMinimumSystemVersion raw "$plist")
identifier=$(plutil -extract CFBundleIdentifier raw "$plist")
public_key=$(plutil -extract SUPublicEDKey raw "$plist")
tag=${1:-v$version}
if [[ "$tag" != "v$version" && "$tag" != "v$version-"* ]] || \
   [[ ! "$tag" =~ ^v[0-9]+\.[0-9]+\.[0-9]+(-[a-zA-Z0-9.-]+)?$ || ! "$build" =~ ^[0-9]+$ ]]; then
  echo "Invalid release version or build number" >&2
  exit 1
fi
name="Captionary-$tag-arm64.dmg"
dmg="$dist/$name"
feed="$dist/appcast.xml"
[[ -s "$dmg" && -x "$signer" ]] || { echo "Run make dmg first" >&2; exit 1; }

sign() {
  if [[ -n "${CAPTIONARY_SPARKLE_KEY:-}" ]]; then
    printf '%s\n' "$CAPTIONARY_SPARKLE_KEY" | "$signer" --ed-key-file - "$@"
  elif [[ "${CI:-}" == true ]]; then
    echo "Missing CAPTIONARY_SPARKLE_KEY secret" >&2
    exit 1
  else
    "$signer" --account "$identifier" "$@"
  fi
}

signature=$(sign -p "$dmg")
# Catch a misconfigured CI key before publishing an unusable release.
swift - "$public_key" "$signature" "$dmg" <<'SWIFT'
import Foundation
import CryptoKit
let args = CommandLine.arguments
let key = try Curve25519.Signing.PublicKey(rawRepresentation: Data(base64Encoded: args[1])!)
let dmg = try Data(contentsOf: URL(fileURLWithPath: args[3]), options: .mappedIfSafe)
guard let signature = Data(base64Encoded: args[2]), key.isValidSignature(signature, for: dmg) else {
  print("Update signature does not match the app's SUPublicEDKey")
  exit(1)
}
SWIFT

cat > "$feed" <<EOF
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>Captionary</title>
    <sparkle:bundleIdentifier>$identifier</sparkle:bundleIdentifier>
    <item>
      <title>Captionary $tag</title>
      <sparkle:version>$build</sparkle:version>
      <sparkle:shortVersionString>$version</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>$minimum</sparkle:minimumSystemVersion>
      <enclosure url="https://github.com/TheSoumenMondal/captionary/releases/download/$tag/$name"
        sparkle:edSignature="$signature" length="$(stat -f %z "$dmg")" type="application/octet-stream" />
    </item>
  </channel>
</rss>
EOF
sign "$feed"
sign --verify "$feed"
