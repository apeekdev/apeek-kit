#!/usr/bin/env bash
# s25-pass9-gates.test.sh — FIX-038 Pass 9: multi-viewport, sum-of-fixed-children, png-has-alpha.
#
# Validates:
#   1. multi-viewport-coverage: happy (5+ viewports mentioned) + warn (only 3) + skip (no report)
#   2. sum-of-fixed-children: happy (no collision) + warn (collision found) + skip (no pairs)
#   3. png-has-alpha: RGBA passes + RGB palette logo warns + non-icon excluded
#   4. YAML + impl.js wiring
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TESTS_ROOT="${TESTS_ROOT:-$(cd "$SCRIPT_DIR/.." && pwd)}"
export TESTS_ROOT

source "$TESTS_ROOT/lib/assert.sh"

APEEKKIT_HOME="${APEEKKIT_HOME:-$TESTS_ROOT/..}"
IMPL="$APEEKKIT_HOME/.apeekkit/scripts/bash/check-phase-contract-impl.js"
YAML="$APEEKKIT_HOME/.apeekkit/contracts/phase-contracts.yaml"

assertFileExists "$IMPL" "validator impl present"
assertFileExists "$YAML" "YAML present"

TS=$(date +%s%N 2>/dev/null || date +%s)
SCRATCH="$TESTS_ROOT/output/scratch/pass9-gates-${TS}"
mkdir -p "$SCRATCH"
trap '[ -z "${TESTS_KEEP_SCRATCH:-}" ] && rm -rf "$SCRATCH"' EXIT

setup_scratch_mirror() {
  local root="$1"
  mkdir -p "$root/.apeekkit/scripts/bash" "$root/.apeekkit/contracts"
  cp "$IMPL" "$root/.apeekkit/scripts/bash/"
}

# ─── Phase 1: multi-viewport-coverage happy (5+ viewports) ──────────────
echo "Phase 1: multi-viewport-coverage — report mentions 5+ viewports → pass"
CASE1="$SCRATCH/case1"
setup_scratch_mirror "$CASE1"
mkdir -p "$CASE1/feature/verification"

cat > "$CASE1/feature/verification/report-visual.md" <<'EOF'
# Visual Report
Tested viewports: 375px, 768px, 1280px, 1440px, 1520px, 1700px, 1920px
## Hero
Screenshots: hero-375.png, hero-768.png, hero-1520.png
EOF

cat > "$CASE1/.apeekkit/contracts/phase-contracts.yaml" <<'EOF'
version: 1
phases:
  PHASE_TEST:
    agent: test
    post_conditions:
      - id: MultiViewportCoverage
        description: test
        check:
          type: multi-viewport-coverage
          target: "{FEATURE_DIR}/verification/report-visual.md"
          required_viewports: [375, 768, 1280, 1440, 1520, 1700, 1920]
          min_covered: 5
EOF

OUT=$(cd "$CASE1" && node .apeekkit/scripts/bash/check-phase-contract-impl.js --phase PHASE_TEST --feature-dir feature 2>&1 || true)
assertContains "$OUT" "MultiViewportCoverage [pass]" "7/7 viewports covered → pass"
assertContains "$OUT" "7/7" "count 7/7"
_pass "multi-viewport-coverage: full sweep passes"

# ─── Phase 2: multi-viewport-coverage warn (only 3 viewports) ───────────
echo "Phase 2: multi-viewport-coverage — only 3 viewports mentioned → fail"
CASE2="$SCRATCH/case2"
setup_scratch_mirror "$CASE2"
mkdir -p "$CASE2/feature/verification"

cat > "$CASE2/feature/verification/report-visual.md" <<'EOF'
# Visual Report
Viewports: desktop 1520px, tablet 768px, mobile 375px
EOF

cp "$CASE1/.apeekkit/contracts/phase-contracts.yaml" "$CASE2/.apeekkit/contracts/"
OUT=$(cd "$CASE2" && node .apeekkit/scripts/bash/check-phase-contract-impl.js --phase PHASE_TEST --feature-dir feature 2>&1 || true)
assertContains "$OUT" "MultiViewportCoverage [fail]" "only 3 covered < 5 → fail"
assertContains "$OUT" "3/7" "3/7 covered"
assertContains "$OUT" "missing" "diagnostic mentions missing viewports"
_pass "multi-viewport-coverage: fails when < min_covered"

# ─── Phase 3: sum-of-fixed-children happy (no collision) ────────────────
echo "Phase 3: sum-of-fixed-children — no left+right fixed pair → skip/pass"
CASE3="$SCRATCH/case3"
setup_scratch_mirror "$CASE3"
mkdir -p "$CASE3/src/components/sections"

cat > "$CASE3/src/components/sections/clean.tsx" <<'EOF'
export default function Clean() {
  return (
    <section className="flex flex-col">
      <h2 className="max-w-[800px]">Title</h2>
      <div className="flex gap-4">Content</div>
    </section>
  );
}
EOF

