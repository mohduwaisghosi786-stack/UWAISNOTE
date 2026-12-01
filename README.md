# UWAISNOTE

> **Native Omarchy Quattro Shell Plugin** (`QML / QtQuick / Quickshell`) — an **Always-On-Top, Click-Through, Translucent Frosted-Glass Overlay Notepad** with live Omarchy theming, Wayland Drag-and-Drop into browsers, mouse Copy/Cut/Paste/Delete, and Windows-style `↗` line-margin selection.

[![GitHub Pages](https://img.shields.io/badge/GitHub%20Pages-Live%20Site-38bdf8?style=flat-square)](https://mohduwaisghosi786-stack.github.io/UWAISNOTE/)
[![Omarchy Quattro](https://img.shields.io/badge/Omarchy-Quattro%20Plugin-34d399?style=flat-square)](https://plugins.omarchy.org/)
[![License: MIT](https://img.shields.io/badge/License-MIT-94a3b8?style=flat-square)](LICENSE)

---

## Why UWAISNOTE?

When filling **OMR sheets, PAN card details, or web forms** in **Chrome or any app on Omarchy**, you want your notes **visible on top while you keep clicking and typing in the browser underneath** — without disappearing until you toggle it off yourself.

**UWAISNOTE** runs natively inside Omarchy's `omarchy-shell` process using a custom Wayland `PanelWindow` (`WlrLayer.Overlay`) with a **`Region` click-through mask**:
- **Always-On-Top & Click-Through:** Click, scroll, type, or paste in Chrome or any app while UWAISNOTE stays floating transparently above!
- **Toggle Only via `SUPER + N` or Top Bar Icon (`󰠮`):** Never vanishes when clicking outside or copying — stays open until you press `SUPER + N` (conflict-free Hyprland binding) or click `󰠮` / `✕`.
- **Translucent Glass + 100% Solid Text:** Default `30%` frosted glass (`◐ 22% / 30% / 48% / 72% / 90%` stepper) while text, icons, and borders stay 100% crisp and follow your active Omarchy theme live!

---

## Features

- **Drag & Drop Directly Into Any Browser (`⠿ Drag`):** Drag selected text or the current line straight from UWAISNOTE into any Chrome/Firefox `<input>` or `<textarea>` via native Wayland `text/plain` DnD.
- **Full Mouse Edit Bar & Context Menu:**
  - Color-coded **`Copy`** (cyan), **`Cut`** (amber), **`Paste`** (emerald via `wl-paste`), **`Del`** (red) buttons.
  - **Middle-Click** anywhere in the editor to paste at the pointer; **Right-Click** for a full floating context menu.
- **12+ Smooth Micro-Animations:** Open/close scale & slide, color-coded border flash + top sweep bar on Copy/Cut/Paste/Delete/Save, animated toast pills, active tab underline, gutter `↗` hover slide, glass opacity crossfade, and `Saved ✓` pulse (all respecting `omarchy toggle animations`).
- **Windows-Style Left-Margin Selection (`↗`):** Hover the left line-number gutter for `↗`; click to select the whole line, drag for multi-line selection, double-click to copy, or toggle `⚡ Quick` for single-click copy.
- **Draggable & Resizable:** Drag the `⠿ UWAISNOTE` header anywhere on screen and resize from the `◢` bottom-right grip (geometry auto-saved).
- **Multi-Tab, Atomic Auto-Save & `.txt` Export:** `+` new tab, double-click tab to rename, `Ctrl+S` export to `~/Documents/UWAISNOTE/`, `Ctrl+F` Find, `AA` Case tools (`UPPERCASE`, `lowercase`, `Title Case`, `Trim`), `Wrap`, `A-`/`A+`, and `Sel` char count.

---

## Install on Omarchy (1 Command)

```bash
omarchy plugin add https://github.com/mohduwaisghosi786-stack/UWAISNOTE --enable
```

Add the conflict-free global hotkey to `~/.config/hypr/bindings.lua` and run `hyprctl reload`:

```lua
o.bind("SUPER + N", "UWAISNOTE", { panel = "uwais.uwaisnote" })
```

---

## Validation & Tests

```bash
omarchy plugin validate .
node tests/note_engine.test.js
```

---

## License

MIT License — see [LICENSE](LICENSE).
