#!/usr/bin/env bats
# Tests for orchestrate-headless-epic.sh coverage gate (FIX-027)
#
# Tests the coverage gate logic in isolation by extracting
# the plan parsing + test file detection pattern.

setup() {
    TEST_TEMP="$(mktemp -d)"
    REPO_ROOT="$TEST_TEMP/repo"
    mkdir -p "$REPO_ROOT/server/src/services"
    mkdir -p "$REPO_ROOT/server/src/ws"
    mkdir -p "$REPO_ROOT/server/src/ai"

    SPEC_DIR="$TEST_TEMP/specs/001-test/phase-1"
    mkdir -p "$SPEC_DIR"
}

teardown() {
    rm -rf "$TEST_TEMP"
}

# Helper: create plan.md with Test Strategy
create_plan_with_strategy() {
    cat > "$SPEC_DIR/plan.md" << 'PLAN'
## Test Strategy

### Unit Tests (per service)

| Service File | Test Priority | FR Refs | Key Scenarios |
|-------------|---------------|---------|---------------|
| handlers.ts | CRITICAL | FR-001 | intent routing |
| ai.service.ts | HIGH | FR-003 | sliding window |
| users.service.ts | MEDIUM | FR-005 | CRUD |
PLAN
}

# Helper: count missing tests using same logic as coverage gate
run_coverage_check() {
    local plan_file="$SPEC_DIR/plan.md"
    local missing=0

    if [[ -f "$plan_file" ]] && grep -q "## Test Strategy" "$plan_file" 2>/dev/null; then
        while IFS='|' read -r _ svc priority _; do
            svc=$(echo "$svc" | tr -d ' ')
            priority=$(echo "$priority" | tr -d ' ')
            if [[ -n "$svc" && "$svc" != "ServiceFile" && ("$priority" == "CRITICAL" || "$priority" == "HIGH") ]]; then
                local svc_base="${svc%.ts}"
                svc_base="${svc_base%.service}"
                svc_base="${svc_base%.handler}"
                if ! find "$REPO_ROOT" -path "*/node_modules" -prune -o \( -name "*${svc_base}*test*" -o -name "*${svc_base}*spec*" \) -print 2>/dev/null | grep -q .; then
                    missing=$((missing + 1))
                fi
            fi
        done < <({ grep -E '^\|' "$plan_file" | grep -v "Service File" | grep -v "\-\-\-"; } 2>/dev/null)
    fi
    echo "$missing"
}

# =============================================================================
# Tests
# =============================================================================

@test "coverage-gate: no plan.md → 0 missing (skip gate)" {
    result=$(run_coverage_check)
    [ "$result" -eq 0 ]
}

@test "coverage-gate: plan without Test Strategy → 0 missing (skip gate)" {
    echo "# Plan without strategy" > "$SPEC_DIR/plan.md"
    result=$(run_coverage_check)
    [ "$result" -eq 0 ]
}

@test "coverage-gate: all CRITICAL/HIGH services have tests → 0 missing" {
    create_plan_with_strategy
    # Create test files for CRITICAL and HIGH services
    echo "test" > "$REPO_ROOT/server/src/ws/handlers.test.ts"
    echo "test" > "$REPO_ROOT/server/src/ai/ai.service.test.ts"
    result=$(run_coverage_check)
    [ "$result" -eq 0 ]
}

@test "coverage-gate: missing test for CRITICAL service → 1 missing" {
    create_plan_with_strategy
    # Only HIGH has test, CRITICAL missing
    echo "test" > "$REPO_ROOT/server/src/ai/ai.service.test.ts"
    result=$(run_coverage_check)
    [ "$result" -eq 1 ]
}

@test "coverage-gate: both CRITICAL and HIGH missing → 2 missing" {
    create_plan_with_strategy
    # No test files at all
    result=$(run_coverage_check)
    [ "$result" -eq 2 ]
}

@test "coverage-gate: MEDIUM services not checked → 0 missing even without test" {
    create_plan_with_strategy
    # Create tests for CRITICAL and HIGH only, MEDIUM (users.service.ts) has no test
    echo "test" > "$REPO_ROOT/server/src/ws/handlers.test.ts"
    echo "test" > "$REPO_ROOT/server/src/ai/ai.service.test.ts"
    result=$(run_coverage_check)
    [ "$result" -eq 0 ]
}

@test "coverage-gate: test in __tests__ dir also counts" {
    create_plan_with_strategy
    mkdir -p "$REPO_ROOT/server/src/ws/__tests__"
    echo "test" > "$REPO_ROOT/server/src/ws/__tests__/handlers.test.ts"
    echo "test" > "$REPO_ROOT/server/src/ai/ai.service.test.ts"
    result=$(run_coverage_check)
    [ "$result" -eq 0 ]
}
