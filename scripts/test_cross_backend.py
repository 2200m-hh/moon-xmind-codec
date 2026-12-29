#!/usr/bin/env python3
"""Cross-backend byte-identical `.xmind` export gate.

Verifies that for every valid fixture / pinned external corpus package the
`js` release CLI, `native` release CLI and fresh `wasm-gc` web exporter produce
byte-identical `.xmind` files (and that `metadata.json` `creator.version`
matches `moon.mod`, catching stale wasm builds). Also verifies invalid inputs
are rejected on all three backends and native re-export is a byte fixed point.

Uses only Python stdlib plus Node.js and Bash (for `scripts/build-web.sh`).
"""

from __future__ import annotations

import io
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]

WASM_RUNNER_MJS = r"""
import fs from "node:fs";
import process from "node:process";

const [wasmPath, jobsPath, resultsPath] = process.argv.slice(2);
const mod = new WebAssembly.Module(fs.readFileSync(wasmPath));
const imports = WebAssembly.Module.imports(mod);
if (imports.length !== 0) {
  throw new Error(`wasm module must have zero imports, got ${imports.length}`);
}
const instance = await WebAssembly.instantiate(mod, {});
const ex = instance.exports;

function pushBytes(bytes) {
  ex.xmind_reset_input();
  for (let i = 0; i < bytes.length; i++) {
    ex.xmind_push_byte(bytes[i]);
  }
}

function readOut(lenFn, byteFn) {
  const n = lenFn();
  const out = new Uint8Array(n);
  for (let i = 0; i < n; i++) out[i] = byteFn(i);
  return out;
}

const jobs = JSON.parse(fs.readFileSync(jobsPath, "utf8"));
const results = [];
for (const job of jobs) {
  pushBytes(fs.readFileSync(job.input));
  const rc = ex.xmind_export_xmind();
  if (rc === 0) {
    const bytes = readOut(ex.xmind_get_export_len, ex.xmind_get_export_byte);
    fs.writeFileSync(job.out, bytes);
    results.push({ id: job.id, rc });
  } else {
    const msg = readOut(ex.xmind_get_error_len, ex.xmind_get_error_byte);
    fs.writeFileSync(job.err, msg);
    results.push({ id: job.id, rc });
  }
}
fs.writeFileSync(resultsPath, JSON.stringify(results));
"""


def expect(cond: bool, msg: str) -> None:
    if not cond:
        raise AssertionError(msg)


def metadata_version(zip_bytes: bytes) -> str | None:
    with zipfile.ZipFile(io.BytesIO(zip_bytes)) as zf:
        expect(zf.testzip() is None, "exported ZIP CRC failed")
        meta = json.loads(zf.read("metadata.json").decode("utf-8"))
        return meta.get("creator", {}).get("version")


