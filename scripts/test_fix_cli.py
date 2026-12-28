#!/usr/bin/env python3
"""End-to-end CLI `fix` test: auto-repair, lint-after-fix, resources, errors.

Builds the JS CLI once and checks real process exit codes and on-disk packages.
Uses only Python stdlib; cross-platform paths.
"""

from __future__ import annotations

import json
import shutil
import subprocess
import sys
import tempfile
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CLI_JS = ROOT / "_build/js/debug/build/cmd/cmd.js"


def run_cli(args: list[str], timeout: float = 30.0) -> subprocess.CompletedProcess[str]:
    node = shutil.which("node")
    if node is None:
        raise RuntimeError("node executable not found on PATH")
    return subprocess.run(
        [node, str(CLI_JS), *args],
        cwd=ROOT,
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
        timeout=timeout,
    )


def expect(cond: bool, message: str) -> None:
    if not cond:
        raise AssertionError(message)


def main() -> int:
    moon = shutil.which("moon") or str(Path.home() / ".moon/bin/moon")
    subprocess.run(
        [moon, "build", "--target", "js", "--deny-warn"],
        cwd=ROOT,
        check=True,
    )
    expect(CLI_JS.is_file(), f"missing built CLI: {CLI_JS}")

    with tempfile.TemporaryDirectory(prefix="xmind-fix-test-") as tmp_str:
        tmp = Path(tmp_str)
        fixture = "fixtures/generated/modern-lint-issues.xmind"

        # 1. Before fix: lint reports errors and exits 1.
        p_lint = run_cli(["lint", fixture])
        expect(p_lint.returncode == 1, f"lint should fail: {p_lint.stdout}")
        expect("lint: FAIL sheets=1 errors=3 warnings=2" in p_lint.stdout, p_lint.stdout)

        # 2. Fix writes a repaired package and reports every action.
        fixed = tmp / "fixed.xmind"
        p_fix = run_cli(["fix", fixture, str(fixed)])
        expect(p_fix.returncode == 0, f"fix failed: {p_fix.stdout}\n{p_fix.stderr}")
        expect("fix: PASS applied=4 errors=3->0 warnings=2->1" in p_fix.stdout, p_fix.stdout)
        for action in [
            "fixed[duplicate-label]",
            "fixed[invalid-boundary-range]",
            "fixed[duplicate-topic-id]",
            "fixed[dangling-relationship]",
        ]:
            expect(action in p_fix.stdout, f"missing action {action}: {p_fix.stdout}")
        expect(fixed.is_file(), "fixed output missing")

        # 3. Lint after fix is clean (warnings allowed) and exits 0.
        p_lint2 = run_cli(["lint", str(fixed)])
        expect(p_lint2.returncode == 0, f"fixed lint should pass: {p_lint2.stdout}")
        expect("lint: PASS sheets=1 errors=0 warnings=1" in p_lint2.stdout, p_lint2.stdout)
        expect("empty-title" in p_lint2.stdout, p_lint2.stdout)

        # 4. Inspect the repaired package independently.
        with zipfile.ZipFile(fixed) as zf:
            expect(zf.testzip() is None, "fixed zip CRC failed")
            names = sorted(zf.namelist())
            expect(names == ["content.json", "manifest.json", "metadata.json"], f"members: {names}")
            content = json.loads(zf.read("content.json").decode("utf-8"))
        root = content[0]["rootTopic"]
        attached = root["children"]["attached"]
        expect([n["id"] for n in attached] == ["plan", "plan~2", "empty"], attached)
        expect(root.get("labels") == ["demo"], root.get("labels"))
        expect("boundaries" not in attached[0], "invalid boundary not removed")
        rels = content[0].get("relationships", [])
        expect([r["id"] for r in rels] == ["rel-ok"], rels)

        # 5. Running fix on the already-fixed package is a no-op and byte-stable.
        fixed2 = tmp / "fixed2.xmind"
        p_fix2 = run_cli(["fix", str(fixed), str(fixed2)])
        expect(p_fix2.returncode == 0, p_fix2.stdout + p_fix2.stderr)
        expect("fix: PASS applied=0 errors=0->0 warnings=1->1" in p_fix2.stdout, p_fix2.stdout)
        expect(fixed.read_bytes() == fixed2.read_bytes(), "second fix must be byte-identical")

        # 6. Clean package: zero actions, resource member (Thumbnails/) survives.
        clean_src = ROOT / "fixtures/modern/real-app-fixture.xmind"
        clean_out = tmp / "clean-fixed.xmind"
        p_clean = run_cli(["fix", str(clean_src), str(clean_out)])
        expect(p_clean.returncode == 0, p_clean.stdout + p_clean.stderr)
        expect("fix: PASS applied=0 errors=0->0" in p_clean.stdout, p_clean.stdout)
        with zipfile.ZipFile(clean_src) as zin, zipfile.ZipFile(clean_out) as zout:
            out_names = sorted(zout.namelist())
            expect("Thumbnails/thumbnail.png" in out_names, f"resource lost: {out_names}")
            expect(
                zout.read("Thumbnails/thumbnail.png") == zin.read("Thumbnails/thumbnail.png"),
                "thumbnail bytes changed",
            )
            manifest = json.loads(zout.read("manifest.json").decode("utf-8"))
            expect(
                "Thumbnails/thumbnail.png" in manifest.get("file-entries", {}),
                "manifest missing thumbnail entry",
            )

        # 7. Error exits: usage (2), unreadable input / unsafe archive / write failure (1).
        bad_cases = [
            (["fix", "only-one-arg.xmind"], 2, "usage:"),
            (["fix", str(tmp / "missing.xmind"), str(tmp / "out.xmind")], 1, "cannot read file"),
            (["fix", "fixtures/invalid/traversal.xmind", str(tmp / "evil.xmind")], 1, "parent-directory segment"),
        ]
        blocker = tmp / "blocker-file"
        blocker.write_text("regular file, not directory", encoding="utf-8")
        bad_cases.append((["fix", fixture, str(blocker / "out.xmind")], 1, "cannot write output file"))
        for args, expected_code, expected_substr in bad_cases:
            r = run_cli(args)
            combined = r.stdout + r.stderr
            expect(r.returncode == expected_code, f"{args}: expected {expected_code}, got {r.returncode}: {combined}")
            expect(expected_substr in combined, f"{args}: missing {expected_substr!r}: {combined!r}")
            expect("stack trace" not in combined.lower(), f"unexpected stack trace: {r.stderr}")
            if "evil.xmind" in str(args[-1]):
                expect(not Path(args[-1]).exists(), "unsafe fix must not write output")

    print("test_fix_cli: PASS (repair + lint + idempotence + resources + error exits)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
