#!/usr/bin/env bash
# Offline three-minute demo. Requires a MoonBit toolchain and this repo.
set -u

cd "$(dirname "$0")/.."
MOON="${MOON:-moon}"
RUN="$MOON run src/cmd --target js --"

echo "== 1. inspect a real XMind 26.02 package =="
$RUN inspect fixtures/modern/real-app-fixture.xmind

echo
echo "== 2. same content, different ZIP packaging: fingerprint must match =="
for f in \
  fixtures/generated/minimal-deflate-9.xmind \
  fixtures/generated/minimal-stored.xmind \
  fixtures/generated/minimal-extra-member.xmind \
  fixtures/generated/minimal-reordered.xmind
do
  printf '%-52s ' "$f"
  $RUN fingerprint "$f"
done

echo
echo "== 3. change one title: fingerprint must change =="
printf '%-52s ' "fixtures/generated/minimal-changed.xmind"
$RUN fingerprint fixtures/generated/minimal-changed.xmind

echo
echo "== 3b. what changed? structural diff =="
$RUN diff fixtures/modern/minimal.xmind fixtures/generated/minimal-diff.xmind
echo "exit=$?"

echo
echo "== 4. legacy content.xml parses and checks =="
$RUN check fixtures/legacy/demo.xmind

echo
echo "== 5. path traversal is rejected (expected non-zero exit) =="
$RUN check fixtures/invalid/traversal.xmind
echo "exit=$?"

echo
echo "== 6. Markdown round-trip: summary children, boundaries and relationships =="
$RUN markdown fixtures/generated/modern-relations.xmind

echo
echo "== 7. native write-back: legacy content.xml -> modern .xmind =="
DEMO_TMP="$(mktemp -d "${TMPDIR:-/tmp}/xmind-demo-export.XXXXXX")"
trap 'rm -rf "$DEMO_TMP"' EXIT
$RUN export fixtures/legacy/demo.xmind "$DEMO_TMP/converted.xmind"
$RUN check "$DEMO_TMP/converted.xmind"

echo
echo "== 8. semantic lint finds broken ids / ranges / relationships (expected non-zero exit) =="
$RUN lint fixtures/generated/modern-lint-issues.xmind
echo "exit=$?"

echo
echo "== 8b. clean document passes lint =="
$RUN lint fixtures/generated/modern-relations.xmind
echo "exit=$?"

echo
echo "== 9. deterministic auto-fix repairs lint errors =="
$RUN fix fixtures/generated/modern-lint-issues.xmind "$DEMO_TMP/fixed.xmind"
echo "exit=$?"
$RUN lint "$DEMO_TMP/fixed.xmind"
echo "exit=$?"
