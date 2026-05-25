#!/usr/bin/env bash
# s10-runner-modes.test.sh — exercises orchestrate-headless.sh --dry-run in
# every supported mode and asserts the planned phase set. Promotes mode
# combos (FULL / LITE / LANDING / --no-* flags) from "I trust the code
# does what the docblock says" to deterministic regression coverage.
#
# Why this is feasible without claude:
#   --dry-run prints `[DRY RUN] Would dispatch: ...` for every phase the
#   runner would invoke, plus `⏭️ ... skipped (--flag)` for ones it skips.
#   Pure stdout assertions cover mode-driven phase progression without
#   hitting the LLM.
#
# Caveat: landing mode does file-system checks (figma-extract artifacts)
# and BLOCKS partway through dry-run if they're missing. We only assert
# the entry point (mode label, starting phase), not full progression —
# that needs a real figma-extract fixture (out of scope here).
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TESTS_ROOT="${TESTS_ROOT:-$(cd "$SCRIPT_DIR/.." && pwd)}"
export TESTS_ROOT

source "$TESTS_ROOT/lib/assert.sh"
source "$TESTS_ROOT/lib/setup.sh"

APEEKKIT_HOME="${APEEKKIT_HOME:-$TESTS_ROOT/..}"
RUNNER="$APEEKKIT_HOME/.apeekkit/scripts/bash/orchestrate-headless.sh"
assertFileExists "$RUNNER" "orchestrate-headless.sh present"

SCRATCH=$(setup_scratch_from_fixture runner-modes)
trap 'cleanup_scratch "$SCRATCH"' EXIT
cd "$SCRATCH"
git init -q  # runner expects to be inside a git repo

FEATURE_DIR="specs/001-feature"

# Helper: run dry-run with given flags, capture stdout
run_dry() {
  bash "$RUNNER" --dry-run --feature-dir "$FEATURE_DIR" "$@" "synthetic test" 2>&1 || true
}

# ─── Phase 1: FULL mode runs all phases, no --lite skip markers ────────────
echo "Phase 1: FULL mode"
OUT_FULL=$(run_dry)
assertContains "$OUT_FULL" "Mode: FULL" "Mode label = FULL"
assertContains "$OUT_FULL" "PHASE_PLAN" "FULL: PHASE_PLAN dispatched"
assertContains "$OUT_FULL" "PHASE_TASKS" "FULL: PHASE_TASKS dispatched"
assertContains "$OUT_FULL" "PHASE_TASKS_REVIEW" "FULL: PHASE_TASKS_REVIEW present (not skipped)"
assertContains "$OUT_FULL" "PHASE_IMPLEMENT" "FULL: PHASE_IMPLEMENT dispatched"
assertContains "$OUT_FULL" "PHASE_VERIFY" "FULL: PHASE_VERIFY present"
assertContains "$OUT_FULL" "PHASE_AUDIT" "FULL: PHASE_AUDIT present"
assertContains "$OUT_FULL" "verify-behavioral" "FULL: behavioral verify present"
# FULL must NOT print --lite skip markers
if echo "$OUT_FULL" | grep -q "skipped (--lite"; then
  echo "${COLOR_RED}FAIL:${COLOR_RESET} FULL mode prints --lite skip markers (should not)" >&2
  exit 1
fi
_pass "FULL mode: no --lite skip markers"

# ─── Phase 2: LITE mode skips review + audit + behavioral + flow-analysis ──
echo "Phase 2: LITE mode"
OUT_LITE=$(run_dry --lite)
assertContains "$OUT_LITE" "Mode: LITE" "Mode label = LITE"
assertContains "$OUT_LITE" "PHASE_PLAN" "LITE: PHASE_PLAN still present"
assertContains "$OUT_LITE" "PHASE_IMPLEMENT" "LITE: PHASE_IMPLEMENT still present"
assertContains "$OUT_LITE" "PHASE_TASKS_REVIEW skipped" "LITE: tasks-review skip marker"
assertContains "$OUT_LITE" "PHASE_AUDIT skipped" "LITE: audit skip marker"
# In dry-run, behavioral skip surfaces as absence of `verify-behavioral`
# dispatch (the explicit "Behavioral skipped" message is printed inside
# run_verify, which dry-run short-circuits). Assert the absence.
if echo "$OUT_LITE" | grep -q "Would dispatch: verify-behavioral"; then
  echo "${COLOR_RED}FAIL:${COLOR_RESET} LITE mode dispatched verify-behavioral (should be skipped)" >&2
  exit 1
fi
# Sanity: structural verify is still dispatched (lite ≠ no verify)
assertContains "$OUT_LITE" "Would dispatch: verify-structural" "LITE: verify-structural still dispatched"
_pass "LITE mode: verify-behavioral skipped, verify-structural still runs"

# ─── Phase 3: LANDING mode swaps phase set entirely ────────────────────────
echo "Phase 3: LANDING mode"
OUT_LAND=$(run_dry --landing)
assertContains "$OUT_LAND" "Mode: LANDING" "Mode label = LANDING"
assertContains "$OUT_LAND" "LANDING mode" "landing-mode banner printed"
assertContains "$OUT_LAND" "Route: LANDING_PAGE" "Route forced to LANDING_PAGE"
assertContains "$OUT_LAND" "PHASE_FIGMA_EXTRACT" "LANDING: starts at PHASE_FIGMA_EXTRACT"
# LANDING must NOT dispatch LLM apeekkit.plan / apeekkit.tasks agents
# (they require full context we don't have; landing uses bash-generated lite variants)
if echo "$OUT_LAND" | grep -qE "Would dispatch: apeekkit\.plan|Would dispatch: apeekkit\.tasks"; then
  echo "${COLOR_RED}FAIL:${COLOR_RESET} LANDING mode dispatched LLM plan/tasks (should use bash lite)" >&2
  exit 1
