---
description: Style UI components per Figma design and ui/*.md specs
handoffs:
  - label: Verify UI
    agent: apeekkit.verify-ui
    prompt: Verify UI styling against specs
    send: true
---

## User Input

```text
$ARGUMENTS
```

**Supported arguments:**

- `--component ComponentName` — Style specific component only
- `--skip-figma` — Skip Figma fetch, use [VISUAL_TODO] markers

## Language

All **produced project documentation** MUST be written in **English**.
Source operational artifacts (commands, templates) MUST remain in English.

## Prerequisites

This command requires:

- `ui/*.md` exists (created by `/apeekkit.ui`)
- `[UI]` tasks in tasks.md (created by `/apeekkit.tasks`)
- Components created by `/apeekkit.implement` (functional, with `[STYLE_TODO]` markers)

## Outline

1. **Load Prerequisites**
   Run `.apeekkit/scripts/bash/check-prerequisites.sh --json --require-tasks --include-tasks` from repo root.
   Parse FEATURE_DIR and SRC_DIR. All paths must be absolute.

2. **Find UI Tasks**
   Run `.apeekkit/scripts/bash/parse-tasks.sh --feature-dir "$FEATURE_DIR" --filter "[UI]" --status pending --json`

   If no `[UI]` tasks found:
   - Try fallback: `grep -l "\[STYLE_TODO\]" "$SRC_DIR"/**/*.tsx`
   - If still nothing → exit: "No UI tasks or [STYLE_TODO] markers found."

3. **Resolve Component File Paths**
   For each UI task (e.g., "T011 [UI] Style LoginForm"):

   **Primary — from ui/\*.md Path field:**

   ```markdown
   # ui/LoginForm.md

   **Path**: frontend/src/components/auth/LoginForm.tsx
   ```

   **Fallback — convention + find:**

   ```bash
   find "$SRC_DIR" -name "LoginForm.tsx" -type f
   ```

   **Fallback 2 — ask user:**

   ```
   Multiple matches for LoginForm:
   1. frontend/src/components/auth/LoginForm.tsx
   2. frontend/src/components/legacy/LoginForm.tsx
   Select [1-2]:
   ```

4. **Find [STYLE_TODO] Markers** (hints for precision)

   ```bash
   grep -n "\[STYLE_TODO\]" "$COMPONENT_FILE"
   ```

   Output example:

   ```
   15:  {/* [STYLE_TODO] Container: padding, background */}
   22:  // [STYLE_TODO] Input: border, focus state
   ```

   **If no markers**: Style entire component per ui/\*.md spec.

5. **Load Visual Specs from ui/\*.md**
   For each component, extract from its ui/\*.md:
   - **Figma References** table → URLs for each state
   - **Visual Status** table → what needs styling
   - **Dependencies** → design system imports
   - **Section Spacing** block → exact padding/gap values (if present)

5a. **DS Token Resolution** (MANDATORY pre-step before ANY styling)

Before writing or modifying Tailwind classes, discover the project's design system tokens:

1.  **Find config files**:
    - `glob **/tailwind.config.{js,ts,cjs}` (exclude node_modules) → read `theme.extend.fontFamily`, `theme.extend.colors`
    - `glob **/globals.css` or `**/global.css` → read CSS variables (`--font-family`, `--font-size-*`, color vars)

2.  **Build resolution table** (keep in working memory for entire session):

    | Raw (from Figma) | DS Token                                       | Action                                                             |
    | ---------------- | ---------------------------------------------- | ------------------------------------------------------------------ |
    | font-family: {X} | Check if X ∈ tailwind fontFamily.sans variable | If yes → **remove** font-family (inherited from body)              |
    | 12px             | text-xs                                        | Use tailwind class                                                 |
    | 14px             | text-sm                                        | Use tailwind class                                                 |
    | 16px             | text-base                                      | Use tailwind class                                                 |
    | 18px             | text-lg                                        | Use tailwind class                                                 |
    | 20px             | text-xl                                        | Use tailwind class                                                 |
    | hex color        | Check tailwind colors + CSS vars               | If matches semantic token → use it (e.g., `text-muted-foreground`) |

3.  **Anti-pattern: `font-['FontName']`**:
    - If tailwind config defines `fontFamily.sans` with a CSS variable → `font-['AnyFont']` is ALWAYS wrong
    - The font is inherited from `body { font-family: var(--font-family) }` → omit font-family entirely
    - Only use explicit font class if the component needs a DIFFERENT font than body default

4.  **During all subsequent styling steps**: for every raw value from Figma/get_design_context:
    - Check resolution table FIRST
    - If token exists → use token
    - If no token → keep raw value (acceptable for genuine one-off values not in DS)

5b. **Load figma-extract data** (if `{FEATURE_DIR}/figma-extract/_index.md` exists):

- **Page Spacing Map** → inter-section gap values. Apply to `<main>` wrapper or per-section `mt-[X]`
- **Asset Mapping** → local image file paths. Replace `[ASSET_TODO]` placeholders with real image elements:
  - If Asset `Format=SVG` → use `<img src="..." />` (NOT next/image `<Image>` — SVGs with CSS variables fail in next/image optimizer)
  - If Asset `Format=PNG` or `Format=JPEG` → use next/image `<Image src="..." />`
- **Absolute Elements** → copy exact className strings from `### Absolute Elements` table in extract. Do NOT approximate.
- **Raw JSX** (`figma-extract/{Section}.raw.txt`) → reference if visual details in ui/\*.md seem wrong or incomplete

