#!/usr/bin/env bash
# s30-intake-resume.test.sh — Edit-and-resume: detect-phase after intake.md edit
# correctly detects PHASE_SPECIFY as next phase.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TESTS_ROOT="${TESTS_ROOT:-$(cd "$SCRIPT_DIR/.." && pwd)}"
export TESTS_ROOT
source "$TESTS_ROOT/lib/assert.sh"

APEEKKIT_HOME="${APEEKKIT_HOME:-$TESTS_ROOT/..}"
DETECT="$APEEKKIT_HOME/.apeekkit/scripts/bash/detect-phase.sh"

TS=$(date +%s%N 2>/dev/null || date +%s)
SCRATCH="$TESTS_ROOT/output/scratch/s55-${TS}"
mkdir -p "$SCRATCH/feature"
trap '[ -z "${TESTS_KEEP_SCRATCH:-}" ] && rm -rf "$SCRATCH"' EXIT

# ── Test 1: intake.md with answered OQs → detect PHASE_SPECIFY ──
echo "Test 1: intake.md with all OQs answered → PHASE_SPECIFY"
cat > "$SCRATCH/feature/intake.md" <<'EOF'
# Intake: JWT Auth

## Open Questions

### OQ-1: Role model
Severity: HIGH
**Answer:** Use 3 roles: admin, editor, viewer

## Existing Codebase

Existing User model in shared/types.ts
EOF

OUT=$("$DETECT" --json --feature-dir "$SCRATCH/feature" 2>&1)
assertContains "$OUT" '"intake":true' "intake.md detected"
assertContains "$OUT" '"phase":"PHASE_SPECIFY"' "next phase is SPECIFY"
_pass "answered OQs → PHASE_SPECIFY"

# ── Test 2: intake.md + spec.md → PHASE_PLAN ──
echo "Test 2: intake.md + spec.md → PHASE_PLAN"
cat > "$SCRATCH/feature/spec.md" <<'EOF'
# Feature Spec: JWT Auth
## Overview
JWT-based authentication.
## Requirements
### Functional Requirements
- FR-001: Login endpoint
EOF

OUT=$("$DETECT" --json --feature-dir "$SCRATCH/feature" 2>&1)
assertContains "$OUT" '"intake":true' "intake detected"
assertContains "$OUT" '"spec":true' "spec detected"
assertContains "$OUT" '"phase":"PHASE_PLAN"' "both present → PHASE_PLAN"
_pass "intake.md + spec.md → PHASE_PLAN"

echo ""
echo "=== s30-intake-resume: ALL PASSED ==="
