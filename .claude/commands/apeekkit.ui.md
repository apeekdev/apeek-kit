---
description: Generate UI component specifications from spec.md, plan.md, and optional Figma URL
handoffs:
  - label: Validate UI Specs
    agent: bash
    prompt: .apeekkit/scripts/bash/validate-ui-specs.sh --ui-dir "$FEATURE_DIR/ui" --strict
  - label: Generate Tasks
    agent: apeekkit.tasks
    prompt: Generate tasks including UI component tasks
    send: true
---

## User Input

```text
$ARGUMENTS
```

You **MUST** consider the user input before proceeding (if not empty).

**Supported arguments:**

### Figma URLs with Context (Multi-line format)

```text
/apeekkit.ui
https://figma.com/file/ABC123 — full registration form
https://figma.com/file/DEF456?node-id=100-200 — admin variant
https://figma.com/file/GHI789 — error states and loading
```

Each line: `URL — description` where:

- `URL` — Figma file or frame URL (may include `?node-id=`)
- `—` — Em dash separator (or `: ` also accepted)
- `description` — Context explaining what this frame represents

**Context quality tips** (the better context, the better result):

- Reference User Stories: `US2: admin form`
- Reference States: `State:Loading — skeleton and spinner`
- Reference conditions: `role=admin — additional fields`

### Extended Format (Optional, Recommended)

For best results, provide structured expert description:

```text
/apeekkit.ui
https://figma.com/file/ABC123 — US1: login form
  fields: email (required), password (required), remember_me (checkbox)
  buttons: Submit (primary), "Forgot password?" (link)
  state: default
  tokens: --spacing-md, --color-primary

https://figma.com/file/DEF456?node-id=100-200 — US1: login form (errors)
  state: error
  errors: inline under each field
  visual: red borders, error icon
```

Extended format fields:

- `fields:` — form fields with types/requirements
- `buttons:` — buttons with variants (primary, secondary, link)
- `state:` — which state this frame represents (default, loading, error, etc.)
- `errors:` — error display strategy
- `tokens:` — design tokens if known
- `visual:` — key visual notes

**Note**: Extended format is optional. Simple `URL — description` works, but extended gives better results when Figma MCP is unavailable.

### Flags

- `--skip-clarify` — Skip UI clarification questions phase
- `--simple-only` — Generate only simple (atom) component specs
- `--force` — Regenerate existing ui/\*.md files

## Language

All **produced project documentation** (new files you create or updates you write into markdown docs) MUST be written in **English**.

Source operational artifacts MUST remain in English:

- Commands (`.claude/commands/**`)
- Memory (`.apeekkit/memory/**`)
- Document templates (`.apeekkit/templates/**`)

Write all output documents in English.

Target specs MUST remain in English:

- Constitution (`.apeekkit/memory/constitution.md`)
- Output specs (`specs/**`)

Do **NOT** translate product/service names, technology names, library/framework names, acronyms, or other proper technical terms—keep their original spelling (typically English).

## Outline

### Phase 0: Prerequisites & Design System Check

1. **Load prerequisites**:
   Run `.apeekkit/scripts/bash/check-prerequisites.sh --json --require-plan` from repo root.
   Parse FEATURE_DIR and AVAILABLE_DOCS. All paths must be absolute.

2. **Validate required artifacts exist**:
   - **REQUIRED**: spec.md (for User Stories, Acceptance Scenarios)
   - **REQUIRED**: plan.md (for tech stack, project structure)
   - **OPTIONAL**: data-model.md (for entity types → Props)
   - **OPTIONAL**: contracts/ (for API response types)

   If spec.md or plan.md missing → ERROR: "Run /apeekkit.specify and /apeekkit.plan first"

3. **Load UI context from plan.md and spec.md**:
   Extract UI-relevant data from existing artifacts (NOT from constitution):

   ```
   ui_context = {
       "tech_stack": plan.md → Technical Context → frontend framework,
       "mobile_first": plan.md → Technical Context → responsive strategy,
       "accessibility": spec.md → Non-Functional Requirements → WCAG level,
       "forbidden_patterns": plan.md → Architectural Decisions → UI constraints
   }
   ```

   > **Note**: Constitution (`.apeekkit/memory/constitution.md`) defines project principles.
   > Concrete UI config (tokens, components, breakpoints) comes from `design-system.json` and `plan.md`.

