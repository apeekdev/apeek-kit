---
description: Fix visual findings from verify-visual (landing mode, ADR-011). Reads Playwright/Figma diff report and applies targeted CSS corrections. Differs from apeekkit.fix — works on visual diffs, not code-vs-spec.
handoffs:
  - label: Re-verify visual fixes
    agent: apeekkit.verify-visual
    prompt: Re-run visual verification after CSS fixes
    send: true
---

## User Input

```text
$ARGUMENTS
```

**Supported arguments**:

- `--feature-dir PATH` — Feature directory
- `--issue ID` — Fix specific finding (e.g., `V001`)
- `--severity MIN` — Only fix issues at or above severity: `CRITICAL`, `HIGH`, `MEDIUM`, `LOW` (default: `MEDIUM`)
- `--dry-run` — Show proposed CSS changes without applying
- `--max-fixes N` — Stop after N fixes applied (default: 10)

## Language

Load documentation language rules from `.apeekkit/configs/docs-language.md` and apply them to all output produced by this command.

## Scope

**In-scope**:

- CSS/Tailwind class modifications in `.tsx`/`.css` files
- Inline `style={{}}` adjustments for dynamic values
- Adding responsive modifiers (`max-lg:`, `md:`, `lg:`)
- Fixing absolute positioning (left/top/right/bottom values)
- Adjusting z-index stacking
- Replacing asset URLs (src, background-image)

**Out-of-scope** (defer to apeekkit.fix):

- Component logic changes
- Props signature changes
- State management / hooks
- API contract changes

## Outline

### Step 1 — Load report + figma-extract

1. Read `verification/report-visual.md`
2. Read `figma-extract/_index.md` and all section `.md` files (source of truth for spacing/colors/typography)
3. Parse findings into list: `[{id, section, viewport, type, severity, expected, actual, fix_hint, file, line?}]`

### Step 2 — Filter findings

1. Filter by `--severity` (default: MEDIUM+)
2. Filter by `--issue` if provided (single finding)
3. Sort by: CRITICAL > HIGH > MEDIUM > LOW, then by section order from `ui/_index.md`

### Step 3 — Per-finding fix strategy

For each finding, dispatch fix by type:

#### Type: SPACING_DRIFT

**Source of truth**: `figma-extract/{section}.md` spacing map
**Strategy**:

1. Read target file (from `fix_hint` or `ui/{section}.md` file reference)
2. Find the element: use DOM selector from Playwright trace or nearest identifiable className
3. Modify Tailwind class: `gap-8` → `gap-10`, or `p-4` → `p-6`, or `style={{gap: 32}}` → `style={{gap: 40}}`
4. For both desktop and mobile — check if responsive modifier needed

#### Type: MOBILE_OVERFLOW

**Cause**: element extends past mobile viewport (375px usually)
**Strategy**:

1. Identify overflowing element (from trace / screenshot data)
2. Options:
   - Add `max-w-full` or `max-w-screen`
   - Add `overflow-hidden` on parent
   - Replace fixed width with `w-auto` or `w-full`
   - Add `max-lg:w-full` if Tailwind
   - For absolute elements: change coordinates for mobile: `left-[-20px] max-lg:left-0`

#### Type: POSITIONING

**Cause**: absolute element with wrong coordinates (child outside parent, z-index wrong)
**Strategy**:

1. Read figma-extract coordinates for expected position
2. Convert Figma px to Tailwind classes: `top-[40px]`, `left-[120px]`, `z-10`
3. For responsive: `max-lg:hidden` if decorative blob should be desktop-only
4. Ensure parent has `relative` class

#### Type: TYPOGRAPHY_DRIFT

**Source of truth**: `figma-extract/{section}.md` typography
**Strategy**:

1. Map Figma font-size to Tailwind: `32px` → `text-[32px]` or `text-3xl` (if exact match)
2. For responsive: `text-2xl md:text-3xl lg:text-4xl`
3. Check font-weight (300/400/500/600/700) → `font-light/normal/medium/semibold/bold`
4. Check line-height → `leading-tight/normal/relaxed` or `leading-[1.5]`

#### Type: COLOR_MISMATCH

