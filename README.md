<p align="center">
  <img src="Resources/AppIcon.png" width="128" alt="Captionary app icon">
</p>

<h1 align="center">Captionary</h1>

<p align="center">
  Offline screenshot namer and searchable library for macOS, powered by Apple Intelligence and Vision.
</p>

<p align="center">
  <a href="https://github.com/TheSoumenMondal/captionary/releases/latest"><strong>Download Latest Release</strong></a>
  ·
  <a href="INSTALLATION.md">Installation Guide</a>
  ·
  macOS 27 · Apple Silicon (`arm64`) · 100% Offline
</p>

---

Captionary watches your screenshot folders, uses Apple's on-device `SystemLanguageModel` and Vision to understand each capture, renames files cleanly, and indexes their text and descriptions in SQLite FTS5—with zero third-party packages, zero network entitlements, and no cloud uploads.

## Features

- **Whole-image AI naming:** Uses the on-device `SystemLanguageModel` with Vision OCR context across the entire image to propose concise titles. Uniform or blank images safely fall back to orientation and capture time (for example, `landscape-09h-42m-30s.png`).
- **Per-folder Auto-Rename:** Watch multiple folders with compact chips and independent Auto-Rename switches. Existing files keep their names when you add a folder.
- **Full-text search:** SQLite FTS5 indexes recognized text, AI descriptions, tags, and filenames with highlighted snippets, filters, and saved searches. Index existing images without renaming them.
- **Bulk & Finder renaming:** Drag and drop images/folders, press `⌘I`, multi-select in the library, or use **Finder → Services → Rename Photos with Captionary** to preview and apply names across folders. Supports PNG, JPEG, HEIC, TIFF, GIF, and WebP.
- **Native macOS workspace:** Compact grid and list views, Quick Look preview (`Space` / double-click), arrow-key navigation, **Needs Review**, **Collections**, menu bar controls, and an animated bottom-left progress indicator.
- **Privacy & file safety:** App-sandboxed with security-scoped bookmarks, exclusive renames (never overwrites), extended-attribute loop protection, Undo to original filenames, Move to Trash with confirmation, and deterministic filtering for credentials, payment cards, and IDs.

## Supported Platforms

| Platform | Support |
| --- | --- |
| **macOS** | **27.0 or later** |
| **CPU architecture** | **Apple Silicon (`arm64`) only** (Intel `x86_64` is not supported because Apple Intelligence / macOS 27 require Apple Silicon) |
| **Apple Intelligence** | Required (on-device model must be downloaded) |

## Installation

See **[INSTALLATION.md](INSTALLATION.md)** for the full non-technical guide covering installation, checksum verification, Gatekeeper, upgrading, uninstalling, and troubleshooting.

**Quick steps:**

1. Download `Captionary-vX.Y.Z-arm64.dmg` and `SHA256SUMS.txt` from [GitHub Releases](https://github.com/TheSoumenMondal/captionary/releases/latest).
2. Verify download integrity:
   ```sh
   cd ~/Downloads && shasum -a 256 -c SHA256SUMS.txt
   ```
3. Open the DMG, drag **Captionary.app** to **Applications**, eject the disk image, and launch Captionary.
4. Click **Choose Screenshot Folder…** (or the blue **Add Folder** button on Overview). Existing screenshots are recorded as a baseline and left untouched.
5. *(Optional)* Press **Shift–Command–5 → Options → Save to → Other Location** and pick that folder so new screenshots are processed automatically.

### Security & Gatekeeper Notice

Captionary is free and open source, distributed **without a paid Apple Developer membership**. Release binaries are **ad-hoc signed** and **not notarized by Apple**.

- **SHA-256 verification** confirms download integrity (the file matches the published artifact). It does **not** prove Apple-verified developer identity.
- macOS Gatekeeper may display an unverified developer warning on first launch. Captionary never disables Gatekeeper or strips quarantine attributes automatically.
- Review Apple's official guide: [Open apps safely on your Mac](https://support.apple.com/en-us/102445).
- Prefer not to run an unnotarized binary? [Build from source](#build-from-source) below.

## Build from Source

Requires **Apple Silicon**, **macOS 27**, and **Xcode Command Line Tools** with Swift 6.4 (no Xcode IDE required).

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

1. Update `CFBundleShortVersionString` and `CFBundleVersion` in `Resources/Info.plist` (must match the tag).
2. Commit and push to `main`.
3. Tag and push:

```sh
git tag v1.0.2
git push origin v1.0.2
```

You can also run the workflow manually via **Actions → Release macOS App → Run workflow** (`workflow_dispatch`) to dry-run the build without publishing.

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
