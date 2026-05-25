#!/usr/bin/env bash
# s36-intake-no-intake.test.sh — --no-intake flag: backward compat,
# --lite implies --no-intake (BI-005, FR-017).
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TESTS_ROOT="${TESTS_ROOT:-$(cd "$SCRIPT_DIR/.." && pwd)}"
export TESTS_ROOT
source "$TESTS_ROOT/lib/assert.sh"

APEEKKIT_HOME="${APEEKKIT_HOME:-$TESTS_ROOT/..}"
RUNNER="$APEEKKIT_HOME/.apeekkit/scripts/bash/orchestrate-headless.sh"

# ── Test 1: --no-intake flag parsed ──
echo "Test 1: --no-intake flag parsed"
OUT=$(grep '\-\-no-intake)' "$RUNNER" | head -3)
assertContains "$OUT" "NO_INTAKE=true" "--no-intake sets NO_INTAKE"
_pass "--no-intake flag parsed"

# ── Test 2: --lite implies --no-intake ──
echo "Test 2: --lite implies --no-intake"
OUT=$(grep '\-\-lite)' "$RUNNER" | head -1)
assertContains "$OUT" "NO_INTAKE=true" "--lite sets NO_INTAKE=true"
_pass "--lite implies --no-intake (BI-005)"

# ── Test 3: NO_INTAKE skips PHASE_INTAKE ──
echo "Test 3: NO_INTAKE=true skips PHASE_INTAKE"
OUT=$(grep -A3 'NO_INTAKE.*true' "$RUNNER" | grep -i 'skip\|continue' | head -3)
assertNotEmpty "$OUT" "PHASE_INTAKE skipped when NO_INTAKE=true"
_pass "NO_INTAKE skips PHASE_INTAKE"

echo ""
echo "=== s36-intake-no-intake: ALL PASSED ==="
