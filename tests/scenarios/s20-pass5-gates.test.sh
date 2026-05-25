#!/usr/bin/env bash
# s20-pass5-gates.test.sh — FIX-032 Pass 5: positions-preserved + container-or-maxwidth check types.
#
# Validates:
#   1. positions-preserved: happy (preserved), fail (dropped), skip (below threshold)
#   2. container-or-maxwidth: all-pass, mixed (≥0.8), all-fail
#   3. YAML contains new post_conditions (AbsolutePositionsPreserved, ContainerComponentUsed)
#   4. impl.js has new handlers registered
#
# Pure bash + node (yaml) — no LLM invocations.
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

# Create scratch dir for this test
TS=$(date +%s%N 2>/dev/null || date +%s)
SCRATCH="$TESTS_ROOT/output/scratch/pass5-gates-${TS}"
mkdir -p "$SCRATCH"
trap '[ -z "${TESTS_KEEP_SCRATCH:-}" ] && rm -rf "$SCRATCH"' EXIT

# The validator hardcodes `.apeekkit/contracts/phase-contracts.yaml` relative to its
# script dir. To test custom YAML, we create a full apeek-kit mirror inside scratch.
setup_scratch_mirror() {
  local root="$1"
  mkdir -p "$root/.apeekkit/scripts/bash" "$root/.apeekkit/contracts"
  cp "$IMPL" "$root/.apeekkit/scripts/bash/"
  # impl.js resolves yaml via `path.resolve(scriptDir, '..', '..', '..')` + contracts path
  # So the scratch YAML is at $root/.apeekkit/contracts/phase-contracts.yaml
}

# ─── Phase 1: positions-preserved — happy path ───────────────────────────
echo "Phase 1: positions-preserved — target preserves source coords"
CASE1="$SCRATCH/case1"
setup_scratch_mirror "$CASE1"
mkdir -p "$CASE1/feature/figma-extract" "$CASE1/feature/ui"

# Source: 6 abs coord tuples
cat > "$CASE1/feature/figma-extract/TechStack.md" <<'EOF'
# TechStack extract
## Positions
- Frame GoLang (abs, left=0, top=52, w=94)
- Frame Node.js (abs, left=184, top=151, w=94)
- Frame Django (abs, left=38, top=201, w=94)
- Frame Python (abs, left=140, top=0, w=94)
- Frame Ruby (abs, left=50, top=100, w=94)
- Frame Java (abs, left=250, top=250, w=94)
EOF

# Target preserves them via Tailwind arbitrary classes (ratio ≥ 0.6)
cat > "$CASE1/feature/ui/TechStack.md" <<'EOF'
# TechStack spec
## Layout (desktop)
- GoLang: `absolute left-[0px] top-[52px] w-[94px]`
- Node.js: `absolute left-[184px] top-[151px] w-[94px]`
- Django: `absolute left-[38px] top-[201px] w-[94px]`
- Python: `absolute left-[140px] top-[0px] w-[94px]`
EOF

# Write minimal YAML with only the positions-preserved check
cat > "$CASE1/.apeekkit/contracts/phase-contracts.yaml" <<'EOF'
version: 1
phases:
  PHASE_TEST:
    agent: test
    post_conditions:
      - id: AbsolutePositionsPreserved
        description: test
        check:
          type: positions-preserved
          source_glob: "{FEATURE_DIR}/figma-extract/*.md"
          source_exclude: ["_index.md", "*_mobile.md"]
          target_template: "{FEATURE_DIR}/ui/{stem}.md"
          source_position_pattern: '\babs,\s*(?:x|left)=-?\d+'
          min_source_positions: 4
          target_position_patterns:
            - '\babs,\s*(?:x|left)=-?\d+'
            - '\bleft-\[-?\d+px\]'
            - '\|\s*x\s*\|\s*y\s*\|'
            - 'absolute\s+left-\['
          min_target_ratio: 0.6
EOF

OUT=$(cd "$CASE1" && node .apeekkit/scripts/bash/check-phase-contract-impl.js --phase PHASE_TEST --feature-dir feature 2>&1)
assertContains "$OUT" "AbsolutePositionsPreserved [pass]" "happy path: coords preserved"
_pass "positions-preserved: passes when target preserves ≥60% of source coords"

# ─── Phase 2: positions-preserved — fail path (coords dropped) ───────────
echo "Phase 2: positions-preserved — target drops all coords"
CASE2="$SCRATCH/case2"
setup_scratch_mirror "$CASE2"
mkdir -p "$CASE2/feature/figma-extract" "$CASE2/feature/ui"

