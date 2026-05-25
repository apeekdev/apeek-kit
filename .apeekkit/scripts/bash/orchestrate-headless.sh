#!/usr/bin/env bash
# orchestrate-headless.sh — Headless Orchestrator (apeek-kit deterministic state machine)
#
# Single-spec mode. Each phase runs as a fresh Claude context via `claude -p`,
# eliminating attention decay on long pipelines.
#
# Alternative flow: Chat Orchestrator (`/apeekkit.orchestrate` in Claude Code) —
# same pipeline, adaptive coordination inside one session, less determinism.
#
# Usage: orchestrate-headless.sh [OPTIONS] "feature description"
#
# OPTIONS:
#   --feature-dir DIR   Use existing feature directory
#   --resume            Resume from current state (detect phase from artifacts)
#   --from PHASE        Start from specific phase (e.g., PHASE_PLAN)
#   --lite              Lite mode: skip behavioral verify, review, audit
#   --landing           Landing mode (ADR-011): spec-minimal → figma-extract →
#                       implement-ui → verify-visual → fix-visual.
#                       Skips plan.md, data-model.md, contracts/, tasks.md.
#                       Requires Figma URL in spec.md.
#   --no-behavioral     Skip behavioral verify passes only
#   --no-flow-analysis  Skip user flow analysis phase
#   --no-visual         Skip visual verify (landing mode only)
#   --dry-run           Show planned phases without executing
#   --help, -h          Show this help
#
# EXAMPLES:
#   orchestrate-headless.sh "Add JWT authentication"
#   orchestrate-headless.sh --resume --feature-dir specs/042-auth
#   orchestrate-headless.sh --lite "Add filter to table"
#   orchestrate-headless.sh --landing "Landing page: https://figma.com/..."
#
# REQUIRES: claude CLI, jq, bash 4+

set -euo pipefail
trap 'echo "FATAL: exit code $? at line $LINENO in ${FUNCNAME[0]:-main} (${BASH_SOURCE[0]})" >&2' ERR

# ── Constants ────────────────────────────────────────────────────────────────

SCRIPT_DIR="$(CDPATH="" cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../../.." && pwd)"

# Phase sequence (single-spec, full mode)
PHASES_FULL=(PHASE_INTAKE PHASE_SPECIFY PHASE_FLOW_ANALYSIS PHASE_PLAN PHASE_UI PHASE_TASKS PHASE_TASKS_REVIEW PHASE_IMPLEMENT PHASE_VERIFY PHASE_AUDIT PHASE_FIX PHASE_DONE)

# Phase sequence (landing mode, ADR-011 + FIX-024 + FIX-028)
# FIX-024 adds PLAN_LITE + TASKS_LITE bash phases between figma-extract and
# implement, so ui-plan/implement-ui prerequisites (plan.md, tasks.md) are met.
# FIX-028 adds PHASE_ASSET_DOWNLOAD right after FIGMA_EXTRACT — it uses
# Figma MCP to download assets to public/images/ and rewrites _index.md
# Asset Mapping with concrete paths. Without it implement-ui has nothing
# to connect and resorts to inventing getAbbreviation() fallbacks
# (observed in v1 and v2 post-mortems).
PHASES_LANDING=(PHASE_INTAKE PHASE_SPECIFY PHASE_FIGMA_EXTRACT PHASE_ASSET_DOWNLOAD PHASE_PLAN_LITE PHASE_UI PHASE_TASKS_LITE PHASE_IMPLEMENT PHASE_IMPLEMENT_UI PHASE_VERIFY_VISUAL PHASE_FIX_VISUAL PHASE_DONE)

# PHASES is selected in ── Setup ── after arg parsing (depends on --landing flag).

# Phase → agent mapping (bash 3.2 compatible — no associative arrays)
phase_agent() {
  case "$1" in
    PHASE_INTAKE)         echo "intake" ;;
    PHASE_SPECIFY)        echo "specify" ;;
    PHASE_FLOW_ANALYSIS)  echo "flow-analysis" ;;
    PHASE_PLAN)           echo "plan" ;;
    PHASE_UI)             echo "ui-plan" ;;
    PHASE_FIGMA_EXTRACT)  echo "figma-extract" ;;
    PHASE_ASSET_DOWNLOAD) echo "asset-download" ;;
    PHASE_IMPLEMENT_UI)   echo "implement-ui" ;;
    PHASE_VERIFY_VISUAL)  echo "verify-visual" ;;
    PHASE_FIX_VISUAL)     echo "fix-visual" ;;
    PHASE_TASKS)          echo "tasks" ;;
    PHASE_IMPLEMENT)      echo "implement" ;;
    *)                    echo "" ;;
  esac
}

# ── Arguments ────────────────────────────────────────────────────────────────

FEATURE_DESC=""
FEATURE_DIR=""
RESUME=false
FROM_PHASE=""
TO_PHASE=""
LITE=false
LANDING=false
NO_BEHAVIORAL=false
NO_FLOW_ANALYSIS=false
NO_REVIEW=false
NO_AUDIT=false
NO_VISUAL=false
NO_INTAKE=false
SKIP_OQ=false
ANSWERS_FILE=""
DRY_RUN=false
INPUT_FILES=()

# ── orchestrate-config.yml defaults ─────────────────────────────────────────
# Phase A of runtime-enforcement wiring (see docs/backlog/execution-first-pipeline.md
# § Additional invariants). Values overridden by .apeekkit/orchestrate-config.yml
# if it exists. Phase A just LOADS the values; enforcement comes in later phases.
MAX_FIX_CYCLES=2
EPIC_EXECUTION_BUDGET_MS=1800000
EPIC_EXECUTION_WARN_AT_PCT=80
LAYER_5_CLOSURE_PROOF=true

# FIX-025 Pass 1 — PHASE_*_GATE (phase-contracts.yaml post-conditions validator)
MAX_GATE_RETRIES=2
GATE_ENABLED=true
SEVERITY_AUTO_ESCALATION=true

while [[ $# -gt 0 ]]; do
  case "$1" in
    --feature-dir)   FEATURE_DIR="$2"; shift 2 ;;
    --resume)        RESUME=true; shift ;;
    --from)          FROM_PHASE="$2"; shift 2 ;;
    --to)            TO_PHASE="$2"; shift 2 ;;
    --input)         INPUT_FILES+=("$2"); shift 2 ;;
    --no-intake)     NO_INTAKE=true; shift ;;
    --skip-oq)       SKIP_OQ=true; shift ;;
    --answers)       ANSWERS_FILE="$2"; shift 2 ;;
    --lite)          LITE=true; NO_BEHAVIORAL=true; NO_REVIEW=true; NO_AUDIT=true; NO_FLOW_ANALYSIS=true; NO_INTAKE=true; shift ;;
    --landing)       LANDING=true; NO_REVIEW=true; NO_AUDIT=true; shift ;;
    --no-review)     NO_REVIEW=true; shift ;;
    --no-audit)      NO_AUDIT=true; shift ;;
    --no-behavioral) NO_BEHAVIORAL=true; shift ;;
    --no-flow-analysis) NO_FLOW_ANALYSIS=true; shift ;;
    --no-visual)     NO_VISUAL=true; shift ;;
    --dry-run)       DRY_RUN=true; shift ;;
    --install-hooks)
      # One-shot: delegate to installer and exit (no pipeline run).
      installer="$SCRIPT_DIR/install-git-hooks.sh"
      if [[ ! -f "$installer" ]]; then
        echo "ERROR: install-git-hooks.sh not found at $installer" >&2
        exit 1
      fi
      bash "$installer" "${@:2}"
      exit $?
      ;;
    --help|-h)       sed -n '2,/^$/p' "$0" | sed 's/^# \?//'; exit 0 ;;
    -*)              echo "ERROR: Unknown option '$1'. Use --help." >&2; exit 1 ;;
    *)               FEATURE_DESC="$1"; shift ;;
  esac
done

# --landing forces route detection (detect-phase.sh reads FORCE_LANDING env)
if [[ "$LANDING" == true ]]; then
  export FORCE_LANDING=1
fi

source "$SCRIPT_DIR/common.sh"

# ── Setup ────────────────────────────────────────────────────────────────────

# Select phase sequence based on mode (LANDING vs FULL)
if [[ "$LANDING" == true ]]; then
  PHASES=("${PHASES_LANDING[@]}")
  echo "🎨 LANDING mode: skip plan/data-model/contracts/tasks; figma-extract → implement → visual verify"
else
  PHASES=("${PHASES_FULL[@]}")
fi

