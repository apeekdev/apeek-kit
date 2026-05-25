#!/usr/bin/env bash

# Detect current pipeline phase by checking artifact existence on disk.
#
# Usage: detect-phase.sh [OPTIONS]
#
# OPTIONS:
#   --json              Output in JSON format
#   --feature-dir DIR   Override feature directory (skip auto-detection)
#   --help, -h          Show help message
#
# OUTPUTS:
#   JSON mode: {"phase":"PHASE_*","artifacts":{...},"route":"..."}
#   Text mode: Human-readable phase report
#
# ARTIFACT → PHASE MAPPING (from research.md R-003):
#   spec.md                          → PHASE_SPECIFY done
#   verification/flow-report.md      → PHASE_FLOW_ANALYSIS done (optional, skippable)
#   plan.md + research.md + data-model.md → PHASE_PLAN done
#   ui/_index.md (if route != BACKEND_ONLY) → PHASE_UI done
#   tasks.md                         → PHASE_TASKS done
#   (no file indicator)              → PHASE_IMPLEMENT (conservative)
#   verification/report.md           → PHASE_VERIFY done
#   orchestration.md with PHASE_DONE → PHASE_DONE

set -e

# ── Arguments ────────────────────────────────────────────────────────────────

JSON_MODE=false
OVERRIDE_DIR=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --json)          JSON_MODE=true; shift ;;
    --feature-dir)   OVERRIDE_DIR="$2"; shift 2 ;;
    --help|-h)       sed -n '3,/^$/p' "$0" | sed 's/^# \?//'; exit 0 ;;
    *)               echo "ERROR: Unknown option '$1'. Use --help." >&2; exit 1 ;;
  esac
done

# ── Common setup ─────────────────────────────────────────────────────────────

SCRIPT_DIR="$(CDPATH="" cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/common.sh"

# Determine feature directory
if [[ -n "$OVERRIDE_DIR" ]]; then
  FEATURE_DIR="$OVERRIDE_DIR"
else
  REPO_ROOT=$(get_repo_root)
  BRANCH=$(get_current_branch)
  FEATURE_DIR=$(find_feature_dir_by_prefix "$REPO_ROOT" "$BRANCH")
fi

if [[ ! -d "$FEATURE_DIR" ]]; then
  if $JSON_MODE; then
    printf '{"phase":"PHASE_SPECIFY","artifacts":{},"route":"UNKNOWN","error":"Feature directory not found: %s"}\n' "$FEATURE_DIR"
  else
    echo "ERROR: Feature directory not found: $FEATURE_DIR" >&2
  fi
  exit 1
fi

# ── Artifact detection ───────────────────────────────────────────────────────

has_intake=false
has_spec=false
has_flow_report=false
has_plan=false
has_research=false
has_datamodel=false
has_ui_index=false
has_tasks=false
has_verify_report=false
has_orchestration_done=false

[[ -f "$FEATURE_DIR/intake.md" ]]                 && has_intake=true
[[ -f "$FEATURE_DIR/spec.md" ]]                  && has_spec=true
[[ -f "$FEATURE_DIR/verification/flow-report.md" ]] && has_flow_report=true
[[ -f "$FEATURE_DIR/plan.md" ]]                   && has_plan=true
[[ -f "$FEATURE_DIR/research.md" ]]               && has_research=true
[[ -f "$FEATURE_DIR/data-model.md" ]]             && has_datamodel=true
[[ -f "$FEATURE_DIR/ui/_index.md" ]]              && has_ui_index=true
[[ -f "$FEATURE_DIR/tasks.md" ]]                  && has_tasks=true
[[ -f "$FEATURE_DIR/verification/report.md" ]]    && has_verify_report=true

# Check orchestration.md for PHASE_DONE in JSON state block
if [[ -f "$FEATURE_DIR/orchestration.md" ]]; then
  if grep -q '"currentPhase"[[:space:]]*:[[:space:]]*"PHASE_DONE"' "$FEATURE_DIR/orchestration.md" 2>/dev/null; then
    has_orchestration_done=true
  fi
fi

# Plan phase requires minimum set: plan.md + research.md + data-model.md
has_plan_complete=false
if $has_plan && $has_research && $has_datamodel; then
  has_plan_complete=true
fi

# ── Route detection (R-005) ──────────────────────────────────────────────────
# Canonical 13-word UI keyword list from research.md R-005:
# form, page, modal, component, screen, UI, interface, button, menu, panel,
# sidebar, toolbar, dashboard

route="BACKEND_ONLY"

