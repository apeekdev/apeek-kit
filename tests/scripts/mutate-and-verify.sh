#!/usr/bin/env bash
# mutate-and-verify.sh — behavioral sensitivity test for the test suite.
#
# Baseline-tests proves the test suite reacts to *missing* apeek-kit scripts
# (exit 127, file not found). That's a structural sensor. This script proves
# the test suite reacts to *subtle behavioral mutations* inside scripts that are
# present — flipping a predicate, swallowing an exit code, short-circuiting a
# check. Elevates the test suite from "file-exists smoke" to "behavioral gate".
#
# Protocol per mutation:
#   1. Sanity: apeek-kit tree must be clean (no uncommitted changes).
#   2. Apply one-line `sed` mutation to a specific script.
#   3. Verify sed actually changed the file (pattern matched).
#   4. Run test suite (`run-all.sh`), capture exit + Failed list.
#   5. Restore the file via `git checkout --`.
#   6. Assert: test suite exited non-zero AND each expected scenario is in Failed.
#   7. Assert: no unexpected extra scenarios failed.
#
# DANGEROUS: temporarily edits apeek-kit source. Guards:
#   - refuses if `git diff`/`git diff --cached` is non-empty
#   - restore happens in a trap + inner loop, so crashes still restore
#   - `--yes` required for the actual mutation pass; default is dry-run.
#
# Usage:
#   bash scripts/mutate-and-verify.sh              # dry-run (lists mutations)
#   bash scripts/mutate-and-verify.sh --yes        # run for real

# -u (nounset) intentionally off — this script does defensive `set +e; …; $?`
# patterns and the tooling around `run_output=$(…)` trips -u on Windows bash
# in ways that are annoying to diagnose without value.
set -eo pipefail

TESTS_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APEEKKIT_HOME="${APEEKKIT_HOME:-$TESTS_ROOT/..}"

CONFIRM=false
while [ $# -gt 0 ]; do
  case "$1" in
    --yes) CONFIRM=true; shift ;;
    -h|--help) head -30 "$0" | sed -n 's/^# \{0,1\}//p'; exit 0 ;;
    *) echo "Unknown arg: $1" >&2; exit 2 ;;
  esac
done

if [ ! -d "$APEEKKIT_HOME/.git" ]; then
  echo "Error: $APEEKKIT_HOME is not a git repo" >&2
  exit 2
fi

# Mutation catalogue. Format: ID|file|sed_cmd|expected_failing_scenarios|why
# Targets are chosen so each mutation is semantically surgical — a single
# behavioural flip that would plausibly appear in a real regression.
# Single-quoted: no bash expansion, sed sees what you write verbatim.
# sed -E gotchas that still apply:
#   `(` and `)` must be escaped as `\(` / `\)` for literal match
#   `$` must be escaped as `\$` for literal match
#   `{` / `}` must be escaped as `\{` / `\}` in GNU sed ERE — otherwise GNU
#     sed treats `{` as the opening of `{n,m}` repetition and errors out.
MUTATIONS=(
  'M1|.apeekkit/scripts/bash/run-executors-impl.js|s/passed: predicate_evaluation.matched/passed: true/|s02-vitest-include-mismatch,s07-bootstrap-gates,s08-integration-all-mocked,s09-e2e-decorative|predicate result ignored — every executor reports pass'
  'M2|.apeekkit/scripts/bash/run-executors-impl.js|s/process.exit\(anyFailure \? 1 : 0\)/process.exit(0)/|s02-vitest-include-mismatch,s07-bootstrap-gates,s08-integration-all-mocked,s09-e2e-decorative|runner always exits 0 — failure hidden from caller'
  'M3|.apeekkit/scripts/bash/fix-cycle-guardian-impl.js|s/regression_detected = reasons.length > 0/regression_detected = false/|s04-regression-cycle|guardian silently accepts regression (worst possible bug)'
  "M4|.apeekkit/scripts/bash/generate-receipt-impl.js|s/receipt.status = 'INCOMPLETE'/receipt.status = 'COMPLETE'/|s07-bootstrap-gates,s08-integration-all-mocked,s09-e2e-decorative|receipt status always COMPLETE regardless of blockers"
  'M5|.apeekkit/scripts/bash/validate-receipt-impl.js|s/process.exit\(1\);/process.exit(0);/|s02-vitest-include-mismatch,s03-critical-in-main,s07-bootstrap-gates,s08-integration-all-mocked,s09-e2e-decorative|commit gate never blocks on INCOMPLETE'
  'M6|.apeekkit/scripts/bash/graph-check.sh|s/for name in \$names; do/for name in ; do/|s12-rc11-prop-not-wired|graph-check never iterates over exported symbols → 0 issues'
  'M7|.apeekkit/scripts/bash/validate-tasks-schema-impl.js|s/process.exit\(1\);/process.exit(0);/|s05-schema-enforcement,s06-registry-enforcement|schema hook exits 0 on violations → wrapper does not block'
  'M8|.apeekkit/scripts/bash/validate-tasks-schema-impl.js|s/if \(!matchesRegistry/if (false \&\& !matchesRegistry/|s06-registry-enforcement|registry layer 2 disabled — rogue executors accepted'
  'M9|.apeekkit/scripts/bash/generate-receipt-impl.js|s/ executor\(s\) failed out of \$\{total\}/ executors failed/|s07-bootstrap-gates|blocker message loses count-out-of-total suffix (caught only by tightened S07 assertion)'
  'M10|.apeekkit/scripts/bash/triage-failures-impl.js|s/if \(failure.timed_out\) return .executor_timeout.;/if (failure.timed_out) return "executor_failed";/|s15-triage-classification|triage misclassifies timeouts as generic failures'
  'M11|.apeekkit/scripts/bash/detect-phase.sh|s/elif \$has_tasks; then/elif false; then/|s16-phase-detection|detect-phase never advances past PHASE_TASKS — tasks/src presence ignored'
  'M12|.apeekkit/scripts/bash/compute-scores.sh|s/0\.4\*\$PIPELINE/0.5*\$PIPELINE/|s17-compute-scores|composite score uses wrong weights — ship/tooling decisions drift'
  'M13|.apeekkit/scripts/bash/verify-issue-closure-impl.js|s/return exit_code === parseInt\(m\[1\], 10\)/return true/|s22-issue-closure|closure check always returns true — STILL_OPEN never emitted, Layer 5 silently opens every gate'
)

