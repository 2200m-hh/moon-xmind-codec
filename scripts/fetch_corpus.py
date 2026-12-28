#!/usr/bin/env python3
"""Download and verify the pinned external `.xmind` sample corpus.

The binary `.xmind` files are third-party artifacts, so they are not committed
to this repository. Instead `fixtures/external-corpus.json` pins each file's
source repository, commit SHA, raw URL and full SHA-256. This script fetches
them into the gitignored `fixtures/corpus/` directory and verifies size and
hash. `--check` verifies an existing download without touching the network.

Uses only the Python standard library. Exits non-zero on any missing file,
mismatch or download failure.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MANIFEST_PATH = ROOT / "fixtures/external-corpus.json"
CORPUS_DIR = ROOT / "fixtures/corpus"


def load_manifest() -> dict:
    with MANIFEST_PATH.open("r", encoding="utf-8") as handle:
        manifest = json.load(handle)
    if manifest.get("schema") != 1 or not isinstance(manifest.get("samples"), list):
        raise ValueError(f"{MANIFEST_PATH}: unexpected manifest schema")
    return manifest


def sha256_bytes(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def verify_entry(entry: dict, path: Path) -> str | None:
    """Return None when `path` matches the manifest entry, else an error string."""
    if not path.is_file():
        return f"missing file {path}"
    data = path.read_bytes()
    if len(data) != entry["bytes"]:
        return f"size mismatch for {entry['id']}: expected {entry['bytes']}, got {len(data)}"
    digest = sha256_bytes(data)
    if digest != entry["sha256"]:
        return f"sha256 mismatch for {entry['id']}: expected {entry['sha256']}, got {digest}"
    return None


def download(entry: dict, dest: Path, attempts: int = 3) -> None:
    last_error: Exception | None = None
    for attempt in range(attempts):
        try:
            request = urllib.request.Request(
                entry["url"],
                headers={"User-Agent": "moon-xmind-codec-corpus-fetcher/1.0"},
            )
            with urllib.request.urlopen(request, timeout=30) as response:
                data = response.read()
            if len(data) > 20_000_000:
                raise ValueError(f"refusing oversized download ({len(data)} bytes)")
            tmp = dest.with_suffix(dest.suffix + ".part")
            tmp.write_bytes(data)
            error = verify_entry(entry, tmp)
            if error is not None:
                tmp.unlink(missing_ok=True)
                raise ValueError(error)
            tmp.replace(dest)
            return
        except (urllib.error.URLError, TimeoutError, ValueError) as exc:
            last_error = exc
            if attempt + 1 < attempts:
                time.sleep(1 + attempt)
    raise RuntimeError(f"failed to fetch {entry['id']} from {entry['url']}: {last_error}")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--check",
        action="store_true",
        help="verify already-downloaded files without touching the network",
    )
    parser.add_argument("--quiet", action="store_true", help="only print errors and the summary")
    args = parser.parse_args()

    manifest = load_manifest()
    entries = manifest["samples"]
    errors: list[str] = []

    if args.check:
        for entry in entries:
            error = verify_entry(entry, CORPUS_DIR / entry["file"])
            if error is not None:
                errors.append(error)
        if errors:
            for error in errors:
                print(f"corpus-check: ERROR {error}", file=sys.stderr)
            print(
                "corpus-check: FAIL (run `python3 scripts/fetch_corpus.py` to download)",
                file=sys.stderr,
            )
            return 1
        if not args.quiet:
            print(f"corpus-check: PASS ({len(entries)} files verified by SHA-256)")
        return 0

    CORPUS_DIR.mkdir(parents=True, exist_ok=True)
    downloaded = 0
    cached = 0
    for entry in entries:
        dest = CORPUS_DIR / entry["file"]
        if verify_entry(entry, dest) is None:
            cached += 1
            continue
        download(entry, dest)
        downloaded += 1
        if not args.quiet:
            print(f"corpus: fetched {entry['id']} ({entry['bytes']} bytes)")
    for entry in entries:
        error = verify_entry(entry, CORPUS_DIR / entry["file"])
        if error is not None:
            errors.append(error)
    if errors:
        for error in errors:
            print(f"corpus: ERROR {error}", file=sys.stderr)
        return 1
    print(
        f"corpus: PASS ({len(entries)} pinned external samples, "
        f"{downloaded} downloaded, {cached} cached, SHA-256 verified)"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())