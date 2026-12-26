#!/usr/bin/env python3
"""Sync or verify the app download-size claim in the landing page and README."""

from __future__ import annotations

from pathlib import Path

import argparse
import re
import sys

ROOT = Path(__file__).resolve().parent.parent
SITE = ROOT / "site" / "index.html"
README = ROOT / "README.md"
VERSION = ROOT / "apps/macos/version.txt"
SIZE_RE = re.compile(r"<!-- app-size:start -->(.+?)<!-- app-size:end -->", re.S)


def release_zip(override: Path | None) -> Path:
    version = VERSION.read_text().strip()
    if not version:
        raise SystemExit("apps/macos/version.txt is empty")
    path = override if override else ROOT / "dist" / f"Nenpi-{version}.zip"
    if not path.is_file():
        raise SystemExit(f"Missing release zip: {path}")
    if path.stat().st_size <= 0:
        raise SystemExit(f"Empty release zip: {path}")
    return path


def display(path: Path) -> str:
    try:
        return str(path.resolve().relative_to(ROOT))
    except ValueError:
        return str(path)


def format_size(byte_count: int) -> str:
    return f"{byte_count / 1_000_000:.1f} MB"


def update(file: Path, formatted: str) -> bool:
    text = file.read_text()
    if not SIZE_RE.search(text):
        raise SystemExit(f"Missing app-size markers in {display(file)}")
    updated = SIZE_RE.sub(
        lambda _: f"<!-- app-size:start -->{formatted}<!-- app-size:end -->", text
    )
    if updated == text:
        return False
    file.write_text(updated)
    return True


def check(file: Path, formatted: str) -> bool:
    text = file.read_text()
    matches = list(SIZE_RE.finditer(text))
    if not matches:
        raise SystemExit(f"Missing app-size markers in {display(file)}")
    stale = [match.group(1) for match in matches if match.group(1) != formatted]
    if stale:
        print(
            f"{display(file)}: stale app size {', '.join(stale)}; expected {formatted}",
            file=sys.stderr,
        )
        return False
    return True


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--check", action="store_true", help="verify claims without editing"
    )
    parser.add_argument(
        "--zip", type=Path, help="release zip path (default dist/Nenpi-<version>.zip)"
    )
    args = parser.parse_args()

    zip_path = release_zip(args.zip)
    byte_count = zip_path.stat().st_size
    formatted = format_size(byte_count)
    files = (SITE, README)

    if args.check:
        ok = True
        for file in files:
            if not check(file, formatted):
                ok = False
        if not ok:
            return 1
        print(
            f"App size claims match: {formatted} ({byte_count:,} bytes from {display(zip_path)})"
        )
        return 0

    changed = [display(file) for file in files if update(file, formatted)]
    if changed:
        print(
            f"Updated app size to {formatted} ({byte_count:,} bytes) in {', '.join(changed)}"
        )
    else:
        print(f"App size already matches: {formatted} ({byte_count:,} bytes)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