def main() -> int:
    moon = (
        os.environ.get("MOON")
        or shutil.which("moon")
        or str(Path.home() / ".moon/bin/moon")
    )
    node = shutil.which("node")
    bash = shutil.which("bash")
    if not node or not bash:
        raise RuntimeError("node and bash are required for cross-backend export test")

    # Always rebuild all three backends from current sources so a stale wasm or
    # stale CLI binary can never silently produce a false match.
    subprocess.run(
        [moon, "build", "--target", "js,native", "--release", "--deny-warn"],
        cwd=ROOT,
        check=True,
    )
    subprocess.run(
        [bash, "scripts/build-web.sh"],
        cwd=ROOT,
        check=True,
    )

    cli_js = ROOT / "_build/js/release/build/cmd/cmd.js"
    cli_nat = ROOT / "_build/native/release/build/cmd/cmd.exe"
    wasm_path = ROOT / "web/xmind-codec.wasm"
    for p in (cli_js, cli_nat, wasm_path):
        expect(p.is_file(), f"missing built artifact: {p}")

    mod_text = (ROOT / "moon.mod").read_text(encoding="utf-8")
    vm = re.search(r'^version\s*=\s*"([^"]+)"', mod_text, re.M)
    expect(vm is not None, "moon.mod version field not found")
    expected_version = vm.group(1)
    expect(
        f'"{expected_version}"' in (ROOT / "src/lib.mbt").read_text(encoding="utf-8"),
        "src/lib.mbt version() disagrees with moon.mod",
    )

    patterns = [
        ("fixtures/modern", "*.xmind"),
        ("fixtures/legacy", "*.xmind"),
        ("fixtures/generated", "*.xmind"),
        ("fixtures/invalid", "*.xmind"),
    ]
    inputs: list[Path] = []
    for sub, pat in patterns:
        d = ROOT / sub
        if d.is_dir():
            inputs.extend(sorted(d.glob(pat)))
    corpus_dir = ROOT / "fixtures/corpus"
    has_corpus = corpus_dir.is_dir() and any(corpus_dir.glob("*.xmind"))
    if has_corpus:
        inputs.extend(sorted(corpus_dir.glob("*.xmind")))

    expect(len(inputs) >= 20, f"unexpectedly few input fixtures: {len(inputs)}")

    with tempfile.TemporaryDirectory(prefix="xmind-xbackend-") as tmp_str:
        tmp = Path(tmp_str)
        runner = tmp / "wasm_runner.mjs"
        runner.write_text(WASM_RUNNER_MJS, encoding="utf-8")
        jobs = []
        for i, src in enumerate(inputs):
            jobs.append(
                {
                    "id": i,
                    "input": str(src),
                    "out": str(tmp / f"{i}.wasm.xmind"),
                    "err": str(tmp / f"{i}.wasm.err"),
                }
            )
        jobs_path = tmp / "jobs.json"
        results_path = tmp / "results.json"
        jobs_path.write_text(json.dumps(jobs), encoding="utf-8")
        r_run = subprocess.run(
            [node, str(runner), str(wasm_path), str(jobs_path), str(results_path)],
            cwd=ROOT,
            capture_output=True,
            text=True,
        )
        if r_run.returncode != 0:
            raise RuntimeError(f"wasm batch runner failed:\n{r_run.stdout}\n{r_run.stderr}")
        wasm_results = {r["id"]: r["rc"] for r in json.loads(results_path.read_text())}

        valid_count = 0
        invalid_count = 0
        for job, src in zip(jobs, inputs):
            i = job["id"]
            out_js = tmp / f"{i}.js.xmind"
            out_nat = tmp / f"{i}.nat.xmind"
            out_fix2 = tmp / f"{i}.nat2.xmind"

            r_js = subprocess.run(
                [node, str(cli_js), "export", str(src), str(out_js)],
                cwd=ROOT,
                capture_output=True,
                text=True,
                timeout=60,
            )
            r_nat = subprocess.run(
                [str(cli_nat), "export", str(src), str(out_nat)],
                cwd=ROOT,
                capture_output=True,
                text=True,
                timeout=60,
            )
            wasm_rc = wasm_results[i]
            name = str(src.relative_to(ROOT))

            if r_js.returncode == 0:
                expect(r_nat.returncode == 0, f"{name}: native failed but js passed: {r_nat.stdout}")
                expect(wasm_rc == 0, f"{name}: wasm-gc failed but js passed")
                b_js = out_js.read_bytes()
                b_nat = out_nat.read_bytes()
                b_wasm = Path(job["out"]).read_bytes()
                expect(b_js == b_nat, f"{name}: js vs native export bytes differ")
                expect(b_js == b_wasm, f"{name}: js vs wasm-gc export bytes differ")
                for label, data in (("js", b_js), ("native", b_nat), ("wasm-gc", b_wasm)):
                    mv = metadata_version(data)
                    expect(
                        mv == expected_version,
                        f"{name}: {label} metadata version {mv} != {expected_version} (stale build?)",
                    )
                r_fix2 = subprocess.run(
                    [str(cli_nat), "export", str(out_nat), str(out_fix2)],
                    cwd=ROOT,
                    capture_output=True,
                    text=True,
                    timeout=60,
                )
                expect(r_fix2.returncode == 0, f"{name}: native re-export failed")
                expect(out_fix2.read_bytes() == b_nat, f"{name}: native re-export not fixed point")
                valid_count += 1
            else:
                expect(r_nat.returncode != 0, f"{name}: js rejected but native accepted")
                expect(wasm_rc != 0, f"{name}: js rejected but wasm-gc accepted")
                expect(
                    r_js.stderr == "" and r_nat.stderr == "",
                    f"{name}: stderr not clean on invalid input: {r_js.stderr!r} {r_nat.stderr!r}",
                )
                invalid_count += 1

    min_valid = 30 if has_corpus else 10
    expect(valid_count >= min_valid, f"too few valid packages compared: {valid_count}")
    expect(invalid_count >= 1, "no invalid package exercised in cross-backend gate")

    print(
        f"cross-backend: PASS ({valid_count} valid packages byte-identical across "
        f"js/native/wasm-gc, metadata version={expected_version}, "
        f"{invalid_count} invalid rejected on all 3, native fixed point verified)"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
