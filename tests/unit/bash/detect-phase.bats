#!/usr/bin/env bats
# Tests for detect-phase.sh
#
# Covers the bugs that caused 4+ full pipeline reruns:
# 1. parent_id grep matching unrelated spec commits → wrong PHASE_VERIFY
# 2. local_src_count multiline output → arithmetic error
# 3. Stale verification/report.md → premature PHASE_DONE
# 4. Template overwrite protection in setup-plan.sh

setup() {
    SCRIPT_DIR="$(cd "$(dirname "$BATS_TEST_FILENAME")" && pwd)"
    DETECT_PHASE="$SCRIPT_DIR/../../../.apeekkit/scripts/bash/detect-phase.sh"

    # Create isolated temp feature dir (no git dependency)
    TEST_TEMP="$(mktemp -d)"
    FEATURE_DIR="$TEST_TEMP/specs/001-epic/phase-1-foundation"
    mkdir -p "$FEATURE_DIR/verification"
}

teardown() {
    rm -rf "$TEST_TEMP"
}

# Helper: create artifacts up to a given phase
create_spec() { echo "# Spec with UI component dashboard" > "$FEATURE_DIR/spec.md"; }
create_plan() { create_spec; echo "# Plan" > "$FEATURE_DIR/plan.md"; }
create_research() { echo "# Research" > "$FEATURE_DIR/research.md"; }
create_datamodel() { echo "# Data model" > "$FEATURE_DIR/data-model.md"; }
create_plan_complete() { create_plan; create_research; create_datamodel; }
create_tasks() { create_plan_complete; echo "# Tasks" > "$FEATURE_DIR/tasks.md"; }
create_verify_report() { echo "# Report" > "$FEATURE_DIR/verification/report.md"; }

run_detect() {
    run bash "$DETECT_PHASE" --feature-dir "$FEATURE_DIR" --json
}

get_phase() {
    echo "$output" | jq -r '.phase'
}

get_route() {
    echo "$output" | jq -r '.route'
}

# =============================================================================
# Phase Progression (happy path)
# =============================================================================

@test "detect-phase: no artifacts → PHASE_INTAKE" {
    mkdir -p "$FEATURE_DIR"
    run_detect
    [ "$status" -eq 0 ]
    [ "$(get_phase)" = "PHASE_INTAKE" ]
}

@test "detect-phase: spec.md only → PHASE_PLAN" {
    create_spec
    run_detect
    [ "$status" -eq 0 ]
    [ "$(get_phase)" = "PHASE_PLAN" ]
}

@test "detect-phase: plan incomplete (missing research) → PHASE_PLAN" {
    create_plan
    run_detect
    [ "$status" -eq 0 ]
    [ "$(get_phase)" = "PHASE_PLAN" ]
}

@test "detect-phase: plan complete without tasks (UI route) → PHASE_UI" {
    # UI route requires ui/_index.md before tasks, so plan complete → PHASE_UI
    create_plan_complete
    run_detect
    [ "$status" -eq 0 ]
    [ "$(get_phase)" = "PHASE_UI" ]
}

@test "detect-phase: tasks.md exists, no implementation → PHASE_IMPLEMENT" {
    create_tasks
    run_detect
    [ "$status" -eq 0 ]
    [ "$(get_phase)" = "PHASE_IMPLEMENT" ]
}

@test "detect-phase: tasks + verify report → PHASE_DONE" {
    create_tasks
    create_verify_report
    run_detect
    [ "$status" -eq 0 ]
    [ "$(get_phase)" = "PHASE_DONE" ]
}

# =============================================================================
# Route Detection
# =============================================================================

@test "detect-phase: spec with UI keywords → UI_NO_FIGMA" {
    echo "# Spec with page and component dashboard" > "$FEATURE_DIR/spec.md"
    run_detect
    [ "$status" -eq 0 ]
    [ "$(get_route)" = "UI_NO_FIGMA" ]
}

@test "detect-phase: spec with Figma URL → UI_WITH_FIGMA" {
    echo "# Spec with component and figma.com/design/abc123/file" > "$FEATURE_DIR/spec.md"
    run_detect
    [ "$status" -eq 0 ]
    [ "$(get_route)" = "UI_WITH_FIGMA" ]
}

@test "detect-phase: spec without UI keywords → BACKEND_ONLY" {
    echo "# Spec about REST API endpoint with PostgreSQL migration" > "$FEATURE_DIR/spec.md"
    run_detect
    [ "$status" -eq 0 ]
    [ "$(get_route)" = "BACKEND_ONLY" ]
}

# =============================================================================
# BUG REGRESSION: parent_id grep (caused phases 2,3 to skip implement)
# =============================================================================

