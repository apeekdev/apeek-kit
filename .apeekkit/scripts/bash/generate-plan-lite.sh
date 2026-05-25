#!/usr/bin/env bash
# generate-plan-lite.sh — Deterministic plan.md generator for landing pipeline.
#
# Usage: bash generate-plan-lite.sh --feature-dir <path>
#
# Reads: {feature-dir}/spec.md
#        {feature-dir}/figma-extract/_index.md  (sections list)
#        .apeekkit/memory/constitution.md        (tech stack, principles)
#        package.json                           (dependencies → tech stack)
#        .apeekkit/templates/plan-lite-template.md  (template)
#
# Writes: {feature-dir}/plan.md
#
# Why bash (not LLM): for landing pipelines plan.md is a MECHANICAL
# derivation from figma-extract + constitution — no creative reasoning
# needed. Running LLM here is wasted tokens + non-determinism. This
# script produces byte-identical output given same inputs.
#
# Part of FIX-024 (landing mode: bash pipeline without manual plan/tasks).

set -euo pipefail

FEATURE_DIR=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --feature-dir) FEATURE_DIR="$2"; shift 2 ;;
    *) echo "Unknown option: $1" >&2; exit 1 ;;
  esac
done

if [[ -z "$FEATURE_DIR" ]]; then
  echo "❌ generate-plan-lite.sh: --feature-dir is required" >&2
  exit 1
fi

if [[ ! -f "$FEATURE_DIR/spec.md" ]]; then
  echo "❌ generate-plan-lite.sh: $FEATURE_DIR/spec.md not found" >&2
  exit 1
fi

if [[ ! -f "$FEATURE_DIR/figma-extract/_index.md" ]]; then
  echo "❌ generate-plan-lite.sh: $FEATURE_DIR/figma-extract/_index.md not found" >&2
  echo "   PHASE_FIGMA_EXTRACT must complete before PHASE_PLAN_LITE" >&2
  exit 1
fi

REPO_ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
TEMPLATE="$REPO_ROOT/.apeekkit/templates/plan-lite-template.md"
if [[ ! -f "$TEMPLATE" ]]; then
  echo "❌ generate-plan-lite.sh: $TEMPLATE not found" >&2
  exit 1
fi

# ── Derive values ────────────────────────────────────────────────────────────

FEATURE_ID=$(basename "$FEATURE_DIR")
FEATURE_NAME=$(grep -m1 -E '^# ' "$FEATURE_DIR/spec.md" 2>/dev/null | sed 's/^# *//' || echo "$FEATURE_ID")
DATE=$(date +%Y-%m-%d)

# Tech stack — from package.json dependencies (landing always has package.json)
TECH_STACK=""
if [[ -f "package.json" ]]; then
  has_next=$(grep -c '"next"' package.json 2>/dev/null || echo 0)
  has_react=$(grep -c '"react"' package.json 2>/dev/null || echo 0)
  has_tw=$(grep -c '"tailwindcss"' package.json 2>/dev/null || echo 0)
  has_ts=$(grep -c '"typescript"' package.json 2>/dev/null || echo 0)
  has_zod=$(grep -c '"zod"' package.json 2>/dev/null || echo 0)
  has_hookform=$(grep -c '"react-hook-form"' package.json 2>/dev/null || echo 0)
  has_playwright=$(grep -c '"playwright"' package.json 2>/dev/null || echo 0)
  has_radix=$(grep -c '"@radix-ui' package.json 2>/dev/null || echo 0)
  has_lucide=$(grep -c '"lucide-react"' package.json 2>/dev/null || echo 0)

  [[ $has_next -gt 0 ]] && TECH_STACK+="- **Next.js 15** (App Router, output: 'export' for SSG)"$'\n'
  [[ $has_react -gt 0 && $has_next -eq 0 ]] && TECH_STACK+="- **React 18+**"$'\n'
  [[ $has_ts -gt 0 ]] && TECH_STACK+="- **TypeScript 5.x** strict"$'\n'
  [[ $has_tw -gt 0 ]] && TECH_STACK+="- **Tailwind CSS v4** (utility-first, tokens in globals.css)"$'\n'
  [[ $has_radix -gt 0 ]] && TECH_STACK+="- **Radix UI primitives** (shadcn-based)"$'\n'
  [[ $has_lucide -gt 0 ]] && TECH_STACK+="- **lucide-react** (icons)"$'\n'
  [[ $has_hookform -gt 0 ]] && TECH_STACK+="- **react-hook-form** + **Zod** (form validation)"$'\n'
  [[ $has_zod -gt 0 && $has_hookform -eq 0 ]] && TECH_STACK+="- **Zod** (validation)"$'\n'
  [[ $has_playwright -gt 0 ]] && TECH_STACK+="- **Playwright** @playwright/test (verify-visual)"$'\n'
fi
if [[ -z "$TECH_STACK" ]]; then
  TECH_STACK="- (package.json not found or empty — fill in manually)"
fi

