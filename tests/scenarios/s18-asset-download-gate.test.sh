#!/usr/bin/env bash
# s18-asset-download-gate.test.sh — FIX-028 Pass 4: new check types + PHASE_ASSET_DOWNLOAD wiring.
#
# Validates:
#   1. asset-paths-exist check — all paths in _index.md Asset Mapping exist on disk
#      (unless marked [ASSET_UNAVAILABLE])
#   2. no-invented-fallbacks check — getAbbreviation / placeholder text / synthetic SVG
#      are rejected when they appear in src/
#   3. PHASE_ASSET_DOWNLOAD added to PHASES_LANDING between FIGMA_EXTRACT and PLAN_LITE
#   4. PHASE_ASSET_DOWNLOAD → apeekkit.asset-download agent mapping in orchestrate-headless
#   5. PHASE_VERIFY_VISUAL + PHASE_FIX_VISUAL post-conditions in YAML
#
# Pure bash + node (yaml) — no LLM.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TESTS_ROOT="${TESTS_ROOT:-$(cd "$SCRIPT_DIR/.." && pwd)}"
export TESTS_ROOT

source "$TESTS_ROOT/lib/assert.sh"
source "$TESTS_ROOT/lib/setup.sh"

APEEKKIT_HOME="${APEEKKIT_HOME:-$TESTS_ROOT/..}"
CHECK="$APEEKKIT_HOME/.apeekkit/scripts/bash/check-phase-contract.sh"
RUNNER="$APEEKKIT_HOME/.apeekkit/scripts/bash/orchestrate-headless.sh"
YAML="$APEEKKIT_HOME/.apeekkit/contracts/phase-contracts.yaml"

assertFileExists "$CHECK" "validator present"
assertFileExists "$RUNNER" "runner present"
assertFileExists "$YAML" "YAML present"

SCRATCH=$(setup_scratch_from_fixture asset-download-gates)
trap 'cleanup_scratch "$SCRATCH"' EXIT
cd "$SCRATCH"

FEATURE_DIR="specs/001-demo"

# ─── Phase 1: asset-paths-exist via ad-hoc YAML ──────────────────────────
echo "Phase 1: asset-paths-exist happy path (all downloaded + 1 ASSET_UNAVAILABLE)"
# Use an inline mini-YAML by writing it to /tmp and pointing validator
# ...actually simpler: directly call node impl with synthetic cfg.
node -e '
const path = require("path");
process.chdir("'"$SCRATCH"'");
const fs = require("fs");
const realImpl = fs.realpathSync("'"$APEEKKIT_HOME"'/.apeekkit/scripts/bash/check-phase-contract-impl.js");
require("module")._load(realImpl.replace(/-impl\.js$/, "-impl.js"), module);
' 2>&1 | head -3 || true
# The check-phase-contract-impl.js always loads phase-contracts.yaml. It is
# easier to test the asset-paths-exist check via a complete phase than
# constructing ad-hoc cfg. Use existing PHASE_ASSET_DOWNLOAD NoMissingAssetsInMapping:
# (post-condition uses asset-paths-exist internally)

OUT=$(bash "$CHECK" --phase PHASE_ASSET_DOWNLOAD --feature-dir "$FEATURE_DIR" --mode LANDING --format summary 2>&1) && ec=0 || ec=$?
assertContains "$OUT" "NoMissingAssetsInMapping" "NoMissingAssetsInMapping check runs"
assertContains "$OUT" "pass" "asset-paths-exist evaluates (mix of ✅ + 1 ASSET_UNAVAILABLE)"
_pass "asset-paths-exist handles downloaded + [ASSET_UNAVAILABLE]-marked entries correctly"

# ─── Phase 2: asset-paths-exist negative — remove a file ─────────────────
echo "Phase 2: asset-paths-exist negative (file removed from disk but still listed)"
rm public/images/hero/logo.svg
OUT=$(bash "$CHECK" --phase PHASE_ASSET_DOWNLOAD --feature-dir "$FEATURE_DIR" --mode LANDING --format summary 2>&1) && ec=0 || ec=$?
assertEq "$ec" "1" "gate fails when path missing AND not [ASSET_UNAVAILABLE]-marked"
assertContains "$OUT" "NoMissingAssetsInMapping [fail]" "correct check fails"
assertContains "$OUT" "hero/logo.svg" "diagnostic names missing file"
# Restore
echo '<svg/>' > public/images/hero/logo.svg
_pass "asset-paths-exist catches removed file"

# ─── Phase 3: no-invented-fallbacks — getAbbreviation rejection ──────────
echo "Phase 3: no-invented-fallbacks catches getAbbreviation helper"
mkdir -p src/components/sections
cat > src/components/sections/tech-stack.tsx <<'EOF'
function getAbbreviation(name: string) {
  return name.substring(0, 2).toUpperCase();
}