COLOR_RED=$'\033[0;31m'
COLOR_GREEN=$'\033[0;32m'
COLOR_YELLOW=$'\033[0;33m'
COLOR_RESET=$'\033[0m'

echo "─────────────────────────────────────"
echo " mutate-and-verify"
echo "   tests:    $TESTS_ROOT"
echo "   apeek-kit:   $APEEKKIT_HOME"
echo "   mutations:  ${#MUTATIONS[@]}"
echo "   mode:       $([ "$CONFIRM" = true ] && echo APPLY || echo DRY-RUN)"
echo "─────────────────────────────────────"
echo ""

if [ "$CONFIRM" != true ]; then
  echo "Planned mutations (rerun with --yes to execute):"
  for m in "${MUTATIONS[@]}"; do
    IFS='|' read -r id file sed_cmd expected why <<< "$m"
    echo "  $id  $file"
    echo "      sed:      $sed_cmd"
    echo "      expects:  $expected"
    echo "      rationale: $why"
    echo ""
  done
  exit 0
fi

# Dirty-tree guard (tracked changes only — untracked files don't affect the
# mutated file).
cd "$APEEKKIT_HOME"
if ! git diff --quiet || ! git diff --cached --quiet; then
  echo "${COLOR_RED}Error${COLOR_RESET}: $APEEKKIT_HOME has uncommitted changes. Commit/stash first." >&2
  git status --short >&2
  exit 2
fi

# Snapshot every potential target to a backup file before any mutation runs.
# Restore from backup regardless of whether the file is tracked by git — works
# for freshly-added PR 4 scripts that haven't been committed yet.
ALL_MUTATION_TARGETS=(
  .apeekkit/scripts/bash/run-executors-impl.js
  .apeekkit/scripts/bash/run-executors.sh
  .apeekkit/scripts/bash/fix-cycle-guardian-impl.js
  .apeekkit/scripts/bash/generate-receipt-impl.js
  .apeekkit/scripts/bash/validate-receipt-impl.js
  .apeekkit/scripts/bash/graph-check.sh
  .apeekkit/scripts/bash/validate-tasks-schema-impl.js
  .apeekkit/scripts/bash/triage-failures-impl.js
  .apeekkit/scripts/bash/detect-phase.sh
  .apeekkit/scripts/bash/compute-scores.sh
  .apeekkit/scripts/bash/verify-issue-closure-impl.js
)

BACKUP_DIR="$TESTS_ROOT/output/mutate-backups"
mkdir -p "$BACKUP_DIR"
for relpath in "${ALL_MUTATION_TARGETS[@]}"; do
  src="$APEEKKIT_HOME/$relpath"
  [ -f "$src" ] || continue
  dst="$BACKUP_DIR/$(echo "$relpath" | tr '/' '_').bak"
  cp "$src" "$dst"
done

restore_all() {
  for relpath in "${ALL_MUTATION_TARGETS[@]}"; do
    src="$APEEKKIT_HOME/$relpath"
    dst="$BACKUP_DIR/$(echo "$relpath" | tr '/' '_').bak"
    [ -f "$dst" ] || continue
    cp "$dst" "$src" 2>/dev/null || true
  done
}
trap restore_all EXIT

caught=0
missed=0
skipped=0
noops=0
report=()

