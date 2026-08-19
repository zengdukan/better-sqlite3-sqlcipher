#!/usr/bin/env python3
"""Extract a ZIP while normalizing Windows path separators safely."""

from __future__ import annotations

import os
import shutil
import sys
import zipfile
from pathlib import Path, PurePosixPath


def main() -> None:
    if len(sys.argv) != 3:
        raise SystemExit("Usage: Extract-Zip.py <archive.zip> <destination>")

    archive = Path(sys.argv[1]).resolve(strict=True)
    destination = Path(sys.argv[2]).resolve()
    destination.mkdir(parents=True, exist_ok=True)

    with zipfile.ZipFile(archive) as source:
        for entry in source.infolist():
            normalized = entry.filename.replace("\\", "/")
            relative = PurePosixPath(normalized)
            if relative.is_absolute() or ".." in relative.parts:
                raise RuntimeError(f"Unsafe ZIP entry: {entry.filename}")
            output = destination.joinpath(*relative.parts)
            if entry.is_dir() or normalized.endswith("/"):
                output.mkdir(parents=True, exist_ok=True)
                continue
            output.parent.mkdir(parents=True, exist_ok=True)
            with source.open(entry) as input_stream, output.open("wb") as output_stream:
                shutil.copyfileobj(input_stream, output_stream)
            mode = (entry.external_attr >> 16) & 0o777
            if mode:
                os.chmod(output, mode)


if __name__ == "__main__":
    main()
