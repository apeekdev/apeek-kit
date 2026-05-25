#!/usr/bin/env bash
# s02-prompt-bloat.test.sh — early-warning sensor for prompt inflation.
#
# Backlog concern: v5 remediation added +580 lines to verify/implement/tasks
# without measurable precision gain. Without a sensor, prompts creep; with
# this scenario, any apeekkit.*.md file that grows past threshold_multiplier
# (default 1.20x) vs the committed baseline fails CI.
#
# Intentional growth is fine — rerun `scripts/update-prompt-baseline.sh` and
# commit the regenerated `fixtures/prompt-baseline.json`. That makes the
# expansion explicit in git history.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TESTS_ROOT="${TESTS_ROOT:-$(cd "$SCRIPT_DIR/.." && pwd)}"
export TESTS_ROOT

source "$TESTS_ROOT/lib/assert.sh"

APEEKKIT_HOME="${APEEKKIT_HOME:-$TESTS_ROOT/..}"
BASELINE="$TESTS_ROOT/fixtures/prompt-baseline.json"

assertFileExists "$BASELINE" "prompt baseline committed"

THRESHOLD=$(jq -r '.threshold_multiplier' "$BASELINE")
BASE_TOTAL=$(jq -r '.total_lines' "$BASELINE")
BASE_REF=$(jq -r '.apeekkit_ref' "$BASELINE")
echo "Phase 1: compare against baseline (ref $BASE_REF, threshold ${THRESHOLD}x)"

# Per-file check
violations=()
over_threshold_count=0
new_files=()

while IFS= read -r f; do
  [ -f "$f" ] || continue
  name=$(basename "$f")
  current=$(wc -l < "$f" | tr -d ' ')
  base=$(jq -r --arg n "$name" '.files[$n] // "null"' "$BASELINE")
  if [ "$base" = "null" ]; then
    new_files+=("$name ($current lines)")
    continue
  fi
  # awk for float compare — base * threshold
  max_allowed=$(awk -v b="$base" -v t="$THRESHOLD" 'BEGIN{printf "%.0f", b*t}')
  if [ "$current" -gt "$max_allowed" ]; then
    violations+=("$name: baseline=$base current=$current limit=$max_allowed")
    over_threshold_count=$((over_threshold_count + 1))
  fi
done < <(find "$APEEKKIT_HOME/.claude/commands" -name 'apeekkit.*.md' -maxdepth 1 -type f)

# Total line count check — catches death-by-1000-tiny-additions
current_total=$(find "$APEEKKIT_HOME/.claude/commands" -name 'apeekkit.*.md' -maxdepth 1 -type f \
  -exec cat {} + | wc -l | tr -d ' ')
max_total=$(awk -v b="$BASE_TOTAL" -v t="$THRESHOLD" 'BEGIN{printf "%.0f", b*t}')

fail=false

if [ ${#violations[@]} -gt 0 ]; then
  echo "${COLOR_RED}FAIL:${COLOR_RESET} $over_threshold_count file(s) exceeded ${THRESHOLD}x threshold:" >&2
  for v in "${violations[@]}"; do echo "  - $v" >&2; done
  fail=true
fi

if [ "$current_total" -gt "$max_total" ]; then
  echo "${COLOR_RED}FAIL:${COLOR_RESET} total lines $current_total > $max_total (baseline $BASE_TOTAL × $THRESHOLD)" >&2
  fail=true
fi

if [ ${#new_files[@]} -gt 0 ]; then
  # New prompt files are a soft warning, not a failure — mark for visibility.
  echo "${COLOR_YELLOW}note:${COLOR_RESET} ${#new_files[@]} new apeekkit.*.md file(s) not in baseline:"
  for n in "${new_files[@]}"; do echo "  + $n"; done
  echo "  (rerun scripts/update-prompt-baseline.sh to acknowledge)"
fi

if $fail; then
  exit 1
fi

_pass "total $current_total lines across $(jq '.files | length' "$BASELINE") baseline files — within threshold"

echo ""
echo "  ✅ S02 prompt-bloat PASS"
