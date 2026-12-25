<p align="center">
  <img src="Resources/AppIcon.png" width="128" alt="Captionary app icon">
</p>

<h1 align="center">Captionary</h1>

<p align="center">
  Offline screenshot namer and searchable library for macOS, powered by Apple Intelligence and Vision.
</p>

<p align="center">
  <a href="https://github.com/TheSoumenMondal/captionary/releases/latest/download/Captionary-v1.0.6-arm64.dmg"><strong>Download Captionary v1.0.6 (.dmg)</strong></a>
  ·
  <a href="https://github.com/TheSoumenMondal/captionary/releases/latest">All Release Assets</a>
  ·
  <a href="INSTALLATION.md">Full Installation Guide</a>
  <br>
  macOS 27+ · Apple Silicon (<code>arm64</code>) · 100% Offline
</p>

---

Captionary watches your screenshot folders, uses Apple's on-device `SystemLanguageModel` and Vision to understand each capture, renames files cleanly, and indexes their text and descriptions in SQLite FTS5. Your images and text stay on your Mac. Captionary uses [Sparkle](https://sparkle-project.org/) to check for and install GitHub releases when you request an update.

## Features

- **Whole-image AI naming:** Uses the on-device `SystemLanguageModel` with Vision OCR context across the entire image to propose concise titles. Uniform or blank images safely fall back to orientation and capture time (for example, `landscape-09h-42m-30s.png`).
- **Per-folder Auto-Rename:** Watch multiple folders with compact chips and independent Auto-Rename switches. Existing files keep their names when you add a folder.
- **Full-text search:** SQLite FTS5 indexes recognized text, AI descriptions, tags, and filenames with highlighted snippets, filters, and saved searches. Index existing images without renaming them.
- **Bulk & Finder renaming:** Drag and drop images/folders, press `⌘I`, multi-select in the library, or use **Finder → Services → Rename Photos with Captionary** to preview and apply names across folders. Supports PNG, JPEG, HEIC, TIFF, GIF, and WebP.
- **Native macOS workspace:** Compact grid and list views, Quick Look preview (`Space` / double-click), arrow-key navigation, **Needs Review**, **Collections**, menu bar controls, an animated bottom-left progress indicator, and signed in-app updates with **Update & Restart**.
- **Privacy & file safety:** App-sandboxed with security-scoped bookmarks, exclusive renames (never overwrites), extended-attribute loop protection, Undo to original filenames, Move to Trash with confirmation, and deterministic filtering for credentials, payment cards, and IDs.

## Supported Platforms

| Platform | Support |
| --- | --- |
| **macOS** | **27.0 or later** |
| **CPU architecture** | **Apple Silicon (`arm64`) only** (Intel `x86_64` is not supported because Apple Intelligence / macOS 27 require Apple Silicon) |
| **Apple Intelligence** | Required (on-device model must be downloaded) |

## How to Install on Mac

You do **not** need Xcode, developer tools, or an Apple Developer account to install Captionary.

### 1. Download the installer