if $has_spec; then
  spec_content=$(cat "$FEATURE_DIR/spec.md")

  # Check for UI indicators (case-insensitive)
  ui_keywords="form|page|modal|component|screen|UI|interface|button|menu|panel|sidebar|toolbar|dashboard"
  ui_matches=$(echo "$spec_content" | grep -oiE "$ui_keywords" | head -20 || true)

  # Check for Figma references (URLs OR structured fileKey/node-id format)
  figma_matches=$(echo "$spec_content" | grep -iE 'figma\.com/(design|file|board|make)/|fileKey:|## Figma|node-id' || true)

  # Landing-specific keywords (ADR-011 landing mode)
  landing_keywords="landing|hero|CTA"
  landing_matches=$(echo "$spec_content" | grep -oiE "$landing_keywords" | head -10 || true)

  # Backend indicators — presence excludes LANDING_PAGE (landing has no backend)
  backend_keywords="REST API|endpoint|database|PostgreSQL|Prisma|WebSocket|contract|WS-command|migration|ORM"
  backend_matches=$(echo "$spec_content" | grep -iE "$backend_keywords" | head -5 || true)

  # Explicit frontmatter override: route: LANDING_PAGE
  explicit_landing=$(echo "$spec_content" | grep -iE '^route:[[:space:]]*LANDING_PAGE' || true)

  if [[ -n "${FORCE_LANDING:-}" ]]; then
    # Env var from runner --landing flag
    route="LANDING_PAGE"
  elif [[ -n "$explicit_landing" ]]; then
    route="LANDING_PAGE"
  elif [[ -n "$landing_matches" && -n "$figma_matches" && -z "$backend_matches" ]]; then
    route="LANDING_PAGE"
  elif [[ -n "$ui_matches" && -n "$figma_matches" ]]; then
    route="UI_WITH_FIGMA"
  elif [[ -n "$ui_matches" ]]; then
    route="UI_NO_FIGMA"
  fi
fi

# ── Phase determination ──────────────────────────────────────────────────────
# First missing artifact determines current phase.

phase="PHASE_SPECIFY"

# ── LANDING_PAGE phase detection ───────────────────────────────────────────
# Landing pipeline: SPECIFY → FIGMA_EXTRACT → UI → IMPLEMENT_UI → VERIFY_VISUAL → FIX_VISUAL → DONE
# Artifacts:
#   spec.md              (from SPECIFY)
#   figma-extract/_index.md  (from FIGMA_EXTRACT)
#   ui/_index.md         (from UI)
#   src/components/*.tsx (from IMPLEMENT_UI — approximated by checking source file count)
#   verification/report-visual.md (from VERIFY_VISUAL)

has_figma_extract=false
[[ -f "$FEATURE_DIR/figma-extract/_index.md" ]] && has_figma_extract=true

has_visual_report=false
[[ -f "$FEATURE_DIR/verification/report-visual.md" ]] && has_visual_report=true

if [[ "$route" == "LANDING_PAGE" ]]; then
  if $has_orchestration_done; then
    phase="PHASE_DONE"
  elif $has_visual_report; then
    # Visual verify done; may need fix-visual OR done
    phase="PHASE_FIX_VISUAL"
  elif $has_ui_index; then
    # UI specs done; check if components rendered
    local_src_count=$(find "$FEATURE_DIR" \( -name "*.tsx" -o -name "*.ts" \) ! -path "*/node_modules/*" 2>/dev/null | wc -l | tr -d ' ')
    # Components rendered outside feature dir — approximate by project-level count
    project_component_count=$(find "$(dirname "$FEATURE_DIR")/.." -name "*.tsx" -path "*/components/*" ! -path "*/node_modules/*" 2>/dev/null | wc -l | tr -d ' ')
    if [[ "$local_src_count" -gt 0 || "$project_component_count" -gt 0 ]]; then
      phase="PHASE_VERIFY_VISUAL"
    else
      phase="PHASE_IMPLEMENT_UI"
    fi
  elif $has_figma_extract; then
    phase="PHASE_UI"
  elif $has_spec; then
    phase="PHASE_FIGMA_EXTRACT"
  fi
elif $has_orchestration_done; then
  phase="PHASE_DONE"
elif $has_verify_report; then
  phase="PHASE_DONE"
