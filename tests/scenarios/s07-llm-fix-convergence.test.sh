#!/usr/bin/env bash
# s07-llm-fix-convergence.test.sh — RC-02 cassette guard for fix-cycle
# convergence decision.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TESTS_ROOT="${TESTS_ROOT:-$(cd "$SCRIPT_DIR/.." && pwd)}"
export TESTS_ROOT

source "$TESTS_ROOT/lib/assert.sh"

LLM_DIR="$TESTS_ROOT/llm-scenarios"
CASSETTE="$LLM_DIR/cassettes/s20-fix-convergence.cassette.json"

if [ -n "${ANTHROPIC_API_KEY:-}" ]; then
  if [ ! -d "$LLM_DIR/node_modules/@anthropic-ai/sdk" ]; then
    echo "${COLOR_YELLOW}  ↷ SKIP:${COLOR_RESET} ANTHROPIC_API_KEY set but @anthropic-ai/sdk missing"
    echo "  ⏭  S07 SKIPPED"
    exit 0
  fi
  echo "  mode: live API call"
elif [ -f "$CASSETTE" ]; then
  echo "  mode: cassette replay"
else
  echo "${COLOR_YELLOW}  ↷ SKIP:${COLOR_RESET} no key and no cassette"
  echo "  ⏭  S07 SKIPPED"
  exit 0
fi

set +e
OUT=$(cd "$LLM_DIR" && node run-llm-test.js s07-fix-convergence.spec.js 2>&1)
LLM_EXIT=$?
set -e

if [ $LLM_EXIT -ne 0 ]; then
  echo "FAIL: S07 scenario exited $LLM_EXIT" >&2
  echo "$OUT" >&2
  exit 1
fi
assertContains "$OUT" "s07-fix-convergence.spec.js" "scenario finished"

echo ""
echo "  ✅ S07 llm-fix-convergence PASS"
