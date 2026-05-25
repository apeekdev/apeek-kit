#!/usr/bin/env bash
# s23-pass7-gates.test.sh — FIX-036 Pass 7: svg-absolute-dimensions + non-empty-text-nodes.
#
# Validates:
#   1. svg-absolute-dimensions: happy (width="208"), fail (width="100%"), exclude_patterns (decorative ok)
#   2. non-empty-text-nodes: happy, empty <h2> fail, empty title: "" fail, TEXT_TODO rescue passes
#   3. YAML post_conditions + impl.js handlers wired
#   4. NoUnresolvedMarkers no longer contains [TEXT_TODO] (removed in FIX-036)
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
SCRATCH="$TESTS_ROOT/output/scratch/pass7-gates-${TS}"
mkdir -p "$SCRATCH"
trap '[ -z "${TESTS_KEEP_SCRATCH:-}" ] && rm -rf "$SCRATCH"' EXIT

setup_scratch_mirror() {
  local root="$1"
  mkdir -p "$root/.apeekkit/scripts/bash" "$root/.apeekkit/contracts"
  cp "$IMPL" "$root/.apeekkit/scripts/bash/"
}

# ─── Phase 1: svg-absolute-dimensions happy ──────────────────────────────
echo "Phase 1: svg-absolute-dimensions — all SVGs have width=N height=N → pass"
CASE1="$SCRATCH/case1"
setup_scratch_mirror "$CASE1"
mkdir -p "$CASE1/public/images/clients"

cat > "$CASE1/public/images/clients/logo-a.svg" <<'EOF'
<svg width="208" height="40" xmlns="http://www.w3.org/2000/svg"><rect fill="#fff"/></svg>
EOF
cat > "$CASE1/public/images/clients/logo-b.svg" <<'EOF'
<svg width="200" height="32" xmlns="http://www.w3.org/2000/svg"><circle/></svg>
EOF

cat > "$CASE1/.apeekkit/contracts/phase-contracts.yaml" <<'EOF'
version: 1
phases:
  PHASE_TEST:
    agent: test
    post_conditions:
      - id: SvgHasAbsoluteDimensions
        description: test
        check:
          type: svg-absolute-dimensions
          target_glob: "public/images/**/*.svg"
          min_ratio: 0.8
          exclude_patterns: ["decorative-"]
EOF

OUT=$(cd "$CASE1" && node .apeekkit/scripts/bash/check-phase-contract-impl.js --phase PHASE_TEST --feature-dir . 2>&1 || true)
assertContains "$OUT" "SvgHasAbsoluteDimensions [pass]" "all SVGs absolute → pass"
assertContains "$OUT" "2/2" "ratio 2/2"
_pass "svg-absolute-dimensions: happy path (all absolute)"

# ─── Phase 2: svg-absolute-dimensions fail ───────────────────────────────
echo "Phase 2: svg-absolute-dimensions — 2/3 percentage → fail"
CASE2="$SCRATCH/case2"
setup_scratch_mirror "$CASE2"
mkdir -p "$CASE2/public/images/clients"

cat > "$CASE2/public/images/clients/logo-good.svg" <<'EOF'
<svg width="208" height="40" xmlns="http://www.w3.org/2000/svg"><rect/></svg>
EOF
cat > "$CASE2/public/images/clients/logo-bad1.svg" <<'EOF'
<svg width="100%" height="100%" xmlns="http://www.w3.org/2000/svg"><rect/></svg>
EOF
cat > "$CASE2/public/images/clients/logo-bad2.svg" <<'EOF'
<svg width="100%" height="100%" xmlns="http://www.w3.org/2000/svg"><circle/></svg>
EOF

cp "$CASE1/.apeekkit/contracts/phase-contracts.yaml" "$CASE2/.apeekkit/contracts/"
OUT=$(cd "$CASE2" && node .apeekkit/scripts/bash/check-phase-contract-impl.js --phase PHASE_TEST --feature-dir . 2>&1 || true)
assertContains "$OUT" "SvgHasAbsoluteDimensions [fail]" "2/3 percentage → fail"
assertContains "$OUT" "1/3" "ratio 1/3 = 33%"
assertContains "$OUT" "100%" "violation mentions 100%"
_pass "svg-absolute-dimensions: fail when ratio < 0.8"

# ─── Phase 3: svg-absolute-dimensions — exclude_patterns ─────────────────
echo "Phase 3: svg-absolute-dimensions — decorative SVGs excluded"
CASE3="$SCRATCH/case3"
setup_scratch_mirror "$CASE3"
mkdir -p "$CASE3/public/images/hero"