### 🚫 HARD PROHIBITIONS (FIX-028) — gate `NoInventedFallbacks` BLOCKS pipeline on violation

If Asset Mapping references `public/images/<section>/<name>.<ext>` but the file is **NOT on disk** — this means `PHASE_ASSET_DOWNLOAD` failed for that asset. **NEVER compensate by inventing a fallback.** Specifically forbidden:

1. **No abbreviation / initials helpers.** Do not write `getAbbreviation(name)`, `getInitials(name)`, `name.substring(0,2).toUpperCase()`, or similar. These render 2-letter text badges instead of logos — anti-pattern.
2. **No placeholder text content.** Never hard-code `"Article Title"`, `"Sample article"`, `"Lorem ipsum..."` for blog/article titles. Text either comes **verbatim from Figma** or is explicitly marked `[TEXT_TODO]` for downstream visibility.
3. **No synthetic SVG stubs.** Do not generate inline `<svg>` geometric shapes to replace missing logo files. SVG geometry must come from real asset downloads.
4. **No solid-div placeholders for image positions.** If Figma has a mockup/screenshot/phone-image at position X, do not substitute `<div class="bg-[#xxx] aspect-[W/H]">` — this is visually empty. Either use the real `<img>` / `<Image>` from Asset Mapping, or raise `[ASSET_MISSING: public/images/<section>/<name>.<ext>]` marker in a JSX comment.

**Correct flow when asset is missing:**

- Leave `[ASSET_TODO]` marker in the code with the expected path in the comment
- Do NOT silently delete the marker
- `NoUnresolvedMarkers` gate will block — fix by re-running PHASE_ASSET_DOWNLOAD or downloading manually

**Why this matters:** post-mortem of v2 prod run showed agents bypass `NoUnresolvedMarkers` gate by simply deleting markers + substituting `getAbbreviation()` or `"Article Title"`. 7 of 11 sections had image-regressions. FIX-028 closes this via `NoInventedFallbacks` gate — but the gate is a safety net, the real solution is **do not invent fallbacks in the first place**.

### 🚫 HARD PROHIBITIONS (FIX-036) — Tailwind v4 syntax / responsive / empty text

Lessons from v3 apeek-landing Playwright audit:

1. **Tailwind v4 theme utility syntax (MANDATORY when project uses `@theme inline`)**:
   If `globals.css` contains `@theme inline { --font-X: ...; }` — use `font-X` (theme utility), NOT `font-[var(--font-X)]` (arbitrary value). In Tailwind v4, arbitrary values with theme-token references do NOT generate a CSS rule → browser ignores the class.

   ```tsx
   // ❌ Does NOT generate CSS in TW v4 with @theme inline
   <h2 className="font-[var(--font-bricolage)]">...</h2>
   // ✅ correct — theme utility
   <h2 className="font-bricolage">...</h2>
   ```

   Check `globals.css` before styling: if you see `@theme inline { --font-X }` — **find the exact utility class name** (convention: name = theme key without the `--font-` prefix).

2. **Responsive widths — fixed-px siblings MUST clamp when viewport < Figma artboard**:
   Figma artboard is usually **1920px**, but production viewport is often **1520px** (default dev + typical laptop). Card with fixed-width children breaks:

   ```tsx
   // ❌ at card_width=1360 (viewport 1520): title.right=607 vs form.left=591 → overlap −16px
   <div className="rounded-[32px] h-[550px]">  {/* card w-full, no max-width */}
     <h2 className="absolute left-[64px] w-[543px]">Title</h2>
     <div className="absolute right-[48px] w-[721px]">Form</div>
   </div>

   // ✅ responsive clamp: title narrows if form needs space
   <h2 className="absolute left-[64px] w-[min(543px,calc(100%-721px-48px-64px-32px))]">...</h2>
   ```

   **Rule**: if sum of fixed-width siblings + their absolute offsets > Figma artboard − 160 (default Container padding), at least one MUST have `min()` / `clamp()` / `max-w-[]`.

