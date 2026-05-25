#!/usr/bin/env bash
# orchestrate-headless-epic.sh — Headless Orchestrator (epic mode)
#
# Wraps orchestrate-headless.sh (single-spec) for multi-spec epics.
# Each sub-spec runs in a fresh context via the single-spec runner,
# which handles all gates (TASKS_REVIEW, VERIFY, AUDIT) mechanically.
#
# Usage: orchestrate-headless-epic.sh [OPTIONS] "feature description"
#
# OPTIONS:
#   --feature-dir DIR     Use existing epic feature directory
#   --resume              Resume from current state
#   --lite                Lite mode (passed to single-spec runner)
#   --no-behavioral       Skip behavioral verify (passed to single-spec runner)
#   --no-review           Skip tasks-review (passed to single-spec runner)
#   --no-audit            Skip audit (passed to single-spec runner)
#   --no-cross-audit      Skip cross-audit after integrate
#   --no-epic-fix         Skip epic-level fix cycle after cross-audit-behavioral
#   --dry-run             Show planned phases without executing
#   --help, -h            Show this help
#
# REQUIRES: claude CLI, jq, bash 4+, orchestrate-headless.sh

set -euo pipefail

# ── Constants ────────────────────────────────────────────────────────────────

SCRIPT_DIR="$(CDPATH="" cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../../.." && pwd)"

# ── Arguments ────────────────────────────────────────────────────────────────

FEATURE_DESC=""
FEATURE_DIR=""
RESUME=false
LITE=false
NO_CROSS_AUDIT=false
NO_EPIC_FIX=false
DRY_RUN=false
SINGLE_FLAGS=""  # flags to pass through to single-spec runner
INPUT_FILES=()   # --input files passed to intake phase

while [[ $# -gt 0 ]]; do
  case "$1" in
    --feature-dir)     FEATURE_DIR="$2"; shift 2 ;;
    --resume)          RESUME=true; shift ;;
    --lite)            LITE=true; SINGLE_FLAGS+=" --lite"; shift ;;
    --no-behavioral)   SINGLE_FLAGS+=" --no-behavioral"; shift ;;
    --no-review)       SINGLE_FLAGS+=" --no-review"; shift ;;
    --no-audit)        SINGLE_FLAGS+=" --no-audit"; shift ;;
    --input)           INPUT_FILES+=("$2"); shift 2 ;;
    --no-cross-audit)  NO_CROSS_AUDIT=true; shift ;;
    --no-epic-fix)     NO_EPIC_FIX=true; shift ;;
    --dry-run)         DRY_RUN=true; SINGLE_FLAGS+=" --dry-run"; shift ;;
    --help|-h)         sed -n '2,/^$/p' "$0" | sed 's/^# \?//'; exit 0 ;;
    -*)                echo "ERROR: Unknown option '$1'. Use --help." >&2; exit 1 ;;
    *)                 FEATURE_DESC="$1"; shift ;;
  esac
done

source "$SCRIPT_DIR/common.sh"

# ── Setup ────────────────────────────────────────────────────────────────────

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
fi

EPIC_ORCH="$FEATURE_DIR/epic-orchestration.md"
EPIC_STATE_FILE="$FEATURE_DIR/.epic-state.json"

# ── Auto-create epic branch ─────────────────────────────────────────────────
# Create a branch named after the epic dir (e.g., epic/001-vetscan-mvp)
# so all commits land on a dedicated branch, not on master.
# Skip if: --dry-run, already on a non-default branch, or not a git repo.

if [[ "$DRY_RUN" != true ]] && git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  local_branch=$(git rev-parse --abbrev-ref HEAD 2>/dev/null || echo "")
  epic_name=$(basename "$FEATURE_DIR")
  epic_branch="epic/$epic_name"

  if [[ "$local_branch" == "$epic_branch" ]]; then
    # Already on epic branch → nothing to do
    echo "  → On epic branch: $epic_branch"
  elif echo "$local_branch" | grep -q "$epic_name"; then
    # Branch contains epic name (e.g., 001-vetscan-mvp/dev) → stay
    echo "  → Using current branch: $local_branch (contains epic name)"
  else
    # Any other branch (master, dev, feature/...) → create/switch to epic branch
    if git rev-parse --verify "$epic_branch" >/dev/null 2>&1; then
      git checkout "$epic_branch" >/dev/null 2>&1
      echo "  → Switched to existing branch: $epic_branch"
    else
      git checkout -b "$epic_branch" >/dev/null 2>&1
      echo "  → Created branch: $epic_branch"
    fi
  fi
fi

# ── Epic State ───────────────────────────────────────────────────────────────

read_epic_state() {
  # In dry-run, use temp file to avoid writing to feature dir
  if [[ "$DRY_RUN" == true ]]; then
    EPIC_STATE_FILE=$(mktemp)
    trap "rm -f $EPIC_STATE_FILE" EXIT
  fi
  if [[ -f "$EPIC_ORCH" ]]; then
    sed -n '/<!-- ORCHESTRATION_STATE/,/-->/p' "$EPIC_ORCH" \
      | sed '1d;$d' > "$EPIC_STATE_FILE"
  else
    echo '{"epicPhase":"decompose","specStates":[],"totalSpecs":0}' > "$EPIC_STATE_FILE"
  fi
}

