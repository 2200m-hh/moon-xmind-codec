#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

moon build --target wasm-gc --release
RAW_WASM="_build/wasm-gc/release/build/cmd/wasm/wasm.wasm"
OUT_WASM="web/xmind-codec.wasm"

if [ ! -f "$RAW_WASM" ]; then
  echo "error: expected wasm artifact not found: $RAW_WASM" >&2
  exit 1
fi

mkdir -p web
TMP_OPT="$(mktemp "${TMPDIR:-/tmp}/xmind-codec-opt.XXXXXX.wasm")"
trap 'rm -f "$TMP_OPT"' EXIT

WASM_OPT_FLAGS=(
  -Oz
  --enable-gc
  --enable-reference-types
  --enable-bulk-memory
  --enable-bulk-memory-opt
  --enable-sign-ext
  --enable-nontrapping-float-to-int
  --enable-multivalue
  --enable-mutable-globals
  --enable-tail-call
  --enable-exception-handling
)

optimized=0
if command -v wasm-opt >/dev/null 2>&1; then
  if wasm-opt "${WASM_OPT_FLAGS[@]}" "$RAW_WASM" -o "$TMP_OPT"; then
    optimized=1
  fi
elif command -v npx >/dev/null 2>&1; then
  if npx --yes --package binaryen wasm-opt "${WASM_OPT_FLAGS[@]}" "$RAW_WASM" -o "$TMP_OPT" >/dev/null 2>&1; then
    optimized=1
  fi
fi

if [ "$optimized" -eq 1 ] && [ -s "$TMP_OPT" ]; then
  mv "$TMP_OPT" "$OUT_WASM"
  echo "web: built $OUT_WASM with wasm-opt -Oz"
else
  cp "$RAW_WASM" "$OUT_WASM"
  echo "web: built $OUT_WASM (wasm-opt unavailable, copied raw release wasm)"
fi
chmod 0644 "$OUT_WASM"
ls -lh "$OUT_WASM"
