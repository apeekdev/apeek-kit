---
description: Verify UI component implementation against ui/*.md specs, Figma sources, and design system
handoffs:
  - label: Fix UI issues
    agent: apeekkit.fix
    prompt: Fix all detected UI issues
    send: true
---

## User Input

```text
$ARGUMENTS
```

**Supported arguments:**

- `--component ComponentName` — Verify specific component
- `--deep` — Full visual + accessibility audit
- `--recheck V042` — Re-verify specific UI issue
- `--skip-graph` — Skip graph connectivity check

## Language

All **produced project documentation** (new files you create or updates you write into markdown docs) MUST be written in **English**.

Source operational artifacts MUST remain in English:

- Commands (`.claude/commands/**`)
- Memory (`.apeekkit/memory/**`)
- Document templates (`.apeekkit/templates/**`)

## Outline

1. **Load Prerequisites**
   Run `.apeekkit/scripts/bash/check-prerequisites.sh --json --require-tasks --include-tasks` from repo root.
   Parse FEATURE_DIR and SRC_DIR. All paths must be absolute.

2. **UI Graph Connectivity Check**
   **Skip if**: `--skip-graph` flag provided.

   Run graph-check.sh with ui-extras mode to detect UI-specific dead code:

   ```bash
   .apeekkit/scripts/bash/graph-check.sh "$FEATURE_DIR" "$SRC_DIR" --mode=ui-extras
   ```

   Parse JSON output. UI-specific check:
   - `graph_missing_trigger` — modal/popup without useState trigger (severity: **critical**)

   **Note**: Basic checks (unused_export, imported_not_used) are handled by `apeekkit.verify`.
   This command adds UI-specific modal/popup trigger verification.

   Create issues for each finding.

3. **Discover UI Components**

   **Method A (Preferred)**: Parse tasks with UI filter:

   ```bash
   .apeekkit/scripts/bash/parse-tasks.sh --feature-dir "$FEATURE_DIR" --filter "[UI]" --status completed
   ```

   For each UI task:
   1. Extract component name from task description
   2. Find corresponding `ui/{Component}.md`
   3. Resolve implementation file path via:
      a) ui/\*.md **Path** field in Props/Implementation section (preferred)
      b) `find "$SRC_DIR" -name "{Component}.tsx"`
      c) If multiple matches → ask user to clarify

   **Method B (Fallback)**: If no tasks with [UI] marker:

   ```bash
   find "$FEATURE_DIR/ui" -name "*.md" -type f 2>/dev/null
   ```

   Build list: `[(component_file, ui_spec_file), ...]`

   For each ui spec, also extract:
   - Figma references (from "Figma References" section) for visual verification

4. **Verify Each UI Component**
   For each ui/\*.md file, perform verification using checks below.

## SOT Hierarchy for UI Tasks

1. **Figma** — PRIMARY SOT for ALL VISUAL:
   - Colors, spacing, typography
   - States visual appearance (hover, focus, active, disabled)
   - Responsive layouts and breakpoints
   - Animations and transitions
   - **NO TEXT FALLBACK** — if Figma unavailable, mark `[VISUAL_TODO]`, do NOT guess

2. **ui/\*.md** — PRIMARY SOT for STRUCTURE:
   - Props interface (types, required, defaults)
   - States (triggers, logic — NOT visual details)
   - Behavior (user actions, validation, error handling)
   - Accessibility (ARIA, keyboard, focus management)

3. **spec.md** — SECONDARY SOT for:
   - Behavior not detailed in ui/\*.md
   - User Story acceptance criteria
   - Edge cases

4. **contracts/** — TERTIARY SOT for:
   - API response types that map to Props
   - Error codes for error handling

**CRITICAL**: Verify that visual implementation matches Figma sources referenced in ui/\*.md. Text descriptions describe STRUCTURE/BEHAVIOR, Figma defines VISUAL.

## UI Verification Checks

For each completed UI component task, perform these checks:

**L2 Standard (UI)**:

- [ ] Component file exists at specified path
- [ ] Component exports match ui/\*.md component name
- [ ] Props interface matches ui/\*.md Props section (types, required flags)
- [ ] All states from ui/\*.md States table are implemented

**L4 Deep (UI)**:

- [ ] All L2 checks, plus:
- [ ] Event handlers match ui/\*.md Behavior table
- [ ] Validation rules match ui/\*.md Validation Rules
- [ ] Error handling matches ui/\*.md Error Handling section
- [ ] ARIA attributes from ui/\*.md Accessibility present
- [ ] Keyboard handlers implemented per ui/\*.md
- [ ] Focus management implemented per ui/\*.md

## Visual Verification (Required for UI components)

**Pre-verification**:

- [ ] All Figma sources in ui/\*.md Figma References are accessible
- [ ] No `[MCP_UNAVAILABLE]` markers without user acknowledgment

**Visual Marker Check**:

- [ ] No `[VISUAL_TODO]` markers remain (or explicitly acknowledged)
- [ ] No `[TEXT_TODO]` markers remain (or explicitly acknowledged)
- [ ] `[TEXT_UNVERIFIED]` markers acknowledged (non-blocking — text from project patterns, not Figma)
- [ ] No `[DIM_TODO]` markers remain (or explicitly acknowledged)
- [ ] `[DIM_UNVERIFIED]` markers acknowledged (non-blocking — values from project patterns, not Figma)
- [ ] No `[FIGMA_REVIEW_NEEDED]` markers remain
- [ ] Visual Status column in States table is complete (all `✓ Verified`)

**If visual markers found**:

- Create `ui_visual_todo` issue for each unresolved `[VISUAL_TODO]` marker
- Create `ui_figma_review_needed` issue for each `[FIGMA_REVIEW_NEEDED]` marker
- Create `ui_mcp_unavailable` issue for each `[MCP_UNAVAILABLE]` marker
- Severity: `medium` (blocks production deployment)
- Status: `requires_figma_access`

**Visual Mismatch Detection**:

- If implementation has visible styles but ui/\*.md has `[VISUAL_TODO]`:
  - Warn: "Styles implemented without Figma verification"
  - Create `ui_visual_mismatch` issue
  - Severity: `high` (unverified visual code)

**Figma Layout Verification** (MANDATORY for components with Figma References):

For EVERY component that has a `## Figma References` section in ui/\*.md:

1. **Fetch fresh Figma data**:

   ```python
   design_context = mcp_figma_get_design_context(
       fileKey=figma_refs.file_key,
       nodeId=figma_refs.node_id
   )
   ```

2. **Compare LAYOUT properties** (cheap — only structural classes):
   - flex-direction: `flex-row` vs `flex-col`
   - align/justify: `items-center`, `justify-between`, etc.
   - Container: `bg-*`, `rounded-*`, `p-*` / `px-* py-*`
   - Compare code AND ui/\*.md Layout table against Figma
   - **⛔ Generic spacing detection** (route-aware):
     - `UI_WITH_FIGMA`: Get Section Spacing baseline from `figma-extract/*.md` or `ui/*.md`. If 3+ sections use IDENTICAL padding AND it differs from baseline → flag `ui_generic_spacing` (severity: `medium`)
     - `UI_NO_FIGMA`: Section Spacing values are `[DIM_UNVERIFIED]`. Only flag if implement used hardcoded values (e.g. `py-20`) instead of preserving `[SPACING_TODO]` markers. Do NOT flag identical spacing when no authoritative baseline exists
     - `BACKEND_ONLY`: Skip spacing check entirely

**Page Spacing Map Validation** (if `figma-extract/_index.md` exists):

1. Read `## Page Spacing Map` table from `_index.md`
2. Check `<main>` wrapper or per-section `mt-[X]` classes match gap values from table
3. If values differ → flag `ui_page_spacing_mismatch` (severity: `medium`)

**Asset Mapping Validation** (if `figma-extract/_index.md` exists):

1. Read `## Asset Mapping` table from `_index.md`
2. For each asset, verify file exists at declared path: `test -f "{path}"`
3. If file missing → flag `ui_asset_missing` (severity: `high`)
4. Check component code references the correct path from mapping (not an invented path)
5. **SVG format check**: For assets with `Format=SVG`, verify component uses `<img>` not `<Image>`. If `<Image>` used for SVG → flag `ui_svg_next_image` (severity: `high`) — SVGs with CSS variables fail in next/image optimizer

**Absolute Positioning + Z-Order Check** (if `ui/*.md` contains `### Absolute Elements` table):

1. For each element in the table, grep component source for the exact class string
2. If class string NOT found verbatim in source → flag `ui_absolute_position_approximated` (severity: `high`)
   - Example: spec says `left-[1139px]` but code has `left-0` → FAIL
3. Minor deviations (±2px rounding) are acceptable
4. **Z-Order check**: Verify DOM order of absolute elements matches Z-Order column.
   If element with Z-Order=1 (behind) renders AFTER element with Z-Order=4 (front) → flag `ui_z_order_wrong` (severity: `high`)
   - Alternatively check for explicit `z-[N]` classes matching Z-Order values

**Raw JSX Anti-Fabrication Check** (if `figma-extract/{Section}.raw.txt` exists):

1. For each section with a `.raw.txt` file:
   - Read `figma-extract/{Section}.md` (parsed extract)
   - Read `figma-extract/{Section}.raw.txt` (raw MCP response)
   - For each visual element in extract (CSS classes with bg-_, border-_, shadow-\*, rounded-full > 30px):
     - Grep for same class pattern in raw.txt
     - If element in extract but NOT in raw → flag `ui_fabrication_detected` (severity: `critical`)
   - For elements in raw but visually hidden (positioned behind opaque sibling with higher z-index):
     - If extract marks `[HIDDEN_IN_FIGMA]` → OK
     - If extract does NOT mark hidden → flag `ui_hidden_element_exposed` (severity: `medium`)

**Dropped Absolute Elements Check** (if `### Absolute Elements` table in extract):

1. For each element with `status: dropped_from_jsx`:
   - Check if implementation includes it (using metadata coords as `absolute left-[X] top-[Y]`)
   - If missing from implementation → flag `ui_absolute_element_dropped` (severity: `medium`)
   - These are elements Figma MCP non-deterministically omits from get_design_context JSX

2. **If layout mismatch found**:
   ```typescript
   {
     type: "ui_layout_mismatch",
     severity: "critical",
     description: "Layout direction/container differs from Figma",
     fix_context: {
       figma_value: "flex-col items-center",
       code_value: "flex items-center gap-8",
       ui_spec_value: "flex-row",
       root_cause: "ui/*.md spec has wrong layout",
       suggested_fix: "Fix ui/*.md Layout table, then update component"
     }
   }
   ```

**Figma Text Content Verification** (MANDATORY for components with Figma References — FIX-012):

For EVERY component that has a `## Figma References` section in ui/\*.md:

1. **Fetch fresh screenshot**: `mcp__figma__get_screenshot(fileKey, nodeId)`
2. **Extract visible text** from screenshot: page titles, labels, buttons, placeholders, empty states, tabs, column headers
3. **Compare against hardcoded strings in component code**:
   - Grep for hardcoded strings in the component's .tsx file
   - Compare each string against Figma screenshot text
4. **If text mismatch found** (e.g., code says "Development (IPR)" but Figma says "Development"):
   ```typescript
   {
     type: "ui_text_mismatch",
     severity: "high",
     description: "UI text differs from Figma design",
     fix_context: {
       figma_text: "Development",
       code_text: "Development (IPR)",
       element: "pageTitle",
       suggested_fix: "Replace code string with Figma text verbatim"
     }
   }
   ```
5. **Common mismatch patterns** (from FIX-012 analysis):
   - Invented suffixes/clarifications added to page titles
   - Placeholders shortened or paraphrased
   - Labels "improved" for UX (e.g., "Mentor Name" instead of Figma's "Employee Name")
   - Singular/plural mismatches in step names
   - Wrong icons (semantic choice vs Figma visual)
   - Data binding mismatches (column header says "Manager" but code binds `mentor` instead of `manager`)

**Figma Drift Detection** (optional — for non-layout visual details):

If code and ui/\*.md match but colors/spacing/typography look wrong,
fetch fresh Figma data and compare visual details. Create `ui_figma_drift` issue.

**Skeleton vs Component Conflict Resolution**:

If Skeleton layout differs from Component layout:

- Do NOT assume Component is correct
- Fetch Figma `get_design_context` for the component
- Compare BOTH Skeleton and Component against Figma
- The one matching Figma is correct; create issue for the other

## Negative Specs Verification

**CRITICAL**: Check that elements listed in **Negative Specs** section of ui/\*.md are NOT present in implementation.

**Detection**:

1. Read `## Negative Specs` section from ui/\*.md
2. Parse table: each row with `❌ NO` status is a forbidden element
3. Search implementation file for forbidden elements

**Verification Checklist**:

- [ ] Parse Negative Specs table from ui/\*.md
- [ ] For each forbidden element, check implementation file
- [ ] Icons listed as "NO" → no icon imports/usage for that component
- [ ] Descriptions listed as "NO" → no description text/props
- [ ] Background elements listed as "NO" → no corresponding div/styles

**Element Detection Patterns**:

| Forbidden Element  | Detection Pattern                                          |
| ------------------ | ---------------------------------------------------------- |
| Menu icons         | `<*Icon`, `import.*Icon`, `icon=`, `leftIcon`, `rightIcon` |
| Descriptions       | `description`, `subtitle`, `helperText`, `<p>` inside item |
| Background squares | `bg-*` on icon wrapper, `rounded-*` wrapper around icon    |

**Issue Creation Example**:

```typescript
{
  id: "V050",
  task_id: "T094",
  file: "/frontend/src/components/AddContentPopup.tsx",
  verification_level: "L2",
  confidence: 95,
  confidence_required: 80,
  severity: "medium",
  type: "ui_negative_spec_violation",
  description: "Component has icons but Negative Specs forbids: 'Menu icons: ❌ NO'",
  source_of_truth: {
    type: "ui_spec",
    reference: "ui/AddContentPopup.md §Negative Specs",
    content: "| Menu icons | ❌ NO | Node ABC123 has no icon children |",
    confidence: 100
  },
  fix_context: {
    can_fix_automatically: true,
    suggested_approach: "Remove icon imports and usage from menu items",
    affected_files: ["AddContentPopup.tsx"],
    requires_spec_update: false
  },
  status: "detected"
}
```

## Design System Manifest Verification

**Check if `design-system.json` exists** in project root:

**If `design-system.json` exists** → use it for token mapping (original behavior below).

**If `design-system.json` ABSENT** → **fallback auto-discovery** (FIX-024):

1. Read `tailwind.config.{js,ts,cjs}` → extract `fontFamily`, `colors`
2. Read `globals.css` / `global.css` → extract CSS variables (`--font-family`, `--font-size-*`, color vars)
3. Scan implementation files for:
   - **`font-['...']` hardcoded font families** → check if font is already in tailwind `fontFamily.sans` CSS variable chain. If yes → `ds_token_violation` (font should be inherited, not hardcoded)
   - **Raw hex colors** (`text-[#...]`, `bg-[#...]`, `border-[#...]`) → check if value matches a semantic color from tailwind config or CSS variable. If yes → `ds_token_violation`
   - **Arbitrary font sizes** (`text-[Npx]`) → check if value matches standard tailwind size class (`text-xs`=12px, `text-sm`=14px, `text-base`=16px, `text-lg`=18px, `text-xl`=20px). If yes → `ds_token_violation`
4. Flag violations as `ds_token_violation` (MEDIUM severity)

This fallback MUST run even without `design-system.json` — it catches the most common DS violations using the project's existing config.

**If `design-system.json` exists** (original behavior):

1. **Token Usage Check**:
   - Search for hardcoded hex colors: `bg-[#`, `text-[#`, `border-[#`
   - For each found, check if hex exists in `design-system.json → tokens`
   - If token exists but hardcoded used → create `ds_token_violation` issue

2. **Component Import Check**:
   - For each component in `design-system.json → components`
   - Check if used in implementation
   - Verify import source matches `design-system.json → components → [name] → import`
   - Wrong import source → create `ds_import_violation` issue

**DS Issue Types**:

| Type                  | Description                          | Example                                                                                                                    |
| --------------------- | ------------------------------------ | -------------------------------------------------------------------------------------------------------------------------- |
| `ds_token_violation`  | Hardcoded value instead of DS token  | `font-['Onest']` when font inherited from body, `bg-[#155DFC]` instead of `bg-primary`, `text-[14px]` instead of `text-sm` |
| `ds_import_violation` | Wrong import source for DS component | Import Button from local instead of @lib/ui                                                                                |
| `ds_font_hardcode`    | Explicit font-family when inherited  | `font-['Onest']` when `--font-family` includes Onest                                                                       |

## Design System & Spec Compliance Checks

Verify UI compliance using `design-system.json` and `spec.md` NFR (NOT constitution):

1. **Design System** (from `design-system.json`):
   - Check component uses DS components (not custom atoms)
   - Check imports reference DS library
   - Token usage (covered by DS Manifest Verification above)

2. **Accessibility Level** (from `spec.md` Non-Functional Requirements):
   - L4 verify all required ARIA attributes
   - Check color contrast (if design tokens available)

3. **Forbidden Patterns** (from `plan.md` Architectural Decisions):
   - Check component doesn't use forbidden UI patterns
   - Create `ui_constraint_violation` issue if found

## UI Issue Types

| Type                         | Description                         | Example                                    |
| ---------------------------- | ----------------------------------- | ------------------------------------------ |
| `ui_props_mismatch`          | Props interface doesn't match spec  | Missing required prop `onSubmit`           |
| `ui_state_missing`           | State from spec not implemented     | Missing 'loading' state                    |
| `ui_behavior_missing`        | Event handler not implemented       | No `onCancel` handler                      |
| `ui_validation_missing`      | Validation rule not implemented     | Email validation missing                   |
| `ui_a11y_missing`            | Accessibility feature missing       | No `aria-invalid` on error                 |
| `ui_keyboard_missing`        | Keyboard handler missing            | Escape key doesn't close                   |
| `ui_focus_missing`           | Focus management issue              | No auto-focus on mount                     |
| `ui_constitution_violation`  | Violates project UI principles      | Uses modal for form (forbidden by plan.md) |
| `ui_visual_todo`             | Unresolved [VISUAL_TODO] marker     | Component has 3 [VISUAL_TODO] markers      |
| `ui_text_todo`               | Unresolved [TEXT_TODO] marker       | Text not extracted from Figma              |
| `ui_text_unverified`         | [TEXT_UNVERIFIED] from project/spec | Text present but not Figma-confirmed       |
| `ui_dim_todo`                | Unresolved [DIM_TODO] marker        | Dimensions not from get_design_context     |
| `ui_dim_unverified`          | [DIM_UNVERIFIED] from project grep  | Values present but not Figma-confirmed     |
| `ui_figma_review_needed`     | Requires manual Figma review        | MCP returned low quality data              |
| `ui_mcp_unavailable`         | Figma MCP unavailable               | Component built from context only          |
| `ui_visual_mismatch`         | Visual doesn't match Figma          | Button color differs from Figma            |
| `ui_figma_drift`             | Figma design changed after styling  | Re-run implement-ui for new styles         |
| `ui_negative_spec_violation` | Element from Negative Specs added   | Icon added but listed in Negative Specs    |

## UI Issue Schema Example

```typescript
{
  id: "V042",
  task_id: "T094",
  file: "/frontend/src/components/LoginForm.tsx",
  verification_level: "L4",
  confidence: 92,
  confidence_required: 95,
  severity: "high",
  type: "ui_state_missing",
  description: "Missing 'error' state implementation",
  source_of_truth: {
    type: "ui_spec",
    reference: "ui/LoginForm.md §States",
    content: "| Error | spec.md | API error | Show error message |",
    confidence: 95
  },
  fix_context: {
    can_fix_automatically: true,
    suggested_approach: "Add error state handling with setFormState('error')",
    affected_files: ["LoginForm.tsx", "LoginForm.test.tsx"],
    requires_spec_update: false
  },
  status: "detected",
  uncertainty: {
    flags: [],
    confidence_reason: "Clear UI spec requirement, code missing state"
  }
}
```

## Graph Issue Types (UI-specific)

| Type                    | Description                       | Action                      |
| ----------------------- | --------------------------------- | --------------------------- |
| `graph_missing_trigger` | Modal/Popup without state trigger | Add useState for open/close |

**Note**: `graph_unused_export` and `graph_imported_not_used` are checked by `apeekkit.verify` (universal).
| `graph_missing_trigger` | Modal/Popup without state trigger | Add useState for open/close |

## Output Report

Generate UI verification section:

```markdown
## UI Component Verification

| Component | Props | States | Visual | Negative | DS  | Status   |
| --------- | ----- | ------ | ------ | -------- | --- | -------- |
| LoginForm | ✅    | ⚠️     | ✅     | ✅       | ✅  | 1 issue  |
| AddPopup  | ✅    | ✅     | 🔲     | ❌       | ✅  | 2 issues |

### UI Issues

| ID   | Component | Type                       | Description           |
| ---- | --------- | -------------------------- | --------------------- |
| V042 | LoginForm | ui_state_missing           | Missing 'error' state |
| V050 | AddPopup  | ui_negative_spec_violation | Has icons in menu     |
```

## Critical Rules

1. **Stateless**: No MCP Memory state management — verify handles caching
2. **SOT Priority**: ui/\*.md > spec.md > contracts for UI checks
3. **Figma First**: Visual details from Figma only, not text descriptions
4. **Negative Specs**: Missing forbidden elements = high confidence pass
