#!/usr/bin/env python3
"""Round-trip every pinned external `.xmind` sample through the JS CLI.

For each valid entry in `fixtures/external-corpus.json`:
  1. `check` accepts the original package.
  2. `export` rewrites it as a modern `content.json` package.
  3. Python's stdlib `zipfile` validates every member (CRC + zlib decompression).
  4. `diff` reports the original and the export as structurally identical.
  5. Re-exporting the export is byte-identical (deterministic writer).

Each invalid entry must be rejected with exit code 1, an `error: ...` message on
stdout, an empty stderr (no uncaught panic/stack trace) and no partial output.

The files are downloaded separately by `scripts/fetch_corpus.py`; this script
only runs once they are present and verifies their SHA-256 again.
"""

from __future__ import annotations

import json
import shutil
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ET
import zipfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import fetch_corpus  # noqa: E402

ROOT = Path(__file__).resolve().parents[1]
MANIFEST_PATH = ROOT / "fixtures/external-corpus.json"
CORPUS_DIR = ROOT / "fixtures/corpus"
CLI_JS = ROOT / "_build/js/debug/build/cmd/cmd.js"


def run_cli(args: list[str], timeout: float = 60.0) -> subprocess.CompletedProcess[str]:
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


def collect_payload_fields(content: object) -> dict[str, object]:
    """Snapshot rich notes / marker objects by topic path for fidelity checks."""
    snapshot: dict[str, object] = {}

    def walk_topic(topic: object, path: str) -> None:
        if not isinstance(topic, dict):
            return
        if "notes" in topic:
            snapshot[f"{path}/notes"] = topic["notes"]
        if "markers" in topic:
            snapshot[f"{path}/markers"] = topic["markers"]
        children = topic.get("children")
        if isinstance(children, dict):
            for section in ("attached", "detached", "summary"):
                items = children.get(section)
                if isinstance(items, list):
                    for index, child in enumerate(items):
                        walk_topic(child, f"{path}/{section}[{index}]")

    if isinstance(content, list):
        for index, sheet in enumerate(content):
            if isinstance(sheet, dict) and isinstance(sheet.get("rootTopic"), dict):
                walk_topic(sheet["rootTopic"], f"sheet[{index}].root")
    return snapshot


def local_name(tag: str) -> str:
    return tag.rsplit("}", 1)[-1]


def collect_legacy_ground_truth(xml_bytes: bytes) -> tuple[list[str], dict[str, tuple[float, float]]]:
    """Read topic ids and positions directly from legacy content.xml (stdlib XML)."""
    root = ET.fromstring(xml_bytes)
    ids: list[str] = []
    positions: dict[str, tuple[float, float]] = {}
    for topic in root.iter():
        if local_name(topic.tag) != "topic":
            continue
        tid = next(
            (v for k, v in topic.attrib.items() if local_name(k) == "id"),
            None,
        )
        if tid is None:
            continue
        ids.append(tid)
        for child in topic:
            if local_name(child.tag) != "position":
                continue
            xv = next((v for k, v in child.attrib.items() if local_name(k) == "x"), None)
            yv = next((v for k, v in child.attrib.items() if local_name(k) == "y"), None)
            if xv is not None and yv is not None:
                positions[tid] = (float(xv), float(yv))
    return ids, positions


def collect_exported_topics(content: object) -> tuple[set[str], dict[str, tuple[float, float]]]:
    """Collect topic ids and numeric positions from modern content.json."""
    ids: set[str] = set()
    positions: dict[str, tuple[float, float]] = {}

    def visit_topic(node: object) -> None:
        if not isinstance(node, dict):
            return
        tid = node.get("id")
        if isinstance(tid, str):
            ids.add(tid)
        pos = node.get("position")
        if isinstance(pos, dict) and "x" in pos and "y" in pos and isinstance(tid, str):
            positions[tid] = (float(pos["x"]), float(pos["y"]))
        children = node.get("children")
        if isinstance(children, dict):
            for section in ("attached", "detached", "summary", "callout"):
                items = children.get(section)
                if isinstance(items, list):
                    for child in items:
                        visit_topic(child)

    if isinstance(content, list):
        for sheet in content:
            if isinstance(sheet, dict):
                visit_topic(sheet.get("rootTopic"))
    return ids, positions


