#!/usr/bin/env bash
# s24-pass8-gates.test.sh — FIX-037 Pass 8.1: 4 new check types + max_cycles bump.
#
# Validates:
#   1. max_cycles bumped 2→3 in orchestrate-headless.sh
#   2. visual-severity-guard: CRITICAL default, HIGH strict mode, ✅ resolution skips
#   3. line-height-explicit: happy + warn case + all headings checked (language-agnostic)
#   4. svg-valid-viewbox: happy + missing viewBox + invalid format + excludes
#   5. body-overflow-x-hidden: globals.css pass / layout.tsx pass / neither fail
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TESTS_ROOT="${TESTS_ROOT:-$(cd "$SCRIPT_DIR/.." && pwd)}"
export TESTS_ROOT

source "$TESTS_ROOT/lib/assert.sh"

APEEKKIT_HOME="${APEEKKIT_HOME:-$TESTS_ROOT/..}"
IMPL="$APEEKKIT_HOME/.apeekkit/scripts/bash/check-phase-contract-impl.js"
YAML="$APEEKKIT_HOME/.apeekkit/contracts/phase-contracts.yaml"
RUNNER="$APEEKKIT_HOME/.apeekkit/scripts/bash/orchestrate-headless.sh"

assertFileExists "$IMPL" "validator impl present"
assertFileExists "$YAML" "YAML present"
assertFileExists "$RUNNER" "runner present"

TS=$(date +%s%N 2>/dev/null || date +%s)
SCRATCH="$TESTS_ROOT/output/scratch/pass8-gates-${TS}"
mkdir -p "$SCRATCH"
trap '[ -z "${TESTS_KEEP_SCRATCH:-}" ] && rm -rf "$SCRATCH"' EXIT

setup_scratch_mirror() {
  local root="$1"
  mkdir -p "$root/.apeekkit/scripts/bash" "$root/.apeekkit/contracts"
  cp "$IMPL" "$root/.apeekkit/scripts/bash/"
}

# ─── Phase 1: max_cycles bumped 2→3 via MAX_FIX_VISUAL_CYCLES env ────────
echo "Phase 1: fix-visual max_cycles default = 3 (via MAX_FIX_VISUAL_CYCLES env)"
VISUAL_BLOCK=$(awk '/^run_fix_visual_cycle\(\) \{/{p=1} p{print} /^\}/ && p{exit}' "$RUNNER")
if ! echo "$VISUAL_BLOCK" | grep -qE 'MAX_FIX_VISUAL_CYCLES:-3'; then
  echo "${COLOR_RED}FAIL:${COLOR_RESET} run_fix_visual_cycle doesn't use MAX_FIX_VISUAL_CYCLES:-3 default" >&2
  echo "$VISUAL_BLOCK" | grep max_cycles >&2
  exit 1
fi
_pass "fix-visual max_cycles default=3 via MAX_FIX_VISUAL_CYCLES env"

# ─── Phase 2: visual-severity-guard — CRITICAL default ───────────────────
echo "Phase 2: visual-severity-guard — CRITICAL default (no HIGH)"
CASE2="$SCRATCH/case2"
setup_scratch_mirror "$CASE2"
mkdir -p "$CASE2/feature/verification"

# Report: 1 CRITICAL resolved + 1 HIGH unresolved (HIGH shouldn't block default)
cat > "$CASE2/feature/verification/report-visual.md" <<'EOF'
# Visual Report
| Severity | Description | Status |
|----------|-------------|--------|
| CRITICAL | dark bg missing | ✅ RESOLVED |
| HIGH     | font syntax issue | pending |
| MEDIUM   | spacing drift | pending |
EOF

cat > "$CASE2/.apeekkit/contracts/phase-contracts.yaml" <<'EOF'
version: 1
phases:
  PHASE_TEST:
    agent: test
    post_conditions:
      - id: NoCriticalRemainingVisual
        description: test
        check:
          type: visual-severity-guard
          target: "{FEATURE_DIR}/verification/report-visual.md"
          severity_levels: ['CRITICAL']
EOF

OUT=$(cd "$CASE2" && node .apeekkit/scripts/bash/check-phase-contract-impl.js --phase PHASE_TEST --feature-dir feature 2>&1 || true)
assertContains "$OUT" "NoCriticalRemainingVisual [pass]" "CRITICAL resolved + HIGH pending → pass (default CRITICAL-only)"
_pass "visual-severity-guard: default CRITICAL doesn't block HIGH findings"

