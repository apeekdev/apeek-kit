#!/usr/bin/env bats
# Tests for parse-tasks.sh

setup() {
    SCRIPT_DIR="$(cd "$(dirname "$BATS_TEST_FILENAME")" && pwd)"
    FIXTURES_DIR="$SCRIPT_DIR/../fixtures"
    SCRIPT_PATH="$SCRIPT_DIR/../../../.apeekkit/scripts/bash/parse-tasks.sh"
    
    # Create temp directory with proper feature structure
    TEST_TEMP="$(mktemp -d)"
    mkdir -p "$TEST_TEMP/001-test-feature"
    cp "$FIXTURES_DIR/tasks-sample.md" "$TEST_TEMP/001-test-feature/tasks.md"
}

teardown() {
    rm -rf "$TEST_TEMP"
}

# Helper
run_parse_tasks() {
    run bash "$SCRIPT_PATH" --feature-dir "$TEST_TEMP/001-test-feature" "$@"
}

# =============================================================================
# Basic Functionality Tests
# =============================================================================

@test "parse-tasks: shows help with --help" {
    run bash "$SCRIPT_PATH" --help
    [ "$status" -eq 0 ]
    [[ "$output" == *"Usage:"* ]]
    [[ "$output" == *"--feature-dir"* ]]
}

@test "parse-tasks: exits with error when --feature-dir not provided" {
    run bash "$SCRIPT_PATH"
    [ "$status" -eq 1 ]
    [[ "$output" == *"Missing --feature-dir"* ]]
}

@test "parse-tasks: exits with error when tasks.md not found" {
    run bash "$SCRIPT_PATH" --feature-dir "/nonexistent/path"
    [ "$status" -eq 1 ]
    [[ "$output" == *"tasks.md not found"* ]]
}

@test "parse-tasks: parses tasks.md successfully" {
    run_parse_tasks
    [ "$status" -eq 0 ]
    
    # Should return valid JSON
    echo "$output" | jq . >/dev/null 2>&1
    [ $? -eq 0 ]
}

# =============================================================================
# Task Parsing Tests
# =============================================================================

@test "parse-tasks: counts total tasks correctly" {
    run_parse_tasks
    [ "$status" -eq 0 ]
    
    # Our fixture has 14 tasks
    total=$(echo "$output" | jq -r '.stats.total // .total')
    [ "$total" -eq 14 ]
}

@test "parse-tasks: identifies completed tasks" {
    run_parse_tasks
    [ "$status" -eq 0 ]
    
    # Fixture has 6 completed tasks: T001, T002, T004, T006, T010, T013
    completed=$(echo "$output" | jq -r '.stats.completed // .completed')
    [ "$completed" -eq 6 ]
}

@test "parse-tasks: identifies pending tasks" {
    run_parse_tasks
    [ "$status" -eq 0 ]
    
    # Fixture has 8 pending tasks
    pending=$(echo "$output" | jq -r '.stats.pending // .pending')
    [ "$pending" -eq 8 ]
}

# =============================================================================
# Filtering Tests
# =============================================================================

@test "parse-tasks: filters by status=completed" {
    run_parse_tasks --status completed
    [ "$status" -eq 0 ]
    
    # All returned tasks should be completed
    count=$(echo "$output" | jq -r '.tasks | length')
    [ "$count" -eq 6 ]
}

@test "parse-tasks: filters by status=pending" {
    run_parse_tasks --status pending
    [ "$status" -eq 0 ]
    
    count=$(echo "$output" | jq -r '.tasks | length')
    [ "$count" -eq 8 ]
}

@test "parse-tasks: filters by story ID" {
    run_parse_tasks --story US1
    [ "$status" -eq 0 ]
    
    # US1 has 5 tasks: T006, T007, T008, T009, T010
    count=$(echo "$output" | jq -r '.tasks | length')
    [ "$count" -eq 5 ]
}

@test "parse-tasks: filters by specific task ID" {
    run_parse_tasks --task-id T001
    [ "$status" -eq 0 ]
    
    # Should return exactly one task
    count=$(echo "$output" | jq -r '.tasks | length')
    [ "$count" -eq 1 ]
    
    # Task text should match
    [[ "$output" == *"Create project structure"* ]]
}

