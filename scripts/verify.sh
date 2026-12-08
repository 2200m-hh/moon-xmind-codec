#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

moon check --deny-warn
moon fmt --check
moon test --target js --deny-warn
git diff --check

echo "verify: PASS"
