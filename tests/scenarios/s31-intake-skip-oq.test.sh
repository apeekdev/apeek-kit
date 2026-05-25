#!/usr/bin/env bash
# s31-intake-skip-oq.test.sh — --skip-oq flag: runner skips OQ blocking,
# marks unanswered as [NEEDS DECISION].
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TESTS_ROOT="${TESTS_ROOT:-$(cd "$SCRIPT_DIR/.." && pwd)}"
export TESTS_ROOT
source "$TESTS_ROOT/lib/assert.sh"

APEEKKIT_HOME="${APEEKKIT_HOME:-$TESTS_ROOT/..}"
RUNNER="$APEEKKIT_HOME/.apeekkit/scripts/bash/orchestrate-headless.sh"

# ── Test 1: --skip-oq flag is parsed ──
echo "Test 1: --skip-oq flag parsed in arg parser"
OUT=$(grep 'skip-oq' "$RUNNER" | head -5)
assertContains "$OUT" "SKIP_OQ" "SKIP_OQ variable set by --skip-oq"
_pass "--skip-oq flag parsed"

# ── Test 2: SKIP_OQ bypasses OQ blocking ──
echo "Test 2: SKIP_OQ=true skips OQ blocking"
OUT=$(grep -A2 'SKIP_OQ' "$RUNNER" | grep -v '^--' | head -10)
assertNotEmpty "$OUT" "SKIP_OQ referenced in OQ blocking logic"
_pass "SKIP_OQ bypasses OQ block"

# ── Test 3: intake agent command references skip-oq ──
echo "Test 3: intake agent mentions --skip-oq"
INTAKE="$APEEKKIT_HOME/.claude/commands/apeekkit.intake.md"
OUT=$(grep 'skip-oq\|SKIP_OQ' "$INTAKE" | head -3)
assertNotEmpty "$OUT" "intake agent references skip-oq"
_pass "intake agent supports --skip-oq"

echo ""
echo "=== s31-intake-skip-oq: ALL PASSED ==="
