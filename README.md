<p align="center">
  <img src="Resources/AppIcon.png" width="128" alt="Captionary app icon">
</p>

<h1 align="center">Captionary</h1>

<p align="center">
  Offline screenshot namer and searchable library for macOS, powered by Apple Intelligence and Vision.
</p>

<p align="center">
  <a href="https://github.com/TheSoumenMondal/captionary/releases/latest/download/Captionary.zip"><strong>Download Captionary.zip (v1.0.0)</strong></a>
  ·
  <a href="https://github.com/TheSoumenMondal/captionary/releases/latest">Release Notes</a>
  ·
  macOS 27 · Apple Silicon · 100% Offline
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

## Requirements

- Mac with **Apple silicon** running **macOS 27**
- **Apple Intelligence** enabled with the on-device model downloaded
- **Xcode Command Line Tools** with Swift 6.4 (no Xcode IDE required)

Verify your toolchain:

```sh
xcode-select -p
swift --version
xcrun --show-sdk-version
```

## Quick Start

1. Download [Captionary.zip](https://github.com/TheSoumenMondal/captionary/releases/latest/download/Captionary.zip), unzip it, and move `Captionary.app` to `/Applications` (or `~/Applications`).
2. Launch **Captionary** and click **Choose Screenshot Folder…** (or click the blue **Add Folder** button on Overview). Existing screenshots are recorded as a baseline and left untouched.
3. Press **Shift–Command–5**, open **Options → Save to → Other Location**, and pick the same folder so new screenshots are processed automatically.

> Because the release build is ad hoc signed (not notarized), macOS Gatekeeper may ask you to allow it on first launch via **System Settings → Privacy & Security → Open Anyway**, or you can build and sign it locally below.

## Build and Run

```sh
git clone https://github.com/TheSoumenMondal/captionary.git
cd captionary
make build
make run
```

| Command | Description |
| --- | --- |
| `make build` | Builds, bundles, signs, and verifies `.build/debug/Captionary.app` |
| `make run` | Builds and opens the debug `.app` via Launch Services |
| `make test` | Runs the standalone `CaptionaryTests` executable |
| `make release` | Produces and signs `.build/release/Captionary.app` |
| `make clean` | Removes SwiftPM build artifacts (sandbox library is preserved) |

VS Code users with the official Swift extension can use `.vscode/tasks.json` (**Build / Run / Test Captionary**) and **Debug Captionary** (`F5`). Always launch the bundled `.app`, not the bare executable.

### Stable Local Signing (Optional)

Ad hoc signatures can change between rebuilds and reset folder permissions. To keep access persistent:

1. Open **Keychain Access → Certificate Assistant → Create a Certificate…**
2. Name it `Captionary Local`, set **Identity Type** to **Self Signed Root**, and **Certificate Type** to **Code Signing**.
3. Build with:

```sh
export SIGN_IDENTITY="Captionary Local"
make release
```

Verify available signing identities with `security find-identity -v -p codesigning`.

## Project Structure

```text
captionary/
├── Package.swift                 # SwiftPM manifest (Swift 6.4, macOS 27)
├── Makefile                      # build, run, test, release, clean
├── .vscode/
│   ├── tasks.json                # VS Code build/run/test tasks
│   └── launch.json               # Bundle debugger configuration
├── Resources/
│   ├── AppIcon.icns              # macOS app icon bundle
│   ├── AppIcon.png               # 1024px app icon artwork
│   ├── Captionary.entitlements   # App Sandbox & user-selected file access
│   └── Info.plist                # Bundle metadata & Finder Service
├── scripts/
│   ├── bundle.sh                 # Assembles and signs Captionary.app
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
    │   ├── App.swift             # App entry, scenes, commands & navigation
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