4. **Check for Design System manifest** (if exists):
   Read `design-system.json` from project root.

   If found, extract:

   ```
   design_system_manifest = {
       "library": ds["name"],           // e.g., "@your-org/ui"
       "tokens": ds["tokens"],          // hex → token name mapping
       "components": ds["components"],  // DS component list
       "fallback": ds["fallback"],      // shadcn-pattern fallback components
       "rules": ds["rules"]             // text rules for LLM
   }
   ```

   **For each UI element in spec** (3-level lookup):

   **Level 1 — DS component exists**: If component name matches `ds.components[name]`:
   - Mark as "Uses: @library/Component"
   - Do NOT create full spec (only override spec if needed)

   **Level 2 — Fallback available**: If component's **base UI primitive** matches a key in `ds.fallback.available_components`:

   Base primitive extraction — check the component name AND its classified type:

   ```
   # Name-based: strip feature prefix, check suffix/contains
   "EmployeesTable"    → base primitive "Table"     (suffix match)
   "SectionTabs"       → base primitive "Tabs"      (suffix match)
   "RoleSelect"        → base primitive "Select"    (suffix match)
   "ConfirmDialog"     → base primitive "Dialog"    (suffix match)
   "UserAvatar"        → base primitive "Avatar"    (suffix match)

   # Type-based: use classified Component Type from step 6
   Component Type "List" + Figma shows table layout → "Table"
   Component Type "Atom" + keyword "select"         → "Select"
   Component Type "Atom" + keyword "badge"          → "Badge"
   Component Type "Modal" + keyword "dialog"        → "Dialog"
   ```

   If a fallback match is found:
   - Mark as "Fallback: shadcn-pattern → @library/[Primitive]"
   - The **primitive** (Table, Tabs, Select) goes into DS library as a reusable component
   - The **feature wrapper** (EmployeesTable) gets a full ui/\*.md spec that imports the DS primitive
   - Add prerequisite task: "Add [Primitive] to @library using shadcn pattern"
   - If `install` field present → include install command in task

   **Level 3 — Truly custom**: Component not found in either:
   - Generate full ui/\*.md spec as usual
   - Component goes into feature code

   Use token classes (bg-primary) instead of hex values (bg-[#155DFC])

### Phase 0.5: Parse Figma Sources

**Skip if**: No Figma URLs in input AND no Figma URLs in spec.md

#### Pre-extracted Figma Data Override (`--from-extract`)

**Check FIRST, before any URL parsing or MCP calls:**

If `$ARGUMENTS` contains `--from-extract`:

1. Resolve `FEATURE_DIR` from orchestrator context or `$ARGUMENTS`
2. Check `{FEATURE_DIR}/figma-extract/_index.md` exists
3. If exists:
   - Read `_index.md` → parse Sections table → list of `(section_name, status, file_path)`
   - For each section with `status: success` or `status: partial`:
     - Read `figma-extract/{section_name}.md`
     - Parse extract data into `figma_context_map` (keyed by section_name)
   - Set `figma_source_mode = "extract"`
   - Log: `"Using pre-extracted Figma data ({N} sections from figma-extract/)"`
   - **Skip all URL parsing, MCP calls in Phase 0.5** — proceed directly to Phase 1
   - In Phase 2: `fetch_figma_with_fallback()` is replaced by extract lookup (see Phase 2 override below)
4. If `_index.md` missing despite `--from-extract`:
   - Log WARNING: `"--from-extract specified but figma-extract/_index.md not found — falling back to legacy MCP"`
   - Remove `--from-extract` flag, continue with normal Phase 0.5

**Section → Component mapping** (used in Phase 2 when `figma_source_mode = "extract"`):

```python
def map_component_to_extract(component_name, figma_extracts):
    """Map a component discovered in Phase 1 to its figma-extract section.

    Strategy (ordered by priority):
    1. Exact name match: component "HeroSection" → extract "Hero"
    2. Prefix match: component "ForWhomCards" → extract "ForWhom"
    3. Content match: component props overlap with extract Text Content
    4. No match → fallback to legacy MCP for this component only
    """
    name_lower = component_name.lower()
    for section_name, extract_data in figma_extracts.items():
        section_lower = section_name.lower()
        # Exact or prefix match
        if section_lower in name_lower or name_lower.startswith(section_lower):
            return extract_data
    # Content-based fallback would go here
    return None  # No match → legacy MCP fallback for this component
```

If `--overlay` is also present: it controls whether existing `ui/*.md` files are preserved (non-marked sections kept). `--from-extract` controls where Figma data comes from. They are **orthogonal** — both may be active simultaneously.

---

**Figma URL resolution** (ordered — ONLY when `figma_source_mode ≠ "extract"`):

1. Use URLs from `$ARGUMENTS` (direct user input or orchestrator-forwarded)
2. **Fallback**: If `$ARGUMENTS` is empty or contains no Figma URLs, scan `spec.md` for Figma URLs:
   `regex: https://figma\.com/(design|file|board|make)/[^\s)]+`
   Use all found URLs with context `— extracted from spec.md`
3. If no URLs found anywhere → skip Phase 0.5 entirely (proceed as no-Figma)

**CONTEXT-FIRST PRINCIPLE**:

```python
# Source of Truth Priority:
# 1. Expert description (STRUCTURE + BEHAVIOR) — always available
# 2. spec.md (ACCEPTANCE CRITERIA) — always available
# 3. Figma MCP (VISUAL DETAILS + TEXT CONTENT) — may be unavailable or low quality

source_priority = {
    "structure": "expert_description",  # fields, buttons, states
    "behavior": "spec.md",              # acceptance criteria, validation
    "visual": "figma",                  # ALL visual details — NO TEXT FALLBACK
    "text_content": "figma",            # ALL UI text: headings, labels, button text,
                                        # placeholders, empty states, tab names, tooltips.
                                        # NEVER invent or "improve" — copy VERBATIM from Figma.
                                        # If Figma unavailable — mark as [TEXT_TODO], do NOT guess.
    "dimensions": "figma_design_context" # ALL sizes, gaps, paddings, widths, heights, border-radius.
                                         # MUST come from get_design_context JSX classNames — NEVER
                                         # from screenshots. Screenshots cannot give exact pixel values.
                                         # If get_design_context unavailable — mark as [DIM_TODO].
}

# MCP Tool Priority:
# 1. get_design_context — PRIMARY. Returns JSX with exact classNames (gap, padding, width, height,
#    border, bg, font-size). Use for ALL dimension/layout/spacing values.
# 2. get_screenshot — SECONDARY. Use ONLY for: text content extraction, visual cross-check,
#    icon identification. NEVER use screenshots to estimate pixel values.
# 3. Project pattern grep — FALLBACK (when Figma unavailable). Find the same UI pattern
#    in existing project code (e.g. grep for other modals, tables, sidebars) and copy their
#    dimensions. Mark as [DIM_UNVERIFIED] — works but not confirmed against Figma.
#
# WRONG: look at screenshot, guess "padding looks like ~24px" → use p-[24px]
# RIGHT: get_design_context returns `px-[32px]` → use px-[32px]
# FALLBACK: no Figma → grep project for similar modal → copy its max-w/padding → [DIM_UNVERIFIED]
```

1. **Parse multi-line Figma input** (supports extended format):

   **URL parsing helpers for Official Figma MCP:**

   ```python
   import re

   def extract_file_key(url: str) -> str:
       """Extract fileKey from Figma URL.
       URL formats:
       - https://figma.com/design/:fileKey/:fileName
       - https://figma.com/file/:fileKey/:fileName
       - https://figma.com/design/:fileKey/branch/:branchKey/:fileName (use branchKey)
       """
       # Check for branch URL first
       branch_match = re.search(r'figma\.com/design/([^/]+)/branch/([^/]+)', url)
       if branch_match:
           return branch_match.group(2)  # Return branchKey

       # Standard URL
       match = re.search(r'figma\.com/(?:design|file)/([^/]+)', url)
       return match.group(1) if match else None

   def extract_node_id(url: str) -> str | None:
       """Extract nodeId from Figma URL.
       Returns format "123:456" for Official Figma MCP.
       URL contains: ?node-id=123-456 or ?node-id=123:456
       """
       match = re.search(r'node-id=([0-9]+[-:][0-9]+)', url)
       if match:
           # Normalize to colon format: "123-456" → "123:456"
           return match.group(1).replace('-', ':')
       return None
   ```

   **Parse input:**

   ```python
   figma_sources = []
   current_source = None

   for line in arguments.split('\n'):
       line_stripped = line.strip()
       if not line_stripped or line_stripped.startswith('--'):
           continue

       # Check if this is a URL line or an extended property line
       if 'figma.com' in line_stripped:
           # Save previous source
           if current_source:
               figma_sources.append(current_source)

           # Parse "URL — description"
           if ' — ' in line_stripped:
               url, description = line_stripped.split(' — ', 1)
           elif ': ' in line_stripped and 'figma.com' in line_stripped.split(': ')[0]:
               url, description = line_stripped.split(': ', 1)
           else:
               url, description = line_stripped, None

           current_source = {
               "url": url.strip(),
               "description": description.strip() if description else None,
               "file_key": extract_file_key(url),
               "node_id": extract_node_id(url),  # Returns "123:456" format
               "extended": {}  # Extended format properties
           }

       elif current_source and line.startswith('  '):
           # Extended format: indented properties
           # e.g., "  fields: email, password"
           prop_line = line_stripped
           if ':' in prop_line:
               key, value = prop_line.split(':', 1)
               current_source['extended'][key.strip()] = value.strip()

   # Don't forget last source
   if current_source:
       figma_sources.append(current_source)
   ```

2. **Enrich context from spec.md**:

   For each Figma source with description, find related spec.md elements:

   ```python
   for source in figma_sources:
       desc = source['description']
       if not desc:
           continue

       source['spec_refs'] = {
           # Match "US1", "US2" etc in description
           "user_stories": find_user_story_refs(desc, spec_md),

           # Match "State:XXX" pattern
           "states": find_state_refs(desc),

           # Match role/condition patterns
           "conditions": find_condition_refs(desc)  # "role=admin", "isLoading"
       }
   ```

3. **Build source context map**:

   Create mapping for use during component generation:

   ```python
   figma_context_map = {
       source['file_key']: {
           "url": source['url'],
           "node_id": source['node_id'],
           "description": source['description'],
           "user_stories": source.get('spec_refs', {}).get('user_stories', []),
           "states": source.get('spec_refs', {}).get('states', []),
           "conditions": source.get('spec_refs', {}).get('conditions', [])
       }
       for source in figma_sources
   }
   ```

4. **Output parsed sources for confirmation**:
   ```
   ┌─────────────────────────────────────────────────────────────────┐
   │  Figma Sources                                                   │
   ├─────────────────────────────────────────────────────────────────┤
   │  # │ File Key  │ Node    │ Description            │ Spec Refs  │
   │  1 │ ABC123    │ -       │ full registration form  │ US1        │
   │  2 │ DEF456    │ 100-200 │ admin variant           │ US2, admin │
   │  3 │ GHI789    │ -       │ error states            │ State:Error│
   └─────────────────────────────────────────────────────────────────┘
   ```

### Phase 1: Component Discovery

**CRITICAL: Extraction Mode (NOT Interpretation)**

When analyzing Figma via MCP:

1. **Extract ONLY what exists in Figma**
   - Count actual children in Figma node
   - If no icon child → component has NO icon
   - If no description text → component has NO description

2. **Use EXACT colors from Figma**
   - Do NOT apply semantic substitution
   - `bg-[#155dfc]` from Figma for "Delete" button → use `bg-[#155dfc]`, NOT `variant="destructive"`
   - Let design-system.json token mapping handle conversion to token classes

3. **Zero additions policy**
   - If element NOT in Figma → NOT in spec
   - No "improvements" or "UX best practices" additions
   - When in doubt, leave it out

4. **Allowed interpretation (exceptions)**
   - Hover/focus/active states → deduce from DS patterns
   - Responsive breakpoints → follow plan.md / design-system.json rules
   - Accessibility (aria-\*) → add always (WCAG 2.1 AA)
   - Keyboard navigation → add from DS component behavior

**Principle**: Strict extraction for VISUAL APPEARANCE, interpretation allowed for BEHAVIOR.

5. **Read spec.md** User Stories and Acceptance Scenarios

6. **Extract UI keywords** and classify component type:

   | Keyword Pattern                    | Component Type | Template |
   | ---------------------------------- | -------------- | -------- |
   | "page", "screen", "view"           | Page           | Full     |
   | "form", "input form", "data entry" | Form           | Full     |
   | "modal", "dialog", "popup"         | Modal          | Full     |
   | "card", "tile", "item"             | Card           | Full     |
   | "list", "table", "grid"            | List           | Full     |
   | "nav", "menu", "sidebar"           | Navigation     | Full     |
   | "button", "icon", "badge"          | Atom           | Simple   |
   | "input", "select", "checkbox"      | Atom           | Simple   |

7. **Check existing components**:
   - Scan project for existing components (path from plan.md, e.g., `frontend/src/components/`)
   - Create exclusion list of design system atoms
   - Check if ui/\*.md already exist (skip unless --force)

8. **Output component list for confirmation**:

   ```
   ┌─────────────────────────────────────────────────────────────────────────────────┐
   │  Detected UI Components                                                         │
   ├─────────────────────────────────────────────────────────────────────────────────┤
   │  # │ Component       │ Type │ Base Primitive │ User Story │ Action              │
   │  1 │ LoginForm       │ Form │ -              │ US1        │ Create spec         │
   │  2 │ EmployeesTable  │ List │ Table          │ US2        │ Fallback → DS Table │
   │  3 │ RoleSelect      │ Atom │ Select         │ US2        │ Fallback → DS Select│
   │  4 │ Button          │ Atom │ Button         │ -          │ Skip (DS exists)    │
   │  5 │ ProfilePage     │ Page │ -              │ US3        │ Create spec         │
   └─────────────────────────────────────────────────────────────────────────────────┘

   Legend:
   - "Skip (DS exists)": Already in @library — no spec needed
   - "Fallback → DS [X]": Primitive [X] will be added to @library (shadcn pattern).
     Feature wrapper (EmployeesTable) gets full spec that imports DS [X].
   - "Create spec": Fully custom — generate full ui/*.md

   DS prerequisite tasks will be generated:
   - Add Table to @your-org/ui (no new deps)
   - Add Select to @your-org/ui (install: @radix-ui/react-select)

   Proceed? [Y/n]
   ```

### Phase 1.5: UI Clarification Questions

**Skip if**: `--skip-clarify` flag or all behaviors are clearly defined in spec.md

For components with unclear behavior, ask up to **3 targeted questions**:

```markdown
## UI Clarification Questions

Based on spec.md analysis, I have these questions:

### Q1: Form Validation Strategy [LoginForm]

How should validation errors be displayed?

- [ ] Inline under each field (recommended for forms)
- [ ] Toast notification at top
- [ ] Error summary above submit button

**Recommendation**: Inline (industry standard for forms)

### Q2: Loading State [LoginForm, UserCard]

Which loading strategy for async operations?

- [ ] Inline button loading (spinner in button)
- [ ] Full overlay with spinner
- [ ] Skeleton placeholders

**Recommendation**: Inline button loading

### Q3: Error Recovery [All components]

How should users recover from errors?

- [ ] Retry button appears
- [ ] Auto-retry with backoff
- [ ] Manual page refresh required

**Recommendation**: Retry button
```

**Rules**:

- Max 3 questions total (focus on highest-impact decisions)
- Each question has 2-4 options with recommendations
- Group similar questions across components
- If no blocking uncertainties → skip to Phase 2

**After answers**: Encode responses directly into generated ui/\*.md files.

### Phase 2: Draft Generation (Pass 1/2)

For each component (not skipped):

1. **Determine template**:
   - Load `.apeekkit/templates/ui-component-simple.md` for Atoms
   - Load `.apeekkit/templates/ui-component-full.md` for Molecules/Organisms

2. **Apply UI constraints** (from Phase 0):
   - Check component against forbidden patterns (from plan.md)
   - Apply required accessibility level (from spec.md NFR)
   - Reference design system components in Dependencies (from design-system.json)

3. **Extract from spec.md**:
   - User Story reference
   - Acceptance Scenarios → Behavior table
   - Edge Cases → Error Handling section

4. **Extract from plan.md**:
   - Tech stack → TypeScript types (React/Vue/Svelte)
   - Project structure → **Path** field (e.g., `src/components/auth/LoginForm.tsx`)
   - Use plan.md file structure to determine exact path

5. **Extract from data-model.md** (if exists):
   - Entity fields → Props interface types
   - Relationships → nested component props

6. **Extract from contracts/** (if exists):
   - API response types → Props interface
   - Error codes → Error Handling section

7. **If Figma sources provided** (from Phase 0.5):

   **Extract Mode Override** (when `figma_source_mode = "extract"`):

   When operating from pre-extracted data, skip ALL MCP calls. Instead:

   ```python
   if figma_source_mode == "extract":
       # Map this component to its extract section
       extract_data = map_component_to_extract(component_name, figma_extracts)

       if extract_data:
           # Use pre-extracted data directly
           figma_data = {
               "design_context": extract_data,  # Already parsed from figma-extract/*.md
               "variables": extract_data.get("tokens", {}),
               "source": "figma-extract"
           }
           # Proceed to layout/text/dimension extraction using extract_data tables
           # instead of parsing MCP response
           #
           # Layout table → from extract "## Flex Containers" + "## Layout"
           # Text Content → from extract "## Text Content (verbatim)"
           # Typography → from extract "## Typography"
           # Colors → from extract "## Colors"
           # Positions → from extract "## Positions"
           # DOM Tree → from extract "## DOM Tree" (structural blueprint)
           #
           # Write directly into ui/*.md Layout/Text Content tables
           # using extract data instead of MCP parsing
       else:
           # No matching extract section for this component
           # Fall back to legacy MCP for THIS COMPONENT ONLY
           log(f"No extract match for {component_name} — using legacy MCP")
           # Continue with fetch_figma_with_fallback() below
   ```

   When in extract mode and a match is found, skip to step 8 (fill template) — all Figma data is already structured. The `### Layout (from Figma)`, `### Text Content (from Figma)` tables are populated from extract tables directly.

   **⛔ Absolute-positioned elements — COPY EXACT classNames from raw JSX**:

   For decorative/absolute elements (SVG blobs, vectors, badges, floating cards):
   1. Read `figma-extract/{Section}.raw.txt` — find elements with `className="absolute ..."`
   2. Copy the FULL className string verbatim into ui spec as `### Absolute Elements (copy-paste from Figma)`:
      ```markdown
      ### Absolute Elements (copy-paste from Figma)

      | Element      | Node ID | Exact Classes (from raw JSX)                                              |
      | ------------ | ------- | ------------------------------------------------------------------------- |
      | Purple blob  | 171:787 | `absolute left-[1139px] top-[-111px] w-[530px] h-[562px] rotate-[-13deg]` |
      | Orange blob  | 171:788 | `absolute left-[858px] top-[144px] w-[473px] h-[496px]`                   |
      | Stat badge 1 | 171:792 | `absolute left-[912px] top-[115px] w-[173px] h-[73px] rounded-[14px]`     |
      ```
   3. Implement MUST copy these classes as-is. Do NOT approximate (`left-0`, `right-20`).
   4. Include **Z-Order** column — DOM order from raw JSX (1=lowest/behind, N=highest/front).
      Implement must either place elements in this exact DOM order or use explicit `z-[N]` classes.
   5. For responsive: add `max-lg:hidden` or responsive overrides AFTER the exact desktop classes.

   **Official Figma MCP with Fallback** (used when `figma_source_mode ≠ "extract"`, or for components with no extract match):

   ```python
   def fetch_figma_with_fallback(source, use_metadata_first=False):
       """Fetch Figma data with graceful fallback to expert context.

       Args:
           source: Figma source with file_key and node_id
           use_metadata_first: If True, fetch XML metadata first for large designs.
                              Use get_metadata for overview, then get_design_context
                              for specific nodes. Saves tokens on complex designs.
       """
       try:
           # For large designs: get structure overview first
           if use_metadata_first:
               metadata = mcp__figma__get_metadata(
                   fileKey=source['file_key'],
                   nodeId=source['node_id']
               )
               # Parse XML to identify key nodes, then fetch only those
               key_nodes = extract_key_nodes_from_metadata(metadata)
               # Proceed with selective fetching...

           # Use official Figma MCP get_design_context
           # Returns React-like code structure optimized for LLM interpretation
           design_context = mcp__figma__get_design_context(
               fileKey=source['file_key'],
               nodeId=source['node_id']  # format: "123:456" or "123-456"
           )

           # Optionally fetch design tokens (colors, spacing, typography)
           variable_defs = mcp__figma__get_variable_defs(
               fileKey=source['file_key'],
               nodeId=source['node_id']
           )

           figma_data = {
               "design_context": design_context,
               "variables": variable_defs
           }

           # Assess MCP response quality
           quality = assess_figma_quality(figma_data)

           if quality < 50:
               return {
                   "status": "low_quality",
                   "data": figma_data,
                   "markers": ["[FIGMA_REVIEW_NEEDED]"],
                   "fallback_to_context": True
               }

           return {"status": "ok", "data": figma_data, "markers": []}

       except Exception as e:
           # MCP unavailable or failed
           return {
               "status": "unavailable",
               "data": None,
               "markers": ["[MCP_UNAVAILABLE]"],
               "fallback_to_context": True,
               "error": str(e)
           }

   def assess_figma_quality(data):
       """Score MCP response quality (0-100)."""
       score = 0
       ctx = data.get("design_context", "")
       vars = data.get("variables", {})

       if len(ctx) > 100: score += 30           # Has substantial content
       if "className" in ctx: score += 20       # Has styling info
       if vars: score += 30                     # Has design tokens
       if "children" in ctx.lower(): score += 20  # Has component hierarchy
       return min(score, 100)
   ```

   For each Figma source in `figma_sources`:

   ```python
   for source in figma_sources:
       result = fetch_figma_with_fallback(source)
       context = figma_context_map[source['file_key']]

       if result['status'] == 'ok':
           # Use MCP data
           figma_data = result['data']
       elif result['fallback_to_context']:
           # Use expert context as primary, MCP as secondary
           figma_data = result.get('data')  # May be None or low quality
           # Mark all visual sections for review
           add_markers_to_visual_sections(result['markers'])

       # Map Figma frame to component states
       if context['states']:
           for state in context['states']:
               map_figma_to_state(figma_data, state, result['markers'])

       if context['conditions']:
           for condition in context['conditions']:
               map_figma_to_variant(figma_data, condition, result['markers'])

       if context['user_stories']:
           for us in context['user_stories']:
               associate_figma_with_story(figma_data, us)

       # If extended format provided, use it as PRIMARY for structure
       if source.get('extended'):
           extract_structure_from_extended(source['extended'])
   ```

   **Context-aware extraction**:
   - If description mentions "error" or "errors" → extract error states
   - If description mentions "loading" → extract loading states
   - If description mentions "admin" → extract as role-conditional variant
   - If description references "US1", "US2" → group with that User Story's components
   - **If extended format provided** → use fields/buttons/state directly

   **MANDATORY: Layout Extraction from `get_design_context`**:

   `get_design_context` returns React-like code with exact CSS/Tailwind classes.
   You MUST parse output code (NOT the screenshot) and extract layout properties verbatim:
   - `flex-direction`: flex-row | flex-col
   - `align-items`: items-start | items-center | items-end
   - `justify-content`: justify-start | justify-center | justify-between
   - `gap`: gap-N value
   - Container: bg, rounded, padding, shadow

   Write these into ui/\*.md under `### Layout (from Figma)` table:

   ```markdown
   ### Layout (from Figma)

   | Property  | Figma Value                            | Source             |
   | --------- | -------------------------------------- | ------------------ |
   | Direction | `flex flex-col`                        | get_design_context |
   | Alignment | `items-center`                         | get_design_context |
   | Gap       | `gap-8`                                | get_design_context |
   | Container | `bg-background rounded-2xl px-12 py-6` | get_design_context |
   ```

   > `/apeekkit.implement` MUST use these layout classes for the component container.

   **Cross-Validation**: After writing the Layout table, re-read it and compare
   against the raw `get_design_context` className output. If ANY mismatch exists
   (e.g., you wrote `flex-row` but code shows `flex-col`) — fix immediately.
   This prevents hallucinating layout from screenshots instead of reading code.

   **MANDATORY: Text Content Extraction from Figma**:

   `get_design_context` returns React-like JSX with text content inside elements.
   `get_screenshot` shows the actual rendered text visually.
   You MUST extract ALL user-visible text strings verbatim and record them in ui/\*.md:
   - Page titles / headings
   - Tab names
   - Button labels
   - Input placeholders (FULL text, never truncate)
   - Empty state messages
   - Table column headers
   - Sidebar menu items
   - Modal titles
   - Status badge labels
   - Tooltip text

   Write these into ui/\*.md under `### Text Content (from Figma)` table:

   ```markdown
   ### Text Content (from Figma)

   | Element           | Text (verbatim)                   | Source         |
   | ----------------- | --------------------------------- | -------------- |
   | Page title        | «Development»                     | get_screenshot |
   | Tab 1             | «Plan»                            | get_screenshot |
   | Empty state       | «You haven't created any IPR yet» | get_screenshot |
   | Button primary    | «Create plan»                     | get_screenshot |
   | Placeholder: name | «Enter development plan name»     | get_screenshot |
   ```

   **Rules**:
   - Copy text EXACTLY as shown in Figma — do not paraphrase, shorten, or "improve"
   - If Figma frames show different text for the same element across states/steps,
     use `get_screenshot` for EACH frame and note the difference explicitly
   - If text is unreadable from screenshot, use `get_design_context` JSX text nodes
   - If neither works, mark as `[TEXT_TODO]` — NEVER invent text
   - `/apeekkit.implement` MUST use these exact strings, not invent alternatives

   **Cross-source state building**:

   ```markdown
   ## States (built from multiple Figma sources)

   | State   | Figma Source   | Context        | Trigger         | Visual             | Visual Status |
   | ------- | -------------- | -------------- | --------------- | ------------------ | ------------- |
   | Default | ABC123         | full form      | Initial         | Standard fields    | [VISUAL_TODO] |
   | Admin   | DEF456#100-200 | admin variant  | role=admin      | Extra fields       | [VISUAL_TODO] |
   | Error   | GHI789         | error states   | Validation fail | Red borders        | [VISUAL_TODO] |
   | Loading | GHI789         | loading states | Submit          | Disabled + spinner | [VISUAL_TODO] |

   **Visual Status Legend**:

   - `[VISUAL_TODO]` — basic styles extracted, details will be refined in `/apeekkit.implement-ui`
   - `[FIGMA_REVIEW_NEEDED]` — MCP returned low-quality data, manual review required
   - `[MCP_UNAVAILABLE]` — Figma unavailable, structure only from context
   - `✓ Verified` — fully verified against Figma
   ```

8. **Fill template** with extracted data

9. **Mark uncertain sections with [TODO]**:
   - Props without clear type → `[TODO] determine type`
   - States without Figma reference → `[TODO] add Figma reference`
   - Accessibility details → `[TODO] clarify ARIA attributes`

10. **Write DRAFT** to `FEATURE_DIR/ui/ComponentName.draft.md`

### Phase 2.5: Refinement (Pass 2/2)

Self-review and improve each draft:

1. **For each drafted component**:

   a. **Self-review checklist**:
   - [ ] Props have TypeScript types defined?
   - [ ] All states from spec.md covered?
   - [ ] Behavior matches acceptance scenarios?
   - [ ] Accessibility section has role, ARIA, keyboard?
   - [ ] Dependencies section filled?
   - [ ] [TODO] count reasonable (<5)?

   b. **Attempt to fill [TODO] markers**:
   - Re-read source documents for missing information
   - If information exists → fill the [TODO]
   - If information truly missing → keep [TODO]

   c. **Improve Props types**:
   - Replace `string` with union types where appropriate
   - Add proper callback signatures `(data: T) => Promise<void>`

   d. **Add missing handlers**:
   - Keyboard handlers from accessibility requirements
   - Error recovery handlers from error handling

2. **Finalize files**:
   - Rename `ComponentName.draft.md` → `ComponentName.md`
   - Delete draft files

### Phase 3: Asset Download (if Figma sources provided)

1. **Parse asset list** from generated ui/\*.md Assets tables

2. **Create output directories**:

   ```
   FEATURE_DIR/ui/assets/
   ├── icons/
   └── images/
   ```

3. **Download assets via Official Figma MCP** (for each source):

   ```python
   for source in figma_sources:
       assets = get_assets_from_source(source)
       for asset in assets:
           # Official Figma MCP uses get_screenshot for PNG export
           # Note: SVG export not directly supported, use PNG or manual export
           screenshot = mcp__figma__get_screenshot(
               fileKey=source['file_key'],
               nodeId=asset['node_id']  # format: "123:456"
           )
           # Screenshot is returned as base64 or URL, save to assets folder
   ```

   **Note**: Official Figma MCP only supports PNG screenshots via `get_screenshot`.
   For SVG assets, either:
   - Export manually from Figma
   - Use PNG format instead
   - Request user to export SVG assets

4. **Update asset paths** in ui/\*.md files

5. **Create multi-source manifest**:
   ```json
   {
     "created_at": "ISO_DATE",
     "downloaded_at": "ISO_DATE",
     "sources": [
       {
         "file_key": "ABC123",
         "url": "https://figma.com/file/ABC123",
         "node_id": null,
         "description": "full registration form",
         "spec_refs": {
           "user_stories": ["US1"],
           "states": [],
           "conditions": []
         }
       },
       {
         "file_key": "DEF456",
         "url": "https://figma.com/file/DEF456?node-id=100-200",
         "node_id": "100-200",
         "description": "admin variant",
         "spec_refs": {
           "user_stories": ["US2"],
           "states": [],
           "conditions": ["role=admin"]
         }
       },
       {
         "file_key": "GHI789",
         "url": "https://figma.com/file/GHI789",
         "node_id": null,
         "description": "error states and loading",
         "spec_refs": {
           "user_stories": [],
           "states": ["Error", "Loading"],
           "conditions": []
         }
       }
     ],
     "assets": [
       {
         "name": "icon-close",
         "source": "ABC123",
         "node": "123:456",
         "path": "assets/icons/close.svg",
         "description": "from full registration form"
       }
     ]
   }
   ```

### Phase 4: Validation & Report

1. **Run validation**:

   ```bash
   .apeekkit/scripts/bash/validate-ui-specs.sh --ui-dir FEATURE_DIR/ui --json
   ```

2. **Create index file** `FEATURE_DIR/ui/_index.md`:

   ```markdown
   # UI Components Index

   **Feature**: [Feature Name]
   **Generated**: [DATE]
   **Total Components**: N

   ## Components

   | Component   | Type | Template | Status | [TODO] Count |
   | ----------- | ---- | -------- | ------ | ------------ |
   | LoginForm   | Form | Full     | ✓      | 2            |
   | UserCard    | Card | Full     | ✓      | 1            |
   | ProfilePage | Page | Full     | ⚠️     | 5            |

   ## Next Steps

   1. Review and fill remaining [TODO] markers
   2. Verify States against Figma designs
   3. Run `validate-ui-specs.sh --strict` before /tasks
   ```

3. **Output summary report**:

   ```
   ═══════════════════════════════════════════════════════════════
     UI Specs Generated
   ═══════════════════════════════════════════════════════════════

   Components: 3 created, 1 skipped (design system)
   [TODO] Markers: 8 total (need human review)
   Assets: 5 downloaded to ui/assets/

   ───────────────────────────────────────────────────────────────

   Required Human Review:
   - LoginForm.md: 2 [TODO] in Props Interface
   - ProfilePage.md: 5 [TODO] in Accessibility

   ───────────────────────────────────────────────────────────────

   Next Steps:
   1. Review ui/*.md files and fill [TODO] markers
   2. Run: validate-ui-specs.sh --ui-dir specs/NNN/ui --strict
   3. Then run: /apeekkit.tasks to generate implementation tasks

   💡 Visual details will be refined in `/apeekkit.implement-ui`.
      Run it with Figma access for accurate styling.

   ═══════════════════════════════════════════════════════════════
   ```

## Output Files

- `FEATURE_DIR/ui/*.md` — Component specifications
- `FEATURE_DIR/ui/_index.md` — Component index
- `FEATURE_DIR/ui/assets/` — Downloaded Figma assets (if URL provided)
- `FEATURE_DIR/ui/assets/manifest.json` — Asset manifest

> **FIX-032 contract — max-width & absolute-positions preservation (MANDATORY when consuming figma-extract)**
>
> 1. **Max content width**: every `ui/<Component>.md` `## Layout (desktop)` MUST specify `**Max content width:** max-w-[1440px]` (or explicit project-specific value from Figma frame constraints). NEVER write `Container: 1920×…` — 1920px is the **design viewport**, not the rendered container. Downstream `ContainerComponentUsed` gate (when PHASE_IMPLEMENT_UI runs) enforces this; for full pipeline the rule still applies so `apeekkit.implement` downstream can honor it.
> 2. **Absolute positions**: if `figma-extract/<Section>.md` contains a `## Positions` table (per-element `x, y, w, h` coords) or inline `(abs, left=N, top=N)` tuples, `ui/<Component>.md` MUST preserve them verbatim — either by copying the same Positions table or by listing equivalent Tailwind arbitrary classes (`absolute left-[Npx] top-[Mpx] w-[Wpx]`). NEVER collapse absolute positions into a generic `flex-wrap` / `grid` layout. Downstream `AbsolutePositionsPreserved` gate counts coord tuples — ratio below 0.6 blocks the landing pipeline; for full pipeline the rule is advisory but important to avoid layout regression.

## Critical Rules

1. **[TODO] > Guessing**: NEVER guess accessibility details, validation rules, or error messages. Mark as [TODO] instead.

2. **Design System Compliance**: If design-system.json exists, always reference DS components in Dependencies.

3. **Human Review Required**: UI specs are DRAFTS until human fills [TODO] markers.

4. **Iterative Quality**: Two passes (draft → refined) to reduce [TODO] count.

5. **Clarification First**: Ask questions BEFORE generating specs, not after.

6. **Validation Gate**: `validate-ui-specs.sh --strict` must pass before /tasks.

7. **Visual = Figma ONLY**: NEVER describe visual details from text. Mark as `[VISUAL_TODO]` instead.

8. **MCP Fallback**: If Figma MCP fails, use expert context for structure but mark `[MCP_UNAVAILABLE]` for visual sections.

## Source of Truth Separation

**CRITICAL**: Text descriptions and Figma have DIFFERENT responsibilities.

| Aspect                        | Source                 | Fallback                               | Marker if Missing |
| ----------------------------- | ---------------------- | -------------------------------------- | ----------------- |
| Structure (fields, buttons)   | Expert description     | spec.md                                | `[TODO]`          |
| Behavior (validation, errors) | spec.md                | Expert description                     | `[TODO]`          |
| **ALL VISUAL**                | **Figma**              | **NONE**                               | `[VISUAL_TODO]`   |
| **ALL UI TEXT**               | **Figma**              | Similar component in project + spec.md | `[TEXT_TODO]`     |
| **ALL DIMENSIONS**            | **get_design_context** | Similar component in project           | `[DIM_TODO]`      |

### What comes from TEXT (Expert description + spec.md)

- Component name and type
- Props interface (names, types, required)
- States (names, triggers, logic)
- Behavior (user actions, validation rules)
- Accessibility (roles, keyboard handlers)
- Error handling logic

### What comes ONLY from FIGMA

- ALL visual styling (colors, fonts, spacing)
- Component dimensions and layout
- State appearances (hover, focus, active, disabled)
- Animations and transitions
- Responsive breakpoints
- Asset references (icons, images)
- **ALL user-visible text**: page titles, tab names, button labels, placeholders, empty states, column headers, modal titles, status labels, tooltips

**⚠️ FORBIDDEN**: Guessing visual details from text.
If Figma is unavailable → `[VISUAL_TODO]`, NOT by eye.

**⚠️ FORBIDDEN**: Inventing, paraphrasing, or "improving" UI text.
Text is copied from Figma VERBATIM. If Figma is unavailable → `[TEXT_TODO]`, do NOT substitute "by meaning".

### Marker Reference

| Marker                  | Meaning                                    | When Used                        |
| ----------------------- | ------------------------------------------ | -------------------------------- |
| `[TODO]`                | Structure/behavior info missing            | No clear type, missing rule      |
| `[VISUAL_TODO]`         | Visual details need Figma verification     | All visual sections initially    |
| `[FIGMA_REVIEW_NEEDED]` | MCP returned low quality data              | Quality score < 50%              |
| `[TEXT_TODO]`           | UI text needs Figma extraction             | Text content not yet sourced     |
| `[TEXT_UNVERIFIED]`     | Text from project pattern, not Figma       | Figma unavailable, grep fallback |
| `[DIM_TODO]`            | Dimensions need get_design_context         | Sizes/gaps not yet extracted     |
| `[DIM_UNVERIFIED]`      | Dimensions from project pattern, not Figma | Figma unavailable, grep fallback |
| `[MCP_UNAVAILABLE]`     | Figma MCP failed                           | MCP error/timeout                |

## Context-to-Spec Mapping Strategy

**CRITICAL**: When processing Figma sources with context descriptions, ALWAYS cross-reference with loaded spec.md to maximize understanding.

### How Context Descriptions Help

| Description Pattern               | What LLM Should Do                                                                 |
| --------------------------------- | ---------------------------------------------------------------------------------- |
| `US1: login form`                 | Find User Story 1 in spec.md, extract acceptance criteria → map to States/Behavior |
| `State:Error — validation errors` | This frame shows Error state → extract error visuals for States table              |
| `role=admin — additional fields`  | Conditional variant → create variant state, extract additional fields              |
| `step 2 of 3`                     | Wizard step → part of multi-step flow, infer step transitions                      |
| `mobile version`                  | Responsive variant → document in Responsive section                                |

### Cross-Reference Process

```python
def enrich_figma_context(source, spec_md, plan_md):
    """For each Figma source, find related spec elements."""

    desc = source['description']
    enriched = {}

    # 1. Find User Story references
    us_matches = re.findall(r'US\d+|User Story \d+', desc, re.I)
    if us_matches:
        enriched['user_stories'] = []
        for us_ref in us_matches:
            story = find_story_in_spec(us_ref, spec_md)
            if story:
                enriched['user_stories'].append({
                    'ref': us_ref,
                    'title': story['title'],
                    'acceptance_criteria': story['acceptance_criteria']
                })

    # 2. Find State references
    state_matches = re.findall(r'State:(\w+)', desc, re.I)
    if state_matches:
        enriched['states'] = [s for s in state_matches]

    # 3. Find condition patterns
    cond_matches = re.findall(r'(\w+)=(\w+)', desc, re.I)
    if cond_matches:
        enriched['conditions'] = [
            f"{m[0]}={m[1]}" if m[0] else m[2]
            for m in cond_matches
        ]

    # 4. Infer from keywords
    if any(kw in desc.lower() for kw in ['error', 'fail']):
        enriched.setdefault('states', []).append('Error')

    if any(kw in desc.lower() for kw in ['loading', 'spinner']):
        enriched.setdefault('states', []).append('Loading')

    if any(kw in desc.lower() for kw in ['admin', 'moderator']):
        enriched.setdefault('conditions', []).append('role=admin')

    return enriched
```

### State Aggregation from Multiple Sources

When multiple Figma sources contribute to one component:

```markdown
## States

| State   | Figma          | Context                | Trigger      | Behavior                     |
| ------- | -------------- | ---------------------- | ------------ | ---------------------------- |
| Default | ABC123         | full registration form | Mount        | Show empty form              |
| Loading | GHI789         | loading states         | Submit click | Disable inputs, show spinner |
| Error   | GHI789         | error states           | API error    | Show inline errors from api  |
| Admin   | DEF456#100-200 | admin variant          | role=admin   | Show RoleSelector field      |

**Source Mapping**:

- Default state visual: ABC123 (full form)
- Error/Loading states: GHI789 (error states and loading)
- Admin variant: DEF456 node 100-200 (admin variant)
```

This traceability helps during `/apeekkit.verify` to validate implementation against correct Figma source.