# ─── Phase 3: visual-severity-guard — unresolved CRITICAL fails ──────────
echo "Phase 3: visual-severity-guard — unresolved CRITICAL → fail"
CASE3="$SCRATCH/case3"
setup_scratch_mirror "$CASE3"
mkdir -p "$CASE3/feature/verification"

cat > "$CASE3/feature/verification/report-visual.md" <<'EOF'
# Visual Report
| Severity | Description | Status |
|----------|-------------|--------|
| CRITICAL | bg missing | pending |
EOF
cp "$CASE2/.apeekkit/contracts/phase-contracts.yaml" "$CASE3/.apeekkit/contracts/"

OUT=$(cd "$CASE3" && node .apeekkit/scripts/bash/check-phase-contract-impl.js --phase PHASE_TEST --feature-dir feature 2>&1 || true)
assertContains "$OUT" "NoCriticalRemainingVisual [fail]" "unresolved CRITICAL → fail"
assertContains "$OUT" "CRITICAL" "diagnostic mentions level"
_pass "visual-severity-guard: unresolved CRITICAL blocks"

# ─── Phase 4: visual-severity-guard — strict HIGH mode ───────────────────
echo "Phase 4: visual-severity-guard — severity_levels=['CRITICAL','HIGH'] catches HIGH"
CASE4="$SCRATCH/case4"
setup_scratch_mirror "$CASE4"
mkdir -p "$CASE4/feature/verification"

cat > "$CASE4/feature/verification/report-visual.md" <<'EOF'
# Visual Report
| Severity | Description | Status |
|----------|-------------|--------|
| CRITICAL | bg | ✅ RESOLVED |
| HIGH     | fonts | pending |
EOF

cat > "$CASE4/.apeekkit/contracts/phase-contracts.yaml" <<'EOF'
version: 1
phases:
  PHASE_TEST:
    agent: test
    post_conditions:
      - id: NoCriticalRemainingVisual
        description: test
        check:
          type: visual-severity-guard
          target: "{FEATURE_DIR}/verification/report-visual.md"
          severity_levels: ['CRITICAL', 'HIGH']
EOF

OUT=$(cd "$CASE4" && node .apeekkit/scripts/bash/check-phase-contract-impl.js --phase PHASE_TEST --feature-dir feature 2>&1 || true)
assertContains "$OUT" "NoCriticalRemainingVisual [fail]" "strict mode catches unresolved HIGH"
assertContains "$OUT" "HIGH" "HIGH in diagnostic"
_pass "visual-severity-guard: strict mode blocks on HIGH"

# ─── Phase 5: line-height-explicit — happy ───────────────────────────────
echo "Phase 5: line-height-explicit — all headings have leading-* → pass"
CASE5="$SCRATCH/case5"
setup_scratch_mirror "$CASE5"
mkdir -p "$CASE5/src/components/sections"

cat > "$CASE5/src/components/sections/good.tsx" <<'EOF'
export default function Good() {
  return (
    <section>
      <h1 className="text-[72px] leading-none">Headline</h1>
      <h2 className="text-[48px] leading-[1.2]">Subheading</h2>
      <h3 className="text-[24px] leading-tight">Description</h3>
    </section>
  );
}
EOF

cat > "$CASE5/.apeekkit/contracts/phase-contracts.yaml" <<'EOF'
version: 1
phases:
  PHASE_TEST:
    agent: test
    post_conditions:
      - id: LineHeightExplicit
        description: test
        check:
          type: line-height-explicit
          target_glob: "src/components/sections/*.tsx"
          min_ratio: 0.6
EOF

OUT=$(cd "$CASE5" && node .apeekkit/scripts/bash/check-phase-contract-impl.js --phase PHASE_TEST --feature-dir . 2>&1 || true)
assertContains "$OUT" "LineHeightExplicit [pass]" "all leading-* → pass"
assertContains "$OUT" "3/3" "3/3 headings counted"
_pass "line-height-explicit: happy (100% explicit)"

# ─── Phase 6: line-height-explicit — fail when <60% have leading ─────────────────
echo "Phase 6: line-height-explicit — only 1/3 with leading → fail"
CASE6="$SCRATCH/case6"
setup_scratch_mirror "$CASE6"
mkdir -p "$CASE6/src/components/sections"

cat > "$CASE6/src/components/sections/drift.tsx" <<'EOF'
export default function Drift() {
  return (
    <section>
      <h1 className="text-[72px] leading-none">Headline 1</h1>
      <h2 className="text-[48px]">Subheading</h2>
      <h3 className="text-[24px]">Description</h3>
    </section>
  );
}
EOF

