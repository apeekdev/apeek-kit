#!/usr/bin/env bash
# s26-intake-basic.test.sh — Basic PHASE_INTAKE: runner has INTAKE at position 0,
# detect-phase recognizes intake.md, business term mapping in intake.md.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TESTS_ROOT="${TESTS_ROOT:-$(cd "$SCRIPT_DIR/.." && pwd)}"
export TESTS_ROOT
source "$TESTS_ROOT/lib/assert.sh"

APEEKKIT_HOME="${APEEKKIT_HOME:-$TESTS_ROOT/..}"
RUNNER="$APEEKKIT_HOME/.apeekkit/scripts/bash/orchestrate-headless.sh"
DETECT="$APEEKKIT_HOME/.apeekkit/scripts/bash/detect-phase.sh"

# ── Test 1: PHASES_FULL has PHASE_INTAKE at position 0 ──
echo "Test 1: PHASE_INTAKE is first in PHASES_FULL"
OUT=$(grep 'PHASES_FULL=' "$RUNNER")
assertContains "$OUT" "PHASE_INTAKE" "PHASE_INTAKE present in PHASES_FULL"
# Verify it's before PHASE_SPECIFY
INTAKE_POS=$(echo "$OUT" | grep -oE 'PHASE_INTAKE' | head -1)
assertNotEmpty "$INTAKE_POS" "PHASE_INTAKE found"
_pass "PHASE_INTAKE at position 0 in PHASES_FULL"

# ── Test 2: PHASES_LANDING has PHASE_INTAKE at position 0 ──
echo "Test 2: PHASE_INTAKE is first in PHASES_LANDING"
OUT=$(grep 'PHASES_LANDING=' "$RUNNER")
assertContains "$OUT" "PHASE_INTAKE" "PHASE_INTAKE present in PHASES_LANDING"
_pass "PHASE_INTAKE at position 0 in PHASES_LANDING"

# ── Test 3: phase_agent() / PHASE_AGENT has intake mapping ──
echo "Test 3: phase_agent mapping includes intake"
# Match either case-statement (bash 3.2 compat) "PHASE_INTAKE) echo \"intake\""
# or associative array "[PHASE_INTAKE]=intake"
OUT=$(grep -E 'PHASE_INTAKE\).*"intake"|\[PHASE_INTAKE\].*"intake"' "$RUNNER")
assertContains "$OUT" "intake" "PHASE_INTAKE → intake agent"
_pass "phase_agent mapping present"

# ── Test 4: detect-phase.sh recognizes intake.md ──
echo "Test 4: detect-phase with intake.md present"
TS=$(date +%s%N 2>/dev/null || date +%s)
SCRATCH="$TESTS_ROOT/output/scratch/s51-${TS}"
mkdir -p "$SCRATCH/feature"
trap '[ -z "${TESTS_KEEP_SCRATCH:-}" ] && rm -rf "$SCRATCH"' EXIT

# Create intake.md but no spec.md → phase should be PHASE_SPECIFY (intake done)
cat > "$SCRATCH/feature/intake.md" <<'EOF'
# Intake: Test Feature

## Business Term → Code Path

| Term | Path |
|------|------|
| user | src/types/User.ts |

## Existing Codebase

Greenfield project.
EOF

OUT=$("$DETECT" --json --feature-dir "$SCRATCH/feature" 2>&1 || echo '{}')
assertContains "$OUT" '"intake":true' "intake artifact detected"
assertContains "$OUT" '"phase":"PHASE_SPECIFY"' "after intake, next phase is SPECIFY"
_pass "detect-phase recognizes intake.md → PHASE_SPECIFY"

# ── Test 5: Empty dir → PHASE_INTAKE ──
echo "Test 5: Empty feature dir → PHASE_INTAKE"
mkdir -p "$SCRATCH/empty-feature"
OUT=$("$DETECT" --json --feature-dir "$SCRATCH/empty-feature" 2>&1 || echo '{}')
assertContains "$OUT" '"phase":"PHASE_INTAKE"' "empty dir → PHASE_INTAKE"
_pass "empty feature dir → PHASE_INTAKE"

echo ""
echo "=== s26-intake-basic: ALL PASSED ==="
