#!/usr/bin/env bash
# s19-figma-mock-asset-download.test.sh — deterministic integration test for
# PHASE_ASSET_DOWNLOAD using a mocked Figma MCP server.
#
# Validates:
#   1. figma-mock HTTP server starts, accepts JSON-RPC 2.0, serves cassettes
#      (SVG text + PNG base64 + error on cassette miss).
#   2. Simulated asset-download agent dispatches tools/call requests, writes
#      binary/text to public/images/<section>/<file>.<ext>, and regenerates
#      _index.md Asset Mapping with concrete paths.
#   3. PHASE_ASSET_DOWNLOAD gate's `NoMissingAssetsInMapping` check (the one
#      that the mock integration actually exercises) passes in happy-path,
#      fails when a file is removed post-download, and passes again when
#      the removed entry is marked [ASSET_UNAVAILABLE].
#   4. Cassette-miss produces a JSON-RPC error response (-32004).
#
# Limitations (documented, pre-existing, NOT fixable in tests only):
#   - `AssetsDownloaded` check uses glob with brace expansion
#     (public/images/**/*.{svg,png,...}). The globToFiles impl in
#     check-phase-contract-impl.js does not expand braces, so this check
#     always reports 0 files even when 20+ exist. Same behaviour is
#     observable under s43's fixture (which s43 avoids asserting on).
#     Fix belongs in .apeekkit/scripts/bash/check-phase-contract-impl.js,
#     out of scope for this scenario.
#
# Pure bash + node (stdlib only) — no LLM, no external deps.
set -u
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TESTS_ROOT="${TESTS_ROOT:-$(cd "$SCRIPT_DIR/.." && pwd)}"
export TESTS_ROOT

source "$TESTS_ROOT/lib/assert.sh"
source "$TESTS_ROOT/lib/setup.sh"
source "$TESTS_ROOT/lib/figma-mock.sh"

APEEKKIT_HOME="${APEEKKIT_HOME:-$TESTS_ROOT/..}"
CHECK="$APEEKKIT_HOME/.apeekkit/scripts/bash/check-phase-contract.sh"
AGENT_SIM="$TESTS_ROOT/lib/simulated-asset-download-agent.js"

assertFileExists "$CHECK" "validator present"
assertFileExists "$AGENT_SIM" "simulated agent present"
assertFileExists "$TESTS_ROOT/lib/figma-mock-server.js" "mock server present"

# ── Phase 0: fixture + scratch ────────────────────────────────────────────
SCRATCH=$(setup_scratch_from_fixture figma-mock-asset-download)
cleanup() {
  figma_mock_stop
  cleanup_scratch "$SCRATCH"
}
trap cleanup EXIT

cd "$SCRATCH"
FEATURE_DIR="specs/001-demo"
assertFileExists "$FEATURE_DIR/figma-extract/_manifest.json" "manifest in scratch"

# ── Phase 1: start mock server, verify handshake ──────────────────────────
echo "Phase 1: mock server boots + JSON-RPC initialize"
PORT=7787  # scenario-specific to avoid collisions
figma_mock_start "$PORT"
export FIGMA_MOCK_URL="http://127.0.0.1:$PORT/mcp"

HEALTH=$(curl -sS "http://127.0.0.1:$PORT/health")
assertContains "$HEALTH" '"ok":true' "mock health-check OK"
assertContains "$HEALTH" '"mode":"replay"' "mock in replay mode"

INIT=$(curl -sS -X POST "http://127.0.0.1:$PORT/mcp" \
  -H 'Content-Type: application/json' \
  -d '{"jsonrpc":"2.0","id":100,"method":"initialize","params":{}}')
assertContains "$INIT" '"jsonrpc":"2.0"' "initialize response is JSON-RPC 2.0"
assertContains "$INIT" '"id":100' "initialize id echoed"
assertContains "$INIT" '"sessionId"' "initialize returns sessionId"
assertContains "$INIT" '"protocolVersion"' "initialize returns protocolVersion"
_pass "mock server handshake OK"

# ── Phase 2: single get_design_context call returns SVG ───────────────────
echo "Phase 2: tools/call get_design_context returns SVG text"
SVG_RESP=$(curl -sS -X POST "http://127.0.0.1:$PORT/mcp" \
  -H 'Content-Type: application/json' \
  -d '{"jsonrpc":"2.0","id":200,"method":"tools/call","params":{"name":"get_design_context","arguments":{"fileKey":"YTrx4aYN1b70IWp5ZVJDk9","nodeId":"45:685"}}}')
assertContains "$SVG_RESP" '"id":200' "SVG response id echoed"
assertContains "$SVG_RESP" '"type":"text"' "SVG returned as text content block"
assertContains "$SVG_RESP" '<svg' "SVG payload actually contains an <svg> element"
assertContains "$SVG_RESP" 'apeek-logo' "SVG payload is specific to node 45:685"
_pass "get_design_context cassette served"

