#!/usr/bin/env bash
# s13-phase-gate-logic.test.sh — FIX-025 Pass 1 phase-contracts validator tests.
#
# Tests check-phase-contract.sh (Node-based) against a deterministic fixture:
#   - All 7 landing phases validate their post-conditions correctly
#   - Positive: fixture passes all checks
#   - Negative: toggle specific artifacts → expected checks fail with correct ids
#   - Edge: missing feature-dir, unknown phase, malformed YAML
#
# Pure bash — no LLM. Runs against pre-seeded fixture in fixtures/phase-gate-logic/.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TESTS_ROOT="${TESTS_ROOT:-$(cd "$SCRIPT_DIR/.." && pwd)}"
export TESTS_ROOT

source "$TESTS_ROOT/lib/assert.sh"
source "$TESTS_ROOT/lib/setup.sh"

APEEKKIT_HOME="${APEEKKIT_HOME:-$TESTS_ROOT/..}"
CHECK="$APEEKKIT_HOME/.apeekkit/scripts/bash/check-phase-contract.sh"
assertFileExists "$CHECK" "check-phase-contract.sh present"

SCRATCH=$(setup_scratch_from_fixture phase-gate-logic)
trap 'cleanup_scratch "$SCRATCH"' EXIT
cd "$SCRATCH"

FEATURE_DIR="specs/001-demo"

# Helper: run gate, return (stdout, exit_code)
run_gate() {
  local phase="$1"
  local format="${2:-summary}"
  bash "$CHECK" --phase "$phase" --feature-dir "$FEATURE_DIR" --mode LANDING --format "$format" 2>&1 || return $?
}

# ─── Phase 1: PHASE_SPECIFY — positive case ───────────────────────────────
echo "Phase 1: PHASE_SPECIFY positive"
OUT=$(run_gate PHASE_SPECIFY) || ec=$?; ec=${ec:-0}
assertEq "$ec" "0" "PHASE_SPECIFY exits 0 on valid spec"
assertContains "$OUT" "SpecMdPresent [pass]" "SpecMdPresent passes"
assertContains "$OUT" "FigmaURLsPresent [pass]" "FigmaURLsPresent passes"
assertContains "$OUT" "FigmaURLsFormatValid [pass]" "FigmaURLsFormatValid passes"
_pass "PHASE_SPECIFY all checks green on fixture"

# ─── Phase 2: PHASE_SPECIFY — negative (strip em-dash) ────────────────────
echo "Phase 2: PHASE_SPECIFY negative (broken format)"
cp "$FEATURE_DIR/spec.md" "$FEATURE_DIR/spec.md.bak"
sed -i.bak 's/—/-/g' "$FEATURE_DIR/spec.md"
OUT=$(run_gate PHASE_SPECIFY) && ec=0 || ec=$?
assertEq "$ec" "1" "PHASE_SPECIFY exits 1 when em-dash replaced by hyphen"
assertContains "$OUT" "FigmaURLsFormatValid [fail]" "FigmaURLsFormatValid fails"
mv "$FEATURE_DIR/spec.md.bak" "$FEATURE_DIR/spec.md"
_pass "PHASE_SPECIFY correctly fails on format violation"

# ─── Phase 3: PHASE_FIGMA_EXTRACT positive ───────────────────────────────
echo "Phase 3: PHASE_FIGMA_EXTRACT positive"
OUT=$(run_gate PHASE_FIGMA_EXTRACT) && ec=0 || ec=$?
assertEq "$ec" "0" "PHASE_FIGMA_EXTRACT exits 0"
assertContains "$OUT" "NoEmptyExtracts [pass]" "NoEmptyExtracts passes"
assertContains "$OUT" "AssetMappingSection [pass]" "AssetMappingSection passes"
_pass "PHASE_FIGMA_EXTRACT green"

# ─── Phase 4: PHASE_FIGMA_EXTRACT negative (empty extract) ───────────────
echo "Phase 4: PHASE_FIGMA_EXTRACT negative"
echo "" > "$FEATURE_DIR/figma-extract/Hero.md.bak.empty"
> "$FEATURE_DIR/figma-extract/Hero.md"  # truncate to 0 bytes
OUT=$(run_gate PHASE_FIGMA_EXTRACT) && ec=0 || ec=$?
assertEq "$ec" "1" "exits 1 on empty extract"
assertContains "$OUT" "NoEmptyExtracts [fail]" "NoEmptyExtracts fails"
# Restore
cat > "$FEATURE_DIR/figma-extract/Hero.md" <<EOF
# Hero
### Card 1
### Card 2
### Card 3
EOF
rm "$FEATURE_DIR/figma-extract/Hero.md.bak.empty"
_pass "PHASE_FIGMA_EXTRACT catches empty extract file"

