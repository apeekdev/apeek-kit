#!/usr/bin/env bash
# check-phase-contract.sh — bash facade for check-phase-contract-impl.js.
#
# Validates post-conditions for a phase defined in .apeekkit/contracts/phase-contracts.yaml.
# Called by orchestrate-headless.sh's PHASE_*_GATE (FIX-025 Pass 1).
#
# Usage:
#   bash check-phase-contract.sh --phase PHASE_X --feature-dir DIR [--format summary|json|diagnostic] [--mode LANDING|FULL]
#
# Exit codes:
#   0 = all post-conditions pass (or only warn-level fails)
#   1 = one or more block-level post-conditions failed
#   2 = fatal error (bad args, missing YAML, unknown check type)
#
# Node + 'yaml' package are required. Install: `pnpm add -D yaml` in repo root, or
# any project that imports apeek-kit scripts via symlinks will use the node_modules from repo root.

set -euo pipefail

SCRIPT_DIR="$(CDPATH="" cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
IMPL="$SCRIPT_DIR/check-phase-contract-impl.js"
# Follow junction/symlink to get the real apeek-kit root (script may be invoked via
# a junction, in which case parent-dir navigation stays within the consumer project).
REAL_IMPL="$(readlink -f "$IMPL" 2>/dev/null || realpath "$IMPL" 2>/dev/null || echo "$IMPL")"
APEEKKIT_ROOT="$(CDPATH="" cd "$(dirname "$REAL_IMPL")/../../.." && pwd)"

if [[ ! -f "$IMPL" ]]; then
  echo "❌ check-phase-contract-impl.js not found at $IMPL" >&2
  exit 2
fi

if ! command -v node >/dev/null 2>&1; then
  echo "❌ node is required (install from https://nodejs.org)" >&2
  exit 2
fi

# Point Node at apeek-kit's node_modules (script is called from arbitrary CWD via junctions)
export NODE_PATH="$APEEKKIT_ROOT/node_modules${NODE_PATH:+:$NODE_PATH}"

# Verify 'yaml' module is resolvable with adjusted NODE_PATH
if ! node -e "require('yaml')" 2>/dev/null; then
  echo "❌ node module 'yaml' not installed at $APEEKKIT_ROOT/node_modules." >&2
  echo "   Run: cd $APEEKKIT_ROOT && npm install yaml --save-dev" >&2
  exit 2
fi

exec node "$IMPL" "$@"
