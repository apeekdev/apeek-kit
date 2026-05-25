#!/usr/bin/env bash
# compute-scores.sh — Compute dual-score (Pipeline + Feature) from audit-analysis.json
#
# Reference: docs/adr/012-dual-score-rubric.md
#
# Usage:
#   compute-scores.sh --input AUDIT_JSON [--output OUT_JSON]
#   compute-scores.sh --feature-dir DIR        # reads DIR/audit/audit-analysis.json
#
# Input JSON shape (partial, required fields):
#   {
#     "breakdown": {
#       "pipeline": {
#         "phaseCompliance": N, "silentRecall": N, "artifactCompleteness": N,
#         "mechanicalReliability": N, "attentionDecay": N, "fixLoopEffectiveness": N
#       },
#       "feature": {
#         "specFidelity": N, "severity": N, "testCoverage": N,
#         "nonRegression": N, "codeHygiene": N
#       }
#     },
#     "bugs": [{ "id": "...", "severity": "CRITICAL|HIGH|MEDIUM|LOW",
#                "loudness": "SILENT_BOMB|RUNTIME_BLOCKER|LOUD_FAILURE|COSMETIC",
#                "fixability": 0.1|0.3|0.7|1.0 }]
#   }
#
# Emits computed: pipelineScore, featureScore, compositeScore, quadrant, shipGate, toolingGate

set -euo pipefail

# ── Dependency check ────────────────────────────────────────────────────────
command -v jq >/dev/null 2>&1 || { echo "compute-scores.sh: requires 'jq'" >&2; exit 3; }
command -v awk >/dev/null 2>&1 || { echo "compute-scores.sh: requires 'awk'" >&2; exit 3; }

# ── Arg parsing ─────────────────────────────────────────────────────────────
INPUT=""
OUTPUT=""
FEATURE_DIR=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --input) INPUT="$2"; shift 2 ;;
    --output) OUTPUT="$2"; shift 2 ;;
    --feature-dir) FEATURE_DIR="$2"; shift 2 ;;
    *) echo "Unknown arg: $1" >&2; exit 2 ;;
  esac
done

if [[ -z "$INPUT" && -n "$FEATURE_DIR" ]]; then
  INPUT="$FEATURE_DIR/audit/audit-analysis.json"
fi

[[ -z "$INPUT" ]] && { echo "Missing --input or --feature-dir" >&2; exit 2; }
[[ -f "$INPUT" ]] || { echo "Input not found: $INPUT" >&2; exit 2; }

if [[ -z "$OUTPUT" ]]; then
  OUTPUT="$INPUT"  # in-place update
fi

# ── Helpers ─────────────────────────────────────────────────────────────────
jq_get() { jq -r "$1" "$INPUT" 2>/dev/null || echo "0"; }

# ── Pipeline Score ──────────────────────────────────────────────────────────
PC=$(jq_get '.breakdown.pipeline.phaseCompliance // 0')
SR=$(jq_get '.breakdown.pipeline.silentRecall // 0')
AC=$(jq_get '.breakdown.pipeline.artifactCompleteness // 0')
MR=$(jq_get '.breakdown.pipeline.mechanicalReliability // 0')
AD=$(jq_get '.breakdown.pipeline.attentionDecay // 0')
FL=$(jq_get '.breakdown.pipeline.fixLoopEffectiveness // 0')

PIPELINE=$(awk "BEGIN {printf \"%.2f\", 0.20*$PC + 0.30*$SR + 0.15*$AC + 0.15*$MR + 0.10*$AD + 0.10*$FL}")

# ── Feature Score ───────────────────────────────────────────────────────────
SF=$(jq_get '.breakdown.feature.specFidelity // 0')
SV=$(jq_get '.breakdown.feature.severity // 0')
TC=$(jq_get '.breakdown.feature.testCoverage // 0')
NR=$(jq_get '.breakdown.feature.nonRegression // 0')
CH=$(jq_get '.breakdown.feature.codeHygiene // 0')

FEATURE=$(awk "BEGIN {printf \"%.2f\", 0.35*$SF + 0.25*$SV + 0.20*$TC + 0.15*$NR + 0.05*$CH}")

# ── Composite ───────────────────────────────────────────────────────────────
COMPOSITE=$(awk "BEGIN {printf \"%.2f\", 0.4*$PIPELINE + 0.6*$FEATURE}")

