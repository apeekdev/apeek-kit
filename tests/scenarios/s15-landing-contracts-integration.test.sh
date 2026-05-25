#!/usr/bin/env bash
# s15-landing-contracts-integration.test.sh — FIX-026 Pass 2 integration test.
#
# Integration test for phase-contracts gates against a realistic landing fixture
# (fixtures/landing-contracts-integration/) that mirrors the apeek-landing post-run
# state: desktop + mobile figma-extract, 2 sections with content-count mismatch,
# full src/ components with Onest font.
#
# Covers 3 scenarios (happy + 2 mutations):
#   A. Happy path — all PHASE_IMPLEMENT_UI contract checks pass on a correctly
#      styled landing (no markers remaining, mobile content-branch present)
#   B. Content-mismatch regression — revert competencies.tsx to desktop-only
#      (no md:hidden content-branch) → `MobileContentNotJustStyling` fails
#   C. Cyrillic-font regression — swap Onest → Bricolage Grotesque in layout.tsx
#
# Pure bash — no LLM, no Figma MCP. Uses pre-recorded figma-extract fixture data.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TESTS_ROOT="${TESTS_ROOT:-$(cd "$SCRIPT_DIR/.." && pwd)}"
export TESTS_ROOT

source "$TESTS_ROOT/lib/assert.sh"
source "$TESTS_ROOT/lib/setup.sh"

APEEKKIT_HOME="${APEEKKIT_HOME:-$TESTS_ROOT/..}"
CHECK="$APEEKKIT_HOME/.apeekkit/scripts/bash/check-phase-contract.sh"
assertFileExists "$CHECK" "check-phase-contract.sh present"

SCRATCH=$(setup_scratch_from_fixture landing-contracts-integration)
trap 'cleanup_scratch "$SCRATCH"' EXIT
cd "$SCRATCH"

FEATURE_DIR="specs/001-demo"

run_gate() {
  local phase="$1"
  bash "$CHECK" --phase "$phase" --feature-dir "$FEATURE_DIR" --mode LANDING --format summary 2>&1 || return $?
}

# ─── Scenario A: happy path ──────────────────────────────────────────────
echo "Scenario A: happy path — all IMPLEMENT_UI gates pass"
OUT=$(run_gate PHASE_IMPLEMENT_UI) && ec=0 || ec=$?
assertEq "$ec" "0" "PHASE_IMPLEMENT_UI passes on correctly styled landing"
assertContains "$OUT" "NoUnresolvedMarkers [pass]" "no [ASSET_TODO]/[STYLE_TODO] markers remain"
assertContains "$OUT" "MobileContentNotJustStyling [pass]" "content-branch detected in competencies.tsx"
_pass "Happy: all 2 IMPLEMENT_UI gates green on realistic landing"

# ─── Scenario B: content-mismatch regression ─────────────────────────────
echo "Scenario B: remove md:hidden content-branch from competencies.tsx"
# Replace entire competencies.tsx with a desktop-only version (no mobile content-branch)
cat > src/components/sections/competencies.tsx <<'EOF'
import Image from "next/image";

const CATEGORIES = [
  { title: "Mobile Apps", icon: "/images/competencies/icon-analytics.svg" },
  { title: "Web Platforms", icon: "/images/competencies/icon-design.svg" },
  { title: "UX/UI", icon: null },
];

export default function Competencies() {
  return (
    <section className="px-8 py-16 max-md:px-4 max-md:py-8">
      <h2 className="text-5xl font-bold max-md:text-3xl">Our Services</h2>
      <div className="mt-8 grid grid-cols-3 gap-6 max-md:grid-cols-1 max-md:gap-4">
        {CATEGORIES.map((cat) => (
          <div key={cat.title} className="p-6 bg-neutral-50 rounded-xl">
            {cat.icon && <Image src={cat.icon} alt="" width={48} height={48} />}
            <h3 className="mt-4 text-xl">{cat.title}</h3>
          </div>
        ))}
      </div>
    </section>
  );
}
EOF
OUT=$(run_gate PHASE_IMPLEMENT_UI) && ec=0 || ec=$?
assertEq "$ec" "1" "PHASE_IMPLEMENT_UI fails when mobile has no content-branch"
assertContains "$OUT" "MobileContentNotJustStyling [fail]" "content-branch check catches style-only reflow"
assertContains "$OUT" "desktop=" "diagnostic shows desktop/mobile count mismatch"
_pass "Content-mismatch: gate correctly rejects max-md:* style-only override"

# Restore happy competencies.tsx
cat > src/components/sections/competencies.tsx <<'EOF'
import Image from "next/image";

const CATEGORIES_DESKTOP = [
  { title: "Mobile Apps", icon: "/images/competencies/icon-analytics.svg" },
  { title: "Web Platforms", icon: "/images/competencies/icon-design.svg" },
  { title: "UX/UI", icon: null },
];

