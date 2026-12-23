#!/usr/bin/env python3
"""Fast static audit for KARDS, run before every Codemagic build (Linux, < 2 s).

Hard errors (always fail):
  - selectedTab = .x where x is not a MainTab case
  - KardsTokens / KardsMetrics / KardsMotion member that does not exist
  - removed KR files or active KR references outside legacy enums
  - Devin session IDs differing between Swift and the Python bridge
  - TikTok domain verification file missing
  - automatic click on « Publier » / form submit in Vinted/Cardmarket code or extensions

Debt ratchet (fails only when a count goes UP vs tools/quality_baseline.json):
  fixed fonts, hard-coded colors, .cornerRadius, NavigationView, try?, @Query,
  DispatchQueue.main, UserDefaults, unlabeled buttons.

Usage:
  python3 tools/audit_swift_and_a11y.py
  python3 tools/audit_swift_and_a11y.py --update-baseline   # after paying down debt
"""
from __future__ import annotations

import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
APP = ROOT / "PokeVaultUltra"
BASELINE = ROOT / "tools/quality_baseline.json"

FORBIDDEN_FILES = {"KRSourcingHubView.swift", "KardsKoreanPriceBook.swift", "KRMarketImportService.swift"}
# Files allowed to keep KR only to decode data saved by older versions or the offline catalog.
LEGACY_KR_FILES = {"CardLanguage.swift", "StockBucket.swift", "KardsCatalogEngine.swift", "SQLiteCatalogService.swift"}
THEME_FILES = {"KardsTheme.swift", "KardsFoundations.swift", "KardsTokens.swift", "KardsFoundations+KardsFont.swift"}
KR_PATTERN = re.compile(r"\b(?:korean|cor[eé]en|bunjang|sealedKR|cards_kr|sealed_kr)", re.IGNORECASE)
NAMESPACES = ("KardsTokens", "KardsMetrics", "KardsMotion")

DEBT_PATTERNS = {
    "fixed_font": re.compile(r"\.font\(\.system\(size:"),
    "hardcoded_color": re.compile(r"Color\((?:hex|kardsHex|red):"),
    "corner_radius": re.compile(r"\.cornerRadius\("),
    "navigation_view": re.compile(r"\bNavigationView\b"),
    "try_optional": re.compile(r"\btry\?"),
    "unfiltered_query": re.compile(r"@Query\s+(?:private\s+)?var"),
    "dispatch_main": re.compile(r"DispatchQueue\.main"),
    "user_defaults": re.compile(r"UserDefaults\.standard"),
}


def swift_files() -> list[Path]:
    return sorted(APP.rglob("*.swift"))


def block_bodies(text: str, header: re.Pattern[str]) -> list[str]:
    """Bodies of every `{ ... }` block opened right after a header match."""
    bodies = []
    for match in header.finditer(text):
        start = text.find("{", match.end() - 1)
        if start < 0:
            continue
        depth = 0
        for index in range(start, len(text)):
            char = text[index]
            if char == "{":
                depth += 1
            elif char == "}":
                depth -= 1
                if depth == 0:
                    bodies.append(text[start + 1:index])
                    break
    return bodies


