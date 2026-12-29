#!/usr/bin/env python3
"""Reproducible end-to-end CLI benchmark on synthetic large `.xmind` packages.

Builds deterministic modern `.xmind` files with N topics (N in 2000, 4000, 8000,
16000) plus 80-char titles in a temporary directory, builds the native CLI once,
and measures wall-clock time for `fingerprint` and `export` (best of 3 runs after
one warmup run). No third-party Python packages are required.
"""

from __future__ import annotations

import json
import shutil
import statistics
import subprocess
import tempfile
import time
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def build_fixture(path: Path, topics: int) -> None:
    title = "Roadmap milestone title with unicode 中文测试 and details 0123456789"
    children = [
        {"id": f"t{i}", "title": f"{title} {i}", "children": {}}
        for i in range(topics - 1)
    ]
    root = {"id": "t-root", "title": "Root", "children": {"attached": children}}
    sheet = [{"id": "s1", "title": "Bench", "rootTopic": root}]
    content = json.dumps(sheet, ensure_ascii=False).encode("utf-8")
    manifest = json.dumps({"file-entries": {"content.json": {}}}).encode("utf-8")
    metadata = b'{"creator":{"name":"benchmark"}}'
    with zipfile.ZipFile(path, "w", compression=zipfile.ZIP_DEFLATED) as zf:
        zf.writestr("content.json", content)
        zf.writestr("metadata.json", metadata)
        zf.writestr("manifest.json", manifest)


def run_timed(cmd: list[str]) -> tuple[float, str]:
    # Warmup (page cache, cold loader) is not timed.
    subprocess.run(cmd, cwd=ROOT, capture_output=True, check=True)
    times: list[float] = []
    last_out = ""
    for _ in range(3):
        t0 = time.perf_counter()
        proc = subprocess.run(cmd, cwd=ROOT, capture_output=True, check=True)
        times.append((time.perf_counter() - t0) * 1000.0)
        last_out = proc.stdout.decode("utf-8", errors="replace").strip()
    return min(times), last_out


def main() -> int:
    moon = shutil.which("moon") or str(Path.home() / ".moon/bin/moon")
    subprocess.run([moon, "build", "--target", "native", "--deny-warn"], cwd=ROOT, check=True)
    binary = ROOT / "_build/native/debug/build/cmd/cmd.exe"
    if not binary.is_file():
        raise SystemExit(f"missing native CLI binary: {binary}")

    results: list[dict[str, object]] = []
    with tempfile.TemporaryDirectory(prefix="xmind-bench-") as tmp:
        tmp_path = Path(tmp)
        for n in (2000, 4000, 8000, 16000):
            src = tmp_path / f"bench-{n}.xmind"
            dst = tmp_path / f"bench-{n}-out.xmind"
            build_fixture(src, n)
            fp_ms, fp_out = run_timed([str(binary), "fingerprint", str(src)])
            ex_ms, _ = run_timed([str(binary), "export", str(src), str(dst)])
            with zipfile.ZipFile(src) as zf:
                raw_bytes = len(zf.read("content.json"))
            results.append(
                {
                    "topics": n,
                    "content_json_bytes": raw_bytes,
                    "fingerprint_ms": round(fp_ms, 2),
                    "export_ms": round(ex_ms, 2),
                    "digest_prefix": fp_out.strip()[:12],
                }
            )

    print("topics\tcontent_kb\tfingerprint_ms\texport_ms")
    for row in results:
        print(
            f"{row['topics']}\t{int(row['content_json_bytes']) / 1024:.0f}\t"
            f"{row['fingerprint_ms']:.2f}\t{row['export_ms']:.2f}"
        )
    print("json:", json.dumps(results, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
