#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
INSTALL_DIR="${HOME}/.local/share/uwaisnote"

echo "==> Installing UWAISNOTE for Omarchy / Arch Linux..."

# Rebuild Rust WebAssembly core if cargo & wasm32 target are available
if command -v cargo >/dev/null 2>&1 && rustup target list --installed 2>/dev/null | grep -q '^wasm32-unknown-unknown$'; then
  echo "==> Building Rust WebAssembly core (uwaisnote_core.wasm)..."
  (
    cd "${REPO_DIR}/rust-core"
    cargo build --target wasm32-unknown-unknown --release
  )
  cp "${REPO_DIR}/rust-core/target/wasm32-unknown-unknown/release/uwaisnote_core.wasm" \
     "${REPO_DIR}/extension/wasm/uwaisnote_core.wasm"
else
  echo "==> Using prebuilt uwaisnote_core.wasm (Rust wasm32 target not required)."
fi

rm -rf "${INSTALL_DIR}"
mkdir -p "${INSTALL_DIR}"
cp -R "${REPO_DIR}/extension/." "${INSTALL_DIR}/"

echo ""
echo "✓ UWAISNOTE installed cleanly to: ${INSTALL_DIR}"
echo ""
echo "One-time Chromium setup:"
echo "  1. Open: chrome://extensions"
echo "  2. Enable 'Developer mode' (top right)"
echo "  3. Click 'Load unpacked' and pick: ${INSTALL_DIR}"
echo ""
echo "Shortcut: Press Alt+N on any webpage (even in F11 Fullscreen)!"
