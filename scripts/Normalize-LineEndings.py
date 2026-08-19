#!/usr/bin/env python3
"""Normalize CRLF text files below a build-tree directory to LF."""

from __future__ import annotations

import sys
from pathlib import Path


def main() -> None:
    if len(sys.argv) != 2:
        raise SystemExit("Usage: Normalize-LineEndings.py <directory>")

    root = Path(sys.argv[1]).resolve(strict=True)
    if not root.is_dir():
        raise RuntimeError(f"Not a directory: {root}")

    changed = 0
    for filename in root.rglob("*"):
        if not filename.is_file():
            continue
        data = filename.read_bytes()
        if b"\0" in data or b"\r\n" not in data:
            continue
        filename.write_bytes(data.replace(b"\r\n", b"\n"))
        changed += 1
    print(f"Normalized {changed} CRLF text files below {root}")


if __name__ == "__main__":
    main()
