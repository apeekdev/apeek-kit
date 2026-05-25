#!/usr/bin/env bash
# check-transition-coverage.sh — Detect state transitions without UI consumers
#
# Finds status enums in data-model-epic.md, matches them to PATCH/PUT endpoints
# in sub-spec specs, then checks if any sub-spec has a UI FR for each transition.
# Gaps = state transitions that can only happen via API, not through UI.
#
# Usage: check-transition-coverage.sh [OPTIONS]
#
# OPTIONS:
#   --feature-dir DIR   Feature directory (auto-detect if omitted)
#   --json              Output in JSON format
#   --help, -h          Show help
#
# OUTPUT:
#   List of transitions with coverage status:
#   ✅ COVERED — has endpoint + UI consumer
#   ⚠️ GAP — has endpoint but no UI consumer (user can't trigger from UI)
#   ℹ️ AUTO — transition happens automatically (no UI needed)
#
# REQUIRES: grep, bash 4+

set -euo pipefail

SCRIPT_DIR="$(CDPATH="" cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/common.sh"

# ── Arguments ────────────────────────────────────────────────────────────────

FEATURE_DIR=""
JSON_MODE=false

while [[ $# -gt 0 ]]; do
  case "$1" in
    --feature-dir)   FEATURE_DIR="$2"; shift 2 ;;
    --json)          JSON_MODE=true; shift ;;
    --help|-h)       sed -n '2,/^$/p' "$0" | sed 's/^# \?//'; exit 0 ;;
    *)               echo "ERROR: Unknown option '$1'" >&2; exit 1 ;;
  esac
done

if [[ -z "$FEATURE_DIR" ]]; then
  REPO_ROOT=$(get_repo_root)
  BRANCH=$(get_current_branch)
  FEATURE_DIR=$(find_feature_dir_by_prefix "$REPO_ROOT" "$BRANCH" 2>/dev/null || echo "")
fi

if [[ ! -d "$FEATURE_DIR" ]]; then
  echo "ERROR: Feature directory not found: $FEATURE_DIR" >&2
  exit 1
fi

# ── Step 1: Find status enums in data-model-epic.md ──────────────────────────

DATA_MODEL="$FEATURE_DIR/data-model-epic.md"
if [[ ! -f "$DATA_MODEL" ]]; then
  echo "No data-model-epic.md found — skipping transition coverage check"
  exit 0
fi

# Extract lines like: `SomeStatus` — VALUE1 | VALUE2 | VALUE3
# or: status: SomeStatus (default VALUE)
# bash 3.2 compatible — parallel arrays instead of associative array.
STATUS_ENUM_NAMES=()
STATUS_ENUM_VALUES=()