cat > "$CASE3/.apeekkit/contracts/phase-contracts.yaml" <<'EOF'
version: 1
phases:
  PHASE_TEST:
    agent: test
    post_conditions:
      - id: SumOfFixedChildrenFitsParent
        description: test
        check:
          type: sum-of-fixed-children
          target_glob: "src/components/sections/*.tsx"
          container_width: 1360
          safety_margin: 32
EOF

OUT=$(cd "$CASE3" && node .apeekkit/scripts/bash/check-phase-contract-impl.js --phase PHASE_TEST --feature-dir . 2>&1 || true)
assertContains "$OUT" "SumOfFixedChildrenFitsParent [pass]" "no absolute pairs → pass"
assertContains "$OUT" "no left+right collision" "diagnostic confirms no risk"
_pass "sum-of-fixed-children: passes when no left/right fixed-width pair"

# ─── Phase 4: sum-of-fixed-children — collision detected ────────────────
echo "Phase 4: sum-of-fixed-children — left 543+64 + right 721+48 = 1376 > 1360 → fail"
CASE4="$SCRATCH/case4"
setup_scratch_mirror "$CASE4"
mkdir -p "$CASE4/src/components/sections"

cat > "$CASE4/src/components/sections/cta.tsx" <<'EOF'
export default function CTA() {
  return (
    <section className="rounded-[32px] relative">
      <h2 className="absolute left-[64px] top-[48px] w-[543px] text-[60px]">Headline</h2>
      <div className="absolute right-[48px] top-[58px] w-[721px] flex flex-col">
        Form
      </div>
    </section>
  );
}
EOF

cp "$CASE3/.apeekkit/contracts/phase-contracts.yaml" "$CASE4/.apeekkit/contracts/"
OUT=$(cd "$CASE4" && node .apeekkit/scripts/bash/check-phase-contract-impl.js --phase PHASE_TEST --feature-dir . 2>&1 || true)
assertContains "$OUT" "SumOfFixedChildrenFitsParent [fail]" "collision detected"
assertContains "$OUT" "cta.tsx" "diagnostic names file"
assertContains "$OUT" "607" "diagnostic shows max left extent 543+64"
assertContains "$OUT" "769" "diagnostic shows max right extent 721+48"
_pass "sum-of-fixed-children: catches CTA-style responsive collision"

# ─── Phase 5: sum-of-fixed-children — only left present (no collision) ──
echo "Phase 5: sum-of-fixed-children — only left-anchored elements → skip"
CASE5="$SCRATCH/case5"
setup_scratch_mirror "$CASE5"
mkdir -p "$CASE5/src/components/sections"

cat > "$CASE5/src/components/sections/hero.tsx" <<'EOF'
export default function Hero() {
  return (
    <section>
      <h1 className="absolute left-[80px] w-[600px]">Hero</h1>
      <p className="absolute left-[80px] top-[200px] w-[400px]">Subtitle</p>
    </section>
  );
}
EOF

cp "$CASE3/.apeekkit/contracts/phase-contracts.yaml" "$CASE5/.apeekkit/contracts/"
OUT=$(cd "$CASE5" && node .apeekkit/scripts/bash/check-phase-contract-impl.js --phase PHASE_TEST --feature-dir . 2>&1 || true)
assertContains "$OUT" "SumOfFixedChildrenFitsParent [pass]" "left-only → no collision"
_pass "sum-of-fixed-children: skips when no right-anchored element"

# ─── Phase 6: png-has-alpha — RGBA PNG logo passes ───────────────────────
echo "Phase 6: png-has-alpha — RGBA PNG icon → pass"
CASE6="$SCRATCH/case6"
setup_scratch_mirror "$CASE6"
mkdir -p "$CASE6/public/images/clients"

cat > "$CASE6/.apeekkit/contracts/phase-contracts.yaml" <<'EOF'
version: 1
phases:
  PHASE_TEST:
    agent: test
    post_conditions:
      - id: PngIconsHaveTransparency
        description: test
        check:
          type: png-has-alpha
          target_glob: "public/images/**/*.png"
          name_patterns: ["icon-", "logo-"]
EOF

