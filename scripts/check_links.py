#!/usr/bin/env python3
"""Check local Markdown links in README/docs. External URLs are skipped."""

from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
FILES = [ROOT / "README.md", *sorted((ROOT / "docs").glob("*.md"))]
LINK = re.compile(r"\[[^\]]*\]\(([^)]+)\)")


def main() -> int:
    missing: list[tuple[Path, str]] = []
    for path in FILES:
        text = path.read_text(encoding="utf-8")
        for target in LINK.findall(text):
            target = target.split("#", 1)[0].strip()
            if not target or target.startswith(("http://", "https://", "mailto:")):
                continue
            candidate = (path.parent / target).resolve()
            if not candidate.exists():
                missing.append((path.relative_to(ROOT), target))
    if missing:
        for source, target in missing:
            print(f"MISSING {source} -> {target}")
        return 1
    print(f"links: PASS ({len(FILES)} files)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
