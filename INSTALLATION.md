# Installing Captionary

This guide walks through installing, verifying, updating, and uninstalling Captionary on a Mac without Xcode, developer tools, or an Apple Developer account.

## System Requirements

| Requirement | Supported |
| --- | --- |
| **Mac processor** | **Apple Silicon (`arm64`) only** (M1 or newer) |
| **macOS version** | **macOS 27.0 or later** |
| **Apple Intelligence** | Enabled, with the on-device model downloaded |
| **Internet connection** | Not required after downloading the app and model |

### Why is there no Intel (`x86_64`) download?

Captionary uses Apple's on-device `SystemLanguageModel` (`FoundationModels`) and targets macOS 27. Apple Intelligence and macOS 27 require Apple Silicon (`arm64`), so Intel Macs are not supported. No Intel or universal build is published.

## Download

Download the latest release from the official GitHub Releases page:

- **Latest release:** https://github.com/TheSoumenMondal/captionary/releases/latest

Download both files from the release assets (where `vX.Y.Z` is the version number):

- `Captionary-vX.Y.Z-arm64.dmg` (the installer)
- `SHA256SUMS.txt` (the download checksum file)

> Older releases (such as `v1.0.0` and `v1.0.1`) were packaged as `Captionary.zip`. Releases created with the automated pipeline provide `.dmg` installers and `SHA256SUMS.txt`.

## Step-by-Step Installation