while IFS= read -r line; do
  # Pattern: `EnumName` — VAL1 | VAL2 | VAL3
  if [[ "$line" =~ ^-[[:space:]]*\`?([A-Za-z0-9]+Status)\`?[[:space:]]*[—–-][[:space:]]*(.+)$ ]]; then
    enum_name="${BASH_REMATCH[1]}"
    values="${BASH_REMATCH[2]}"
    # Clean: remove backticks, trim
    values=$(echo "$values" | tr -d '`' | sed 's/[[:space:]]*|[[:space:]]*/|/g')
    STATUS_ENUM_NAMES+=("$enum_name")
    STATUS_ENUM_VALUES+=("$values")
  fi
done < "$DATA_MODEL"

if [[ ${#STATUS_ENUM_NAMES[@]} -eq 0 ]]; then
  echo "No status enums found in data-model-epic.md"
  exit 0
fi

# ── Step 2: Find sub-spec directories ────────────────────────────────────────

SPEC_DIRS=()
for dir in "$FEATURE_DIR"/phase-*/; do
  [[ -d "$dir" ]] && SPEC_DIRS+=("$dir")
done

if [[ ${#SPEC_DIRS[@]} -eq 0 ]]; then
  echo "No phase-* directories found — not an epic feature"
  exit 0
fi

# ── Step 3: For each status enum, find transitions ───────────────────────────

declare -a RESULTS=()
gap_count=0
covered_count=0
total_count=0

for _i in "${!STATUS_ENUM_NAMES[@]}"; do
  enum_name="${STATUS_ENUM_NAMES[$_i]}"
  IFS='|' read -ra values <<< "${STATUS_ENUM_VALUES[$_i]}"

  # Build transition pairs (sequential: A→B, B→C)
  for ((i=0; i<${#values[@]}-1; i++)); do
    from="${values[$i]}"
    to="${values[$i+1]}"
    from=$(echo "$from" | xargs)  # trim
    to=$(echo "$to" | xargs)
    transition="${from}→${to}"
    total_count=$((total_count + 1))

    # Find endpoint for this transition
    endpoint_spec=""
    endpoint_found=false
    for dir in "${SPEC_DIRS[@]}"; do
      spec_file="$dir/spec.md"
      [[ -f "$spec_file" ]] || continue
      # Look for PATCH/PUT + status transition mention
      if grep -qiE "(PATCH|PUT).*${from}.*${to}|${from}.*→.*${to}|${from}.*->.*${to}" "$spec_file" 2>/dev/null; then
        endpoint_spec=$(basename "$dir")
        endpoint_found=true
        break
      fi
    done

    if [[ "$endpoint_found" != true ]]; then
      # Check if transition is automatic (mentioned as auto/automatic/auto-complete)
      auto_found=false
      for dir in "${SPEC_DIRS[@]}"; do
        spec_file="$dir/spec.md"
        [[ -f "$spec_file" ]] || continue
        if grep -qiE "(auto|automatic).*${to}|${from}.*${to}.*(auto)" "$spec_file" 2>/dev/null; then
          auto_found=true
          break
        fi
      done

      if [[ "$auto_found" == true ]]; then
        RESULTS+=("AUTO|$enum_name|$transition|automatic")
      else
        # No endpoint found at all — might be in main spec
        if grep -qiE "(PATCH|PUT).*${from}.*${to}|${from}.*→.*${to}" "$FEATURE_DIR/spec.md" 2>/dev/null; then
          endpoint_spec="main-spec"
          endpoint_found=true
        fi
      fi
    fi

    if [[ "$endpoint_found" != true ]]; then
      continue  # No endpoint → skip (not implemented)
    fi

    # Find UI consumer for this transition
    ui_spec=""
    ui_found=false

    # Build action verbs for this transition target state
    # ACTIVE → "activate|start|launch"
    # COMPLETED → "complete|finish|close"
    # Generic → "change status"
    action_verbs=""
    to_upper=$(printf '%s' "$to" | tr '[:lower:]' '[:upper:]')
    case "$to_upper" in
      ACTIVE)    action_verbs="activate|start|launch" ;;
      COMPLETED) action_verbs="complete|finish|close" ;;
      DRAFT)     action_verbs="draft|revert" ;;
      *)         action_verbs="$to" ;;
    esac

    for dir in "${SPEC_DIRS[@]}"; do
      spec_file="$dir/spec.md"
      [[ -f "$spec_file" ]] || continue

      # Pattern 1: Button/action with transition verb
      # "button to activate", "click to start"
      if grep -qiE "(button|click).*(${action_verbs})" "$spec_file" 2>/dev/null; then
        ui_spec=$(basename "$dir")
        ui_found=true
        break
      fi

      # Pattern 2: FR explicitly about status transition UI
      # "FR-XXX: ... button ... status ... ACTIVE"
      if grep -qiE "FR-[0-9]+.*(${action_verbs}).*(status|${to})" "$spec_file" 2>/dev/null; then
        ui_spec=$(basename "$dir")
        ui_found=true
        break
      fi

      # Pattern 3: Explicit transition in UI context
      # "on click status changes to ACTIVE"
      if grep -qiE "(click|press|tap).*(${from}.*${to}|status.*${to})" "$spec_file" 2>/dev/null; then
        ui_spec=$(basename "$dir")
        ui_found=true
        break
      fi
    done

    if [[ "$ui_found" == true ]]; then
      RESULTS+=("COVERED|$enum_name|$transition|endpoint:$endpoint_spec|ui:$ui_spec")
      covered_count=$((covered_count + 1))
    else
      RESULTS+=("GAP|$enum_name|$transition|endpoint:$endpoint_spec|ui:NONE")
      gap_count=$((gap_count + 1))
    fi
  done
done

# ── Step 4: Output ───────────────────────────────────────────────────────────

if $JSON_MODE; then
  echo "{"
  echo "  \"total\": $total_count,"
  echo "  \"covered\": $covered_count,"
  echo "  \"gaps\": $gap_count,"
  echo "  \"transitions\": ["
  first=true
  for r in "${RESULTS[@]}"; do
    IFS='|' read -ra parts <<< "$r"
    $first || echo ","
    first=false
    printf '    {"status":"%s","enum":"%s","transition":"%s","details":"%s"}' \
      "${parts[0]}" "${parts[1]}" "${parts[2]}" "${parts[3]:-}${parts[4]:+|${parts[4]}}"
  done
  echo ""
  echo "  ]"
  echo "}"
else
  echo "=== State Transition Coverage ==="
  echo "Data model: $(basename "$DATA_MODEL")"
  echo "Specs: ${#SPEC_DIRS[@]} sub-specs"
  echo ""

  for r in "${RESULTS[@]}"; do
    IFS='|' read -ra parts <<< "$r"
    status="${parts[0]}"
    enum="${parts[1]}"
    transition="${parts[2]}"

    case "$status" in
      COVERED) echo "  ✅ $enum: $transition (${parts[3]}, ${parts[4]})" ;;
      GAP)     echo "  ⚠️  $enum: $transition — endpoint in ${parts[3]#endpoint:} but NO UI consumer!" ;;
      AUTO)    echo "  ℹ️  $enum: $transition — automatic (no UI needed)" ;;
    esac
  done

  echo ""
  echo "Summary: $covered_count covered, $gap_count gaps, $((total_count - covered_count - gap_count)) auto/skipped"

  if [[ $gap_count -gt 0 ]]; then
    echo ""
    echo "⚠️  $gap_count state transition(s) have API endpoints but no UI consumer."
    echo "   Users cannot trigger these transitions from the interface."
    echo "   Add UI buttons/actions to a sub-spec, or mark transitions as automatic."
  fi

  if [[ $covered_count -gt 0 ]]; then
    echo ""
    echo "ℹ️  COVERED = grep-based heuristic (may have false positives)."
    echo "   Verify manually that UI consumer is for THIS transition, not a similarly-named action."
  fi
fi
