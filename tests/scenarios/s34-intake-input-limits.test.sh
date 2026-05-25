#!/usr/bin/env bash
# s34-intake-input-limits.test.sh — File size limits: ≤50KB/file, ≤200KB total.
# Validates that intake agent command documents the limits.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TESTS_ROOT="${TESTS_ROOT:-$(cd "$SCRIPT_DIR/.." && pwd)}"
export TESTS_ROOT
source "$TESTS_ROOT/lib/assert.sh"

APEEKKIT_HOME="${APEEKKIT_HOME:-$TESTS_ROOT/..}"
INTAKE="$APEEKKIT_HOME/.claude/commands/apeekkit.intake.md"

# ── Test 1: Intake agent documents 50KB per-file limit ──
echo "Test 1: intake agent documents 50KB limit"
OUT=$(grep '50KB\|50 KB' "$INTAKE" | head -3)
assertNotEmpty "$OUT" "50KB limit documented"
_pass "50KB per-file limit documented"

# ── Test 2: Intake agent documents 200KB total limit ──
echo "Test 2: intake agent documents 200KB total limit"
OUT=$(grep '200KB\|200 KB' "$INTAKE" | head -3)
assertNotEmpty "$OUT" "200KB total limit documented"
_pass "200KB total limit documented"

# ── Test 3: Size budget documented (epic ≤4000, single+landing ≤6000) ──
echo "Test 3: Size budgets documented"
OUT=$(grep '4000' "$INTAKE" | head -3)
assertNotEmpty "$OUT" "4000 chars epic budget documented"
OUT2=$(grep '6000' "$INTAKE" | head -3)
assertNotEmpty "$OUT2" "6000 chars single/landing budget documented"
_pass "size budgets documented"

echo ""
echo "=== s34-intake-input-limits: ALL PASSED ==="
