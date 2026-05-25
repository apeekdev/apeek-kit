---
description: Decompose a large feature (epic) into 2-5 ordered sub-specs with shared contracts, data model plan, and dependency ordering
handoffs: []
---

## User Input

```text
$ARGUMENTS
```

You **MUST** consider the user input before proceeding (if not empty).

## Language

All **produced project documentation** (new files you create or updates you write into markdown docs) MUST be written in **English**.

Source operational artifacts MUST remain in English:

- Commands (`.claude/commands/**`)
- Memory (`.apeekkit/memory/**`)
- Document templates (`.apeekkit/templates/**`)

Do **NOT** translate product/service names, technology names, library/framework names, acronyms, or other proper technical terms—keep their original spelling (typically English).

## Outline

Given a feature description and optional `--specs N` constraint (N ∈ [2, 5]), decompose the feature into ordered sub-specs for sequential implementation.

### Step 1 — Load Context

1. **Read the feature description** from `$ARGUMENTS` or the orchestrator context prompt.
2. **Read constitution**: `.apeekkit/memory/constitution.md`
3. **Analyze codebase**: Identify existing types, modules, patterns that the epic will touch.
   - Read `shared/types.ts` — current SessionState version, existing types
   - Scan `server/src/handlers/` — existing server handlers
   - Scan `server/src/commands/` — existing command handlers
   - Scan `src/hooks/` and `src/components/` — existing frontend code
   - Read `server/src/SessionManager.ts` — current migration chain
4. **Read the orchestrator context** if provided (feature dir, route, previous steps).
5. **If spec.md already exists** in feature dir → read it for detailed requirements.
6. **Identify source documents** (CRITICAL — prevents feature loss during compression):
   - Check if the orchestrator prompt or `$ARGUMENTS` references any documents (file paths, URLs, spec files)
   - If spec.md already exists in feature dir → it is a source document
   - If user provided file paths in description → they are source documents
   - Optionally search `docs/backlog/` or `docs/` for related files (by name/keywords) — but do NOT require backlog to exist
   - **Read all identified source documents fully** — these contain concrete details (data models, UI mockups, "Recent vs Pinned" sections, integration points) that get lost when compressed to 1-line descriptions
   - Record each source document path for inclusion in epic.md `source:` fields (see Step 4a)
   - If no source documents found → proceed with description only (this is fine for new features described inline)

### Step 2 — Feature Type Detection & Decomposition Strategy

**2.1. Detect feature type** — scan the feature description and source documents for signals:

| Type           | Signals                                                                                                           | Examples                                                                    |
| -------------- | ----------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------- |
| **VERTICAL**   | New entity/domain, CRUD, new API, new DB table, new WS commands, isolated module                                  | Map objects, auth system, AI tools, push notifications                      |
| **HORIZONTAL** | Refactor, redesign, cross-cutting UX, "replace X with Y", "reorganize", "merge", multiple existing files modified | UX redesign, sidebar reorganization, i18n migration, AppShell decomposition |
| **MIXED**      | New entity + UI restructuring, new data model + cross-cutting frontend changes                                    | Journal+Notes merge (new Pin entity + sidebar/canvas UI rework)             |

Decision: analyze the work breakdown from Step 1:

- Count new files to create vs existing files to modify
- If >70% of work = modifying existing files → HORIZONTAL
- If >70% of work = creating new files (new entity, new module) → VERTICAL
- Roughly balanced → MIXED
- If unclear → default VERTICAL (safer, fewer wiring risks)

Secondary signals (use to confirm, not as primary):

- Keywords `refactoring|redesign|reorganization|merge|consolidation|replace` suggest HORIZONTAL
- Keywords `new entity|new entity|CRUD|new type|add.*table` suggest VERTICAL

**2.2. Choose decomposition strategy based on type:**

#### VERTICAL strategy (cut by domain/entity):

Each spec = one domain slice, full stack (types → server → frontend → UI → tests):

```
Spec 1: Entity A (types + migration + server handlers + frontend hook + UI + tests)
Spec 2: Entity B (types + migration + server handlers + frontend hook + UI + tests)
```