cp "$CASE5/.apeekkit/contracts/phase-contracts.yaml" "$CASE6/.apeekkit/contracts/"
OUT=$(cd "$CASE6" && node .apeekkit/scripts/bash/check-phase-contract-impl.js --phase PHASE_TEST --feature-dir . 2>&1 || true)
assertContains "$OUT" "LineHeightExplicit [fail]" "1/3 = 33% < 60% → fail"
assertContains "$OUT" "1/3" "ratio"
_pass "line-height-explicit: fails below min_ratio"

# ─── Phase 7: line-height-explicit — headings without leading → fail ─────────────
echo "Phase 7: line-height-explicit — headings without leading → fail"
CASE7="$SCRATCH/case7"
setup_scratch_mirror "$CASE7"
mkdir -p "$CASE7/src/components/sections"

cat > "$CASE7/src/components/sections/english.tsx" <<'EOF'
export default function English() {
  return <section><h1>Welcome</h1><h2>About us</h2></section>;
}
EOF

cp "$CASE5/.apeekkit/contracts/phase-contracts.yaml" "$CASE7/.apeekkit/contracts/"
OUT=$(cd "$CASE7" && node .apeekkit/scripts/bash/check-phase-contract-impl.js --phase PHASE_TEST --feature-dir . 2>&1 || true)
assertContains "$OUT" "LineHeightExplicit [fail]" "headings without leading → fail"
assertContains "$OUT" "0/2" "0/2 headings have explicit leading"
_pass "line-height-explicit: all headings checked regardless of language"

# ─── Phase 8: svg-valid-viewbox — happy ──────────────────────────────────
echo "Phase 8: svg-valid-viewbox — all SVGs have valid viewBox"
CASE8="$SCRATCH/case8"
setup_scratch_mirror "$CASE8"
mkdir -p "$CASE8/public/images/icons"

cat > "$CASE8/public/images/icons/a.svg" <<'EOF'
<svg viewBox="0 0 24 24" width="24" height="24"><rect/></svg>
EOF
cat > "$CASE8/public/images/icons/b.svg" <<'EOF'
<svg viewBox="0 0 100 50" width="100" height="50"><path/></svg>
EOF

cat > "$CASE8/.apeekkit/contracts/phase-contracts.yaml" <<'EOF'
version: 1
phases:
  PHASE_TEST:
    agent: test
    post_conditions:
      - id: SvgValidViewBox
        description: test
        check:
          type: svg-valid-viewbox
          target_glob: "public/images/**/*.svg"
          min_ratio: 0.8
EOF

OUT=$(cd "$CASE8" && node .apeekkit/scripts/bash/check-phase-contract-impl.js --phase PHASE_TEST --feature-dir . 2>&1 || true)
assertContains "$OUT" "SvgValidViewBox [pass]" "all valid viewBox → pass"
assertContains "$OUT" "2/2" "2/2 counted"
_pass "svg-valid-viewbox: happy"

# ─── Phase 9: svg-valid-viewbox — missing + invalid ──────────────────────
echo "Phase 9: svg-valid-viewbox — 1 missing + 1 invalid → fail"
CASE9="$SCRATCH/case9"
setup_scratch_mirror "$CASE9"
mkdir -p "$CASE9/public/images/icons"

cat > "$CASE9/public/images/icons/good.svg" <<'EOF'
<svg viewBox="0 0 24 24" width="24" height="24"><rect/></svg>
EOF
cat > "$CASE9/public/images/icons/no-viewbox.svg" <<'EOF'
<svg width="24" height="24"><rect/></svg>
EOF
cat > "$CASE9/public/images/icons/bad-viewbox.svg" <<'EOF'
<svg viewBox="not-numeric" width="24" height="24"><rect/></svg>
EOF

cp "$CASE8/.apeekkit/contracts/phase-contracts.yaml" "$CASE9/.apeekkit/contracts/"
OUT=$(cd "$CASE9" && node .apeekkit/scripts/bash/check-phase-contract-impl.js --phase PHASE_TEST --feature-dir . 2>&1 || true)
assertContains "$OUT" "SvgValidViewBox [fail]" "1/3 valid → fail"
assertContains "$OUT" "missing viewBox" "diagnostic mentions missing"
assertContains "$OUT" "invalid viewBox" "diagnostic mentions invalid"
_pass "svg-valid-viewbox: catches both missing and invalid viewBox"