if [[ -z "$FEATURE_DIR" ]]; then
  if [[ -z "$FEATURE_DESC" && "$RESUME" != true ]]; then
    echo "ERROR: Provide feature description or --feature-dir + --resume" >&2
    exit 1
  fi
  REPO_ROOT=$(get_repo_root)
  BRANCH=$(get_current_branch)
  FEATURE_DIR=$(find_feature_dir_by_prefix "$REPO_ROOT" "$BRANCH" 2>/dev/null || echo "")
else
  # --feature-dir was passed: derive REPO_ROOT from it via git
  REPO_ROOT=$(git -C "$FEATURE_DIR" rev-parse --show-toplevel 2>/dev/null || echo "$REPO_ROOT")
fi

if [[ -z "$FEATURE_DIR" || ! -d "$FEATURE_DIR" ]]; then
  if [[ "$RESUME" == true ]]; then
    echo "ERROR: Cannot resume — feature directory not found" >&2
    exit 1
  fi
  # New feature — will be created by apeekkit.specify
  echo "⚡ New feature: $FEATURE_DESC"
fi

# ── State Detection ──────────────────────────────────────────────────────────

detect_current_phase() {
  if [[ -n "$FROM_PHASE" ]]; then
    # Backward compat: PHASE_CLARIFY → PHASE_PLAN (clarify deprecated)
    if [[ "$FROM_PHASE" == "PHASE_CLARIFY" ]]; then
      echo "PHASE_PLAN"
    else
      echo "$FROM_PHASE"
    fi
    return
  fi

  if [[ -d "$FEATURE_DIR" ]]; then
    local result
    result=$("$SCRIPT_DIR/detect-phase.sh" --json --feature-dir "$FEATURE_DIR" 2>/dev/null || echo '{"phase":"PHASE_SPECIFY","route":"UNKNOWN"}')
    echo "$result" | jq -r '.phase'
  else
    echo "PHASE_SPECIFY"
  fi
}

detect_route() {
  if [[ -d "$FEATURE_DIR" ]]; then
    local result
    result=$("$SCRIPT_DIR/detect-phase.sh" --json --feature-dir "$FEATURE_DIR" 2>/dev/null || echo '{"route":"UNKNOWN"}')
    echo "$result" | jq -r '.route'
  else
    echo "UNKNOWN"
  fi
}

# ── Phase Dispatch ───────────────────────────────────────────────────────────

run_phase() {
  local agent="$1"
  local args="${2:-}"
  local phase_name="${3:-}"

  echo ""
  echo "═══ $phase_name: apeekkit.$agent ═══"

  # Build prompt from command file
  local prompt
  prompt=$("$SCRIPT_DIR/build-agent-prompt.sh" "$agent" "$args" 2>/dev/null)
  if [[ -z "$prompt" ]]; then
    echo "ERROR: Failed to build prompt for $agent" >&2
    return 1
  fi

  # Build context
  local context="You are running phase $phase_name of apeek-kit pipeline."
  context+="\nFeature Dir: $FEATURE_DIR"
  context+="\nRoute: $ROUTE"

  # Add epic context if called from epic runner
  if [[ -n "${EPIC_CONTEXT:-}" ]]; then
    context+="\n\n## Epic Context\n$EPIC_CONTEXT"
  fi

  # Add patch context if re-dispatching tasks after review
  if [[ -n "${PATCH_CONTEXT:-}" ]]; then
    context+="\n\n## Task Patches (from tasks-review)\n$PATCH_CONTEXT"
    unset PATCH_CONTEXT
  fi

  # Add accumulated context if exists
  if [[ -f "$FEATURE_DIR/orchestration.md" ]]; then
    local acc_ctx
    acc_ctx=$(grep -A1000 'ORCHESTRATION_STATE' "$FEATURE_DIR/orchestration.md" 2>/dev/null \
      | grep -oP '"accumulatedContext"\s*:\s*\K\{[^}]*\}' 2>/dev/null || echo "")
    if [[ -n "$acc_ctx" ]]; then
      context+="\nAccumulated Context: $acc_ctx"
    fi
  fi

  if [[ "$DRY_RUN" == true ]]; then
    echo "  [DRY RUN] Would dispatch: claude -p apeekkit.$agent"
    return 0
  fi

  # Record dispatch time for artifact freshness check
  local dispatch_time
  dispatch_time=$(date +%s)

  # Write prompt and context to temp files (avoids "Argument list too long" on Windows)
  local prompt_file context_file
  prompt_file=$(mktemp)
  context_file=$(mktemp)
  echo "$prompt" > "$prompt_file"
  echo -e "$context" > "$context_file"
  trap "rm -f $prompt_file $context_file" RETURN

  # Dispatch claude via stdin (prompt) + file (system prompt).
  # NOTE: --system-prompt-file is a valid flag in claude CLI 2.x — it's
  # documented inline in `--bare` flag description as `--system-prompt[-file]`
  # (bracket notation = optional suffix variant). Confirmed working via
  # `claude -p --system-prompt-file /tmp/nonexistent` returning specific
  # "System prompt file not found" error (vs "unknown option" for unsupported flags).
  # Prefer file over inline `--system-prompt "$(cat F)"` to avoid argv size limits
  # (typical 128KB) on large context prompts.
  local response exit_code=0
  response=$(cat "$prompt_file" | claude -p \
    --system-prompt-file "$context_file" \
    --allowedTools "Read,Write,Edit,Bash,Grep,Glob,Agent" \
    --output-format json \
    2>&1) || exit_code=$?

  if [[ $exit_code -ne 0 ]]; then
    echo "  ⚠️ claude -p exit code: $exit_code" >&2
    # Check if it's an error or just non-zero exit with results
    local is_error
    is_error=$(echo "$response" | jq -r '.is_error // false' 2>/dev/null || echo "true")
    if [[ "$is_error" == "true" ]]; then
      echo "  ❌ claude -p failed: $(echo "$response" | head -3)" >&2
      return 1
    fi
  fi

  # Extract result text from JSON wrapper
  local result_text
  result_text=$(echo "$response" | jq -r '.result // empty' 2>/dev/null || echo "")

  # Re-detect FEATURE_DIR after agents that may have created the feature directory.
  # `specify` calls create-new-feature.sh which creates a new branch + dir; runner
  # didn't know the new path until this re-detection. Without it, downstream artifact
  # checks (`$FEATURE_DIR/spec.md`) resolve to "/spec.md" (absolute root) and fail.
  # `decompose` creates an epic structure, also needs re-detect.
  if [[ -z "$FEATURE_DIR" ]] || [[ ! -d "$FEATURE_DIR" ]]; then
    if [[ "$agent" == "specify" ]] || [[ "$agent" == "decompose" ]]; then
      local new_branch
      new_branch=$(git -C "$REPO_ROOT" branch --show-current 2>/dev/null || echo "")
      if [[ -n "$new_branch" ]]; then
        local new_feature_dir
        new_feature_dir=$(find_feature_dir_by_prefix "$REPO_ROOT" "$new_branch" 2>/dev/null || echo "")
        if [[ -n "$new_feature_dir" && -d "$new_feature_dir" ]]; then
          FEATURE_DIR="$new_feature_dir"
          echo "  ↻ Detected new FEATURE_DIR: $FEATURE_DIR"
        fi
      fi
    fi
  fi

  # Check expected artifact on disk (primary success signal)
  local expected_artifact=""
  case "$agent" in
    intake)             expected_artifact="intake.md" ;;
    specify)            expected_artifact="spec.md" ;;
    plan)               expected_artifact="plan.md" ;;
    tasks)              expected_artifact="tasks.md" ;;
    ui|ui-plan)         expected_artifact="ui/_index.md" ;;
    implement)          ;; # checked by git diff
    verify-structural)  expected_artifact="verification/report-structural.md" ;;
    verify-behavioral)  expected_artifact="verification/report-behavioral.md" ;;
    verify-boundary)    expected_artifact="verification/report-boundary.md" ;;
    audit-spec)         expected_artifact="verification/report-audit.md" ;;
    tasks-review)       expected_artifact="verification/tasks-review.md" ;;
    fix)                ;; # modifies existing files
    figma-extract)      expected_artifact="figma-extract/_index.md" ;;
  esac

  if [[ -n "$expected_artifact" ]]; then
    local artifact_path="$FEATURE_DIR/$expected_artifact"
    if [[ -f "$artifact_path" ]] && [[ $(wc -c < "$artifact_path") -gt 100 ]]; then
      # Check if file was modified after dispatch started (not stale from previous run)
      local file_mtime
      file_mtime=$(stat -c %Y "$artifact_path" 2>/dev/null || stat -f %m "$artifact_path" 2>/dev/null || echo "0")
      if [[ "$file_mtime" -ge "$dispatch_time" ]]; then
        echo "  ✅ Artifact: $expected_artifact ($(wc -c < "$artifact_path") bytes)"
        return 0
      else
        echo "  ⚠️ Artifact exists but not modified by this dispatch (pre-existing): $expected_artifact"
        echo "  ✅ Accepting pre-existing artifact"
        return 0
      fi
    elif [[ -f "$artifact_path" ]]; then
      echo "  ❌ Artifact exists but too small (<100 bytes): $expected_artifact" >&2
      return 1
    else
      echo "  ❌ Expected artifact missing: $expected_artifact" >&2
      return 1
    fi
  fi

  # For agents without expected artifact (implement, fix) — check result text
  if [[ -n "$result_text" ]]; then
    echo "  ✅ Done ($(echo "$result_text" | wc -c) chars response)"
  else
    echo "  ✅ Done"
  fi

  return 0
}

