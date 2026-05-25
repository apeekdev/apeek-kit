#!/usr/bin/env bash
# build-fixtures.sh — one-time fixture materialisation.
#
# In the current MVP every fixture is already committed under fixtures/; this
# script is a deliberate no-op with a listing, kept as a seam for the moment
# we need to derive fixtures from a live source (e.g. snapshot vetscan specs).
#
# Usage: bash scripts/build-fixtures.sh
set -euo pipefail

TESTS_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
FIX_DIR="$TESTS_ROOT/fixtures"

echo "Fixtures under $FIX_DIR:"
for d in "$FIX_DIR"/*/; do
  [ -d "$d" ] || continue
  name=$(basename "$d")
  files=$(find "$d" -type f 2>/dev/null | wc -l)
  printf "  %-28s %s file(s)\n" "$name" "$files"
done

echo ""
echo "All fixtures are committed snapshots — no regeneration required."
echo "When a fixture drifts from its source of truth, edit it in place and rerun scenarios."
