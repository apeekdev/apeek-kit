---
description: Run universal pre-phase intake (codebase discovery, Figma structure, gigaspec parsing) before specify.
handoffs: []
---

## User Input

```text
$ARGUMENTS
```

Expected format: `"Feature description" [--mode single|landing|epic] [--input <file>...] [--skip-oq] [--answers <file.yaml>]`

## Language

All **produced project documentation** MUST be written in **English**.
Source operational artifacts MUST remain in English (commands, templates, memory).
Do **NOT** translate product/service names, technology names, library/framework names, acronyms.

## READ-ONLY Discipline (FR-003)

You MUST NOT modify any file outside `{FEATURE_DIR}/`. You MUST NOT modify `spec.md`, source code files, scripts, or any project files.

You MAY:

- Read project source code (grep/read for business term mapping)
- Call Figma MCP `get_metadata` (landing mode only — NOT `get_design_context`)
- Read `--input` files

You MUST write ONLY to:

- `{FEATURE_DIR}/intake.md` (all modes)
- `{FEATURE_DIR}/figma-sections.json` (landing mode only)
- `{FEATURE_DIR}/decomposition-proposal.md` (epic mode only)
- `{FEATURE_DIR}/shared-research.md` (epic mode only, backward compat alias)

## Outline

### Step 1 — Parse arguments

Extract from `$ARGUMENTS`:

- Feature description (text before flags)
- `--mode` flag → `MODE` (single | landing | epic). Auto-detect if not set:
  - If `--landing` present in runner context OR Figma URL in args → `landing`
  - If `--epic-dir` present OR epic.md exists → `epic`
  - Otherwise → `single`
- `--input <path>` (repeatable) → `INPUT_FILES[]` array
- `--skip-oq` flag → `SKIP_OQ` boolean
- `--answers <file.yaml>` → `ANSWERS_FILE` path
- `FEATURE_DIR` from context or `--feature-dir` flag

### Step 2 — Validate inputs (FR-014)

For each `--input` file:

1. Check file exists → fail with exit 2 if not
2. Check file size ≤ 50KB → fail with message "File too large: {path} ({size}KB > 50KB). Split into smaller files."
3. Check total size ≤ 200KB → fail with message "Total input size too large: {total}KB > 200KB."
4. Read file content

### Step 3 — Mode-specific intake

#### Mode: single (FR-006, FR-009, FR-015)

1. **Codebase scan** (1-3 keyword search):
   - Extract 1-3 domain keywords from feature description + input files
   - Grep project source for relevant types, interfaces, handlers
   - Build **Business Term Mapping** table: `term → code path/type/file`

2. **Existing types & commands**: Find existing types, interfaces, and commands related to the feature domain.

3. **OQ generation**: Detect ambiguities between input content and codebase:
   - Term mismatches (e.g., "manager" in notes vs `department.head` in code)
   - Conflicting requirements between multiple `--input` files
   - Missing details needed for spec

4. **Existing spec.md protection** (FR-011): If `{FEATURE_DIR}/spec.md` already exists, generate OQ: "Overwrite existing spec.md? (Y/N)" with severity HIGH.

5. **Multi-input conflict detection**: If multiple `--input` files have conflicting requirements, generate OQ for conflict resolution.

#### Mode: landing (FR-007, FR-008)

1. **Figma structure discovery** via `get_metadata` (NOT get_design_context):
   - Extract Figma URL from args or context
   - Call `get_metadata` with fileKey and nodeId
   - Apply 4-level filtering:
     a. Page targeting via node-id (if URL has `?node-id=PAGE-ID`)
     b. Page name filter (skip pages named "Components", "Icons", "Drafts", "---", etc.)
     c. Frame name/size filter (skip frames < 200px, named "Group N", "Frame N")
     d. Mobile pair detection (match `{Name}` ↔ `{Name}_mobile` or `{Name} Mobile`)

2. **Confidence levels** (FR-008):
   - **high**: page-scoped URL OR ≥3 sections matched + mobile pairs for all → auto-continue
   - **medium**: full-file scan + successful page filter, ≤2 mobile gaps → TTY prompt / non-TTY fail
   - **low**: <3 sections detected OR mobile pairs missing for >50% → BLOCK with diagnostic