# ── Phase 3: get_screenshot returns PNG base64 ────────────────────────────
echo "Phase 3: tools/call get_screenshot returns PNG base64 image content"
PNG_RESP=$(curl -sS -X POST "http://127.0.0.1:$PORT/mcp" \
  -H 'Content-Type: application/json' \
  -d '{"jsonrpc":"2.0","id":300,"method":"tools/call","params":{"name":"get_screenshot","arguments":{"fileKey":"YTrx4aYN1b70IWp5ZVJDk9","nodeId":"30:5652"}}}')
assertContains "$PNG_RESP" '"type":"image"' "PNG returned as image content block"
assertContains "$PNG_RESP" '"mimeType":"image/png"' "PNG mimeType set"
assertContains "$PNG_RESP" 'iVBOR' "PNG base64 starts with standard signature"
_pass "get_screenshot cassette served"

# ── Phase 4: cassette miss produces structured error ──────────────────────
echo "Phase 4: cassette miss → JSON-RPC error -32004"
MISS_RESP=$(curl -sS -X POST "http://127.0.0.1:$PORT/mcp" \
  -H 'Content-Type: application/json' \
  -d '{"jsonrpc":"2.0","id":400,"method":"tools/call","params":{"name":"get_design_context","arguments":{"fileKey":"YTrx4aYN1b70IWp5ZVJDk9","nodeId":"99:999"}}}')
assertContains "$MISS_RESP" '"error"' "error object present"
assertContains "$MISS_RESP" '"code":-32004' "JSON-RPC error code for cassette miss"
assertContains "$MISS_RESP" 'cassette not found' "human message on miss"
assertContains "$MISS_RESP" '99-999' "error names the missing nodeId (filesystem form)"
_pass "cassette miss produces actionable error"

# ── Phase 5: simulated agent run — happy path ─────────────────────────────
echo "Phase 5: simulated asset-download agent writes all 22 assets"
node "$AGENT_SIM" --feature-dir "$FEATURE_DIR" > /tmp/s44-agent-happy.log 2>&1
assertEq "$?" "0" "agent exited 0 in happy path"
AGENT_LOG=$(cat /tmp/s44-agent-happy.log)
assertContains "$AGENT_LOG" "22 downloaded" "agent reports 22 downloaded"
assertContains "$AGENT_LOG" "0 unavailable" "agent reports 0 unavailable"

assertFileExists "public/images/header/apeek-logo.svg" "header SVG written"
assertFileExists "public/images/hero/decorative-5.svg" "hero SVG written"
assertFileExists "public/images/hero/desktop-mockup.png" "hero PNG written"
assertFileExists "public/images/competencies/icon-ops.svg" "competencies SVG written"
assertFileExists "public/images/tech-stack/node.svg" "tech-stack SVG written"

# File count on disk (workaround for the brace-expansion glob bug in validator).
COUNT=$(find public/images -type f \( -name '*.svg' -o -name '*.png' \) | wc -l | tr -d ' ')
assertEq "$COUNT" "22" "22 asset files on disk after simulated download"

# SVG content check — must contain actual <svg> tag, not stub.
head -c 32 public/images/hero/decorative-1.svg | grep -q '<svg' \
  && _pass "SVG file on disk has valid <svg> header" \
  || _fail "SVG file on disk missing <svg> header"

# PNG content check — first bytes must be the PNG signature 89 50 4E 47.
PNG_SIG=$(od -An -tx1 -N 4 public/images/hero/desktop-mockup.png | tr -d ' ')
assertEq "$PNG_SIG" "89504e47" "PNG file on disk starts with PNG signature"

# ── Phase 6: _index.md Asset Mapping regenerated with concrete paths ──────
echo "Phase 6: _index.md Asset Mapping populated"
INDEX_CONTENT=$(cat "$FEATURE_DIR/figma-extract/_index.md")
assertContains "$INDEX_CONTENT" "public/images/header/apeek-logo.svg" "header path in mapping"
assertContains "$INDEX_CONTENT" "public/images/hero/desktop-mockup.png" "hero PNG path in mapping"
assertContains "$INDEX_CONTENT" "public/images/tech-stack/react.svg" "tech-stack path in mapping"
MAPPING_PATH_COUNT=$(grep -cE 'public/images/[a-z-]+/[a-z0-9._-]+\.(svg|png)' "$FEATURE_DIR/figma-extract/_index.md" | tr -d ' ')
assertEq "$MAPPING_PATH_COUNT" "22" "_index.md has 22 concrete path rows"
_pass "_index.md Asset Mapping has concrete paths"

# ── Phase 7: PHASE_ASSET_DOWNLOAD gate — NoMissingAssetsInMapping passes ──
echo "Phase 7: gate NoMissingAssetsInMapping passes after happy-path"
set +e
GATE_OUT=$(bash "$CHECK" --phase PHASE_ASSET_DOWNLOAD --feature-dir "$FEATURE_DIR" --mode LANDING --format summary 2>&1)
set -e
assertContains "$GATE_OUT" "NoMissingAssetsInMapping [pass]" "gate: NoMissingAssetsInMapping passes"
assertContains "$GATE_OUT" "AssetMappingHasConcretePaths [pass]" "gate: concrete paths check passes"
# NOTE: AssetsDownloaded expected to fail due to pre-existing glob bug —
# documented in this scenario's header.
_pass "PHASE_ASSET_DOWNLOAD — 2/3 checks pass (AssetsDownloaded fails on pre-existing glob bug)"

