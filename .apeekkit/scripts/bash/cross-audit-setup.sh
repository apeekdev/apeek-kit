#!/usr/bin/env bash

# Cross-audit setup script
#
# Resolves audit targets from flexible inputs: feature numbers, paths, globs.
# Outputs a JSON payload for the cross-audit command.
#
# Usage: ./cross-audit-setup.sh [OPTIONS] <targets...>
#
# ARGUMENTS (mixed freely):
#   045 046                 Feature numbers → resolves specs/045-*/
#   045-046                 Feature number range
#   *                       All features in specs/
#   specs/045-*             Spec directory (glob ok)
#   docs/fixes/             All .md in directory
#   docs/fixes/2026-03-23-dynamic-fog-wiring.md   Single file
#   docs/adr/007-*          ADR glob
#   docs/backlog/tech-*     Backlog glob
#
# OPTIONS:
#   --json              Output in JSON format (default: true)
#   --behavioral        Behavioral-only audit mode
#   --full              Technical + behavioral mode
#   --help, -h          Show help message
#
# TARGET TYPES (auto-detected):
#   epic    — directory with epic.md (+ phase-*/spec.md sub-specs)
#   spec    — directory with spec.md
#   fix     — file in docs/fixes/
#   adr     — file in docs/adr/
#   backlog — file in docs/backlog/
#   doc     — any other .md file

set -e

# Parse command line arguments
JSON_MODE=true
AUDIT_MODE="technical"
INPUTS=()

for arg in "$@"; do
    case "$arg" in
        --json)
            JSON_MODE=true
            ;;
        --behavioral)
            AUDIT_MODE="behavioral"
            ;;
        --full)
            AUDIT_MODE="full"
            ;;
        --help|-h)
            cat << 'EOF'
Usage: cross-audit-setup.sh [OPTIONS] <targets...>

Resolve audit targets for cross-audit. Accepts mixed inputs.

ARGUMENTS (mixed freely):
  045 046                 Feature numbers → specs/045-*/
  045-046                 Range
  *                       All features in specs/
  specs/045-*             Spec directory path/glob
  docs/fixes/             All .md in directory
  docs/fixes/file.md      Single file
  docs/adr/007-*          ADR glob
  docs/backlog/tech-*     Backlog glob

OPTIONS:
  --json              Output in JSON format
  --behavioral        Behavioral-only mode
  --full              Technical + behavioral mode
  --help, -h          Show this help message

EXAMPLES:
  ./cross-audit-setup.sh --json 045 046
  ./cross-audit-setup.sh --json specs/045-* docs/fixes/2026-03-23-*.md
  ./cross-audit-setup.sh --json '*' docs/adr/
  ./cross-audit-setup.sh --json 045 046 docs/fixes/ docs/adr/007-*
EOF
            exit 0
            ;;
        *)
            INPUTS+=("$arg")
            ;;
    esac
done

# Source common functions
SCRIPT_DIR="$(CDPATH="" cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/common.sh"

# Get current feature paths
eval $(get_feature_paths)

WARNINGS=()
ERRORS=()
# Collected resolved paths (deduplicated later)
RESOLVED_PATHS=()

# --- Input classification and resolution ---

classify_input() {
    local input="$1"

    # 1. Pure feature number: 045
    if [[ "$input" =~ ^[0-9]{3}$ ]]; then
        echo "feature_number"
        return
    fi

    # 2. Feature range: 045-046
    if [[ "$input" =~ ^[0-9]{3}-[0-9]{3}$ ]]; then
        echo "feature_range"
        return
    fi

    # 3. Wildcard for all features: *
    if [[ "$input" == "*" ]]; then
        echo "all_features"
        return
    fi

    # 4. Path (contains / or ends with .md or is a directory)
    echo "path"
}

# Spec search dirs: specs/ first, then specs/archive/
SPEC_SEARCH_DIRS=("$REPO_ROOT/specs" "$REPO_ROOT/specs/archive")