3. **Generate `figma-sections.json`**:

   ```json
   {
     "confidence": "high|medium|low",
     "page": { "id": "...", "name": "..." },
     "sections": [
       {
         "name": "Hero",
         "desktop": { "nodeId": "..." },
         "mobile": { "nodeId": "..." }
       }
     ],
     "skipped_frames": [{ "id": "...", "name": "...", "reason": "..." }],
     "skipped_pages": [{ "name": "...", "reason": "...", "frames": 0 }],
     "warnings": []
   }
   ```

4. **Minimal codebase scan** (1-2 design-system checks)

5. **Extract FRs and business terms** from `--input` brief files

#### Mode: epic (FR-006)

1. **Full research** (same as research-epic):
   - Existing types and interfaces
   - Existing commands/handlers
   - SessionState/DB models
   - Behavioral invariants
   - Existing patterns

2. **Decomposition proposal** (2-5 sub-specs):
   - Analyze feature description + input files
   - Propose 2-5 sub-specs with scope estimates, dependencies
   - Write `{FEATURE_DIR}/decomposition-proposal.md`

3. **Write `shared-research.md`** (backward compat alias for research-epic output)

### Step 4 — Generate `## Open Questions` (FR-009)

For all modes, structure OQs in intake.md:

```markdown
### OQ-N: <Title>

Context: <where the question came from>
Question: <concrete question>
Severity: HIGH | MEDIUM | LOW

**Answer:** ?
```

Severity guidelines:

- **HIGH**: Blocking — spec will be bad without answer (e.g., ambiguous core requirement)
- **MEDIUM**: Warning — spec can proceed but with assumptions
- **LOW**: Can default safely

### Step 5 — Size budget enforcement (FR-004)

- Epic mode: intake.md ≤ 4000 chars
- Single + landing mode: intake.md ≤ 6000 chars

If over budget: self-truncate least-critical sections, add warning in decisions[].

### Step 6 — Generate `## Existing Codebase` summary (FR-016)

Create inline summary (≤2000 chars) for downstream spec.md consumption:

- Business term mapping (table format)
- Key existing types/interfaces
- Relevant behavioral invariants

This section is included in intake.md and will be referenced by SPECIFY when creating spec.md.

### Step 7 — Write intake.md

Write to `{FEATURE_DIR}/intake.md` with sections:

- `## Source brief summary` (condensed input)
- `## Business Term → Code Path` (mapping table)
- `## Existing types` (relevant types found)
- `## Existing commands` (relevant handlers)
- `## Behavioral invariants` (rules to preserve)
- `## Open Questions` (OQ-N entries)
- `## Existing Codebase` (≤2000 chars inline summary)
- `## Decomposition proposal` (epic only)

### Step 8 — Validate and return

1. Verify intake.md exists and non-empty
2. Check size budget compliance
3. Verify figma-sections.json (landing) or decomposition-proposal.md (epic) if applicable

## Return Format (MANDATORY)

Respond with ONLY this JSON block — no prose before or after:

```json
{
  "status": "success | failure",
  "artifact": "intake.md",
  "decisions": ["key finding, ≤120 chars"],
  "warnings": ["any issue, ≤120 chars"],
  "summary": "≤200 chars",
  "context_export": {
    "constraints": "key constraints discovered, ≤500 chars",
    "interfaces": "key interfaces found, ≤500 chars"
  }
}
```

<!-- GENERATED FROM CONTRACT — do not edit this block manually.
     Source of truth: .apeekkit/contracts/phase-contracts.yaml → PHASE_INTAKE.
     Regenerate via: bash .apeekkit/scripts/bash/generate-spec-stubs.sh
     Manual edits inside this block will be overwritten. -->

## Phase Contract (PHASE_INTAKE)

### Produces

- `{FEATURE_DIR}/intake.md` — required
- `{FEATURE_DIR}/figma-sections.json` — optional
- `{FEATURE_DIR}/decomposition-proposal.md` — optional

### Post-conditions (validated by bash gate)

- **`IntakeMdPresent`**: intake.md created and not empty (>200 bytes)
- **`NoUnansweredOQ`**: all OQ with severity HIGH must be answered (not '**Answer:** ?')
- **`ConfidenceNotLow`**: LANDING: figma-sections.json confidence != 'low'
- **`ExistingCodeBaselineInIntake`**: intake.md contains section '## Existing Codebase' with ≥500 bytes content

<!-- /GENERATED FROM CONTRACT -->