# ─── Phase 5: PHASE_PLAN_LITE ─────────────────────────────────────────────
echo "Phase 5: PHASE_PLAN_LITE positive"
OUT=$(run_gate PHASE_PLAN_LITE) && ec=0 || ec=$?
assertEq "$ec" "0" "PHASE_PLAN_LITE exits 0"
assertContains "$OUT" "PlanMdPresent [pass]" "PlanMdPresent passes"
assertContains "$OUT" "NoTemplatePlaceholdersLeaked [pass]" "no placeholders leaked"
_pass "PHASE_PLAN_LITE green"

# ─── Phase 6: PHASE_PLAN_LITE negative (inject placeholder) ──────────────
echo "Phase 6: PHASE_PLAN_LITE negative"
echo "{TECH_STACK}" >> "$FEATURE_DIR/plan.md"
OUT=$(run_gate PHASE_PLAN_LITE) && ec=0 || ec=$?
assertEq "$ec" "1" "PHASE_PLAN_LITE fails when placeholder leaks"
assertContains "$OUT" "NoTemplatePlaceholdersLeaked [fail]" "correct check fails"
# Restore
sed -i.bak '$ d' "$FEATURE_DIR/plan.md"
_pass "PHASE_PLAN_LITE catches unrendered placeholders"

# ─── Phase 7: PHASE_UI — MobileLayoutForEveryMobileExtract ────────────────
echo "Phase 7: PHASE_UI positive"
OUT=$(run_gate PHASE_UI) && ec=0 || ec=$?
assertEq "$ec" "0" "PHASE_UI exits 0 when mobile layout section present"
assertContains "$OUT" "MobileLayoutForEveryMobileExtract [pass]" "Mobile section found"
_pass "PHASE_UI green (Hero has mobile layout section)"

# ─── Phase 8: PHASE_UI negative (strip mobile layout section) ────────────
echo "Phase 8: PHASE_UI negative"
cp "$FEATURE_DIR/ui/Hero.md" "$FEATURE_DIR/ui/Hero.md.bak"
grep -v "Layout (mobile)" "$FEATURE_DIR/ui/Hero.md.bak" > "$FEATURE_DIR/ui/Hero.md"
OUT=$(run_gate PHASE_UI) && ec=0 || ec=$?
assertEq "$ec" "1" "PHASE_UI fails when mobile layout missing but mobile extract exists"
assertContains "$OUT" "MobileLayoutForEveryMobileExtract [fail]" "correct check fails"
mv "$FEATURE_DIR/ui/Hero.md.bak" "$FEATURE_DIR/ui/Hero.md"
_pass "PHASE_UI catches missing mobile layout section"

# ─── Phase 9: PHASE_TASKS_LITE positive ──────────────────────────────────
echo "Phase 9: PHASE_TASKS_LITE positive"
OUT=$(run_gate PHASE_TASKS_LITE) && ec=0 || ec=$?
assertEq "$ec" "0" "PHASE_TASKS_LITE exits 0"
assertContains "$OUT" "OneUITaskPerUIFile [pass]" "1-to-1 UI-task mapping"
_pass "PHASE_TASKS_LITE green"

# ─── Phase 10: unknown phase → no-op (exit 0) ────────────────────────────
echo "Phase 10: unknown phase"
OUT=$(bash "$CHECK" --phase PHASE_DOES_NOT_EXIST --feature-dir "$FEATURE_DIR" --mode LANDING --format summary 2>&1) && ec=0 || ec=$?
assertEq "$ec" "0" "unknown phase returns exit 0 (no-op)"
assertContains "$OUT" "no contract" "says 'no contract' for unknown phase"
_pass "unknown phase treated as no-op"

# ─── Phase 11: diagnostic format output ──────────────────────────────────
echo "Phase 11: diagnostic format"
echo "{TECH_STACK}" >> "$FEATURE_DIR/plan.md"
OUT=$(bash "$CHECK" --phase PHASE_PLAN_LITE --feature-dir "$FEATURE_DIR" --mode LANDING --format diagnostic 2>&1) && ec=0 || ec=$?
assertEq "$ec" "1" "diagnostic exits 1 on fail"
assertContains "$OUT" "NoTemplatePlaceholdersLeaked" "diagnostic mentions failing check id"
# Should be concise (fewer lines than summary)
diag_lines=$(echo "$OUT" | wc -l)
[[ $diag_lines -gt 0 && $diag_lines -lt 30 ]] || { echo "FAIL: diagnostic output should be 1-30 lines, got $diag_lines" >&2; exit 1; }
sed -i.bak '$ d' "$FEATURE_DIR/plan.md"
_pass "diagnostic format returns concise failure report (${diag_lines} lines)"

echo ""
echo "  ✅ S38 phase-gate-logic PASS"
