#!/usr/bin/env bash
# update-prompt-baseline.sh — regenerate fixtures/prompt-baseline.json.
#
# Run this ONCE after a deliberate prompt expansion (e.g. a PR that adds a
# new step to apeekkit.verify-structural.md). Commit the regenerated file
# alongside the prompt change. S02 compares *future* line counts against
# this snapshot, so keeping the baseline in sync with intent is important.
#
# Any drift larger than the committed threshold_multiplier will fail S02 —
# that is the point. If the drift is intentional, rerun this script.
set -euo pipefail

TESTS_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APEEKKIT_HOME="${APEEKKIT_HOME:-$TESTS_ROOT/..}"
OUT="$TESTS_ROOT/fixtures/prompt-baseline.json"
THRESHOLD="${THRESHOLD:-1.20}"

cd "$APEEKKIT_HOME"
APEEKKIT_REF=$(git rev-parse --short HEAD 2>/dev/null || echo "unknown")
TIMESTAMP=$(date -u +%FT%TZ)

# Snapshot line count per apeekkit.*.md — keyed by basename only so absolute
# paths don't end up in the committed snapshot.
{
  echo "{"
  echo "  \"generated_at\": \"$TIMESTAMP\","
  echo "  \"apeekkit_ref\": \"$APEEKKIT_REF\","
  echo "  \"threshold_multiplier\": $THRESHOLD,"
  echo "  \"note\": \"Fail S02 if any file exceeds line_count * threshold_multiplier, or if total grows past total * threshold_multiplier.\","
  echo "  \"files\": {"

  first=true
  total=0
  for f in "$APEEKKIT_HOME"/.claude/commands/apeekkit.*.md; do
    [ -f "$f" ] || continue
    name=$(basename "$f")
    lines=$(wc -l < "$f" | tr -d ' ')
    total=$((total + lines))
    if [ "$first" = true ]; then
      first=false
    else
      echo ","
    fi
    printf "    \"%s\": %s" "$name" "$lines"
  done
  echo ""
  echo "  },"
  echo "  \"total_lines\": $total"
  echo "}"
} > "$OUT"

echo "Baseline written: $OUT"
echo "  ref:       $APEEKKIT_REF"
echo "  total:     $total lines across $(jq '.files | length' "$OUT") files"
echo "  threshold: ${THRESHOLD}x"