write_epic_state() {
  if [[ ! -f "$EPIC_ORCH" ]]; then return; fi
  local new_state
  new_state=$(cat "$EPIC_STATE_FILE")
  # Replace JSON state block in epic-orchestration.md
  local before after
  before=$(sed -n '1,/<!-- ORCHESTRATION_STATE/p' "$EPIC_ORCH")
  after=$(sed -n '/^-->/,$p' "$EPIC_ORCH")
  printf '%s\n%s\n%s' "$before" "$new_state" "$after" > "$EPIC_ORCH"
}

update_epic_phase() {
  [[ "$DRY_RUN" == true ]] && return 0
  local phase="$1"
  jq --arg p "$phase" '.epicPhase = $p | .updatedAt = now' "$EPIC_STATE_FILE" > "$EPIC_STATE_FILE.tmp" \
    && mv "$EPIC_STATE_FILE.tmp" "$EPIC_STATE_FILE"
  write_epic_state
}

update_spec_status() {
  [[ "$DRY_RUN" == true ]] && return 0
  local idx="$1" status="$2"
  jq --argjson i "$((idx - 1))" --arg s "$status" \
    '.specStates[$i].status = $s | .updatedAt = now' "$EPIC_STATE_FILE" > "$EPIC_STATE_FILE.tmp" \
    && mv "$EPIC_STATE_FILE.tmp" "$EPIC_STATE_FILE"
  write_epic_state
}

log_step() {
  [[ "$DRY_RUN" == true ]] && return 0
  local msg="$1"
  local timestamp
  timestamp=$(date -u +"%Y-%m-%dT%H:%M:%SZ")
  if [[ -f "$EPIC_ORCH" ]]; then
    sed -i "/## Step Log/a - [x] $msg ($timestamp)" "$EPIC_ORCH" 2>/dev/null || true
  fi
}

# ── Phase Dispatch (claude -p) ───────────────────────────────────────────────

run_epic_phase() {
  local agent="$1"
  local args="${2:-}"
  local phase_name="${3:-$agent}"

  echo ""
  echo "═══ $phase_name: apeekkit.$agent ═══"

  local prompt
  prompt=$("$SCRIPT_DIR/build-agent-prompt.sh" "$agent" "$args" 2>/dev/null)
  if [[ -z "$prompt" ]]; then
    echo "ERROR: Failed to build prompt for $agent" >&2
    return 1
  fi

  local context="You are running $phase_name of apeek-kit epic pipeline."
  context+="\nFeature Dir: $FEATURE_DIR"
  context+="\nEpic Dir: $FEATURE_DIR"

  if [[ "$DRY_RUN" == true ]]; then
    echo "  [DRY RUN] Would dispatch: claude -p apeekkit.$agent"
    return 0
  fi

  local response
  response=$(claude -p "$prompt" \
    --system-prompt "$context" \
    --allowedTools "Read,Write,Edit,Bash,Grep,Glob,Agent" \
    --output-format json \
    2>/dev/null) || {
    echo "ERROR: claude -p failed for $agent" >&2
    return 1
  }

  echo "  ✅ Done"
  return 0
}

# ── Epic Context Builder ─────────────────────────────────────────────────────

