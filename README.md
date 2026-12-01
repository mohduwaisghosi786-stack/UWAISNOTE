# UWAISNOTE

> **Native Omarchy Quattro Shell Plugin** (`QML / QtQuick / Quickshell`) — an **Always-On-Top, Click-Through, Translucent Frosted-Glass Overlay Notepad** with **Two-Way Wayland Drag & Drop**, **Hindi/Devanagari & Urdu shaping**, **Middle-Click Primary Paste**, and **12+ color-coded animations**.

[![GitHub Pages](https://img.shields.io/badge/GitHub%20Pages-Live%20Site-38bdf8?style=flat-square)](https://mohduwaisghosi786-stack.github.io/UWAISNOTE/)
[![Omarchy Quattro](https://img.shields.io/badge/Omarchy-Quattro%20Plugin-34d399?style=flat-square)](https://plugins.omarchy.org/)
[![License: MIT](https://img.shields.io/badge/License-MIT-94a3b8?style=flat-square)](LICENSE)

---

## Why UWAISNOTE?

Built for **OMR sheets, PAN card entry, Hindi/English form filling, and rapid data workflows** on **Omarchy (Arch Linux + Hyprland)**:
- **Always-On-Top & Click-Through:** Uses a custom `PanelWindow` (`WlrLayer.Overlay`) with a Wayland `Region` mask — work, scroll, click, and paste in Chrome or any terminal underneath while UWAISNOTE floats above.
- **Toggle & Smart Close:** Open/close anytime with **`SUPER + N`** or the top-bar icon (**`󰠮`**), and close cleanly with **`Esc`** (or **`SUPER + Q` / `SUPER + W`** via smart Hyprland binding). Clicking outside never dismisses it!
- **Ultra-Light Footprint:** Runs inside the existing `omarchy-shell` process (**0 extra processes**, ~19 MB Wayland surface delta only while open).

---

## Key Features

- **Two-Way Wayland Drag & Drop:**
  - **UWAISNOTE → Browser/App:** Highlight any word/line and drag directly from the selection (or from `⠿ Drag`) into Chrome or any input box.
  - **Browser/Terminal → UWAISNOTE:** Drag selected text or URLs straight from Chrome, Firefox, or Terminal and drop them anywhere inside UWAISNOTE!
- **Middle-Click Primary Selection Paste:** Select text anywhere in Terminal or Chrome (no `Ctrl+C` needed!) and **Middle-Click** inside UWAISNOTE to paste via `wl-paste -p`.
- **Crisp Hindi / Devanagari & Urdu Support:** Uses `QtRendering` HarfBuzz OpenType shaping with `Noto Sans Devanagari` / `Noto Sans Arabic` (`अ/A Sans` ↔ `Mono` toggle in status bar).
- **Windows-Style Left-Margin Selection (`↗`):** Click line numbers to select whole line, drag for multi-line, double-click to copy, or use `⚡ Quick` / `⏭ Next` line stepper.
- **Color-Coded Mouse Edit Bar & Animations:** `Undo (↶)`, `Redo (↷)`, `Copy (❐)`, `Cut (✂)`, `Paste (📋)`, `Del (✕)`, `All`, `Next (⏭)` + Right-Click context menu (`Clear Tab`, `UPPERCASE`, etc.) with distinct shimmer sweeps, pulses, and toast animations.
- **Live Glass Opacity & Omarchy Theme Sync:** `◐ 22% / 30% / 48% / 72% / 90%` frosted glass (text stays 100% solid) synced live to every Omarchy theme.
- **Multi-Tab, Word/Char Count & Auto-Save:** Live `Ln:Col · Lines · Words · Chars · Sel` status bar, `Ctrl+S` `.txt` export to `~/Documents/UWAISNOTE/`, and atomic JSON auto-save (`~/.local/state/uwaisnote/notes.json`).

---

## Shortcuts

| Shortcut | Action |
|---|---|
| `SUPER + N` / Bar Icon `󰠮` | Toggle UWAISNOTE overlay |
| `Esc` (or smart `SUPER + Q` / `W`) | Close UWAISNOTE |
| `Ctrl + Z` / `Ctrl + R` | Undo / Redo |
| `Ctrl + D` / `Ctrl + A` | Delete line or selection / Select All |
| `Ctrl + +` / `Ctrl + -` / `Ctrl + 0` | Increase / Decrease / Reset font size |
| `Ctrl + S` / `Ctrl + F` | Save active tab as `.txt` / Find bar |
| `Middle-Click` | Paste Wayland Primary Selection (`wl-paste -p`) |

---

## Install on Omarchy

```bash
omarchy plugin add https://github.com/mohduwaisghosi786-stack/UWAISNOTE --enable
```

Add to `~/.config/hypr/bindings.lua` and run `hyprctl reload`:

```lua
o.bind("SUPER + N", "UWAISNOTE", { panel = "uwais.uwaisnote" })
local uwais_smart_close = 'if [ "$(omarchy-shell uwais.uwaisnote isOpen 2>/dev/null)" = "true" ]; then omarchy-shell uwais.uwaisnote close; else hyprctl dispatch killactive; fi'
o.rebind("SUPER + Q", "Close window / UWAISNOTE", uwais_smart_close)
o.rebind("SUPER + W", "Close window / UWAISNOTE", uwais_smart_close)
```

---

## License

MIT License — see [LICENSE](LICENSE).
