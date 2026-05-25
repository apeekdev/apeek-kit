#!/usr/bin/env bats
# Tests for validate-ui-specs.sh

setup() {
    SCRIPT_DIR="$(cd "$(dirname "$BATS_TEST_FILENAME")" && pwd)"
    FIXTURES_DIR="$SCRIPT_DIR/../fixtures/ui"
    SCRIPT_PATH="$SCRIPT_DIR/../../../.apeekkit/scripts/bash/validate-ui-specs.sh"

    # Create temp directory for tests
    TEST_TEMP="$(mktemp -d)"

    # Copy fixtures to temp
    cp -r "$FIXTURES_DIR"/* "$TEST_TEMP/" 2>/dev/null || true
}

teardown() {
    rm -rf "$TEST_TEMP"
}

# =============================================================================
# Basic Functionality Tests
# =============================================================================

@test "validate-ui-specs: shows help with --help" {
    run bash "$SCRIPT_PATH" --help
    [ "$status" -eq 0 ]
    [[ "$output" == *"Usage:"* ]]
    [[ "$output" == *"--ui-dir"* ]]
}

@test "validate-ui-specs: exits with error when --ui-dir not provided" {
    run bash "$SCRIPT_PATH"
    [ "$status" -eq 1 ]
    [[ "$output" == *"--ui-dir is required"* ]]
}

@test "validate-ui-specs: exits with error when ui-dir doesn't exist" {
    run bash "$SCRIPT_PATH" --ui-dir "/nonexistent/path"
    [ "$status" -eq 1 ]
    [[ "$output" == *"does not exist"* ]]
}

@test "validate-ui-specs: validates UI specs successfully" {
    run bash "$SCRIPT_PATH" --ui-dir "$TEST_TEMP"
    # May pass or fail depending on fixture completeness
    [[ "$output" == *"UI Specs Validation Report"* ]]
}

# =============================================================================
# Marker Counting Tests
# =============================================================================

@test "validate-ui-specs: counts [TODO] markers" {
    run bash "$SCRIPT_PATH" --ui-dir "$TEST_TEMP" --json
    [ "$status" -eq 0 ] || [ "$status" -eq 1 ]

    # component-with-markers.md has 2 [TODO] markers
    echo "$output" | jq . >/dev/null 2>&1

    # Find ShareDialog component
    todo_count=$(echo "$output" | jq -r '.components[] | select(.file == "component-with-markers.md") | .todo_count')
    [ "$todo_count" -ge 1 ]
}

@test "validate-ui-specs: counts [VISUAL_TODO] markers" {
    run bash "$SCRIPT_PATH" --ui-dir "$TEST_TEMP" --json
    [ "$status" -eq 0 ] || [ "$status" -eq 1 ]

    echo "$output" | jq . >/dev/null 2>&1

    # component-with-markers.md has 5 [VISUAL_TODO] markers
    visual_count=$(echo "$output" | jq -r '.components[] | select(.file == "component-with-markers.md") | .visual_todo_count')
    [ "$visual_count" -ge 1 ]
}

@test "validate-ui-specs: counts <!-- EXPERT_NOTE: --> comments" {
    run bash "$SCRIPT_PATH" --ui-dir "$TEST_TEMP" --json
    [ "$status" -eq 0 ] || [ "$status" -eq 1 ]

    echo "$output" | jq . >/dev/null 2>&1

    # component-with-markers.md has 3 EXPERT_NOTE comments
    expert_count=$(echo "$output" | jq -r '.components[] | select(.file == "component-with-markers.md") | .expert_note_count')
    [ "$expert_count" -eq 3 ]
}

@test "validate-ui-specs: counts [MCP_UNAVAILABLE] markers" {
    run bash "$SCRIPT_PATH" --ui-dir "$TEST_TEMP" --json
    [ "$status" -eq 0 ] || [ "$status" -eq 1 ]

    echo "$output" | jq . >/dev/null 2>&1

    # component-with-markers.md has 1 [MCP_UNAVAILABLE]
    mcp_count=$(echo "$output" | jq -r '.components[] | select(.file == "component-with-markers.md") | .mcp_unavailable_count')
    [ "$mcp_count" -eq 1 ]
}

@test "validate-ui-specs: counts [NEEDS JUSTIFICATION] markers" {
    run bash "$SCRIPT_PATH" --ui-dir "$TEST_TEMP" --json
    [ "$status" -eq 0 ] || [ "$status" -eq 1 ]

    echo "$output" | jq . >/dev/null 2>&1

    # incomplete-component.md has 1 [NEEDS JUSTIFICATION]
    justify_count=$(echo "$output" | jq -r '.components[] | select(.file == "incomplete-component.md") | .justification_count')
    [ "$justify_count" -eq 1 ]
}

# =============================================================================
# Template Detection Tests
# =============================================================================

@test "validate-ui-specs: detects simple template (Atom)" {
    run bash "$SCRIPT_PATH" --ui-dir "$TEST_TEMP" --json
    [ "$status" -eq 0 ] || [ "$status" -eq 1 ]

    # sample-component.md is Type: Atom -> simple template
    template=$(echo "$output" | jq -r '.components[] | select(.file == "sample-component.md") | .template')
    [ "$template" = "simple" ]
}

@test "validate-ui-specs: detects full template (Organism)" {
    run bash "$SCRIPT_PATH" --ui-dir "$TEST_TEMP" --json
    [ "$status" -eq 0 ] || [ "$status" -eq 1 ]

    # component-with-markers.md is Type: Organism -> full template
    template=$(echo "$output" | jq -r '.components[] | select(.file == "component-with-markers.md") | .template')
    [ "$template" = "full" ]
}

# =============================================================================
# Strict Mode Tests
# =============================================================================

@test "validate-ui-specs: strict mode fails on [TODO] markers" {
    run bash "$SCRIPT_PATH" --ui-dir "$TEST_TEMP" --strict
    [ "$status" -eq 1 ]
    [[ "$output" == *"VALIDATION FAILED"* ]]
}

# =============================================================================
# JSON Output Tests
# =============================================================================

@test "validate-ui-specs: --json outputs valid JSON" {
    run bash "$SCRIPT_PATH" --ui-dir "$TEST_TEMP" --json
    [ "$status" -eq 0 ] || [ "$status" -eq 1 ]

    # Should be valid JSON
    echo "$output" | jq . >/dev/null 2>&1
    [ $? -eq 0 ]
}

@test "validate-ui-specs: JSON has required fields" {
    run bash "$SCRIPT_PATH" --ui-dir "$TEST_TEMP" --json
    [ "$status" -eq 0 ] || [ "$status" -eq 1 ]

    # Check structure
    [[ $(echo "$output" | jq 'has("strict_mode")') == "true" ]]
    [[ $(echo "$output" | jq 'has("ui_dir")') == "true" ]]
    [[ $(echo "$output" | jq 'has("components")') == "true" ]]
    [[ $(echo "$output" | jq 'has("summary")') == "true" ]]
}

@test "validate-ui-specs: JSON component has new marker fields" {
    run bash "$SCRIPT_PATH" --ui-dir "$TEST_TEMP" --json
    [ "$status" -eq 0 ] || [ "$status" -eq 1 ]

    # Check component has all marker fields
    first_component=$(echo "$output" | jq '.components[0]')

    [[ $(echo "$first_component" | jq 'has("todo_count")') == "true" ]]
    [[ $(echo "$first_component" | jq 'has("visual_todo_count")') == "true" ]]
    [[ $(echo "$first_component" | jq 'has("expert_note_count")') == "true" ]]
    [[ $(echo "$first_component" | jq 'has("mcp_unavailable_count")') == "true" ]]
}

# =============================================================================
# Text Output Tests
# =============================================================================

@test "validate-ui-specs: text output shows [VISUAL_TODO] count" {
    run bash "$SCRIPT_PATH" --ui-dir "$TEST_TEMP"

    [[ "$output" == *"[VISUAL_TODO]"* ]]
}

@test "validate-ui-specs: text output shows expert notes" {
    run bash "$SCRIPT_PATH" --ui-dir "$TEST_TEMP"

    [[ "$output" == *"Expert notes"* ]] || [[ "$output" == *"expert"* ]]
}

@test "validate-ui-specs: summary shows total markers" {
    run bash "$SCRIPT_PATH" --ui-dir "$TEST_TEMP"

    [[ "$output" == *"Total [TODO] markers"* ]]
    [[ "$output" == *"Total [VISUAL_TODO] markers"* ]]
    [[ "$output" == *"Total expert notes"* ]]
}

# =============================================================================
# Edge Cases
# =============================================================================

@test "validate-ui-specs: handles empty ui directory" {
    mkdir -p "$TEST_TEMP/empty"

    run bash "$SCRIPT_PATH" --ui-dir "$TEST_TEMP/empty"
    [ "$status" -eq 1 ]
    [[ "$output" == *"No UI component specs"* ]]
}

@test "validate-ui-specs: skips _index.md files" {
    echo "# Index" > "$TEST_TEMP/_index.md"

    run bash "$SCRIPT_PATH" --ui-dir "$TEST_TEMP" --json
    [ "$status" -eq 0 ] || [ "$status" -eq 1 ]

    # _index.md should not be in components list
    index_found=$(echo "$output" | jq -r '.components[] | select(.file == "_index.md") | .file')
    [ -z "$index_found" ]
}

@test "validate-ui-specs: handles component with zero markers" {
    cat > "$TEST_TEMP/clean-component.md" << 'EOF'
# UI Component: CleanButton

**Type**: Atom

---

## Props

| Prop | Type | Required | Default | Description |
|------|------|----------|---------|-------------|
| `label` | `string` | Yes | - | Button text |

---

## States

| State | Trigger | Visual | Logic |
|-------|---------|--------|-------|
| Default | Initial | Normal | - |

---

## Accessibility

- **Role**: `button`
EOF

    run bash "$SCRIPT_PATH" --ui-dir "$TEST_TEMP" --json
    [ "$status" -eq 0 ] || [ "$status" -eq 1 ]

    # Clean component should have 0 markers
    todo=$(echo "$output" | jq -r '.components[] | select(.file == "clean-component.md") | .todo_count')
    visual=$(echo "$output" | jq -r '.components[] | select(.file == "clean-component.md") | .visual_todo_count')
    expert=$(echo "$output" | jq -r '.components[] | select(.file == "clean-component.md") | .expert_note_count')

    [ "$todo" -eq 0 ]
    [ "$visual" -eq 0 ]
    [ "$expert" -eq 0 ]
}
