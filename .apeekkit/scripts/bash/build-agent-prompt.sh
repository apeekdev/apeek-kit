#!/usr/bin/env bash
# build-agent-prompt.sh — Build a complete Agent prompt from a command file
# Usage: bash build-agent-prompt.sh <agent-name> [args...]
# Example: bash build-agent-prompt.sh figma-extract "--feature-dir /path/to/feature"
#
# Output: complete prompt text ready to paste into Agent({ prompt: ... })
# The script reads the command file, strips frontmatter, replaces $ARGUMENTS,
# and wraps in the standard context prompt structure.
#
# This script exists because LLMs consistently skip command file injection
# when dispatching agents manually. The script makes it physically impossible
# to dispatch without command file content.

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
AGENT_NAME="${1:?Usage: build-agent-prompt.sh <agent-name> [args...]}"
shift
ARGS="${*:-}"

# Resolve command file (try apeekkit.{name}.md first, then {name}.md)
CMD_FILE="$REPO_ROOT/.claude/commands/apeekkit.${AGENT_NAME}.md"

if [[ ! -f "$CMD_FILE" ]]; then
  CMD_FILE="$REPO_ROOT/.claude/commands/${AGENT_NAME}.md"
fi

if [[ ! -f "$CMD_FILE" ]]; then
  echo "ERROR: Command file not found: apeekkit.${AGENT_NAME}.md or ${AGENT_NAME}.md" >&2
  exit 1
fi

# Read and strip YAML frontmatter (everything between first --- and second ---)
CONTENT=$(awk '
  BEGIN { in_front=0; front_count=0 }
  /^---$/ { front_count++; if (front_count <= 2) { in_front = !in_front; next } }
  !in_front { print }
' "$CMD_FILE")

# Replace $ARGUMENTS placeholder
if [[ -n "$ARGS" ]]; then
  CONTENT="${CONTENT//\$ARGUMENTS/$ARGS}"
fi

# Output the complete prompt
echo "$CONTENT"
