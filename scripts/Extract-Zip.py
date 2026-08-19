#!/usr/bin/env python3
"""Extract a ZIP while normalizing Windows path separators safely."""

from __future__ import annotations

import os
import stat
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
            entry_mode = entry.external_attr >> 16
            if stat.S_ISLNK(entry_mode):
                link_target = source.read(entry).decode("utf-8")
                if not link_target or "\0" in link_target:
                    raise RuntimeError(f"Invalid symlink target in ZIP entry: {entry.filename}")
                target_path = Path(link_target)
                if target_path.is_absolute():
                    raise RuntimeError(f"Unsafe absolute symlink in ZIP entry: {entry.filename}")
                resolved_target = (output.parent / target_path).resolve(strict=False)
                if not resolved_target.is_relative_to(destination):
                    raise RuntimeError(f"Unsafe symlink target in ZIP entry: {entry.filename}")
                os.symlink(link_target, output)
                continue
            with source.open(entry) as input_stream, output.open("wb") as output_stream:
                shutil.copyfileobj(input_stream, output_stream)
            mode = entry_mode & 0o777
            if mode:
                os.chmod(output, mode)


if __name__ == "__main__":
    main()