# =============================================================================
# Summary Tests
# =============================================================================

@test "parse-tasks: --summary returns statistics only" {
    run_parse_tasks --summary
    [ "$status" -eq 0 ]
    
    # Should have stats
    [[ "$output" == *'"total":'* ]] || [[ "$output" == *'"stats":'* ]]
    [[ "$output" == *'"completed":'* ]]
    [[ "$output" == *'"pending":'* ]]
}

# =============================================================================
# Risk Classification Tests
# =============================================================================

@test "parse-tasks: classifies security tasks as critical" {
    run_parse_tasks
    [ "$status" -eq 0 ]
    
    # T006 mentions "security" -> should be critical
    risk=$(echo "$output" | jq -r '.tasks[] | select(.text | contains("security")) | .risk // .risk_level' | head -1)
    [ "$risk" = "critical" ]
}

@test "parse-tasks: classifies database tasks as high risk" {
    run_parse_tasks
    [ "$status" -eq 0 ]
    
    # T002 mentions "database" -> should be high
    risk=$(echo "$output" | jq -r '.tasks[] | select(.text | contains("database")) | .risk // .risk_level' | head -1)
    [ "$risk" = "high" ]
}

@test "parse-tasks: classifies repository tasks as medium risk" {
    run_parse_tasks
    [ "$status" -eq 0 ]
    
    # T011 mentions "repository" -> should be medium
    risk=$(echo "$output" | jq -r '.tasks[] | select(.text | contains("repository")) | .risk // .risk_level' | head -1)
    [ "$risk" = "medium" ]
}

# =============================================================================
# Hierarchy Tests
# =============================================================================

@test "parse-tasks: extracts phase information" {
    run_parse_tasks
    [ "$status" -eq 0 ]
    
    # Tasks T001-T005 should be in Phase 1
    phase=$(echo "$output" | jq -r '.tasks[] | select(.id == "T001" or .task_id == "T001") | .phase' | head -1)
    [[ "$phase" == *"Phase1"* ]] || [[ "$phase" == *"Phase 1"* ]]
}

@test "parse-tasks: extracts story information" {
    run_parse_tasks
    [ "$status" -eq 0 ]
    
    # T006 should be in US1
    story=$(echo "$output" | jq -r '.tasks[] | select(.text | contains("User entity")) | .story // .story_id' | head -1)
    [ "$story" = "US1" ]
}

@test "parse-tasks: extracts category information" {
    run_parse_tasks
    [ "$status" -eq 0 ]
    
    # T001 should be in "Infrastructure" category
    category=$(echo "$output" | jq -r '.tasks[] | select(.text | contains("project structure")) | .category' | head -1)
    [[ "$category" == *"Infrastructure"* ]]
}

# =============================================================================
# Edge Cases
# =============================================================================

@test "parse-tasks: handles empty tasks.md" {
    echo "# Empty Tasks" > "$TEST_TEMP/001-test-feature/tasks.md"
    
    run_parse_tasks
    [ "$status" -eq 0 ]
    
    total=$(echo "$output" | jq -r '.stats.total // .total // 0')
    [ "$total" -eq 0 ]
}

@test "parse-tasks: handles tasks without phase/story context" {
    cat > "$TEST_TEMP/001-test-feature/tasks.md" << 'EOF'
# Tasks

- [x] Standalone task 1
- [ ] Standalone task 2
EOF
    
    run_parse_tasks
    [ "$status" -eq 0 ]
    
    total=$(echo "$output" | jq -r '.stats.total // .total')
    [ "$total" -eq 2 ]
}

@test "parse-tasks: handles mixed checkbox formats" {
    cat > "$TEST_TEMP/001-test-feature/tasks.md" << 'EOF'
# Tasks

- [x] Completed with lowercase x
- [X] Completed with uppercase X
- [ ] Not completed
EOF
    
    run_parse_tasks
    [ "$status" -eq 0 ]
    
    completed=$(echo "$output" | jq -r '.stats.completed // .completed')
    [ "$completed" -eq 2 ]
}