# ── Quadrant ────────────────────────────────────────────────────────────────
level() {
  local score="$1"
  awk -v s="$score" 'BEGIN {if (s >= 7.5) print "HIGH"; else if (s >= 6.0) print "MED"; else print "LOW"}'
}

P_LEVEL=$(level "$PIPELINE")
F_LEVEL=$(level "$FEATURE")
QUADRANT="$P_LEVEL/$F_LEVEL"

# ── Gates ───────────────────────────────────────────────────────────────────
# Count silent CRITICAL unfixed
SILENT_CRIT=$(jq '[.bugs[]? | select(.severity == "CRITICAL" and (.loudness == "SILENT_BOMB" or .loudness == "RUNTIME_BLOCKER"))] | length' "$INPUT" 2>/dev/null || echo "0")

SHIP_PASS="true"
SHIP_REASON=""
if [[ "$SILENT_CRIT" -gt 0 ]]; then
  SHIP_PASS="false"
  SHIP_REASON="$SILENT_CRIT silent CRITICAL unfixed"
fi

# Check spec fidelity threshold
FID_OK=$(awk "BEGIN {print ($SF >= 9.0) ? 1 : 0}")
if [[ "$FID_OK" -ne 1 && "$SHIP_PASS" == "true" ]]; then
  SHIP_PASS="false"
  SHIP_REASON="Spec fidelity < 90%"
fi

# Check feature score threshold
FEAT_OK=$(awk "BEGIN {print ($FEATURE >= 7.0) ? 1 : 0}")
if [[ "$FEAT_OK" -ne 1 && "$SHIP_PASS" == "true" ]]; then
  SHIP_PASS="false"
  SHIP_REASON="Feature score < 7.0"
fi

# Tooling gate
TOOLING_PASS="true"
TOOLING_REASON=""
REC_OK=$(awk "BEGIN {print ($SR >= 5.0) ? 1 : 0}")
MR_OK=$(awk "BEGIN {print ($MR >= 7.0) ? 1 : 0}")
PIP_OK=$(awk "BEGIN {print ($PIPELINE >= 7.0) ? 1 : 0}")

[[ "$REC_OK" -ne 1 ]] && { TOOLING_PASS="false"; TOOLING_REASON="Silent recall < 50%"; }
[[ "$MR_OK" -ne 1 && "$TOOLING_PASS" == "true" ]] && { TOOLING_PASS="false"; TOOLING_REASON="Mechanical reliability < 7.0"; }
[[ "$PIP_OK" -ne 1 && "$TOOLING_PASS" == "true" ]] && { TOOLING_PASS="false"; TOOLING_REASON="Pipeline score < 7.0"; }

# ── Write output JSON ───────────────────────────────────────────────────────
tmp=$(mktemp)
jq --arg pipeline "$PIPELINE" \
   --arg feature "$FEATURE" \
   --arg composite "$COMPOSITE" \
   --arg quadrant "$QUADRANT" \
   --arg ship_pass "$SHIP_PASS" \
   --arg ship_reason "$SHIP_REASON" \
   --arg tooling_pass "$TOOLING_PASS" \
   --arg tooling_reason "$TOOLING_REASON" \
   '.pipelineScore = ($pipeline | tonumber)
    | .featureScore = ($feature | tonumber)
    | .compositeScore = ($composite | tonumber)
    | .quadrant = $quadrant
    | .shipGate = {pass: ($ship_pass == "true"), reason: $ship_reason}
    | .toolingGate = {pass: ($tooling_pass == "true"), reason: $tooling_reason}' \
   "$INPUT" > "$tmp"

mv "$tmp" "$OUTPUT"

# ── Print summary ───────────────────────────────────────────────────────────
cat <<EOF
Pipeline Score:  $PIPELINE/10  [$P_LEVEL]
Feature Score:   $FEATURE/10  [$F_LEVEL]
Composite:       $COMPOSITE/10
Quadrant:        $QUADRANT

Ship Gate:    $([ "$SHIP_PASS" = "true" ] && echo "✅ PASS" || echo "❌ FAIL — $SHIP_REASON")
Tooling Gate: $([ "$TOOLING_PASS" = "true" ] && echo "✅ PASS" || echo "❌ FAIL — $TOOLING_REASON")

JSON updated: $OUTPUT
EOF