Open the [latest GitHub Release](https://github.com/TheSoumenMondal/captionary/releases/latest) and download both files:

- **`Captionary-v1.0.6-arm64.dmg`** (or the newest `Captionary-vX.Y.Z-arm64.dmg`)
- **`SHA256SUMS.txt`** *(optional, for verifying download integrity)*

> **Tip:** To check if your Mac uses Apple Silicon, click the Apple menu (** → About This Mac**) and look for **Chip: Apple M1** (or M2, M3, M4, etc.). Intel Macs are not supported.

### 2. Verify the download *(recommended)*

Open **Terminal** (`⌘Space`, type `Terminal`, press Return) and run:

```sh
cd ~/Downloads
shasum -a 256 -c SHA256SUMS.txt
```

Confirm the output ends with **`OK`** (for example, `Captionary-v1.0.6-arm64.dmg: OK`). Do not open the installer if it says `FAILED`.

> **Note:** A matching SHA-256 checksum confirms **download integrity** (the file matches what GitHub Actions built). It does **not** mean the app is notarized by Apple.

### 3. Install Captionary

1. Double-click **`Captionary-v1.0.6-arm64.dmg`** in your **Downloads** folder.
2. In the window that opens, **drag `Captionary.app` onto the `Applications` folder shortcut**.
   - *(No admin password? You can copy it into `~/Applications` instead.)*
3. Right-click the mounted **Captionary** disk icon on your Desktop or in Finder's sidebar and select **Eject**.
4. Open **Applications** in Finder and double-click **Captionary**.

### 4. First launch & macOS Gatekeeper warning

Because Captionary is free and open source (**no paid Apple Developer membership**), release builds are **ad-hoc signed** and **not notarized by Apple**.

When you open Captionary for the first time, macOS may display a warning that it cannot verify the developer or that the app is not from an identified developer. If that happens:

1. Click **Done** (or **OK**) on the dialog.
2. Open **System Settings → Privacy & Security**.
3. Scroll down to the **Security** section and find the message about **Captionary**.
4. Click **Open Anyway**, then confirm when prompted (you may be asked for your Mac login password or Touch ID).
5. You only need to do this once per version.

Captionary never disables Gatekeeper, strips quarantine attributes automatically, or modifies macOS security settings. See Apple's official guide for more details: [Open apps safely on your Mac](https://support.apple.com/en-us/102445).

> Prefer not to run an unnotarized download? You can compile it locally in two commands — see [Build from Source](#build-from-source) below.

### 5. First-time setup

1. When Captionary opens, click **Choose Screenshot Folder…** (or the blue **Add Folder** button on **Overview**) and select a local folder.
   - Existing screenshots in that folder are recorded as a baseline and **keep their current names**.
2. *(Optional)* To auto-rename new macOS screenshots as you take them, press **Shift–Command–5**, click **Options → Save to → Other Location**, and pick that same folder.
3. Make sure **Auto-Rename** is toggled on for that folder chip.

### Updating & Uninstalling

- **Update from the app** by choosing **Check for Updates** in the sidebar, then **Update & Restart** or **Later**. Finish pending jobs and edits first. Captionary verifies the signed feed and installer, installs the new version, and reopens your library.
- **Upgrading from v1.0.5 or earlier?** Install the first version with Sparkle [manually](INSTALLATION.md#updating-captionary) once. Older versions can only open the disk image.
- **Uninstall:** Quit Captionary and drag **Captionary.app** from **Applications** to the **Trash**. Your screenshots are never deleted. *(Optional: remove `~/Library/Containers/com.soumen.Captionary` to clear saved preferences and the search index.)*

For full troubleshooting, provenance attestation verification (`gh attestation verify`), and known limitations, see **[INSTALLATION.md](INSTALLATION.md)**.

## Build from Source

Requires **Apple Silicon**, **macOS 27**, and **Xcode Command Line Tools** with Swift 6.4 (no Xcode IDE required).

SwiftPM downloads the pinned Sparkle binary on the first build and verifies its checksum.

```sh
git clone https://github.com/TheSoumenMondal/captionary.git
cd captionary
make build
make run
```

| Command | Description |
| --- | --- |
| `make build` | Builds, bundles, ad-hoc signs, and verifies `.build/debug/Captionary.app` |
| `make run` | Builds and opens the debug `.app` via Launch Services |
| `make test` | Runs the standalone `CaptionaryTests` executable |
| `python3 scripts/test-update.py` | Exercises a signed update and relaunch using disposable sandboxed builds. Use `--tamper feed` or `--tamper dmg` to test rejection. |
| `make release` | Produces, signs, and verifies `.build/release/Captionary.app` |
| `make dmg` | Builds release `.app`, packages `dist/Captionary-v<version>-arm64.dmg`, and writes `dist/SHA256SUMS.txt` |
| `make verify` | Re-verifies `dist/SHA256SUMS.txt` and `hdiutil verify` on the DMG |
| `make clean` | Removes SwiftPM build artifacts and `dist/` (sandbox library is preserved) |

VS Code users with the official Swift extension can use `.vscode/tasks.json` (**Build / Run / Test Captionary**) and **Debug Captionary** (`F5`). Always launch the bundled `.app`, not the bare executable.

### Stable Local Signing (Optional)

Ad-hoc signatures can change between rebuilds and reset folder permissions. To keep access persistent for your own local builds:

1. Open **Keychain Access → Certificate Assistant → Create a Certificate…**
2. Name it `Captionary Local`, set **Identity Type** to **Self Signed Root**, and **Certificate Type** to **Code Signing**.
3. Build with:

```sh
export SIGN_IDENTITY="Captionary Local"
make release
```

Verify available signing identities with `security find-identity -v -p codesigning`.

## Publishing a Release

GitHub Actions (`.github/workflows/release.yml`) automatically builds, tests, ad-hoc signs, packages the DMG, verifies integrity, generates SHA-256 checksums, attaches build provenance attestations, and publishes a GitHub Release on every version tag:

1. Set `CFBundleShortVersionString` to the tag without its leading `v` and **increment** `CFBundleVersion` in `Resources/Info.plist`. Sparkle compares build numbers.
2. Commit and push to `main`.
3. Tag and push:

```sh
git tag v1.0.6
git push origin v1.0.6
```

You can also run the workflow manually via **Actions → Release macOS App → Run workflow** (`workflow_dispatch`) to dry-run the build without publishing.

### Update signing

The workflow uses the encrypted repository secret `CAPTIONARY_SPARKLE_KEY` to sign the DMG and `appcast.xml`. The matching public key is in `SUPublicEDKey`. The feed is served from the latest stable GitHub release. Keep the private key out of Git and retain a secure backup. Changing it without a migration will prevent older installations from verifying updates.

To verify locally, run `make dmg` then `bash scripts/appcast.sh` on a Mac with the signing key in Keychain under the Sparkle account `com.soumen.Captionary`. The script checks the DMG signature against the public key and verifies the signed feed. Sparkle signing is separate from Apple notarization.

## Project Structure

```text
captionary/
├── .github/workflows/
│   └── release.yml               # Automated test, sign, DMG, attest & release workflow
├── Package.swift                 # SwiftPM manifest (Swift 6.4, macOS 27)
├── Makefile                      # build, run, test, release, dmg, verify, clean
├── INSTALLATION.md               # End-user installation & Gatekeeper guide
├── .vscode/
│   ├── tasks.json                # VS Code build/run/test tasks
│   └── launch.json               # Bundle debugger configuration
├── Resources/
│   ├── AppIcon.icns              # macOS app icon bundle
│   ├── AppIcon.png               # 1024px app icon artwork
│   ├── Captionary.entitlements   # App Sandbox & user-selected file access
│   └── Info.plist                # Bundle metadata & Finder Service
├── scripts/
│   ├── appcast.sh                # Signs the DMG and generates the signed Sparkle feed
│   ├── test-update.py            # Isolated update, relaunch and signature tests
│   ├── bundle.sh                 # Builds, validates, and signs Captionary.app
│   ├── package-dmg.sh            # Packages and verifies DMG + SHA256SUMS.txt
│   ├── Icon.swift                # Generates AppIcon assets with AppKit
│   ├── Probe.swift               # Phase 0 toolchain & model probe
│   └── smoke.sh                  # On-device end-to-end integration test
└── Sources/
    ├── CaptionaryCore/           # Core logic (zero UI dependencies)
    │   ├── FolderAccess.swift    # Security-scoped bookmarks & file access
    │   ├── Library.swift         # SQLite FTS5 store, search & privacy filter
    │   ├── Naming.swift          # Filename sanitization & formatting rules
    │   ├── Pipeline.swift        # Vision OCR, SystemLanguageModel & retries
    │   └── Watcher.swift         # FSEvents monitor & processing queue
    ├── CaptionaryApp/            # Native SwiftUI macOS interface
    │   ├── App.swift             # App entry, scenes, window bounds & navigation
    │   ├── Batch.swift           # Bulk rename preview & Finder Service
    │   ├── Browser.swift         # Grid/list views, Quick Look & actions
    │   ├── Jobs.swift            # Animated progress bar & job controls
    │   ├── Model.swift           # Observable app state & orchestration
    │   ├── Preferences.swift     # Settings, onboarding & MenuBarExtra
    │   ├── Search.swift          # Advanced search, Review & Collections
    │   ├── Smoke.swift           # Debug-only integration harness
    │   └── Workspace.swift       # Sidebar, folder chips & shared components
    └── CaptionaryTests/
        └── main.swift            # Standalone test suite (no XCTest)
```

## Privacy and Safety

- **No network access:** Entitlements include only `app-sandbox`, `files.user-selected.read-write`, and `files.bookmarks.app-scope`.
- **On-device storage:** Preferences and security-scoped bookmarks live in sandbox defaults; the SQLite index lives under the container's `Library/Application Support/Captionary` directory. Images are never copied into the library or re-saved.
- **Content protection:** Vision and the model operate on downscaled in-memory copies. A deterministic filter keeps passwords, OTPs, API keys, payment cards, and government IDs out of filenames and the search index. Keep highly sensitive material outside watched folders.
- **Non-destructive actions:** Removing a folder or clearing history never deletes files. **Delete** always asks for confirmation and moves files to the Trash.

## Testing

```sh
make test
```

`CaptionaryTests` covers filename sanitization, collision handling, file identity across external renames, sensitive-data filtering, blank-image fallback, Vision OCR, and ranked FTS5 search using temporary files and a mock model.

For a full on-device integration run with ten synthetic screenshots (requires an available local model):

```sh
bash scripts/smoke.sh
```

To regenerate the app icon:

```sh
mkdir -p .build/AppIcon.iconset
swift scripts/Icon.swift
iconutil -c icns .build/AppIcon.iconset -o Resources/AppIcon.icns
```
