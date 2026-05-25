---
description: Visual verification for landing mode (ADR-011). Playwright screenshots + Figma MCP compare → detect mobile responsive / overflow / z-index / absolute positioning issues missed by text-based verify-ui.
handoffs:
  - label: Fix visual issues
    agent: apeekkit.fix-visual
    prompt: Apply CSS corrections based on visual diff report
    send: true
---

## User Input

```text
$ARGUMENTS
```

**Supported arguments**:

- `--feature-dir PATH` — Feature directory (default: auto-detect)
- `--section NAME` — Verify single section (default: all sections from `ui/*.md`)
- `--url URL` — Deployed URL to verify against (default: `http://localhost:3000` from dev server)
- `--viewports LIST` — Comma-separated px widths.
  - **Pass 9 default (FIX-038)**: `375,768,1280,1440,1520,1700,1920` — 7-viewport sweep to catch responsive gaps between Figma artboard 1920 and common laptop 1520. Runtime ~2.3× slower than legacy mode.
  - Legacy 3-viewport mode: `--viewports 375,768,1520`.
  - Minimum required by `MultiViewportCoverage` gate: 5 of 7 expected viewports mentioned in report.
- `--output PATH` — Report path (default: `verification/report-visual.md`)

## Language

Load documentation language rules from `.apeekkit/configs/docs-language.md` and apply them to all output produced by this command.

## Outline

### Step 1 — Resolve feature + dependencies

1. If `--feature-dir` not provided → auto-detect via `check-prerequisites.sh`
2. Verify `ui/_index.md` and `figma-extract/_index.md` exist. If not → error: "verify-visual requires ui/\*.md AND figma-extract/ (run apeekkit.ui + apeekkit.figma-extract first)"
3. Check Playwright available in project (`npx playwright --version`) — if missing → install prompt or offer skip
4. Check Figma MCP tool available (`mcp__plugin_figma_figma__*`) — if not → partial mode (only Playwright, no Figma comparison)

### Step 2 — Determine sections to verify

1. List all `ui/*.md` files (excluding `_index.md`)
2. If `--section NAME` → filter to that one
3. For each section, extract from `ui/{Section}.md`:
   - Expected Figma URL or node-id
   - Expected viewport breakpoints
   - Key visual properties (layout, spacing, colors)

### Step 3 — Launch dev server if needed

1. If `--url` not provided → check if dev server running (`curl -s http://localhost:3000`)
2. If not running → launch `npm run dev` in background, wait for ready
3. Store URL for screenshot step

### Step 4 — Playwright screenshots per section × viewport

For each (section, viewport):

1. `await page.setViewportSize({width, height})` — width from `--viewports`, height = 3000 (full scroll)
2. `await page.goto(url)` with 2s network-idle wait
3. Scroll to `[data-section="{section}"]` or section anchor
4. Screenshot full section element → `verification/screenshots/{section}-{viewport}.png`

Store metadata: timestamp, user-agent, viewport, section DOM bounds.

### Step 5 — Figma reference extraction per section

If Figma MCP available:

1. For each section, call `mcp__plugin_figma_figma__get_screenshot` on expected node-id
2. Save to `verification/screenshots/{section}-figma-{desktop|mobile}.png`
3. Extract computed properties: spacing map, colors, fonts, asset URLs from `figma-extract/{Section}.md`

### Step 6 — Visual comparison (6 pass matrix)

For each (section, viewport) compare Playwright vs Figma:

**Pass 1 — Overall layout**:

- Section presence, ordering, vertical flow
- Major regions: header/hero/content/footer detected in DOM

**Pass 2 — Spacing & gaps**:

- `getComputedStyle` padding/margin/gap/row-gap for each direct child
- Compare vs `figma-extract/{Section}.md` spacing map (± 4px tolerance)
- Flag: `Section Hero: gap desktop=32px expected 40px (figma-extract line 23)`

**Pass 3 — Typography**:

- font-size, font-weight, line-height, letter-spacing for h1/h2/h3/p/button
- Compare vs Figma (± 1px tolerance for font-size)
- Flag: `Hero h1: font-size 48px expected 64px desktop`

**Pass 4 — Absolute positioning & overflow**:

- Find all `position: absolute` elements
- Check bounding box inside parent (no overflow unless `overflow: hidden` or clipping intended)
- Check z-index stacking (flag if child element covered by sibling)
- Mobile-specific: blob/decorative absolute elements often break mobile — flag if element extends > viewport width

**Pass 5 — Colors**:

- Extract actual backgrounds / text colors via getComputedStyle
- Compare vs Figma hex values
- Flag inversions, wrong brand colors

**Pass 6 — Assets**:

- For each `<img>` and `background-image`, verify source matches `figma-extract/_index.md` asset mapping
- Flag missing assets or substituted placeholders

### Step 7 — Classify findings

For each visual mismatch, classify:

| Type               | Example                                         | Severity |
| ------------------ | ----------------------------------------------- | -------- |
| `LAYOUT_BREAK`     | Section missing, order wrong                    | CRITICAL |
| `MOBILE_OVERFLOW`  | Element extends past viewport on mobile         | HIGH     |
| `POSITIONING`      | Absolute element overlaps important content     | HIGH     |
| `SPACING_DRIFT`    | Padding/gap off by > 8px                        | MEDIUM   |
| `TYPOGRAPHY_DRIFT` | Font-size off by > 2px                          | MEDIUM   |
| `COLOR_MISMATCH`   | Wrong color (not palette-aligned)               | MEDIUM   |
| `ASSET_MISSING`    | Image 404 or wrong src                          | HIGH     |
| `COSMETIC`         | Minor (±2px spacing, anti-aliasing differences) | LOW      |

### Step 8 — Generate report

Write to `verification/report-visual.md`:

```markdown
# Visual Verification Report

**Date**: {timestamp}
**Viewports tested**: {list}
**Sections verified**: N/M
**Tool**: verify-visual (ADR-011)

## Summary

| Severity | Count |
| -------- | ----- |
| CRITICAL | N     |
| HIGH     | N     |
| MEDIUM   | N     |
| LOW      | N     |

## Findings

### {section}-{viewport}

| #    | Type          | Severity | Expected  | Actual    | Fix hint                                             |
| ---- | ------------- | -------- | --------- | --------- | ---------------------------------------------------- |
| V001 | SPACING_DRIFT | MEDIUM   | gap: 40px | gap: 32px | Increase Tailwind class gap-10 in HeroSection.tsx:47 |

Screenshots: [desktop](screenshots/hero-1520.png), [mobile](screenshots/hero-375.png), [figma](screenshots/hero-figma-desktop.png)

## Visual Diff Summary

| Section     | Desktop  | Mobile               | Overall |
| ----------- | -------- | -------------------- | ------- |
| Hero        | ⚠️ 1 MED | ❌ 1 HIGH (overflow) | 🔴 FAIL |
| Services    | ✅       | ✅                   | ✅ PASS |
| ContactForm | ⚠️ 1 MED | ✅                   | 🟡 WARN |
```

### Step 9 — Output

```
🎨 Visual Verification Complete

Sections: {pass}/{total} PASS
Findings: {total} ({crit}C {high}H {med}M {low}L)
Viewports: desktop (1520px), tablet (768px), mobile (375px)

Critical: {list of CRITICAL findings with location}

Report: verification/report-visual.md
Screenshots: verification/screenshots/

Next: apeekkit.fix-visual (apply corrections)
```

## Integration notes

**Dependencies**:

- `@playwright/test` or `playwright` in project `package.json`
- Dev server runnable via `npm run dev` (auto-detected in Step 3)
- Figma MCP server active (optional — graceful degradation if absent)

**Runtime**: ~30s–2min depending on viewport count × section count. Parallelizable with `Promise.all`.

**False-positive mitigation**:

- Ignore ± 1px differences (sub-pixel rendering)
- Ignore font rendering differences across OS (anti-aliasing)
- Tolerance configurable per-section via `ui/{Section}.md` frontmatter: `visual-tolerance-px: 4`

**Map to dual-score** (ADR-012):

- Visual findings with SILENT_BOMB loudness feed `feature.non_regression` and `feature.severity` categories
- `LAYOUT_BREAK` + `MOBILE_OVERFLOW` = CRITICAL silent bombs (user sees but verify-ui couldn't catch)

<!-- GENERATED FROM CONTRACT — do not edit this block manually.
     Source of truth: .apeekkit/contracts/phase-contracts.yaml → PHASE_VERIFY_VISUAL.
     Regenerate via: bash .apeekkit/scripts/bash/generate-spec-stubs.sh
     Manual edits inside this block will be overwritten. -->

## Phase Contract (PHASE_VERIFY_VISUAL)

### Consumes

- `src/components/sections/*.tsx`
- `{FEATURE_DIR}/figma-extract/*.md` — **mobile-aware** — MUST read `*_mobile.md` files alongside desktop
- `{FEATURE_DIR}/ui/*.md`

### Produces

- `{FEATURE_DIR}/verification/report-visual.md` — required
- `{FEATURE_DIR}/verification/screenshots/*.png` — cardinality: 10..n

### Post-conditions (validated by bash gate)

- **`VisualReportPresent`**: verification/report-visual.md must be created — pipeline cannot COMPLETE without visual verify
- **`ScreenshotsGenerated`**: minimum 6 screenshots (3 viewports × 2+ sections)
- **`MultiViewportCoverage`** **(warn)**: warn if verify-visual report did not cover enough viewports. Fixed-pixel Figma layout often breaks between 1520 and 1920 — intermediate breakpoints (1280/1440/1700) needed to catch responsive bugs early

<!-- /GENERATED FROM CONTRACT -->
