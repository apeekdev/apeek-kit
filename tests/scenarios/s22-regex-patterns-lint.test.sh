#!/usr/bin/env bash
# s22-regex-patterns-lint.test.sh — FIX-035 defense-in-depth.
#
# Static-lint scenario enforcing regex hygiene in check-phase-contract-impl.js.
#
# Rationale: FIX-034 revealed that `new RegExp('${heading}[\\s\\S]*?(?=\\n## |$)', 'm')`
# silently truncated section body to just the heading line (on-line `$` anchor).
# FIX-035 factored extraction into a single `extractSection()` helper so the regex
# has one home. This lint enforces:
#
#   1. No inline `new RegExp(... escapeRegex(cfg.section) ...)` outside the helper
#      — forces reuse of `extractSection(content, heading)`
#   2. No `new RegExp(...)` that combines `(?=$)` lookahead with `'m'` flag
#      — catches the FIX-034 class of bug (silent end-of-line truncation)
#   3. `extractSection` helper exists and is exported/used
#   4. All check-type handlers that scope to a section call `extractSection(...)`
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TESTS_ROOT="${TESTS_ROOT:-$(cd "$SCRIPT_DIR/.." && pwd)}"
export TESTS_ROOT

source "$TESTS_ROOT/lib/assert.sh"

APEEKKIT_HOME="${APEEKKIT_HOME:-$TESTS_ROOT/..}"
IMPL="$APEEKKIT_HOME/.apeekkit/scripts/bash/check-phase-contract-impl.js"
assertFileExists "$IMPL" "validator impl present"

# ─── Phase 1: extractSection helper exists ───────────────────────────────
echo "Phase 1: extractSection() helper defined"
IMPL_CONTENT=$(cat "$IMPL")
assertContains "$IMPL_CONTENT" "function extractSection(" "extractSection function declared"
assertContains "$IMPL_CONTENT" 'SINGLE SOURCE OF TRUTH' "helper marked as single source of truth in doc"
_pass "extractSection helper is present and documented"

# ─── Phase 2: No inline section regex outside helper ─────────────────────
echo "Phase 2: no inline 'new RegExp(escapeRegex(cfg.section)...)' pattern (must use helper)"
# Extract function body of extractSection to exclude it from grep
EXTRACT_BODY=$(awk '/^function extractSection/{p=1} p{print} /^\}/ && p{exit}' "$IMPL")
# Count inline `new RegExp(escapeRegex(cfg.section)` outside the helper
TOTAL_MATCHES=$(grep -cE "new RegExp\\(.*escapeRegex\\(.*section" "$IMPL" || true)
HELPER_MATCHES=$(echo "$EXTRACT_BODY" | grep -cE "new RegExp\\(.*escapeRegex" || true)
OUTSIDE=$((TOTAL_MATCHES - HELPER_MATCHES))
if [ "$OUTSIDE" -gt 0 ]; then
  echo "${COLOR_RED}FAIL:${COLOR_RESET} $OUTSIDE inline section-regex usages found outside extractSection() helper — use extractSection(content, heading) instead" >&2
  grep -nE "new RegExp\\(.*escapeRegex\\(.*section" "$IMPL" >&2
  exit 1
fi
_pass "no inline section regex outside helper ($TOTAL_MATCHES total match(es), $HELPER_MATCHES in helper, $OUTSIDE leaked)"

# ─── Phase 3: No (?=$) with 'm' flag combination ─────────────────────────
echo "Phase 3: no 'new RegExp' with both (?=\$) lookahead and 'm' flag (FIX-034 bug pattern)"
# Pattern: new RegExp(... (?=... $) ... , 'm')
# This combination makes `$` match end-of-LINE instead of end-of-input
BROKEN=$(grep -nE "new RegExp\\(.*\\(\\?=[^)]*\\\\?\\\$\\)[^)]*,\\s*['\"]m['\"]" "$IMPL" || true)
if [ -n "$BROKEN" ]; then
  echo "${COLOR_RED}FAIL:${COLOR_RESET} found 'new RegExp(...(?=\$)..., \"m\")' combination — this silently truncates section body at end-of-line" >&2
  echo "$BROKEN" >&2
  echo "      Use strict EOF anchor \$(?![\\r\\n]) without 'm' flag, or use extractSection() helper." >&2
  exit 1