# ── Phase Gate (FIX-025 Pass 1) ──────────────────────────────────────────────
#
# Runs check-phase-contract.sh for a given phase and returns:
#   0 — all post-conditions pass (or only warn-level fails → lint warnings)
#   1 — one or more block-level post-conditions failed
# Appends diagnostic to context for potential retry.
#
# Usage: check_phase_gate <PHASE_NAME> [<diagnostic-output-file>]
check_phase_gate() {
  local phase="$1"
  local diag_file="${2:-}"

  if [[ "$GATE_ENABLED" != true ]]; then
    return 0
  fi

  if [[ "$DRY_RUN" == true ]]; then
    echo "  [DRY RUN] Would check phase contract: $phase"
    return 0
  fi

  local gate_script="$SCRIPT_DIR/check-phase-contract.sh"
  if [[ ! -x "$gate_script" ]]; then
    echo "  ⚠️ Gate script missing at $gate_script — skipping contract check" >&2
    return 0
  fi

  local mode="FULL"
  [[ "$LANDING" == true ]] && mode="LANDING"

  echo ""
  echo "  ── PHASE_GATE: $phase ──"
  local gate_output
  if gate_output=$("$gate_script" --phase "$phase" --feature-dir "$FEATURE_DIR" --mode "$mode" --format summary 2>&1); then
    echo "$gate_output" | sed 's/^/    /'
    echo "  ✅ Gate pass: $phase"
    return 0
  else
    echo "$gate_output" | sed 's/^/    /'
    echo "  ❌ Gate FAIL: $phase"
    if [[ -n "$diag_file" ]]; then
      "$gate_script" --phase "$phase" --feature-dir "$FEATURE_DIR" --mode "$mode" --format diagnostic > "$diag_file" 2>&1 || true
    fi
    return 1
  fi
}

# Run an LLM phase with automatic gate retry (FIX-025 Pass 1).
#
# Args: <agent> <args> <phase-label> <contract-phase-name>
#
# After successful run_phase, runs check_phase_gate for <contract-phase-name>.
# On gate fail, retries the agent up to MAX_GATE_RETRIES times, injecting the
# gate diagnostic into the agent's next prompt context.
run_phase_with_gate() {
  local agent="$1"
  local args="$2"
  local phase_label="$3"
  local contract_phase="$4"

  local attempt=1
  local max=$((MAX_GATE_RETRIES + 1))
  local diag_file current_args="$args"

  while [[ $attempt -le $max ]]; do
    if (( attempt > 1 )); then
      echo ""
      echo "  ↻ Gate retry $((attempt-1))/$MAX_GATE_RETRIES for $contract_phase"
    fi
    run_phase "$agent" "$current_args" "$phase_label" || return 1

    # Bash-phase agents (generate-plan-lite, generate-tasks-lite) are dispatched
    # directly in the landing phase handlers, not through run_phase. This wrapper
    # is only used for LLM agents.
    diag_file=$(mktemp)
    trap "rm -f $diag_file" RETURN
    if check_phase_gate "$contract_phase" "$diag_file"; then
      return 0
    fi

    if (( attempt == max )); then
      echo "  ❌ Gate still failing after $MAX_GATE_RETRIES retries — BLOCK"
      return 1
    fi

    # Inject diagnostic into next attempt's args
    local diag
    diag=$(cat "$diag_file")
    current_args="$args"$'\n\nGATE_FAILURES (retry — MUST address these):\n'"$diag"
    attempt=$((attempt + 1))
  done
  return 1
}

# ── Yield Protocol (UI_WITH_FIGMA) ───────────────────────────────────────────

handle_yield() {
  local response_text="$1"
  echo "  ↳ Yield: needs_agents — dispatching figma-extract + ui"

  # Hardcoded yield sequence: figma-extract → ui (only known yield case)
  local figma_urls
  figma_urls=$(grep -oP 'figma\.com/[^\s"]+' "$FEATURE_DIR/spec.md" 2>/dev/null | head -5 || echo "")

  if [[ -n "$figma_urls" ]]; then
    local extract_args
    extract_args=$(printf "%s\n" $figma_urls)
    extract_args+=$'\n'"--feature-dir $FEATURE_DIR"

    run_phase "figma-extract" "$extract_args" "PHASE_UI (figma-extract)"

    # Dispatch ui with --from-extract if extract succeeded
    if [[ -f "$FEATURE_DIR/figma-extract/_index.md" ]]; then
      run_phase "ui" "--from-extract" "PHASE_UI (ui specs)"
    else
      echo "  ⚠️ figma-extract failed — dispatching ui without --from-extract"
      run_phase "ui" "" "PHASE_UI (ui specs, no extract)"
    fi

    # FIX-033 Pass 6 — enforce PHASE_UI post-conditions after yield completes.
    # Previously UI_WITH_FIGMA route skipped gate check because handle_yield
    # bypassed run_phase_with_gate. Pass 5 AbsolutePositionsPreserved (and
    # future PHASE_UI gates) are now honored for full/epic pipeline too.
    # Non-blocking for backward compat on FULL — landing uses run_phase_with_gate
    # directly and stays blocking as before.
    check_phase_gate "PHASE_UI" || {
      echo "  ⚠️ PHASE_UI contract violations after yield — continuing (FULL pipeline warn mode)"
      echo "      See diagnostic above. Run 'apeekkit.fix' to address, or fix ui/*.md manually."
    }
  fi
}

# ── Modular Verify ───────────────────────────────────────────────────────────

run_verify() {
  echo ""
  echo "═══ PHASE_VERIFY (modular) ═══"

  if [[ "$DRY_RUN" == true ]]; then
    echo "  [DRY RUN] Would dispatch: verify-structural"
    $NO_BEHAVIORAL || echo "  [DRY RUN] Would dispatch: verify-behavioral"
    echo "  [DRY RUN] Would merge reports"
    return 0
  fi

  # Module 1: Structural (always)
  run_phase "verify-structural" "" "PHASE_VERIFY (structural)"

  # Module 1b: Boundary (always, non-blocking)
  run_phase "verify-boundary" "" "PHASE_VERIFY (boundary)" || true

  # Module 2: Behavioral (conditional)
  if [[ "$NO_BEHAVIORAL" != true ]]; then
    run_phase "verify-behavioral" "" "PHASE_VERIFY (behavioral)"
  else
    echo "  ⏭️ Behavioral skipped (--no-behavioral / --lite)"
  fi

  # Module 3: Focused review — dispatched separately after PHASE_AUDIT
  # (needs audit report for Pass 11 severity arbitration)
  # See run_focused_review() below

  # Merge reports (without focused review — it merges after audit)
  merge_reports
}

# Focused review runs AFTER audit so Pass 11 (severity arbitration)
# can see audit findings (A-prefix issues) and downgrade them.
# Only runs on first verify pass (before fix cycles), not on re-verify.
run_focused_review() {
  if [[ "$NO_BEHAVIORAL" == true ]]; then
    return 0
  fi

  local task_count
  task_count=$(grep -c '^\- \[' "$FEATURE_DIR/tasks.md" 2>/dev/null || echo "0")
  if [[ "$task_count" -lt 5 ]]; then
    echo "  ⏭️ Focused review skipped (<5 tasks)"
    return 0
  fi

  echo ""
  echo "═══ PHASE_VERIFY (focused review): apeekkit.verify-focused-review ═══"

  if [[ "$DRY_RUN" == true ]]; then
    echo "  [DRY RUN] Would dispatch: verify-focused-review"
    return 0
  fi

  run_phase "verify-focused-review" "" "PHASE_VERIFY (focused review)" || true  # non-blocking

  # Re-merge reports with focused review included
  merge_reports
}

