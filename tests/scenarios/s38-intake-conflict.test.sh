#!/usr/bin/env bash
# s38-intake-conflict.test.sh — Multi-input conflict detection:
# intake generates OQ when --input files have conflicting requirements.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TESTS_ROOT="${TESTS_ROOT:-$(cd "$SCRIPT_DIR/.." && pwd)}"
export TESTS_ROOT
source "$TESTS_ROOT/lib/assert.sh"

APEEKKIT_HOME="${APEEKKIT_HOME:-$TESTS_ROOT/..}"
INTAKE="$APEEKKIT_HOME/.claude/commands/apeekkit.intake.md"

# ── Test 1: Intake agent documents conflict detection ──
echo "Test 1: intake agent documents multi-input conflict detection"
OUT=$(grep -i 'conflict' "$INTAKE" | head -5)
assertNotEmpty "$OUT" "conflict detection documented"
_pass "multi-input conflict detection documented"

# ── Test 2: Conflict generates OQ ──
echo "Test 2: conflicts generate OQ entries"
OUT=$(grep -i 'conflict.*OQ\|OQ.*conflict' "$INTAKE" | head -3)
assertNotEmpty "$OUT" "conflict → OQ link documented"
_pass "conflict → OQ documented"

echo ""
echo "=== s38-intake-conflict: ALL PASSED ==="