**Source of truth**: Tailwind config (`tailwind.config.{js,ts}`) + figma-extract colors
**Strategy**:

1. Map Figma hex to nearest Tailwind token: `#1E293B` → `slate-800`
2. If no token → use arbitrary value: `bg-[#1E293B]`
3. Ensure consistency: if brand color already exists in config, reuse

#### Type: ASSET_MISSING

**Strategy**:

1. Check if asset exists in `public/` or `src/assets/`
2. If not → extract from Figma via MCP `mcp__plugin_figma_figma__get_image` or download URL
3. Save to `public/{section}/` with semantic name
4. Update `src` attribute

#### Type: LAYOUT_BREAK

**Severity CRITICAL** — section missing or order wrong
**Strategy**:

1. Re-check `ui/_index.md` section order
2. Verify `App.tsx` or `page.tsx` renders sections in correct order
3. If section missing → dispatch `apeekkit.implement-ui --component {section}` (bypass this fixer)

### Step 4 — Apply fixes

For each finding:

1. Read target file content
2. Apply edit (show diff if `--dry-run`)
3. Commit changes per finding OR batched per section
4. Log in `fix-visual-log.md`

### Step 5 — Constraint checks

Before writing changes, verify:

- **No logic changes**: only CSS classes / inline styles / asset paths modified
- **No prop changes**: component signatures unchanged
- **Tailwind config consistency**: no arbitrary values for colors already in palette
- **Mobile-first**: responsive modifiers use `max-lg:` or `md:` correctly, not conflicting

### Step 6 — Max-fixes cap

Stop after `--max-fixes N` fixes (default: 10). Remaining findings → `fix-visual-pending.md`.

Reason: large visual diffs often have cascading issues. Better to fix 10 → re-verify → iterate than apply 50 uncertain fixes.

### Step 7 — Generate summary

```
🎨 Visual Fixes Applied

Fixed: {N}/{total} findings
  - {crit} CRITICAL
  - {high} HIGH
  - {med} MEDIUM
  - {low} LOW
Deferred: {pending} ({reason})

Files modified: {count}
  - src/components/HeroSection.tsx (2 changes)
  - src/components/ContactForm.tsx (1 change)
  - public/hero/blob-decoration.svg (asset replaced)

Next: apeekkit.verify-visual --feature-dir {FEATURE_DIR}
```

## Safety checks

1. **Never regenerate components** — only modify existing CSS/style
2. **Never change component hierarchy** — defer to `apeekkit.implement-ui` for structural fixes
3. **Tailwind arbitrary values** `bg-[#xxx]` — avoid if token exists; prefer `bg-brand-primary`
4. **Responsive modifiers** — check if adding `max-lg:X` breaks desktop; prefer `md:Y` patterns
5. **Z-index** — avoid introducing new z-levels; reuse existing (`z-10`, `z-20`, `z-50`)

## Integration with fix-cycle

`fix-visual` may be called from:

- `orchestrate-headless.sh --landing` PHASE_FIX_VISUAL (automatic after verify-visual finds issues)
- Manual: `/apeekkit.fix-visual --severity HIGH`

In epic mode — not applicable (landing is always single-spec).

**Max cycles**: 2 per landing feature (visual fixes often cascade — 2 iterations usually sufficient).

<!-- GENERATED FROM CONTRACT — do not edit this block manually.
     Source of truth: .apeekkit/contracts/phase-contracts.yaml → PHASE_FIX_VISUAL.
     Regenerate via: bash .apeekkit/scripts/bash/generate-spec-stubs.sh
     Manual edits inside this block will be overwritten. -->

## Phase Contract (PHASE_FIX_VISUAL)

### Consumes

- `{FEATURE_DIR}/verification/report-visual.md`
- `src/components/sections/*.tsx`

### Produces

- `src/**/*.tsx`
- `{FEATURE_DIR}/verification/fix-visual-log.md` — optional

### Post-conditions (validated by bash gate)

- **`NoCriticalRemainingVisual`**: after fix-visual cycle, report-visual.md must not have open findings at specified severity levels. Default — CRITICAL only. Strict projects can expand to ['CRITICAL', 'HIGH'] via project-local YAML override (FIX-037).

<!-- /GENERATED FROM CONTRACT -->
