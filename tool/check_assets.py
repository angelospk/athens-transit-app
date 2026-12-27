#!/usr/bin/env python3
"""Check that every Flutter asset declared in pubspec.yaml exists."""

from pathlib import Path
import sys


ROOT = Path(__file__).resolve().parents[1]


def declared_assets() -> list[str]:
    lines = (ROOT / "pubspec.yaml").read_text(encoding="utf-8").splitlines()
    assets: list[str] = []
    in_assets = False
    for line in lines:
        if line.strip() == "assets:":
            in_assets = True
            continue
        if in_assets and line and not line.startswith(" "):
            break
        if in_assets and line.lstrip().startswith("-"):
            assets.append(line.split("-", 1)[1].strip())
    return assets


def main() -> int:
    missing = []
    for asset in declared_assets():
        path = ROOT / asset
        if not path.exists():
            missing.append(asset)
    if missing:
        print("Missing Flutter assets:")
        print("\n".join(f"- {asset}" for asset in missing))
        return 1
    print(f"Checked {len(declared_assets())} Flutter asset entries")
    return 0


if __name__ == "__main__":
    sys.exit(main())
