#!/usr/bin/env python3
"""Verify all external GitHub Actions `uses:` references are pinned to 40-char commit SHAs."""

from __future__ import annotations

import pathlib
import re
import sys

USES_RE = re.compile(r"^(\s*)(?:-\s+)?uses:\s*(.+?)\s*$")
BLOCK_SCALAR_RE = re.compile(r"^(\s*)(?:-\s+)?[A-Za-z0-9_.-]+:\s*[|>][+-]?\d*\s*(?:#.*)?$")
PINNED_RE = re.compile(r"^['\"]?[^@\s'\"]+@[0-9a-f]{40}['\"]?\s+#\s+v\S+")


def check_file(path: pathlib.Path) -> list[str]:
    errors: list[str] = []
    block_indent: int | None = None

    for lineno, raw_line in enumerate(path.read_text(encoding="utf-8").splitlines(), start=1):
        stripped = raw_line.strip()
        if not stripped or stripped.startswith("#"):
            continue

        indent = len(raw_line) - len(raw_line.lstrip(" "))
        if block_indent is not None:
            if indent > block_indent:
                continue
            block_indent = None

        if BLOCK_SCALAR_RE.match(raw_line):
            block_indent = indent
            continue

        match = USES_RE.match(raw_line)
        if not match:
            continue

        value = match.group(2)
        unquoted = value.split("#", 1)[0].strip().strip("'\"")
        if unquoted.startswith("./"):
            continue

        if not PINNED_RE.match(value):
            errors.append(f"{path}:{lineno}: unpinned external action: {value}")

    return errors


def iter_yaml_files(targets: list[pathlib.Path]) -> list[pathlib.Path]:
    files: list[pathlib.Path] = []
    for target in targets:
        if target.is_file():
            files.append(target)
        elif target.is_dir():
            for ext in ("*.yml", "*.yaml"):
                files.extend(target.rglob(ext))
    return sorted(set(files))


def main(argv: list[str]) -> int:
    targets = [pathlib.Path(arg) for arg in argv] if argv else [pathlib.Path(".github")]
    errors: list[str] = []
    for path in iter_yaml_files(targets):
        errors.extend(check_file(path))

    if errors:
        print("Unpinned GitHub Actions references found (expected @<40-char-sha> # v...):", file=sys.stderr)
        for err in errors:
            print(f"  {err}", file=sys.stderr)
        return 1

    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