# ─── Phase 10: body-overflow-x-hidden — pass via globals.css ─────────────
echo "Phase 10: body-overflow-x-hidden — globals.css declares overflow-x:hidden"
CASE10="$SCRATCH/case10"
setup_scratch_mirror "$CASE10"
mkdir -p "$CASE10/src/app"

cat > "$CASE10/src/app/globals.css" <<'EOF'
body {
  overflow-x: hidden;
  background: #0f0f19;
}
EOF

cat > "$CASE10/.apeekkit/contracts/phase-contracts.yaml" <<'EOF'
version: 1
phases:
  PHASE_TEST:
    agent: test
    post_conditions:
      - id: BodyOverflowXHidden
        description: test
        check:
          type: body-overflow-x-hidden
EOF

OUT=$(cd "$CASE10" && node .apeekkit/scripts/bash/check-phase-contract-impl.js --phase PHASE_TEST --feature-dir . 2>&1 || true)
assertContains "$OUT" "BodyOverflowXHidden [pass]" "globals.css has overflow-x:hidden"
_pass "body-overflow-x-hidden: detects globals.css declaration"

# ─── Phase 11: body-overflow-x-hidden — pass via layout.tsx ──────────────
echo "Phase 11: body-overflow-x-hidden — layout.tsx has Tailwind utility"
CASE11="$SCRATCH/case11"
setup_scratch_mirror "$CASE11"
mkdir -p "$CASE11/src/app"

cat > "$CASE11/src/app/layout.tsx" <<'EOF'
export default function RootLayout({ children }: { children: React.ReactNode }) {
  return (
    <html lang="en">
      <body className="overflow-x-hidden bg-[#0f0f19]">{children}</body>
    </html>
  );
}
EOF

cp "$CASE10/.apeekkit/contracts/phase-contracts.yaml" "$CASE11/.apeekkit/contracts/"
OUT=$(cd "$CASE11" && node .apeekkit/scripts/bash/check-phase-contract-impl.js --phase PHASE_TEST --feature-dir . 2>&1 || true)
assertContains "$OUT" "BodyOverflowXHidden [pass]" "layout.tsx has overflow-x-hidden class"
_pass "body-overflow-x-hidden: detects Tailwind utility in layout"

# ─── Phase 12: body-overflow-x-hidden — fail (neither) ───────────────────
echo "Phase 12: body-overflow-x-hidden — no declaration anywhere → fail"
CASE12="$SCRATCH/case12"
setup_scratch_mirror "$CASE12"
mkdir -p "$CASE12/src/app"

cat > "$CASE12/src/app/globals.css" <<'EOF'
body { background: white; }
EOF
cat > "$CASE12/src/app/layout.tsx" <<'EOF'
export default function Layout() { return <body>x</body>; }
EOF

cp "$CASE10/.apeekkit/contracts/phase-contracts.yaml" "$CASE12/.apeekkit/contracts/"
OUT=$(cd "$CASE12" && node .apeekkit/scripts/bash/check-phase-contract-impl.js --phase PHASE_TEST --feature-dir . 2>&1 || true)
assertContains "$OUT" "BodyOverflowXHidden [fail]" "no overflow-x:hidden → fail"
_pass "body-overflow-x-hidden: fails when neither CSS nor utility present"

# ─── Phase 13: YAML + impl.js wiring ─────────────────────────────────────
echo "Phase 13: YAML + impl.js wiring for Pass 8 gates"
YAML_CONTENT=$(cat "$YAML")
IMPL_CONTENT=$(cat "$IMPL")

assertContains "$YAML_CONTENT" "id: SvgValidViewBox" "SvgValidViewBox in YAML"
assertContains "$YAML_CONTENT" "id: LineHeightExplicit" "LineHeightExplicit in YAML"
assertContains "$YAML_CONTENT" "id: BodyOverflowXHidden" "BodyOverflowXHidden in YAML"
assertContains "$YAML_CONTENT" "type: visual-severity-guard" "visual-severity-guard type used"

assertContains "$IMPL_CONTENT" "'svg-valid-viewbox':" "svg-valid-viewbox handler"
assertContains "$IMPL_CONTENT" "'line-height-explicit':" "line-height-explicit handler"
assertContains "$IMPL_CONTENT" "'body-overflow-x-hidden':" "body-overflow-x-hidden handler"
assertContains "$IMPL_CONTENT" "'visual-severity-guard':" "visual-severity-guard handler"
_pass "all 4 Pass 8 check types wired in YAML + impl.js"

echo ""
echo "  ✅ S09 pass8-gates PASS"