3. **Empty text nodes — FORBIDDEN**:
   NEVER set `title=""`, `description=""`, `caption=""` in data objects or JSX. Visually invisible text is both a regression and a placeholder. Correct alternatives:
   - Verbatim from `figma-extract/<Section>.md Text Content` table
   - `[TEXT_TODO]` JSX comment nearby + distinguishable placeholder ("Article 1", "Example Title") that visibly renders
   - NOT empty string (gate `NonEmptyTextNodes` in Pass 7 blocks `title:""`)

   **Why `""` fails**: Pass 4 `NoInventedFallbacks` forbids `"Article Title"`, `"Lorem ipsum"`. If an agent mindlessly switches to empty — visual-verify catches it as LAYOUT_MISSING, but the auto-gate didn't catch it. Pass 7 `NonEmptyTextNodes` closes this pathway.

### 🚫 HARD PROHIBITIONS (FIX-032) — gates `ContainerComponentUsed` + `AbsolutePositionsPreserved`

Two additional v2 post-mortem findings (TechStack icons scattered with flex-wrap instead of absolute coordinates; all 11 sections stretch to 100% viewport without max-width).

1. **Max content width — MANDATORY.** Every section's outer wrapper MUST either:
   - Import `@/components/shared/Container` and wrap content in `<Container>…</Container>`, OR
   - Use explicit `max-w-[1440px] mx-auto` (or another value from Figma constraints) on the outermost `<div>` inside `<Section>`.
     Never leave outermost content as `w-full` without max-width. On viewports >1920px such sections stretch edge-to-edge and absolute-positioned children (form columns, decorative elements) anchor to the viewport edge, breaking proportions.
     `ContainerComponentUsed` gate enforces ratio ≥0.8 across all `src/components/sections/*.tsx`.
2. **Preserve absolute positions from figma-extract / ui spec.** If `figma-extract/<Section>.md` or `ui/<Section>.md` contains a `## Positions` table or `(abs, left=N, top=N, w=W)` tuples — reproduce them 1:1 as Tailwind arbitrary classes (`className="absolute left-[Npx] top-[Mpx] w-[Wpx]"`). NEVER collapse per-element coords into a generic `flex-wrap` / `grid` — this loses the designer's layout intent (e.g., scattered tech-stack icons are designed to look deliberately unaligned, not grid-tidy). `AbsolutePositionsPreserved` gate blocks PHASE_UI if ui/<Section>.md drops >40% of source coords.

5.5. **Fetch Figma Visual Details** (REQUIRED unless `--skip-figma`)

For each component being styled:

a. **Get Figma URL from ui/\*.md Figma References table**

b. **Fetch focused visual data**:

````python # Extraction strategy:
# STEP 1: get_design_context — PRIMARY source for ALL dimensions and text
# STEP 2: get_screenshot — SECONDARY, only for visual cross-check

