#!/usr/bin/env bash
# s39-intake-overwrite.test.sh — Existing spec.md protection:
# intake generates OQ when spec.md already exists.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TESTS_ROOT="${TESTS_ROOT:-$(cd "$SCRIPT_DIR/.." && pwd)}"
export TESTS_ROOT
source "$TESTS_ROOT/lib/assert.sh"

APEEKKIT_HOME="${APEEKKIT_HOME:-$TESTS_ROOT/..}"
INTAKE="$APEEKKIT_HOME/.claude/commands/apeekkit.intake.md"

# ── Test 1: Intake documents spec.md protection ──
echo "Test 1: spec.md overwrite protection documented"
OUT=$(grep -i 'spec.md.*exist\|existing.*spec.md\|overwrite\|protection' "$INTAKE" | head -5)
assertNotEmpty "$OUT" "spec.md protection documented"
_pass "spec.md overwrite protection documented"

# ── Test 2: Protection generates HIGH OQ ──
echo "Test 2: existing spec.md → HIGH severity OQ"
OUT=$(grep -i 'overwrite.*HIGH\|HIGH.*overwrite\|spec.md.*OQ' "$INTAKE" | head -3)
assertNotEmpty "$OUT" "overwrite → HIGH OQ"
_pass "spec.md overwrite → HIGH OQ"

echo ""
echo "=== s39-intake-overwrite: ALL PASSED ==="
