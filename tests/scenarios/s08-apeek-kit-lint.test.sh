#!/usr/bin/env bash
# s08-apeek-kit-lint.test.sh — static lint over .apeekkit/scripts/bash/*.sh.
#
# Born from S03 discovery: contract-check.sh shipped with `local` declarations
# outside any function (RC-bash-runtime), which fails on bash 5.2+ at runtime
# but is invisible to syntax check. Sweep found another instance in
# collect-context.sh and 2 scripts without `set -e` — class confirmed real.
#
# Strategy: run `scripts/apeek-kit-lint.sh`, compare to committed baseline at
# `fixtures/apeek-kit-lint-baseline.json`. Pass on:
#   - identical output to baseline (steady state)
#   - subset of baseline (an issue was fixed — congrats, regen baseline next)
# Fail on:
#   - any issue not present in baseline (new regression)
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TESTS_ROOT="${TESTS_ROOT:-$(cd "$SCRIPT_DIR/.." && pwd)}"
export TESTS_ROOT

source "$TESTS_ROOT/lib/assert.sh"
source "$TESTS_ROOT/lib/setup.sh"

APEEKKIT_HOME="${APEEKKIT_HOME:-$TESTS_ROOT/..}"
BASELINE="$TESTS_ROOT/fixtures/apeek-kit-lint-baseline.json"

assertFileExists "$BASELINE" "lint baseline committed"

# Move into a scratch dir so the diff/keys files don't leak into the
# caller's cwd (which during mutate-and-verify is $APEEKKIT_HOME).
SCRATCH="$TESTS_ROOT/output/scratch/s21-$(date +%s%N 2>/dev/null || date +%s)"
mkdir -p "$SCRATCH"
trap 'rm -rf "$SCRATCH"' EXIT
cd "$SCRATCH"

echo "Phase 1: lint script runs and emits valid JSON"
LINT_OUT=$(APEEKKIT_HOME="$APEEKKIT_HOME" bash "$TESTS_ROOT/scripts/apeek-kit-lint.sh")
echo "$LINT_OUT" > current-lint.json
jq -e . current-lint.json > /dev/null || { echo "FAIL: lint emitted invalid JSON" >&2; exit 1; }
_pass "lint emits parseable JSON"

CURRENT_COUNT=$(jq '.summary.total' current-lint.json)
BASELINE_COUNT=$(jq '.issues | length' "$BASELINE")
echo "  current: $CURRENT_COUNT, baseline: $BASELINE_COUNT"

# ─── Phase 2: known baseline issues are still detected (regression-guard) ─
echo "Phase 2: known issues still surface"
# contract-check.sh local-outside-function MUST still be detected — it's the
# canonical example. If it's gone, baseline needs updating.
CONTRACT_CHECK_HITS=$(jq -r '[.issues[] | select(.check == "local_outside_function" and (.file | endswith("contract-check.sh")))] | length' current-lint.json)
if [ "$CONTRACT_CHECK_HITS" -lt 1 ]; then
  echo "${COLOR_YELLOW}note:${COLOR_RESET} contract-check.sh 'local' issues no longer detected — either fixed (good!) or detector regressed (check linter)."
  echo "  If fixed: regenerate baseline via scripts/apeek-kit-lint.sh > fixtures/apeek-kit-lint-baseline.json"
fi

# ─── Phase 3: NO new issues outside baseline ─────────────────────────────
echo "Phase 3: no new issues outside baseline"
# Build comparison keys: check|file|line — drop snippets which can shift on
# unrelated edits (line-counts inside the affected file).
jq -r '.issues[] | "\(.check)|\(.file)|\(.line)"' current-lint.json | sort -u > current-keys.txt
jq -r '.issues[] | "\(.check)|\(.file)|\(.line)"' "$BASELINE" | sort -u > baseline-keys.txt

NEW_ISSUES=$(comm -23 current-keys.txt baseline-keys.txt)
if [ -n "$NEW_ISSUES" ]; then
  echo "${COLOR_RED}FAIL:${COLOR_RESET} new lint issues not present in baseline:" >&2
  echo "$NEW_ISSUES" | sed 's/^/  + /' >&2
  echo "" >&2
  echo "  Either fix the issue, or accept it and regenerate baseline:" >&2
  echo "    APEEKKIT_HOME=$APEEKKIT_HOME bash scripts/apeek-kit-lint.sh \\" >&2
  echo "      | jq '{generated_at: now|todateiso8601, apeekkit_ref: \"<sha>\", issues: .issues}' \\" >&2
  echo "      > fixtures/apeek-kit-lint-baseline.json" >&2
  exit 1
fi
_pass "no issues outside baseline"

# Also report fixed issues (informational — not a failure)
FIXED_ISSUES=$(comm -13 current-keys.txt baseline-keys.txt)
if [ -n "$FIXED_ISSUES" ]; then
  echo "${COLOR_YELLOW}note:${COLOR_RESET} baseline issues no longer present (regen baseline to clean up):"
  echo "$FIXED_ISSUES" | sed 's/^/  - /'
fi

# ─── Phase 4: severity distribution sane ─────────────────────────────────
echo "Phase 4: severity distribution"
HIGH=$(jq -r '[.issues[] | select(.severity == "HIGH")] | length' current-lint.json)
MED=$(jq -r '[.issues[] | select(.severity == "MEDIUM")] | length' current-lint.json)
echo "  HIGH: $HIGH | MEDIUM: $MED"
# `local` outside function is HIGH — must be at least 1 unless fully fixed in apeek-kit
# (in which case the developer should also update the assertion or remove the scenario).
if [ "$HIGH" -lt 1 ] && [ "$BASELINE_COUNT" -gt 0 ]; then
  echo "${COLOR_YELLOW}note:${COLOR_RESET} 0 HIGH-severity issues detected. Either apeek-kit was cleaned (regen baseline) or detector broke."
fi

echo ""
echo "  ✅ S08 apeek-kit-lint PASS"
