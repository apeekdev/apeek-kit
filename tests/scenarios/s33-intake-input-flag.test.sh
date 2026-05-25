#!/usr/bin/env bash
# s33-intake-input-flag.test.sh — --input flag: file parsing, multiple files,
# accumulation in INPUT_FILES array.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TESTS_ROOT="${TESTS_ROOT:-$(cd "$SCRIPT_DIR/.." && pwd)}"
export TESTS_ROOT
source "$TESTS_ROOT/lib/assert.sh"

APEEKKIT_HOME="${APEEKKIT_HOME:-$TESTS_ROOT/..}"
RUNNER="$APEEKKIT_HOME/.apeekkit/scripts/bash/orchestrate-headless.sh"

# ── Test 1: --input flag parsed in arg parser ──
echo "Test 1: --input flag parsed"
OUT=$(grep '\-\-input)' "$RUNNER" | head -3)
assertContains "$OUT" "INPUT_FILES" "--input accumulates to INPUT_FILES"
_pass "--input flag parsed into INPUT_FILES array"

# ── Test 2: INPUT_FILES is declared as array ──
echo "Test 2: INPUT_FILES declared as array"
OUT=$(grep 'INPUT_FILES=' "$RUNNER" | head -1)
assertContains "$OUT" "()" "INPUT_FILES initialized as array"
_pass "INPUT_FILES array declaration"

# ── Test 3: INPUT_FILES passed to intake agent ──
echo "Test 3: INPUT_FILES forwarded to intake agent args"
OUT=$(grep -A5 'intake_args' "$RUNNER" | grep 'input_file\|INPUT_FILES' | head -3)
assertNotEmpty "$OUT" "intake args include input files"
_pass "INPUT_FILES forwarded to intake agent"

echo ""
echo "=== s33-intake-input-flag: ALL PASSED ==="