for m in "${MUTATIONS[@]}"; do
  IFS='|' read -r id file sed_cmd expected_csv why <<< "$m"
  target="$APEEKKIT_HOME/$file"
  echo ""
  echo "${COLOR_YELLOW}▶ $id${COLOR_RESET}  $file"
  echo "  why: $why"

  if [ ! -f "$target" ]; then
    echo "  ${COLOR_YELLOW}⚠ SKIP${COLOR_RESET}: target file missing"
    skipped=$((skipped + 1))
    report+=("$id SKIP missing-file")
    continue
  fi

  before_hash=$(sha1sum "$target" | awk '{print $1}')
  sed -i -E "$sed_cmd" "$target"
  after_hash=$(sha1sum "$target" | awk '{print $1}')

  if [ "$before_hash" = "$after_hash" ]; then
    echo "  ${COLOR_YELLOW}⚠ NO-OP${COLOR_RESET}: sed pattern did not match — mutation not applied"
    noops=$((noops + 1))
    report+=("$id NO-OP pattern-didnt-match")
    continue
  fi
  # Run test suite, capture via tempfile. Early attempts used `$(... 2>&1)` but
  # that hung on git-bash for reasons still unclear (works standalone, doesn't
  # work here). Tempfile is equivalent and deterministic.
  test_out="$TESTS_ROOT/output/mutate-tests.out"
  set +e
  APEEKKIT_HOME="$APEEKKIT_HOME" bash "$TESTS_ROOT/run-all.sh" > "$test_out" 2>&1
  run_exit=$?
  set -e
  run_output=$(cat "$test_out")

  # Restore this file now so the next mutation starts from a clean tree.
  bak="$BACKUP_DIR/$(echo "$file" | tr '/' '_').bak"
  cp "$bak" "$target"

  # Evaluate: test suite must have failed (non-zero) AND each expected scenario
  # must be in the Failed list AND no unexpected scenario may have failed.
  # ANSI escape codes must be stripped before parsing the summary line, or
  # they leak into the failed-list tokens.
  clean_output=$(echo "$run_output" | sed -E $'s/\x1b\\[[0-9;]*m//g')
  # The summary line is "  Failed: s01-happy s02-..." (leading whitespace).
  # Per-scenario output also contains "Failed: 0" substrings from the
  # run-executors report — must anchor to line start with whitespace and
  # require a scenario-name-shaped token to avoid false hits.
  # `|| true`: grep exits 1 on no match; `set -e` would abort. Empty list is
  # meaningful (= test suite passed) so we tolerate it.
  summary_line=$(echo "$clean_output" | grep -E '^[[:space:]]+Failed:[[:space:]]+s[0-9]' | head -1 || true)
  failed_list=$(echo "$summary_line" | sed -E 's/^[[:space:]]+Failed:[[:space:]]+//' \
    | tr ' ' '\n' | grep -E '^s[0-9]+-' | sort -u || true)
  IFS=',' read -ra expected <<< "$expected_csv"

  ok=true
  if [ "$run_exit" -eq 0 ]; then
    echo "  ${COLOR_RED}✗ SURVIVED${COLOR_RESET}: test suite reported 12/12 despite mutation"
    ok=false
  else
    for scen in "${expected[@]}"; do
      if ! echo "$failed_list" | grep -qx "$scen"; then
        echo "  ${COLOR_RED}✗ NOT CAUGHT${COLOR_RESET}: expected $scen in Failed, got: $(echo "$failed_list" | tr '\n' ' ')"
        ok=false
        break
      fi
    done
    if $ok; then
      # Check for unexpected failures (false positives).
      expected_set=$(printf "%s\n" "${expected[@]}" | sort -u)
      unexpected=$(comm -23 <(echo "$failed_list") <(echo "$expected_set") || true)
      if [ -n "$unexpected" ]; then
        echo "  ${COLOR_YELLOW}⚠ noisy${COLOR_RESET}: unexpected failures: $(echo "$unexpected" | tr '\n' ' ')"
        # Not a failure per se — the mutation may plausibly affect more sensors.
        # Record but keep as caught.
      fi
      echo "  ${COLOR_GREEN}✓ CAUGHT${COLOR_RESET} by: $(echo "$failed_list" | tr '\n' ' ')"
    fi
  fi

  if $ok; then
    caught=$((caught + 1))
    report+=("$id CAUGHT")
  else
    missed=$((missed + 1))
    report+=("$id MISSED")
  fi
done

trap - EXIT
restore_all

total=${#MUTATIONS[@]}
echo ""
echo "─────────────────────────────────────"
echo " Summary: ${COLOR_GREEN}$caught caught${COLOR_RESET} / ${COLOR_RED}$missed missed${COLOR_RESET} / $skipped skipped / $noops no-op (total $total)"
for r in "${report[@]}"; do echo "   $r"; done
echo "─────────────────────────────────────"

mkdir -p "$TESTS_ROOT/output"
{
  echo "{"
  echo "  \"timestamp\": \"$(date -u +%FT%TZ)\","
  echo "  \"total\": $total,"
  echo "  \"caught\": $caught,"
  echo "  \"missed\": $missed,"
  echo "  \"skipped\": $skipped,"
  echo "  \"noops\": $noops"
  echo "}"
} > "$TESTS_ROOT/output/mutate-result.json"

[ "$missed" -eq 0 ] && [ "$noops" -eq 0 ]
