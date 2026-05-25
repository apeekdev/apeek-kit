#!/usr/bin/env bash
# s29-intake-oq-block.test.sh — OQ blocking: runner detects unanswered HIGH OQs
# and exits with message to edit intake.md.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TESTS_ROOT="${TESTS_ROOT:-$(cd "$SCRIPT_DIR/.." && pwd)}"
export TESTS_ROOT
source "$TESTS_ROOT/lib/assert.sh"

APEEKKIT_HOME="${APEEKKIT_HOME:-$TESTS_ROOT/..}"
RUNNER="$APEEKKIT_HOME/.apeekkit/scripts/bash/orchestrate-headless.sh"

# ── Test 1: Runner has OQ blocking logic ──
echo "Test 1: Runner has OQ blocking logic after PHASE_INTAKE"
OUT=$(grep -c 'unanswered_high' "$RUNNER" 2>/dev/null || echo "0")
assertTrue "[ $OUT -gt 0 ]" "unanswered_high variable exists in runner"

OUT=$(grep 'Answer.*?' "$RUNNER" | head -5)
assertNotEmpty "$OUT" "runner parses **Answer:** ? pattern"
_pass "OQ blocking logic present in runner"

# ── Test 2: Runner exits 0 with message on unanswered OQs ──
echo "Test 2: Runner exits 0 (not error) for OQ block"
OUT=$(grep -A10 'unanswered_high.*-gt.*0' "$RUNNER" | head -15)
assertContains "$OUT" "exit 0" "runner exits 0 (clean) for OQ block"
_pass "OQ block exits cleanly (exit 0)"

# ── Test 3: Message includes edit hint ──
echo "Test 3: Exit message includes edit + resume hint"
OUT=$(grep -A5 'OQ.*require answers' "$RUNNER" 2>/dev/null || echo "")
assertContains "$OUT" "resume" "message mentions --resume"
assertContains "$OUT" "intake.md" "message mentions intake.md"
_pass "OQ block message includes edit + resume instructions"

echo ""
echo "=== s29-intake-oq-block: ALL PASSED ==="
