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

## Build & Run

Requires macOS 14+ and Xcode Command Line Tools (`swift` 6.0+). No full Xcode IDE required.

```bash
# Run unit tests
swift test

# Build release .app bundle and .dmg installer
./scripts/bundle.sh

# Launch Unfound
open dist/Unfound.app
```

> **Note for downloaded GitHub releases**: Because Unfound is currently ad-hoc signed rather than notarized with a paid Apple Developer account, run `xattr -cr /Applications/Unfound.app` once if Gatekeeper warns on first launch.

## License

MIT