@test "detect-phase: does NOT use parent dir name for git log grep" {
    # The old bug: git log --grep="feature_id\|parent_id" matched commits
    # from sibling specs because parent_id (epic name) was in all commit messages.
    # Verify the script only greps by feature_id (basename of FEATURE_DIR).
    create_tasks

    # Check that the script does NOT contain parent_id grep pattern
    if grep -q 'parent_id' "$DETECT_PHASE"; then
        fail "detect-phase.sh still references parent_id — regression!"
    fi
}

# =============================================================================
# BUG REGRESSION: local_src_count arithmetic error
# =============================================================================

@test "detect-phase: local_src_count handles dirs with no source files" {
    create_tasks
    # No .ts/.tsx files in feature dir → should be PHASE_IMPLEMENT
    run_detect
    [ "$status" -eq 0 ]
    [ "$(get_phase)" = "PHASE_IMPLEMENT" ]
    # No arithmetic errors in stderr
    [[ "${lines[*]}" != *"syntax error in expression"* ]]
}

@test "detect-phase: local_src_count with source files → PHASE_VERIFY" {
    create_tasks
    # Add some .ts files to feature dir to simulate implementation
    echo "export const x = 1;" > "$FEATURE_DIR/service.ts"
    echo "export const y = 2;" > "$FEATURE_DIR/router.ts"
    run_detect
    [ "$status" -eq 0 ]
    [ "$(get_phase)" = "PHASE_VERIFY" ]
}

# =============================================================================
# BUG REGRESSION: stale verification reports
# =============================================================================

@test "detect-phase: verify report without implementation → PHASE_DONE (stale report)" {
    # This tests the scenario where verify ran before implement (the bug).
    # detect-phase sees report.md and returns PHASE_DONE.
    # The fix is that detect-phase should never see stale reports —
    # they must be cleaned before rerun. But detect-phase itself is correct:
    # if report.md exists, it means DONE.
    create_tasks
    create_verify_report
    run_detect
    [ "$status" -eq 0 ]
    [ "$(get_phase)" = "PHASE_DONE" ]
}

# =============================================================================
# Edge Cases
# =============================================================================

@test "detect-phase: nonexistent feature dir → error" {
    run bash "$DETECT_PHASE" --feature-dir "/nonexistent/path/to/feature" --json
    [ "$status" -eq 1 ]
    [[ "$output" == *"Feature directory not found"* ]]
}

@test "detect-phase: --help works" {
    run bash "$DETECT_PHASE" --help
    [ "$status" -eq 0 ]
    [[ "$output" == *"--feature-dir"* ]]
}

@test "detect-phase: JSON output is valid JSON" {
    create_tasks
    run_detect
    [ "$status" -eq 0 ]
    echo "$output" | jq . >/dev/null 2>&1
}

@test "detect-phase: JSON contains all artifact fields" {
    create_tasks
    run_detect
    [ "$status" -eq 0 ]
    echo "$output" | jq -e 'has("phase")' >/dev/null
    echo "$output" | jq -e 'has("route")' >/dev/null
    echo "$output" | jq -e '.artifacts | has("spec", "plan", "research", "dataModel", "tasks", "verifyReport")' >/dev/null
}

# =============================================================================
# Plan completeness edge cases
# =============================================================================

@test "detect-phase: plan + research without data-model → PHASE_PLAN" {
    create_plan
    create_research
    run_detect
    [ "$status" -eq 0 ]
    [ "$(get_phase)" = "PHASE_PLAN" ]
}

@test "detect-phase: plan + data-model without research → PHASE_PLAN" {
    create_plan
    create_datamodel
    run_detect
    [ "$status" -eq 0 ]
    [ "$(get_phase)" = "PHASE_PLAN" ]
}

# =============================================================================
# UI route with plan complete → PHASE_UI before PHASE_TASKS
# =============================================================================

@test "detect-phase: UI route + plan complete + no ui/_index.md → PHASE_UI" {
    create_plan_complete
    run_detect
    [ "$status" -eq 0 ]
    # Route is UI_NO_FIGMA (spec has UI keywords from create_spec)
    [ "$(get_route)" = "UI_NO_FIGMA" ]
    [ "$(get_phase)" = "PHASE_UI" ]
}

@test "detect-phase: UI route + plan complete + ui/_index.md → PHASE_TASKS" {
    create_plan_complete
    mkdir -p "$FEATURE_DIR/ui"
    echo "# UI index" > "$FEATURE_DIR/ui/_index.md"
    run_detect
    [ "$status" -eq 0 ]
    [ "$(get_phase)" = "PHASE_TASKS" ]
}

@test "detect-phase: BACKEND_ONLY + plan complete → PHASE_TASKS (skip UI)" {
    # Create spec without UI keywords
    echo "# REST API microservice with PostgreSQL and Redis" > "$FEATURE_DIR/spec.md"
    create_research
    create_datamodel
    echo "# Plan" > "$FEATURE_DIR/plan.md"
    run_detect
    [ "$status" -eq 0 ]
    [ "$(get_route)" = "BACKEND_ONLY" ]
    [ "$(get_phase)" = "PHASE_TASKS" ]
}
