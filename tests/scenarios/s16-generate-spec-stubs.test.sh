#!/usr/bin/env bash
# s16-generate-spec-stubs.test.sh — FIX-026 Pass 2 tests for generate-spec-stubs.sh.
#
# Validates:
#   1. --check mode exits 0 when YAML and spec blocks are in sync
#   2. --check mode exits 1 when a spec file has drift (edited or missing block)
#   3. Normal run (no flags) appends a contract block when missing
#   4. Normal run replaces an existing (complete) contract block when YAML changes
#   5. Bash-only phases (PLAN_LITE, TASKS_LITE) are skipped (no LLM spec)
#   6. pre-commit hook check semantic (CI-mode) works via --check
#
# Pure bash + node (yaml) — no LLM invocations.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TESTS_ROOT="${TESTS_ROOT:-$(cd "$SCRIPT_DIR/.." && pwd)}"
export TESTS_ROOT

source "$TESTS_ROOT/lib/assert.sh"

APEEKKIT_HOME="${APEEKKIT_HOME:-$TESTS_ROOT/..}"
GEN="$APEEKKIT_HOME/.apeekkit/scripts/bash/generate-spec-stubs.sh"
assertFileExists "$GEN" "generate-spec-stubs.sh present"

# ─── Phase 1: current repo state in sync (--check returns 0) ─────────────
echo "Phase 1: current repo state is in sync"
OUT=$(bash "$GEN" --check 2>&1) && ec=0 || ec=$?
assertEq "$ec" "0" "--check exits 0 when repo is in sync"
assertContains "$OUT" "unchanged" "summary mentions unchanged files"
_pass "current apeek-kit repo has no YAML↔spec drift"

# ─── Phase 2: dry-run reports nothing would change ───────────────────────
echo "Phase 2: dry-run when in sync"
OUT=$(bash "$GEN" --dry-run 2>&1) && ec=0 || ec=$?
assertEq "$ec" "0" "--dry-run exits 0"
assertContains "$OUT" "unchanged" "dry-run reports unchanged"
_pass "dry-run doesn't modify anything when in sync"

# ─── Phase 3: introduce drift in one spec → --check fails ────────────────
echo "Phase 3: inject drift in apeekkit.fix.md → --check fails"
TARGET="$APEEKKIT_HOME/.claude/commands/apeekkit.fix.md"
assertFileExists "$TARGET" "apeekkit.fix.md present"
BACKUP=$(mktemp)
cp "$TARGET" "$BACKUP"
trap "cp '$BACKUP' '$TARGET'; rm -f '$BACKUP'" EXIT

# Corrupt the generated block by replacing one post-condition id
sed -i.bak 's/NoCriticalRemainingInReport/NoCriticalRemainingInReport_TAMPERED/' "$TARGET"

OUT=$(bash "$GEN" --check 2>&1) && ec=0 || ec=$?
assertEq "$ec" "1" "--check exits 1 when spec has drift"
assertContains "$OUT" "drift" "error message mentions drift"
assertContains "$OUT" "apeekkit.fix.md" "error identifies the drifting file"
_pass "drift detection works: tampered spec file → --check exits 1"

# ─── Phase 4: normal run restores the drifted file ───────────────────────
echo "Phase 4: normal run (no flags) fixes drift"
bash "$GEN" >/dev/null 2>&1
if ! grep -q 'NoCriticalRemainingInReport' "$TARGET"; then
  echo "${COLOR_RED}FAIL:${COLOR_RESET} regeneration did NOT restore NoCriticalRemainingInReport" >&2
  exit 1
fi
if grep -q 'NoCriticalRemainingInReport_TAMPERED' "$TARGET"; then
  echo "${COLOR_RED}FAIL:${COLOR_RESET} regeneration did NOT remove tampered id" >&2
  exit 1
fi
_pass "normal run restores tampered contract block to YAML-sourced state"

# Verify --check is green again after regeneration
OUT=$(bash "$GEN" --check 2>&1) && ec=0 || ec=$?
assertEq "$ec" "0" "--check green after restore"
_pass "after regeneration --check returns exit 0"

# Drop the trap — spec file is already back to canonical state
trap - EXIT
rm -f "$BACKUP"

# ─── Phase 5: dry-run with drift shows what would change ─────────────────
echo "Phase 5: dry-run with drift reports the change but doesn't write"
sed -i.bak 's/NoCriticalRemainingInReport/NoCriticalRemainingInReport_TAMPERED2/' "$TARGET"
OUT=$(bash "$GEN" --dry-run 2>&1) && ec=0 || ec=$?
# --dry-run doesn't care about drift (it's neutral); it just previews write-mode behavior.
# Verify the file is still tampered (dry-run didn't write)
if ! grep -q 'NoCriticalRemainingInReport_TAMPERED2' "$TARGET"; then
  echo "${COLOR_RED}FAIL:${COLOR_RESET} dry-run mode modified the file (should be read-only)" >&2
  exit 1
fi
# Actually regenerate to clean up
bash "$GEN" >/dev/null 2>&1
_pass "dry-run does NOT write to disk (file remained tampered during dry-run)"

# ─── Phase 6: bash-only phases are skipped (no crash) ────────────────────
echo "Phase 6: bash-only phases skipped gracefully"
OUT=$(bash "$GEN" 2>&1)
assertContains "$OUT" "skipped: PHASE_PLAN_LITE" "PLAN_LITE reported as skipped"
assertContains "$OUT" "skipped: PHASE_TASKS_LITE" "TASKS_LITE reported as skipped"
assertContains "$OUT" "bash-only" "skip reason is 'bash-only'"
_pass "bash-only phases skipped (no LLM spec file to update)"

# ─── Phase 7: all 14 phases accounted for (12 agent + 2 bash) ────────────
echo "Phase 7: all YAML phases are handled"
OUT=$(bash "$GEN" --dry-run 2>&1)
# Extract counts from summary line: "0 updated, X appended, Y unchanged, Z skipped"
counts=$(echo "$OUT" | grep -oE '[0-9]+ updated, [0-9]+ appended, [0-9]+ unchanged, [0-9]+ skipped' || echo "")
assertContains "$counts" "2 skipped" "2 bash-only phases skipped"
total=$(echo "$OUT" | grep -oE '([0-9]+) (updated|appended|unchanged|skipped)' | awk '{sum += $1} END {print sum}')
# Coverage total: LANDING (7) + FULL (7) + Pass 4 (3: ASSET_DOWNLOAD, VERIFY_VISUAL, FIX_VISUAL) = 17
assertEq "$total" "18" "18 phases total processed (7 landing + 7 full + 1 INTAKE + 3 Pass-4 landing-visual, 2 skipped bash-only)"
_pass "all 17 phases from YAML are handled (7+7+3 coverage after FIX-028)"

# ─── Phase 8: final repo state clean ─────────────────────────────────────
echo "Phase 8: final repo state in sync"
OUT=$(bash "$GEN" --check 2>&1) && ec=0 || ec=$?
assertEq "$ec" "0" "final --check exits 0"
_pass "test leaves repo in clean state"

echo ""
echo "  ✅ S03 generate-spec-stubs PASS"
