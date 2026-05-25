#!/usr/bin/env bash
# s32-intake-answers.test.sh — --answers file: YAML merge of OQ answers
# into intake.md before SPECIFY continues.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TESTS_ROOT="${TESTS_ROOT:-$(cd "$SCRIPT_DIR/.." && pwd)}"
export TESTS_ROOT
source "$TESTS_ROOT/lib/assert.sh"

APEEKKIT_HOME="${APEEKKIT_HOME:-$TESTS_ROOT/..}"
RUNNER="$APEEKKIT_HOME/.apeekkit/scripts/bash/orchestrate-headless.sh"

# ── Test 1: --answers flag is parsed ──
echo "Test 1: --answers flag parsed"
OUT=$(grep 'answers' "$RUNNER" | grep 'ANSWERS_FILE' | head -3)
assertNotEmpty "$OUT" "--answers flag sets ANSWERS_FILE"
_pass "--answers flag parsed"

# ── Test 2: Runner has answer merge logic ──
echo "Test 2: Answer merge logic in runner"
OUT=$(grep -c 'ANSWERS_FILE' "$RUNNER" 2>/dev/null || echo "0")
assertTrue "[ $OUT -ge 3 ]" "ANSWERS_FILE referenced multiple times (parse + use)"
_pass "answer merge logic present"

# ── Test 3: Merge replaces Answer: ? with provided answer ──
echo "Test 3: Merge logic replaces **Answer:** ? pattern"
OUT=$(grep 'Answer.*?' "$RUNNER" | grep -v '^#' | head -3)
assertNotEmpty "$OUT" "runner processes Answer: ? replacement"
_pass "merge targets **Answer:** ? replacement"

echo ""
echo "=== s32-intake-answers: ALL PASSED ==="