elif $has_tasks; then
  # tasks.md exists → at least PHASE_IMPLEMENT
  # Check if implement already completed: look for source files created by implement
  has_impl_commit=false
  # Check for source files changed in feature dir (more reliable than grep commit message)
  local_src_count=$(find "$FEATURE_DIR" \( -name "*.ts" -o -name "*.tsx" -o -name "*.js" -o -name "*.jsx" \) ! -path "*/node_modules/*" 2>/dev/null | wc -l | tr -d ' ')
  # Also check git diff for files outside feature dir (actual implementation)
  feature_id=$(basename "$FEATURE_DIR")
  if git log --oneline -1 --grep="$feature_id" -- "*.ts" "*.tsx" 2>/dev/null | grep -q .; then
    has_impl_commit=true
  elif [[ "$local_src_count" -gt 0 ]]; then
    has_impl_commit=true
  fi

  if $has_impl_commit; then
    # Implement done, no verify report → need verify
    phase="PHASE_VERIFY"
  else
    phase="PHASE_IMPLEMENT"
  fi
elif [[ "$route" != "BACKEND_ONLY" ]] && $has_plan_complete && ! $has_ui_index; then
  phase="PHASE_UI"
elif [[ "$route" != "BACKEND_ONLY" ]] && $has_ui_index && $has_plan_complete; then
  phase="PHASE_TASKS"
elif $has_plan_complete; then
  phase="PHASE_TASKS"
# PHASE_FLOW_ANALYSIS is optional (skippable via --lite/--no-flow-analysis).
# detect-phase reports flowReport artifact presence but does NOT block on it.
# The runner decides whether to run flow-analysis based on flags.
elif $has_spec; then
  phase="PHASE_PLAN"
elif $has_intake && ! $has_spec; then
  # intake.md done but spec.md not yet → SPECIFY is next
  # UNLESS intake.md has unanswered HIGH OQs → PHASE_INTAKE (re-validate on --resume, FR-010)
  local_unanswered_high=0
  if oq_section=$(sed -n '/^## Open Questions/,/^## /p' "$FEATURE_DIR/intake.md" 2>/dev/null | head -200); then
    if [[ -n "$oq_section" ]]; then
      # Use grep -l style: check if ANY unanswered HIGH OQ exists (avoids multi-line grep -c issues)
      local_unanswered_high=$(echo "$oq_section" | grep -B10 '^\*\*Answer:\*\* ?' | grep -c 'Severity: HIGH' 2>/dev/null | head -1 || echo "0")
      # Ensure numeric value
      local_unanswered_high=${local_unanswered_high//[^0-9]/}
      [[ -z "$local_unanswered_high" ]] && local_unanswered_high=0
    fi
  fi
  if [[ "$local_unanswered_high" -gt 0 ]]; then
    phase="PHASE_INTAKE"
  else
    phase="PHASE_SPECIFY"
  fi
fi

# PHASE_INTAKE: if no artifacts at all and no intake.md → INTAKE is the first phase
# (runner will skip it if --no-intake or --lite)
if [[ "$phase" == "PHASE_SPECIFY" ]] && ! $has_intake && ! $has_spec; then
  phase="PHASE_INTAKE"
fi

# ── Output ───────────────────────────────────────────────────────────────────

if $JSON_MODE; then
  cat <<EOF
{"phase":"$phase","artifacts":{"intake":$has_intake,"spec":$has_spec,"flowReport":$has_flow_report,"plan":$has_plan,"research":$has_research,"dataModel":$has_datamodel,"uiIndex":$has_ui_index,"tasks":$has_tasks,"verifyReport":$has_verify_report,"orchestrationDone":$has_orchestration_done},"route":"$route"}
EOF
else
  echo "=== Phase Detection ==="
  echo "Feature Dir:  $FEATURE_DIR"
  echo "Route:        $route"
  echo "Phase:        $phase"
  echo ""
  echo "Artifacts:"
  $has_intake            && echo "  ✓ intake.md"            || echo "  ✗ intake.md"
  $has_spec              && echo "  ✓ spec.md"              || echo "  ✗ spec.md"
  $has_plan              && echo "  ✓ plan.md"              || echo "  ✗ plan.md"
  $has_research          && echo "  ✓ research.md"          || echo "  ✗ research.md"
  $has_datamodel         && echo "  ✓ data-model.md"        || echo "  ✗ data-model.md"
  $has_ui_index          && echo "  ✓ ui/_index.md"         || echo "  ✗ ui/_index.md"
  $has_tasks             && echo "  ✓ tasks.md"             || echo "  ✗ tasks.md"
  $has_verify_report     && echo "  ✓ verification/report.md" || echo "  ✗ verification/report.md"
  $has_orchestration_done && echo "  ✓ orchestration.md (DONE)" || echo "  ✗ orchestration.md (DONE)"
fi