# Create 1x1 RGBA PNG via Node from inside CASE6
(cd "$CASE6" && node -e "
const fs = require('fs');
const png = Buffer.from([
  0x89,0x50,0x4e,0x47,0x0d,0x0a,0x1a,0x0a,
  0x00,0x00,0x00,0x0d,0x49,0x48,0x44,0x52,
  0x00,0x00,0x00,0x01,0x00,0x00,0x00,0x01,
  0x08,0x06,0x00,0x00,0x00,0x1f,0x15,0xc4,0x89,
  0x00,0x00,0x00,0x00,0x49,0x45,0x4e,0x44,0xae,0x42,0x60,0x82
]);
fs.writeFileSync('public/images/clients/logo-rgba.png', png);
")

OUT=$(cd "$CASE6" && node .apeekkit/scripts/bash/check-phase-contract-impl.js --phase PHASE_TEST --feature-dir . 2>&1 || true)
assertContains "$OUT" "PngIconsHaveTransparency [pass]" "RGBA → pass"
_pass "png-has-alpha: RGBA logo passes"

# ─── Phase 7: png-has-alpha — palette (colorType 3) warns ───────────────
echo "Phase 7: png-has-alpha — palette PNG (colorType=3) → fail"
CASE7="$SCRATCH/case7"
setup_scratch_mirror "$CASE7"
mkdir -p "$CASE7/public/images/tech"

(cd "$CASE7" && node -e "
const fs = require('fs');
// colorType=3 (palette without alpha)
const png = Buffer.from([
  0x89,0x50,0x4e,0x47,0x0d,0x0a,0x1a,0x0a,
  0x00,0x00,0x00,0x0d,0x49,0x48,0x44,0x52,
  0x00,0x00,0x00,0x01,0x00,0x00,0x00,0x01,
  0x08,0x03,  // colorType=3 palette
  0x00,0x00,0x00,0x00,0x00,0x00,0x00,
  0x00,0x00,0x00,0x00,0x49,0x45,0x4e,0x44,0xae,0x42,0x60,0x82
]);
fs.writeFileSync('public/images/tech/logo-palette.png', png);
")

cp "$CASE6/.apeekkit/contracts/phase-contracts.yaml" "$CASE7/.apeekkit/contracts/"
OUT=$(cd "$CASE7" && node .apeekkit/scripts/bash/check-phase-contract-impl.js --phase PHASE_TEST --feature-dir . 2>&1 || true)
assertContains "$OUT" "PngIconsHaveTransparency [fail]" "palette PNG → fail"
assertContains "$OUT" "colorType=3" "diagnostic mentions colorType 3"
assertContains "$OUT" "palette" "diagnostic labels palette"
_pass "png-has-alpha: catches palette (no explicit alpha) PNG"

# ─── Phase 8: png-has-alpha — non-icon filenames excluded ───────────────
echo "Phase 8: png-has-alpha — PNG without icon-/logo- prefix → not checked"
CASE8="$SCRATCH/case8"
setup_scratch_mirror "$CASE8"
mkdir -p "$CASE8/public/images/backgrounds"

(cd "$CASE8" && node -e "
const fs = require('fs');
// colorType=2 RGB (no alpha) but filename is 'background-' not 'icon-' → should be skipped
const png = Buffer.from([
  0x89,0x50,0x4e,0x47,0x0d,0x0a,0x1a,0x0a,
  0x00,0x00,0x00,0x0d,0x49,0x48,0x44,0x52,
  0x00,0x00,0x00,0x01,0x00,0x00,0x00,0x01,
  0x08,0x02,  // colorType=2 RGB
  0x00,0x00,0x00,0x00,0x00,0x00,0x00,
  0x00,0x00,0x00,0x00,0x49,0x45,0x4e,0x44,0xae,0x42,0x60,0x82
]);
fs.writeFileSync('public/images/backgrounds/background-hero.png', png);
")

cp "$CASE6/.apeekkit/contracts/phase-contracts.yaml" "$CASE8/.apeekkit/contracts/"
OUT=$(cd "$CASE8" && node .apeekkit/scripts/bash/check-phase-contract-impl.js --phase PHASE_TEST --feature-dir . 2>&1 || true)
assertContains "$OUT" "PngIconsHaveTransparency [pass]" "non-icon files pass check"
_pass "png-has-alpha: excludes files without icon-/logo- prefix"

# ─── Phase 9: YAML + impl.js wiring ──────────────────────────────────────
echo "Phase 9: YAML + impl.js wiring for Pass 9 gates"
YAML_CONTENT=$(cat "$YAML")
IMPL_CONTENT=$(cat "$IMPL")

assertContains "$YAML_CONTENT" "id: MultiViewportCoverage" "MultiViewportCoverage in YAML"
assertContains "$YAML_CONTENT" "id: SumOfFixedChildrenFitsParent" "SumOfFixedChildrenFitsParent in YAML"
assertContains "$YAML_CONTENT" "id: PngIconsHaveTransparency" "PngIconsHaveTransparency in YAML"

assertContains "$IMPL_CONTENT" "'multi-viewport-coverage':" "multi-viewport-coverage handler"
assertContains "$IMPL_CONTENT" "'sum-of-fixed-children':" "sum-of-fixed-children handler"
assertContains "$IMPL_CONTENT" "'png-has-alpha':" "png-has-alpha handler"
_pass "all 3 Pass 9 check types wired in YAML + impl.js"

echo ""
echo "  ✅ S25 pass9-gates PASS"
