#!/usr/bin/env bash
# s17-full-pipeline-gates.test.sh — FIX-027 Pass 3: gate wiring for FULL pipeline.
#
# Validates:
#   1. FULL dry-run runs through all phases without gate-related errors
#   2. orchestrate-headless.sh invokes check_phase_gate in FULL handlers (verified via source-inspect)
#   3. FULL-mode gates are warn-only (don't block pipeline — preserve compat with existing projects)
#   4. Enhanced content-branch-present correctly rejects style-only max-md:* override
#      (explicitly_not_enough patterns)
#   5. Content-branch text-overlap detection — if md:hidden and hidden md:block contain
#      same text → gate flags as false-positive
#
# Pure bash — no LLM, no MCP. Source inspection + manual check-phase-contract invocation.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TESTS_ROOT="${TESTS_ROOT:-$(cd "$SCRIPT_DIR/.." && pwd)}"
export TESTS_ROOT

source "$TESTS_ROOT/lib/assert.sh"
source "$TESTS_ROOT/lib/setup.sh"

APEEKKIT_HOME="${APEEKKIT_HOME:-$TESTS_ROOT/..}"
RUNNER="$APEEKKIT_HOME/.apeekkit/scripts/bash/orchestrate-headless.sh"
CHECK="$APEEKKIT_HOME/.apeekkit/scripts/bash/check-phase-contract.sh"
assertFileExists "$RUNNER" "orchestrate-headless.sh present"
assertFileExists "$CHECK" "check-phase-contract.sh present"

# ─── Phase 1: FULL-pipeline phases call check_phase_gate in runner ────────
echo "Phase 1: verify all FULL LLM phases wired to check_phase_gate"
RUNNER_CONTENT=$(cat "$RUNNER")

# Each FULL-pipeline LLM phase must have a check_phase_gate call in its handler
for P in PHASE_FLOW_ANALYSIS PHASE_TASKS_REVIEW PHASE_VERIFY PHASE_AUDIT PHASE_FIX; do
  if ! echo "$RUNNER_CONTENT" | grep -qE "check_phase_gate \"$P\""; then
    echo "${COLOR_RED}FAIL:${COLOR_RESET} $P handler missing check_phase_gate call" >&2
    exit 1
  fi
done
_pass "All 5 FULL-specific handlers wired (FLOW_ANALYSIS, TASKS_REVIEW, VERIFY, AUDIT, FIX)"

# Standard-dispatch phases (SPECIFY, PLAN, TASKS, IMPLEMENT) wired via generic block
assertContains "$RUNNER_CONTENT" 'check_phase_gate "$phase"' "Standard-dispatch phases wired via generic gate"
_pass "Standard-dispatch phases (SPECIFY/PLAN/TASKS/IMPLEMENT) covered via '\$phase' generic wiring"

# ─── Phase 2: FULL gates are warn-only (non-blocking) ─────────────────────
echo "Phase 2: FULL gates are warn-only (pipeline doesn't block on gate fail)"
# Every FULL-mode check_phase_gate call should have '|| true' for backward compat
# (count: 5 FULL handlers + 1 generic dispatch = at minimum 6 '|| true' suffixes)
# This count also includes the LANDING wiring via run_phase_with_gate, so look
# specifically for `check_phase_gate ... || true` pattern.
warn_only_count=$(echo "$RUNNER_CONTENT" | grep -cE 'check_phase_gate "(PHASE_[A-Z_]+|\$phase)" \|\| true' || echo 0)
if [ "$warn_only_count" -lt 5 ]; then
  echo "${COLOR_RED}FAIL:${COLOR_RESET} expected ≥5 warn-only gate calls, got $warn_only_count" >&2
  exit 1
fi
_pass "FULL gates are warn-only ($warn_only_count '|| true' occurrences found)"

# ─── Phase 3: FULL dry-run passes without gate errors ────────────────────
echo "Phase 3: FULL dry-run completes without gate-related errors"
SCRATCH=$(setup_scratch_from_fixture runner-modes)
trap 'cleanup_scratch "$SCRATCH"' EXIT
cd "$SCRATCH"
git init -q

