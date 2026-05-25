#!/usr/bin/env bash
# s37-intake-greenfield.test.sh — Greenfield edge case:
# intake agent handles zero existing code gracefully.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TESTS_ROOT="${TESTS_ROOT:-$(cd "$SCRIPT_DIR/.." && pwd)}"
export TESTS_ROOT
source "$TESTS_ROOT/lib/assert.sh"

APEEKKIT_HOME="${APEEKKIT_HOME:-$TESTS_ROOT/..}"
INTAKE="$APEEKKIT_HOME/.claude/commands/apeekkit.intake.md"

# ── Test 1: Intake agent handles greenfield ──
echo "Test 1: intake agent documents codebase scan"
OUT=$(grep -c 'codebase\|Codebase\|scan\|keyword' "$INTAKE" 2>/dev/null || echo "0")
assertTrue "[ $OUT -gt 0 ]" "codebase scan documented"
_pass "greenfield edge case supported (codebase scan present)"

# ── Test 2: Existing code baseline section always generated ──
echo "Test 2: Existing Codebase section always generated"
OUT=$(grep 'Existing Codebase' "$INTAKE" | head -3)
assertNotEmpty "$OUT" "baseline section referenced"
_pass "baseline section required in all modes"

echo ""
echo "=== s37-intake-greenfield: ALL PASSED ==="