resolve_feature_number() {
    local num="$1"
    local search_dir
    for search_dir in "${SPEC_SEARCH_DIRS[@]}"; do
        for dir in "$search_dir/${num}"-*; do
            if [[ -d "$dir" ]]; then
                RESOLVED_PATHS+=("$dir")
                return
            fi
        done
    done
    WARNINGS+=("Feature $num: no spec directory found, skipping")
}

resolve_feature_range() {
    local input="$1"
    local start end i
    start=$((10#${input%%-*}))
    end=$((10#${input##*-}))
    for ((i=start; i<=end; i++)); do
        resolve_feature_number "$(printf "%03d" $i)"
    done
}

resolve_all_features() {
    local search_dir
    for search_dir in "${SPEC_SEARCH_DIRS[@]}"; do
        for dir in "$search_dir"/[0-9][0-9][0-9]-*; do
            [[ -d "$dir" ]] && RESOLVED_PATHS+=("$dir")
        done
    done
}

resolve_path() {
    local input="$1"
    local abs_path

    # Make relative paths absolute from REPO_ROOT
    if [[ "$input" = /* ]]; then
        abs_path="$input"
    else
        abs_path="$REPO_ROOT/$input"
    fi

    # If it's an exact file
    if [[ -f "$abs_path" ]]; then
        RESOLVED_PATHS+=("$abs_path")
        return
    fi

    # If it's an exact directory
    if [[ -d "$abs_path" ]]; then
        # Directory with trailing / or not — collect .md files or treat as spec dir
        if [[ -f "$abs_path/spec.md" || -f "$abs_path/epic.md" ]]; then
            # It's a spec/epic directory
            RESOLVED_PATHS+=("$abs_path")
        else
            # It's a docs directory — collect all .md files (non-recursive)
            local found=0
            for f in "$abs_path"/*.md; do
                if [[ -f "$f" ]]; then
                    local bname=$(basename "$f")
                    # Skip README.md and index files
                    [[ "$bname" == "README.md" || "$bname" == "index.md" || "$bname" == "_template.md" ]] && continue
                    RESOLVED_PATHS+=("$f")
                    found=$((found + 1))
                fi
            done
            if [[ $found -eq 0 ]]; then
                WARNINGS+=("Directory $input: no .md files found, skipping")
            fi
        fi
        return
    fi

    # Try glob expansion
    local glob_results=()
    local match
    for match in $abs_path; do
        [[ -e "$match" ]] && glob_results+=("$match")
    done

    if [[ ${#glob_results[@]} -eq 0 ]]; then
        WARNINGS+=("Path $input: no matches found, skipping")
        return
    fi

    for match in "${glob_results[@]}"; do
        if [[ -d "$match" ]]; then
            if [[ -f "$match/spec.md" || -f "$match/epic.md" ]]; then
                RESOLVED_PATHS+=("$match")
            else
                # Directory of docs
                for f in "$match"/*.md; do
                    [[ -f "$f" ]] && RESOLVED_PATHS+=("$f")
                done
            fi
        elif [[ -f "$match" ]]; then
            local bname=$(basename "$match")
            [[ "$bname" == "README.md" || "$bname" == "index.md" || "$bname" == "_template.md" ]] && continue
            RESOLVED_PATHS+=("$match")
        fi
    done
}

# --- Resolve all inputs ---

if [[ ${#INPUTS[@]} -eq 0 ]]; then
    ERRORS+=("No targets provided. Usage: cross-audit-setup.sh 045 046 docs/fixes/")
    if $JSON_MODE; then
        printf '{"REPO_ROOT":"%s","CURRENT_BRANCH":"%s","FEATURE_DIR":"%s","AUDIT_TARGETS":[],"WARNINGS":[],"ERRORS":["%s"]}\n' \
            "$REPO_ROOT" "$CURRENT_BRANCH" "$FEATURE_DIR" "${ERRORS[0]}"
    else
        echo "ERROR: ${ERRORS[0]}" >&2
    fi
    exit 1
fi

for input in "${INPUTS[@]}"; do
    case $(classify_input "$input") in
        feature_number) resolve_feature_number "$input" ;;
        feature_range)  resolve_feature_range "$input" ;;
        all_features)   resolve_all_features ;;
        path)           resolve_path "$input" ;;
    esac
done

# Deduplicate resolved paths
DEDUPED=()
_seen=""
for p in "${RESOLVED_PATHS[@]}"; do
    p="${p%/}"
    case "$_seen" in
        *"|$p|"*) ;;  # already seen
        *) DEDUPED+=("$p"); _seen="${_seen}|$p|" ;;
    esac
done

# --- Build target objects ---

detect_type() {
    local path="$1"

    if [[ -d "$path" ]]; then
        [[ -f "$path/epic.md" ]] && echo "epic" && return
        [[ -f "$path/spec.md" ]] && echo "spec" && return
        echo "unknown_dir" && return
    fi

    # It's a file — detect by parent directory
    local parent
    parent=$(basename "$(dirname "$path")")
    case "$parent" in
        fixes)   echo "fix" ;;
        adr)     echo "adr" ;;
        backlog) echo "backlog" ;;
        *)       echo "doc" ;;
    esac
}

extract_number() {
    local path="$1"
    local bname
    bname=$(basename "$path")
    # Try NNN- prefix (spec/epic dirs)
    if [[ "$bname" =~ ^([0-9]{3})- ]]; then
        echo "${BASH_REMATCH[1]}"
        return
    fi
    # Try ADR number: 007-...
    if [[ "$bname" =~ ^([0-9]{3})- ]]; then
        echo "${BASH_REMATCH[1]}"
        return
    fi
    echo ""
}

TARGETS_JSON=""
TARGET_COUNT=0

for target_path in "${DEDUPED[@]}"; do
    target_type=$(detect_type "$target_path")
    target_name=$(basename "$target_path")
    target_number=$(extract_number "$target_path")

    # Type-specific metadata
    has_spec="false"
    has_plan="false"
    has_research="false"
    has_data_model="false"
    has_contracts="false"
    has_epic="false"
    sub_spec_count=0
    primary_file=""
    spec_file=""
    plan_file=""
    data_model_file=""
    contracts_dir=""

    case "$target_type" in
        epic)
            has_epic="true"
            spec_file="$target_path/epic.md"
            [[ -f "$target_path/spec.md" ]] && spec_file="$target_path/spec.md" && has_spec="true"
            has_spec="true"  # epic.md counts as spec
            plan_file="$target_path/plan.md"
            [[ -f "$plan_file" ]] && has_plan="true"
            # data-model: prefer data-model-epic.md, fallback to data-model.md
            if [[ -f "$target_path/data-model-epic.md" ]]; then
                data_model_file="$target_path/data-model-epic.md"
                has_data_model="true"
            elif [[ -f "$target_path/data-model.md" ]]; then
                data_model_file="$target_path/data-model.md"
                has_data_model="true"
            fi
            [[ -f "$target_path/research.md" ]] && has_research="true"
            # shared-contracts or contracts
            for cdir in "$target_path/shared-contracts" "$target_path/contracts"; do
                if [[ -d "$cdir" && -n "$(ls -A "$cdir" 2>/dev/null)" ]]; then
                    has_contracts="true"
                    contracts_dir="$cdir"
                    break
                fi
            done
            # Count sub-specs
            for phase_dir in "$target_path"/phase-*/; do
                [[ -f "${phase_dir}spec.md" ]] && sub_spec_count=$((sub_spec_count + 1))
            done
            primary_file="$spec_file"
            ;;
        spec)
            spec_file="$target_path/spec.md"
            has_spec="true"
            plan_file="$target_path/plan.md"
            [[ -f "$plan_file" ]] && has_plan="true"
            data_model_file="$target_path/data-model.md"
            [[ -f "$data_model_file" ]] && has_data_model="true"
            [[ -f "$target_path/research.md" ]] && has_research="true"
            for cdir in "$target_path/shared-contracts" "$target_path/contracts"; do
                if [[ -d "$cdir" && -n "$(ls -A "$cdir" 2>/dev/null)" ]]; then
                    has_contracts="true"
                    contracts_dir="$cdir"
                    break
                fi
            done
            primary_file="$spec_file"
            ;;
        fix|adr|backlog|doc)
            # Single file target
            primary_file="$target_path"
            has_spec="true"  # the file itself is the artifact to read
            spec_file="$target_path"
            ;;
        unknown_dir)
            WARNINGS+=("$target_name: directory without spec.md or epic.md, skipping")
            continue
            ;;
    esac

    if [[ -n "$TARGETS_JSON" ]]; then
        TARGETS_JSON="$TARGETS_JSON,"
    fi

    # Escape paths for JSON (backslashes on Windows)
    esc_dir="${target_path//\\/\\\\}"
    esc_spec="${spec_file//\\/\\\\}"
    esc_plan="${plan_file//\\/\\\\}"
    esc_dm="${data_model_file//\\/\\\\}"
    esc_cdir="${contracts_dir//\\/\\\\}"
    esc_primary="${primary_file//\\/\\\\}"

    TARGETS_JSON="$TARGETS_JSON{\"number\":\"$target_number\",\"name\":\"$target_name\",\"type\":\"$target_type\",\"dir\":\"$esc_dir\",\"primary\":\"$esc_primary\",\"spec\":\"$esc_spec\",\"plan\":\"$esc_plan\",\"data_model\":\"$esc_dm\",\"has_plan\":$has_plan,\"has_research\":$has_research,\"has_data_model\":$has_data_model,\"has_contracts\":$has_contracts,\"contracts_dir\":\"$esc_cdir\",\"has_epic\":$has_epic,\"sub_spec_count\":$sub_spec_count}"
    TARGET_COUNT=$((TARGET_COUNT + 1))
done

# Build warnings/errors JSON arrays
json_array() {
    local result=""
    for item in "$@"; do
        [[ -n "$result" ]] && result="$result,"
        local escaped
        escaped="${item//\\/\\\\}"
        escaped="${escaped//\"/\\\"}"
        result="$result\"$escaped\""
    done
    echo "$result"
}

WARNINGS_JSON=$(json_array "${WARNINGS[@]}")
ERRORS_JSON=$(json_array "${ERRORS[@]}")

if $JSON_MODE; then
    printf '{"REPO_ROOT":"%s","CURRENT_BRANCH":"%s","FEATURE_DIR":"%s","MODE":"%s","TARGET_COUNT":%d,"AUDIT_TARGETS":[%s],"WARNINGS":[%s],"ERRORS":[%s]}\n' \
        "$REPO_ROOT" "$CURRENT_BRANCH" "$FEATURE_DIR" "$AUDIT_MODE" "$TARGET_COUNT" "$TARGETS_JSON" "$WARNINGS_JSON" "$ERRORS_JSON"
else
    echo "REPO_ROOT: $REPO_ROOT"
    echo "BRANCH: $CURRENT_BRANCH"
    echo "FEATURE_DIR: $FEATURE_DIR"
    echo "TARGETS ($TARGET_COUNT):"
    for target_path in "${DEDUPED[@]}"; do
        target_type=$(detect_type "$target_path")
        target_name=$(basename "$target_path")
        echo "  [$target_type] $target_name"
    done
    if [[ ${#WARNINGS[@]} -gt 0 ]]; then
        echo "WARNINGS:"
        for w in "${WARNINGS[@]}"; do
            echo "  $w"
        done
    fi
fi
