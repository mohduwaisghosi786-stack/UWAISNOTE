# UWAISNOTE

> **Super-light, zero-idle-RAM fullscreen overlay notepad extension for Chromium & Omarchy (Arch Linux)** — powered by **Rust WebAssembly** + **Pure Vanilla JS/CSS**.

[![GitHub Pages](https://img.shields.io/badge/GitHub%20Pages-Live%20Site-38bdf8?style=flat-square)](https://mohduwaisghosi786-stack.github.io/UWAISNOTE/)
[![License: MIT](https://img.shields.io/badge/License-MIT-34d399?style=flat-square)](LICENSE)

---

## Why UWAISNOTE?

When filling **OMR sheets, PAN card details, or repetitive web forms** in a **fullscreen (`F11`) browser**, switching to a side-by-side OS Notepad window breaks your flow.

**UWAISNOTE** opens as an **in-page overlay** directly over your webpage (no separate OS/Hyprland window):
- Press **`Alt+N`** (or click the toolbar icon) to open it anywhere — even in `F11` fullscreen.
- Click anywhere outside on your form (or press `Esc`) and it **automatically hides**, flushing auto-save immediately.
- Press `Alt+N` again and it comes right back with all tabs and notes preserved.

---

## Features

- **Windows-Style Left-Margin Selection (`↗` Flipped Arrow Cursor):** Hovering the left line-number gutter flips your mouse cursor into a right-tilted arrow (`↗`). Click once to select the whole line, drag to select multiple lines, or double-click to copy instantly.
- **⚡ Quick-Copy & Auto-Hide Mode:** Optional one-click mode where clicking any line's margin selects it, copies to clipboard, and hides the overlay so you can immediately press `Ctrl+V`.
- **📌 Pin Toggle:** Keep the overlay temporarily open while typing into the form below.
- **Multi-Tab Workspace:** Add tabs (`+`), double-click to rename (e.g. `PAN Card`, `OMR Batch`), close safely (`×`).
- **Auto-Save (`chrome.storage.local`):** Debounced (`150 ms`) save + immediate flush on blur, hide, and tab switch — persists across tabs and browser restarts.
- **Save & Open `.txt` (`Ctrl+S`):** Export active tab as `<tab-name>.txt` or import an existing `.txt` file.
- **OMR / PAN Helpers:** `Ctrl+F` inline Find bar, `AA` Case Transform (`UPPERCASE`, `lowercase`, `Title Case`, `Trim Spaces`), `Word Wrap`, `A-/A+` Font Size, **Omarchy Dark / Light** theme, live `Sel` character counter, and optional corner pill (`● Pill`).
- **Zero-Idle-RAM Design:** Uses `activeTab` + on-demand `chrome.scripting` injection and a sleeping MV3 Service Worker. Unused tabs take **0 bytes of extra RAM**.
- **Rust WebAssembly Core (`rust-core/`):** Compiles to `~21 KB` `uwaisnote_core.wasm` for fast UTF-16 line indexing, search, and text transforms (with automatic pure-JS fallback on strict-CSP pages).

---

## Install on Omarchy / Arch Linux & Chromium

```bash
git clone https://github.com/mohduwaisghosi786-stack/UWAISNOTE.git
cd UWAISNOTE
./install-omarchy.sh
```

Then load it once in Chromium:
1. Open `chrome://extensions`
2. Turn **Developer mode** ON
3. Click **Load unpacked** and select **`~/.local/share/uwaisnote`**

Done! UWAISNOTE remains installed permanently across restarts. Press **`Alt+N`** to toggle anytime.

---

## Build & Test from Source

```bash
# 1. Run Rust unit tests & build WebAssembly core (~21 KB)
cd rust-core
cargo test
cargo build --target wasm32-unknown-unknown --release
cp target/wasm32-unknown-unknown/release/uwaisnote_core.wasm ../extension/wasm/uwaisnote_core.wasm

# 2. Run Node integration tests (WASM + JS bridge + Notepad helpers)
cd ..
node tests/uwaisnote.test.js
```

---

## Keyboard Shortcuts

| Shortcut | Action |
|---|---|
| `Alt + N` | Toggle UWAISNOTE overlay (customizable at `chrome://extensions/shortcuts`) |
| `Left Margin Click` | Select entire line (`↗` cursor) |
| `Left Margin Drag` | Select multiple full lines |
| `Left Margin Double-Click` | Copy line immediately |
| `Ctrl + S` | Save active tab as `.txt` |
| `Ctrl + F` | Open inline Find bar |
| `Esc` / Outside Click | Auto-hide overlay (unless pinned with `📌`) |

---

## License

MIT License — see [LICENSE](LICENSE).
