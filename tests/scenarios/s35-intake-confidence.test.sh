#!/usr/bin/env bash
# s35-intake-confidence.test.sh — Confidence levels: high/medium/low behavior
# in figma-sections.json. Validates intake agent documents confidence rules.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TESTS_ROOT="${TESTS_ROOT:-$(cd "$SCRIPT_DIR/.." && pwd)}"
export TESTS_ROOT
source "$TESTS_ROOT/lib/assert.sh"

APEEKKIT_HOME="${APEEKKIT_HOME:-$TESTS_ROOT/..}"
INTAKE="$APEEKKIT_HOME/.claude/commands/apeekkit.intake.md"

# ── Test 1: Intake agent documents confidence levels ──
echo "Test 1: confidence levels documented"
for level in high medium low; do
  OUT=$(grep -c "$level" "$INTAKE")
  assertTrue "[ $OUT -gt 0 ]" "confidence '$level' mentioned"
done
_pass "all 3 confidence levels documented"

# ── Test 2: figma-sections.json schema documented ──
echo "Test 2: figma-sections.json output schema"
OUT=$(grep 'figma-sections.json' "$INTAKE" | head -5)
assertNotEmpty "$OUT" "figma-sections.json referenced"
OUT2=$(grep 'confidence' "$INTAKE" | grep -i 'high\|medium\|low' | head -3)
assertNotEmpty "$OUT2" "confidence field in schema"
_pass "figma-sections.json schema with confidence field"

# ── Test 3: Phase contract has confidence-not-low check ──
echo "Test 3: phase-contracts.yaml has confidence-not-low"
YAML="$APEEKKIT_HOME/.apeekkit/contracts/phase-contracts.yaml"
OUT=$(grep 'confidence-not-low' "$YAML" | head -3)
assertNotEmpty "$OUT" "confidence-not-low check type in YAML"
_pass "confidence-not-low gate in phase-contracts"

echo ""
echo "=== s35-intake-confidence: ALL PASSED ==="
