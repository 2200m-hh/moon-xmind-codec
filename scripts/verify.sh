#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

moon check --deny-warn
moon fmt --check
moon test --target js --deny-warn
python3 scripts/check_links.py
python3 scripts/stats.py > /dev/null
git diff --check

echo "verify: PASS"