def main() -> int:
    moon = shutil.which("moon") or str(Path.home() / ".moon/bin/moon")
    subprocess.run(
        [moon, "build", "--target", "js", "--deny-warn"],
        cwd=ROOT,
        check=True,
    )
    expect(CLI_JS.is_file(), f"missing built CLI: {CLI_JS}")

    manifest = fetch_corpus.load_manifest()
    entries = manifest["samples"]
    for entry in entries:
        error = fetch_corpus.verify_entry(entry, CORPUS_DIR / entry["file"])
        if error is not None:
            print(
                f"corpus: ERROR {error} (run `python3 scripts/fetch_corpus.py` first)",
                file=sys.stderr,
            )
            return 1

    valid_checked = 0
    invalid_checked = 0
    with tempfile.TemporaryDirectory(prefix="xmind-corpus-test-") as tmp_str:
        tmp = Path(tmp_str)
        for entry in entries:
            src = CORPUS_DIR / entry["file"]
            slug = entry["id"]
            if entry["expect"] == "valid":
                p_check = run_cli(["check", str(src)])
                expect(
                    p_check.returncode == 0,
                    f"{slug}: check failed (rc={p_check.returncode}): {p_check.stdout}\n{p_check.stderr}",
                )
                expect(p_check.stderr == "", f"{slug}: check wrote stderr: {p_check.stderr!r}")
                expected_prefix = f"check: PASS format={entry['format']} "
                expect(
                    p_check.stdout.startswith(expected_prefix),
                    f"{slug}: unexpected check output: {p_check.stdout!r}",
                )

                p_lint = run_cli(["lint", str(src)])
                expect(
                    p_lint.returncode == 0,
                    f"{slug}: lint failed (rc={p_lint.returncode}): {p_lint.stdout}\n{p_lint.stderr}",
                )
                expect(
                    p_lint.stdout.startswith("lint: PASS "),
                    f"{slug}: unexpected lint output: {p_lint.stdout!r}",
                )
                expect(p_lint.stderr == "", f"{slug}: lint wrote stderr: {p_lint.stderr!r}")

                out1 = tmp / f"{slug}-1.xmind"
                p_export = run_cli(["export", str(src), str(out1)])
                expect(
                    p_export.returncode == 0,
                    f"{slug}: export failed (rc={p_export.returncode}): {p_export.stdout}\n{p_export.stderr}",
                )
                expect(p_export.stderr == "", f"{slug}: export wrote stderr: {p_export.stderr!r}")
                expect(
                    p_export.stdout.startswith("export: PASS format=content.json "),
                    f"{slug}: unexpected export output: {p_export.stdout!r}",
                )

                # Independent validation with Python's stdlib zipfile + zlib.
                with zipfile.ZipFile(src) as zsrc:
                    src_assets = sorted(
                        info.filename
                        for info in zsrc.infolist()
                        if not info.is_dir()
                        and info.filename.startswith(("resources/", "Thumbnails/", "attachments/"))
                    )
                    src_asset_bytes = {name: zsrc.read(name) for name in src_assets}
                with zipfile.ZipFile(out1) as zf:
                    bad = zf.testzip()
                    expect(bad is None, f"{slug}: Python zipfile CRC failure in member {bad}")
                    names = sorted(zf.namelist())
                    expected_names = sorted(["content.json", "manifest.json", "metadata.json", *src_assets])
                    expect(
                        names == expected_names,
                        f"{slug}: unexpected members {names}; expected {expected_names}",
                    )
                    manifest_out = json.loads(zf.read("manifest.json").decode("utf-8"))
                    entries_out = manifest_out.get("file-entries", {})
                    for name in ["content.json", "metadata.json", "manifest.json", *src_assets]:
                        expect(name in entries_out, f"{slug}: manifest missing {name}")
                    for name in src_assets:
                        expect(
                            zf.read(name) == src_asset_bytes[name],
                            f"{slug}: preserved asset bytes changed for {name}",
                        )
                    content_data = zf.read("content.json")
                    content = json.loads(content_data.decode("utf-8"))
                    expect(
                        isinstance(content, list) and len(content) >= 1,
                        f"{slug}: content.json must be a non-empty JSON array",
                    )
                    expect(isinstance(content[0], dict) and "rootTopic" in content[0],
                           f"{slug}: first sheet missing rootTopic")
                    if entry["format"] == "content.json":
                        with zipfile.ZipFile(src) as zsrc:
                            source_content = json.loads(zsrc.read("content.json").decode("utf-8"))
                        src_payload = collect_payload_fields(source_content)
                        out_payload = collect_payload_fields(content)
                        expect(
                            src_payload == out_payload,
                            f"{slug}: rich notes or marker attributes changed during export",
                        )
                    elif entry["format"] == "content.xml":
                        # Ground-truth check against content.xml itself: the
                        # model's own `diff` only compares projected fields and
                        # cannot notice a dropped <topics type=...> or position.
                        with zipfile.ZipFile(src) as zsrc:
                            xml_bytes = zsrc.read("content.xml")
                        xml_ids, xml_pos = collect_legacy_ground_truth(xml_bytes)
                        out_ids, out_pos = collect_exported_topics(content)
                        missing_ids = [tid for tid in xml_ids if tid not in out_ids]
                        expect(
                            not missing_ids,
                            f"{slug}: {len(missing_ids)} legacy XML topics missing from export: {missing_ids[:5]}",
                        )
                        for tid, (x, y) in xml_pos.items():
                            got = out_pos.get(tid)
                            expect(
                                got is not None and got == (x, y),
                                f"{slug}: topic {tid} position changed: expected {(x, y)}, got {got}",
                            )

                p_diff = run_cli(["diff", str(src), str(out1)])
                expect(
                    p_diff.returncode == 0 and "diff: identical" in p_diff.stdout,
                    f"{slug}: structural diff after export: {p_diff.stdout}\n{p_diff.stderr}",
                )

                out2 = tmp / f"{slug}-2.xmind"
                p_export2 = run_cli(["export", str(out1), str(out2)])
                expect(p_export2.returncode == 0, f"{slug}: re-export failed: {p_export2.stdout}")
                expect(
                    out1.read_bytes() == out2.read_bytes(),
                    f"{slug}: re-export is not byte-identical",
                )
                valid_checked += 1
            elif entry["expect"] == "invalid":
                p_check = run_cli(["check", str(src)])
                expect(
                    p_check.returncode == 1,
                    f"{slug}: expected exit 1 for invalid input, got {p_check.returncode}: {p_check.stdout}\n{p_check.stderr}",
                )
                expect(p_check.stderr == "", f"{slug}: invalid check wrote stderr (panic?): {p_check.stderr!r}")
                expect(p_check.stdout.startswith("check: FAIL "), f"{slug}: unexpected stdout: {p_check.stdout!r}")
                expect(
                    "src/" not in p_check.stdout and "PanicError" not in p_check.stdout,
                    f"{slug}: error leaks internals: {p_check.stdout!r}",
                )
                out = tmp / f"{slug}-out.xmind"
                p_export = run_cli(["export", str(src), str(out)])
                expect(
                    p_export.returncode == 1,
                    f"{slug}: invalid export must exit 1: {p_export.stdout}\n{p_export.stderr}",
                )
                expect(p_export.stderr == "", f"{slug}: invalid export wrote stderr: {p_export.stderr!r}")
                expect(p_export.stdout.startswith("error: "), f"{slug}: unexpected export output: {p_export.stdout!r}")
                expect(not out.exists(), f"{slug}: failed export left a partial output file")
                invalid_checked += 1
            else:
                raise AssertionError(f"{slug}: unknown expect value {entry['expect']!r}")

    print(
        f"corpus: PASS ({len(entries)} pinned external samples, {valid_checked} valid round-tripped "
        f"zero-diff with Python zipfile validation, {invalid_checked} rejected cleanly, SHA-256 verified)"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