fi
_pass "no (?=\$) + 'm' flag combination — FIX-034 bug pattern blocked"

# ─── Phase 4: check types that scope to section use extractSection ──────
echo "Phase 4: check types with 'section' config delegate to extractSection helper"
# grep-present (line ~220), asset-usage-ratio (line ~400), asset-paths-exist (line ~440)
# Each should call extractSection(...) if section-scoped
for handler in "'grep-present'" "'asset-usage-ratio'" "'asset-paths-exist'"; do
  # Extract handler body: from `'X':` line to next `'...':` or `};`
  BODY=$(awk -v h="$handler" '
    $0 ~ h":" {p=1; next}
    p && /^  [a-z\x27][^:]*:.*\(cfg, ctx\)/ {exit}
    p && /^};/ {exit}
    p {print}
  ' "$IMPL")
  if echo "$BODY" | grep -q "cfg.section\|cfg.source_section"; then
    if ! echo "$BODY" | grep -q "extractSection("; then
      echo "${COLOR_RED}FAIL:${COLOR_RESET} handler $handler references cfg.section but does NOT call extractSection()" >&2
      exit 1
    fi
  fi
done
_pass "all 3 section-aware handlers delegate to extractSection()"

# ─── Phase 5: runtime — helper handles trailing section (end-of-file case) ───
echo "Phase 5: extractSection correctly extracts body when section is last in file"
# Build a minimal fixture: markdown ending with a section whose body runs to EOF.
# Invoke validator via asset-paths-exist check — it uses extractSection under the
# hood. Pre-FIX-034 bug: body truncated → 0 paths → pass-skip. Post-fix: all 3
# paths present → check runs and reports them.
TS=$(date +%s%N 2>/dev/null || date +%s)
SCRATCH_S47="$TESTS_ROOT/output/scratch/s47-${TS}"
mkdir -p "$SCRATCH_S47/feature/figma-extract" "$SCRATCH_S47/public/images/hero" "$SCRATCH_S47/.apeekkit/contracts" "$SCRATCH_S47/.apeekkit/scripts/bash"
cp "$IMPL" "$SCRATCH_S47/.apeekkit/scripts/bash/"
touch "$SCRATCH_S47/public/images/hero/a.svg" "$SCRATCH_S47/public/images/hero/b.svg" "$SCRATCH_S47/public/images/hero/c.svg"

# Fixture: Asset Mapping is the LAST section, no trailing blank line after last path
printf '# Index\n\n## Sections\nhero\n\n## Asset Mapping\n| Section | Asset Path |\n|---|---|\n| Hero | public/images/hero/a.svg |\n| Hero | public/images/hero/b.svg |\n| Hero | public/images/hero/c.svg |' > "$SCRATCH_S47/feature/figma-extract/_index.md"

cat > "$SCRATCH_S47/.apeekkit/contracts/phase-contracts.yaml" <<'EOF'
version: 1
phases:
  PHASE_TEST:
    agent: test
    post_conditions:
      - id: AssetPathsExist
        description: test
        check:
          type: asset-paths-exist
          source: "{FEATURE_DIR}/figma-extract/_index.md"
          section: "## Asset Mapping"
          path_pattern: 'public/images/[\w/.-]+\.(svg|png)'
          unavailable_marker: "ASSET_UNAVAILABLE"
EOF

OUT=$(cd "$SCRATCH_S47" && node .apeekkit/scripts/bash/check-phase-contract-impl.js --phase PHASE_TEST --feature-dir feature 2>&1 || true)
[ -z "${TESTS_KEEP_SCRATCH:-}" ] && rm -rf "$SCRATCH_S47"

# Pre-FIX-034 bug: body = heading only → `all 0 asset path(s) exist` (vacuous pass)
# Post-fix: `all 3 asset path(s) exist`
if echo "$OUT" | grep -q "all 0 asset path"; then
  echo "${COLOR_RED}FAIL:${COLOR_RESET} extractSection truncated section body — 0 paths counted instead of 3" >&2
  echo "$OUT" >&2
  exit 1
fi
assertContains "$OUT" "all 3 asset path(s) exist" "extractSection reads body past last heading (no trailing newline)"
_pass "extractSection handles trailing section correctly (runtime verified via asset-paths-exist)"

echo ""
echo "  ✅ S22 regex-patterns-lint PASS"
