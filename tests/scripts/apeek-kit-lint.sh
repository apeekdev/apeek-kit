#!/usr/bin/env bash
# apeek-kit-lint.sh — static lint over .apeekkit/scripts/bash/*.sh.
#
# Started after S03 implementation surfaced a `local` outside functions in
# contract-check.sh that had never been caught. The same class of bug almost
# certainly exists in other scripts; this lint sweeps for it + a couple of
# other classic bash smells the apeek-kit codebase has been historically
# vulnerable to.
#
# Output: JSON `{checks:[...], issues:[{file, line, check, severity, snippet}], summary:{total}}`
# Exit:  0 (always — interpretation belongs to S08 scenario which compares
#        against the committed baseline).
set -euo pipefail

APEEKKIT_HOME="${APEEKKIT_HOME:-$TESTS_ROOT/..}"
BASH_DIR="$APEEKKIT_HOME/.apeekkit/scripts/bash"

[ -d "$BASH_DIR" ] || { echo "{\"error\":\"$BASH_DIR not found\"}"; exit 0; }

# Collect issues into a tmp file, one per line: <check>|<file>|<line>|<severity>|<snippet>
TMP=$(mktemp)
trap 'rm -f "$TMP"' EXIT

# ─── Check 1: `local` outside function (the contract-check.sh class) ─────
# Heuristic: track function bodies using `name() {` opener + `^}` closer at
# col 0. `local` declarations outside any open function body get flagged.
# May produce false positives if a script uses non-standard function style;
# such cases live in the baseline as false_positive entries.
awk '
  /^[a-zA-Z_][a-zA-Z0-9_]*[[:space:]]*\(\)[[:space:]]*\{/        { in_fn=1; next }
  /^function[[:space:]]+[a-zA-Z_][a-zA-Z0-9_]*[[:space:]]*(\(\)[[:space:]]*)?\{/ { in_fn=1; next }
  in_fn && /^\}/                                                  { in_fn=0; next }
  /^[[:space:]]+local[[:space:]]+/ && !in_fn {
    snippet=$0
    sub(/^[[:space:]]+/, "", snippet)
    # Order matters: escape `\` first (else later escapes get re-escaped),
    # then `"` (JSON string break), then strip trailing `\` from line
    # continuations + replace pipes (our line delimiter).
    gsub(/\\/, "\\\\", snippet)
    gsub(/"/, "\\\"", snippet)
    sub(/\\\\$/, "", snippet)
    gsub(/\|/, "PIPE", snippet)
    print "local_outside_function|" FILENAME "|" FNR "|HIGH|" snippet
  }
  FNR==1 { in_fn=0 }
' "$BASH_DIR"/*.sh >> "$TMP"

# ─── Check 2: missing shebang ─────────────────────────────────────────────
for f in "$BASH_DIR"/*.sh; do
  first=$(head -1 "$f")
  if [[ ! "$first" =~ ^#! ]]; then
    echo "missing_shebang|$f|1|MEDIUM|<line 1: $first>" >> "$TMP"
  fi
done

# ─── Check 3: missing `set -e` family ────────────────────────────────────
# Permissive: any of `set -e`, `set -eu`, `set -euo pipefail`, etc. counts.
for f in "$BASH_DIR"/*.sh; do
  if ! grep -qE '^[[:space:]]*set[[:space:]]+-[a-z]*e' "$f"; then
    echo "missing_set_e|$f|0|MEDIUM|<no set -e family found>" >> "$TMP"
  fi
done

# ─── Emit JSON ────────────────────────────────────────────────────────────
TOTAL=$(wc -l < "$TMP" | tr -d ' ')
{
  echo "{"
  echo "  \"checks\": [\"local_outside_function\", \"missing_shebang\", \"missing_set_e\"],"
  echo "  \"summary\": {\"total\": $TOTAL},"
  echo "  \"issues\": ["
  first=true
  while IFS='|' read -r check file line severity snippet; do
    [ -z "$check" ] && continue
    if [ "$first" = true ]; then first=false; else echo ","; fi
    # Strip the APEEKKIT_HOME prefix so committed baselines stay portable.
    rel="${file#"$APEEKKIT_HOME/"}"
    printf '    {"check":"%s","file":"%s","line":%s,"severity":"%s","snippet":"%s"}' \
      "$check" "$rel" "$line" "$severity" "$snippet"
  done < "$TMP"
  echo ""
  echo "  ]"
  echo "}"
}
