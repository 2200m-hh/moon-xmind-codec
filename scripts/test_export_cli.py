#!/usr/bin/env python3
"""End-to-end CLI `export` test plus independent Python ZIP verification.

Builds the JS CLI once (`moon build --target js --deny-warn`) and runs the
compiled Node entry point so every assertion exercises real process exit codes
and on-disk files. Uses only Python stdlib; cross-platform paths.
"""

from __future__ import annotations

import io
import json
import shutil
import struct
import subprocess
import sys
import tempfile
import zipfile
import zlib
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


def expect_zip_valid(path: Path, expected_sheets: int) -> dict[str, object]:
    with zipfile.ZipFile(path) as zf:
        expect(zf.testzip() is None, f"{path.name}: zip CRC check failed")
        names = sorted(zf.namelist())
        expect(
            names == ["content.json", "manifest.json", "metadata.json"],
            f"{path.name}: unexpected members {names}",
        )
        content = json.loads(zf.read("content.json").decode("utf-8"))
        expect(isinstance(content, list), "content.json must be a JSON array")
        expect(len(content) == expected_sheets, f"sheet count mismatch: {len(content)}")
        manifest = json.loads(zf.read("manifest.json").decode("utf-8"))
        expect(
            "file-entries" in manifest and "content.json" in manifest["file-entries"],
            "manifest.json must list content.json",
        )
        metadata = json.loads(zf.read("metadata.json").decode("utf-8"))
        expect(metadata.get("creator", {}).get("name") == "moon-xmind-codec", "creator metadata")
    return {"sheet_count": len(content)}


