#!/usr/bin/env bash
# s09-llm-test-reviewer-contract.test.sh — locks the JSON contract of
# apeekkit.test-reviewer (FIX-034b). Cassette replay in default run, live
# API on `llm-test` label or schedule.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TESTS_ROOT="${TESTS_ROOT:-$(cd "$SCRIPT_DIR/.." && pwd)}"
export TESTS_ROOT

source "$TESTS_ROOT/lib/assert.sh"

LLM_DIR="$TESTS_ROOT/llm-scenarios"
CASSETTE="$LLM_DIR/cassettes/s24-test-reviewer-contract.cassette.json"

if [ -n "${ANTHROPIC_API_KEY:-}" ]; then
  if [ ! -d "$LLM_DIR/node_modules/@anthropic-ai/sdk" ]; then
    echo "${COLOR_YELLOW}  ↷ SKIP:${COLOR_RESET} ANTHROPIC_API_KEY set but @anthropic-ai/sdk missing"
    echo "  ⏭  S09 SKIPPED"
    exit 0
  fi
  echo "  mode: live API call"
elif [ -f "$CASSETTE" ]; then
  echo "  mode: cassette replay"
else
  echo "${COLOR_YELLOW}  ↷ SKIP:${COLOR_RESET} no key and no cassette"
  echo "  ⏭  S09 SKIPPED"
  exit 0
fi

set +e
OUT=$(cd "$LLM_DIR" && node run-llm-test.js s09-test-reviewer-contract.spec.js 2>&1)
LLM_EXIT=$?
set -e

if [ $LLM_EXIT -ne 0 ]; then
  echo "FAIL: S09 scenario exited $LLM_EXIT" >&2
  echo "$OUT" >&2
  exit 1
fi
assertContains "$OUT" "s09-test-reviewer-contract.spec.js" "scenario finished"

echo ""
echo "  ✅ S09 llm-test-reviewer-contract PASS"