cat > "$CASE3/public/images/hero/logo.svg" <<'EOF'
<svg width="144" height="42"><rect/></svg>
EOF
# This one has 100% dims but should be excluded by pattern
cat > "$CASE3/public/images/hero/decorative-shape.svg" <<'EOF'
<svg width="100%" height="100%"><path/></svg>
EOF

cp "$CASE1/.apeekkit/contracts/phase-contracts.yaml" "$CASE3/.apeekkit/contracts/"
OUT=$(cd "$CASE3" && node .apeekkit/scripts/bash/check-phase-contract-impl.js --phase PHASE_TEST --feature-dir . 2>&1 || true)
assertContains "$OUT" "SvgHasAbsoluteDimensions [pass]" "decorative excluded → only logo checked"
assertContains "$OUT" "1/1" "only 1 file checked (decorative skipped)"
_pass "svg-absolute-dimensions: exclude_patterns works (decorative SVG skipped)"

# ─── Phase 4: non-empty-text-nodes happy ─────────────────────────────────
echo "Phase 4: non-empty-text-nodes — all h2 tags have content → pass"
CASE4="$SCRATCH/case4"
setup_scratch_mirror "$CASE4"
mkdir -p "$CASE4/src/components/sections"

cat > "$CASE4/src/components/sections/hero.tsx" <<'EOF'
export default function Hero() {
  return <section><h2>Welcome</h2><p>Hello</p></section>;
}
EOF
cat > "$CASE4/src/components/sections/cta.tsx" <<'EOF'
const cards = [
  { title: "Card 1", description: "Desc 1" },
  { title: "Card 2", description: "Desc 2" },
];
export default function CTA() {
  return <h2>{cards[0].title}</h2>;
}
EOF

cat > "$CASE4/.apeekkit/contracts/phase-contracts.yaml" <<'EOF'
version: 1
phases:
  PHASE_TEST:
    agent: test
    post_conditions:
      - id: NonEmptyTextNodes
        description: test
        check:
          type: non-empty-text-nodes
          target_glob: "src/components/sections/*.tsx"
          todo_marker: 'TEXT_TODO'
EOF

OUT=$(cd "$CASE4" && node .apeekkit/scripts/bash/check-phase-contract-impl.js --phase PHASE_TEST --feature-dir . 2>&1 || true)
assertContains "$OUT" "NonEmptyTextNodes [pass]" "no empty text → pass"
_pass "non-empty-text-nodes: happy path (no empty nodes)"

# ─── Phase 5: non-empty-text-nodes fail (empty h2 + empty title) ─────────
echo "Phase 5: non-empty-text-nodes — empty h2 and title: '' → fail"
CASE5="$SCRATCH/case5"
setup_scratch_mirror "$CASE5"
mkdir -p "$CASE5/src/components/sections"

cat > "$CASE5/src/components/sections/bad.tsx" <<'EOF'
export default function Bad() {
  return <section><h2></h2><h3>   </h3></section>;
}
EOF
cat > "$CASE5/src/components/sections/bad2.tsx" <<'EOF'
const articles = [
  { title: "", description: "desc" },
  { title: "real", caption: '' },
];
export default function Bad2() { return null; }
EOF

cp "$CASE4/.apeekkit/contracts/phase-contracts.yaml" "$CASE5/.apeekkit/contracts/"
OUT=$(cd "$CASE5" && node .apeekkit/scripts/bash/check-phase-contract-impl.js --phase PHASE_TEST --feature-dir . 2>&1 || true)
assertContains "$OUT" "NonEmptyTextNodes [fail]" "empty text nodes → fail"
assertContains "$OUT" 'title: ""' "diagnostic mentions empty title"
_pass "non-empty-text-nodes: catches empty <h2> AND title/caption string literals"

# ─── Phase 6: non-empty-text-nodes — TEXT_TODO rescue ────────────────────
echo "Phase 6: non-empty-text-nodes — TEXT_TODO comment rescues empty pattern"
CASE6="$SCRATCH/case6"
setup_scratch_mirror "$CASE6"
mkdir -p "$CASE6/src/components/sections"

cat > "$CASE6/src/components/sections/wip.tsx" <<'EOF'
const articles = [
  // [TEXT_TODO] real article title 1 from CMS
  { title: "", description: "placeholder" },
  { /* [TEXT_TODO] waiting for content team */ title: "", description: "" },
];
export default function WIP() {
  return (
    <section>
      {/* [TEXT_TODO] headline from content team */}
      <h2></h2>
    </section>
  );
}
EOF

