#!/usr/bin/env bash
# s21-pass6-epic-gates.test.sh — FIX-033 Pass 6: FULL/epic pipeline UI safety net.
#
# Validates:
#   1. apeekkit.ui.md contains FIX-032 contract block (max-width + positions)
#   2. apeekkit.implement.md contains HARD PROHIBITIONS item 10 (fallbacks + Container)
#   3. handle_yield in orchestrate-headless.sh calls check_phase_gate "PHASE_UI"
#   4. PHASE_UI gate in handle_yield is warn-only (|| { echo ... }) for FULL
#   5. LANDING_PAGE route still uses run_phase_with_gate (non-regression)
#
# Pure bash — no LLM, no node execution.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TESTS_ROOT="${TESTS_ROOT:-$(cd "$SCRIPT_DIR/.." && pwd)}"
export TESTS_ROOT

source "$TESTS_ROOT/lib/assert.sh"

APEEKKIT_HOME="${APEEKKIT_HOME:-$TESTS_ROOT/..}"
UI_PROMPT="$APEEKKIT_HOME/.claude/commands/apeekkit.ui.md"
IMPL_PROMPT="$APEEKKIT_HOME/.claude/commands/apeekkit.implement.md"
RUNNER="$APEEKKIT_HOME/.apeekkit/scripts/bash/orchestrate-headless.sh"

assertFileExists "$UI_PROMPT" "apeekkit.ui.md present"
assertFileExists "$IMPL_PROMPT" "apeekkit.implement.md present"
assertFileExists "$RUNNER" "orchestrate-headless.sh present"

# ─── Phase 1: apeekkit.ui.md has FIX-032 contract ─────────────────────────
echo "Phase 1: apeekkit.ui.md contains FIX-032 contract block"
UI_CONTENT=$(cat "$UI_PROMPT")
assertContains "$UI_CONTENT" "FIX-032 contract" "FIX-032 contract block present"
assertContains "$UI_CONTENT" "Max content width" "max-width rule documented"
assertContains "$UI_CONTENT" "Absolute positions" "absolute positions rule documented"
assertContains "$UI_CONTENT" "ContainerComponentUsed" "references Container gate (cross-ref)"
assertContains "$UI_CONTENT" "AbsolutePositionsPreserved" "references Positions gate (cross-ref)"
_pass "apeekkit.ui.md carries FIX-032 prompt rules for UI_WITH_FIGMA route"

# ─── Phase 2: apeekkit.implement.md has HARD PROHIBITIONS ─────────────────
echo "Phase 2: apeekkit.implement.md contains HARD PROHIBITIONS item 10"
IMPL_CONTENT=$(cat "$IMPL_PROMPT")
assertContains "$IMPL_CONTENT" "HARD PROHIBITIONS" "HARD PROHIBITIONS section present"
assertContains "$IMPL_CONTENT" "FIX-033" "FIX-033 label present"
assertContains "$IMPL_CONTENT" "getAbbreviation" "no-abbreviation rule"
assertContains "$IMPL_CONTENT" "Article Title" "no-placeholder-text rule"
assertContains "$IMPL_CONTENT" "synthetic SVG" "no-synthetic-svg rule"
assertContains "$IMPL_CONTENT" "max-w-[1440px]" "max-width rule"
assertContains "$IMPL_CONTENT" "Preserve absolute positions" "positions preservation rule"
_pass "apeekkit.implement.md carries FIX-033 HARD PROHIBITIONS for FULL pipeline"

# ─── Phase 3: handle_yield calls check_phase_gate ────────────────────────
echo "Phase 3: handle_yield in runner calls check_phase_gate PHASE_UI"
# Extract handle_yield function body: lines from handle_yield() { to matching closing } at column 0.
YIELD_BODY=$(awk '/^handle_yield\(\) \{/{p=1} p{print} /^\}/ && p{exit}' "$RUNNER")
assertContains "$YIELD_BODY" 'check_phase_gate "PHASE_UI"' "handle_yield invokes PHASE_UI gate"
assertContains "$YIELD_BODY" "FIX-033" "handle_yield gate call has FIX-033 label"
_pass "handle_yield now enforces PHASE_UI gate after yield completes"

# ─── Phase 4: handle_yield gate is warn-only (no exit 1) ─────────────────
echo "Phase 4: handle_yield gate uses warn-only pattern (|| echo), not exit 1"
# Check no exit 1 in handle_yield body after the gate call
if echo "$YIELD_BODY" | grep -A 5 'check_phase_gate "PHASE_UI"' | grep -q "exit 1"; then
  echo "${COLOR_RED}FAIL:${COLOR_RESET} handle_yield gate is blocking (exit 1 found) — should be warn-only for FULL" >&2
  exit 1
fi
assertContains "$YIELD_BODY" "warn mode" "warn-only explanation in comment/output"
_pass "handle_yield gate is warn-only (FULL pipeline backward compat)"

# ─── Phase 5: LANDING_PAGE route still uses run_phase_with_gate ──────────
echo "Phase 5: LANDING_PAGE route non-regression (still blocking)"
# Look for LANDING_PAGE section of PHASE_UI handler
LANDING_UI=$(grep -A 30 'LANDING_PAGE: requires figma-extract artifacts' "$RUNNER")
assertContains "$LANDING_UI" "run_phase_with_gate" "LANDING_PAGE UI uses run_phase_with_gate"
assertContains "$LANDING_UI" "blocked_contract" "LANDING_PAGE UI still exits on gate failure"
_pass "LANDING_PAGE PHASE_UI remains blocking with retry (no regression)"

# ─── Phase 6: No --check drift on prompt files ───────────────────────────
echo "Phase 6: generate-spec-stubs --check passes (no drift)"
(cd "$APEEKKIT_HOME" && bash .apeekkit/scripts/bash/generate-spec-stubs.sh --check >/dev/null 2>&1) && ec=0 || ec=$?
assertEq "$ec" "0" "--check exit 0 (no YAML↔prompt drift)"
_pass "No generate-spec-stubs drift after Pass 6 edits"

echo ""
echo "  ✅ S08 pass6-epic-gates PASS"