1. **Download** `Captionary-vX.Y.Z-arm64.dmg` and `SHA256SUMS.txt` from the [GitHub Releases](https://github.com/TheSoumenMondal/captionary/releases/latest) page.
2. **Verify the download** (recommended — see [Verify Download Integrity](#verify-download-integrity) below).
3. **Open the DMG:** Double-click `Captionary-vX.Y.Z-arm64.dmg` in Finder.
4. **Install Captionary:** Drag **Captionary.app** onto the **Applications** shortcut inside the mounted window. No administrator password is needed if you copy it into `~/Applications` instead.
5. **Eject the DMG:** Right-click the **Captionary** disk icon on your Desktop or Finder sidebar and choose **Eject**.
6. **Launch Captionary:** Open **Applications** and double-click **Captionary**.
7. **Grant only the needed permissions:** Choose a screenshot folder when prompted. Captionary only accesses folders you explicitly select via the system picker.
8. **Optional — point macOS screenshots to that folder:** Press **Shift–Command–5**, choose **Options → Save to → Other Location**, and select the same folder.

Captionary includes the Sparkle update framework. You do not need Xcode, Homebrew, Swift, or any separate installer.

## Verify Download Integrity

Checking the SHA-256 checksum confirms that the file you downloaded matches the exact file published on GitHub and was not corrupted or modified in transit.

> **Important distinction:** A matching SHA-256 checksum verifies **download integrity** (the bytes match the release file). It does **not** provide Apple-verified **developer identity** — Captionary is not notarized by Apple.

Open **Terminal** and run:

```sh
cd ~/Downloads
shasum -a 256 -c SHA256SUMS.txt
```

You should see:

```text
Captionary-vX.Y.Z-arm64.dmg: OK
```

Do **not** open the installer if the output says `FAILED`.

### GitHub Build Provenance Attestation (Optional)

Releases published by GitHub Actions also include a signed provenance attestation linking the DMG directly to this repository's build workflow. If you have the GitHub CLI (`gh`) installed, you can verify it with:

```sh
gh attestation verify ~/Downloads/Captionary-vX.Y.Z-arm64.dmg \
  --repo TheSoumenMondal/captionary
```

## About Signing and macOS Gatekeeper

Captionary is distributed **for free, without a paid Apple Developer membership**. Because of that:

- The app is **ad-hoc signed** (`codesign --sign -`).
- The app is **not signed with an Apple Developer ID certificate**.
- The app is **not notarized by Apple**.

When you open Captionary for the first time, **macOS Gatekeeper** may show a warning saying macOS cannot verify the developer or that the app is free of malware. This is normal for free, open-source macOS apps that are not notarized.

Captionary **never** disables Gatekeeper, strips quarantine attributes automatically, or modifies macOS security settings.

To review Apple's official guidance on opening apps safely, see:

- **[Open apps safely on your Mac — Apple Support](https://support.apple.com/en-us/102445)**

If you prefer **not** to run an unnotarized binary downloaded from the internet, you can inspect the source code and build Captionary yourself (see [Build from Source](#build-from-source) below).

## Updating Captionary

**From the app**

1. Open the installed copy of Captionary in Applications. Choose **Check for Updates** at the bottom of the sidebar.
2. If a newer version is available, choose **Update & Restart**. Finish or cancel pending jobs and resolve any open edits first. Choose **Later** to defer.
3. Sparkle verifies the signed update feed and installer, installs the new version, and reopens Captionary. Approve any macOS prompts. If a check fails, choose **Try Again** or use the manual steps below.

**Upgrading from v1.0.5 or earlier** requires one last manual install. Older builds may download and open the DMG but cannot replace the app. Use **Quit Captionary** (`⌘Q`) before replacing it. Closing the window keeps it running in the background.

**Manually:** Download the latest `Captionary-vX.Y.Z-arm64.dmg` and `SHA256SUMS.txt`, verify with `shasum -a 256 -c SHA256SUMS.txt`, then open the DMG and drag **Captionary.app** to **Applications**, choosing **Replace**.

Your settings, watched-folder bookmarks, and search index are stored in your user sandbox container and are preserved across updates. If macOS asks for folder access again (which can happen with ad-hoc signed builds), click **Reauthorize…** on the folder chip in Overview.

## Uninstalling Captionary

1. Quit Captionary.
2. Drag **Captionary.app** from **Applications** to the **Trash**.
3. Your screenshots and renamed files are **never** deleted when uninstalling Captionary.
4. *(Optional)* To also delete Captionary's saved preferences and search index, remove its sandbox container:

   ```text
   ~/Library/Containers/com.soumen.Captionary
   ```

## Build from Source

If you want to review the code and compile your own signed bundle locally (free, no Apple Developer account required):

**Requirements:** Apple Silicon Mac, macOS 27, Xcode Command Line Tools (Swift 6.4).

```sh
git clone https://github.com/TheSoumenMondal/captionary.git
cd captionary
make test
make release
open .build/release/Captionary.app
```

To also build a local `.dmg` and checksum file:

```sh
make dmg
```

Output is written to `dist/Captionary-v<version>-arm64.dmg` and `dist/SHA256SUMS.txt`.

## Troubleshooting

- **"Captionary can't be opened" / Gatekeeper warning:** This happens because the release is ad-hoc signed and not notarized. Follow Apple's official guide at [support.apple.com/en-us/102445](https://support.apple.com/en-us/102445), or build from source.
- **"On-device model unavailable" inside the app:** Confirm you are on Apple Silicon with macOS 27, Apple Intelligence is enabled in **System Settings → Apple Intelligence & Siri**, and the on-device model has finished downloading.
- **Watched folder shows "Access needed":** Ad-hoc signatures change between builds, which can reset macOS folder permissions. Click **Reconnect** or **Reauthorize…** on that folder chip. For persistent local builds, see the self-signed certificate section in [README.md](README.md#stable-local-signing-optional).
- **Checksum check fails:** Delete the downloaded DMG and download both `Captionary-vX.Y.Z-arm64.dmg` and `SHA256SUMS.txt` again from the official releases page.

## Testing Status & Known Limitations

- **Verified locally** on Apple Silicon (`arm64`) running macOS 27.3.1: unit/safety tests, release build, ad-hoc code signing, entitlements verification, HFS+ DMG creation with Finder background metadata, `hdiutil verify`, read-only DMG mount verification, embedded app signature check, and SHA-256 verification.
- **Not yet tested on a separate clean Mac** without developer tools installed.
- **Not supported:** Intel (`x86_64`) Macs and macOS versions earlier than macOS 27.0.
- **Not notarized:** Ad-hoc signing only; macOS may show a Gatekeeper warning on first launch.
