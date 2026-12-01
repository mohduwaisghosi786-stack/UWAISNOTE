# UWAISNOTE

> **Native Omarchy Quattro Shell Plugin** (`QML / QtQuick / Quickshell`) — a super-fast, zero-overhead overlay notepad right in your Omarchy top bar, built for fullscreen OMR sheet, PAN card, and system-wide data entry.

[![GitHub Pages](https://img.shields.io/badge/GitHub%20Pages-Live%20Site-38bdf8?style=flat-square)](https://mohduwaisghosi786-stack.github.io/UWAISNOTE/)
[![Omarchy Quattro](https://img.shields.io/badge/Omarchy-Quattro%20Plugin-34d399?style=flat-square)](https://plugins.omarchy.org/)
[![License: MIT](https://img.shields.io/badge/License-MIT-94a3b8?style=flat-square)](LICENSE)

---

## Why UWAISNOTE?

When filling **OMR sheets, PAN card details, or repetitive web forms** in **fullscreen Chrome or any app on Omarchy**, opening a separate window breaks your workflow.

**UWAISNOTE** runs natively inside Omarchy's own `omarchy-shell` process (using `Quickshell` + `KeyboardPanel` on Wayland `WlrLayer.Overlay`):
- **System-Wide Across All Apps:** Works over Chrome, fullscreen browsers, terminals, PDFs, or desktop — not limited to a single browser!
- **Top Bar Icon + Conflict-Free Shortcut (`SUPER + N`):** Click the notepad icon (`󰠮`) in your Omarchy top bar or press `SUPER + N` (verified conflict-free against Omarchy's default & user Hyprland bindings).
- **Auto-Hide on Outside Click:** Click anywhere outside onto your form (or press `Esc`) and UWAISNOTE automatically closes & flushes auto-save.

---

## Features

- **Windows-Style Left-Margin Selection (`↗`):** Hovering over the left line-number gutter illuminates the row with a `↗` selection indicator. Single-click selects the entire line; drag selects multiple consecutive lines; double-click copies instantly.
- **⚡ Quick-Copy & Auto-Hide Mode:** Toggle `⚡ Quick` (or right-click the top bar icon) so a single click on any line's margin selects it, copies it via `wl-copy`, and automatically closes the overlay — ready for instant `Ctrl+V`.
- **Multi-Tab Workspace:** Add tabs (`+`), double-click a tab to rename (`PAN Card`, `OMR Batch`), close safely with inline confirmation if non-empty.
- **Instant Atomic Auto-Save:** Saves via `Quickshell.Io.FileView` (`atomicWrites: true`) to `~/.local/state/uwaisnote/notes.json` (150 ms debounce + immediate flush on close/switch).
- **Save `.txt` (`Ctrl+S`):** Exports the active tab cleanly into `~/Documents/UWAISNOTE/<tab-name>.txt`.
- **OMR / PAN Helpers:** `Ctrl+F` inline Find bar (`↑` / `↓` / `Aa` Match Case), `AA` Case Tools (`UPPERCASE`, `lowercase`, `Title Case`, `Trim Spaces`), `Wrap` toggle, `A-` / `A+` font size, and live `Sel` character counter (handy for 10-char PAN verification).
- **Live Omarchy Theme & Translations:** Automatically follows your active Omarchy theme colors, corner radius, animation timings, and language (`i18n/en.json`).

---

## Install on Omarchy (1 Command)

```bash
omarchy plugin add https://github.com/mohduwaisghosi786-stack/UWAISNOTE --enable
```

### Optional Conflict-Free Global Shortcut (`SUPER + N`)

Add to `~/.config/hypr/bindings.lua` and run `hyprctl reload`:

```lua
o.bind("SUPER + N", "UWAISNOTE", { panel = "uwais.uwaisnote" })
```

---

## Plugin Metadata & Validation

- **Plugin ID:** `uwais.uwaisnote`
- **Kind:** `bar-widget` (`UwaisBarWidget.qml` + `UwaisPanel.qml`)
- **Validate:** `omarchy plugin validate .`
- **Run Unit Tests:** `node tests/note_engine.test.js`

---

## Keyboard Shortcuts

| Shortcut / Action | Description |
|---|---|
| `SUPER + N` (or Top Bar `󰠮`) | Toggle UWAISNOTE overlay anywhere on Hyprland |
| `Left Margin Click` | Select entire line (`↗`) |
| `Left Margin Drag` | Select multiple consecutive full lines |
| `Left Margin Double-Click` | Select & copy line via `wl-copy` |
| `Click Outside` / `Esc` | Auto-hide overlay & flush auto-save |
| `Ctrl + S` | Save active tab as `.txt` (`~/Documents/UWAISNOTE/`) |
| `Ctrl + F` | Open inline Find bar |
| `Double-Click Tab` | Rename tab inline |

---

## License

MIT License — see [LICENSE](LICENSE).
