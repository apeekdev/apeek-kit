#!/usr/bin/env bats
# Tests for check-prerequisites.sh — plan.md in AVAILABLE_DOCS (FIX-027)
#
# check-prerequisites.sh resolves FEATURE_DIR from git branch, not --feature-dir.
# We test the code pattern directly: the line that adds plan.md to docs array.

setup() {
    SCRIPT_DIR="$(cd "$(dirname "$BATS_TEST_FILENAME")" && pwd)"
    CHECK_PREREQ="$SCRIPT_DIR/../../../.apeekkit/scripts/bash/check-prerequisites.sh"
}

@test "check-prerequisites: source contains plan.md AVAILABLE_DOCS line" {
    # Verify the FIX-027 line exists in the script
    grep -q 'IMPL_PLAN.*docs+=.*plan.md' "$CHECK_PREREQ"
}

@test "check-prerequisites: plan.md line is AFTER research.md and BEFORE design-system.json" {
    # Verify correct ordering in docs array construction
    local research_line
    research_line=$(grep -n 'RESEARCH.*docs+=.*research.md' "$CHECK_PREREQ" | head -1 | cut -d: -f1)
    local plan_line
    plan_line=$(grep -n 'IMPL_PLAN.*docs+=.*plan.md' "$CHECK_PREREQ" | head -1 | cut -d: -f1)
    local ds_line
    ds_line=$(grep -n 'design-system.json' "$CHECK_PREREQ" | head -1 | cut -d: -f1)

    [[ "$plan_line" -gt "$research_line" ]]
    [[ "$plan_line" -lt "$ds_line" ]]
}
