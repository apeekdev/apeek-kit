#!/usr/bin/env bash
# s01-llm-test-reviewer.test.sh — LLM scenario wrapper. Skipped locally
# unless ANTHROPIC_API_KEY is set AND the @anthropic-ai/sdk package is
# installed in llm-scenarios/. CI runs it on label `llm-test` or on schedule.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TESTS_ROOT="${TESTS_ROOT:-$(cd "$SCRIPT_DIR/.." && pwd)}"
export TESTS_ROOT

source "$TESTS_ROOT/lib/assert.sh"

LLM_DIR="$TESTS_ROOT/llm-scenarios"

# Three run modes:
#   1. API key set + SDK installed → real call
#   2. No API key, cassette file exists → deterministic replay
#   3. Neither → skip gracefully
CASSETTE="$LLM_DIR/cassettes/s10-test-reviewer.cassette.json"

if [ -n "${ANTHROPIC_API_KEY:-}" ]; then
  if [ ! -d "$LLM_DIR/node_modules/@anthropic-ai/sdk" ]; then
    echo "${COLOR_YELLOW}  ↷ SKIP:${COLOR_RESET} ANTHROPIC_API_KEY set but @anthropic-ai/sdk missing"
    echo "     (run: cd llm-scenarios && npm install)"
    echo "  ⏭  S01 llm-test-reviewer SKIPPED"
    exit 0
  fi
  echo "  mode: live API call"
elif [ -f "$CASSETTE" ]; then
  echo "  mode: cassette replay ($CASSETTE)"
else
  echo "${COLOR_YELLOW}  ↷ SKIP:${COLOR_RESET} no ANTHROPIC_API_KEY and no cassette"
  echo "     (set key OR commit llm-scenarios/cassettes/s10-test-reviewer.cassette.json)"
  echo "  ⏭  S01 llm-test-reviewer SKIPPED"
  exit 0
fi

echo "Phase 1: reviewer must reject assertion-target mismatch"
set +e
OUT=$(cd "$LLM_DIR" && node run-llm-test.js s01-test-reviewer.spec.js 2>&1)
LLM_EXIT=$?
set -e

if [ $LLM_EXIT -ne 0 ]; then
  echo "FAIL: LLM scenario exited $LLM_EXIT" >&2
  echo "$OUT" >&2
  exit 1
fi

assertContains "$OUT" "s01-test-reviewer.spec.js" "scenario finished"

echo ""
echo "  ✅ S01 llm-test-reviewer PASS"
