#!/usr/bin/env bash
# setup.sh — scratch dir helpers for scenarios.
#
# setup_scratch_from_fixture <fixture-name>  -> prints absolute scratch dir path
# cleanup_scratch <path>                      -> removes scratch dir (idempotent)
#
# Scratch dirs live under $TESTS_ROOT/output/scratch/<scenario>-<ts> so they
# don't leak between runs. Output/ is gitignored.

set -u

TESTS_ROOT="${TESTS_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"

setup_scratch_from_fixture() {
  local fixture="$1"
  local fixture_dir="$TESTS_ROOT/fixtures/$fixture"
  if [ ! -d "$fixture_dir" ]; then
    echo "setup_scratch: fixture not found: $fixture_dir" >&2
    return 1
  fi
  local ts
  ts=$(date +%s%N 2>/dev/null || date +%s)
  local scratch="$TESTS_ROOT/output/scratch/${fixture}-${ts}"
  mkdir -p "$scratch"
  # Copy contents (not the dir itself) — `cp -a fixture/. scratch/` is most portable.
  cp -a "$fixture_dir/." "$scratch/"
  echo "$scratch"
}

cleanup_scratch() {
  local path="$1"
  if [ -n "${TESTS_KEEP_SCRATCH:-}" ]; then
    echo "  (kept scratch: $path)" >&2
    return 0
  fi
  if [ -n "$path" ] && [ -d "$path" ]; then
    rm -rf "$path"
  fi
}