merge_reports() {
  echo "  ↳ Merging reports..."
  local report_dir="$FEATURE_DIR/verification"
  mkdir -p "$report_dir"

  if [[ -f "$report_dir/report-structural.md" ]]; then
    cp "$report_dir/report-structural.md" "$report_dir/report.md"

    # Append boundary report
    if [[ -f "$report_dir/report-boundary.md" ]]; then
      echo "" >> "$report_dir/report.md"
      cat "$report_dir/report-boundary.md" >> "$report_dir/report.md"
    fi
  else
    echo "  ⚠️ report-structural.md missing — verify may have written directly to report.md"
    return 0
  fi

  if [[ -f "$report_dir/report-behavioral.md" ]]; then
    echo "" >> "$report_dir/report.md"
    cat "$report_dir/report-behavioral.md" >> "$report_dir/report.md"
  fi

  if [[ -f "$report_dir/report-focused.md" ]]; then
    echo "" >> "$report_dir/report.md"
    cat "$report_dir/report-focused.md" >> "$report_dir/report.md"
  fi

  # Extract severity overrides from focused review (Pass 11 arbitration)
  # Format: | A-002 | audit | MEDIUM | LOW | reason |
  local overridden_ids=""
  if [[ -f "$report_dir/report-focused.md" ]]; then
    overridden_ids=$( { sed -n '/## Severity Overrides/,/^## /p' "$report_dir/report-focused.md" 2>/dev/null || true; } \
      | { grep -oE '^\| [A-Z]+-[0-9]+' || true; } | { grep -oE '[A-Z]+-[0-9]+' || true; } | sort -u | tr '\n' '|')
    overridden_ids="${overridden_ids%|}"  # trim trailing pipe
  fi

  # Append deduplicated issue summary, excluding overridden issues
  local unique_issues
  if [[ -n "$overridden_ids" ]]; then
    # Exclude overridden IDs from CRITICAL/HIGH count
    unique_issues=$( { grep -iE '\| (CRITICAL|HIGH) \|' "$report_dir/report.md" 2>/dev/null || true; } \
      | { grep -oE '\b[A-Z]+-[0-9]+\b' || true; } \
      | { grep -vE "^($overridden_ids)$" || true; } \
      | sort -u | tr '\n' ' ')
  else
    unique_issues=$( { grep -iE '\| (CRITICAL|HIGH) \|' "$report_dir/report.md" 2>/dev/null || true; } \
      | { grep -oE '\b[A-Z]+-[0-9]+\b' || true; } | sort -u | tr '\n' ' ')
  fi

  echo "" >> "$report_dir/report.md"
  echo "## Deduplicated Issue IDs" >> "$report_dir/report.md"
  echo "" >> "$report_dir/report.md"
  if [[ -n "$overridden_ids" ]]; then
    echo "Severity overrides applied: ${overridden_ids//|/, }" >> "$report_dir/report.md"
  fi
  if [[ -n "$unique_issues" ]]; then
    echo "Actionable issues (after arbitration): $unique_issues" >> "$report_dir/report.md"
  else
    echo "No actionable issues (all resolved or downgraded by focused review)." >> "$report_dir/report.md"
  fi

  echo "  ✅ Merged → verification/report.md"
}

# ── Auto-commit helpers ─────────────────────────────────────────────────────

# Check if there are staged/unstaged changes worth committing
has_changes() {
  [[ -n "$(git -C "$REPO_ROOT" status --porcelain 2>/dev/null)" ]]
}

# auto_commit LABEL MESSAGE — commits changes in single-spec mode
# Only called when not in epic mode (EPIC_CONTEXT unset).
auto_commit() {
  local label="$1"
  local message="$2"

  if ! has_changes; then
    echo "  ℹ️  No changes to commit after PHASE_$label"
    return 0
  fi

  # Capture stderr to surface meaningful errors (pre-commit hook blocks,
  # missing user.email, etc.) instead of silent fail.
  local commit_err_file
  commit_err_file=$(mktemp)
  if (
    cd "$REPO_ROOT" || exit 1
    git add -A 2>/dev/null
    # Use HEREDOC for multiline safety
    git commit -m "$(cat <<EOF
$message

🤖 Generated by apeek-kit orchestrate-headless (PHASE_$label)
EOF
)" >/dev/null 2>"$commit_err_file"
  ); then
    echo "  ✅ Committed (PHASE_$label)"
  else
    echo "  ⚠️  Commit failed (PHASE_$label):"
    sed 's/^/     /' "$commit_err_file" >&2
    echo "     Continue with uncommitted changes — run 'git add -A && git commit' manually after pipeline ends."
  fi
  rm -f "$commit_err_file"
}

# ── Fix Cycle ────────────────────────────────────────────────────────────────

run_fix_cycle() {
  local max_cycles=3
  local cycle=0
  local report="$FEATURE_DIR/verification/report.md"

  # Count unique issue IDs (V-001, A-001, BF-001, etc.) with CRITICAL/HIGH severity.
  # Issue IDs appear in table rows like: | V-001 | ... | critical | or | A-001 | MEDIUM |
  # We extract unique IDs to avoid double-counting when the same issue appears
  # in multiple verify modules (structural, behavioral, focused review).
  count_unique_issues() {
    local file="$1"
    local report_dir="$FEATURE_DIR/verification"

    # Extract overridden IDs from focused review's Severity Overrides section
    local overridden_ids=""
    if [[ -f "$report_dir/report-focused.md" ]]; then
      overridden_ids=$( { sed -n '/## Severity Overrides/,/^## /p' "$report_dir/report-focused.md" 2>/dev/null || true; } \
        | { grep -oE '^\| [A-Z]+-[0-9]+' || true; } | { grep -oE '[A-Z]+-[0-9]+' || true; } | sort -u | tr '\n' '|')
      overridden_ids="${overridden_ids%|}"
    fi

    # Extract issue IDs from table rows containing critical/high severity,
    # excluding any IDs that were downgraded by focused review arbitration
    if [[ -n "$overridden_ids" ]]; then
      { grep -iE '\| (CRITICAL|HIGH) \|' "$file" 2>/dev/null || true; } \
        | { grep -oE '\b[A-Z]+-[0-9]+\b' || true; } \
        | { grep -vE "^($overridden_ids)$" || true; } \
        | sort -u \
        | wc -l \
        | tr -d ' '
    else
      { grep -iE '\| (CRITICAL|HIGH) \|' "$file" 2>/dev/null || true; } \
        | { grep -oE '\b[A-Z]+-[0-9]+\b' || true; } \
        | sort -u \
        | wc -l \
        | tr -d ' '
    fi
  }

  while [[ $cycle -lt $max_cycles ]]; do
    local issue_count
    issue_count=$(count_unique_issues "$report")
    issue_count=${issue_count:-0}

    if [[ "$issue_count" -eq 0 ]]; then
      echo "  ✅ No critical/high issues — skipping fix cycle"
      return 0
    fi

    cycle=$((cycle + 1))
    echo ""
    echo "═══ PHASE_FIX (cycle $cycle/$max_cycles, $issue_count unique issues) ═══"

    if [[ "$DRY_RUN" == true ]]; then
      echo "  [DRY RUN] Would dispatch: apeekkit.fix"
      return 0
    fi

    # Record which issues exist before fix attempt (by ID, not count)
    local fix_history="$FEATURE_DIR/verification/.fix-history"
    local before_ids
    before_ids=$( { grep -iE '\| (CRITICAL|HIGH) \|' "$report" 2>/dev/null || true; } \
      | { grep -oE '\b[A-Z]+-[0-9]+\b' || true; } | sort -u | tr '\n' ' ')
    echo "cycle $cycle before: $before_ids" >> "$fix_history"

    run_phase "fix" "" "PHASE_FIX (cycle $cycle)"

    # Re-verify after fix
    run_verify

    # Check progress by comparing issue IDs, not just count (FIX-026)
    local after_ids
    after_ids=$( { grep -iE '\| (CRITICAL|HIGH) \|' "$report" 2>/dev/null || true; } \
      | { grep -oE '\b[A-Z]+-[0-9]+\b' || true; } | sort -u | tr '\n' ' ')
    echo "cycle $cycle after: $after_ids" >> "$fix_history"

    # Count how many old issues were removed (= real fixes applied)
    local removed=0
    for old_id in $before_ids; do
      if ! echo " $after_ids " | grep -q " $old_id "; then
        removed=$((removed + 1))
      fi
    done

    local new_count
    new_count=$(echo "$after_ids" | wc -w | tr -d ' ')
    new_count=${new_count:-0}

    if [[ "$removed" -eq 0 ]]; then
      echo "  ⚠️ No issues removed in fix cycle $cycle (0 of $issue_count fixed). Stopping."
      break
    else
      echo "  ✅ Fix cycle $cycle: $removed issues removed, $new_count remaining"
    fi

    issue_count=$new_count
  done
}