- Pro: zero cross-spec wiring, each spec independently testable end-to-end
- Con: may duplicate shared setup work
- Ordering: by data dependency (if B references A's types, A goes first)

#### HORIZONTAL strategy (cut by user journey):

Each spec = one complete user journey from trigger to result:

```
Spec 1: "GM clicks tool → canvas reacts → options appear" (toolbar + canvas wiring + options bar)
Spec 2: "GM clicks object → Inspector shows properties → inline edit saves" (selection + Inspector + CanvasArea wiring)
```

- Pro: no journey breaks, wiring included in each spec
- Con: specs may touch same files — mitigate by assigning shared files to ONE spec:
  - If two journeys both modify AppShell.tsx — merge them into one spec, or assign AppShell changes to the FIRST spec and have the second spec only ADD new components (not modify existing wiring)
  - If a god-component (AppShell, CanvasArea) is modified in >2 specs → merge those specs
- Ordering: by user priority (P1 journeys first)
- **CRITICAL rule**: each spec MUST include the full path from user action to visible result. If a spec creates a context/hook, it MUST also wire it to the existing code that triggers it. "Create SelectionContext" and "wire CanvasArea to call select()" = SAME spec, never split.

#### MIXED strategy:

Split into vertical (new entities) + horizontal (UI rework) phases:

```
Spec 1: New data model + server + migration (VERTICAL slice)
Spec 2: UI journey A using new entity (HORIZONTAL slice, includes wiring)
Spec 3: UI journey B using new entity (HORIZONTAL slice, includes wiring)
```

**2.3. Evaluate complexity and wiring cost:**

- Estimate task count per potential spec (rough: files × 2-3 tasks)
- **Count cross-spec wiring points**: for each interface created in spec A and consumed in spec B, count +1 wiring point
- **Wiring penalty**: if total wiring points > estimated_specs × 3, reduce spec count (prefer fewer, larger specs)
- Flag shared resources (SessionState, shared types, AppShell, CanvasArea)
- If a single file (e.g., AppShell.tsx, CanvasArea.tsx) is modified in >2 specs → warning, consider merging those specs

**2.4. Determine spec count:**

- If `--specs N` provided → decompose into exactly N specs
- If auto → start from task-based estimate:
  - Total estimated tasks < 25 → return 1 spec (signal DOWNGRADE_TO_SINGLE)
  - Total estimated tasks 25-60 → 2 specs
  - Total estimated tasks 60-100 → 2-3 specs
  - Total estimated tasks 100-150 → 3-4 specs
  - Total estimated tasks > 150 → 4-5 specs
- **Apply wiring penalty**: if wiring_points > spec_count × 3, reduce spec_count by 1 (min 2)
- **Apply strategy adjustment**:
  - HORIZONTAL: prefer fewer specs (cap at 4, prefer 2-3)
  - VERTICAL: standard formula
  - MIXED: vertical part counts as 1 spec, horizontal part uses HORIZONTAL cap
- Never exceed 5 specs
- Log: `"Strategy: {type}, estimated tasks: {N}, wiring points: {W}, final spec count: {S}"`

**2.5. Order specs by dependency:**

- VERTICAL: by data dependency (types first, consumers after)
- HORIZONTAL: by user priority (P1 journeys first) — each is self-contained
- MIXED: vertical specs first (foundation), then horizontal specs (journeys)
- Adjust based on actual dependencies

**2.6. Extract cross-cutting requirements:**

- Scan source spec for requirements that apply to ALL sub-specs, not just one
- Common cross-cutting: language/locale, naming conventions, security constraints,
  WS message formats, CommandContext fields, error handling patterns
- These go into "Common Requirements for All Specs" section in epic.md

### Step 3 — Shared Contracts

For each boundary between specs, define:

1. **TypeScript types** that will be shared:
   - New interfaces/types to add to `shared/types.ts`
   - New fields on existing types (e.g., SessionState, PageState)
   - WS message types (ClientMessage / ServerMessage union members)

2. **API contracts**:
   - WS message names and payloads (client→server, server→client)
   - HTTP endpoints if applicable
   - Handler function signatures

3. **SessionState migration plan**:
   - Current version number
   - Reserved version numbers for each spec (e.g., spec 1 → v5, spec 2 → v6)
   - Migration function outline for each version bump
   - Default values for new fields

### Step 4 — Generate Artifacts

Create the following files in the feature directory:

#### 4a. `epic.md`

Use template from `.apeekkit/templates/epic-template.md` if available, otherwise follow this structure:

```markdown
# Epic: [Feature Name]

## Description

[Overall feature description]

**Epic Type**: [VERTICAL | HORIZONTAL | MIXED]

## Specs (execution order)

### Spec 1: [name] (phase-1-[slug])

**Dependencies**: none
**Source**: [path to source document if exists, e.g. docs/backlog/ux-foundation-layer.md — omit if no source doc]
**Description**: [What this spec covers]
**Key tasks**:

- [Task area 1]
- [Task area 2]
  **Estimated scope**: ~[N] tasks
  **SessionState version**: [current] → [current+1]

### Spec 2: [name] (phase-2-[slug])

**Dependencies**: Spec 1
**Source**: [path to source document if exists]
**Description**: [What this spec covers]
...

## Common Constraints

- [Constraint 1]
- [Constraint 2]

## Integration Contracts

> **When needed**: VERTICAL and MIXED strategies only. For HORIZONTAL, each spec is a self-contained journey — cross-spec wiring should be minimal or zero. If HORIZONTAL decomposition produces >3 integration contracts, reconsider merging specs.

Cross-spec wiring points. Each contract has an **owner spec** responsible for creating the wiring task.
Rule: **who creates the producer → wires it to existing consumers/code**.

| Interface                           | Producer (creates)  | Consumer (reads)      | Owner         | Wire Target                                                      |
| ----------------------------------- | ------------------- | --------------------- | ------------- | ---------------------------------------------------------------- |
| [e.g. MapPin type + pin:* commands] | Spec 1 (data layer) | Spec 2 (PinsPanel UI) | **Spec 1**    | server/src/commands/registry.ts — register handlers              |
| [e.g. Shortcut registration]        | Any spec            | —                     | **Same spec** | useAppShortcuts.ts — NOT inside conditionally-rendered component |

> ⚠️ Owner spec MUST include an explicit wire task in its tasks.md. Without this, the interface exists but is never connected to existing code. This is the #1 source of "code exists but feature doesn't work" bugs.
>
> **Anti-pattern**: "Spec N will connect later" — NO. The spec that creates the interface wires it to existing code immediately.
> **Anti-pattern**: Splitting context creation and its wiring across specs (e.g., "Spec 1 creates SelectionContext, Spec 4 wires CanvasArea to call it"). If both are needed — they belong in ONE spec.

## Common Requirements for All Specs

Requirements that MUST be followed in EVERY sub-spec:

- [Requirement from source spec, verbatim — e.g., "AI responds in English"]
- [Another cross-cutting requirement]

> ⚠️ Every sub-spec MUST verify this list before completing implementation.
```

#### 4b. `data-model-epic.md`

Use template from `.apeekkit/templates/data-model-epic-template.md` if available, otherwise follow this structure:

```markdown
# Data Model Plan: [Feature Name]

## Current State

- SessionState version: [N]
- Key existing types: [list]

## Changes by Spec

### Spec 1 → SessionState v[N+1]

**New types**:

- `InterfaceName` — description
  **Changes to existing types**:
- `SessionState.newField: Type` — description
  **Migration**: `migrateV[N]toV[N+1]` — [description]

### Spec 2 → SessionState v[N+2]

...

## Full Schema After All Specs

[Final type overview]
```

#### 4c. `shared-contracts/` directory

Create one file per contract area:

- `shared-contracts/types.md` — TypeScript type definitions planned for shared/types.ts
- `shared-contracts/ws-messages.md` — WS message contracts (name, direction, payload)
- `shared-contracts/api.md` — HTTP API contracts (if applicable)

### Step 5 — Validate Decomposition

Before finishing, verify:

1. **Ordering**: No spec depends on a later spec
2. **Ordering**: Dependencies listed in each spec actually exist in earlier specs
3. **Completeness**: Each spec can be implemented and verified independently (given previous specs are done)
4. **Spec count**: Within [2, 5] range (or 1 for downgrade signal)
5. **Migration chain**: Version numbers are sequential with no gaps

6. **Feature Coverage Audit** (MANDATORY — this is the gate that prevents feature loss):

   Build and output a **coverage matrix** that maps every concrete feature from source documents to a spec:

   a. **Extract features from ALL inputs** — scan the feature description, spec.md (if exists), AND every source document found in Step 1.6. For each, extract concrete items:
   - Data model entities and their fields (e.g., "QuickAccessItem has type: tool | roll | action | tab")
   - Named UI sections/behaviors (e.g., "Recent section — auto-track last 5-8 used, FIFO")
   - Named integration points (e.g., "Pin to Quick Access from context menu")
   - Explicit user workflows (e.g., "GM rolls for NPC without selecting token")
   - Skip vague goals ("improve UX") — only concrete, implementable items

   b. **Map each feature to a spec** — for every extracted item, find which spec in epic.md covers it.

   c. **Output the matrix** in epic.md as `## Feature Coverage`:

   ```markdown
   ## Feature Coverage

   | #   | Feature                                           | Source                | Assigned Spec | Status                    |
   | --- | ------------------------------------------------- | --------------------- | ------------- | ------------------------- |
   | 1   | QAP Pinned section (manual pin tools/rolls)       | quick-access-panel.md | Spec 5        | ✅                        |
   | 2   | QAP Recent section (auto-track last 5-8, FIFO)    | quick-access-panel.md | Spec 5        | ✅                        |
   | 3   | QAP Token Actions (roll from sheet w/o selection) | quick-access-panel.md | —             | ⛔ UNASSIGNED             |
   | 4   | Inspector for all selection types                 | sidebar-redesign.md   | Spec 4        | ✅                        |
   | 5   | Wire SelectionContext to CanvasArea               | (cross-spec)          | Spec 1        | ✅ (Integration Contract) |
   ```

   d. **Gate check**: If ANY row has status `⛔ UNASSIGNED`:
   - Either assign it to an existing spec and update that spec's description
   - Or explicitly mark as `🔜 DEFERRED` with a reason (e.g., "out of MVP scope")
   - **Do NOT leave unassigned features silently** — this is exactly how features get lost
   - Log: `"⚠️ Feature Coverage: {N} features assigned, {M} deferred, 0 unassigned"`

   e. If no source documents exist (pure inline description) → still extract features from the description and map them. The matrix is smaller but still mandatory.

### Step 6 — Return Results

Return to the orchestrator with:

- Path to generated `epic.md`
- Number of specs generated
- If spec count = 1 → signal "DOWNGRADE_TO_SINGLE" so orchestrator can switch modes

> ⚠️ **Do NOT follow handoffs. Complete your task and return to the orchestrator.**
