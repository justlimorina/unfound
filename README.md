# Unfound

> A fast, native macOS file manager built to rival Finder — combining macOS native performance & dark aesthetics with GNOME Nautilus and Windows Explorer ergonomics.

## Features

- **Editable Address Bar**: Click the empty space on the breadcrumb bar or press `Cmd + L` / `Ctrl + L` to type or paste any POSIX path (`~`, `..`, Tab autocomplete, one-click Copy Path).
- **Real Cut / Copy / Paste**: `Cmd + X` dims cut files and `Cmd + V` actually moves them (with full `NSPasteboard` interoperability).
- **Windows / Linux Standard Shortcuts (Fully Customizable)**:
  - `Enter` — Open file or enter folder
  - `F2` — Inline rename (auto-selects filename stem without extension)
  - `Delete` / `Backspace` — Move selected items to Trash (`Shift + Delete` permanently deletes)
  - `Space` — Native macOS Quick Look preview
  - `Cmd + L` / `Ctrl + L` — Edit address bar
  - `Ctrl + H` / `Cmd + Shift + .` — Toggle hidden dotfiles
  - `Alt + Up` / `Cmd + Up` — Go to parent directory
  - `Alt + Left` / `Alt + Right` — Back / Forward
  - `Cmd + Shift + N` — Create new folder
  - `Cmd + T` / `Cmd + W` — Multi-tab browsing
  - Every shortcut can be remapped inside **Settings → Shortcuts** (`Cmd + ,`).
- **Native Dark Mode**: Defaults to crisp native macOS Dark appearance (configurable to Dark / Light / System).
- **Folders Always First**, **List & Grid Views**, **Open in Terminal**, **New Empty File**, **Open With…**, **Mounted Volumes with Eject**, and **Live Directory Watching**.

## Build, Package & Release

Requires macOS 14+ and Xcode Command Line Tools (`swift` 6.0+). No full Xcode IDE required.

```bash
# 1. Run unit tests
swift test

# 2. Build release .app + styled Retina .dmg + SHA256SUMS.txt
./scripts/bundle.sh

# Optional: build a Universal binary (Apple Silicon + Intel) for GitHub releases
VERSION=0.1.0 UNIVERSAL=1 ./scripts/bundle.sh

# Optional: re-create only the styled DMG from an existing dist/Unfound.app
VERSION=0.1.0 ./scripts/create_dmg.sh

# 3. Launch Unfound locally
open dist/Unfound.app
```

### Automated GitHub Releases

Push a semantic version tag and GitHub Actions (`.github/workflows/release.yml`) will automatically run `swift test`, build a Universal (`arm64` + `x86_64`) `Unfound-<version>-universal.dmg` with `SHA256SUMS.txt`, and publish a GitHub Release:

```bash
git tag v0.1.0
git push origin v0.1.0
```

> **Note for downloaded GitHub releases**: Because Unfound is currently ad-hoc signed rather than notarized with a paid Apple Developer account, run `xattr -cr /Applications/Unfound.app` once if Gatekeeper warns on first launch.

## License

MIT
