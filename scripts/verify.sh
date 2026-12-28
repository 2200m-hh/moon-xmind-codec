#!/usr/bin/env bash
# Local quality gate mirroring CI's check / build / format / test / docs steps.
# For the browser wasm-gc demo end-to-end test, run `bash scripts/test-web.sh`.
set -euo pipefail

cd "$(dirname "$0")/.."
TMP_OUT="$(mktemp "${TMPDIR:-/tmp}/xmind-demo-output.XXXXXX")"
trap 'rm -f "$TMP_OUT"' EXIT

moon check --deny-warn
moon build --target all --deny-warn
moon fmt --check
moon test --target all --deny-warn
python3 scripts/check_links.py
python3 scripts/stats.py > /dev/null
python3 scripts/make_web_samples.py --check
python3 scripts/test_export_cli.py
python3 scripts/test_fix_cli.py
if python3 scripts/fetch_corpus.py --check --quiet 2>/dev/null; then
  python3 scripts/test_corpus.py
else
  echo "verify: external corpus not cached; run 'python3 scripts/fetch_corpus.py' to include it"
fi
bash scripts/demo.sh > "$TMP_OUT"
diff -u docs/demo-output.txt "$TMP_OUT"
git diff --check

echo "verify: PASS"
