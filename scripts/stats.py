#!/usr/bin/env python3
"""Single source of truth for the project's source-line statistics.

Counts only src/**/*.mbt, excluding *_test.mbt. "Effective" means non-blank,
non-line-comment lines. Test files, examples, generated code, README and
fixtures are not counted.
"""

from __future__ import annotations

from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / "src"


def main() -> None:
    files = sorted(
        path for path in SRC.rglob("*.mbt") if not path.name.endswith("_test.mbt")
    )
    raw = effective = 0
    print("file\traw\teffective")
    for path in files:
        lines = path.read_text(encoding="utf-8").splitlines()
        raw += len(lines)
        file_effective = sum(
            1
            for line in lines
            if line.strip() and not line.strip().startswith("//")
        )
        effective += file_effective
        print(f"{path.relative_to(ROOT)}\t{len(lines)}\t{file_effective}")
    print(f"TOTAL\t{raw}\t{effective}")


if __name__ == "__main__":
    main()