# ── Phase 8: negative — remove a file, gate fails with name in diagnostic ─
echo "Phase 8: remove one downloaded file → NoMissingAssetsInMapping fails"
rm public/images/hero/decorative-3.svg
set +e
GATE_OUT2=$(bash "$CHECK" --phase PHASE_ASSET_DOWNLOAD --feature-dir "$FEATURE_DIR" --mode LANDING --format summary 2>&1)
EC=$?
set -e
assertContains "$GATE_OUT2" "NoMissingAssetsInMapping [fail]" "gate: NoMissingAssetsInMapping fails after rm"
assertContains "$GATE_OUT2" "hero/decorative-3.svg" "diagnostic names the missing file"
# Gate overall should exit non-zero now (even if AssetsDownloaded already fails).
assertNe "$EC" "0" "gate non-zero when file missing and unmarked"
_pass "gate catches deleted file with precise diagnostic"

# ── Phase 9: negative recovery — mark as [ASSET_UNAVAILABLE] ──────────────
echo "Phase 9: marking removed entry [ASSET_UNAVAILABLE] restores NoMissing pass"
# Replace 'downloaded' with '[ASSET_UNAVAILABLE]' on the hero/decorative-3 row.
node -e '
const fs = require("fs");
const f = "'"$FEATURE_DIR"'/figma-extract/_index.md";
let c = fs.readFileSync(f, "utf8");
c = c.replace(
  /\| hero \| public\/images\/hero\/decorative-3\.svg \|[^|]*\| downloaded \|/,
  "| hero | public/images/hero/decorative-3.svg | hero/decorative-3.svg | [ASSET_UNAVAILABLE] |"
);
fs.writeFileSync(f, c);
'
set +e
GATE_OUT3=$(bash "$CHECK" --phase PHASE_ASSET_DOWNLOAD --feature-dir "$FEATURE_DIR" --mode LANDING --format summary 2>&1)
set -e
assertContains "$GATE_OUT3" "NoMissingAssetsInMapping [pass]" "gate passes again once marked [ASSET_UNAVAILABLE]"
_pass "gate treats [ASSET_UNAVAILABLE] as valid"

# ── Phase 10: --allow-unavailable + --mark-unavailable path ───────────────
echo "Phase 10: agent --mark-unavailable flag marks specific nodes"
# Reset scratch mapping + public images by rerunning agent with one node flagged.
rm -rf public/images
git checkout -- "$FEATURE_DIR/figma-extract/_index.md" 2>/dev/null || \
  cp "$TESTS_ROOT/fixtures/figma-mock-asset-download/specs/001-demo/figma-extract/_index.md" "$FEATURE_DIR/figma-extract/_index.md"

node "$AGENT_SIM" --feature-dir "$FEATURE_DIR" --mark-unavailable "30:5007" --mark-unavailable "50:2005" > /tmp/s44-agent-unavail.log 2>&1
assertEq "$?" "0" "agent with --mark-unavailable exits 0"
AGENT_LOG2=$(cat /tmp/s44-agent-unavail.log)
assertContains "$AGENT_LOG2" "20 downloaded" "agent reports 20 downloaded"
assertContains "$AGENT_LOG2" "2 unavailable" "agent reports 2 unavailable"
# File should NOT exist for marked nodes.
[ ! -f public/images/hero/decorative-8.svg ] \
  && _pass "unavailable node file not written" \
  || _fail "unavailable node still produced file"
# _index.md must list them as [ASSET_UNAVAILABLE].
assertContains "$(cat $FEATURE_DIR/figma-extract/_index.md)" "[ASSET_UNAVAILABLE]" "mapping marks unavailable entries"

set +e
GATE_OUT4=$(bash "$CHECK" --phase PHASE_ASSET_DOWNLOAD --feature-dir "$FEATURE_DIR" --mode LANDING --format summary 2>&1)
set -e
assertContains "$GATE_OUT4" "NoMissingAssetsInMapping [pass]" "gate passes with 2 unavailable-marked entries"
_pass "agent supports selective unavailable marking"

# ── Phase 11: mock server clean shutdown ──────────────────────────────────
echo "Phase 11: figma_mock_stop cleanly terminates server"
figma_mock_stop
set +e
curl -sS --max-time 1 "http://127.0.0.1:$PORT/health" > /dev/null 2>&1
DEAD=$?
set -e
assertNe "$DEAD" "0" "mock no longer responds after figma_mock_stop"
_pass "mock shutdown clean"

echo ""
echo "  ✅ S06 figma-mock-asset-download PASS"