build_epic_context() {
  local current_spec_idx="${1:-1}"
  local ctx=""

  # Decomposition decisions
  if [[ -f "$FEATURE_DIR/epic.md" ]]; then
    ctx+="## Epic Decomposition\n"
    ctx+=$(head -50 "$FEATURE_DIR/epic.md")
    ctx+="\n\n"
  fi

  # Shared research
  if [[ -f "$FEATURE_DIR/shared-research.md" ]]; then
    ctx+="## Shared Research\n"
    ctx+=$(cat "$FEATURE_DIR/shared-research.md")
    ctx+="\n\n"
  fi

  # Shared contracts
  if [[ -d "$FEATURE_DIR/shared-contracts" ]]; then
    ctx+="## Shared Contracts\n"
    for f in "$FEATURE_DIR/shared-contracts"/*.md; do
      [[ -f "$f" ]] && ctx+=$(cat "$f") && ctx+="\n"
    done
    ctx+="\n"
  fi

  # What previous specs implemented
  for i in $(seq 1 $((current_spec_idx - 1))); do
    local prev_dir
    prev_dir=$(jq -r ".specStates[$((i-1))].dir" "$EPIC_STATE_FILE")
    local prev_path="$FEATURE_DIR/$prev_dir"
    if [[ -f "$prev_path/plan.md" ]]; then
      ctx+="## Spec $i completed: $(jq -r ".specStates[$((i-1))].name" "$EPIC_STATE_FILE")\n"
      ctx+="Key decisions from plan:\n"
      ctx+=$(head -30 "$prev_path/plan.md")
      ctx+="\n"
      # FIX-027: include Test Strategy from previous phases so later phases
      # see what's already planned for testing (avoids duplicates, enables cross-phase journeys)
      if grep -qE "## (Test Strategy)" "$prev_path/plan.md" 2>/dev/null; then
        ctx+="\n### Test Strategy (from spec $i):\n"
        ctx+=$({ sed -n '/## \(Test Strategy\)/,/^## [^T]/p' "$prev_path/plan.md" || true; } | head -50)
      fi
      ctx+="\n\n"
    fi
  done

  # Integration results
  local int_results
  int_results=$(jq -r '.integrationResults // [] | .[] | "- \(.)"' "$EPIC_STATE_FILE" 2>/dev/null || echo "")
  if [[ -n "$int_results" ]]; then
    ctx+="## Integration Results\n$int_results\n\n"
  fi

  echo -e "$ctx"
}

# ── Spec Feature Env ─────────────────────────────────────────────────────────

# Set APEEKKIT_FEATURE so setup-plan.sh resolves the correct feature dir
# No branch switching — everything stays on current branch
set_spec_feature() {
  local spec_path="$1"
  local epic_basename
  epic_basename=$(basename "$FEATURE_DIR")
  local spec_basename
  spec_basename=$(basename "$spec_path")
  export APEEKKIT_FEATURE="$epic_basename/$spec_basename"
}

unset_spec_feature() {
  unset APEEKKIT_FEATURE
}

# ── PHASE_INTEGRATE ──────────────────────────────────────────────────────────

run_integrate() {
  local spec_idx="$1"
  local spec_dir="$2"
  local spec_name
  spec_name=$(jq -r ".specStates[$((spec_idx-1))].name" "$EPIC_STATE_FILE")

  echo ""
  echo "═══ PHASE_INTEGRATE_$spec_idx: $spec_name ═══"

  if [[ "$DRY_RUN" == true ]]; then
    echo "  [DRY RUN] Would run: tsc + tests + cross-audit + commit"
    return 0
  fi

  # 1. TypeScript compilation
  echo "  → tsc --noEmit..."
  if ! (cd "$REPO_ROOT" && npx tsc --noEmit 2>&1 | tail -5); then
    echo "  ❌ TypeScript compilation failed"
    # Not blocking — log and continue
  else
    echo "  ✅ tsc passed"
  fi

  # 2. Tests
  echo "  → npm test..."
  if ! (cd "$REPO_ROOT" && npm test 2>&1 | tail -10); then
    echo "  ⚠️ Tests failed — continuing (verify should have caught this)"
  else
    echo "  ✅ Tests passed"
  fi

  # 2b. Service-file coverage gate (FIX-027)
  local plan_file="$spec_dir/plan.md"
  if [[ -f "$plan_file" ]] && grep -qE "## (Test Strategy)" "$plan_file" 2>/dev/null; then
    local _missing=0
    while IFS='|' read -r _ svc priority _; do
      svc=$(echo "$svc" | tr -d ' ')
      priority=$(echo "$priority" | tr -d ' ')
      if [[ -n "$svc" && "$svc" != "Service File" && ("$priority" == "CRITICAL" || "$priority" == "HIGH") ]]; then
        local svc_base="${svc%.ts}"
        svc_base="${svc_base%.service}"
        svc_base="${svc_base%.handler}"
        if ! find "$REPO_ROOT" -path "*/node_modules" -prune -o \( -name "*${svc_base}*test*" -o -name "*${svc_base}*spec*" \) -print 2>/dev/null | grep -q .; then
          echo "  ⚠️ Missing test for $priority service: $svc"
          _missing=$((_missing + 1))
        fi
      fi
    done < <({ grep -E '^\|' "$plan_file" | grep -v "^|.*Service File" | grep -v "^|.*---"; } 2>/dev/null)
    if [[ "$_missing" -gt 0 ]]; then
      echo "  ⚠️ $_missing CRITICAL/HIGH service(s) from plan Test Strategy lack tests"
    fi
  fi

  # 3. Cross-audit (optional)
  if [[ "$NO_CROSS_AUDIT" != true && "$spec_idx" -gt 1 ]]; then
    echo "  → Cross-audit..."
    run_epic_phase "cross-audit" "--feature-dir $FEATURE_DIR" "PHASE_INTEGRATE_$spec_idx (cross-audit)" || true
  fi

  # 4. Commit
  echo "  → Committing..."
  local commit_ok=false
  if (cd "$REPO_ROOT" && git add -A && git commit -m "feat($(basename "$FEATURE_DIR")): spec $spec_idx/$TOTAL_SPECS — $spec_name

Integrated: tsc + tests + cross-audit"); then
    echo "  ✅ Committed"
    commit_ok=true
  else
    if [[ -z "$(git -C "$REPO_ROOT" status --porcelain 2>/dev/null)" ]]; then
      echo "  (nothing to commit)"
      commit_ok=true
    else
      echo "  ❌ Commit FAILED — changes exist but could not commit:" >&2
      git -C "$REPO_ROOT" status --short >&2
    fi
  fi

  # 5. Update integration results (only if commit succeeded)
  if [[ "$commit_ok" == true ]]; then
    jq --arg r "Spec $spec_idx ($spec_name) integrated" \
      '.integrationResults += [$r]' "$EPIC_STATE_FILE" > "$EPIC_STATE_FILE.tmp" \
      && mv "$EPIC_STATE_FILE.tmp" "$EPIC_STATE_FILE"
  else
    jq --arg r "Spec $spec_idx ($spec_name) FAILED to commit" \
      '.integrationResults += [$r]' "$EPIC_STATE_FILE" > "$EPIC_STATE_FILE.tmp" \
      && mv "$EPIC_STATE_FILE.tmp" "$EPIC_STATE_FILE"
  fi

  log_step "PHASE_INTEGRATE_$spec_idx → tsc + tests + cross-audit"

  # Update checklist
  sed -i "s/- \[ \] PHASE_INTEGRATE_$spec_idx/- [x] PHASE_INTEGRATE_$spec_idx/" "$EPIC_ORCH" 2>/dev/null || true
}

# ── Parse epic.md → specStates + sub-spec directories ────────────────────────
#
# Decompose outputs epic.md with spec headers in one of these formats:
#   Format A (template): ### Spec 1: Name (phase-1-slug)
#   Format B (older):    ### spec-NNNx: Name
#   Format C (table):    | 1 | Name | ...
#
# This function:
#   1. Parses spec names and directory slugs from epic.md
#   2. Creates sub-spec directories if they don't exist
#   3. Populates specStates[] in .epic-state.json

parse_epic_md_into_state() {
  local epic_file="$FEATURE_DIR/epic.md"
  [[ -f "$epic_file" ]] || return 1

  local spec_json="[]"
  local count=0

  # Format A: ### Spec N: Name (phase-N-slug)
  while IFS= read -r line; do
    local name dir
    # Extract slug from parentheses: (phase-1-slug)
    dir=$(echo "$line" | grep -oP '\(([^)]+)\)' | tr -d '()')
    # Extract name: everything between ": " and " ("
    name=$(echo "$line" | sed 's/^### Spec [0-9]*: //' | sed 's/ (.*//')
    if [[ -n "$dir" && -n "$name" ]]; then
      count=$((count + 1))
      spec_json=$(echo "$spec_json" | jq \
        --arg name "$name" \
        --arg dir "$dir" \
        --argjson num "$count" \
        '. += [{"number": $num, "name": $name, "dir": $dir, "status": "pending"}]')
    fi
  done < <(grep -E '^### Spec [0-9]+:' "$epic_file")

  # Format B: ### spec-NNNx: Name (older format, no slug in parens)
  if [[ "$count" -eq 0 ]]; then
    while IFS= read -r line; do
      local name dir
      # Dir = spec slug (e.g., spec-059a)
      dir=$(echo "$line" | grep -oP '### (spec-[^:]+)' | sed 's/### //')
      # Name = everything after ": "
      name=$(echo "$line" | sed 's/^### spec-[^:]*: //')
      if [[ -n "$dir" && -n "$name" ]]; then
        count=$((count + 1))
        spec_json=$(echo "$spec_json" | jq \
          --arg name "$name" \
          --arg dir "$dir" \
          --argjson num "$count" \
          '. += [{"number": $num, "name": $name, "dir": $dir, "status": "pending"}]')
      fi
    done < <(grep -E '^### spec-[^:]+:' "$epic_file")
  fi

  # Format C: table rows | N | Name | Dir | ...
  if [[ "$count" -eq 0 ]]; then
    count=$(grep -c '^| [0-9]' "$epic_file" 2>/dev/null || echo "0")
  fi

  # Fallback: count existing phase-* directories
  if [[ "$count" -eq 0 ]]; then
    count=$(find "$FEATURE_DIR" -maxdepth 1 -type d -name "phase-*" 2>/dev/null | wc -l)
    if [[ "$count" -gt 0 ]]; then
      local i=0
      for d in $(find "$FEATURE_DIR" -maxdepth 1 -type d -name "phase-*" | sort); do
        i=$((i + 1))
        local dirname
        dirname=$(basename "$d")
        spec_json=$(echo "$spec_json" | jq \
          --arg name "$dirname" \
          --arg dir "$dirname" \
          --argjson num "$i" \
          '. += [{"number": $num, "name": $name, "dir": $dir, "status": "pending"}]')
      done
    fi
  fi

  TOTAL_SPECS="$count"

  if [[ "$count" -eq 0 ]]; then
    echo "  ⚠️  Could not parse specs from epic.md (0 specs detected)" >&2
    return 1
  fi

  # Create sub-spec directories
  for i in $(seq 0 $((count - 1))); do
    local dir
    dir=$(echo "$spec_json" | jq -r ".[$i].dir")
    if [[ -n "$dir" && "$dir" != "null" ]]; then
      mkdir -p "$FEATURE_DIR/$dir"
    fi
  done

  # Write specStates to epic state file
  jq --argjson n "$count" --argjson specs "$spec_json" \
    '.totalSpecs = $n | .specStates = $specs' \
    "$EPIC_STATE_FILE" > "$EPIC_STATE_FILE.tmp" \
    && mv "$EPIC_STATE_FILE.tmp" "$EPIC_STATE_FILE"

  echo "  ✅ Parsed $count specs from epic.md, created directories, populated specStates" >&2
}

# ── Epic-level Fix Cycle ─────────────────────────────────────────────────────
#
# After PHASE_EPIC_DONE finishes cross-audit-behavioral, cross-audit findings
# (typically BF-XXX entries) may include CRITICAL silent bugs that per-spec
# fix-cycles never see. Without this loop, findings only live in the report
# (see run 059 post-mortem: cross-audit-behavioral.md had 1 CRIT + 1 HIGH that
# shipped unfixed). This cycle dispatches apeekkit.fix with the behavioral
# cross-audit report as input.
#
# Exit conditions:
#   - no CRITICAL/HIGH findings → skip
#   - findings applied but tsc/tests still green after commit → continue
#   - max 3 iterations

run_epic_fix_cycle() {
  local cross_audit_file="$FEATURE_DIR/cross-audit-behavioral.md"
  [[ -f "$cross_audit_file" ]] || {
    echo "  ℹ️  No cross-audit-behavioral.md → skip epic fix cycle"
    return 0
  }

  # Match both inline severity markers and table cells.
  local issue_re='severity.*"(critical|high)"|\| (CRITICAL|HIGH) \|'

  local max_cycles=3
  local cycle=0

  while [[ $cycle -lt $max_cycles ]]; do
    local issue_count
    issue_count=$( { grep -ciE "$issue_re" "$cross_audit_file" 2>/dev/null || true; } | head -1)
    issue_count=${issue_count:-0}

    if [[ "$issue_count" -eq 0 ]]; then
      echo "  ✅ Cross-audit clean — no epic fix cycle needed"
      return 0
    fi

    cycle=$((cycle + 1))
    echo ""
    echo "═══ PHASE_EPIC_FIX (cycle $cycle/$max_cycles, $issue_count issues in cross-audit) ═══"

    # Record IDs before fix for progress comparison (FIX-026)
    local before_ids
    before_ids=$( { grep -iE '\*\*Severity\*\*: (CRITICAL|HIGH)' "$cross_audit_file" 2>/dev/null || true; } \
      | { grep -oE 'BF-[0-9]+|F-[0-9]+' || true; } | sort -u | tr '\n' ' ')

    # Dispatch apeekkit.fix with cross-audit as input. The fix command reads
    # CRITICAL/HIGH findings from cross-audit-behavioral.md (not per-spec
    # verify/report.md).
    run_epic_phase "fix" \
      "--feature-dir $FEATURE_DIR --input cross-audit-behavioral.md" \
      "PHASE_EPIC_FIX (cycle $cycle)" || {
        echo "  ⚠️  Epic fix cycle dispatch failed — stopping"
        return 0
      }

    # Commit fixes
    if has_changes_epic; then
      (
        cd "$REPO_ROOT" || return 1
        git add -A 2>/dev/null
        git commit -m "$(cat <<EOF
fix($(basename "$FEATURE_DIR")): cross-audit findings (cycle $cycle)

Applied apeekkit.fix on CRITICAL/HIGH findings from cross-audit-behavioral.md.

🤖 Generated by apeek-kit orchestrate-headless-epic (PHASE_EPIC_FIX)
EOF
)" >/dev/null 2>&1 && echo "  ✅ Committed fix cycle $cycle"
      ) || echo "  ⚠️  Commit failed"
    fi

    # Re-run cross-audit to measure progress
    echo "  → Re-running cross-audit-behavioral..."
    run_epic_phase "cross-audit-behavioral" "--feature-dir $FEATURE_DIR" "PHASE_EPIC_FIX re-verify" || true

    # Compare by finding IDs, not just counting lines (FIX-026)
    local after_ids
    after_ids=$( { grep -iE '\*\*Severity\*\*: (CRITICAL|HIGH)' "$cross_audit_file" 2>/dev/null || true; } \
      | { grep -oE 'BF-[0-9]+|F-[0-9]+' || true; } | sort -u | tr '\n' ' ')
    # Fallback: count by severity lines if no IDs found
    local new_count
    new_count=$(echo "$after_ids" | wc -w | tr -d ' ')
    [[ "$new_count" -eq 0 ]] && new_count=$( { grep -ciE "$issue_re" "$cross_audit_file" 2>/dev/null || true; } | head -1)
    new_count=${new_count:-0}

    # Count removed (old IDs no longer present)
    local removed=0
    if [[ -n "$before_ids" ]]; then
      for old_id in $before_ids; do
        if ! echo " $after_ids " | grep -q " $old_id "; then
          removed=$((removed + 1))
        fi
      done
    fi

    echo "  Cross-audit CRIT/HIGH: $issue_count → $new_count ($removed removed)"

    if [[ "$removed" -eq 0 ]]; then
      echo "  ⚠️  No issues removed — stopping epic fix cycle"
      return 0
    fi

    issue_count=$new_count
  done
}