# ── Fix Visual Cycle (landing mode) ─────────────────────────────────────────
#
# Reads verification/report-visual.md (from verify-visual), applies CSS fixes
# via apeekkit.fix-visual, re-runs verify-visual. Max 2 iterations — visual fixes
# cascade quickly; beyond 2 usually indicates design-level mismatch requiring
# human intervention.

run_fix_visual_cycle() {
  local visual_report="$FEATURE_DIR/verification/report-visual.md"
  # FIX-037 (Pass 8): default bumped 2→3; project can override via MAX_FIX_VISUAL_CYCLES.
  # v3 apeek-landing post-mortem showed cycle 1 closed 12/19 findings but 7 remained
  # (1 HIGH + 4 MED + 2 LOW). Cycle 2 either made no progress or was skipped (no-op
  # commit). Extra cycle lets the agent take a fresh diagnostic pass on persistent
  # HIGH-severity drift. Convention matches MAX_FIX_CYCLES (code-verify counterpart).
  local max_cycles="${MAX_FIX_VISUAL_CYCLES:-3}"
  local cycle=0

  if [[ ! -f "$visual_report" ]]; then
    echo "  ℹ️  No verification/report-visual.md — skip fix-visual cycle"
    return 0
  fi

  # Visual issues regex: LAYOUT_BREAK, MOBILE_OVERFLOW, POSITIONING, etc.
  local visual_re='CRITICAL|HIGH|\| (CRIT|HIGH) \|'

  while [[ $cycle -lt $max_cycles ]]; do
    local issue_count
    issue_count=$( { grep -ciE "$visual_re" "$visual_report" 2>/dev/null || true; } | head -1)
    issue_count=${issue_count:-0}

    if [[ "$issue_count" -eq 0 ]]; then
      echo "  ✅ No CRITICAL/HIGH visual issues — skipping fix-visual cycle"
      return 0
    fi

    cycle=$((cycle + 1))
    echo ""
    echo "═══ PHASE_FIX_VISUAL (cycle $cycle/$max_cycles, $issue_count issues) ═══"

    if [[ "$DRY_RUN" == true ]]; then
      echo "  [DRY RUN] Would dispatch: fix-visual"
      return 0
    fi

    run_phase "fix-visual" "--feature-dir $FEATURE_DIR" "PHASE_FIX_VISUAL (cycle $cycle)" || {
      echo "  ⚠️ fix-visual dispatch failed — stopping"
      return 0
    }

    # Commit CSS fixes
    if [[ -z "${EPIC_CONTEXT:-}" ]]; then
      auto_commit "fix-visual-$cycle" "fix($(basename "$FEATURE_DIR")): visual corrections (cycle $cycle)"
    fi

    # Re-verify visual
    run_phase "verify-visual" "--feature-dir $FEATURE_DIR" "PHASE_FIX_VISUAL re-verify" || true

    local new_count
    new_count=$( { grep -ciE "$visual_re" "$visual_report" 2>/dev/null || true; } | head -1)
    new_count=${new_count:-0}

    echo "  Visual CRIT/HIGH: $issue_count → $new_count"

    if [[ "$new_count" -ge "$issue_count" ]]; then
      echo "  ⚠️ No progress in visual fix cycle — stopping (likely design-level issue)"
      break
    fi

    issue_count=$new_count
  done
}

# ── Task Marking (mechanical) ────────────────────────────────────────────────

mark_completed_tasks() {
  # Mechanically mark tasks [X] based on file existence on disk.
  # Agents skip this step due to attention decay — bash does it deterministically.
  local tasks_file="$FEATURE_DIR/tasks.md"
  [[ -f "$tasks_file" ]] || return 0

  local marked=0
  local total=0

  while IFS= read -r line; do
    total=$((total + 1))
    # Extract file path from task description (pattern: `path/to/file.ts`)
    local filepath
    filepath=$(echo "$line" | grep -oP '`[^`]+\.(ts|tsx|js|jsx|py|go|md)`' | head -1 | tr -d '`')

    if [[ -n "$filepath" ]]; then
      # Check if file exists (relative to repo root)
      if [[ -f "$REPO_ROOT/$filepath" ]] || [[ -f "$FEATURE_DIR/$filepath" ]]; then
        marked=$((marked + 1))
      fi
    fi
  done < <(grep '^\- \[ \]' "$tasks_file")

  if [[ $marked -gt 0 ]]; then
    # Batch mark: replace all [ ] with [X] for tasks whose files exist
    # Simple approach: mark ALL incomplete tasks if >80% files exist
    local pct=$((marked * 100 / (total > 0 ? total : 1)))
    if [[ $pct -ge 80 ]]; then
      sed -i 's/^\- \[ \]/- [X]/' "$tasks_file"
      echo "  ✅ Marked $total tasks [X] (${pct}% files exist on disk)"
    else
      echo "  ⚠️ Only ${pct}% task files found — not marking (need ≥80%)"
    fi
  fi
}

# ── State Update ─────────────────────────────────────────────────────────────

update_phase_log() {
  local phase="$1"
  local status="${2:-success}"

  if [[ ! -f "$FEATURE_DIR/orchestration.md" ]]; then
    return 0  # No orchestration file yet (created by specify)
  fi

  # Mark phase in pipeline progress
  sed -i "s/- \[ \] $phase/- [x] $phase/" "$FEATURE_DIR/orchestration.md" 2>/dev/null || true

  # Append to step log
  local timestamp
  timestamp=$(date -u +"%Y-%m-%dT%H:%M:%SZ")
  sed -i "/## Step Log/a - [x] $phase ($status, $timestamp)" "$FEATURE_DIR/orchestration.md" 2>/dev/null || true
}

# ── Main Loop ────────────────────────────────────────────────────────────────