def main(argv: list[str]) -> int:
    files = swift_files()
    sources = {path: path.read_text(encoding="utf-8", errors="ignore") for path in files}
    errors: list[str] = []

    main_tab: set[str] = set()
    members: dict[str, set[str]] = {name: set() for name in NAMESPACES}
    for text in sources.values():
        for body in block_bodies(text, re.compile(r"enum\s+MainTab\b[^{]*\{")):
            for line in body.splitlines():
                found = re.match(r"\s*case\s+([^/]+)", line)
                if found:
                    for part in found.group(1).split(","):
                        name = part.split("=")[0].split("(")[0].strip()
                        if re.fullmatch(r"\w+", name):
                            main_tab.add(name)
        for namespace in NAMESPACES:
            header = re.compile(rf"(?:enum|struct|extension)\s+{namespace}\b[^{{]*\{{")
            for body in block_bodies(text, header):
                members[namespace].update(re.findall(r"(?:static\s+(?:let|var|func)|enum|struct)\s+(\w+)", body))

    debt = {key: 0 for key in DEBT_PATTERNS}
    debt["unlabeled_buttons"] = 0

    for path, text in sources.items():
        rel = path.relative_to(ROOT)
        name = path.name
        if name in FORBIDDEN_FILES:
            errors.append(f"[KR-FILE] {rel} must be deleted")
        lines = text.splitlines()
        for number, line in enumerate(lines, 1):
            code = line.split("//")[0] if "://" not in line else line
            tab_pattern = r"selectedTab\s*=\s*\.(\w+)" if name == "AppContainer.swift" else r"\b(?:container|appContainer)\.selectedTab\s*=\s*\.(\w+)"
            for tab in re.findall(tab_pattern, code):
                if main_tab and tab not in main_tab:
                    errors.append(f"[TAB] {rel}:{number} .{tab} is not a MainTab case {sorted(main_tab)}")
            for namespace in NAMESPACES:
                for member in re.findall(rf"\b{namespace}\.(\w+)", code):
                    if members[namespace] and member not in members[namespace]:
                        errors.append(f"[TOKEN] {rel}:{number} {namespace}.{member} does not exist")
            if name not in LEGACY_KR_FILES and KR_PATTERN.search(line):
                errors.append(f"[KR] {rel}:{number} active KR reference")
            for key, pattern in DEBT_PATTERNS.items():
                if key == "hardcoded_color" and name in THEME_FILES:
                    continue
                debt[key] += len(pattern.findall(line))
        buttons = len(re.findall(r"\bButton\s*[({]", text))
        labels = len(re.findall(r"\.accessibilityLabel\(", text))
        debt["unlabeled_buttons"] += max(0, buttons - labels)

    declared: set[str] = set()
    for text in sources.values():
        declared.update(re.findall(r"\b(?:class|struct|enum|actor|protocol|typealias)\s+(Kards\w+|KR\w+)", text))
    for path, text in sources.items():
        rel = path.relative_to(ROOT)
        for number, line in enumerate(text.splitlines(), 1):
            code = re.sub(r'"(?:[^"\\]|\\.)*"', '""', line).split("//")[0]
            for symbol in set(re.findall(r"\b((?:Kards|KR)[A-Z]\w*)\b", code)):
                if symbol not in declared and symbol not in NAMESPACES and not re.search(rf"func\s+{symbol}\b", code):
                    errors.append(f"[SYMBOL] {rel}:{number} {symbol} is not declared anywhere")

    swift_bridge = APP / "Services/Scanner/DevinCardExpertService.swift"
    python_bridge = ROOT / "devin-bridge/app/search/session_router.py"
    if swift_bridge.exists() and python_bridge.exists():
        ids = re.compile(r"\b[0-9a-f]{32}\b")
        swift_ids = set(ids.findall(swift_bridge.read_text(encoding="utf-8")))
        python_ids = set(ids.findall(python_bridge.read_text(encoding="utf-8")))
        if swift_ids != python_ids:
            errors.append(f"[DEVIN] session IDs differ: Swift={sorted(swift_ids)} Python={sorted(python_ids)}")

    # Automatic flows must never press « Publier » / submit a marketplace form (final click stays manual).
    publish_click = re.compile(r"(?:publi|submit)[^\n]{0,80}\.click\(|\.requestSubmit\(|\bform\.submit\(", re.IGNORECASE)
    marketplace_sources = [*sorted((APP / "Features/Vinted").rglob("*.swift")), *sorted((APP / "Services/Vinted").rglob("*.swift")),
                           *sorted(ROOT.glob("KardsSafariExtension/Resources/*.js")), *sorted(ROOT.glob("Tools/ChromeExtension/*.js")),
                           *sorted((APP / "Resources/SharedWebScripts").glob("*.js"))]
    for path in marketplace_sources:
        for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
            if publish_click.search(line):
                errors.append(f"[PUBLISH] {path.relative_to(ROOT)}:{number} automatic click on Publier/submit is forbidden")

    if not list((ROOT / "docs").glob("tiktok*.txt")):
        errors.append("[WEB] TikTok domain verification file missing in docs/")

    if "--update-baseline" in argv:
        BASELINE.write_text(json.dumps(debt, indent=2, sort_keys=True) + "\n", encoding="utf-8")
        print(f"Baseline written: {BASELINE.relative_to(ROOT)}")
    baseline = json.loads(BASELINE.read_text(encoding="utf-8")) if BASELINE.exists() else debt
    for key, value in sorted(debt.items()):
        limit = baseline.get(key, value)
        status = "OK" if value <= limit else "REGRESSION"
        print(f"  {key:<20} {value:>5} (baseline {limit}) {status}")
        if value > limit:
            errors.append(f"[DEBT] {key} went up: {value} > baseline {limit}")

    print(f"KARDS audit: {len(files)} Swift files, {len(errors)} error(s)")
    for error in errors[:120]:
        print("  FAIL:", error)
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