cat > "$CASE2/feature/figma-extract/TechStack.md" <<'EOF'
# TechStack extract
## Positions
- Frame GoLang (abs, left=0, top=52, w=94)
- Frame Node.js (abs, left=184, top=151, w=94)
- Frame Django (abs, left=38, top=201, w=94)
- Frame Python (abs, left=140, top=0, w=94)
- Frame Ruby (abs, left=50, top=100, w=94)
EOF

# Target has no coords — just flex-wrap
cat > "$CASE2/feature/ui/TechStack.md" <<'EOF'
# TechStack spec
## Layout (desktop)
- Just a list of items in a flex-wrap grid
- No absolute positioning
EOF

cp "$CASE1/.apeekkit/contracts/phase-contracts.yaml" "$CASE2/.apeekkit/contracts/"
OUT=$(cd "$CASE2" && node .apeekkit/scripts/bash/check-phase-contract-impl.js --phase PHASE_TEST --feature-dir feature 2>&1 || true)
assertContains "$OUT" "AbsolutePositionsPreserved [fail]" "coords dropped → gate fail"
assertContains "$OUT" "TechStack.md: preserved 0/5" "diagnostic identifies drop ratio"
_pass "positions-preserved: fails when target drops all coords (diagnostic correct)"

# ─── Phase 3: positions-preserved — skip when source below threshold ─────
echo "Phase 3: positions-preserved — source has <4 coords → skip"
CASE3="$SCRATCH/case3"
setup_scratch_mirror "$CASE3"
mkdir -p "$CASE3/feature/figma-extract" "$CASE3/feature/ui"

# Source has only 2 coords (below min_source_positions=4)
cat > "$CASE3/feature/figma-extract/Hero.md" <<'EOF'
# Hero extract
## Positions
- Frame Logo (abs, left=40, top=40, w=120)
- Frame CTA (abs, left=400, top=300, w=200)
EOF
cat > "$CASE3/feature/ui/Hero.md" <<'EOF'
# Hero spec
## Layout (desktop)
No positioning required.
EOF

cp "$CASE1/.apeekkit/contracts/phase-contracts.yaml" "$CASE3/.apeekkit/contracts/"
OUT=$(cd "$CASE3" && node .apeekkit/scripts/bash/check-phase-contract-impl.js --phase PHASE_TEST --feature-dir feature 2>&1)
assertContains "$OUT" "AbsolutePositionsPreserved [pass]" "below-threshold source → pass (skip)"
_pass "positions-preserved: skipped when source has <min_source_positions coords"

# ─── Phase 4: container-or-maxwidth — all pass ───────────────────────────
echo "Phase 4: container-or-maxwidth — all sections use Container"
CASE4="$SCRATCH/case4"
setup_scratch_mirror "$CASE4"
mkdir -p "$CASE4/src/components/sections"

cat > "$CASE4/src/components/sections/hero.tsx" <<'EOF'
import { Container } from "@/components/shared/Container";
export default function Hero() { return <Container>hero</Container>; }
EOF
cat > "$CASE4/src/components/sections/cta.tsx" <<'EOF'
export default function CTA() { return <div className="max-w-[1440px] mx-auto">cta</div>; }
EOF
cat > "$CASE4/src/components/sections/footer.tsx" <<'EOF'
import { Container } from "@/components/shared/Container";
export default function Footer() { return <Container>footer</Container>; }
EOF

cat > "$CASE4/.apeekkit/contracts/phase-contracts.yaml" <<'EOF'
version: 1
phases:
  PHASE_TEST:
    agent: test
    post_conditions:
      - id: ContainerComponentUsed
        description: test
        check:
          type: container-or-maxwidth
          target_glob: "src/components/sections/*.tsx"
          patterns_either:
            - '\bfrom\s+["\x27]@/components/shared/Container["\x27]'
            - 'max-w-\['
          min_ratio: 0.8
EOF

OUT=$(cd "$CASE4" && node .apeekkit/scripts/bash/check-phase-contract-impl.js --phase PHASE_TEST --feature-dir . 2>&1)
assertContains "$OUT" "ContainerComponentUsed [pass]" "all-pass scenario"
assertContains "$OUT" "3/3 section(s) use Container or max-w-[]" "ratio reported 3/3"
_pass "container-or-maxwidth: all sections pass when each uses Container or max-w-"

# ─── Phase 5: container-or-maxwidth — mixed (exactly 0.8 ratio) ──────────
echo "Phase 5: container-or-maxwidth — 4/5 section(s) → ratio 0.8 passes"
CASE5="$SCRATCH/case5"
setup_scratch_mirror "$CASE5"
mkdir -p "$CASE5/src/components/sections"

for n in hero cta blog footer; do
  cat > "$CASE5/src/components/sections/$n.tsx" <<EOF