export default function TechStack() {
  return <div>{getAbbreviation("React")}</div>;
}
EOF
# Also create minimal files to satisfy other PHASE_IMPLEMENT_UI checks
mkdir -p src/app
cat > src/app/layout.tsx <<'EOF'
export default function RootLayout({ children }: { children: React.ReactNode }) {
  return <html><body>{children}</body></html>;
}
EOF
cat > src/app/globals.css <<'EOF'
body { font-family: system-ui; }
EOF

OUT=$(bash "$CHECK" --phase PHASE_IMPLEMENT_UI --feature-dir "$FEATURE_DIR" --mode LANDING --format summary 2>&1) && ec=0 || ec=$?
assertEq "$ec" "1" "PHASE_IMPLEMENT_UI fails with getAbbreviation helper"
assertContains "$OUT" "NoInventedFallbacks [fail]" "NoInventedFallbacks check triggers"
assertContains "$OUT" "getAbbreviation" "diagnostic identifies forbidden pattern"
_pass "no-invented-fallbacks catches getAbbreviation helper (TechStack v2 regression pattern)"

# ─── Phase 4: no-invented-fallbacks — placeholder text rejection ─────────
echo "Phase 4: no-invented-fallbacks catches 'Article Title' placeholder"
cat > src/components/sections/tech-stack.tsx <<'EOF'
export default function Blog() {
  const posts = [
    { title: "Article Title", desc: "description" },
    { title: "Article Title", desc: "description" },
  ];
  return <div>{posts.map(p => <article key={p.title}>{p.title}</article>)}</div>;
}
EOF
OUT=$(bash "$CHECK" --phase PHASE_IMPLEMENT_UI --feature-dir "$FEATURE_DIR" --mode LANDING --format summary 2>&1) && ec=0 || ec=$?
assertEq "$ec" "1" "PHASE_IMPLEMENT_UI fails with 'Article Title' placeholder"
assertContains "$OUT" "NoInventedFallbacks [fail]" "NoInventedFallbacks catches text placeholder"
assertContains "$OUT" 'Article Title' "diagnostic shows forbidden string"
_pass "no-invented-fallbacks catches 'Article Title' (Blog v2 regression pattern)"

# ─── Phase 5: no-invented-fallbacks — getInitials alternative rejection ──
echo "Phase 5: no-invented-fallbacks catches getInitials + .substring trick"
cat > src/components/sections/tech-stack.tsx <<'EOF'
export default function Component() {
  const abbrev = (s: string) => s.substring(0, 2).toUpperCase();
  return <span>{abbrev("React")}</span>;
}
EOF
OUT=$(bash "$CHECK" --phase PHASE_IMPLEMENT_UI --feature-dir "$FEATURE_DIR" --mode LANDING --format summary 2>&1) && ec=0 || ec=$?
assertEq "$ec" "1" "substring-toUpperCase idiom also caught"
assertContains "$OUT" "NoInventedFallbacks [fail]" "substring pattern triggers"
_pass "no-invented-fallbacks catches .substring(0, 2).toUpperCase() idiom (not just named helper)"

# ─── Phase 6: no-invented-fallbacks — clean code passes ──────────────────
echo "Phase 6: no-invented-fallbacks passes on clean code"
cat > src/components/sections/tech-stack.tsx <<'EOF'
import Image from "next/image";

const TECHS = [
  { name: "React", icon: "/images/competencies/icon-dev.svg" },
  { name: "Next.js", icon: "/images/competencies/icon-design.svg" },
];

export default function TechStack() {
  return (
    <div>
      {TECHS.map(t => (
        <div key={t.name}>
          <Image src={t.icon} alt={t.name} width={48} height={48} />
          <span>{t.name}</span>
        </div>
      ))}
    </div>
  );
}
EOF
OUT=$(bash "$CHECK" --phase PHASE_IMPLEMENT_UI --feature-dir "$FEATURE_DIR" --mode LANDING --format summary 2>&1) && ec=0 || ec=$?
assertContains "$OUT" "NoInventedFallbacks [pass]" "clean code passes NoInventedFallbacks"
_pass "no-invented-fallbacks green on Image-based implementation"

# ─── Phase 7: PHASES_LANDING wiring ──────────────────────────────────────
echo "Phase 7: PHASE_ASSET_DOWNLOAD wired in PHASES_LANDING array"
assertContains "$(cat "$RUNNER")" "PHASE_ASSET_DOWNLOAD" "PHASE_ASSET_DOWNLOAD present in runner"
# Must appear between PHASE_FIGMA_EXTRACT and PHASE_PLAN_LITE in the array literal
if ! grep -qE "PHASE_FIGMA_EXTRACT\s+PHASE_ASSET_DOWNLOAD\s+PHASE_PLAN_LITE" "$RUNNER"; then
  echo "${COLOR_RED}FAIL:${COLOR_RESET} PHASE_ASSET_DOWNLOAD is not between FIGMA_EXTRACT and PLAN_LITE in array" >&2
  grep -nE "PHASES_LANDING=" "$RUNNER" >&2
  exit 1