EXTRACTION = """
MANDATORY: Call get_design_context FIRST. It returns JSX with exact classNames.
Extract ALL values from the JSX code, NOT from screenshots:

      FROM get_design_context (EXACT — never estimate):
      1. Spacing: padding (px-[32px]), margin, gap (gap-[24px]) — exact from className
      2. Dimensions: width (w-[472px]), height (h-[76px]) — exact from className
      3. Colors: background (bg-[#f5f5f5]), text (text-[#364153]), border — exact from className
      4. Typography: font-size (text-[18px]), font-weight (font-medium) — exact from className
      5. Border: radius (rounded-[8px]), width, color (border-[#e5e7eb]) — exact from className
      6. Shadow values — exact from className
      7. Flex layout: direction, align, justify, gap — exact from className
      8. Text content: ALL text inside JSX elements — headings, labels, buttons, placeholders
      9. Element widths: fixed (w-[224px]) vs flexible (flex-1) — exact from className

      FROM get_screenshot (VISUAL CHECK ONLY — never pixel-estimate):
      10. Icon identification (which icon is used)
      11. Visual cross-check: does the screenshot match what the JSX describes?
      12. Text that may be truncated in JSX

      NEVER do this: look at screenshot → "padding looks like ~24px" → use p-[24px]
      ALWAYS do this: read get_design_context JSX → className has px-[32px] → use px-[32px]
      """

      design_context = mcp_figma_get_design_context(
          fileKey=figma_url.file_key,
          nodeId=figma_url.node_id
      )
      variable_defs = mcp_figma_get_variable_defs(
          fileKey=figma_url.file_key,
          nodeId=figma_url.node_id
      )
      ```

c. **Merge with ui/\*.md base styles**:
`python
      for element in component.elements:
          base_style = ui_spec.get_style(element)  # From ui/*.md
          figma_style = visual_details.get(element)  # From fresh Figma
          # Figma overrides ui/*.md for visual details
          final_style = {**base_style, **figma_style}
      `

d. **Handle Figma unavailable**: - Use ui/_.md styles as-is - Add `[VISUAL_TODO]` comment in code - Warn: "Figma unavailable. Styles from ui/_.md only — verify manually."

6. **Fetch Figma Data** (unless `--skip-figma`)
   For each Figma URL in ui/\*.md:
   - Call Figma MCP to get node styles
   - Extract: colors, spacing, typography, shadows
   - Map to design-system.json tokens if available

   **If Figma unavailable**:
   - Add `[VISUAL_TODO]` markers
   - Continue with placeholder styles
   - Warn user: "Figma unavailable. Styles need manual verification."

7. **Apply Styles**
   For each `[STYLE_TODO]` marker or unstyled element:

   a. **Primary source**: Fresh Figma data (from step 5.5)
   b. **Fallback**: ui/\*.md Visual Status table
   c. **Map to design tokens** if `design-system.json` exists:
   - Figma `#155DFC` → check tokens → `bg-primary-600`
   - No token → use exact: `bg-[#155DFC]`
     d. **Apply Tailwind/CSS classes**
     e. **Remove [STYLE_TODO] comment**
     f. **Replace text content**: Compare hardcoded strings in component against
        Figma text extracted in step 5.5. If ANY mismatch — replace code text with
        Figma text VERBATIM. Also replace `[TEXT_TODO]` markers with actual Figma text.
        Common mismatches: invented page titles, shortened placeholders, "improved" labels.
     g. **Replace dimensions**: Compare all size/gap/padding values in component against
        get_design_context JSX classNames. Replace guessed values with exact ones.
        Also replace `[DIM_TODO]` markers with actual values from get_design_context.
        Common mismatches: modal width, card padding, gap between sections, element heights.

   **State styling** (from Figma variants):

   ```tsx
   // Default state from Figma
   className = "px-4 py-2 bg-primary-600 text-white rounded-md";

   // Hover from Figma variant
   className = "... hover:bg-primary-700";

   // Focus from Figma variant
   className = "... focus:ring-2 focus:ring-primary-500 focus:ring-offset-2";

   // Transition from Figma
   className = "... transition-colors duration-150";
````

**Example transformation:**

```tsx
// BEFORE
<button type="submit">
  {/* [STYLE_TODO] Button: colors, hover */}
  Login
</button>

// AFTER
<button
  type="submit"
  className="px-4 py-2 bg-primary-600 text-white rounded hover:bg-primary-700 transition-colors"
>
  Login
</button>
```

8. **Update Visual Status in ui/\*.md**
   After styling each component, update its ui/\*.md:

   a. **Replace [VISUAL_TODO] with actual values**:

   ```markdown
   BEFORE:
   | Default | ABC123 | `.btn` | [VISUAL_TODO] |

   AFTER:
   | Default | ABC123 | `px-4 py-2 bg-primary-600 text-white rounded-md` | ✓ Verified |
   ```

   b. **Add discovered states** (if found in Figma but not in spec):

   ```markdown
   | Hover | ABC123 | `hover:bg-primary-700` | ✓ Verified |
   | Focus | ABC123 | `focus:ring-2 focus:ring-primary-500` | ✓ Verified |
   ```

   c. **Mark unverified** if Figma unavailable:

   ```markdown
   | Default | ABC123 | `px-4 py-2 bg-primary-600` | [VISUAL_TODO] Figma unavailable |
   ```

   d. **Mark mismatch** if discrepancy found:
   - Change status to `[FIGMA_MISMATCH: description]`

9. **Mark Tasks Complete**
   Update tasks.md: `- [ ] T011 [UI]` → `- [X] T011 [UI]`

10. **Report Summary**

    ```
    ✅ Styled 3 components:
    - LoginForm.tsx (5 [STYLE_TODO] resolved)
    - RegisterForm.tsx (3 [STYLE_TODO] resolved)
    - Button.tsx (2 [STYLE_TODO] resolved)

    ⚠️ 1 component needs manual review:
    - Modal.tsx ([VISUAL_TODO] markers remain - Figma unavailable)

    💡 Next: Run /apeekkit.verify-ui to validate styling
    ```

## Critical Rules

1. **DO NOT modify**:
   - Function signatures
   - Props interfaces
   - State management logic
   - Event handler logic
   - Accessibility attributes (aria-\*, role)
   - Test files

2. **ONLY modify**:
   - `className` attributes (including layout direction: flex-row↔flex-col, items-_, justify-_, gap-\*)
   - `style` objects
   - CSS/Tailwind classes
   - Wrapper divs for layout (if needed for styling)

   > **Layout direction IS visual styling.** If Figma shows `flex-col items-center`
   > but code has `flex items-center` (row) — fix it. This is in scope.

3. **If logic change needed**:
   - Add comment: `// [LOGIC_ISSUE] description`
   - Do NOT fix it
   - Report in output summary