cp "$CASE4/.apeekkit/contracts/phase-contracts.yaml" "$CASE6/.apeekkit/contracts/"
OUT=$(cd "$CASE6" && node .apeekkit/scripts/bash/check-phase-contract-impl.js --phase PHASE_TEST --feature-dir . 2>&1 || true)
assertContains "$OUT" "NonEmptyTextNodes [pass]" "TEXT_TODO rescue allows empty pattern"
_pass "non-empty-text-nodes: [TEXT_TODO] marker is valid rescue"

# ─── Phase 7: YAML wiring ────────────────────────────────────────────────
echo "Phase 7: YAML contains new post_conditions"
YAML_CONTENT=$(cat "$YAML")
assertContains "$YAML_CONTENT" "id: SvgHasAbsoluteDimensions" "SvgHasAbsoluteDimensions in YAML"
assertContains "$YAML_CONTENT" "type: svg-absolute-dimensions" "check type used"
assertContains "$YAML_CONTENT" "id: NonEmptyTextNodes" "NonEmptyTextNodes in YAML"
assertContains "$YAML_CONTENT" "type: non-empty-text-nodes" "check type used"
_pass "both Pass 7 post_conditions wired in YAML"

# ─── Phase 8: impl.js handlers registered ────────────────────────────────
echo "Phase 8: impl.js has handlers for new check types"
IMPL_CONTENT=$(cat "$IMPL")
assertContains "$IMPL_CONTENT" "'svg-absolute-dimensions':" "svg-absolute-dimensions handler"
assertContains "$IMPL_CONTENT" "'non-empty-text-nodes':" "non-empty-text-nodes handler"
_pass "both Pass 7 check types implemented in validator"

# ─── Phase 9: NoUnresolvedMarkers removes [TEXT_TODO] ────────────────────
echo "Phase 9: FIX-036 — NoUnresolvedMarkers no longer blocks [TEXT_TODO]"
# Build test fixture: src with [TEXT_TODO] in comment — should PASS NoUnresolvedMarkers now
CASE9="$SCRATCH/case9"
setup_scratch_mirror "$CASE9"
mkdir -p "$CASE9/src/components/sections"

cat > "$CASE9/src/components/sections/withTextTodo.tsx" <<'EOF'
export default function Foo() {
  // [TEXT_TODO] wait for content team
  return <section><h1>Title</h1></section>;
}
EOF
cat > "$CASE9/src/components/sections/withAssetTodo.tsx" <<'EOF'
export default function Bar() {
  // [ASSET_TODO] need logo file
  return <section><h1>Title</h1></section>;
}
EOF

cat > "$CASE9/.apeekkit/contracts/phase-contracts.yaml" <<'EOF'
version: 1
phases:
  PHASE_TEST:
    agent: test
    post_conditions:
      - id: NoUnresolvedMarkers
        description: test
        check:
          type: grep-absent
          target_glob: "src/**/*.tsx"
          patterns:
            - '\[ASSET_TODO\]'
            - '\[STYLE_TODO\]'
            - '\[DIM_TODO\]'
EOF

OUT=$(cd "$CASE9" && node .apeekkit/scripts/bash/check-phase-contract-impl.js --phase PHASE_TEST --feature-dir . 2>&1 || true)
assertContains "$OUT" "NoUnresolvedMarkers [fail]" "still catches [ASSET_TODO]"
# But [TEXT_TODO] comment should not alone trigger failure — verify error mentions ASSET not TEXT
if echo "$OUT" | grep -q "TEXT_TODO"; then
  echo "${COLOR_RED}FAIL:${COLOR_RESET} NoUnresolvedMarkers output still mentions TEXT_TODO — should be removed" >&2
  exit 1
fi
assertContains "$OUT" "ASSET_TODO" "error identifies asset-todo violation"

# Also verify YAML NoUnresolvedMarkers patterns list doesn't contain \[TEXT_TODO\]
# (check patterns: block only, not description which may mention TEXT_TODO for historical context)
NO_UNRESOLVED_PATTERNS=$(awk '/id: NoUnresolvedMarkers/{f=1} f && /patterns:/{p=1; next} p && /^      - id:/{exit} p' "$YAML")
if echo "$NO_UNRESOLVED_PATTERNS" | grep -q "TEXT_TODO"; then
  echo "${COLOR_RED}FAIL:${COLOR_RESET} YAML NoUnresolvedMarkers patterns: still lists TEXT_TODO" >&2
  echo "$NO_UNRESOLVED_PATTERNS" >&2
  exit 1
fi
_pass "NoUnresolvedMarkers TEXT_TODO removed, ASSET/STYLE/DIM preserved"

echo ""
echo "  ✅ S23 pass7-gates PASS"