fi
_pass "PHASE_ASSET_DOWNLOAD correctly positioned (FIGMA_EXTRACT → ASSET_DOWNLOAD → PLAN_LITE)"

# ─── Phase 8: phase_agent() / PHASE_AGENT map entry ──────────────────────
echo "Phase 8: phase_agent maps PHASE_ASSET_DOWNLOAD → asset-download"
# Match either case-statement (bash 3.2 compat) or associative array
if ! grep -qE 'PHASE_ASSET_DOWNLOAD\).*"asset-download"|\[PHASE_ASSET_DOWNLOAD\].*"asset-download"' "$RUNNER"; then
  echo "${COLOR_RED}FAIL:${COLOR_RESET} agent mapping not found (case-statement or associative array)" >&2
  exit 1
fi
_pass "phase_agent map updated"

# ─── Phase 9: VERIFY_VISUAL gate present ─────────────────────────────────
echo "Phase 9: PHASE_VERIFY_VISUAL post-conditions in YAML"
assertContains "$(cat "$YAML")" "PHASE_VERIFY_VISUAL:" "PHASE_VERIFY_VISUAL in YAML"
assertContains "$(cat "$YAML")" "VisualReportPresent" "VisualReportPresent gate in YAML"
_pass "PHASE_VERIFY_VISUAL contracts present"

# ─── Phase 10: new check types handler count ─────────────────────────────
echo "Phase 10: check-phase-contract-impl.js knows new types"
IMPL="$APEEKKIT_HOME/.apeekkit/scripts/bash/check-phase-contract-impl.js"
assertContains "$(cat "$IMPL")" "'asset-paths-exist'" "asset-paths-exist handler"
assertContains "$(cat "$IMPL")" "'no-invented-fallbacks'" "no-invented-fallbacks handler"
_pass "validator impl has 2 new check types"

# ─── Phase 11: FIX-034 — asset-usage-ratio section regex correctly reads body ─
echo "Phase 11: asset-usage-ratio reads full ## Asset Mapping section (FIX-034 regression)"
TS=$(date +%s%N 2>/dev/null || date +%s)
SCRATCH_FIX034="$TESTS_ROOT/output/scratch/fix034-${TS}"
mkdir -p "$SCRATCH_FIX034/feature/figma-extract" "$SCRATCH_FIX034/src/components/sections" "$SCRATCH_FIX034/.apeekkit/contracts" "$SCRATCH_FIX034/.apeekkit/scripts/bash"
cp "$IMPL" "$SCRATCH_FIX034/.apeekkit/scripts/bash/"

cat > "$SCRATCH_FIX034/feature/figma-extract/_index.md" <<'EOF'
# Index
## Sections
- Header
- Hero
## Asset Mapping
| Section | Asset Path | Status |
|---------|-----------|--------|
| Hero | public/images/hero/logo.svg | ok |
| Hero | public/images/hero/photo.png | ok |
| Header | public/images/header/icon.svg | ok |
## Extraction Notes
done.
EOF
cat > "$SCRATCH_FIX034/src/components/sections/hero.tsx" <<'EOF'
export default function Hero() { return <img src="/images/hero/logo.svg" />; }
EOF
cat > "$SCRATCH_FIX034/src/components/sections/header.tsx" <<'EOF'
export default function Header() { return <><img src="/images/hero/photo.png" /><img src="/images/header/icon.svg" /></>; }
EOF
cat > "$SCRATCH_FIX034/.apeekkit/contracts/phase-contracts.yaml" <<'EOF'
version: 1
phases:
  PHASE_TEST:
    agent: test
    post_conditions:
      - id: AssetMappingConsumed
        description: test
        check:
          type: asset-usage-ratio
          source: "{FEATURE_DIR}/figma-extract/_index.md"
          source_section: "## Asset Mapping"
          target_glob: "src/components/**/*.tsx"
          min_usage_ratio: 0.6
EOF

OUT=$(cd "$SCRATCH_FIX034" && node .apeekkit/scripts/bash/check-phase-contract-impl.js --phase PHASE_TEST --feature-dir feature 2>&1 || true)
# Pre-fix bug returned "no concrete asset paths in mapping — skipping". Post-fix must show actual count.
if echo "$OUT" | grep -q "no concrete asset paths in mapping"; then
  echo "${COLOR_RED}FAIL:${COLOR_RESET} regression — section regex still skips body, returned skip-message" >&2
  echo "$OUT" >&2
  [ -z "${TESTS_KEEP_SCRATCH:-}" ] && rm -rf "$SCRATCH_FIX034"
  exit 1
fi
assertContains "$OUT" "AssetMappingConsumed [pass]" "gate passes when section is correctly read"
assertContains "$OUT" "3/3 assets referenced" "gate counts all 3 paths from section body"
[ -z "${TESTS_KEEP_SCRATCH:-}" ] && rm -rf "$SCRATCH_FIX034"
_pass "FIX-034: asset-usage-ratio reads full ## Asset Mapping section body (no 'm' flag bug)"

echo ""
echo "  ✅ S05 asset-download-gate PASS"