def main() -> int:
    moon = shutil.which("moon") or str(Path.home() / ".moon/bin/moon")
    subprocess.run(
        [moon, "build", "--target", "js", "--deny-warn"],
        cwd=ROOT,
        check=True,
    )
    expect(CLI_JS.is_file(), f"missing built CLI: {CLI_JS}")

    with tempfile.TemporaryDirectory(prefix="xmind-export-test-") as tmp_str:
        tmp = Path(tmp_str)

        # 1. Legacy .xmind -> modern .xmind via CLI.
        legacy_out = tmp / "legacy-modern.xmind"
        p = run_cli(["export", "fixtures/legacy/demo.xmind", str(legacy_out)])
        expect(p.returncode == 0, f"legacy export failed: {p.stdout}\n{p.stderr}")
        expect(p.stdout.startswith("export: PASS format=content.json "), p.stdout)
        expect("members=3 " in p.stdout, p.stdout)
        expect("sheets=2 topics=15 " in p.stdout, p.stdout)
        info = expect_zip_valid(legacy_out, 2)
        expect(info["sheet_count"] == 2, "legacy sheets")

        p_check = run_cli(["check", str(legacy_out)])
        expect(p_check.returncode == 0, p_check.stdout)
        expect(
            p_check.stdout.strip()
            == "check: PASS format=content.json sheets=2 topics=15 relationships=1",
            p_check.stdout,
        )

        # Re-exporting the exported package is byte-identical (deterministic writer).
        legacy_out2 = tmp / "legacy-modern-2.xmind"
        p2 = run_cli(["export", str(legacy_out), str(legacy_out2)])
        expect(p2.returncode == 0, p2.stdout)
        expect(legacy_out.read_bytes() == legacy_out2.read_bytes(), "re-export not byte-identical")

        # 2. Markdown -> .xmind -> Markdown -> .xmind full CLI loop with zero diff.
        md_path = tmp / "notes.md"
        md_path.write_text(
            "# Sprint\n"
            "@id: sp1\n"
            "@relationship: r1 | t1 | t2 | follow\n"
            "- Root task\n"
            "  @id: root\n"
            "  @note: kickoff\n"
            "  - Task one\n"
            "    @id: t1\n"
            "    @labels: dev\n"
            "  - Task two\n"
            "    @id: t2\n",
            encoding="utf-8",
        )
        md_xmind1 = tmp / "from-md-1.xmind"
        p = run_cli(["export", str(md_path), str(md_xmind1)])
        expect(p.returncode == 0, p.stdout + p.stderr)
        expect_zip_valid(md_xmind1, 1)
        p_check = run_cli(["check", str(md_xmind1)])
        expect(p_check.returncode == 0 and "topics=3" in p_check.stdout, p_check.stdout)

        # Export Markdown back out, save only heading/body lines, and re-import.
        p_md = run_cli(["markdown", str(md_xmind1)])
        expect(p_md.returncode == 0, p_md.stdout)
        body_lines = [line for line in p_md.stdout.splitlines() if not line.startswith("# LOSS:")]
        md_path2 = tmp / "roundtrip.markdown"
        md_path2.write_text("\n".join(body_lines) + "\n", encoding="utf-8")
        md_xmind2 = tmp / "from-md-2.xmind"
        p = run_cli(["export", str(md_path2), str(md_xmind2)])
        expect(p.returncode == 0, p.stdout + p.stderr)
        expect_zip_valid(md_xmind2, 1)

        p_diff = run_cli(["diff", str(md_xmind1), str(md_xmind2)])
        expect(p_diff.returncode == 0 and "diff: identical" in p_diff.stdout, p_diff.stdout)
        expect(md_xmind1.read_bytes() == md_xmind2.read_bytes(), "markdown round trip bytes differ")

        # 3. Modern JSON write-back preserves custom unknown fields on disk.
        custom_json = (
            '[{"id":"cs","title":"Custom","vendorExtra":{"a":42},"rootTopic":'
            '{"id":"cr","title":"R","children":{"attached":[{"id":"cc","title":"C1"}]}}}]'
        )
        custom_src = tmp / "custom-src.md"
        custom_src.write_text("# ignored\n- ignored\n", encoding="utf-8")
        # Build custom modern package through Python zipfile (external producer) and convert via CLI.
        custom_pkg = tmp / "python-produced.xmind"
        with zipfile.ZipFile(custom_pkg, "w", compression=zipfile.ZIP_STORED) as zf:
            zf.writestr("content.json", custom_json)
        p = run_cli(["export", str(custom_pkg), str(tmp / "custom-out.xmind")])
        expect(p.returncode == 0, p.stdout)
        with zipfile.ZipFile(tmp / "custom-out.xmind") as zf:
            content = json.loads(zf.read("content.json").decode("utf-8"))
        expect(content[0]["vendorExtra"] == {"a": 42}, "unknown sheet field lost")
        expect(content[0]["rootTopic"]["children"]["attached"][0]["title"] == "C1", "child title")
        expect(custom_src.is_file(), "fixture file still present")

        # 4. Error exit codes and clean error messages.
        bad_cases = [
            (["export", "only-one-arg.xmind"], 2, "usage:"),
            (["export", str(tmp / "missing.md"), str(tmp / "out.xmind")], 1, "cannot read file"),
            (["export", "fixtures/invalid/traversal.xmind", str(tmp / "evil-out.xmind")], 1, "parent-directory segment"),
        ]
        bad_md = tmp / "bad.md"
        bad_md.write_text("no sheet heading here\n", encoding="utf-8")
        bad_cases.append((["export", str(bad_md), str(tmp / "bad-out.xmind")], 1, "no sheet heading"))
        blocker = tmp / "blocker-file"
        blocker.write_text("regular file, not directory", encoding="utf-8")
        bad_cases.append((["export", str(md_path), str(blocker / "out.xmind")], 1, "cannot write output file"))
        # Help and unknown-subcommand contract (checked on real Node process exit codes).
        r_help = run_cli(["--help"])
        expect(r_help.returncode == 0, f"--help expected exit 0, got {r_help.returncode}: {r_help.stdout}")
        for sub in ("inspect", "fingerprint", "check", "markdown", "diff", "export", "lint", "fix"):
            expect(sub in r_help.stdout, f"--help missing subcommand {sub!r}: {r_help.stdout}")
        r_unknown = run_cli(["frobnicate"])
        expect(r_unknown.returncode == 2, f"unknown subcommand expected exit 2, got {r_unknown.returncode}")
        expect("usage:" in (r_unknown.stdout + r_unknown.stderr), "unknown subcommand must print usage")

        for args, expected_code, expected_substr in bad_cases:
            r = run_cli(args)
            combined = r.stdout + r.stderr
            expect(r.returncode == expected_code, f"{args}: expected exit {expected_code}, got {r.returncode}: {combined}")
            expect(expected_substr in combined, f"{args}: expected {expected_substr!r} in {combined!r}")
            expect("stack trace" not in combined.lower() and "at " not in r.stderr, f"unexpected stack trace: {r.stderr}")
            if "out.xmind" in str(args[-1]) and "bad-out" in str(args[-1]):
                expect(not Path(args[-1]).exists(), "failed export must not leave a partial output file")

        # 5. Corrupted DEFLATE payload in content.json must fail cleanly.
        #    The upstream bobzhang/zip inflate used to `panic` on invalid Huffman
        #    codes (bypassing `catch` and aborting Node with a stack trace).
        #    Decoding now goes through core `compress/flate`, which raises a
        #    catchable error reported as a normal validation failure.
        src_compressed = (ROOT / "fixtures/generated/minimal-deflate-9.xmind").read_bytes()
        with zipfile.ZipFile(ROOT / "fixtures/generated/minimal-deflate-9.xmind") as zf:
            content_info = next(i for i in zf.infolist() if i.filename == "content.json")
            expect(content_info.compress_type == zipfile.ZIP_DEFLATED, "fixture must be deflated")
        corrupted = bytearray(src_compressed)
        local_off = content_info.header_offset
        name_len = struct.unpack_from("<H", corrupted, local_off + 26)[0]
        extra_len = struct.unpack_from("<H", corrupted, local_off + 28)[0]
        payload_off = local_off + 30 + name_len + extra_len
        for k in range(min(4, content_info.compress_size)):
            corrupted[payload_off + k] ^= 0xA5
        corrupt_path = tmp / "corrupt-deflate.xmind"
        corrupt_path.write_bytes(bytes(corrupted))
        r_check = run_cli(["check", str(corrupt_path)])
        expect(r_check.returncode == 1, f"corrupt deflate: expected exit 1, got {r_check.returncode}: {r_check.stdout}\n{r_check.stderr}")
        expect(r_check.stdout.startswith("check: FAIL "), f"corrupt deflate stdout: {r_check.stdout!r}")
        expect(r_check.stderr == "", f"corrupt deflate wrote to stderr (panic?): {r_check.stderr!r}")
        expect("PanicError" not in r_check.stdout and "src/" not in r_check.stdout, r_check.stdout)
        corrupt_out = tmp / "corrupt-out.xmind"
        r_exp = run_cli(["export", str(corrupt_path), str(corrupt_out)])
        expect(r_exp.returncode == 1, f"corrupt export: expected exit 1, got {r_exp.returncode}: {r_exp.stdout}\n{r_exp.stderr}")
        expect(r_exp.stderr == "", f"corrupt export wrote to stderr (panic?): {r_exp.stderr!r}")
        expect(r_exp.stdout.startswith("error: "), f"corrupt export stdout: {r_exp.stdout!r}")
        expect(not corrupt_out.exists(), "corrupt export must not leave a partial output")

        # 6. A DEFLATE bomb whose header lies about the uncompressed size must be
        #    stopped during decoding by the 16 MiB streaming output budget, not
        #    inflated in full and rejected afterwards.
        bomb_raw = b"A" * 50_000_000
        compressor = zlib.compressobj(9, zlib.DEFLATED, -15)
        bomb_deflate = compressor.compress(bomb_raw) + compressor.flush()
        bomb_crc = zlib.crc32(bomb_raw) & 0xFFFFFFFF
        member = b"content.json"
        declared_size = 1024  # forged: real payload expands to 50,000,000 bytes
        local = (
            struct.pack(
                "<IHHHHHIIIHH",
                0x04034B50, 20, 0, 8, 0, 0,
                bomb_crc, len(bomb_deflate), declared_size, len(member), 0,
            )
            + member
            + bomb_deflate
        )
        cd_offset = len(local)
        central = (
            struct.pack(
                "<IHHHHHHIIIHHHHHII",
                0x02014B50, 20, 20, 0, 8, 0, 0,
                bomb_crc, len(bomb_deflate), declared_size, len(member), 0, 0, 0, 0, 0, 0,
            )
            + member
        )
        eocd = struct.pack("<IHHHHIIH", 0x06054B50, 0, 0, 1, 1, len(central), cd_offset, 0)
        bomb_path = tmp / "lying-size-bomb.xmind"
        bomb_path.write_bytes(local + central + eocd)
        expect(bomb_path.stat().st_size < 100_000, "bomb fixture should be small on disk")
        r_bomb = run_cli(["check", str(bomb_path)], timeout=20.0)
        expect(r_bomb.returncode == 1, f"bomb: expected exit 1, got {r_bomb.returncode}: {r_bomb.stdout}\n{r_bomb.stderr}")
        expect(r_bomb.stderr == "", f"bomb wrote to stderr (panic?): {r_bomb.stderr!r}")
        expect(
            "OutputLimitExceeded" in r_bomb.stdout or "exceeding limit" in r_bomb.stdout,
            f"bomb should hit the 16 MiB streaming budget, not a full inflate: {r_bomb.stdout!r}",
        )
        expect("src/" not in r_bomb.stdout and "FAILED: " not in r_bomb.stdout, r_bomb.stdout)

        # 7. Resource members (Thumbnails/, resources/, attachments/) survive
        #    conversion byte-for-byte and are listed in manifest.json.
        asset_src = ROOT / "fixtures/modern/real-app-fixture.xmind"
        asset_out = tmp / "real-assets.xmind"
        p = run_cli(["export", str(asset_src), str(asset_out)])
        expect(p.returncode == 0, p.stdout + p.stderr)
        expect(p.stdout.startswith("export: PASS format=content.json "), p.stdout)
        expect("members=4 " in p.stdout, p.stdout)
        with zipfile.ZipFile(asset_src) as zsrc, zipfile.ZipFile(asset_out) as zout:
            expect(zout.testzip() is None, "asset export zip CRC failed")
            names = sorted(zout.namelist())
            expect(
                names == ["Thumbnails/thumbnail.png", "content.json", "manifest.json", "metadata.json"],
                f"asset export members: {names}",
            )
            expect(
                zout.read("Thumbnails/thumbnail.png") == zsrc.read("Thumbnails/thumbnail.png"),
                "thumbnail bytes changed during export",
            )
            manifest = json.loads(zout.read("manifest.json").decode("utf-8"))
            expect(
                "Thumbnails/thumbnail.png" in manifest.get("file-entries", {}),
                "manifest must list preserved resource member",
            )
            src_content = json.loads(zsrc.read("content.json").decode("utf-8"))
            out_content = json.loads(zout.read("content.json").decode("utf-8"))
            expect(
                src_content[0]["rootTopic"]["title"] == out_content[0]["rootTopic"]["title"],
                "content changed during asset export",
            )
        asset_out2 = tmp / "real-assets-2.xmind"
        p = run_cli(["export", str(asset_out), str(asset_out2)])
        expect(p.returncode == 0, p.stdout)
        expect(asset_out.read_bytes() == asset_out2.read_bytes(), "asset re-export not byte-identical")

        # 8. Semantic linter: clean PASS output and FAIL exit code with stable code.
        p_lint = run_cli(["lint", "fixtures/generated/modern-relations.xmind"])
        expect(p_lint.returncode == 0, p_lint.stdout + p_lint.stderr)
        expect(p_lint.stdout.strip() == "lint: PASS sheets=1 errors=0 warnings=0", p_lint.stdout)
        bad_lint = tmp / "lint-bad.xmind"
        with zipfile.ZipFile(bad_lint, "w", compression=zipfile.ZIP_DEFLATED) as zf:
            zf.writestr(
                "content.json",
                json.dumps(
                    [{
                        "id": "s1",
                        "title": "Sheet",
                        "rootTopic": {"id": "root", "title": "Root"},
                        "relationships": [{"id": "r1", "end1Id": "root", "end2Id": "ghost", "title": "bad"}],
                    }]
                ),
            )
        p_lint = run_cli(["lint", str(bad_lint)])
        expect(p_lint.returncode == 1, f"lint expected exit 1, got {p_lint.returncode}: {p_lint.stdout}")
        expect(p_lint.stderr == "", f"lint wrote stderr: {p_lint.stderr!r}")
        expect(p_lint.stdout.startswith("lint: FAIL sheets=1 errors=1 warnings=0"), p_lint.stdout)
        expect("error[dangling-relationship]" in p_lint.stdout, p_lint.stdout)
        expect("r1" in p_lint.stdout and "ghost" in p_lint.stdout, p_lint.stdout)
        expect("src/" not in p_lint.stdout and "FAILED:" not in p_lint.stdout, p_lint.stdout)

        # 9. Machine-readable diff/lint output and completeness for ordering / rich notes.
        p_json = run_cli(["diff", "--json", "fixtures/modern/minimal.xmind", "fixtures/generated/minimal-reordered.xmind"])
        expect(p_json.returncode == 0, p_json.stdout + p_json.stderr)
        payload = json.loads(p_json.stdout)
        expect(payload == {"identical": True, "count": 0, "changes": []}, p_json.stdout)

        p_json = run_cli(["diff", "fixtures/modern/minimal.xmind", "--json", "fixtures/generated/minimal-diff.xmind"])
        expect(p_json.returncode == 1, f"diff expected exit 1, got {p_json.returncode}: {p_json.stdout}")
        expect(p_json.stderr == "", f"diff wrote stderr: {p_json.stderr!r}")
        payload = json.loads(p_json.stdout)
        expect(payload["identical"] is False and payload["count"] == 5, p_json.stdout)
        expect(len(payload["changes"]) == 5, p_json.stdout)
        expect({c["entity"] for c in payload["changes"]} == {"topic", "relationship"}, p_json.stdout)
        notes_change = next(c for c in payload["changes"] if c["field"] == "notes")
        expect(notes_change["topicId"] == "topic-q2" and notes_change["kind"] == "change", p_json.stdout)

        # Reordering siblings is a real change, not "identical".
        left_pkg = tmp / "order-left.xmind"
        right_pkg = tmp / "order-right.xmind"
        with zipfile.ZipFile(left_pkg, "w", compression=zipfile.ZIP_DEFLATED) as zf:
            zf.writestr("content.json", json.dumps([{
                "id": "s", "title": "S",
                "rootTopic": {"id": "r", "title": "R", "children": {"attached": [
                    {"id": "a", "title": "A"}, {"id": "b", "title": "B"}]}},
            }]))
        with zipfile.ZipFile(right_pkg, "w", compression=zipfile.ZIP_DEFLATED) as zf:
            zf.writestr("content.json", json.dumps([{
                "id": "s", "title": "S",
                "rootTopic": {"id": "r", "title": "R", "children": {"attached": [
                    {"id": "b", "title": "B"}, {"id": "a", "title": "A"}]}},
            }]))
        p_order = run_cli(["diff", "--json", str(left_pkg), str(right_pkg)])
        expect(p_order.returncode == 1, p_order.stdout)
        order_payload = json.loads(p_order.stdout)
        expect(order_payload["count"] == 1, p_order.stdout)
        expect(order_payload["changes"][0]["field"] == "child order", p_order.stdout)

        # Rich-note payload changes are visible even when plain text matches.
        rich_left = tmp / "rich-left.xmind"
        rich_right = tmp / "rich-right.xmind"
        for path, html in [(rich_left, "<b>hello</b>"), (rich_right, "<i>hello</i>")]:
            with zipfile.ZipFile(path, "w", compression=zipfile.ZIP_DEFLATED) as zf:
                zf.writestr("content.json", json.dumps([{
                    "id": "s", "title": "S",
                    "rootTopic": {"id": "r", "title": "R", "notes": {
                        "plain": {"content": "hello"}, "realHTML": {"content": html}}},
                }]))
        p_rich = run_cli(["diff", "--json", str(rich_left), str(rich_right)])
        expect(p_rich.returncode == 1, p_rich.stdout)
        rich_payload = json.loads(p_rich.stdout)
        expect(rich_payload["count"] == 1, p_rich.stdout)
        expect(rich_payload["changes"][0]["field"] == "notes.realHTML.content", p_rich.stdout)
        p_rich_text = run_cli(["diff", str(rich_left), str(rich_right)])
        expect("notes.realHTML.content" in p_rich_text.stdout, p_rich_text.stdout)

        # --json also covers lint, including clean and failing packages.
        p_lint_json = run_cli(["lint", "--json", str(bad_lint)])
        expect(p_lint_json.returncode == 1, p_lint_json.stdout)
        lint_payload = json.loads(p_lint_json.stdout)
        expect(lint_payload["ok"] is False and lint_payload["errors"] == 1, p_lint_json.stdout)
        expect(lint_payload["issues"][0]["code"] == "dangling-relationship", p_lint_json.stdout)
        p_lint_clean = run_cli(["lint", "--json", "fixtures/generated/modern-relations.xmind"])
        expect(p_lint_clean.returncode == 0, p_lint_clean.stdout)
        expect(json.loads(p_lint_clean.stdout)["ok"] is True, p_lint_clean.stdout)

        # 10. ZIP local-header/central-directory desync and XML entity safety
        # regression cases (all must fail cleanly, never panic or write output).
        def expect_clean_check_fail(path: Path, needle: str) -> None:
            p_c = run_cli(["check", str(path)])
            expect(p_c.returncode == 1, f"{path.name}: expected exit 1, got {p_c.returncode}: {p_c.stdout}")
            expect(p_c.stdout.startswith("check: FAIL "), f"{path.name}: unexpected stdout: {p_c.stdout!r}")
            expect(needle in p_c.stdout, f"{path.name}: expected {needle!r} in {p_c.stdout!r}")
            expect(p_c.stderr == "", f"{path.name}: non-empty stderr: {p_c.stderr!r}")
            expect("src/" not in p_c.stdout, f"{path.name}: internal location leaked")

        def local_name_span(buf: bytes, member_name: bytes) -> tuple[int, int, int]:
            with zipfile.ZipFile(io.BytesIO(buf)) as zf:
                off = zf.getinfo(member_name.decode("utf-8")).header_offset
            nl = struct.unpack_from("<H", buf, off + 26)[0]
            xl = struct.unpack_from("<H", buf, off + 28)[0]
            return off, nl, off + 30 + nl + xl

        sec_base = tmp / "sec-base.xmind"
        with zipfile.ZipFile(sec_base, "w", compression=zipfile.ZIP_STORED) as zf:
            zf.writestr("content.json", json.dumps([{
                "id": "s", "title": "S", "rootTopic": {"id": "r", "title": "R"}
            }]).encode("utf-8"))
            zf.writestr("manifest.json", b"{}")
            zf.writestr("extra-utf8-café-中文.txt", b"extra-bytes")
        p_utf8_extra = run_cli(["check", str(sec_base)])
        expect(p_utf8_extra.returncode == 0, f"valid UTF-8 non-ASCII extra member must pass: {p_utf8_extra.stdout}")
        expect(p_utf8_extra.stdout.startswith("check: PASS format=content.json"), p_utf8_extra.stdout)

        raw_base = sec_base.read_bytes()
        content_name = b"content.json"
        assert len(content_name) == 12
        evil_local_name = b"../evil.json"
        assert len(evil_local_name) == 12

        # (a) Local header name differs from central directory (../ traversal hidden locally).
        b1 = bytearray(raw_base)
        l_off, l_nl, _ = local_name_span(b1, content_name)
        b1[l_off + 30:l_off + 30 + l_nl] = evil_local_name
        p1 = tmp / "local-name-mismatch.xmind"
        p1.write_bytes(b1)
        expect_clean_check_fail(p1, "Local header file name mismatch")

        # (b) Two central entries' local data ranges overlap (enlarge central csize of entry 1).
        b2 = bytearray(raw_base)
        with zipfile.ZipFile(io.BytesIO(bytes(b2))) as zf:
            info_c = zf.getinfo("content.json")
            info_m = zf.getinfo("manifest.json")
            off_c, off_m = info_c.header_offset, info_m.header_offset
        cd1 = b2.find(b"PK\x01\x02")
        cd2 = b2.find(b"PK\x01\x02", cd1 + 4)
        cd_c = cd1 if struct.unpack_from("<I", b2, cd1 + 42)[0] == off_c else cd2
        _, _, data_start_c = local_name_span(b2, content_name)
        new_csize = off_m - data_start_c + 32
        struct.pack_into("<I", b2, cd_c + 20, new_csize)
        p2 = tmp / "overlapping-ranges.xmind"
        p2.write_bytes(b2)
        expect_clean_check_fail(p2, "Overlapping local member ranges")

        # (c) Two central entries point to the same local header offset.
        b3 = bytearray(raw_base)
        with zipfile.ZipFile(io.BytesIO(bytes(b3))) as zf:
            off_c = zf.getinfo("content.json").header_offset
            off_m = zf.getinfo("manifest.json").header_offset
        cd1 = b3.find(b"PK\x01\x02")
        cd2 = b3.find(b"PK\x01\x02", cd1 + 4)
        cd_m = cd1 if struct.unpack_from("<I", b3, cd1 + 42)[0] == off_m else cd2
        struct.pack_into("<I", b3, cd_m + 42, off_c)
        p3 = tmp / "aliased-local-offset.xmind"
        p3.write_bytes(b3)
        p3_res = run_cli(["check", str(p3)])
        expect(p3_res.returncode == 1 and p3_res.stdout.startswith("check: FAIL "), f"aliased offset not rejected: {p3_res.stdout!r}")
        expect(p3_res.stderr == "", f"aliased offset wrote stderr: {p3_res.stderr!r}")

        # (d) XML external entities (XXE local file / network SSRF) are never resolved.
        for label, sysid, forbidden in [
            ("xxe-file", "file:///etc/passwd", "root:"),
            ("xxe-http", "http://127.0.0.1:1/secret", "error opening"),
        ]:
            xml = (
                '<?xml version="1.0"?><!DOCTYPE xmap-content [<!ENTITY xxe SYSTEM "'
                + sysid
                + '">]><xmap-content xmlns="urn:xmind:xmap:xmlns:content:2.0">'
                '<sheet id="s"><topic id="r"><title>&xxe;</title></topic></sheet></xmap-content>'
            )
            src_x = tmp / f"{label}.xmind"
            out_x = tmp / f"{label}-out.xmind"
            with zipfile.ZipFile(src_x, "w") as zf:
                zf.writestr("content.xml", xml.encode("utf-8"))
            p_xxe = run_cli(["export", str(src_x), str(out_x)])
            expect(p_xxe.returncode == 1, f"{label}: XXE not rejected: {p_xxe.stdout}")
            expect(p_xxe.stderr == "", f"{label}: stderr non-empty: {p_xxe.stderr!r}")
            expect(not out_x.exists(), f"{label}: partial output file left behind")
            expect(forbidden not in p_xxe.stdout, f"{label}: forbidden content in stdout")

        # (e) Billion-laughs entity chain is stopped by the bounded expansion budget
        # (Milky2018/xml: 262,144 chars document-wide, depth <= 32).
        decls = ['<!ENTITY e1 "0123456789abcdefgh">']
        for n in range(2, 7):
            prev = f"&e{n - 1};"
            decls.append(f'<!ENTITY e{n} "' + prev * 10 + '">')
        bomb_xml = (
            '<?xml version="1.0"?><!DOCTYPE r [' + "".join(decls) + ']>' + '\n' + ''
        )
        # Rebuild exact line to avoid any extra characters in bomb_xml:
        bomb_xml = (
            '<?xml version="1.0"?><!DOCTYPE r [' + "".join(decls) + ']>'
            '<xmap-content xmlns="urn:xmind:xmap:xmlns:content:2.0">'
            '<sheet id="s"><topic id="r"><title>&e6;</title></topic></sheet></xmap-content>'
        )
        assert len(bomb_xml) < 1024
        bomb_src = tmp / "billion-laughs.xmind"
        bomb_out = tmp / "billion-laughs-out.xmind"
        with zipfile.ZipFile(bomb_src, "w", compression=zipfile.ZIP_DEFLATED) as zf:
            zf.writestr("content.xml", bomb_xml.encode("utf-8"))
        p_bomb = run_cli(["export", str(bomb_src), str(bomb_out)])
        expect(p_bomb.returncode == 1, f"billion laughs not rejected: {p_bomb.stdout}")
        expect("entity expansion limit exceeded" in p_bomb.stdout, p_bomb.stdout)
        expect(p_bomb.stderr == "", f"billion laughs stderr: {p_bomb.stderr!r}")
        expect(not bomb_out.exists(), "billion laughs partial output left behind")

    print("export-cli: PASS (legacy->modern, markdown loop, unknown fields, deterministic bytes, error codes, corrupt deflate, deflate bomb, asset preservation, semantic lint, diff/lint --json, rich-note fidelity, python zipfile, zip desync/XXE/entity-budget hardening)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
