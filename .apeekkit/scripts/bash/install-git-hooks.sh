#!/usr/bin/env bash
# install-git-hooks.sh — Install apeek-kit git hooks into target project.
#
# Usage:
#   ./install-git-hooks.sh [--target <repo-path>] [--force]
#
# Options:
#   --target <path>  Repository to install hooks into (default: current git repo)
#   --force          Overwrite existing hooks (default: refuse if hook exists)
#
# What this installs:
# - .git/hooks/pre-commit — validates all execution-receipt.json in staged paths.
#   Blocks `git commit` if any receipt has status != COMPLETE or CRITICAL open.
#
# Part of FIX-032 Layer 3 (final safety net).

set -euo pipefail

TARGET=""
FORCE=false

while [ $# -gt 0 ]; do
  case "$1" in
    --target) TARGET="$2"; shift 2 ;;
    --force) FORCE=true; shift ;;
    -h|--help)
      head -15 "$0" | grep -E "^#( |$)" | sed 's/^# *//'
      exit 0
      ;;
    *) echo "Unknown arg: $1" >&2; exit 2 ;;
  esac
done

if [ -z "$TARGET" ]; then
  TARGET=$(git rev-parse --show-toplevel 2>/dev/null) || {
    echo "Error: not in a git repo and --target not provided" >&2
    exit 2
  }
fi

if [ ! -d "$TARGET/.git" ]; then
  echo "Error: $TARGET is not a git repository" >&2
  exit 2
fi

HOOK_PATH="$TARGET/.git/hooks/pre-commit"

if [ -f "$HOOK_PATH" ] && [ "$FORCE" != "true" ]; then
  echo "Error: pre-commit hook already exists at $HOOK_PATH" >&2
  echo "Use --force to overwrite, or manually merge into existing hook" >&2
  echo "" >&2
  echo "Existing hook (first 20 lines):" >&2
  head -20 "$HOOK_PATH" >&2
  exit 1
fi

# Find apeek-kit .apeekkit/scripts/bash location. Assume installer script is inside it.
APEEKKIT_DIR="$(cd "$(dirname "$0")/../../.." && pwd)"
SCRIPTS_DIR="$APEEKKIT_DIR/.apeekkit/scripts/bash"

cat > "$HOOK_PATH" << HOOK_EOF
#!/usr/bin/env bash
# apeek-kit pre-commit hook (FIX-032 Layer 3 final gate + FIX-026 Pass 2 contract sync).
# Installed by: $SCRIPTS_DIR/install-git-hooks.sh
#
# Runs two checks:
#   1. execution-receipt.json validation (status=COMPLETE, no CRITICAL open)
#   2. phase-contracts.yaml ↔ apeekkit.*.md sync check (FIX-026)
# Blocks commit if either fails.

set -euo pipefail

REPO_ROOT=\$(git rev-parse --show-toplevel)
APEEKKIT_SCRIPTS="$SCRIPTS_DIR"

# Skip entirely if apeek-kit scripts not available (soft fail for non-apeek-kit projects)
if [ ! -f "\$APEEKKIT_SCRIPTS/validate-receipt.sh" ]; then
  exit 0
fi

# ── Check 1: contract sync (FIX-026 Pass 2) ───────────────────────────────
# If any .claude/commands/apeekkit.*.md OR .apeekkit/contracts/phase-contracts.yaml
# is staged, verify drift between YAML and apeekkit spec blocks.
STAGED_SPECS=\$(git diff --cached --name-only | grep -E '(\.claude/commands/apeekkit..*\.md|\.apeekkit/contracts/phase-contracts\.yaml)\$' || true)
if [ -n "\$STAGED_SPECS" ] && [ -f "\$APEEKKIT_SCRIPTS/generate-spec-stubs.sh" ]; then
  if ! bash "\$APEEKKIT_SCRIPTS/generate-spec-stubs.sh" --check >&2; then
    echo "" >&2
    echo "⛔ git commit blocked: phase-contracts.yaml ↔ apeekkit.*.md drift detected" >&2
    echo "" >&2
    echo "Fix: bash \$APEEKKIT_SCRIPTS/generate-spec-stubs.sh" >&2
    echo "     git add .claude/commands/apeekkit.*.md" >&2
    echo "     git commit ..." >&2
    echo "" >&2
    echo "To bypass (NOT RECOMMENDED): git commit --no-verify" >&2
    exit 1
  fi
fi

# ── Check 2: execution-receipt validation (FIX-032) ───────────────────────
RECEIPTS=\$(find "\$REPO_ROOT/specs" -name "execution-receipt.json" 2>/dev/null || true)

if [ -z "\$RECEIPTS" ]; then
  # No receipts yet — pre-receipts project state, allow commit (contract check already passed)
  exit 0
fi

# Validate each — commit gate mode
HAS_FAILURE=false
while IFS= read -r receipt; do
  if ! bash "\$APEEKKIT_SCRIPTS/validate-receipt.sh" --receipt "\$receipt" --commit-gate >&2; then
    HAS_FAILURE=true
  fi
done <<< "\$RECEIPTS"

if [ "\$HAS_FAILURE" = "true" ]; then
  echo "" >&2
  echo "⛔ git commit blocked by apeek-kit pre-commit hook" >&2
  echo "" >&2
  echo "One or more execution-receipt.json files indicate phase is NOT ready to commit:" >&2
  echo "- status must be COMPLETE" >&2
  echo "- blockers array must be empty" >&2
  echo "- no CRITICAL open issues" >&2
  echo "" >&2
  echo "Fix the blockers or run:" >&2
  echo "  bash \$APEEKKIT_SCRIPTS/fix-cycle-guardian.sh ..." >&2
  echo "" >&2
  echo "To bypass (NOT RECOMMENDED): git commit --no-verify" >&2
  exit 1
fi

exit 0
HOOK_EOF

chmod +x "$HOOK_PATH"

echo "✓ Installed pre-commit hook: $HOOK_PATH"
echo ""
echo "Validates: specs/**/execution-receipt.json → status=COMPLETE required"
echo ""
echo "Test: echo '{}' | bash $SCRIPTS_DIR/validate-receipt.sh --receipt /tmp/test.json"
echo "Bypass: git commit --no-verify (NOT RECOMMENDED)"
