#!/usr/bin/env python3
"""Keeps kards_overlay.js identical in the app, the Safari extension and the Chrome extension.

Usage:
  python3 tools/sync_extensions.py          # copy the canonical file to both extensions
  python3 tools/sync_extensions.py --check  # exit 1 if a copy drifted
"""
from __future__ import annotations

import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CANONICAL = ROOT / "PokeVaultUltra/Resources/SharedWebScripts/kards_overlay.js"
TARGETS = [
    ROOT / "KardsSafariExtension/Resources/kards_overlay.js",
    ROOT / "Tools/ChromeExtension/kards_overlay.js",
]
FORBIDDEN = ("korean", "coréen", "bunjang")


def main(argv: list[str]) -> int:
    check_only = "--check" in argv
    source = CANONICAL.read_text(encoding="utf-8")
    if any(token in source.lower() for token in FORBIDDEN):
        print("FAIL: kards_overlay.js references a removed language (KR)")
        return 1

    drift = False
    for target in TARGETS:
        rel = target.relative_to(ROOT)
        current = target.read_text(encoding="utf-8") if target.exists() else ""
        if current == source:
            print(f"OK: {rel}")
        elif check_only:
            print(f"DRIFT: {rel} differs from {CANONICAL.relative_to(ROOT)}")
            drift = True
        else:
            target.write_text(source, encoding="utf-8")
            print(f"SYNCED: {rel}")
    return 1 if drift else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
