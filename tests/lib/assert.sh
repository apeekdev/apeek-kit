#!/usr/bin/env bash
# assert.sh — shared assertion helpers for scenarios.
#
# Every assertion prints context on failure and exits 1.
# Scenarios source this file and use the assert* functions directly.

set -u

COLOR_RED=$'\033[0;31m'
COLOR_GREEN=$'\033[0;32m'
COLOR_YELLOW=$'\033[0;33m'
COLOR_RESET=$'\033[0m'

_fail() {
  echo "${COLOR_RED}FAIL:${COLOR_RESET} $*" >&2
  exit 1
}

_pass() {
  echo "${COLOR_GREEN}  ✓${COLOR_RESET} $*"
}

assertEq() {
  local actual="$1" expected="$2" msg="${3:-}"
  if [ "$actual" = "$expected" ]; then
    _pass "${msg:-equality} (=$expected)"
  else
    _fail "${msg:-assertEq}: expected '$expected', got '$actual'"
  fi
}

assertNe() {
  local actual="$1" unexpected="$2" msg="${3:-}"
  if [ "$actual" != "$unexpected" ]; then
    _pass "${msg:-inequality} (!=$unexpected)"
  else
    _fail "${msg:-assertNe}: got forbidden value '$unexpected'"
  fi
}

assertContains() {
  local haystack="$1" needle="$2" msg="${3:-}"
  if echo "$haystack" | grep -qF -- "$needle"; then
    _pass "${msg:-contains} '$needle'"
  else
    _fail "${msg:-assertContains}: '$needle' not found in output"
  fi
}

assertFileExists() {
  local path="$1" msg="${2:-}"
  if [ -f "$path" ]; then
    _pass "${msg:-file exists} $path"
  else
    _fail "${msg:-assertFileExists}: $path missing"
  fi
}

assertJsonPath() {
  local file="$1" jq_path="$2" expected="$3" msg="${4:-}"
  if [ ! -f "$file" ]; then
    _fail "${msg:-assertJsonPath}: $file not found"
  fi
  local actual
  actual=$(jq -r "$jq_path" "$file" 2>/dev/null || echo "__JQ_ERR__")
  if [ "$actual" = "$expected" ]; then
    _pass "${msg:-jsonPath} $jq_path = $expected"
  else
    _fail "${msg:-assertJsonPath}: $file $jq_path expected '$expected', got '$actual'"
  fi
}

assertExitCode() {
  local actual="$1" expected="$2" msg="${3:-}"
  assertEq "$actual" "$expected" "${msg:-exit code}"
}

assertNotEmpty() {
  local value="$1" msg="${2:-}"
  if [ -n "$value" ]; then
    _pass "${msg:-not empty}"
  else
    _fail "${msg:-assertNotEmpty}: value is empty"
  fi
}

assertTrue() {
  local condition="$1" msg="${2:-}"
  if eval "$condition" 2>/dev/null; then
    _pass "${msg:-condition true}"
  else
    _fail "${msg:-assertTrue}: condition failed: $condition"
  fi
}
