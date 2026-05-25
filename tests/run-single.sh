#!/usr/bin/env bash
# run-single.sh <scenario-name-or-path>
#
# Executes one scenario. Used for debugging / CI matrix per-scenario.
set -euo pipefail

TESTS_ROOT="$(cd "$(dirname "$0")" && pwd)"
export TESTS_ROOT

if [ $# -lt 1 ]; then
  echo "Usage: $0 <scenario-name>    e.g. s01-happy" >&2
  exit 2
fi

target="$1"
# Allow either bare name ("s01-happy") or filename ("s01-happy.test.sh")
case "$target" in
  *.test.sh) script="$TESTS_ROOT/scenarios/$target" ;;
  *)         script="$TESTS_ROOT/scenarios/${target}.test.sh" ;;
esac

if [ ! -f "$script" ]; then
  echo "Scenario not found: $script" >&2
  exit 2
fi

echo "▶ running $(basename "$script")"
bash "$script"
