#!/usr/bin/env bash
# s42-gate-baseline-present.test.sh — Phase contract: existing-code-baseline-present.
# Validates section exists in intake.md with ≥500 bytes content.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TESTS_ROOT="${TESTS_ROOT:-$(cd "$SCRIPT_DIR/.." && pwd)}"
export TESTS_ROOT
source "$TESTS_ROOT/lib/assert.sh"

APEEKKIT_HOME="${APEEKKIT_HOME:-$TESTS_ROOT/..}"
IMPL="$APEEKKIT_HOME/.apeekkit/scripts/bash/check-phase-contract-impl.js"
assertFileExists "$IMPL" "validator impl present"

TS=$(date +%s%N 2>/dev/null || date +%s)
SCRATCH="$TESTS_ROOT/output/scratch/s67-${TS}"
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
      - id: BaselinePresent
        description: test
        check:
          type: existing-code-baseline-present
          target: "{FEATURE_DIR}/intake.md"
EOF
}

# ── Test 1: Section with ≥500 bytes → pass ──
echo "Test 1: baseline section ≥500 bytes → pass"
CASE1="$SCRATCH/case1"
setup_scratch "$CASE1"
mkdir -p "$CASE1/feature"
# Generate content > 500 bytes
PADDING=$(python3 -c "print('| Term | Path | Note |\n|------|------|------|\n' + '\n'.join(['| term_%d | src/models/Model%d.ts | Description of model %d |' % (i,i,i) for i in range(30)]))" 2>/dev/null || printf '%.0s| term | path | note |\n' {1..50})
cat > "$CASE1/feature/intake.md" <<EOF
# Intake

## Existing Codebase

| Business Term | Prisma Path | Note |
|---------------|-------------|------|
$PADDING
EOF

OUT=$(cd "$CASE1" && node .apeekkit/scripts/bash/check-phase-contract-impl.js --phase PHASE_TEST --feature-dir feature 2>&1 || true)
assertContains "$OUT" "BaselinePresent [pass]" "≥500 bytes → pass"
_pass "existing-code-baseline-present: pass with sufficient content"

# ── Test 2: Section too short → fail ──
echo "Test 2: baseline section < 500 bytes → fail"
CASE2="$SCRATCH/case2"
setup_scratch "$CASE2"
mkdir -p "$CASE2/feature"
cat > "$CASE2/feature/intake.md" <<'EOF'
# Intake

## Existing Codebase

Short baseline.
EOF

OUT=$(cd "$CASE2" && node .apeekkit/scripts/bash/check-phase-contract-impl.js --phase PHASE_TEST --feature-dir feature 2>&1 || true)
assertContains "$OUT" "BaselinePresent [fail]" "short content → fail"
assertContains "$OUT" "< 500" "diagnostic mentions < 500"
_pass "existing-code-baseline-present: fail with short content"

# ── Test 3: No section → fail ──
echo "Test 3: no baseline section → fail"
CASE3="$SCRATCH/case3"
setup_scratch "$CASE3"
mkdir -p "$CASE3/feature"
cat > "$CASE3/feature/intake.md" <<'EOF'
# Intake

## Open Questions

None.
EOF

OUT=$(cd "$CASE3" && node .apeekkit/scripts/bash/check-phase-contract-impl.js --phase PHASE_TEST --feature-dir feature 2>&1 || true)
assertContains "$OUT" "BaselinePresent [fail]" "missing section → fail"
_pass "existing-code-baseline-present: fail when section missing"

echo ""
echo "=== s42-gate-baseline-present: ALL PASSED ==="
