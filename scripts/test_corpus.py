#!/usr/bin/env python3
"""Round-trip every pinned external `.xmind` sample through the JS CLI.

For each valid entry in `fixtures/external-corpus.json`:
  1. `check` accepts the original package.
  2. `export` rewrites it as a modern `content.json` package.
  3. Python's stdlib `zipfile` validates every member (CRC + zlib decompression).
  4. `diff` reports the original and the export as structurally identical.
  5. Re-exporting the export is byte-identical (deterministic writer).
  6. For legacy `content.xml` inputs, an independent ElementTree ground-truth check
     verifies every mapped field (not relying on our projected `diff`).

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
from html import unescape
from html.parser import HTMLParser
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
            for section in ("attached", "detached", "summary", "callout"):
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


def xml_children(node: ET.Element, name: str) -> list[ET.Element]:
    return [c for c in node if local_name(c.tag) == name]


def xml_child(node: ET.Element, name: str) -> ET.Element | None:
    items = xml_children(node, name)
    return items[0] if items else None


def xml_attr(node: ET.Element, key: str) -> str:
    if key in node.attrib:
        return node.attrib[key]
    for k, v in node.attrib.items():
        if local_name(k) == key:
            return v
    return ""


def xml_child_text(node: ET.Element, name: str) -> str:
    child = xml_child(node, name)
    return "".join(child.itertext()) if child is not None else ""


class _HtmlTextExtractor(HTMLParser):
    """Extract text in document order from an HTML fragment."""

    def __init__(self) -> None:
        super().__init__()
        self.parts: list[str] = []

    def handle_data(self, data: str) -> None:
        self.parts.append(data)

    def handle_entityref(self, name: str) -> None:
        self.parts.append(unescape(f"&{name};"))

    def handle_charref(self, name: str) -> None:
        self.parts.append(unescape(f"&#{name};"))


def _exported_topics_by_id(content: object) -> dict[str, dict[str, object]]:
    out: dict[str, dict[str, object]] = {}

    def visit(node: object) -> None:
        if not isinstance(node, dict):
            return
        tid = node.get("id")
        if isinstance(tid, str):
            out[tid] = node
        children = node.get("children")
        if isinstance(children, dict):
            for value in children.values():
                if isinstance(value, list):
                    for item in value:
                        visit(item)

    if isinstance(content, list):
        for sheet in content:
            if isinstance(sheet, dict):
                visit(sheet.get("rootTopic"))
    return out


LEGACY_STAT_KEYS = (
    "topics", "sheets", "notes_plain", "notes_html", "labels", "markers",
    "relationships", "positions", "structure_class", "branch", "width",
    "extensions", "boundaries", "summaries", "href",
)


def verify_legacy_ground_truth(xml_bytes: bytes, content: object, label: str) -> dict[str, int]:
    """Independently compare legacy content.xml against exported content.json.

    Uses only Python's stdlib XML parser on source and export bytes, never our
    projected model's `diff`, so fields dropped on BOTH sides of an export can
    still be caught.
    """
    root = ET.fromstring(xml_bytes)
    expect(local_name(root.tag) == "xmap-content", f"{label}: unexpected XML root")
    assert isinstance(content, list)
    tmap = _exported_topics_by_id(content)
    totals = dict.fromkeys(LEGACY_STAT_KEYS, 0)
    xml_ids: list[str] = []

    def check_topic(xt: ET.Element) -> None:
        tid = xml_attr(xt, "id")
        xml_ids.append(tid)
        et = tmap.get(tid)
        expect(et is not None, f"{label}: topic {tid} missing from exported content.json")
        assert et is not None
        totals["topics"] += 1
        expect(et.get("title", "") == xml_child_text(xt, "title"), f"{label}: title mismatch on {tid}")

        n_el = xml_child(xt, "notes")
        if n_el is not None:
            p_el = xml_child(n_el, "plain")
            pt = (p_el.text or "") if p_el is not None else ""
            if pt != "":
                notes = et.get("notes")
                assert isinstance(notes, dict)
                plain_obj = notes.get("plain")
                assert isinstance(plain_obj, dict)
                expect(plain_obj.get("content") == pt, f"{label}: plain notes changed on {tid}")
                totals["notes_plain"] += 1
            h_el = xml_child(n_el, "html")
            if h_el is not None and len(list(h_el)) > 0:
                notes = et.get("notes")
                rh = notes.get("realHTML") if isinstance(notes, dict) else None
                rh_content = rh.get("content") if isinstance(rh, dict) else None
                expect(isinstance(rh_content, str) and rh_content != "", f"{label}: realHTML missing on {tid}")
                assert isinstance(rh_content, str)
                parser = _HtmlTextExtractor()
                parser.feed(rh_content)
                expect(
                    "".join(parser.parts) == "".join(h_el.itertext()),
                    f"{label}: realHTML text order/content mismatch on {tid}",
                )
                totals["notes_html"] += 1

        labels_el = xml_child(xt, "labels")
        labs = [
            l.text or ""
            for l in (xml_children(labels_el, "label") if labels_el is not None else [])
            if (l.text or "") != ""
        ]
        if labs:
            expect(et.get("labels", []) == labs, f"{label}: labels mismatch on {tid}")
            totals["labels"] += 1

        refs_el = xml_child(xt, "marker-refs")
        mks = [
            {"markerId": xml_attr(m, "marker-id")}
            for m in (xml_children(refs_el, "marker-ref") if refs_el is not None else [])
            if xml_attr(m, "marker-id") != ""
        ]
        if mks:
            expect(et.get("markers", []) == mks, f"{label}: markers mismatch on {tid}")
            totals["markers"] += 1

        href = xml_attr(xt, "href")
        if href != "":
            expect(et.get("href", "") == href, f"{label}: href mismatch on {tid}")
            totals["href"] += 1

        sc = xml_attr(xt, "structure-class")
        if sc != "":
            expect(et.get("structureClass") == sc, f"{label}: structureClass mismatch on {tid}")
            totals["structure_class"] += 1

        branch = xml_attr(xt, "branch")
        if branch != "":
            expect(et.get("branch") == branch, f"{label}: branch mismatch on {tid}")
            totals["branch"] += 1

        title_el = xml_child(xt, "title")
        w_raw = xml_attr(title_el, "width") if title_el is not None else ""
        if w_raw != "":
            try:
                w_val = float(w_raw)
            except ValueError:
                expect("width" not in et, f"{label}: non-numeric title width should be ignored on {tid}")
            else:
                expect(et.get("width") == w_val, f"{label}: numeric title width mismatch on {tid}")
                totals["width"] += 1

        p_el = xml_child(xt, "position")
        if p_el is not None:
            xv, yv = xml_attr(p_el, "x"), xml_attr(p_el, "y")
            if xv != "" and yv != "":
                got = et.get("position")
                assert isinstance(got, dict)
                expect(
                    float(got.get("x", float("nan"))) == float(xv)
                    and float(got.get("y", float("nan"))) == float(yv),
                    f"{label}: position mismatch on {tid}",
                )
                totals["positions"] += 1

        ex_el = xml_child(xt, "extensions")
        if ex_el is not None:
            for ext in xml_children(ex_el, "extension"):
                prov = xml_attr(ext, "provider")
                c_el = xml_child(ext, "content")
                expected_c = (
                    [{"name": local_name(e.tag), "content": e.text or ""} for e in list(c_el)]
                    if c_el is not None
                    else []
                )
                if prov != "" and expected_c:
                    got_ext = [
                        e for e in et.get("extensions", [])
                        if isinstance(e, dict) and e.get("provider") == prov
                    ]
                    expect(
                        len(got_ext) >= 1 and got_ext[0].get("content") == expected_c,
                        f"{label}: extensions mismatch on {tid}",
                    )
                    totals["extensions"] += 1

        b_el = xml_child(xt, "boundaries")
        xbs = xml_children(b_el, "boundary") if b_el is not None else []
        gbs = et.get("boundaries", [])
        expect(isinstance(gbs, list) and len(xbs) == len(gbs), f"{label}: boundaries count mismatch on {tid}")
        for xb, gb in zip(xbs, gbs):
            expect(
                gb.get("id") == xml_attr(xb, "id")
                and gb.get("range") == xml_attr(xb, "range")
                and gb.get("title") == xml_child_text(xb, "title"),
                f"{label}: boundary fields mismatch on {tid}",
            )
            totals["boundaries"] += 1

        s_el = xml_child(xt, "summaries")
        xss = xml_children(s_el, "summary") if s_el is not None else []
        gss = et.get("summaries", [])
        expect(isinstance(gss, list) and len(xss) == len(gss), f"{label}: summaries count mismatch on {tid}")
        for xs, gs in zip(xss, gss):
            expect(
                gs.get("id") == xml_attr(xs, "id")
                and gs.get("range") == xml_attr(xs, "range")
                and gs.get("topicId") == xml_attr(xs, "topic-id"),
                f"{label}: summary fields mismatch on {tid}",
            )
            totals["summaries"] += 1

        ch_xm = xml_child(xt, "children")
        got_ch = et.get("children", {})
        for kind in ("attached", "detached", "summary", "callout"):
            expected_kids: list[str] = []
            if ch_xm is not None:
                for tlist in xml_children(ch_xm, "topics"):
                    if (xml_attr(tlist, "type") or "attached") == kind:
                        expected_kids.extend(xml_attr(t, "id") for t in xml_children(tlist, "topic"))
            got_list = got_ch.get(kind, []) if isinstance(got_ch, dict) else []
            got_kids = [c["id"] for c in got_list] if isinstance(got_list, list) else []
            expect(expected_kids == got_kids, f"{label}: child bucket/order mismatch ({kind}) on {tid}")

        if ch_xm is not None:
            for tlist in xml_children(ch_xm, "topics"):
                for child_t in xml_children(tlist, "topic"):
                    check_topic(child_t)

    sheets_x = xml_children(root, "sheet")
    expect(len(content) == len(sheets_x), f"{label}: sheet count mismatch")
    for s_idx, xs in enumerate(sheets_x):
        gs = content[s_idx]
        assert isinstance(gs, dict)
        expect(gs.get("id") == xml_attr(xs, "id"), f"{label}: sheet id mismatch")
        expect(gs.get("title", "") == xml_child_text(xs, "title"), f"{label}: sheet title mismatch")
        totals["sheets"] += 1
        xr = xml_child(xs, "relationships")
        xrels = xml_children(xr, "relationship") if xr is not None else []
        grels = gs.get("relationships", [])
        expect(isinstance(grels, list) and len(xrels) == len(grels), f"{label}: relationship count mismatch")
        for xr_i, g_r in zip(xrels, grels):
            expect(
                g_r.get("id") == xml_attr(xr_i, "id")
                and g_r.get("end1Id") == xml_attr(xr_i, "end1")
                and g_r.get("end2Id") == xml_attr(xr_i, "end2")
                and g_r.get("title", "") == xml_child_text(xr_i, "title"),
                f"{label}: relationship fields mismatch",
            )
            totals["relationships"] += 1
        rt = xml_child(xs, "topic")
        expect(rt is not None, f"{label}: sheet missing root topic")
        assert rt is not None
        check_topic(rt)

    expect(len(set(xml_ids)) == len(xml_ids), f"{label}: duplicate topic ids in legacy ground truth")
    expect(sorted(xml_ids) == sorted(tmap.keys()), f"{label}: exported topic id multiset differs from XML")
    return totals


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
    legacy_checked = 0
    legacy_totals = {k: 0 for k in ("topics", "sheets", "notes_plain", "notes_html", "labels", "markers", "relationships", "positions", "structure_class", "branch", "width", "extensions", "boundaries", "summaries", "href")}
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
                        # Independent ElementTree ground-truth check of all
                        # mapped legacy fields, never our projected `diff`.
                        with zipfile.ZipFile(src) as zsrc:
                            xml_bytes = zsrc.read("content.xml")
                        sub = verify_legacy_ground_truth(xml_bytes, content, slug)
                        for k, v in sub.items():
                            legacy_totals[k] += v
                        legacy_checked += 1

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

        # Apply the same independent ground-truth check to repository legacy fixtures.
        for legacy_path in sorted((ROOT / "fixtures/legacy").glob("*.xmind")):
            with zipfile.ZipFile(legacy_path) as zl:
                if "content.xml" not in zl.namelist() or "content.json" in zl.namelist():
                    continue
                lxml = zl.read("content.xml")
            lout = tmp / f"repo-legacy-{legacy_path.stem}.xmind"
            p_exp = run_cli(["export", str(legacy_path), str(lout)])
            expect(p_exp.returncode == 0, f"{legacy_path.name}: legacy export failed: {p_exp.stdout}")
            with zipfile.ZipFile(lout) as zl:
                lcontent = json.loads(zl.read("content.json").decode("utf-8"))
            sub = verify_legacy_ground_truth(lxml, lcontent, legacy_path.name)
            for k, v in sub.items():
                legacy_totals[k] += v
            legacy_checked += 1

    print(
        f"corpus: PASS ({len(entries)} pinned external samples, {valid_checked} valid round-tripped "
        f"zero-diff with Python zipfile validation, {invalid_checked} rejected cleanly, SHA-256 verified)"
    )
    print(
        f"legacy-ground-truth: PASS ({legacy_checked} pure legacy packages field-verified against ElementTree ground truth, totals={legacy_totals})"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())