import { Container } from "@/components/shared/Container";
export default function $n() { return <Container>$n</Container>; }
EOF
done
# One bad section — no container, no max-w
cat > "$CASE5/src/components/sections/tech-stack.tsx" <<'EOF'
export default function TechStack() { return <div className="w-full">tech</div>; }
EOF

cp "$CASE4/.apeekkit/contracts/phase-contracts.yaml" "$CASE5/.apeekkit/contracts/"
OUT=$(cd "$CASE5" && node .apeekkit/scripts/bash/check-phase-contract-impl.js --phase PHASE_TEST --feature-dir . 2>&1)
assertContains "$OUT" "ContainerComponentUsed [pass]" "4/5 = 0.80 ≥ 0.8 passes"
assertContains "$OUT" "4/5 section(s)" "ratio reported 4/5"
_pass "container-or-maxwidth: passes at exactly min_ratio (4/5=0.80)"

# ─── Phase 6: container-or-maxwidth — below threshold ────────────────────
echo "Phase 6: container-or-maxwidth — 1/11 → ratio 0.09 fails"
CASE6="$SCRATCH/case6"
setup_scratch_mirror "$CASE6"
mkdir -p "$CASE6/src/components/sections"

# 1 good + 10 bad (like apeek-landing v2 state)
cat > "$CASE6/src/components/sections/hero.tsx" <<'EOF'
export default function Hero() { return <h1 className="max-w-[703px]">Hero</h1>; }
EOF
for n in cta blog clients competencies footer services-grid services-tabs stats tech-stack header; do
  cat > "$CASE6/src/components/sections/$n.tsx" <<EOF
export default function $n() { return <div className="w-full">$n</div>; }
EOF
done

cp "$CASE4/.apeekkit/contracts/phase-contracts.yaml" "$CASE6/.apeekkit/contracts/"
OUT=$(cd "$CASE6" && node .apeekkit/scripts/bash/check-phase-contract-impl.js --phase PHASE_TEST --feature-dir . 2>&1 || true)
assertContains "$OUT" "ContainerComponentUsed [fail]" "1/11 = 0.09 < 0.8 fails"
assertContains "$OUT" "missing:" "diagnostic lists missing sections"
_pass "container-or-maxwidth: fails below min_ratio with names of offending sections"

# ─── Phase 7: YAML wiring — both post_conditions declared ────────────────
echo "Phase 7: YAML contains new post_conditions"
YAML_CONTENT=$(cat "$YAML")
assertContains "$YAML_CONTENT" "id: AbsolutePositionsPreserved" "AbsolutePositionsPreserved declared in YAML"
assertContains "$YAML_CONTENT" "type: positions-preserved" "positions-preserved check type used"
assertContains "$YAML_CONTENT" "id: ContainerComponentUsed" "ContainerComponentUsed declared in YAML"
assertContains "$YAML_CONTENT" "type: container-or-maxwidth" "container-or-maxwidth check type used"
_pass "both Pass 5 post_conditions wired in YAML"

# ─── Phase 8: impl.js handlers registered ────────────────────────────────
echo "Phase 8: impl.js has handlers for new check types"
IMPL_CONTENT=$(cat "$IMPL")
assertContains "$IMPL_CONTENT" "'positions-preserved':" "positions-preserved handler registered"
assertContains "$IMPL_CONTENT" "'container-or-maxwidth':" "container-or-maxwidth handler registered"
_pass "both Pass 5 check types implemented in validator"

# ─── Phase 9: PHASE_UI and PHASE_IMPLEMENT_UI reference new checks ───────
echo "Phase 9: Pass 5 gates attached to correct phases"
# Use validator itself — invoke PHASE_UI / PHASE_IMPLEMENT_UI against a stub
# feature dir; validator output lists every post_condition by name.
STUB="$SCRATCH/stub-feature"
mkdir -p "$STUB"
PHASE_UI_OUT=$(cd "$APEEKKIT_HOME" && node .apeekkit/scripts/bash/check-phase-contract-impl.js --phase PHASE_UI --feature-dir "$STUB" 2>&1 || true)
assertContains "$PHASE_UI_OUT" "AbsolutePositionsPreserved" "PHASE_UI evaluates AbsolutePositionsPreserved"

PHASE_IMPL_UI_OUT=$(cd "$APEEKKIT_HOME" && node .apeekkit/scripts/bash/check-phase-contract-impl.js --phase PHASE_IMPLEMENT_UI --feature-dir "$STUB" 2>&1 || true)
assertContains "$PHASE_IMPL_UI_OUT" "ContainerComponentUsed" "PHASE_IMPLEMENT_UI evaluates ContainerComponentUsed"
_pass "AbsolutePositionsPreserved on PHASE_UI, ContainerComponentUsed on PHASE_IMPLEMENT_UI"

echo ""
echo "  ✅ S07 pass5-gates PASS"
