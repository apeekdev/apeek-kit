#!/usr/bin/env bash
# validate-agent-dispatch.sh — Pre-Agent hook to block manual apeekkit prompts
#
# Checks: if Agent prompt mentions apeekkit commands but doesn't reference
# a prompt file (/tmp/apeekkit-*-prompt.txt) → blocks the dispatch.
#
# This prevents the LLM from writing prompts from memory, which consistently
# drops critical rules (composite icons, z-order, padding offset, etc.)
#
# Input: $TOOL_INPUT (JSON with prompt field) via stdin or env

set -euo pipefail

# Read tool input from stdin
INPUT=$(cat)

# Extract prompt field — use jq because grep regex breaks on multiline JSON
# (newlines inside string values break the `"[^"]*"` pattern).
# Fallback to grep if jq absent (degraded but still functional for short prompts).
if command -v jq >/dev/null 2>&1; then
  PROMPT=$(echo "$INPUT" | jq -r '.tool_input.prompt // .prompt // empty' 2>/dev/null || true)
else
  PROMPT=$(echo "$INPUT" | grep -o '"prompt"[[:space:]]*:[[:space:]]*"[^"]*"' | head -1 || true)
fi

# Check if this is an apeekkit-related dispatch
if echo "$PROMPT" | grep -qi "apeekkit.figma.extract\|figma-extract\|apeekkit.ui\|apeekkit.implement\|apeekkit.verify\|apeekkit.plan\|apeekkit.specify\|apeekkit.tasks\|apeekkit.fix"; then
  # It's apeekkit — check for file reference
  if echo "$PROMPT" | grep -q "/tmp/apeekkit-.*-prompt\.txt"; then
    # Good — prompt references a file built by build-agent-prompt.sh
    exit 0
  else
    echo "⛔ BLOCKED: apeekkit Agent dispatch without prompt file."
    echo ""
    echo "You MUST use build-agent-prompt.sh:"
    echo "  bash .apeekkit/scripts/bash/build-agent-prompt.sh {name} \"{args}\" > /tmp/apeekkit-{name}-prompt.txt"
    echo "  Agent({ prompt: \"Read /tmp/apeekkit-{name}-prompt.txt and execute ALL instructions.\" })"
    echo ""
    echo "Do NOT write apeekkit prompts from memory."
    exit 2
  fi
fi

# Not apeekkit-related — allow
exit 0
