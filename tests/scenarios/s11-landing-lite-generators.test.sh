#!/usr/bin/env bash
# s11-landing-lite-generators.test.sh — Unit tests for FIX-024 bash generators
# that produce plan.md / tasks.md for landing pipeline without LLM.
#
# Validates:
#   generate-plan-lite.sh --feature-dir ...
#     - produces plan.md from figma-extract + package.json
#     - mentions all section files as components
#     - lists detected tech stack (Next.js / Tailwind / Zod / Playwright)
#     - detects contact-form and emits contracts block
#   generate-tasks-lite.sh --feature-dir ...
#     - produces tasks.md with Setup + Implement + UI + Wire phases
#     - one [UI] task per ui/*.md file
#     - task ids are sequential TNNN
#     - exit 1 with diag if figma-extract / ui missing
#
# Pure bash execution — no claude/LLM needed.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TESTS_ROOT="${TESTS_ROOT:-$(cd "$SCRIPT_DIR/.." && pwd)}"
export TESTS_ROOT

source "$TESTS_ROOT/lib/assert.sh"
source "$TESTS_ROOT/lib/setup.sh"

APEEKKIT_HOME="${APEEKKIT_HOME:-$TESTS_ROOT/..}"
GEN_PLAN="$APEEKKIT_HOME/.apeekkit/scripts/bash/generate-plan-lite.sh"
GEN_TASKS="$APEEKKIT_HOME/.apeekkit/scripts/bash/generate-tasks-lite.sh"
assertFileExists "$GEN_PLAN" "generate-plan-lite.sh present"
assertFileExists "$GEN_TASKS" "generate-tasks-lite.sh present"

SCRATCH=$(setup_scratch_from_fixture landing-lite-generators)
trap 'cleanup_scratch "$SCRATCH"' EXIT
cd "$SCRATCH"

FEATURE_DIR="specs/042-demo"

# ─── Phase 1: generate-plan-lite.sh happy path ───────────────────────────
echo "Phase 1: generate-plan-lite.sh happy path"
OUT=$(bash "$GEN_PLAN" --feature-dir "$FEATURE_DIR" 2>&1)
assertContains "$OUT" "plan.md generated" "plan-lite success line"
assertFileExists "$FEATURE_DIR/plan.md" "plan.md written to disk"

PLAN=$(cat "$FEATURE_DIR/plan.md")
# Template placeholders must be replaced, not leaked
if echo "$PLAN" | grep -qE '\{TECH_STACK\}|\{SECTIONS_TABLE\}|\{FEATURE_NAME\}|\{DATE\}|\{CONTRACTS\}|\{SECTION_COMPONENTS\}|\{CONSTITUTION_PRINCIPLES\}'; then
  echo "${COLOR_RED}FAIL:${COLOR_RESET} plan.md leaked template placeholders"
  echo "$PLAN" | grep -E '\{[A-Z_]+\}' | head -3
  exit 1
fi
_pass "plan-lite: no template placeholders leaked"

assertContains "$PLAN" "Hero" "plan.md mentions Hero section"
assertContains "$PLAN" "CTA" "plan.md mentions CTA section"
assertContains "$PLAN" "Footer" "plan.md mentions Footer section"
assertContains "$PLAN" "Next.js" "plan.md detects Next.js from package.json"
assertContains "$PLAN" "Tailwind" "plan.md detects Tailwind"
assertContains "$PLAN" "Zod" "plan.md detects Zod"
assertContains "$PLAN" "Playwright" "plan.md detects Playwright"
assertContains "$PLAN" "POST /api/contact" "plan.md emits contracts (spec.md mentions contact form)"
_pass "plan-lite: content derivations correct"

# ─── Phase 2: generate-tasks-lite.sh happy path ──────────────────────────
echo "Phase 2: generate-tasks-lite.sh happy path"
OUT=$(bash "$GEN_TASKS" --feature-dir "$FEATURE_DIR" 2>&1)
assertContains "$OUT" "tasks.md generated" "tasks-lite success line"
assertFileExists "$FEATURE_DIR/tasks.md" "tasks.md written to disk"