fi
_pass "LANDING mode: skips LLM plan/tasks dispatch (correct pipeline branch)"

# FIX-024: LANDING must include PLAN_LITE + TASKS_LITE + IMPLEMENT phases (bash-generated plan/tasks)
assertContains "$OUT_LAND" "PHASE_PLAN_LITE" "LANDING: PHASE_PLAN_LITE present (FIX-024)"
assertContains "$OUT_LAND" "PHASE_TASKS_LITE" "LANDING: PHASE_TASKS_LITE present (FIX-024)"
assertContains "$OUT_LAND" "Would run: generate-plan-lite.sh" "LANDING: plan-lite dispatched as bash (not LLM)"
assertContains "$OUT_LAND" "Would run: generate-tasks-lite.sh" "LANDING: tasks-lite dispatched as bash (not LLM)"
_pass "LANDING mode: FIX-024 lite phases wired (bash plan+tasks generators)"

# ─── Phase 4: --no-audit alone (without --lite) skips audit only ───────────
echo "Phase 4: --no-audit isolated"
OUT_NA=$(run_dry --no-audit)
assertContains "$OUT_NA" "PHASE_AUDIT skipped" "--no-audit: audit skip marker"
# tasks-review and behavioral must still run
assertContains "$OUT_NA" "PHASE_TASKS_REVIEW" "--no-audit: tasks-review still planned"
assertContains "$OUT_NA" "verify-behavioral" "--no-audit: behavioral still planned"
if echo "$OUT_NA" | grep -q "PHASE_TASKS_REVIEW skipped"; then
  echo "${COLOR_RED}FAIL:${COLOR_RESET} --no-audit incorrectly skipped tasks-review" >&2
  exit 1
fi
_pass "--no-audit: scope isolated to audit (didn't bleed into review/behavioral)"

# ─── Phase 5: --no-behavioral skips behavioral verify only ─────────────────
echo "Phase 5: --no-behavioral isolated"
OUT_NB=$(run_dry --no-behavioral)
# Skip surface in dry-run is absence of dispatch (skip-message lives inside
# run_verify body, which dry-run short-circuits).
if echo "$OUT_NB" | grep -q "Would dispatch: verify-behavioral"; then
  echo "${COLOR_RED}FAIL:${COLOR_RESET} --no-behavioral did not skip verify-behavioral" >&2
  exit 1
fi
assertContains "$OUT_NB" "Would dispatch: verify-structural" "--no-behavioral: structural still dispatched"
assertContains "$OUT_NB" "PHASE_AUDIT" "--no-behavioral: audit still planned (scope isolated)"
assertContains "$OUT_NB" "PHASE_TASKS_REVIEW" "--no-behavioral: tasks-review still planned"
_pass "--no-behavioral: behavioral isolated, other phases intact"

# ─── Phase 6: --no-flow-analysis skips flow-analysis only ─────────────────
echo "Phase 6: --no-flow-analysis isolated"
OUT_NF=$(run_dry --no-flow-analysis)
# Note: PHASE_FLOW_ANALYSIS only triggers from PHASE_SPECIFY start; with
# existing spec.md our runner starts at PHASE_PLAN, skipping flow-analysis
# anyway. So we assert via the Mode label that the flag was accepted
# (no Unknown option error) and full progression continues.
if echo "$OUT_NF" | grep -q "Unknown option"; then
  echo "${COLOR_RED}FAIL:${COLOR_RESET} --no-flow-analysis treated as unknown option" >&2
  exit 1
fi
assertContains "$OUT_NF" "PHASE_PLAN" "--no-flow-analysis: pipeline continues normally"
_pass "--no-flow-analysis flag accepted"

# ─── Phase 7: --install-hooks short-circuits (one-shot exit) ──────────────
# Requires install-git-hooks.sh from [fork] FIX-032. Skip on branches without it.
if [ -f "$APEEKKIT_HOME/.apeekkit/scripts/bash/install-git-hooks.sh" ]; then
  echo "Phase 7: --install-hooks one-shot exit"
  HOOKS_OUT=$(bash "$RUNNER" --install-hooks 2>&1 || true)
  if echo "$HOOKS_OUT" | grep -q "DRY RUN — phases to execute"; then
    echo "${COLOR_RED}FAIL:${COLOR_RESET} --install-hooks did not short-circuit; ran pipeline" >&2
    exit 1
  fi
  assertContains "$HOOKS_OUT" "pre-commit hook" "install hooks runs the installer"
  _pass "--install-hooks: one-shot exit, no pipeline run"
else
  echo "Phase 7: SKIP (--install-hooks requires FIX-032 install-git-hooks.sh, not on this branch)"
fi

# ─── Phase 8: unknown flag is rejected (regression-guard for arg parser) ──
echo "Phase 8: unknown flag rejected"
set +e
ERR_OUT=$(bash "$RUNNER" --no-such-flag --feature-dir "$FEATURE_DIR" "x" 2>&1)
ERR_EC=$?
set -e
if [ "$ERR_EC" -eq 0 ]; then
  echo "${COLOR_RED}FAIL:${COLOR_RESET} unknown flag silently accepted (exit 0)" >&2
  exit 1
fi
assertContains "$ERR_OUT" "Unknown option" "diagnostic message present"
_pass "unknown flag rejected with exit $ERR_EC"

echo ""
echo "  ✅ S01 runner-modes PASS"
