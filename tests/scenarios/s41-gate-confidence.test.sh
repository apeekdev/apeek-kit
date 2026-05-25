#!/usr/bin/env bash
# s41-gate-confidence.test.sh — Phase contract: confidence-not-low check.
# Validates pass/fail for high/medium vs low confidence in figma-sections.json.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TESTS_ROOT="${TESTS_ROOT:-$(cd "$SCRIPT_DIR/.." && pwd)}"
export TESTS_ROOT
source "$TESTS_ROOT/lib/assert.sh"

APEEKKIT_HOME="${APEEKKIT_HOME:-$TESTS_ROOT/..}"
IMPL="$APEEKKIT_HOME/.apeekkit/scripts/bash/check-phase-contract-impl.js"
assertFileExists "$IMPL" "validator impl present"

TS=$(date +%s%N 2>/dev/null || date +%s)
SCRATCH="$TESTS_ROOT/output/scratch/s66-${TS}"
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
      - id: ConfidenceNotLow
        description: test
        check:
          type: confidence-not-low
          target: "{FEATURE_DIR}/figma-sections.json"
EOF
}

# ── Test 1: confidence=high → pass ──
echo "Test 1: confidence=high → pass"
CASE1="$SCRATCH/case1"
setup_scratch "$CASE1"
mkdir -p "$CASE1/feature"
echo '{"confidence":"high","sections":[]}' > "$CASE1/feature/figma-sections.json"

OUT=$(cd "$CASE1" && node .apeekkit/scripts/bash/check-phase-contract-impl.js --phase PHASE_TEST --feature-dir feature 2>&1 || true)
assertContains "$OUT" "ConfidenceNotLow [pass]" "high → pass"
_pass "confidence-not-low: high passes"

# ── Test 2: confidence=medium → pass ──
echo "Test 2: confidence=medium → pass"
CASE2="$SCRATCH/case2"
setup_scratch "$CASE2"
mkdir -p "$CASE2/feature"
echo '{"confidence":"medium","sections":[]}' > "$CASE2/feature/figma-sections.json"

OUT=$(cd "$CASE2" && node .apeekkit/scripts/bash/check-phase-contract-impl.js --phase PHASE_TEST --feature-dir feature 2>&1 || true)
assertContains "$OUT" "ConfidenceNotLow [pass]" "medium → pass"
_pass "confidence-not-low: medium passes"

# ── Test 3: confidence=low → fail ──
echo "Test 3: confidence=low → fail"
CASE3="$SCRATCH/case3"
setup_scratch "$CASE3"
mkdir -p "$CASE3/feature"
echo '{"confidence":"low","sections":[]}' > "$CASE3/feature/figma-sections.json"

OUT=$(cd "$CASE3" && node .apeekkit/scripts/bash/check-phase-contract-impl.js --phase PHASE_TEST --feature-dir feature 2>&1 || true)
assertContains "$OUT" "ConfidenceNotLow [fail]" "low → fail"
_pass "confidence-not-low: low fails"

# ── Test 4: no file → pass (skip) ──
echo "Test 4: no figma-sections.json → pass (non-landing)"
CASE4="$SCRATCH/case4"
setup_scratch "$CASE4"
mkdir -p "$CASE4/feature"

OUT=$(cd "$CASE4" && node .apeekkit/scripts/bash/check-phase-contract-impl.js --phase PHASE_TEST --feature-dir feature 2>&1 || true)
assertContains "$OUT" "ConfidenceNotLow [pass]" "no file → pass"
_pass "confidence-not-low: skip when no file"

echo ""
echo "=== s41-gate-confidence: ALL PASSED ==="
