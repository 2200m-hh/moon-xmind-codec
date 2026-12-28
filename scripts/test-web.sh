#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

if ! command -v node >/dev/null 2>&1; then
  echo "error: node (>= 22) is required to run scripts/test_web.mjs" >&2
  exit 1
fi

bash scripts/build-web.sh
node scripts/test_web.mjs "$@"
