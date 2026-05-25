#!/usr/bin/env bash
# s03-phase-detection.test.sh — detect-phase.sh must map artifact subsets to
# the correct "next-action" phase. Downstream orchestrator branches on this
# output; a regression here silently reorders the pipeline.
#
# Three sub-fixtures exercise three canonical states:
#   only-spec       → PHASE_PLAN (spec done, plan missing)
#   spec-plan       → PHASE_TASKS (plan complete, tasks missing)
#   full-artifacts  → PHASE_VERIFY (tasks + src files, verify report missing)
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TESTS_ROOT="${TESTS_ROOT:-$(cd "$SCRIPT_DIR/.." && pwd)}"
export TESTS_ROOT

source "$TESTS_ROOT/lib/assert.sh"
source "$TESTS_ROOT/lib/setup.sh"

APEEKKIT_HOME="${APEEKKIT_HOME:-$TESTS_ROOT/..}"
APEEKKIT_SCRIPTS="$APEEKKIT_HOME/.apeekkit/scripts/bash"

SCRATCH=$(setup_scratch_from_fixture phase-detect)
trap 'cleanup_scratch "$SCRATCH"' EXIT
cd "$SCRATCH"

run_detect() {
  local dir="$1"
  bash "$APEEKKIT_SCRIPTS/detect-phase.sh" --json --feature-dir "$dir/specs/001-feature"
}

echo "Phase 1: only spec.md → next phase PHASE_PLAN"
OUT1=$(run_detect only-spec)
echo "$OUT1" > only-spec.json
assertJsonPath only-spec.json '.phase' 'PHASE_PLAN' "spec-only → PHASE_PLAN"
assertJsonPath only-spec.json '.artifacts.spec' 'true' "artifacts.spec = true"
assertJsonPath only-spec.json '.artifacts.plan' 'false' "artifacts.plan = false"
assertJsonPath only-spec.json '.route' 'BACKEND_ONLY' "backend-only route"

echo "Phase 2: spec + plan + research + data-model → next phase PHASE_TASKS"
OUT2=$(run_detect spec-plan)
echo "$OUT2" > spec-plan.json
assertJsonPath spec-plan.json '.phase' 'PHASE_TASKS' "plan complete → PHASE_TASKS"
assertJsonPath spec-plan.json '.artifacts.plan' 'true' "plan artifact detected"
assertJsonPath spec-plan.json '.artifacts.research' 'true' "research artifact detected"
assertJsonPath spec-plan.json '.artifacts.dataModel' 'true' "data-model artifact detected"
assertJsonPath spec-plan.json '.artifacts.tasks' 'false' "tasks missing"

echo "Phase 3: everything + tasks + src/ → PHASE_VERIFY (implement done)"
OUT3=$(run_detect full-artifacts)
echo "$OUT3" > full-artifacts.json
assertJsonPath full-artifacts.json '.phase' 'PHASE_VERIFY' "tasks + src present → PHASE_VERIFY"
assertJsonPath full-artifacts.json '.artifacts.tasks' 'true' "tasks artifact detected"

echo "Phase 4: missing feature dir → exit 1 with PHASE_SPECIFY fallback"
set +e
MISSING_OUT=$(bash "$APEEKKIT_SCRIPTS/detect-phase.sh" --json --feature-dir /tmp/nope-this-does-not-exist)
MISSING_EXIT=$?
set -e
assertExitCode "$MISSING_EXIT" "1" "missing dir → exit 1"
echo "$MISSING_OUT" | jq -e '.error | length > 0' > /dev/null \
  && _pass "error field populated" \
  || { echo "FAIL: missing error field"; echo "$MISSING_OUT" >&2; exit 1; }

echo ""
echo "  ✅ S03 phase-detection PASS"
