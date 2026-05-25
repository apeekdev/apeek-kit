#!/usr/bin/env bash
# figma-mock.sh — bash helpers to start/stop the Figma MCP mock server.
#
# Usage in a scenario:
#   source "$TESTS_ROOT/lib/figma-mock.sh"
#   figma_mock_start            # default port 7777
#   trap 'figma_mock_stop' EXIT
#   curl -sS -X POST http://127.0.0.1:7777/mcp -d '{"jsonrpc":"2.0",...}'
#   figma_mock_stop
#
# ENV forwarded to the Node server: FIGMA_MOCK_PORT, FIGMA_MOCK_CASSETTES, FIGMA_MOCK_MODE, FIGMA_MOCK_LOG.

set -u

: "${TESTS_ROOT:=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"

FIGMA_MOCK_SCRIPT="$TESTS_ROOT/lib/figma-mock-server.js"
FIGMA_MOCK_PID_FILE=""
FIGMA_MOCK_LOG_FILE=""
FIGMA_MOCK_ACTIVE_PORT=""

figma_mock_start() {
  local port="${1:-${FIGMA_MOCK_PORT:-7777}}"
  FIGMA_MOCK_ACTIVE_PORT="$port"

  if [ ! -f "$FIGMA_MOCK_SCRIPT" ]; then
    echo "figma_mock_start: server script missing: $FIGMA_MOCK_SCRIPT" >&2
    return 1
  fi

  local tmp_dir
  tmp_dir="${TMPDIR:-/tmp}/figma-mock-$$-$port"
  mkdir -p "$tmp_dir"
  FIGMA_MOCK_PID_FILE="$tmp_dir/pid"
  FIGMA_MOCK_LOG_FILE="$tmp_dir/log"

  # Launch in background.
  FIGMA_MOCK_PORT="$port" node "$FIGMA_MOCK_SCRIPT" >"$FIGMA_MOCK_LOG_FILE" 2>&1 &
  local pid=$!
  echo "$pid" > "$FIGMA_MOCK_PID_FILE"

  # Wait up to 2s for health-check.
  local i=0
  while [ $i -lt 20 ]; do
    if curl -sS "http://127.0.0.1:$port/health" >/dev/null 2>&1; then
      echo "figma-mock up on :$port (pid=$pid)"
      return 0
    fi
    # Check if process died already.
    if ! kill -0 "$pid" 2>/dev/null; then
      echo "figma-mock failed to start (pid $pid exited). Log:" >&2
      cat "$FIGMA_MOCK_LOG_FILE" >&2 || true
      return 1
    fi
    sleep 0.1
    i=$((i + 1))
  done
  echo "figma-mock health-check timeout after 2s. Log:" >&2
  cat "$FIGMA_MOCK_LOG_FILE" >&2 || true
  figma_mock_stop
  return 1
}

figma_mock_stop() {
  if [ -z "${FIGMA_MOCK_PID_FILE:-}" ] || [ ! -f "$FIGMA_MOCK_PID_FILE" ]; then
    return 0
  fi
  local pid
  pid=$(cat "$FIGMA_MOCK_PID_FILE" 2>/dev/null || echo "")
  if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then
    kill "$pid" 2>/dev/null || true
    # Give it a moment to exit.
    local i=0
    while [ $i -lt 10 ] && kill -0 "$pid" 2>/dev/null; do
      sleep 0.1
      i=$((i + 1))
    done
    kill -9 "$pid" 2>/dev/null || true
  fi
  rm -f "$FIGMA_MOCK_PID_FILE"
  # Keep log file for debugging unless TESTS_KEEP_SCRATCH is unset.
  if [ -z "${TESTS_KEEP_SCRATCH:-}" ] && [ -n "${FIGMA_MOCK_LOG_FILE:-}" ]; then
    rm -f "$FIGMA_MOCK_LOG_FILE"
    rmdir "$(dirname "$FIGMA_MOCK_LOG_FILE")" 2>/dev/null || true
  fi
  FIGMA_MOCK_PID_FILE=""
  FIGMA_MOCK_LOG_FILE=""
  FIGMA_MOCK_ACTIVE_PORT=""
}

# Switch mock into replay mode (default — present for symmetry).
figma_mock_replay() {
  local cassette_dir="${1:-}"
  export FIGMA_MOCK_MODE="replay"
  if [ -n "$cassette_dir" ]; then
    export FIGMA_MOCK_CASSETTES="$cassette_dir"
  fi
}

# Switch mock into record mode. NOT IMPLEMENTED — fails loudly.
figma_mock_record() {
  local cassette_dir="${1:-}"
  export FIGMA_MOCK_MODE="record"
  if [ -n "$cassette_dir" ]; then
    export FIGMA_MOCK_CASSETTES="$cassette_dir"
  fi
  echo "figma_mock_record: record mode not implemented (server will return -32000 for tools/call)." >&2
  echo "  To add real cassettes, capture with an MCP-capable client and save files under $cassette_dir." >&2
  return 1
}

# Convenience: make one JSON-RPC call against the running mock.
# $1 = method, $2 = params JSON (string), prints response to stdout.
figma_mock_call() {
  local method="$1"
  local params_json="$2"
  local port="${FIGMA_MOCK_ACTIVE_PORT:-${FIGMA_MOCK_PORT:-7777}}"
  curl -sS -X POST "http://127.0.0.1:$port/mcp" \
    -H 'Content-Type: application/json' \
    -d "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"$method\",\"params\":$params_json}"
}
