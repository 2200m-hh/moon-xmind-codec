#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

moon build --target wasm-gc --release
RAW_WASM="_build/wasm-gc/release/build/cmd/wasm/wasm.wasm"

if [ ! -f "$RAW_WASM" ]; then
  echo "error: expected wasm artifact not found: $RAW_WASM" >&2
  exit 1
fi

mkdir -p web
cp "$RAW_WASM" web/xmind-codec.wasm
ls -lh web/xmind-codec.wasm
