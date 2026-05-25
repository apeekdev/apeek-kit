#!/usr/bin/env bats
# Smoke test: FIX-027 wiring check
#
# Verifies all 8 integration points exist without running pipeline.
# Run BEFORE epic run to catch missing wiring early.

setup() {
    SCRIPT_DIR="$(cd "$(dirname "$BATS_TEST_FILENAME")" && pwd)"
    ROOT="$SCRIPT_DIR/../../.."
}

# =============================================================================
# Templates — source of truth for LLM agents
# =============================================================================

@test "wiring: plan-template.md has Test Strategy section" {
    grep -q "## Test Strategy" "$ROOT/.apeekkit/templates/plan-template.md"
}

@test "wiring: plan-template has Unit Tests table" {
    grep -q "### Unit Tests" "$ROOT/.apeekkit/templates/plan-template.md"
}

@test "wiring: plan-template has Integration Tests table" {
    grep -q "### Integration Tests" "$ROOT/.apeekkit/templates/plan-template.md"
}

@test "wiring: plan-template has Safety Tests section" {
    grep -q "### Safety Tests" "$ROOT/.apeekkit/templates/plan-template.md"
}

@test "wiring: plan-template has Coverage Target" {
    grep -q "### Coverage Target" "$ROOT/.apeekkit/templates/plan-template.md"
}

@test "wiring: tasks-template has NO 'OPTIONAL' in test headers" {
    ! grep -q "OPTIONAL - only if tests requested" "$ROOT/.apeekkit/templates/tasks-template.md"
}

@test "wiring: tasks-template has [TEST:] marker examples" {
    grep -q '\[TEST:' "$ROOT/.apeekkit/templates/tasks-template.md"
}

@test "wiring: tasks-template has [FR:] marker examples" {
    grep -q '\[FR:' "$ROOT/.apeekkit/templates/tasks-template.md"
}

@test "wiring: tasks-template has ONE-per-service prohibition" {
    grep -q "ONE test task per service" "$ROOT/.apeekkit/templates/tasks-template.md"
}

# =============================================================================
# Commands — LLM agent instructions
# =============================================================================

@test "wiring: apeekkit.plan has Test Strategy fill instruction" {
    grep -q "Fill Test Strategy" "$ROOT/.claude/commands/apeekkit.plan.md"
}

@test "wiring: apeekkit.plan references constitution for test requirements" {
    grep -q "constitution" "$ROOT/.claude/commands/apeekkit.plan.md"
}

@test "wiring: apeekkit.tasks reads plan Test Strategy" {
    grep -q "Test Strategy" "$ROOT/.claude/commands/apeekkit.tasks.md"
}

@test "wiring: apeekkit.tasks has ONE-per-service instruction" {
    grep -q "ONE test task per service" "$ROOT/.claude/commands/apeekkit.tasks.md"
}

@test "wiring: apeekkit.tasks has [TEST:Tnnn][FR:FR-NNN] instruction" {
    grep -q '\[TEST:Tnnn\]' "$ROOT/.claude/commands/apeekkit.tasks.md"
}

@test "wiring: apeekkit.fix has reactive regression test step" {
    grep -q "Reactive Regression Test" "$ROOT/.claude/commands/apeekkit.fix.md"
}

@test "wiring: apeekkit.fix references cross-phase BF-*" {
    grep -q "cross-phase" "$ROOT/.claude/commands/apeekkit.fix.md"
}

@test "wiring: apeekkit.verify-structural has 15d-1 (task-level)" {
    grep -q "15d-1" "$ROOT/.claude/commands/apeekkit.verify-structural.md"
}

@test "wiring: apeekkit.verify-structural has 15d-2 (file-level)" {
    grep -q "15d-2" "$ROOT/.claude/commands/apeekkit.verify-structural.md"
}

@test "wiring: apeekkit.verify-structural has 15d-3 (assertion quality)" {
    grep -q "15d-3" "$ROOT/.claude/commands/apeekkit.verify-structural.md"
}

@test "wiring: apeekkit.verify-structural has sampling mode" {
    grep -q "SAMPLING" "$ROOT/.claude/commands/apeekkit.verify-structural.md"
}

@test "wiring: apeekkit.verify-structural has safety guard" {
    grep -q "missing_safety_test" "$ROOT/.claude/commands/apeekkit.verify-structural.md"
}

@test "wiring: apeekkit.verify-structural has confidence gating" {
    grep -q "confidence" "$ROOT/.claude/commands/apeekkit.verify-structural.md"
}

# =============================================================================
# Bash scripts — mechanical enforcement
# =============================================================================

@test "wiring: check-prerequisites includes plan.md in AVAILABLE_DOCS" {
    grep -q 'IMPL_PLAN.*docs+=.*plan.md' "$ROOT/.apeekkit/scripts/bash/check-prerequisites.sh"
}

@test "wiring: orchestrate-headless-epic has coverage gate" {
    grep -q "Test Strategy" "$ROOT/.apeekkit/scripts/bash/orchestrate-headless-epic.sh"
}

@test "wiring: coverage gate checks CRITICAL/HIGH only" {
    grep -q "CRITICAL\|HIGH" "$ROOT/.apeekkit/scripts/bash/orchestrate-headless-epic.sh"
}

# =============================================================================
# Cross-references — data flows correctly between components
# =============================================================================

@test "wiring: plan template FR refs column matches tasks marker format" {
    # Plan has "FR Refs" column, tasks expects [FR:FR-NNN]
    grep -q "FR Refs" "$ROOT/.apeekkit/templates/plan-template.md"
    grep -q "FR:FR-NNN" "$ROOT/.claude/commands/apeekkit.tasks.md"
}

@test "wiring: verify reads plan.md AND tasks.md" {
    # verify needs both: plan for Test Strategy, tasks for [TEST:] markers
    grep -q 'plan.md' "$ROOT/.apeekkit/scripts/bash/check-prerequisites.sh"
    grep -q 'tasks.md' "$ROOT/.apeekkit/scripts/bash/check-prerequisites.sh"
}

@test "wiring: fix Step 7b comes after Step 7 (anti-pattern scan)" {
    local step7_line step7b_line
    step7_line=$(grep -n "Anti-Pattern Scan" "$ROOT/.claude/commands/apeekkit.fix.md" | head -1 | cut -d: -f1)
    step7b_line=$(grep -n "Reactive Regression Test" "$ROOT/.claude/commands/apeekkit.fix.md" | head -1 | cut -d: -f1)
    [[ "$step7b_line" -gt "$step7_line" ]]
}
