#!/usr/bin/env bash
set -euo pipefail

# KARDS Refonte v2 — Local Quality Guard (0€)
# Usage: ./scripts/quality_check.sh [--strict-changed] [--build] [--test]

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

MAX_LINES=250
RUN_BUILD=false
RUN_TEST=false
STRICT_CHANGED=false

for arg in "$@"; do
  case "$arg" in
    --strict-changed) STRICT_CHANGED=true ;;
    --build) RUN_BUILD=true ;;
    --test) RUN_TEST=true ;;
  esac
done

echo "==> [1/4] Checking file sizes (limit: ${MAX_LINES} lines)..."
if [ "$STRICT_CHANGED" = true ]; then
  FILES=$(git diff --name-only --diff-filter=ACM main...HEAD -- '*.swift' '*.py' '*.js' || true)
else
  FILES=$(git diff --name-only --diff-filter=ACM HEAD -- '*.swift' '*.py' '*.js' || true)
fi

VIOLATIONS=0
for f in $FILES; do
  if [ -f "$f" ]; then
    LINES=$(wc -l < "$f" | tr -d ' ')
    if [ "$LINES" -gt "$MAX_LINES" ]; then
      echo "  [FAIL] $f has $LINES lines (max $MAX_LINES)"
      VIOLATIONS=$((VIOLATIONS + 1))
    fi
  fi
done

if [ "$VIOLATIONS" -gt 0 ]; then
  echo "Quality check failed: $VIOLATIONS file(s) exceed $MAX_LINES lines."
  exit 1
fi
echo "  [OK] All checked files <= $MAX_LINES lines."

echo "==> [2/4] Checking forbidden try! usage..."
if rg -n '\btry!' PokeVaultUltra PokeVaultUltraTests KardsSafariExtension >/dev/null 2>&1; then
  echo "  [FAIL] Found try! in Swift code:"
  rg -n '\btry!' PokeVaultUltra PokeVaultUltraTests KardsSafariExtension
  exit 1
fi
echo "  [OK] 0 try! occurrences."

echo "==> [3/4] Running xcodegen generate..."
xcodegen generate >/dev/null
echo "  [OK] Xcode project generated from project.yml."

if [ "$RUN_BUILD" = true ]; then
  echo "==> [4a/4] Building Release iOS (unsigned, 0€)..."
  xcodebuild build \
    -project PokeVaultUltra.xcodeproj \
    -scheme PokeVaultUltra \
    -configuration Release \
    -sdk iphoneos \
    -derivedDataPath build \
    CODE_SIGNING_ALLOWED=NO \
    CODE_SIGNING_REQUIRED=NO \
    CODE_SIGN_IDENTITY="" >/dev/null
  echo "  [OK] Release iOS build succeeded."
fi

if [ "$RUN_TEST" = true ]; then
  echo "==> [4b/4] Running iOS unit tests + devin-bridge pytest..."
  SIM_ID=$(xcrun simctl list devices available | grep -m1 -oE 'iPhone 17 \(([0-9A-F-]{36})\)' | grep -oE '[0-9A-F-]{36}' || xcrun simctl list devices available iPhone | grep -m1 -oE '[0-9A-F-]{36}')
  xcodebuild test \
    -project PokeVaultUltra.xcodeproj \
    -scheme PokeVaultUltra \
    -destination "platform=iOS Simulator,id=$SIM_ID" \
    -derivedDataPath build-sim \
    CODE_SIGNING_ALLOWED=NO >/dev/null
  echo "  [OK] iOS XCTest passed."
  if [ -x "devin-bridge/.venv/bin/python" ]; then
    (cd devin-bridge && .venv/bin/python -m pytest -q tests/)
    echo "  [OK] devin-bridge pytest passed."
  fi
fi

echo "==> Quality check passed!"
