#!/usr/bin/env bash
# generate-spec-stubs.sh — regenerate contract-sync blocks in apeekkit.*.md from phase-contracts.yaml.
#
# Usage:
#   bash generate-spec-stubs.sh            # write changes
#   bash generate-spec-stubs.sh --dry-run  # show what would change
#   bash generate-spec-stubs.sh --check    # exit 1 if drift exists (pre-commit / CI mode)
#
# Part of FIX-026 Pass 2 — automated sync between .apeekkit/contracts/phase-contracts.yaml
# and the "<!-- GENERATED FROM CONTRACT -->" blocks in each .claude/commands/apeekkit.*.md.

set -euo pipefail

SCRIPT_DIR="$(CDPATH="" cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
IMPL="$SCRIPT_DIR/generate-spec-stubs-impl.js"
REAL_IMPL="$(readlink -f "$IMPL" 2>/dev/null || realpath "$IMPL" 2>/dev/null || echo "$IMPL")"
APEEKKIT_ROOT="$(CDPATH="" cd "$(dirname "$REAL_IMPL")/../../.." && pwd)"

if [[ ! -f "$IMPL" ]]; then
  echo "❌ generate-spec-stubs-impl.js not found at $IMPL" >&2
  exit 2
fi

if ! command -v node >/dev/null 2>&1; then
  echo "❌ node is required" >&2
  exit 2
fi

export NODE_PATH="$APEEKKIT_ROOT/node_modules${NODE_PATH:+:$NODE_PATH}"

if ! node -e "require('yaml')" 2>/dev/null; then
  echo "❌ node module 'yaml' not installed at $APEEKKIT_ROOT/node_modules." >&2
  echo "   Run: cd $APEEKKIT_ROOT && npm install yaml --save-dev" >&2
  exit 2
fi

exec node "$IMPL" "$@"
