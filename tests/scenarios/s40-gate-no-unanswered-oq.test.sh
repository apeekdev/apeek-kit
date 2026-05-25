#!/usr/bin/env bash
# s40-gate-no-unanswered-oq.test.sh — Phase contract: no-unanswered-oq check.
# Validates pass/fail behavior for answered/unanswered HIGH OQs.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TESTS_ROOT="${TESTS_ROOT:-$(cd "$SCRIPT_DIR/.." && pwd)}"
export TESTS_ROOT
source "$TESTS_ROOT/lib/assert.sh"

APEEKKIT_HOME="${APEEKKIT_HOME:-$TESTS_ROOT/..}"
IMPL="$APEEKKIT_HOME/.apeekkit/scripts/bash/check-phase-contract-impl.js"
assertFileExists "$IMPL" "validator impl present"

TS=$(date +%s%N 2>/dev/null || date +%s)
SCRATCH="$TESTS_ROOT/output/scratch/s65-${TS}"
mkdir -p "$SCRATCH"
trap '[ -z "${TESTS_KEEP_SCRATCH:-}" ] && rm -rf "$SCRATCH"' EXIT

setup_scratch() {
  local root="$1"
  mkdir -p "$root/.apeekkit/scripts/bash" "$root/.apeekkit/contracts"
  cp "$IMPL" "$root/.apeekkit/scripts/bash/"
  cat > "$root/.apeekkit/contracts/phase-contracts.yaml" <<'EOF'
version: 1
phases:
  PHASE_TEST:
    agent: test
    post_conditions:
      - id: NoUnansweredOQ
        description: test
        check:
          type: no-unanswered-oq
          target: "{FEATURE_DIR}/intake.md"
EOF
}

# ── Test 1: All OQs answered → pass ──
echo "Test 1: all HIGH OQs answered → pass"
CASE1="$SCRATCH/case1"
setup_scratch "$CASE1"
mkdir -p "$CASE1/feature"
cat > "$CASE1/feature/intake.md" <<'EOF'
# Intake

## Open Questions

### OQ-1: Role model
Severity: HIGH
**Answer:** Use 3 roles

### OQ-2: DB choice
Severity: MEDIUM
**Answer:** ?

## Existing Codebase
Baseline info here.
EOF

OUT=$(cd "$CASE1" && node .apeekkit/scripts/bash/check-phase-contract-impl.js --phase PHASE_TEST --feature-dir feature 2>&1 || true)
assertContains "$OUT" "NoUnansweredOQ [pass]" "all HIGH answered → pass"
_pass "no-unanswered-oq: pass when HIGH answered (MEDIUM unanswered OK)"

# ── Test 2: Unanswered HIGH OQ → fail ──
echo "Test 2: unanswered HIGH OQ → fail"
CASE2="$SCRATCH/case2"
setup_scratch "$CASE2"
mkdir -p "$CASE2/feature"
cat > "$CASE2/feature/intake.md" <<'EOF'
# Intake

## Open Questions

### OQ-1: Critical question
Severity: HIGH
**Answer:** ?

### OQ-2: Minor question
Severity: LOW
**Answer:** ?
EOF

OUT=$(cd "$CASE2" && node .apeekkit/scripts/bash/check-phase-contract-impl.js --phase PHASE_TEST --feature-dir feature 2>&1 || true)
assertContains "$OUT" "NoUnansweredOQ [fail]" "unanswered HIGH → fail"
assertContains "$OUT" "1 unanswered" "exactly 1 unanswered HIGH"
_pass "no-unanswered-oq: fail when HIGH unanswered"

# ── Test 3: No OQ section → pass (skip) ──
echo "Test 3: no Open Questions section → pass"
CASE3="$SCRATCH/case3"
setup_scratch "$CASE3"
mkdir -p "$CASE3/feature"
cat > "$CASE3/feature/intake.md" <<'EOF'
# Intake
## Summary
Simple feature.
EOF

OUT=$(cd "$CASE3" && node .apeekkit/scripts/bash/check-phase-contract-impl.js --phase PHASE_TEST --feature-dir feature 2>&1 || true)
assertContains "$OUT" "NoUnansweredOQ [pass]" "no OQ section → pass"
_pass "no-unanswered-oq: skip when no OQ section"

echo ""
echo "=== s40-gate-no-unanswered-oq: ALL PASSED ==="
