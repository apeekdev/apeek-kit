#!/usr/bin/env bash
# baseline-tests.sh — empirical baseline: run tests against an older
# apeek-kit commit, record how many scenarios catch bugs there, then restore
# HEAD. Proves the test suite is actually sensitive to regressions in apeek-kit.
#
# DANGEROUS: this checks out a different ref inside $APEEKKIT_HOME. Guards:
#   - refuses to run if the tree is dirty
#   - stashes only on --stash explicitly
#   - always restores the original ref in a trap, even on error
#   - requires --yes to actually manipulate git (default is dry-run)
#
# Usage:
#   bash scripts/baseline-tests.sh --baseline-ref <git-ref> [--yes]
#
# Example:
#   bash scripts/baseline-tests.sh --baseline-ref df628de^ --yes
set -euo pipefail

TESTS_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APEEKKIT_HOME="${APEEKKIT_HOME:-$TESTS_ROOT/..}"

BASELINE_REF=""
CONFIRM=false

while [ $# -gt 0 ]; do
  case "$1" in
    --baseline-ref) BASELINE_REF="$2"; shift 2 ;;
    --yes) CONFIRM=true; shift ;;
    -h|--help)
      head -20 "$0" | grep -E "^#( |$)" | sed 's/^# *//'
      exit 0
      ;;
    *) echo "Unknown arg: $1" >&2; exit 2 ;;
  esac
done

if [ -z "$BASELINE_REF" ]; then
  echo "Error: --baseline-ref <git-ref> required" >&2
  echo "Hint: use a commit before PR 1-3, e.g. df628de^ or the tag pre-execution-first" >&2
  exit 2
fi

if [ ! -d "$APEEKKIT_HOME/.git" ]; then
  echo "Error: $APEEKKIT_HOME is not a git repo" >&2
  exit 2
fi

cd "$APEEKKIT_HOME"

# Dirty-tree guard: only block on *modified* or *staged* files. Untracked
# files are left alone by `git checkout <ref>` unless the ref introduces a
# same-path tracked file, so they're not a safety issue.
if ! git diff --quiet || ! git diff --cached --quiet; then
  echo "Error: $APEEKKIT_HOME has uncommitted changes. Commit/stash first." >&2
  git status --short >&2
  exit 2
fi

ORIGINAL_REF=$(git rev-parse --abbrev-ref HEAD)
if [ "$ORIGINAL_REF" = "HEAD" ]; then
  ORIGINAL_REF=$(git rev-parse HEAD)
fi

echo "─────────────────────────────────────"
echo " Baseline plan:"
echo "   apeek-kit:   $APEEKKIT_HOME"
echo "   current:    $ORIGINAL_REF"
echo "   baseline:   $BASELINE_REF"
echo "   mode:       $([ "$CONFIRM" = true ] && echo CHECKOUT || echo DRY-RUN)"
echo "─────────────────────────────────────"

if [ "$CONFIRM" != true ]; then
  echo ""
  echo "(dry-run — rerun with --yes to actually checkout and run tests)"
  exit 0
fi

restore() {
  echo ""
  echo "Restoring $ORIGINAL_REF..."
  git checkout --quiet "$ORIGINAL_REF" || echo "WARN: could not restore $ORIGINAL_REF" >&2
}
trap restore EXIT

echo ""
echo "▶ checkout $BASELINE_REF"
git checkout --quiet "$BASELINE_REF"

echo ""
echo "▶ running test suite against baseline"
set +e
APEEKKIT_HOME="$APEEKKIT_HOME" bash "$TESTS_ROOT/run-all.sh"
BASELINE_EXIT=$?
set -e

mkdir -p "$TESTS_ROOT/output"
echo "{\"baseline_ref\": \"$BASELINE_REF\", \"original_ref\": \"$ORIGINAL_REF\", \"exit_code\": $BASELINE_EXIT, \"timestamp\": \"$(date -u +%FT%TZ)\"}" \
  > "$TESTS_ROOT/output/baseline-result.json"

echo ""
echo "─────────────────────────────────────"
echo " Baseline run exit: $BASELINE_EXIT (expect non-zero — the older apeek-kit"
echo " lacks the scripts test suite exercises, so scenarios should fail)"
echo " Recorded: output/baseline-result.json"
echo "─────────────────────────────────────"