TASKS=$(cat "$FEATURE_DIR/tasks.md")
assertContains "$TASKS" "Phase 1: Setup" "tasks.md has Setup phase"
assertContains "$TASKS" "Phase 2: Implement stubs" "tasks.md has Implement phase"
assertContains "$TASKS" "Phase 3: Style" "tasks.md has Style phase"
assertContains "$TASKS" "Phase 4: Wire" "tasks.md has Wire phase"
assertContains "$TASKS" "[UI]" "tasks.md has [UI] markers"
assertContains "$TASKS" "T001" "tasks.md starts at T001"
assertContains "$TASKS" "src/components/sections/hero.tsx" "tasks.md references hero section path"
assertContains "$TASKS" "src/components/sections/cta.tsx" "tasks.md references cta section path"
assertContains "$TASKS" "src/components/sections/footer.tsx" "tasks.md references footer section path"

# 3 sections × 2 tasks (stub + UI) + 3 setup + 1 wire = 10 total
ui_count=$(echo "$TASKS" | grep -cE '\[UI\] Style' || true)
assertEq "$ui_count" "3" "3 [UI] tasks — one per ui/*.md file"
_pass "tasks-lite: 3 UI tasks generated, one per fixture ui/*.md"

# ─── Phase 3: error handling ─────────────────────────────────────────────
echo "Phase 3: error handling"
# Missing figma-extract
BROKEN_DIR="$(mktemp -d)/broken-feature"
mkdir -p "$BROKEN_DIR"
echo "# stub" > "$BROKEN_DIR/spec.md"
set +e
ERR=$(bash "$GEN_PLAN" --feature-dir "$BROKEN_DIR" 2>&1)
EC=$?
set -e
[ "$EC" -ne 0 ] || { echo "${COLOR_RED}FAIL:${COLOR_RESET} plan-lite should exit non-zero when figma-extract missing"; exit 1; }
assertContains "$ERR" "figma-extract" "plan-lite error mentions figma-extract"
_pass "plan-lite: exits non-zero with diagnostic when figma-extract missing"

# Missing ui/
BROKEN2="$(mktemp -d)/broken-feature-2"
mkdir -p "$BROKEN2"
echo "# stub" > "$BROKEN2/spec.md"
set +e
ERR=$(bash "$GEN_TASKS" --feature-dir "$BROKEN2" 2>&1)
EC=$?
set -e
[ "$EC" -ne 0 ] || { echo "${COLOR_RED}FAIL:${COLOR_RESET} tasks-lite should exit non-zero when ui/ missing"; exit 1; }
assertContains "$ERR" "ui" "tasks-lite error mentions ui/"
_pass "tasks-lite: exits non-zero with diagnostic when ui/ missing"

# ─── Phase 4: idempotence ────────────────────────────────────────────────
echo "Phase 4: idempotence"
FIRST_PLAN=$(cat "$FEATURE_DIR/plan.md")
FIRST_TASKS=$(cat "$FEATURE_DIR/tasks.md")
bash "$GEN_PLAN" --feature-dir "$FEATURE_DIR" >/dev/null 2>&1
bash "$GEN_TASKS" --feature-dir "$FEATURE_DIR" >/dev/null 2>&1
SECOND_PLAN=$(cat "$FEATURE_DIR/plan.md")
SECOND_TASKS=$(cat "$FEATURE_DIR/tasks.md")
# DATE field may differ if run across midnight — strip the Date line for comparison
FIRST_PLAN_STABLE=$(echo "$FIRST_PLAN" | grep -v '^\*\*Date:')
  SECOND_PLAN_STABLE=$(echo "$SECOND_PLAN" | grep -v '^\*\*Date:')
if [ "$FIRST_PLAN_STABLE" != "$SECOND_PLAN_STABLE" ]; then
  echo "${COLOR_RED}FAIL:${COLOR_RESET} plan-lite is not idempotent (output differs on second run)"
  diff <(echo "$FIRST_PLAN_STABLE") <(echo "$SECOND_PLAN_STABLE") | head -10
  exit 1
fi
if [ "$FIRST_TASKS" != "$SECOND_TASKS" ]; then
  echo "${COLOR_RED}FAIL:${COLOR_RESET} tasks-lite is not idempotent"
  exit 1
fi
_pass "idempotence: both generators produce byte-identical output on repeated runs"

echo ""
echo "  ✅ S11 landing-lite-generators PASS"