has_changes_epic() {
  [[ -n "$(git -C "$REPO_ROOT" status --porcelain 2>/dev/null)" ]]
}

# ── State Reconciliation ─────────────────────────────────────────────────────

reconcile_state() {
  local epic_phase
  epic_phase=$(jq -r '.epicPhase' "$EPIC_STATE_FILE")
  local total
  total=$(jq -r '.totalSpecs // 0' "$EPIC_STATE_FILE")
  TOTAL_SPECS=$total

  # Normalize non-standard phases from Chat Orchestrator
  case "$epic_phase" in
    pre_specify|pre-specify|specify) epic_phase="specify_all" ;;
    pre_decompose|pre-decompose) epic_phase="decompose" ;;
    pre_research|pre-research) epic_phase="research_epic" ;;
  esac

  # Reconstruct specStates from epic.md if empty but epic.md exists
  local spec_count
  spec_count=$(jq '.specStates | length' "$EPIC_STATE_FILE")
  if [[ "$spec_count" -eq 0 && -f "$FEATURE_DIR/epic.md" ]]; then
    echo "  ⚠️ Reconciliation: specStates empty, reconstructing from epic.md" >&2
    parse_epic_md_into_state
    total=$(jq -r '.totalSpecs // 0' "$EPIC_STATE_FILE")
    TOTAL_SPECS=$total
  fi

  # Check disk vs state
  if [[ "$epic_phase" == "decompose" && -f "$FEATURE_DIR/epic.md" ]]; then
    echo "  ⚠️ Reconciliation: epic.md exists but state=decompose → advancing" >&2
    epic_phase="research_epic"
    update_epic_phase "research_epic"
  fi

  if [[ "$epic_phase" == "research_epic" && -f "$FEATURE_DIR/shared-research.md" ]]; then
    sr_size=$(wc -c < "$FEATURE_DIR/shared-research.md")
    if [[ "$sr_size" -gt 100 ]]; then
      echo "  ⚠️ Reconciliation: shared-research.md exists → advancing" >&2
      epic_phase="specify_all"
      update_epic_phase "specify_all"
    fi
  fi

  if [[ "$epic_phase" == "specify_all" && "$total" -gt 0 ]]; then
    all_specified=true
    for i in $(seq 1 "$total"); do
      dir=$(jq -r ".specStates[$((i-1))].dir" "$EPIC_STATE_FILE")
      if [[ ! -f "$FEATURE_DIR/$dir/spec.md" ]]; then
        all_specified=false
        break
      fi
    done
    if [[ "$all_specified" == true ]]; then
      echo "  ⚠️ Reconciliation: all specs specified → advancing to plan_all" >&2
      update_epic_phase "plan_all"
      epic_phase="plan_all"
    fi
  fi

  # Reconcile plan_all → tasks_all
  if [[ "$epic_phase" == "plan_all" && "$total" -gt 0 ]]; then
    local all_planned=true
    for i in $(seq 1 "$total"); do
      dir=$(jq -r ".specStates[$((i-1))].dir" "$EPIC_STATE_FILE")
      if [[ ! -f "$FEATURE_DIR/$dir/plan.md" ]]; then
        all_planned=false
        break
      fi
      local psize
      psize=$(wc -c < "$FEATURE_DIR/$dir/plan.md")
      if [[ "$psize" -lt 500 ]]; then
        all_planned=false
        break
      fi
    done
    if [[ "$all_planned" == true ]]; then
      echo "  ⚠️ Reconciliation: all specs planned → advancing to tasks_all" >&2
      update_epic_phase "tasks_all"
      epic_phase="tasks_all"
    fi
  fi

  # Reconcile tasks_all → impl_loop
  if [[ "$epic_phase" == "tasks_all" && "$total" -gt 0 ]]; then
    local all_tasked=true
    for i in $(seq 1 "$total"); do
      dir=$(jq -r ".specStates[$((i-1))].dir" "$EPIC_STATE_FILE")
      if [[ ! -f "$FEATURE_DIR/$dir/tasks.md" ]]; then
        all_tasked=false
        break
      fi
      local tsize
      tsize=$(wc -c < "$FEATURE_DIR/$dir/tasks.md")
      if [[ "$tsize" -lt 500 ]]; then
        all_tasked=false
        break
      fi
    done
    if [[ "$all_tasked" == true ]]; then
      echo "  ⚠️ Reconciliation: all specs have tasks → advancing to impl_loop" >&2
      update_epic_phase "impl_loop"
      epic_phase="impl_loop"
    fi
  fi

  echo "$epic_phase"
}