OUT=$(bash "$RUNNER" --dry-run --feature-dir specs/001-feature "FULL regression" 2>&1 || true)
assertContains "$OUT" "Mode: FULL" "FULL mode entered"
# dry-run should reach PHASE_DONE (or at minimum, not bail out with gate error)
if echo "$OUT" | grep -qE 'Gate FAIL.*BLOCK'; then
  echo "${COLOR_RED}FAIL:${COLOR_RESET} FULL dry-run blocked by gate (should be warn-only)" >&2
  echo "$OUT" | tail -20 >&2
  exit 1
fi
_pass "FULL dry-run completes (no gate block)"

# ─── Phase 4: enhanced content-branch-present — style-only override rejected ─
echo "Phase 4: content-branch-present rejects max-md:text-sm style-only override"
cd "$TESTS_ROOT"
SCRATCH2=$(setup_scratch_from_fixture landing-contracts-integration)
trap 'cleanup_scratch "$SCRATCH"; cleanup_scratch "$SCRATCH2"' EXIT
cd "$SCRATCH2"

# Replace competencies.tsx with a pure style-override version (reflow only, no content-branch)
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
      <div className="mt-8 grid grid-cols-3 gap-6 max-md:grid-cols-1 max-md:gap-4 max-md:flex-col">
        {CATEGORIES.map((cat) => (
          <div key={cat.title} className="p-6 bg-neutral-50 rounded-xl max-md:p-4">
            {cat.icon && <Image src={cat.icon} alt="" width={48} height={48} />}
            <h3 className="mt-4 text-xl max-md:text-lg">{cat.title}</h3>
          </div>
        ))}
      </div>
    </section>
  );
}
EOF

OUT=$(bash "$CHECK" --phase PHASE_IMPLEMENT_UI --feature-dir specs/001-demo --mode LANDING --format summary 2>&1) && ec=0 || ec=$?
assertEq "$ec" "1" "gate fails on style-only override"
assertContains "$OUT" "style-override" "diagnostic mentions 'style-override'"
assertContains "$OUT" "ONLY style-override" "specific 'ONLY style-override' diagnostic present"
_pass "enhanced check: style-only max-md:* reflow rejected with precise diagnostic"

# ─── Phase 5: text-overlap false-positive detection ──────────────────────
echo "Phase 5: text-overlap detection catches 'same content in both branches'"
# Component that HAS md:hidden AND hidden md:block, but with essentially identical content
cat > src/components/sections/competencies.tsx <<'EOF'
import Image from "next/image";

const CATEGORIES = [
  { title: "Mobile Apps", icon: "/images/competencies/icon-analytics.svg" },
  { title: "Web Platforms", icon: "/images/competencies/icon-design.svg" },
  { title: "UX/UI", icon: null },
];

export default function Competencies() {
  return (
    <section className="px-8 py-16">
      <div className="hidden md:block">
        <h2 className="text-5xl font-bold">Our Services</h2>
        <div className="mt-8 grid grid-cols-3 gap-6">
          {CATEGORIES.map((cat) => (
            <div key={cat.title} className="p-6 bg-neutral-50 rounded-xl">
              {cat.icon && <Image src={cat.icon} alt="" width={48} height={48} />}
              <h3 className="mt-4 text-xl">{cat.title}</h3>
            </div>
          ))}
        </div>
      </div>
      <div className="md:hidden">
        <h2 className="text-3xl font-bold">Our Services</h2>
        <div className="mt-6 flex flex-col gap-4">
          {CATEGORIES.map((cat) => (
            <div key={cat.title} className="p-4 bg-neutral-50 rounded-lg">
              {cat.icon && <Image src={cat.icon} alt="" width={32} height={32} />}
              <h3 className="mt-2 text-lg">{cat.title}</h3>
            </div>
          ))}
        </div>
      </div>
    </section>
  );
}
EOF

OUT=$(bash "$CHECK" --phase PHASE_IMPLEMENT_UI --feature-dir specs/001-demo --mode LANDING --format summary 2>&1) && ec=0 || ec=$?
assertEq "$ec" "1" "text-overlap detection triggers when both branches share content"
assertContains "$OUT" "false-positive content-branch" "diagnostic identifies false-positive pattern"
assertContains "$OUT" "overlap=" "diagnostic shows overlap percentage"
_pass "text-overlap detection: both branches with shared content flagged as false-positive"

echo ""
echo "  ✅ S04 full-pipeline-gates PASS"
