#!/usr/bin/env bash
# s12-constitution-blocks.test.sh — validate that constitution presets reference existing blocks.
#
# Catches typos / deleted blocks still referenced by presets. The modular
# constitution system uses block references; a broken link would silently
# degrade /apeekkit.constitution execution.

set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TESTS_ROOT="${TESTS_ROOT:-$(cd "$SCRIPT_DIR/.." && pwd)}"
source "$TESTS_ROOT/lib/assert.sh"

APEEKKIT_HOME="${APEEKKIT_HOME:-$(cd "$TESTS_ROOT/.." && pwd)}"
CONST_ROOT="$APEEKKIT_HOME/.apeekkit/configs/constitutions"
PRESETS_DIR="$CONST_ROOT/presets"
BLOCKS_DIR="$CONST_ROOT/blocks"

echo "▶ running s12-constitution-blocks.test.sh"

# ─── Precondition: constitutions/ exists ──────────────────────────────────
if [ ! -d "$CONST_ROOT" ]; then
  echo "${COLOR_YELLOW}  ↷ SKIP:${COLOR_RESET} .apeekkit/configs/constitutions/ not present (port not applied)"
  echo "  ⏭  S38 constitution-blocks SKIPPED"
  exit 0
fi

[ -d "$PRESETS_DIR" ] || _fail "presets/ directory missing: $PRESETS_DIR"
[ -d "$BLOCKS_DIR" ] || _fail "blocks/ directory missing: $BLOCKS_DIR"
_pass "presets/ and blocks/ directories present"

# ─── Phase 1: every preset block reference resolves ───────────────────────
echo "Phase 1: preset → block reference integrity"

broken=0
total=0

for preset in "$PRESETS_DIR"/*.md; do
  [ -f "$preset" ] || continue
  preset_name=$(basename "$preset")

  # Extract markdown links `../blocks/<path>.md`
  while IFS= read -r ref; do
    [ -z "$ref" ] && continue
    total=$((total + 1))
    # ref looks like "../blocks/stack/backend-node.md" → resolve relative to preset
    resolved="$PRESETS_DIR/$ref"
    if [ ! -f "$resolved" ]; then
      echo "${COLOR_RED}  FAIL:${COLOR_RESET} $preset_name → $ref (file missing)"
      broken=$((broken + 1))
    fi
  done < <(grep -oE '\.\./blocks/[a-zA-Z0-9/_-]+\.md' "$preset" | sort -u)
done

if [ "$broken" -gt 0 ]; then
  echo "${COLOR_RED}FAIL:${COLOR_RESET} $broken broken block references out of $total"
  exit 1
fi
_pass "all $total block references resolve"

# ─── Phase 2: no duplicate block entries within a preset ──────────────────
echo "Phase 2: no duplicate entries within each preset"

for preset in "$PRESETS_DIR"/*.md; do
  [ -f "$preset" ] || continue
  preset_name=$(basename "$preset")
  dups=$(grep -oE '\.\./blocks/[a-zA-Z0-9/_-]+\.md' "$preset" | sort | uniq -d)
  if [ -n "$dups" ]; then
    echo "${COLOR_RED}  FAIL:${COLOR_RESET} $preset_name has duplicate block references:"
    echo "$dups" | sed 's/^/    /'
    exit 1
  fi
done
_pass "no duplicate block entries in any preset"

# ─── Phase 3: every block is reachable from at least one preset (warn-only) ─
echo "Phase 3: orphan block detection (warn-only)"

all_blocks=$(find "$BLOCKS_DIR" -type f -name '*.md' | sed "s|$CONST_ROOT/||" | sort)
referenced_blocks=$(grep -rhoE 'blocks/[a-zA-Z0-9/_-]+\.md' "$PRESETS_DIR" | sort -u)

orphans=$(comm -23 <(echo "$all_blocks") <(echo "$referenced_blocks"))
if [ -n "$orphans" ]; then
  echo "${COLOR_YELLOW}  ⚠  WARN:${COLOR_RESET} $(echo "$orphans" | wc -l) blocks not referenced by any preset:"
  echo "$orphans" | sed 's/^/    /' | head -10
  echo "  (acceptable — blocks can be added via custom assembly; warn-only)"
else
  _pass "every block referenced by ≥1 preset"
fi

echo ""
echo "  ✅ S38 constitution-blocks PASS"
