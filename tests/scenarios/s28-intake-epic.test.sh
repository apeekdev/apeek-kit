#!/usr/bin/env bash
# s28-intake-epic.test.sh — Epic mode: intake replaces research-epic,
# decomposition-proposal.md output, size budget ≤4000 chars.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TESTS_ROOT="${TESTS_ROOT:-$(cd "$SCRIPT_DIR/.." && pwd)}"
export TESTS_ROOT
source "$TESTS_ROOT/lib/assert.sh"

APEEKKIT_HOME="${APEEKKIT_HOME:-$TESTS_ROOT/..}"
EPIC_RUNNER="$APEEKKIT_HOME/.apeekkit/scripts/bash/orchestrate-headless-epic.sh"

# ── Test 1: Epic runner dispatches intake instead of research-epic ──
echo "Test 1: epic runner dispatches intake --mode epic"
OUT=$(grep -E 'intake.*epic|run_epic_phase.*intake' "$EPIC_RUNNER" 2>/dev/null || echo "")
assertNotEmpty "$OUT" "epic runner references intake agent"
_pass "epic runner dispatches intake --mode epic"

# ── Test 2: research-epic.md has deprecation notice ──
echo "Test 2: research-epic has deprecation notice"
RE="$APEEKKIT_HOME/.claude/commands/apeekkit.research-epic.md"
assertFileExists "$RE" "research-epic.md exists"
OUT=$(grep -i 'deprecated\|@deprecated' "$RE" 2>/dev/null || echo "")
assertNotEmpty "$OUT" "deprecation notice present"
_pass "research-epic.md has deprecation notice"

# ── Test 3: intake agent command supports epic mode ──
echo "Test 3: intake.md agent command has epic mode"
INTAKE="$APEEKKIT_HOME/.claude/commands/apeekkit.intake.md"
assertFileExists "$INTAKE" "intake agent exists"
OUT=$(grep -c 'epic' "$INTAKE")
assertTrue "[ $OUT -gt 0 ]" "intake mentions epic mode"
_pass "intake agent has epic mode support"

echo ""
echo "=== s28-intake-epic: ALL PASSED ==="