main() {
  echo "╔══════════════════════════════════════════════╗"
  echo "║  apeek-kit orchestrate-headless (single-spec)   ║"
  echo "╚══════════════════════════════════════════════╝"
  echo ""
  echo "Feature: ${FEATURE_DESC:-$(basename "$FEATURE_DIR")}"
  local mode="FULL"
  if [[ "$LANDING" == true ]]; then mode="LANDING"
  elif [[ "$LITE" == true ]]; then mode="LITE"
  fi
  echo "Mode: $mode"
  echo "Resume: $RESUME"
  echo ""

  local current_phase
  current_phase=$(detect_current_phase)
  ROUTE=$(detect_route)

  echo "Starting from: $current_phase"
  echo "Route: $ROUTE"
  echo ""

  if [[ "$DRY_RUN" == true ]]; then
    echo "═══ DRY RUN — phases to execute ═══"
  fi

  # Phase loop
  local phase_started=false
  local _to_phase_done=false

  for phase in "${PHASES[@]}"; do
    # Skip phases before current
    if [[ "$phase_started" != true ]]; then
      if [[ "$phase" == "$current_phase" ]]; then
        phase_started=true
      else
        continue
      fi
    fi

    # Stop after --to phase
    if [[ -n "$TO_PHASE" && "$_to_phase_done" == true ]]; then
      echo "  ⏭️ Stopping after --to $TO_PHASE"
      break
    fi
    # Mark --to phase as done after it executes (checked on NEXT iteration)
    if [[ -n "$TO_PHASE" && "$phase" == "$TO_PHASE" ]]; then
      _to_phase_done=true
    fi

    # Phase: DONE
    if [[ "$phase" == "PHASE_DONE" ]]; then
      echo ""
      echo "═══ PHASE_DONE ═══"
      echo "✅ Pipeline complete!"
      update_phase_log "PHASE_DONE"
      break
    fi

    # Phase: INTAKE — universal pre-phase (FR-001, FR-017)
    if [[ "$phase" == "PHASE_INTAKE" ]]; then
      if [[ "$NO_INTAKE" == true ]]; then
        echo "  ⏭️ PHASE_INTAKE skipped (--no-intake / --lite)"
        update_phase_log "PHASE_INTAKE"
        continue
      fi

      echo ""
      echo "═══ PHASE_INTAKE (universal pre-phase) ═══"

      if [[ "$DRY_RUN" == true ]]; then
        echo "  [DRY RUN] Would dispatch: apeekkit.intake"
        update_phase_log "PHASE_INTAKE"
        continue
      fi

      # Build intake args
      local intake_args="$FEATURE_DESC"
      if [[ "$LANDING" == true ]]; then
        intake_args+=" --mode landing"
      fi
      for input_file in "${INPUT_FILES[@]}"; do
        intake_args+=" --input $input_file"
      done
      if [[ "$SKIP_OQ" == true ]]; then
        intake_args+=" --skip-oq"
      fi
      if [[ -n "$ANSWERS_FILE" ]]; then
        intake_args+=" --answers $ANSWERS_FILE"
      fi

      run_phase "intake" "$intake_args" "PHASE_INTAKE" || {
        echo "❌ BLOCKED at PHASE_INTAKE"
        update_phase_log "PHASE_INTAKE" "blocked"
        exit 1
      }
      # Phase gate: block on IntakeMdPresent + ExistingCodeBaselinePresent failures (B-002 fix).
      # NoUnansweredOQ is handled separately by dedicated OQ blocking logic below.
      if [[ "$DRY_RUN" != true ]]; then
        check_phase_gate "PHASE_INTAKE" || {
          echo "❌ PHASE_INTAKE gate failed"
          update_phase_log "PHASE_INTAKE" "gate_failed"
          exit 1
        }
      fi

      # OQ blocking logic (FR-010): after INTAKE, parse intake.md for unanswered HIGH OQs
      if [[ -f "$FEATURE_DIR/intake.md" && "$SKIP_OQ" != true ]]; then
        local oq_section
        oq_section=$(sed -n '/^## Open Questions/,/^## /p' "$FEATURE_DIR/intake.md" 2>/dev/null | head -200)
        local unanswered_high=0
        if [[ -n "$oq_section" ]]; then
          # Count HIGH severity OQs with unanswered marker (**Answer:** ?)
          unanswered_high=$(echo "$oq_section" | grep -B5 '^\*\*Answer:\*\* ?' | grep -c 'Severity: HIGH' 2>/dev/null || echo "0")
        fi

        # Apply --answers file if provided (FR-011)
        if [[ -n "$ANSWERS_FILE" && -f "$ANSWERS_FILE" && -f "$FEATURE_DIR/intake.md" ]]; then
          echo "  ↳ Merging answers from $ANSWERS_FILE into intake.md"
          # Simple YAML key merge: OQ-N: "answer text" → replace **Answer:** ? with **Answer:** answer text
          while IFS=': ' read -r key value; do
            if [[ "$key" =~ ^OQ-[0-9]+ && -n "$value" ]]; then
              # Find the OQ section and replace its Answer line
              local clean_value
              clean_value=$(echo "$value" | sed 's/^["'"'"']//;s/["'"'"']$//')
              # Escape sed special chars in replacement: \ → \\, & → \&, / → \/ (R-001 fix)
              clean_value=$(printf '%s\n' "$clean_value" | sed 's/[\\&/]/\\&/g')
              sed -i "/### $key:/,/^\*\*Answer:\*\*/ s/^\*\*Answer:\*\* ?/**Answer:** $clean_value/" "$FEATURE_DIR/intake.md" 2>/dev/null || true
            fi
          done < "$ANSWERS_FILE"
          # Re-check after merge
          oq_section=$(sed -n '/^## Open Questions/,/^## /p' "$FEATURE_DIR/intake.md" 2>/dev/null | head -200)
          unanswered_high=$(echo "$oq_section" | grep -B5 '^\*\*Answer:\*\* ?' | grep -c 'Severity: HIGH' 2>/dev/null || echo "0")
        fi

        if [[ "$unanswered_high" -gt 0 ]]; then
          echo ""
          echo "  ⚠️ $unanswered_high HIGH-severity OQ(s) require answers."
          echo "  → Edit $FEATURE_DIR/intake.md — replace '**Answer:** ?' with your answers"
          echo "  → Then re-run with --resume"
          echo ""
          update_phase_log "PHASE_INTAKE" "oq_blocked"
          exit 0
        fi
      fi

      update_phase_log "PHASE_INTAKE"

      # Update feature dir after intake if it was just created
      if [[ -z "$FEATURE_DIR" || ! -d "$FEATURE_DIR" ]]; then
        FEATURE_DIR=$(find_feature_dir_by_prefix "$REPO_ROOT" "$(get_current_branch)" 2>/dev/null || echo "")
      fi
      continue
    fi

    # Phase: UI — skip if BACKEND_ONLY
    if [[ "$phase" == "PHASE_UI" && "$ROUTE" == "BACKEND_ONLY" ]]; then
      echo "  ⏭️ PHASE_UI skipped (BACKEND_ONLY)"
      continue
    fi

    # Phase: UI — handle figma yield
    if [[ "$phase" == "PHASE_UI" && "$ROUTE" == "UI_WITH_FIGMA" ]]; then
      handle_yield ""
      update_phase_log "PHASE_UI"
      continue
    fi

    # Phase: UI — UI_NO_FIGMA: non-blocking (refactor specs may not need UI specs)
    if [[ "$phase" == "PHASE_UI" && "$ROUTE" == "UI_NO_FIGMA" ]]; then
      echo ""
      echo "═══ PHASE_UI: apeekkit.ui-plan ═══"
      if [[ "$DRY_RUN" == true ]]; then
        echo "  [DRY RUN] Would dispatch: claude -p apeekkit.ui-plan"
      else
        run_phase "ui-plan" "" "PHASE_UI (ui-plan)" || {
          echo "  ⚠️ UI plan failed — continuing without UI specs (non-blocking)"
        }
      fi
      update_phase_log "PHASE_UI"
      continue
    fi

    # Phase: UI — LANDING_PAGE: requires figma-extract artifacts (generated by PHASE_FIGMA_EXTRACT).
    # ui-plan reads figma-extract/ to build ui/*.md specs. Blocking (landing cannot skip UI specs).
    if [[ "$phase" == "PHASE_UI" && "$ROUTE" == "LANDING_PAGE" ]]; then
      echo ""
      echo "═══ PHASE_UI: apeekkit.ui-plan (landing) ═══"
      if [[ "$DRY_RUN" == true ]]; then
        echo "  [DRY RUN] Would dispatch: claude -p apeekkit.ui-plan"
      else
        # Sanity check: figma-extract must exist from prior PHASE_FIGMA_EXTRACT
        # (skipped in dry-run — artifacts aren't materialized)
        if [[ ! -f "$FEATURE_DIR/figma-extract/_index.md" ]]; then
          echo "❌ BLOCKED — PHASE_UI (landing) requires figma-extract/_index.md (did PHASE_FIGMA_EXTRACT succeed?)"
          update_phase_log "$phase" "blocked"
          exit 1
        fi
        # Sanity check: plan.md must exist (FIX-024: generated by PHASE_PLAN_LITE)
        if [[ ! -f "$FEATURE_DIR/plan.md" ]]; then
          echo "❌ BLOCKED — PHASE_UI (landing) requires plan.md (did PHASE_PLAN_LITE succeed?)"
          update_phase_log "$phase" "blocked"
          exit 1
        fi
        run_phase_with_gate "ui-plan" "" "PHASE_UI (ui-plan, landing)" "PHASE_UI" || {
          echo "❌ BLOCKED — ui-plan failed for landing (contract retry exhausted)"
          update_phase_log "$phase" "blocked_contract"
          exit 1
        }
      fi
      update_phase_log "PHASE_UI"
      continue
    fi

    # Phase: FLOW_ANALYSIS — user flow completeness check
    if [[ "$phase" == "PHASE_FLOW_ANALYSIS" ]]; then
      if [[ "$NO_FLOW_ANALYSIS" != true ]]; then
        echo ""
        echo "═══ PHASE_FLOW_ANALYSIS (user flow completeness) ═══"
        if [[ "$DRY_RUN" == true ]]; then
          echo "  [DRY RUN] Would dispatch: flow-analysis --questions"
        else
          run_phase "flow-analysis" "--questions" "PHASE_FLOW_ANALYSIS" || true
          # FIX-027 Pass 3 — FULL pipeline gate (warn-only to preserve backward compat on existing projects)
          check_phase_gate "PHASE_FLOW_ANALYSIS" || true
        fi
      else
        echo "  ⏭️ PHASE_FLOW_ANALYSIS skipped (--lite / --no-flow-analysis)"
      fi
      update_phase_log "PHASE_FLOW_ANALYSIS"
      continue
    fi

    # Phase: TASKS_REVIEW — blind reverse-engineering
    if [[ "$phase" == "PHASE_TASKS_REVIEW" ]]; then
      if [[ "$NO_REVIEW" != true ]]; then
        echo ""
        echo "═══ PHASE_TASKS_REVIEW (blind reconstruction) ═══"
        if [[ "$DRY_RUN" == true ]]; then
          echo "  [DRY RUN] Would dispatch: tasks-review"
        else
          run_phase "tasks-review" "" "PHASE_TASKS_REVIEW" || true
          # FIX-027 Pass 3 — warn-only gate (FULL pipeline)
          check_phase_gate "PHASE_TASKS_REVIEW" || true
          # Check if patches recommended
          local review_file="$FEATURE_DIR/verification/tasks-review.md"
          if [[ -f "$review_file" ]]; then
            local lost
            lost=$(grep -c "HIGH" "$review_file" 2>/dev/null || echo "0")
            if [[ "$lost" -gt 0 ]]; then
              echo "  ⚠️ Tasks review found $lost HIGH gaps — applying patches..."
              # Re-dispatch tasks with review feedback to patch gaps
              local patch_context="Apply these patches from tasks-review to tasks.md:\n\n"
              patch_context+=$(sed -n '/## Recommended Task Patches/,/## Summary/p' "$review_file" 2>/dev/null || echo "No patches section found")
              PATCH_CONTEXT="$patch_context" run_phase "tasks" "Apply patches from tasks-review. Read $review_file for gap details." "PHASE_TASKS (patching)" || {
                echo "  ⚠️ Task patching failed — continuing with original tasks"
              }
            else
              echo "  ✅ Tasks review: no HIGH gaps found"
            fi
          fi
        fi
      else
        echo "  ⏭️ PHASE_TASKS_REVIEW skipped (--lite / --no-review)"
      fi
      update_phase_log "PHASE_TASKS_REVIEW"
      continue
    fi

    # Phase: VERIFY — modular dispatch
    if [[ "$phase" == "PHASE_VERIFY" ]]; then
      run_verify
      # FIX-027 Pass 3 — warn-only gate (FULL pipeline)
      [[ "$DRY_RUN" != true ]] && { check_phase_gate "PHASE_VERIFY" || true; }
      update_phase_log "PHASE_VERIFY"
      continue
    fi

    # Phase: AUDIT — deep semantic check
    if [[ "$phase" == "PHASE_AUDIT" ]]; then
      if [[ "$NO_AUDIT" != true ]]; then
        echo ""
        echo "═══ PHASE_AUDIT (deep semantic) ═══"
        if [[ "$DRY_RUN" == true ]]; then
          echo "  [DRY RUN] Would dispatch: audit-spec"
        else
          run_phase "audit-spec" "" "PHASE_AUDIT" || true  # non-blocking
          # FIX-027 Pass 3 — warn-only gate (FULL pipeline)
          check_phase_gate "PHASE_AUDIT" || true
          # Merge audit report
          local report_dir="$FEATURE_DIR/verification"
          if [[ -f "$report_dir/report-audit.md" ]]; then
            echo "" >> "$report_dir/report.md"
            cat "$report_dir/report-audit.md" >> "$report_dir/report.md"
            echo "  ✅ Merged audit → verification/report.md"
          fi
        fi
      else
        echo "  ⏭️ PHASE_AUDIT skipped (--lite / --no-audit)"
      fi
      update_phase_log "PHASE_AUDIT"
      continue
    fi

    # Phase: FIX — focused review (after audit) + fix cycle
    if [[ "$phase" == "PHASE_FIX" ]]; then
      # Focused review runs here (after audit) so Pass 11 can arbitrate audit findings
      run_focused_review
      run_fix_cycle
      # FIX-027 Pass 3 — warn-only gate (FULL pipeline)
      [[ "$DRY_RUN" != true ]] && { check_phase_gate "PHASE_FIX" || true; }

      # Phase C.2 — regenerate receipt + commit gate after fix cycle (single-spec mode).
      # Note: historically auto_commit "fix" lived in the post-dispatch block below,
      # but this handler's `continue` made it dead code. Moved here so fix cycle
      # actually produces a commit (or blocks it when CRITICAL remains).
      if [[ -z "${EPIC_CONTEXT:-}" && "$DRY_RUN" != true ]]; then
        if [[ -f "$SCRIPT_DIR/generate-receipt.sh" ]]; then
          bash "$SCRIPT_DIR/generate-receipt.sh" --feature-dir "$FEATURE_DIR" 2>&1 \
            | sed 's/^/  [receipt] /' || echo "  ⚠ generate-receipt failed (non-fatal)"
        fi
        local fix_receipt="$FEATURE_DIR/verification/execution-receipt.json"
        local fix_gate_ok=true
        if [[ -f "$fix_receipt" ]]; then
          if ! bash "$SCRIPT_DIR/validate-receipt.sh" \
               --receipt "$fix_receipt" --commit-gate 2>&1 \
               | sed 's/^/  [receipt-gate] /'; then
            fix_gate_ok=false
          fi
        fi
        if $fix_gate_ok; then
          auto_commit "fix" "fix($(basename "$FEATURE_DIR")): apply verify/audit findings"
        else
          echo "  ⛔ Commit gate blocked after fix: CRITICAL issues remain unclosed — manual review required"
        fi
      fi
      update_phase_log "PHASE_FIX"
      continue
    fi

    # ── LANDING mode phases ────────────────────────────────────────────

    # Phase: PLAN_LITE — auto-generate plan.md from figma-extract + constitution
    # (FIX-024: pure bash, no LLM — plan for landing is a mechanical derivation)
    if [[ "$phase" == "PHASE_PLAN_LITE" ]]; then
      echo ""
      echo "═══ PHASE_PLAN_LITE (landing, bash) ═══"
      if [[ "$DRY_RUN" == true ]]; then
        echo "  [DRY RUN] Would run: generate-plan-lite.sh --feature-dir $FEATURE_DIR"
      else
        bash "$SCRIPT_DIR/generate-plan-lite.sh" --feature-dir "$FEATURE_DIR" || {
          echo "❌ BLOCKED — generate-plan-lite.sh failed"
          update_phase_log "$phase" "blocked"
          exit 1
        }
        check_phase_gate "PHASE_PLAN_LITE" || {
          echo "❌ BLOCKED — PHASE_PLAN_LITE gate failed (check generate-plan-lite.sh output)"
          update_phase_log "$phase" "blocked_contract"
          exit 1
        }
      fi
      update_phase_log "PHASE_PLAN_LITE"
      continue
    fi

    # Phase: TASKS_LITE — auto-generate tasks.md from ui/*.md
    # (FIX-024: pure bash, no LLM — tasks for landing are 1-to-1 mapping from ui files)
    if [[ "$phase" == "PHASE_TASKS_LITE" ]]; then
      echo ""
      echo "═══ PHASE_TASKS_LITE (landing, bash) ═══"
      if [[ "$DRY_RUN" == true ]]; then
        echo "  [DRY RUN] Would run: generate-tasks-lite.sh --feature-dir $FEATURE_DIR"
      else
        bash "$SCRIPT_DIR/generate-tasks-lite.sh" --feature-dir "$FEATURE_DIR" || {
          echo "❌ BLOCKED — generate-tasks-lite.sh failed"
          update_phase_log "$phase" "blocked"
          exit 1
        }
        check_phase_gate "PHASE_TASKS_LITE" || {
          echo "❌ BLOCKED — PHASE_TASKS_LITE gate failed"
          update_phase_log "$phase" "blocked_contract"
          exit 1
        }
      fi
      update_phase_log "PHASE_TASKS_LITE"
      continue
    fi

    # Phase: FIGMA_EXTRACT — extract Figma design per section
    if [[ "$phase" == "PHASE_FIGMA_EXTRACT" ]]; then
      echo ""
      echo "═══ PHASE_FIGMA_EXTRACT (landing) ═══"
      if [[ "$DRY_RUN" == true ]]; then
        echo "  [DRY RUN] Would dispatch: figma-extract"
      else
        # Pass every spec.md line that contains a figma URL as-is — figma-extract
        # Step 1 parses `URL — description` lines out of $ARGUMENTS. Passing whole
        # lines (not just URLs) preserves section descriptions so inventory gets
        # meaningful section_name values instead of "Section_{N}".
        local figma_lines
        figma_lines=$(grep -E 'https?://(www\.)?figma\.com/(design|file|board|make)/' "$FEATURE_DIR/spec.md" 2>/dev/null || echo "")
        if [[ -z "$figma_lines" ]]; then
          echo "❌ BLOCKED — no Figma URLs found in $FEATURE_DIR/spec.md"
          echo "   Landing mode requires at least one https://figma.com/... URL per section in spec.md"
          echo "   Recommended format (one per line): '- https://www.figma.com/design/KEY/Name?node-id=X-Y — SectionName'"
          update_phase_log "$phase" "blocked"
          exit 1
        fi
        local url_count
        url_count=$(echo "$figma_lines" | wc -l)
        echo "  ↳ Found $url_count Figma URL line(s) in spec.md"
        local extract_args="$figma_lines"$'\n'"--feature-dir $FEATURE_DIR"
        run_phase_with_gate "figma-extract" "$extract_args" "PHASE_FIGMA_EXTRACT" "PHASE_FIGMA_EXTRACT" || {
          echo "❌ BLOCKED — figma-extract required for landing mode (contract retry exhausted)"
          update_phase_log "$phase" "blocked_contract"
          exit 1
        }
      fi
      update_phase_log "PHASE_FIGMA_EXTRACT"
      continue
    fi

    # Phase: ASSET_DOWNLOAD — FIX-028 Pass 4.
    # Downloads Figma assets to public/images/<section>/<name>.<ext> and rewrites
    # _index.md Asset Mapping with concrete paths. Without this, implement-ui
    # has nothing to connect and resorts to inventing getAbbreviation() /
    # placeholder-text fallbacks (root cause of V003/V014/V017/V018/V023 regressions).
    if [[ "$phase" == "PHASE_ASSET_DOWNLOAD" ]]; then
      echo ""
      echo "═══ PHASE_ASSET_DOWNLOAD (landing, Figma MCP) ═══"
      if [[ "$DRY_RUN" == true ]]; then
        echo "  [DRY RUN] Would dispatch: asset-download"
      else
        run_phase_with_gate "asset-download" "--feature-dir $FEATURE_DIR" "PHASE_ASSET_DOWNLOAD" "PHASE_ASSET_DOWNLOAD" || {
          echo "❌ BLOCKED — asset-download required for landing (contract retry exhausted)"
          update_phase_log "$phase" "blocked_contract"
          exit 1
        }
      fi
      update_phase_log "PHASE_ASSET_DOWNLOAD"
      continue
    fi

    # Phase: IMPLEMENT_UI — landing implement (CSS/Tailwind from figma-extract + ui/*.md)
    if [[ "$phase" == "PHASE_IMPLEMENT_UI" ]]; then
      echo ""
      echo "═══ PHASE_IMPLEMENT_UI (landing) ═══"
      if [[ "$DRY_RUN" == true ]]; then
        echo "  [DRY RUN] Would dispatch: implement-ui"
      else
        run_phase_with_gate "implement-ui" "--feature-dir $FEATURE_DIR" "PHASE_IMPLEMENT_UI" "PHASE_IMPLEMENT_UI" || {
          echo "❌ BLOCKED — implement-ui failed (contract retry exhausted)"
          update_phase_log "$phase" "blocked_contract"
          exit 1
        }
        # Auto-commit after implement (single-spec only)
        if [[ -z "${EPIC_CONTEXT:-}" ]]; then
          auto_commit "implement-ui" "feat($(basename "$FEATURE_DIR")): landing implementation"
        fi
      fi
      update_phase_log "PHASE_IMPLEMENT_UI"
      continue
    fi

    # Phase: VERIFY_VISUAL — Playwright + Figma MCP visual diff
    if [[ "$phase" == "PHASE_VERIFY_VISUAL" ]]; then
      if [[ "$NO_VISUAL" == true ]]; then
        echo "  ⏭️ PHASE_VERIFY_VISUAL skipped (--no-visual)"
        update_phase_log "PHASE_VERIFY_VISUAL"
        continue
      fi
      echo ""
      echo "═══ PHASE_VERIFY_VISUAL (Playwright + Figma MCP) ═══"
      if [[ "$DRY_RUN" == true ]]; then
        echo "  [DRY RUN] Would dispatch: verify-visual"
      else
        run_phase "verify-visual" "--feature-dir $FEATURE_DIR" "PHASE_VERIFY_VISUAL" || true  # agent itself is non-blocking (findings are expected)
        # FIX-028 hotfix (Pass 4 audit): gate was dead — YAML declared VisualReportPresent as block
        # but runner never invoked check_phase_gate. Without this, pipeline COMPLETE even when
        # verify-visual silently skipped (as in apeek-landing v2 run → CTA overflow not caught).
        check_phase_gate "PHASE_VERIFY_VISUAL" || {
          echo "❌ BLOCKED — PHASE_VERIFY_VISUAL contract violated (likely no report-visual.md — agent skipped visual check)"
          update_phase_log "$phase" "blocked_contract"
          exit 1
        }
      fi
      update_phase_log "PHASE_VERIFY_VISUAL"
      continue
    fi

    # Phase: FIX_VISUAL — apply CSS corrections, max 2 cycles
    if [[ "$phase" == "PHASE_FIX_VISUAL" ]]; then
      if [[ "$NO_VISUAL" == true ]]; then
        echo "  ⏭️ PHASE_FIX_VISUAL skipped (--no-visual)"
        update_phase_log "PHASE_FIX_VISUAL"
        continue
      fi
      run_fix_visual_cycle
      # FIX-028 hotfix (Pass 4 audit): contract gate for NoCriticalRemainingVisual was dead.
      # run_fix_visual_cycle has internal grep but not enforced by contract validator.
      [[ "$DRY_RUN" != true ]] && {
        check_phase_gate "PHASE_FIX_VISUAL" || {
          echo "❌ BLOCKED — PHASE_FIX_VISUAL contract violated (CRITICAL findings remain after fix cycle)"
          update_phase_log "$phase" "blocked_contract"
          exit 1
        }
      }
      update_phase_log "PHASE_FIX_VISUAL"
      continue
    fi

    # Standard phase dispatch
    local agent
    agent=$(phase_agent "$phase")
    if [[ -z "$agent" ]]; then
      echo "  ⚠️ No agent for $phase — skipping"
      continue
    fi

    local args=""
    if [[ "$phase" == "PHASE_SPECIFY" ]]; then
      args="$FEATURE_DESC"
    fi

    run_phase "$agent" "$args" "$phase" || {
      echo ""
      echo "❌ BLOCKED at $phase"
      update_phase_log "$phase" "blocked"
      exit 1
    }
    # FIX-027 Pass 3 — warn-only gate for all Standard-dispatch phases (SPECIFY/PLAN/TASKS/IMPLEMENT in FULL mode)
    # Non-blocking to preserve compat with existing projects not yet contract-aware.
    [[ "$DRY_RUN" != true ]] && { check_phase_gate "$phase" || true; }

    # After implement: mechanically mark tasks [X] + auto-commit (single-spec mode only)
    if [[ "$phase" == "PHASE_IMPLEMENT" ]]; then
      mark_completed_tasks

      # In epic mode, the epic runner handles commits via run_integrate.
      # In single-spec mode, we commit here so changes are preserved even if
      # verify/audit/fix-cycle fails later.
      if [[ -z "${EPIC_CONTEXT:-}" && "$DRY_RUN" != true ]]; then
        auto_commit "implement" "feat($(basename "$FEATURE_DIR")): implementation complete"
      fi
    fi

    # After fix: commit fixes separately (single-spec mode only)
    if [[ "$phase" == "PHASE_FIX" && -z "${EPIC_CONTEXT:-}" && "$DRY_RUN" != true ]]; then
      auto_commit "fix" "fix($(basename "$FEATURE_DIR")): apply verify/audit findings"
    fi

    # Update feature dir after specify (it creates the dir)
    if [[ "$phase" == "PHASE_SPECIFY" && -z "$FEATURE_DIR" ]]; then
      FEATURE_DIR=$(find_feature_dir_by_prefix "$REPO_ROOT" "$(get_current_branch)" 2>/dev/null || echo "")
      if [[ -z "$FEATURE_DIR" ]]; then
        echo "ERROR: Feature directory not created after PHASE_SPECIFY" >&2
        exit 1
      fi
      ROUTE=$(detect_route)
      echo "  Feature Dir: $FEATURE_DIR"
      echo "  Route: $ROUTE"
    fi

    update_phase_log "$phase"
  done

  echo ""
  echo "╔══════════════════════════════════════════════╗"
  echo "║  Pipeline finished                           ║"
  echo "╚══════════════════════════════════════════════╝"
}

main
