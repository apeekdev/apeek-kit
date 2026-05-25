---
description: Generate UI component specifications (ui/*.md) from spec.md + plan.md without Figma
handoffs:
  - label: Verify UI Specs
    agent: apeekkit.verify-ui
    prompt: Verify UI specifications against requirements
    send: true
---

## User Input

```text
$ARGUMENTS
```

You **MUST** consider the user input before proceeding (if not empty).

**Supported arguments:**

- `--component ComponentName` — Generate spec for a single component only
- `--overlay` — Overlay mode: merge into existing ui/\*.md (markers overwritten, non-marked additive per FR-019)

## Language

All **produced project documentation** (new files you create or updates you write into markdown docs) MUST be written in **English**.

Source operational artifacts MUST remain in English:

- Commands (`.claude/commands/**`)
- Memory (`.apeekkit/memory/**`)
- Document templates (`.apeekkit/templates/**`)

Do **NOT** translate product/service names, technology names, library/framework names, acronyms, or other proper technical terms—keep their original spelling (typically English).

## Outline

### Phase 0 — Prerequisites

1. Run `.apeekkit/scripts/bash/check-prerequisites.sh --json` from repo root and parse FEATURE_DIR. All paths must be absolute.

2. Verify required files exist:
   - `FEATURE_DIR/spec.md` — **REQUIRED** (abort if missing)
   - `FEATURE_DIR/plan.md` — **REQUIRED** (abort if missing)

3. Load context:
   - **REQUIRED**: Read `spec.md` — extract all user stories, acceptance scenarios, functional requirements, key entities
   - **REQUIRED**: Read `plan.md` — extract tech stack, component library, project structure
   - **REQUIRED if exists**: `FEATURE_DIR/figma-extract/{Section}.md` — desktop extract per section
   - **REQUIRED if exists**: `FEATURE_DIR/figma-extract/{Section}_mobile.md` — **mobile extract** (added by FIX-023). When both desktop and mobile extracts exist, ui/{Section}.md MUST contain separate `## Layout (desktop)` and `## Layout (mobile)` subsections. When desktop and mobile have different item counts (e.g., 6 categories desktop vs 4 mobile), ui/{Section}.md Text Content table MUST include per-viewport columns.
   - **IF EXISTS**: Read `data-model.md` — entities, relationships, API contracts
   - **IF EXISTS**: Read `contracts/*.md` — API specifications

   - **IF EXISTS**: Read `research.md` — design decisions, constraints

4. Extract UI stories from spec.md:
   - Scan user stories for UI indicators (canonical 13-word list from R-005): `form`, `page`, `modal`, `component`, `screen`, `UI`, `interface`, `button`, `menu`, `panel`, `sidebar`, `toolbar`, `dashboard`
   - If **no UI stories found** → abort: "No UI-related user stories found in spec.md. This feature may be backend-only."
   - Collect all UI-related acceptance scenarios

5. Read ui-index-template from `.apeekkit/templates/ui-index-template.md`

### Phase 1 — Screen Discovery + Information Architecture

1. **Identify screens** from user stories:
   - Each distinct "page", "modal", "drawer", "panel" mentioned → one screen entry
   - Assign kebab-case ID to each screen (e.g., `login-page`, `settings-modal`)
   - Determine screen type: `page` | `modal` | `drawer` | `panel`

2. **Identify components** for each screen:
   - **Organisms** (≥3 child components OR own state + API call): forms, tables, card lists, wizards
   - **Molecules** (2-3 atoms composed, no own API calls): search bar, nav item, stat card
   - **Atoms**: Only list if custom (standard shadcn atoms are assumed)
   - Use PascalCase names (e.g., `LoginForm`, `UserSettingsPage`)

3. **Build Screen Map table**:

   ```markdown
   | ID         | Screen     | Type | Components             |
   | ---------- | ---------- | ---- | ---------------------- |
   | login-page | Login Page | page | LoginForm, LoginHeader |
   ```

4. **Identify entry points**: Which screens are starting points for user flows

### Phase 2 — UX Flow Mapping

1. **Trace user journeys** from acceptance scenarios:
   - Map each "Given → When → Then" to a screen transition
   - Identify trigger actions (button clicks, form submits, navigation)
   - Note conditions (e.g., "if authenticated", "if admin")

2. **Create mermaid flow diagram**:

   ```mermaid
   graph TD
       A[login-page] -->|Successful login| B[dashboard]
       A -->|Forgot password| C[password-reset]
       B -->|Click Settings| D[settings-modal]
   ```

3. **Validate completeness**: Every screen in the Screen Map must appear in the flow diagram. Every user story must have at least one path through the diagram.

### Phase 3 — Pattern Matching

1. **Map UI patterns** to components:
   - **Form pattern**: Login, registration, settings, editing → form with validation
   - **Table/List pattern**: Data browsing, management → table with sorting/filtering/pagination
   - **Wizard pattern**: Multi-step process → stepper with back/next
   - **Dashboard pattern**: Overview/monitoring → grid of stat cards + charts
   - **Detail pattern**: Single entity view → header + sections + actions

2. **Map to shadcn/ui primitives** (from plan.md tech stack):
   - Form → `Form`, `Input`, `Label`, `Button`, `Select`, `Checkbox`
   - Table → `Table`, `ScrollArea`, `DropdownMenu`
   - Modal → `Dialog`, `AlertDialog`
   - Tabs → `Tabs`
   - Navigation → `Button` (nav items), `Tooltip`

3. **Identify shared patterns**: Components reused across multiple screens → mark as shared

### Phase 4 — Spec Generation

**4a. Generate `ui/_index.md`** (from template):

Fill in the ui-index-template with:

- **Screen Map** from Phase 1
- **UX Flow Diagram** from Phase 2
- **Responsive Strategy**: Desktop-first (standard for VTT projects)
- **Error Catalog**: Collect all error scenarios from acceptance criteria
- **Security Rules**: If auth-related stories detected (login, register, password, token, session), auto-generate:
  - `AUTH-SEC-001`: Authentication error messages MUST NOT reveal which credential is wrong
  - `AUTH-SEC-002`: MUST NOT disclose account existence
  - `AUTH-SEC-003`: Rate-limit feedback MUST NOT reveal timing differences

**4b. Generate `ui/ComponentName.md`** for each organism/molecule:

For each component, create a file following `contracts/ui-component-spec.md` format:

```markdown
# ComponentName

**Type**: organism | molecule
**Figma**: N/A

## UX Context

{Why this component exists, where it's used, user goal it serves}

## Props

| Prop | Type | Required | Default | Description |
| ---- | ---- | -------- | ------- | ----------- |

{Extract from data-model.md entities + acceptance scenarios}

## States

| State    | Description         | Markers         |
| -------- | ------------------- | --------------- |
| default  | {Normal state}      | —               |
| loading  | {Loading indicator} | —               |
| error    | {Error display}     | —               |
| empty    | {No data state}     | [UX_ASSUMPTION] |
| disabled | {Disabled state}    | [UX_ASSUMPTION] |

## Behavior

{From acceptance scenarios — interaction rules, validation logic}

- [STYLE_LATER] State transition animation
- [STYLE_LATER] Hover/focus visual effects

## Scenarios

{From acceptance scenarios — BDD format with [CLIENT]/[SERVER] prefix}

### [CLIENT] {Scenario title}

- **Given** {state}
- **When** {action}
- **Then** {outcome}

### [SERVER] {Scenario title}

- **Given** {state}
- **When** {server event}
- **Then** {outcome}

## Accessibility

| Aspect           | Requirement                                   |
| ---------------- | --------------------------------------------- |
| Keyboard         | {Tab navigation, Enter/Escape handling}       |
| Screen reader    | {aria-label, aria-live for dynamic content}   |
| Focus management | {Focus trap for modals, focus on first error} |

## Contract Table

| Action | Initiator | Endpoint | Payload | Response |
| ------ | --------- | -------- | ------- | -------- |

{From data-model.md / contracts/ — API calls this component makes}

## Dependencies

{List of child components used}

- Button (atom)
- Input (atom)
```

**Markers to use** (per FR-016):

- `[STYLE_LATER]` — Visual details deferred for Figma/designer
- `[UX_ASSUMPTION]` — Assumption without user research
- `[NEEDS_DESIGN]` — Requires designer attention
- `[SCOPE_OUT]` — Out of current scope
- `[ACCESS_CONTROL]` — Permission-gated UI element
- `[TEXT_UNVERIFIED]` — Text derived from project patterns / spec.md, not from Figma
- `[DIM_UNVERIFIED]` — Dimensions copied from analogous project component, not from Figma

**All components get `Figma: N/A`** (FR-017) — this is the no-Figma workflow.

**Text & Dimensions without Figma** (FIX-012):
Since no Figma exists, ALL text and dimensions must come from project patterns:

1. **Text**: grep existing project for analogous UI (e.g. other modals, tables, forms).
   Copy naming patterns (button labels, placeholder style, heading format).
   Derive remaining text from spec.md user stories. Mark ALL text as `[TEXT_UNVERIFIED]`.
2. **Dimensions**: grep existing project for the same component type (modal → other modals,
   sidebar → other sidebars). Copy their width/padding/gap. Mark as `[DIM_UNVERIFIED]`.
3. If no analogous component exists in project → mark as `[TEXT_TODO]` / `[DIM_TODO]`.
4. NEVER invent text or dimensions without a source. Every value needs a reference.

**Section Spacing** (required for implement to avoid generic py-20):
For each page-level component (sections, pages), emit a `## Section Spacing` block:

```markdown
## Section Spacing (from project patterns — [DIM_UNVERIFIED])

- **Padding top:** [DIM_UNVERIFIED]
- **Padding bottom:** [DIM_UNVERIFIED]
- **Padding left/right:** [DIM_UNVERIFIED]
- **Internal gap:** [DIM_UNVERIFIED]
- **Border-radius:** [DIM_UNVERIFIED]
```

Grep analogous sections in the project for actual values. If found, use them with `[DIM_UNVERIFIED]` marker.
If no analogous section → use `[DIM_TODO]`. Do NOT use generic `py-20` as default.

> **FIX-032 contract — max-width & absolute-positions preservation (MANDATORY when consuming figma-extract)**
>
> 1. **Max content width**: every `ui/<Section>.md` `## Layout (desktop)` MUST specify `**Max content width:** max-w-[1440px]` (or explicit project-specific value from Figma frame constraints). NEVER write `Container: 1920×…` — 1920px is the **design viewport**, not the rendered container. Downstream `ContainerComponentUsed` gate in PHASE_IMPLEMENT_UI enforces this.
> 2. **Absolute positions**: if `figma-extract/<Section>.md` contains a `## Positions` table (per-element `x, y, w, h` coords) or inline `(abs, left=N, top=N)` tuples, `ui/<Section>.md` MUST preserve them verbatim — either by copying the same Positions table or by listing equivalent Tailwind arbitrary classes (`absolute left-[Npx] top-[Mpx] w-[Wpx]`). NEVER collapse absolute positions into a generic `flex-wrap` / `grid` layout. Downstream `AbsolutePositionsPreserved` gate counts coord tuples — ratio below 0.6 blocks the pipeline.
> 3. **Per-element CSS modifiers preservation (FIX-036)**: if `figma-extract/<Section>.md` or `figma-extract/<Section>_mobile.md` contains PER-ELEMENT CSS modifiers that differ between siblings (e.g., card 3 has `padding-right: 80px` + `align-content: end` while cards 1-2 don't; row 2 has `gap-[41px]` while row 1 has `gap-[24px]`), `ui/<Section>.md` MUST preserve per-element distinctions — do NOT generalize. Options:
>    - Separate config fields per element: `{ id: 'razrabotka', tagsClass: 'pr-[80px] content-end' }` while other cards have no `tagsClass`
>    - Conditional className mapping in spec pseudo-code
>    - Per-element override table in ui spec
>      `AbsolutePositionsPreserved` gate catches only absolute coordinates (left/top/width coords). Per-element modifiers (padding/flex/alignment differences) — **your responsibility to transcribe into ui spec**. Implement-ui will read ONLY the ui spec, not figma-extract.

### Phase 5 — Self-check

1. **Run validation**:

   ```bash
   bash .apeekkit/scripts/bash/validate-ui-specs.sh --feature-dir "$FEATURE_DIR" 2>&1
   ```

2. **Evaluate results**:
   - Exit code 0 → all checks passed (warnings are acceptable)
   - Exit code non-0 → fix ERRORs, re-run validation, report remaining issues

3. **Report summary**:

   ```
   ✅ UI Specifications generated:
   - ui/_index.md (Screen Map: N screens, Flow: M connections)
   - ui/ComponentA.md (organism)
   - ui/ComponentB.md (molecule)

   ⚠️ Markers for future resolution:
   - K × [STYLE_LATER]
   - L × [UX_ASSUMPTION]

   📊 validate-ui-specs.sh: exit 0 (N warnings)
   ```

## Overlay Merge Rules (FR-019)

When `--overlay` is specified and ui/\*.md files already exist:

1. **Marked sections** (`[STYLE_LATER]`, `[UX_ASSUMPTION]`, `[NEEDS_DESIGN]`) → **overwritten** by new content
2. **Non-marked sections** (behavior, states, scenarios) → **additive merge** (add new items, keep existing)
3. **Metadata** (`Figma: N/A`) → preserved unless updating to Figma URL
4. **`[SCOPE_OUT]`** → preserved (never overwritten)
5. **`[ACCESS_CONTROL]`** → preserved (never overwritten)

## Critical Rules

1. Every component MUST have at least 1 scenario (per validate-ui-specs.sh)
2. Every component MUST have non-empty Props and States tables
3. Scenarios MUST use `[CLIENT]` or `[SERVER]` prefix (FR-024)
4. Contract Table MUST include Initiator column (FR-025)
5. Error Catalog entries MUST have localized messages
6. Security rules are MANDATORY for auth-related features (FR-023, R-010)
7. Do NOT create ui/\*.md for features with no UI stories

<!-- GENERATED FROM CONTRACT — do not edit this block manually.
     Source of truth: .apeekkit/contracts/phase-contracts.yaml → PHASE_UI.
     Regenerate via: bash .apeekkit/scripts/bash/generate-spec-stubs.sh
     Manual edits inside this block will be overwritten. -->

## Phase Contract (PHASE_UI)

### Consumes

- `{FEATURE_DIR}/spec.md`
- `{FEATURE_DIR}/plan.md`
- `{FEATURE_DIR}/figma-extract/*.md` — **mobile-aware** — MUST read `*_mobile.md` files alongside desktop

### Produces

- `{FEATURE_DIR}/ui/*.md` — cardinality: 1..n

### Post-conditions (validated by bash gate)

- **`UiIndexPresent`**: ui/_index.md created
- **`MobileLayoutForEveryMobileExtract`**: for each figma-extract/{X}_mobile.md — ui/{X}.md MUST have 'Layout (mobile)' section
- **`UiFilesCoverDesktopSections`**: for each figma-extract/{X}.md (not _mobile) MUST have ui/{X}.md
- **`AbsolutePositionsPreserved`**: if figma-extract/{X}.md has ≥4 absolute coordinates (abs, left=N, top=N), ui/{X}.md must preserve them

<!-- /GENERATED FROM CONTRACT -->
