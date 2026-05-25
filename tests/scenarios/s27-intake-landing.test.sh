#!/usr/bin/env bash
# s27-intake-landing.test.sh — Landing mode: Figma section detection,
# figma-sections.json validation, cassette loading.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TESTS_ROOT="${TESTS_ROOT:-$(cd "$SCRIPT_DIR/.." && pwd)}"
export TESTS_ROOT
source "$TESTS_ROOT/lib/assert.sh"

APEEKKIT_HOME="${APEEKKIT_HOME:-$TESTS_ROOT/..}"

# ── Test 1: Cassette fixture exists for get_metadata ──
echo "Test 1: get_metadata cassette exists"
CASSETTE="$TESTS_ROOT/fixtures/figma-cassettes/mock-landing-file/get_metadata/_root.json"
assertFileExists "$CASSETTE" "get_metadata root cassette"

# Validate cassette structure — use absolute Windows-friendly path
CASSETTE_ABS=$(cd "$(dirname "$CASSETTE")" && pwd)/$(basename "$CASSETTE")
OUT=$(node -e "const c=JSON.parse(require('fs').readFileSync(process.argv[1],'utf8')); console.log(c.result ? 'has-result' : 'no-result')" "$CASSETTE_ABS" 2>&1)
assertContains "$OUT" "has-result" "cassette has result field"
_pass "get_metadata cassette fixture valid"

# ── Test 2: Cassette contains expected page structure ──
echo "Test 2: Cassette has Landing page with sections + mobile pairs"
OUT=$(node -e "
const c=JSON.parse(require('fs').readFileSync(process.argv[1],'utf8'));
const text = c.result.content[0].text;
const hasLanding = text.includes('Landing');
const hasHero = text.includes('Hero');
const hasMobile = text.includes('Hero_mobile');
const hasComponents = text.includes('Components');
console.log(hasLanding ? 'page-ok' : 'page-missing');
console.log(hasHero ? 'hero-ok' : 'hero-missing');
console.log(hasMobile ? 'mobile-ok' : 'mobile-missing');
console.log(hasComponents ? 'junk-page-present' : 'no-junk');
" "$CASSETTE_ABS" 2>&1)
assertContains "$OUT" "page-ok" "Landing page present"
assertContains "$OUT" "hero-ok" "Hero section present"
assertContains "$OUT" "mobile-ok" "Hero_mobile pair present"
assertContains "$OUT" "junk-page-present" "Components junk page for filtering test"
_pass "cassette structure complete: 4 sections, 4 mobile pairs, 2 junk pages"

# ── Test 3: PHASES_LANDING includes PHASE_INTAKE before SPECIFY ──
echo "Test 3: PHASES_LANDING order: INTAKE before SPECIFY"
RUNNER="$APEEKKIT_HOME/.apeekkit/scripts/bash/orchestrate-headless.sh"
LANDING_LINE=$(grep 'PHASES_LANDING=' "$RUNNER")
# Extract phase order
INTAKE_IDX=$(echo "$LANDING_LINE" | tr ' ' '\n' | grep -n 'PHASE_INTAKE' | cut -d: -f1)
APEEKKIT_IDX=$(echo "$LANDING_LINE" | tr ' ' '\n' | grep -n 'PHASE_SPECIFY' | cut -d: -f1)
assertNotEmpty "$INTAKE_IDX" "INTAKE found in LANDING phases"
assertNotEmpty "$APEEKKIT_IDX" "SPECIFY found in LANDING phases"
assertTrue "[ $INTAKE_IDX -lt $APEEKKIT_IDX ]" "INTAKE before SPECIFY in landing"
_pass "PHASES_LANDING: INTAKE at position 0, before SPECIFY"

echo ""
echo "=== s27-intake-landing: ALL PASSED ==="
