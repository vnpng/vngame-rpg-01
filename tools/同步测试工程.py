#!/usr/bin/env python3
"""Sync editable Godot source into the local tmpfs test project (excluding .godot/build)."""
from __future__ import annotations

import os
import shutil
import sys
from pathlib import Path

SRC = Path("/root/userdata/workspace/锈躯荒原")
DST = Path(sys.argv[1]) if len(sys.argv) > 1 else Path("/tmp/rpgdev/project")
EXCLUDE_DIRS = {".godot", ".git", "build", "dist", "__pycache__"}
EXCLUDE_SUFFIXES = {".tmp", ".part", ".cdata", ".bak"}


def main() -> None:
    DST.mkdir(parents=True, exist_ok=True)
    for item in SRC.rglob("*"):
        rel = item.relative_to(SRC)
        if any(part in EXCLUDE_DIRS for part in rel.parts):
            continue
        target = DST / rel
        if item.is_dir():
            target.mkdir(parents=True, exist_ok=True)
        else:
            if item.suffix in EXCLUDE_SUFFIXES:
                continue
            # Do not copy oversized doc render caches or game binaries.
            if item.name.startswith("模板") and item.stat().st_size > 10_000_000:
                continue
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(item, target)
    # Remove stale production files that no longer exist in source.
    for folder in ["scripts", "scenes", "data", "tests"]:
        d_target = DST / folder
        if not d_target.exists():
            continue
        for f in sorted(d_target.rglob("*"), reverse=True):
            if f.is_file():
                rel = f.relative_to(DST)
                if not (SRC / rel).exists():
                    f.unlink()
            elif f.is_dir() and not any(f.iterdir()):
                f.rmdir()
    print(f"SYNCED {SRC} -> {DST}")


if __name__ == "__main__":
    main()
