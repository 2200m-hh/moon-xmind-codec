#!/usr/bin/env python3
"""Regenerate the derived .xmind fixtures from the committed minimal sample.

Only the `content.json` member is read; the source archive is never modified.
No network access is used. ZIP members use a fixed timestamp so reruns are
byte-stable.
"""

from __future__ import annotations

import json
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "fixtures" / "modern" / "minimal.xmind"
OUT = ROOT / "fixtures" / "generated"
INVALID = ROOT / "fixtures" / "invalid"


def _write_member(archive: zipfile.ZipFile, name: str, data: bytes) -> None:
    info = zipfile.ZipInfo(name, date_time=(2026, 1, 1, 0, 0, 0))
    info.compress_type = archive.compression
    info.create_system = 0  # deterministic across Linux/macOS/Windows
    info.external_attr = 0o644 << 16
    archive.writestr(info, data)


def _reverse_object_keys(value):
    if isinstance(value, dict):
        return {key: _reverse_object_keys(value[key]) for key in reversed(list(value))}
    if isinstance(value, list):
        return [_reverse_object_keys(item) for item in value]
    return value


def main() -> None:
    with zipfile.ZipFile(SOURCE) as archive:
        content = archive.read("content.json")

    OUT.mkdir(parents=True, exist_ok=True)

    variants = {
        "minimal-deflate-1.xmind": (zipfile.ZIP_DEFLATED, 1),
        "minimal-deflate-9.xmind": (zipfile.ZIP_DEFLATED, 9),
        "minimal-stored.xmind": (zipfile.ZIP_STORED, None),
    }
    for name, (compression, level) in variants.items():
        with zipfile.ZipFile(
            OUT / name, "w", compression=compression, compresslevel=level
        ) as archive:
            _write_member(archive, "content.json", content)

    with zipfile.ZipFile(
        OUT / "minimal-extra-member.xmind",
        "w",
        compression=zipfile.ZIP_DEFLATED,
        compresslevel=9,
    ) as archive:
        _write_member(archive, "content.json", content)
        _write_member(archive, "metadata.json", b'{"dataStructureVersion":"3"}')

    # Malicious input: two central-directory entries with the same name.
    # The ZIP library collapses them into one member, so load_bytes must
    # reject the package by comparing the EOCD count with the member count.
    INVALID.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(
        INVALID / "duplicate-content.xmind",
        "w",
        compression=zipfile.ZIP_DEFLATED,
        compresslevel=9,
    ) as archive:
        _write_member(archive, "content.json", content)
        _write_member(archive, "content.json", content)

    data = json.loads(content)
    reordered = json.dumps(
        _reverse_object_keys(data),
        ensure_ascii=False,
        separators=(",", ":"),
    ).encode("utf-8")
    with zipfile.ZipFile(
        OUT / "minimal-reordered.xmind",
        "w",
        compression=zipfile.ZIP_DEFLATED,
        compresslevel=9,
    ) as archive:
        _write_member(archive, "content.json", reordered)

    data[0]["rootTopic"]["title"] = "Roadmap Changed"
    changed = json.dumps(data, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
    with zipfile.ZipFile(
        OUT / "minimal-changed.xmind",
        "w",
        compression=zipfile.ZIP_DEFLATED,
        compresslevel=9,
    ) as archive:
        _write_member(archive, "content.json", changed)

    diff_data = [
        {
            "id": "sheet-roadmap",
            "title": "Roadmap",
            "rootTopic": {
                "id": "topic-root",
                "title": "Roadmap",
                "children": {
                    "attached": [
                        {
                            "id": "topic-q2",
                            "title": "Q2",
                            "notes": {
                                "plain": {"content": "Q2 notes for the diff demo."}
                            },
                            "children": {
                                "attached": [
                                    {"id": "topic-refund", "title": "Refund"}
                                ]
                            },
                        },
                        {"id": "topic-q3", "title": "Q3"},
                    ]
                },
            },
            "relationships": [
                {
                    "id": "rel-q2-q3",
                    "end1Id": "topic-q2",
                    "end2Id": "topic-q3",
                    "title": "Q2 to Q3",
                }
            ],
        }
    ]
    diff_json = json.dumps(
        diff_data, ensure_ascii=False, separators=(",", ":")
    ).encode("utf-8")
    with zipfile.ZipFile(
        OUT / "minimal-diff.xmind",
        "w",
        compression=zipfile.ZIP_DEFLATED,
        compresslevel=9,
    ) as archive:
        _write_member(archive, "content.json", diff_json)

    relations = [
        {
            "id": "sheet-relations",
            "title": "Relations",
            "rootTopic": {
                "id": "root",
                "title": "Root",
                "children": {
                    "attached": [
                        {
                            "id": "a",
                            "title": "A",
                            "boundaries": [
                                {"id": "b1", "title": "Group A", "range": "(0,1)"}
                            ],
                            "summaries": [
                                {"id": "sm1", "range": "(0,1)", "topicId": "sum1"}
                            ],
                            "children": {
                                "attached": [
                                    {"id": "a1", "title": "A1"},
                                    {"id": "a2", "title": "A2"},
                                ],
                                "summary": [{"id": "sum1", "title": "Summary of A"}],
                            },
                        },
                        {"id": "b", "title": "B"},
                    ]
                },
            },
            "relationships": [
                {"id": "rel1", "end1Id": "a", "end2Id": "b", "title": "A to B"}
            ],
        }
    ]
    relations_json = json.dumps(
        relations, ensure_ascii=False, separators=(",", ":")
    ).encode("utf-8")
    with zipfile.ZipFile(
        OUT / "modern-relations.xmind",
        "w",
        compression=zipfile.ZIP_DEFLATED,
        compresslevel=9,
    ) as archive:
        _write_member(archive, "content.json", relations_json)

    # Repeated ids: diff must align duplicates by document order. Each pair
    # differs in exactly one field of the *second* duplicate.
    def _dump(value) -> bytes:
        return json.dumps(value, ensure_ascii=False, separators=(",", ":")).encode(
            "utf-8"
        )

    def _write(name: str, payload: bytes) -> None:
        with zipfile.ZipFile(
            OUT / name, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=9
        ) as archive:
            _write_member(archive, "content.json", payload)

    duplicate_topics = [
        {
            "id": "sheet-dup",
            "title": "S",
            "rootTopic": {
                "id": "root",
                "title": "R",
                "children": {
                    "attached": [
                        {"id": "dup", "title": "A"},
                        {"id": "dup", "title": "B"},
                    ]
                },
            },
        }
    ]
    _write("duplicate-id-left.xmind", _dump(duplicate_topics))
    changed = json.loads(json.dumps(duplicate_topics))
    changed[0]["rootTopic"]["children"]["attached"][1]["title"] = "C"
    _write("duplicate-id-right.xmind", _dump(changed))

    duplicate_sheets = [
        {"id": "sheet-dup", "title": "First", "rootTopic": {"id": "r1", "title": "R1"}},
        {"id": "sheet-dup", "title": "Second", "rootTopic": {"id": "r2", "title": "R2"}},
    ]
    _write("duplicate-sheet-left.xmind", _dump(duplicate_sheets))
    changed = json.loads(json.dumps(duplicate_sheets))
    changed[1]["rootTopic"]["title"] = "R2 changed"
    _write("duplicate-sheet-right.xmind", _dump(changed))

    duplicate_relations = [
        {
            "id": "sheet-rel",
            "title": "R",
            "rootTopic": {
                "id": "root",
                "title": "Root",
                "children": {
                    "attached": [{"id": "a", "title": "A"}, {"id": "b", "title": "B"}]
                },
            },
            "relationships": [
                {"id": "rel", "end1Id": "a", "end2Id": "b", "title": "first"},
                {"id": "rel", "end1Id": "b", "end2Id": "a", "title": "second"},
            ],
        }
    ]
    _write("duplicate-rel-left.xmind", _dump(duplicate_relations))
    changed = json.loads(json.dumps(duplicate_relations))
    changed[0]["relationships"][1]["title"] = "second changed"
    _write("duplicate-rel-right.xmind", _dump(changed))

    lint_doc = [
        {
            "id": "sheet-lint",
            "title": "Lint Demo",
            "rootTopic": {
                "id": "root",
                "title": "质量检查",
                "labels": ["demo", "demo"],
                "children": {
                    "attached": [
                        {
                            "id": "plan",
                            "title": "计划",
                            "boundaries": [
                                {"id": "b-range", "title": "Plan group", "range": "(0,3)"}
                            ],
                            "children": {
                                "attached": [
                                    {"id": "p1", "title": "调研"},
                                    {"id": "p2", "title": "设计"},
                                ]
                            },
                        },
                        {"id": "plan", "title": "重复 ID 的节点"},
                        {"id": "empty", "title": ""},
                    ]
                },
            },
            "relationships": [
                {"id": "rel-ok", "end1Id": "plan", "end2Id": "root", "title": "valid"},
                {"id": "rel-bad", "end1Id": "plan", "end2Id": "ghost", "title": "dangling"},
            ],
        }
    ]
    _write("modern-lint-issues.xmind", _dump(lint_doc))

    _write_zip_spoof_fixtures()

    for path in sorted(OUT.glob("*.xmind")):
        print(f"{path.relative_to(ROOT)}\t{path.stat().st_size} bytes")


def _find_eocd(data: bytes) -> int:
    for i in range(len(data) - 22, max(-1, len(data) - 65557), -1):
        if data[i : i + 4] == b"PK\x05\x06":
            return i
    raise RuntimeError("no EOCD")


def _write_zip_spoof_fixtures() -> None:
    """Deterministic malformed packages for the two ZIP-spoofing regressions."""
    import struct

    # 1) Two content.json entries with a forged EOCD count of 1.
    dup = bytearray()
    safe = b'{"id":"s","title":"Safe","rootTopic":{"id":"r","title":"T"}}'
    evil = b'{"id":"s","title":"Evil","rootTopic":{"id":"r","title":"T"}}'
    for content in (safe, evil):
        dup += struct.pack("<IHHHHHIIIHH", 0x04034B50, 20, 0, 0, 0, 0, 0, 0, 0, 4, 0)
        dup += b"c.json" + content
    cd_offset = len(dup)
    for content in (safe, evil):
        dup += struct.pack(
            "<IHHHHHHIIIHHHHHII",
            0x02014B50, 20, 20, 0, 0, 0, 0, 0, 0, 0, 6, 0, 0, 0, 0, 0, 0,
        )
        dup += b"c.json"
    cd_size = len(dup) - cd_offset
    dup += struct.pack(
        "<IHHHHIIH", 0x06054B50, 0, 0, 1, 1, cd_size, cd_offset, 0
    )
    (INVALID / "forged-eocd-count.xmind").write_bytes(bytes(dup))

    # 2) A normal package with a forged compressed_size (0xFFFFFFF0).
    base = bytearray(SOURCE.read_bytes())
    # Patch compressed_size in the local header (+18) and central header (+20).
    local_pos = base.find(b"PK\x03\x04")
    struct.pack_into("<I", base, local_pos + 18, 0xFFFFFFF0)
    central_pos = base.find(b"PK\x01\x02")
    struct.pack_into("<I", base, central_pos + 20, 0xFFFFFFF0)
    (INVALID / "forged-compressed-size.xmind").write_bytes(bytes(base))


if __name__ == "__main__":
    main()