# Sections — from figma-extract/_index.md
# Pattern: rows in Sections table: `| N | [Name.md](Name.md) | node-id | ...`
SECTIONS_RAW=$(grep -oE '\[[A-Za-z0-9_-]+\.md\]\([A-Za-z0-9_-]+\.md\)' "$FEATURE_DIR/figma-extract/_index.md" 2>/dev/null \
  | sed -E 's/\[([A-Za-z0-9_-]+)\.md\]\([A-Za-z0-9_-]+\.md\)/\1/' \
  | awk '!seen[$0]++' \
  | head -30 || echo "")

if [[ -z "$SECTIONS_RAW" ]]; then
  # Fallback: read direct file listing in figma-extract/ dir
  SECTIONS_RAW=$(find "$FEATURE_DIR/figma-extract" -maxdepth 1 -name '*.md' -not -name '_index.md' -not -name '*.raw.*' 2>/dev/null \
    | xargs -I{} basename {} .md \
    | head -30 || echo "")
fi

# Build SECTIONS_TABLE (| # | File | node-id |) and SECTION_COMPONENTS list
SECTIONS_TABLE="| # | File | Path in src |"$'\n'"|---|------|------------|"
SECTION_COMPONENTS=""
idx=1
while IFS= read -r section; do
  [[ -z "$section" ]] && continue
  # kebab-case file name from PascalCase section
  kebab=$(echo "$section" | sed -E 's/([a-z])([A-Z])/\1-\2/g' | sed -E 's/^[0-9]+-//' | tr '[:upper:]' '[:lower:]')
  SECTIONS_TABLE+=$'\n'"| $idx | $section.md | src/components/sections/$kebab.tsx |"
  if [[ -z "$SECTION_COMPONENTS" ]]; then
    SECTION_COMPONENTS="$section"
  else
    SECTION_COMPONENTS="$SECTION_COMPONENTS, $section"
  fi
  idx=$((idx + 1))
done <<< "$SECTIONS_RAW"

if [[ -z "$SECTION_COMPONENTS" ]]; then
  SECTION_COMPONENTS="(no sections found — check figma-extract/_index.md)"
  SECTIONS_TABLE+=$'\n'"| — | — | — |"
fi

# Contracts — check for form in spec.md
CONTRACTS="No backend contracts required — static SSG."
if grep -qiE "POST.*/api/|/api/contact|/api/submit|form.*submit|contact.*form|form.*\b(api|/contact|email|message|submit)" "$FEATURE_DIR/spec.md" 2>/dev/null; then
  CONTRACTS=$'Contact form:\n\n- **POST /api/contact** → Express (`server/`) → nodemailer/SMTP\n- Shared Zod schema: `src/lib/schemas.ts` (imported by both client and server)\n- Rate limit: 5 submissions / IP / hour (server-side)\n- Responses: `{ ok: true }` or `{ ok: false, error: "..." }` with field-level details'
fi

# Constitution principles — lift bullet points from constitution.md if available
CONSTITUTION_PRINCIPLES=""
CONST_FILE="$REPO_ROOT/.apeekkit/memory/constitution.md"
if [[ -f "$CONST_FILE" ]]; then
  CONSTITUTION_PRINCIPLES=$(grep -E '^### Principle' "$CONST_FILE" 2>/dev/null | head -10 | sed 's/^### /- /' || echo "")
fi
if [[ -z "$CONSTITUTION_PRINCIPLES" ]]; then
  CONSTITUTION_PRINCIPLES="(constitution.md does not define explicit principles — defaults: SSG, Lighthouse ≥ 90, WCAG AA)"
fi

# ── Render template ─────────────────────────────────────────────────────────

# Use perl for multi-line-safe substitution (bash sed is brittle with newlines)
TMP=$(mktemp)
cat "$TEMPLATE" > "$TMP"

export FEATURE_NAME FEATURE_ID DATE TECH_STACK SECTION_COMPONENTS SECTIONS_TABLE CONTRACTS CONSTITUTION_PRINCIPLES
perl -pi -e '
  s/\{FEATURE_NAME\}/$ENV{FEATURE_NAME}/g;
  s/\{FEATURE_ID\}/$ENV{FEATURE_ID}/g;
  s/\{DATE\}/$ENV{DATE}/g;
  s/\{TECH_STACK\}/$ENV{TECH_STACK}/g;
  s/\{SECTION_COMPONENTS\}/$ENV{SECTION_COMPONENTS}/g;
  s/\{SECTIONS_TABLE\}/$ENV{SECTIONS_TABLE}/g;
  s/\{CONTRACTS\}/$ENV{CONTRACTS}/g;
  s/\{CONSTITUTION_PRINCIPLES\}/$ENV{CONSTITUTION_PRINCIPLES}/g;
' "$TMP"

mv "$TMP" "$FEATURE_DIR/plan.md"

echo "✅ plan.md generated (lite, landing): $FEATURE_DIR/plan.md"
echo "   Sections: $((idx - 1))"