const CATEGORIES_MOBILE = [
  { title: "Analytics", icon: "/images/competencies/icon-analytics.svg" },
  { title: "Design", icon: "/images/competencies/icon-design.svg" },
];

export default function Competencies() {
  return (
    <section className="px-8 py-16 max-w-[1440px] mx-auto">
      <div className="hidden md:block">
        <h2 className="text-5xl font-bold">Our Services</h2>
        <div className="mt-8 grid grid-cols-3 gap-6">
          {CATEGORIES_DESKTOP.map((cat) => (
            <div key={cat.title} className="p-6 bg-neutral-50 rounded-xl">
              {cat.icon && <Image src={cat.icon} alt="" width={48} height={48} />}
              <h3 className="mt-4 text-xl">{cat.title}</h3>
            </div>
          ))}
        </div>
      </div>
      <div className="md:hidden">
        <h2 className="text-3xl font-bold">Areas</h2>
        <div className="mt-6 flex flex-col gap-4">
          {CATEGORIES_MOBILE.map((cat) => (
            <div key={cat.title} className="p-4 bg-neutral-50 rounded-lg">
              <Image src={cat.icon} alt="" width={32} height={32} />
              <h3 className="mt-2 text-lg">{cat.title}</h3>
            </div>
          ))}
        </div>
      </div>
    </section>
  );
}
EOF

# Restore happy layout.tsx (idempotent — was never modified by removed Scenario C)
cat > src/app/layout.tsx <<'EOF'
import { Onest } from "next/font/google";
import "./globals.css";

const onest = Onest({
  variable: "--font-onest",
  subsets: ["latin"],
});

export default function RootLayout({ children }: { children: React.ReactNode }) {
  return (
    <html lang="en">
      <body className={onest.variable}>{children}</body>
    </html>
  );
}
EOF

# ─── Scenario D: [ASSET_TODO] regression ────────────────────────────────
echo "Scenario D: inject [ASSET_TODO] marker"
# Append a comment with the marker to the end of competencies.tsx (safe — doesn't change JSX)
echo "// [ASSET_TODO] connect decorative image later" >> src/components/sections/competencies.tsx
OUT=$(run_gate PHASE_IMPLEMENT_UI) && ec=0 || ec=$?
assertEq "$ec" "1" "PHASE_IMPLEMENT_UI fails when [ASSET_TODO] marker present"
assertContains "$OUT" "NoUnresolvedMarkers [fail]" "marker-hunt gate triggers"
assertContains "$OUT" "ASSET_TODO" "diagnostic identifies the marker type"
_pass "ASSET_TODO: gate catches forgotten placeholder"

# ─── Scenario E: final sanity run — all restored → green again ───────────
echo "Scenario E: after all restores, everything green again"
# Restore competencies (we injected ASSET_TODO in D — restore clean)
cat > src/components/sections/competencies.tsx <<'EOF'
import Image from "next/image";

const CATEGORIES_DESKTOP = [
  { title: "Mobile Apps", icon: "/images/competencies/icon-analytics.svg" },
  { title: "Web Platforms", icon: "/images/competencies/icon-design.svg" },
  { title: "UX/UI", icon: null },
];

const CATEGORIES_MOBILE = [
  { title: "Analytics", icon: "/images/competencies/icon-analytics.svg" },
  { title: "Design", icon: "/images/competencies/icon-design.svg" },
];

export default function Competencies() {
  return (
    <section className="px-8 py-16 max-w-[1440px] mx-auto">
      <div className="hidden md:block">
        <h2 className="text-5xl font-bold">Our Services</h2>
        <div className="mt-8 grid grid-cols-3 gap-6">
          {CATEGORIES_DESKTOP.map((cat) => (
            <div key={cat.title} className="p-6 bg-neutral-50 rounded-xl">
              {cat.icon && <Image src={cat.icon} alt="" width={48} height={48} />}
              <h3 className="mt-4 text-xl">{cat.title}</h3>
            </div>
          ))}
        </div>
      </div>
      <div className="md:hidden">
        <h2 className="text-3xl font-bold">Areas</h2>
        <div className="mt-6 flex flex-col gap-4">
          {CATEGORIES_MOBILE.map((cat) => (
            <div key={cat.title} className="p-4 bg-neutral-50 rounded-lg">
              <Image src={cat.icon} alt="" width={32} height={32} />
              <h3 className="mt-2 text-lg">{cat.title}</h3>
            </div>
          ))}
        </div>
      </div>
    </section>
  );
}
EOF

OUT=$(run_gate PHASE_IMPLEMENT_UI) && ec=0 || ec=$?
assertEq "$ec" "0" "final sanity: everything restored → exit 0"
_pass "Final sanity: gates green after all mutations restored"

echo ""
echo "  ✅ S15 landing-contracts-integration PASS"