4. **Figma is SOT for visuals**:
   - Never guess colors, spacing, typography
   - No "looks about right" decisions
   - If uncertain → `[VISUAL_TODO]`

5. **Design System priority**:
   - Use tokens from `design-system.json` when available
   - Use exact Figma values when no token matches
   - Never substitute based on semantic meaning

## Issue Types

| Type                  | Description              | Action             |
| --------------------- | ------------------------ | ------------------ |
| `ui_style_incomplete` | [STYLE_TODO] remains     | Style from Figma   |
| `ui_visual_todo`      | [VISUAL_TODO] remains    | Get Figma access   |
| `ui_figma_mismatch`   | Style differs from Figma | Review discrepancy |
| `ui_logic_issue`      | Logic change needed      | Report, don't fix  |

<!-- GENERATED FROM CONTRACT — do not edit this block manually.
     Source of truth: .apeekkit/contracts/phase-contracts.yaml → PHASE_IMPLEMENT_UI.
     Regenerate via: bash .apeekkit/scripts/bash/generate-spec-stubs.sh
     Manual edits inside this block will be overwritten. -->

## Phase Contract (PHASE_IMPLEMENT_UI)

### Consumes

- `{FEATURE_DIR}/ui/*.md`
- `{FEATURE_DIR}/figma-extract/*.md` — **mobile-aware** — MUST read `*_mobile.md` files alongside desktop
- `{FEATURE_DIR}/figma-extract/_index.md`

### Produces

- `src/components/sections/*.tsx`

### Post-conditions (validated by bash gate)

- **`NoUnresolvedMarkers`**: src/ must not have remaining [ASSET_TODO]/[STYLE_TODO]/[DIM_TODO] markers (FIX-036: [TEXT_TODO] removed — content-team signal, legitimate as rescue for NonEmptyTextNodes)
- **`MobileContentNotJustStyling`**: if figma desktop vs mobile have different item count → component MUST have content-branch (not just className override)
- **`AssetMappingConsumed`**: ≥80% of paths from _index.md Asset Mapping are actually imported/used in src/
- **`NoInventedFallbacks`**: agents must not create fallback-visualizations (getAbbreviation, placeholder text, synthetic SVG)
- **`LineHeightExplicit`** **(warn)**: warn if h1/h2/h3 without explicit leading-* class: Tailwind default = 1.5, Figma normal ≈ 1.37 → +3px drift per text element (cumulative +9-12px per section)
- **`BodyOverflowXHidden`** **(warn)**: warn if globals.css/layout.tsx does not declare overflow-x: hidden on body/html — decorative absolute elements may cause horizontal page scroll
- **`NonEmptyTextNodes`**: h1/h2/h3 in components have non-empty textContent OR [TEXT_TODO] marker in JSX comment nearby (Pass 4 NoInventedFallbacks forbids 'Article Title', but empty string passes silently → visually invisible)
- **`SumOfFixedChildrenFitsParent`** **(warn)**: warn if abs-positioned elements with fixed widths (left-[N]+w-[W] + right-[R]+w-[V]) may collectively overlap at viewport smaller than Figma 1920. AST-lite regex heuristic — catches CTA-style collisions
- **`ContainerComponentUsed`**: ≥80% of sections wrap content in <Container> OR use max-w-[...] (do not stretch to 100% viewport)

<!-- /GENERATED FROM CONTRACT -->
