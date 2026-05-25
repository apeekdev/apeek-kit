#!/usr/bin/env bash
# run-all.sh — Run BOTH test layers: unit (BATS) + integration scenarios.
#
# Layer 1 — Unit: unit/bash/*.bats (BATS) — individual bash scripts
# Layer 2 — Integration: scenarios/*.test.sh — full pipeline / orchestrator
#
# Exit 0 if all pass; exit 1 if any fail. CI entrypoint.
#
# IMPORTANT: `pipefail` must be on. Without it, `bash scenario | tee log`
# returns tee's exit (always 0), and a failing scenario is silently counted
# as pass — the test suite lies about its own status. Learned the hard way on
# the baseline-tests run against df628de^.
set -u
set -o pipefail

TESTS_ROOT="$(cd "$(dirname "$0")" && pwd)"
APEEKKIT_ROOT="$(cd "$TESTS_ROOT/.." && pwd)"
export TESTS_ROOT

COLOR_RED=$'\033[0;31m'
COLOR_GREEN=$'\033[0;32m'
COLOR_YELLOW=$'\033[0;33m'
COLOR_RESET=$'\033[0m'

mkdir -p "$TESTS_ROOT/output"
log_file="$TESTS_ROOT/output/run-all.log"
: > "$log_file"

# ── Layer 1: Unit tests (BATS) ───────────────────────────────────────────────
unit_passed=0
unit_failed=0
bats_bin="$APEEKKIT_ROOT/node_modules/.bin/bats"
bats_files=("$TESTS_ROOT"/unit/bash/*.bats)

if [ -x "$bats_bin" ] && [ -e "${bats_files[0]}" ]; then
  echo ""
  echo "═══ Layer 1: Unit tests (BATS) ═══"
  if "$bats_bin" "${bats_files[@]}" 2>&1 | tee -a "$log_file"; then
    unit_passed=$("$bats_bin" "${bats_files[@]}" 2>/dev/null | grep -cE "^ok ")
    echo "${COLOR_GREEN}✓ BATS unit tests: $unit_passed passed${COLOR_RESET}"
  else
    unit_failed=$("$bats_bin" "${bats_files[@]}" 2>/dev/null | grep -cE "^not ok " || true)
    unit_passed=$("$bats_bin" "${bats_files[@]}" 2>/dev/null | grep -cE "^ok " || true)
    echo "${COLOR_RED}✗ BATS unit tests: $unit_failed failed, $unit_passed passed${COLOR_RESET}"
  fi
elif [ ! -x "$bats_bin" ]; then
  echo "${COLOR_YELLOW}⚠ BATS not installed at $bats_bin — skipping unit tests${COLOR_RESET}" | tee -a "$log_file"
  echo "  Install: cd $APEEKKIT_ROOT && npm install" | tee -a "$log_file"
fi

# ── Layer 2: Integration scenarios ───────────────────────────────────────────
scenarios=("$TESTS_ROOT"/scenarios/*.test.sh)
if [ ! -e "${scenarios[0]}" ]; then
  echo "No scenarios found in $TESTS_ROOT/scenarios/" >&2
  exit 2
fi

passed=0
failed=0
failed_names=()

echo ""
echo "═══ Layer 2: Integration scenarios ═══"
for script in "${scenarios[@]}"; do
  name=$(basename "$script" .test.sh)
  echo ""
  echo "▶ $name"
  if bash "$script" 2>&1 | tee -a "$log_file"; then
    passed=$((passed + 1))
    echo "${COLOR_GREEN}✓ $name${COLOR_RESET}"
  else
    failed=$((failed + 1))
    failed_names+=("$name")
    echo "${COLOR_RED}✗ $name${COLOR_RESET}"
  fi
done

# ── Summary ─────────────────────────────────────────────────────────────────
total=$((passed + failed))
echo ""
echo "─────────────────────────────────────"
echo " Unit (BATS):  $unit_passed pass, $unit_failed fail"
echo " Integration:  $passed/$total passed"
if [ "$failed" -gt 0 ]; then
  echo " ${COLOR_RED}Failed scenarios:${COLOR_RESET} ${failed_names[*]}"
fi
echo " Log: $log_file"
echo "─────────────────────────────────────"

[ "$failed" -eq 0 ] && [ "$unit_failed" -eq 0 ]
