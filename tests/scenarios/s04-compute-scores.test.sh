#!/usr/bin/env bash
# s04-compute-scores.test.sh — compute-scores.sh must apply the dual-score
# rubric (ADR-012) deterministically and fire the ship/tooling gates per the
# documented predicates. Any drift in weights or thresholds silently
# changes whether a run is considered shippable.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TESTS_ROOT="${TESTS_ROOT:-$(cd "$SCRIPT_DIR/.." && pwd)}"
export TESTS_ROOT

source "$TESTS_ROOT/lib/assert.sh"
source "$TESTS_ROOT/lib/setup.sh"

APEEKKIT_HOME="${APEEKKIT_HOME:-$TESTS_ROOT/..}"
APEEKKIT_SCRIPTS="$APEEKKIT_HOME/.apeekkit/scripts/bash"

SCRATCH=$(setup_scratch_from_fixture compute-scores)
trap 'cleanup_scratch "$SCRATCH"' EXIT
cd "$SCRATCH"

# ─── Case A: mixed scores, no bugs ─────────────────────────────────────────
# Hand-computed expectation (see ADR-012 weights):
#   pipeline = 0.2·9 + 0.3·5 + 0.15·8 + 0.15·7 + 0.1·8 + 0.1·6 = 6.95
#   feature  = 0.35·9 + 0.25·8 + 0.2·7 + 0.15·8 + 0.05·9 = 8.20
#   composite = 0.4·6.95 + 0.6·8.20 = 7.70
#   quadrant  = MED/HIGH (pipeline ∈ [6.0, 7.5), feature ≥ 7.5)
#   shipGate  = PASS (spec 9 ≥ 9, feature 8.20 ≥ 7.0, 0 silent CRITICAL)
#   toolingGate = FAIL (pipeline 6.95 < 7.0)
echo "Case A: mixed scores — arithmetic + gates"
cp audit-analysis-mixed.json case-a.json
bash "$APEEKKIT_SCRIPTS/compute-scores.sh" --input case-a.json

# jq on git-bash preserves trailing-zero formatting from awk's %.2f, so the
# string form is "8.20" not "8.2". Numeric equality would be safer but tooling
# varies; string match against the printed form is portable enough.
assertJsonPath case-a.json '.pipelineScore' '6.95' "pipeline = 6.95"
assertJsonPath case-a.json '.featureScore' '8.20' "feature = 8.20"
assertJsonPath case-a.json '.compositeScore' '7.70' "composite = 7.70"
assertJsonPath case-a.json '.quadrant' 'MED/HIGH' "quadrant MED/HIGH"
assertJsonPath case-a.json '.shipGate.pass' 'true' "ship gate PASS"
assertJsonPath case-a.json '.toolingGate.pass' 'false' "tooling gate FAIL (pipeline 6.95 < 7.0)"
REASON=$(jq -r '.toolingGate.reason' case-a.json)
assertContains "$REASON" "Pipeline score < 7.0" "tooling-fail reason names the threshold"

# ─── Case B: same scores BUT a silent CRITICAL bug — ship must fail ────────
echo "Case B: silent CRITICAL bug → ship gate blocks"
cp audit-analysis-silent-crit.json case-b.json
bash "$APEEKKIT_SCRIPTS/compute-scores.sh" --input case-b.json

assertJsonPath case-b.json '.pipelineScore' '6.95' "same pipeline score"
assertJsonPath case-b.json '.shipGate.pass' 'false' "ship blocked by silent CRITICAL"
SHIP_REASON=$(jq -r '.shipGate.reason' case-b.json)
assertContains "$SHIP_REASON" "silent CRITICAL" "ship-fail reason names the bug class"

# ─── Case C: RUNTIME_BLOCKER also counts against ship gate ─────────────────
echo "Case C: RUNTIME_BLOCKER also blocks ship"
jq '.bugs[0].loudness = "RUNTIME_BLOCKER"' audit-analysis-silent-crit.json > case-c.json
bash "$APEEKKIT_SCRIPTS/compute-scores.sh" --input case-c.json
assertJsonPath case-c.json '.shipGate.pass' 'false' "RUNTIME_BLOCKER also blocks ship"

# ─── Case D: LOUD_FAILURE does NOT block ship (not silent) ─────────────────
echo "Case D: LOUD_FAILURE bug doesn't block ship"
jq '.bugs[0].loudness = "LOUD_FAILURE"' audit-analysis-silent-crit.json > case-d.json
bash "$APEEKKIT_SCRIPTS/compute-scores.sh" --input case-d.json
assertJsonPath case-d.json '.shipGate.pass' 'true' "LOUD_FAILURE is not silent → ship OK"

# ─── Case E: --feature-dir variant reads audit-analysis.json from tree ─────
echo "Case E: --feature-dir mode resolves default input path"
mkdir -p case-e/audit
cp audit-analysis-mixed.json case-e/audit/audit-analysis.json
bash "$APEEKKIT_SCRIPTS/compute-scores.sh" --feature-dir case-e
assertJsonPath case-e/audit/audit-analysis.json '.pipelineScore' '6.95' "--feature-dir resolves and writes in-place"

echo ""
echo "  ✅ S04 compute-scores PASS"