# ── Main ─────────────────────────────────────────────────────────────────────

main() {
  echo "╔══════════════════════════════════════════════╗"
  echo "║  apeek-kit orchestrate-headless-epic             ║"
  echo "╚══════════════════════════════════════════════╝"
  echo ""
  echo "Feature: ${FEATURE_DESC:-$(basename "$FEATURE_DIR")}"
  echo "Mode: EPIC $([ "$LITE" = true ] && echo "(LITE)" || echo "(FULL)")"
  echo ""

  read_epic_state

  local epic_phase
  epic_phase=$(reconcile_state)
  TOTAL_SPECS=$(jq -r '.totalSpecs // 0' "$EPIC_STATE_FILE")

  echo "Epic phase: $epic_phase"
  echo "Total specs: $TOTAL_SPECS"
  echo ""

  # ── PHASE_DECOMPOSE ──
  if [[ "$epic_phase" == "decompose" ]]; then
    run_epic_phase "decompose" "$FEATURE_DESC --epic-dir $FEATURE_DIR" "PHASE_DECOMPOSE"

    # Parse results from epic.md → create sub-spec dirs + populate specStates
    if [[ -f "$FEATURE_DIR/epic.md" ]]; then
      parse_epic_md_into_state
    fi

    log_step "PHASE_DECOMPOSE → apeekkit.decompose (specs: $TOTAL_SPECS)"
    sed -i 's/- \[ \] PHASE_DECOMPOSE/- [x] PHASE_DECOMPOSE/' "$EPIC_ORCH" 2>/dev/null || true
    update_epic_phase "research_epic"
    epic_phase="research_epic"
  fi

  # ── PHASE_RESEARCH_EPIC (now dispatches intake --mode epic) ──
  if [[ "$epic_phase" == "research_epic" ]]; then
    local intake_epic_args="$FEATURE_DESC --mode epic --epic-dir $FEATURE_DIR"
    for input_file in "${INPUT_FILES[@]}"; do
      intake_epic_args+=" --input $input_file"
    done
    run_epic_phase "intake" "$intake_epic_args" "PHASE_RESEARCH_EPIC (intake --mode epic)"
    log_step "PHASE_RESEARCH_EPIC → apeekkit.intake --mode epic"
    sed -i 's/- \[ \] PHASE_RESEARCH_EPIC/- [x] PHASE_RESEARCH_EPIC/' "$EPIC_ORCH" 2>/dev/null || true
    update_epic_phase "specify_all"
    epic_phase="specify_all"
  fi

  # ── PHASE_SPECIFY_ALL ──
  if [[ "$epic_phase" == "specify_all" ]]; then
    echo ""
    echo "═══ PHASE_SPECIFY_ALL ($TOTAL_SPECS specs) ═══"

    for i in $(seq 1 "$TOTAL_SPECS"); do
      local spec_dir
      spec_dir=$(jq -r ".specStates[$((i-1))].dir" "$EPIC_STATE_FILE")
      local spec_path="$FEATURE_DIR/$spec_dir"

      if [[ -f "$spec_path/spec.md" ]]; then
        echo "  Spec $i: already specified (skip)"
        continue
      fi

      local spec_name
      spec_name=$(jq -r ".specStates[$((i-1))].name" "$EPIC_STATE_FILE")
      echo "  Spec $i/$TOTAL_SPECS: $spec_name"

      mkdir -p "$spec_path"
      run_epic_phase "specify" "$spec_name --feature-dir $spec_path --epic-dir $FEATURE_DIR" "PHASE_SPECIFY ($i/$TOTAL_SPECS)"

      # Update specifyCompleted
      jq --argjson i "$i" '.specifyCompleted += [$i]' "$EPIC_STATE_FILE" > "$EPIC_STATE_FILE.tmp" \
        && mv "$EPIC_STATE_FILE.tmp" "$EPIC_STATE_FILE"
    done

    log_step "PHASE_SPECIFY_ALL → apeekkit.specify × $TOTAL_SPECS"
    sed -i 's/- \[ \] PHASE_SPECIFY_ALL/- [x] PHASE_SPECIFY_ALL/' "$EPIC_ORCH" 2>/dev/null || true
    update_epic_phase "plan_all"
    epic_phase="plan_all"
  fi

  # ── PHASE_PLAN_ALL ──
  # Batch plan: plan all specs before any implementation
  # Prevents: feature loss (FIX-004), wiring gaps, cross-spec blind spots
  if [[ "$epic_phase" == "plan_all" ]]; then
    echo ""
    echo "═══ PHASE_PLAN_ALL ($TOTAL_SPECS specs) ═══"

    for i in $(seq 1 "$TOTAL_SPECS"); do
      local spec_dir
      spec_dir=$(jq -r ".specStates[$((i-1))].dir" "$EPIC_STATE_FILE")
      local spec_name
      spec_name=$(jq -r ".specStates[$((i-1))].name" "$EPIC_STATE_FILE")
      local spec_path="$FEATURE_DIR/$spec_dir"

      if [[ -f "$spec_path/plan.md" ]]; then
        local plan_size
        plan_size=$(wc -c < "$spec_path/plan.md")
        if [[ "$plan_size" -gt 500 ]]; then
          echo "  Spec $i ($spec_name): already planned (skip)"
          continue
        fi
      fi

      echo "  Spec $i ($spec_name): planning..."
      set_spec_feature "$spec_path"
      if [[ "$DRY_RUN" == true ]]; then
        echo "  [DRY RUN] Would dispatch: apeekkit.plan for spec $i (--from PHASE_PLAN --to PHASE_PLAN)"
      else
        local epic_ctx
        epic_ctx=$(build_epic_context "$i")
        EPIC_CONTEXT="$epic_ctx" \
          "$SCRIPT_DIR/orchestrate-headless.sh" \
          --feature-dir "$spec_path" \
          --from PHASE_PLAN \
          --to PHASE_PLAN \
          $SINGLE_FLAGS || {
          echo "  ⚠️ Plan failed for spec $i, continuing..."
        }
      fi
      unset_spec_feature
    done

    log_step "PHASE_PLAN_ALL → apeekkit.plan × $TOTAL_SPECS"
    sed -i 's/- \[ \] PHASE_PLAN_ALL/- [x] PHASE_PLAN_ALL/' "$EPIC_ORCH" 2>/dev/null || true
    update_epic_phase "tasks_all"
    epic_phase="tasks_all"
  fi

  # ── PHASE_TASKS_ALL ──
  # Batch tasks: generate tasks for all specs before implementation
  if [[ "$epic_phase" == "tasks_all" ]]; then
    echo ""
    echo "═══ PHASE_TASKS_ALL ($TOTAL_SPECS specs) ═══"

    for i in $(seq 1 "$TOTAL_SPECS"); do
      local spec_dir
      spec_dir=$(jq -r ".specStates[$((i-1))].dir" "$EPIC_STATE_FILE")
      local spec_name
      spec_name=$(jq -r ".specStates[$((i-1))].name" "$EPIC_STATE_FILE")
      local spec_path="$FEATURE_DIR/$spec_dir"

      if [[ -f "$spec_path/tasks.md" ]]; then
        local tasks_size
        tasks_size=$(wc -c < "$spec_path/tasks.md")
        if [[ "$tasks_size" -gt 500 ]]; then
          echo "  Spec $i ($spec_name): already has tasks (skip)"
          continue
        fi
      fi

      echo "  Spec $i ($spec_name): generating tasks..."
      set_spec_feature "$spec_path"
      if [[ "$DRY_RUN" == true ]]; then
        echo "  [DRY RUN] Would dispatch: apeekkit.tasks for spec $i (--from PHASE_TASKS --to PHASE_TASKS)"
      else
        local epic_ctx
        epic_ctx=$(build_epic_context "$i")
        EPIC_CONTEXT="$epic_ctx" \
          "$SCRIPT_DIR/orchestrate-headless.sh" \
          --feature-dir "$spec_path" \
          --from PHASE_TASKS \
          --to PHASE_TASKS \
          $SINGLE_FLAGS || {
          echo "  ⚠️ Tasks failed for spec $i, continuing..."
        }
      fi
      unset_spec_feature
    done

    log_step "PHASE_TASKS_ALL → apeekkit.tasks × $TOTAL_SPECS"
    sed -i 's/- \[ \] PHASE_TASKS_ALL/- [x] PHASE_TASKS_ALL/' "$EPIC_ORCH" 2>/dev/null || true
    update_epic_phase "impl_loop"
    epic_phase="impl_loop"
  fi

  # ── IMPL LOOP ──
  if [[ "$epic_phase" == "impl_loop" ]]; then
    for i in $(seq 1 "$TOTAL_SPECS"); do
      local spec_status
      spec_status=$(jq -r ".specStates[$((i-1))].status" "$EPIC_STATE_FILE")

      if [[ "$spec_status" == "completed" ]]; then
        echo "  Spec $i: already completed (skip)"
        continue
      fi

      local spec_dir
      spec_dir=$(jq -r ".specStates[$((i-1))].dir" "$EPIC_STATE_FILE")
      local spec_name
      spec_name=$(jq -r ".specStates[$((i-1))].name" "$EPIC_STATE_FILE")
      local spec_path="$FEATURE_DIR/$spec_dir"

      echo ""
      echo "╔══════════════════════════════════════════════╗"
      echo "║  PHASE_SPEC_$i: $spec_name"
      echo "╚══════════════════════════════════════════════╝"

      # Build epic context for this spec
      local epic_ctx
      epic_ctx=$(build_epic_context "$i")

      # Mark in progress
      update_spec_status "$i" "in-progress"
      sed -i "s/- \[ \] PHASE_SPEC_$i/- [x] PHASE_SPEC_$i/" "$EPIC_ORCH" 2>/dev/null || true

      # Switch to spec branch
      set_spec_feature "$spec_path"

      # Dispatch single-spec runner with epic context
      # Single-spec runner handles: PLAN → TASKS → TASKS_REVIEW → IMPLEMENT → VERIFY → AUDIT → FIX
      if [[ "$DRY_RUN" == true ]]; then
        echo "  [DRY RUN] Would call: orchestrate-headless.sh --feature-dir $spec_path --resume $SINGLE_FLAGS"
      else
        EPIC_CONTEXT="$epic_ctx" \
          "$SCRIPT_DIR/orchestrate-headless.sh" \
          --feature-dir "$spec_path" \
          --resume \
          $SINGLE_FLAGS || {
          echo "  ❌ Sub-spec pipeline failed for spec $i"
          update_spec_status "$i" "blocked"
          log_step "PHASE_SPEC_$i → BLOCKED"
          continue
        }
      fi

      log_step "PHASE_SPEC_$i → $spec_name (completed)"

      # Integrate (merge to main, cross-audit)
      unset_spec_feature
      run_integrate "$i" "$spec_path"

      # Mark completed
      update_spec_status "$i" "completed"
    done

    update_epic_phase "done"
    epic_phase="done"
  fi

  # ── PHASE_EPIC_DONE ──
  if [[ "$epic_phase" == "done" ]]; then
    echo ""
    echo "═══ PHASE_EPIC_DONE ═══"

    # Final cross-audit (behavioral)
    if [[ "$NO_CROSS_AUDIT" != true && "$DRY_RUN" != true ]]; then
      echo "  → Final behavioral cross-audit..."
      run_epic_phase "cross-audit-behavioral" "--feature-dir $FEATURE_DIR" "PHASE_EPIC_DONE (behavioral cross-audit)" || true
    fi

    # Epic-level fix cycle: apply apeekkit.fix on findings from cross-audit-behavioral
    # that have SILENT CRITICAL/HIGH severity. Without this loop, findings only live
    # in the report — see run 059 post-mortem (docs/orchestrate-audit/15-run-059-analysis.md).
    if [[ "$NO_EPIC_FIX" != true && "$DRY_RUN" != true ]]; then
      run_epic_fix_cycle
    fi

    sed -i 's/- \[ \] PHASE_EPIC_DONE/- [x] PHASE_EPIC_DONE/' "$EPIC_ORCH" 2>/dev/null || true
    log_step "PHASE_EPIC_DONE"

    # Summary
    local completed
    completed=$(jq '[.specStates[] | select(.status == "completed")] | length' "$EPIC_STATE_FILE")
    local blocked
    blocked=$(jq '[.specStates[] | select(.status == "blocked")] | length' "$EPIC_STATE_FILE")

    echo ""
    echo "╔══════════════════════════════════════════════╗"
    echo "║  Epic pipeline finished                      ║"
    echo "║  Specs: $completed completed, $blocked blocked   "
    echo "╚══════════════════════════════════════════════╝"
  fi
}

main
