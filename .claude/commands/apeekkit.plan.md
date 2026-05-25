---
description: Execute the implementation planning workflow using the plan template to generate design artifacts.
handoffs:
  - label: Create UI Specs
    agent: apeekkit.ui
    prompt: Create UI component specifications from Figma
  - label: Create Tasks
    agent: apeekkit.tasks
    prompt: Break the plan into tasks
    send: true
---

## User Input

```text
$ARGUMENTS
```

You **MUST** consider the user input before proceeding (if not empty).

### `--input` Flag Support (FR-012)

Scan `$ARGUMENTS` for `--input <path>` flags (may appear multiple times). For each:

1. Resolve path (absolute or relative to repo root)
2. Read file content
3. Treat content as **primary description** — the rest of `$ARGUMENTS` (without `--input` parts) is supplementary context

If `--input` files are present, they become the main source for planning context. The positional text in `$ARGUMENTS` serves as a brief label/supplement.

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

1. **Setup**: Run `.apeekkit/scripts/bash/setup-plan.sh --json` from repo root and parse JSON for FEATURE_SPEC, IMPL_PLAN, SPECS_DIR, BRANCH. For single quotes in args like "I'm Groot", use escape syntax: e.g 'I'\''m Groot' (or double-quote if possible: "I'm Groot").

2. **Load context**: Read FEATURE_SPEC and `.apeekkit/memory/constitution.md`. Load IMPL_PLAN template (already copied).

3. **Execute plan workflow**: Follow the structure in IMPL_PLAN template to:
   - Fill Technical Context (mark unknowns as "NEEDS CLARIFICATION")
   - Fill Constitution Check section from constitution
   - Evaluate gates (ERROR if violations unjustified)
   - Phase 0: Generate research.md (resolve all NEEDS CLARIFICATION)
   - Phase 0.6: Prior Specs Overlap Check (epic mode only — skip if no prior specs context)
   - Phase 1: Generate data-model.md, contracts/, quickstart.md
   - Phase 1: Update agent context by running the agent script
   - Re-evaluate Constitution Check post-design

4. **Stop and report**: Command ends after Phase 2 planning. Report branch, IMPL_PLAN path, and generated artifacts.

## Phases

### Phase 0: Outline & Research

1. **Extract unknowns from Technical Context** above:
   - For each NEEDS CLARIFICATION → research task
   - For each dependency → best practices task
   - For each integration → patterns task

2. **Generate and dispatch research agents**:

   ```text
   For each unknown in Technical Context:
     Task: "Research {unknown} for {feature context}"
   For each technology choice:
     Task: "Find best practices for {tech} in {domain}"
   ```

3. **Consolidate findings** in `research.md` using format:
   - Decision: [what was chosen]
   - Rationale: [why chosen]
   - Alternatives considered: [what else evaluated]

**Output**: research.md with all NEEDS CLARIFICATION resolved

### Phase 0.5: Impact Analysis

**Prerequisites:** `research.md` complete, spec.md has identified files to modify

**Goal**: Understand behavioral contracts of existing code BEFORE designing changes. Prevents collateral damage — bugs introduced by modifying code without understanding its callers and invariants.

1. **Identify target files** from spec.md requirements and research.md decisions:
   - Extract all file paths mentioned in spec.md (explicit targets)
   - For each requirement/user story, infer which existing files will need modification
   - Result: list of `targetFiles[]` — files this feature will create or modify

2. **Map dependency graph** for each target file that ALREADY EXISTS:
   - Find importers: `grep -rl "from.*/{module}" src/ server/src/ --include="*.ts" --include="*.tsx"` (adapt to project language)
   - Find callees: scan imports in the target file itself
   - Result: for each target → `{ importedBy: string[], imports: string[] }`

3. **Extract behavioral contracts** from existing code:
   For each existing target file, read it and document:
   - **Public API**: exported functions/classes, their signatures and return types
   - **Sync/async contract**: Does the caller await or block on the return value? If the caller reads the result immediately (synchronous invocation), handlers MUST NOT return futures/promises/coroutines — the caller will receive a wrapper object instead of the actual result, leading to silent data loss. This pattern exists across languages (JS Promise, Python coroutine, Rust Future, Java CompletableFuture, Go channel).
   - **Side effects**: broadcasts, DB writes, state mutations, event emissions
   - **Filtering/auth**: any role-based filtering, access checks, data visibility logic
   - **Invariants**: things callers depend on (e.g., "broadcast always goes through filterForRole", "flush marks are cleared AFTER DB write succeeds", "dispatch() is synchronous — handlers must not return async")

   Format in research.md under `## Impact Analysis`:

   ```markdown
   ## Impact Analysis

   ### {filename}

   **Importers** ({N} files): `file1.ts`, `file2.ts`, ...
   **Behavioral contracts**:

   - {function}: returns {type}, broadcasts to {target}, filters by {role}
   - {invariant}: {description of what must NOT change}
     **Risk**: {low|medium|high} — {reason}
   ```

3b. **Dispatch system contract scan** (bus, event emitter, middleware pipeline):

If the feature adds handlers/subscribers to an existing dispatch system (command bus, event bus, middleware pipeline, plugin registry), verify the **sync/async contract** of that system:

1.  **Identify dispatch systems**: grep target files and their importers for patterns: `dispatch(`, `handle(`, `emit(`, `publish(`, `subscribe(`, `register(`, `use(` — identify the orchestrator that calls handlers
2.  **Read the dispatch/invoke function**: Find where handlers are called. Determine whether the caller awaits/blocks on the result or reads it immediately:
    - Synchronous read: `result = handler(...); if (result.field)` — caller expects immediate value
    - Async-aware: caller uses `await`, `.then()`, `asyncio.run()`, `.get()`, `<-channel`, or equivalent language-specific async resolution
3.  **Classify**:
    - `SYNC_ONLY`: caller does NOT await/block — handlers MUST return the result directly. A handler returning a future/promise/coroutine will give the caller a wrapper object instead of the real result, causing silent failures (fields read as null/undefined/zero-value)
    - `ASYNC_SAFE`: caller awaits/blocks — handlers CAN be async
    - `MIXED`: some code paths await, some don't — document which
4.  **Generate invariant**: For `SYNC_ONLY` systems, add to `### Behavioral Invariants`:
    ```
    - [ ] BI-XXX: {SystemName} handlers MUST be synchronous — caller does not await results. Async/future-returning handlers cause silent data loss. (file: {dispatch_file}, risk: HIGH)
    ```
5.  **If the feature needs async in a SYNC_ONLY handler** (e.g., DB query for validation): flag this in research.md as a design constraint. Suggest alternatives:
    - Pre-validate in the gateway/controller layer before dispatching
    - Pass pre-fetched data in the command payload
    - Add async support to the dispatch system (significant architectural change)

> **Why this step exists**: A handler was added with an async DB call to a synchronous dispatch system. The handler returned a future instead of the actual result. The caller read result fields from the future object — getting null/undefined instead of real values — so downstream side effects (broadcasts, persistence) were silently dropped. No crash, no type error, no test failure. The bug is language-agnostic: JS Promise, Python coroutine, Rust Future, Java CompletableFuture, Go unbuffered channel all exhibit the same pattern when a synchronous caller ignores the async wrapper.

4. **Flag high-risk modifications**:
   - File imported by 5+ other files → HIGH risk
   - File contains auth/filtering/security logic → HIGH risk
   - File has broadcast/emit to multiple targets → MEDIUM risk
   - New file (no existing callers) → LOW risk

5. **Generate behavioral invariants list**:
   Append to research.md under `### Behavioral Invariants`:

   ```markdown
   ### Behavioral Invariants

   These MUST be preserved during implementation:

   - [ ] BI-001: {description} (file: {path}, risk: {level})
   - [ ] BI-002: {description} (file: {path}, risk: {level})
   ```

   These invariants flow into tasks.md (as guard tasks) and verify (as check targets).

**Output**: research.md updated with `## Impact Analysis` and `### Behavioral Invariants` sections

### Phase 0.6: Prior Specs Overlap Check _(epic mode only)_

**Prerequisites:** `research.md` complete (Phase 0 done)

**Goal**: Detect FR duplication and cross-spec interface assumptions BEFORE designing. Catches planning conflicts that cross-audit would otherwise find post-implementation.

**When to run**: Only if `$ARGUMENTS` contains a `## Prior Specs Context` block (injected by the epic orchestrator). **Skip entirely** if no such block is present.

1. **Extract prior spec FRs** from the injected `## Prior Specs Context` block:
   - Parse each `FR-XXX` listed under prior spec names
   - Build a keyword list: `{ specName, frId, keywords[] }` (key nouns + verbs from each FR)

2. **Grep current spec.md for overlapping requirements**:
   - For each prior FR keyword pair: search current spec.md for matches
   - Result: `{ priorFR, currentSection, overlapType: "duplicate|extension|conflict" }`

3. **Classify findings**:
   - **Duplicate**: current spec reimplements a FR already covered by a prior spec → flag for removal or delegation
   - **Extension**: current spec adds behavior to an entity defined in a prior spec → mark as integration point
   - **Conflict**: current spec contradicts an assumption from a prior spec → flag HIGH risk

4. **Update research.md** under `## Prior Spec Overlaps`:

   ```markdown
   ## Prior Spec Overlaps

   | Prior Spec | Prior FR | Current Section | Type                         | Action                              |
   | ---------- | -------- | --------------- | ---------------------------- | ----------------------------------- |
   | {spec-N}   | {FR-X}   | {section}       | duplicate/extension/conflict | {remove/delegate/integrate/resolve} |
   ```

   - **Conflicts** → add to Phase 0.7 question collection as `resolution: user`
   - **Extensions** → add integration note for data-model.md Phase 1
   - **Duplicates** → log WARNING in research.md

**Output**: research.md updated with `## Prior Spec Overlaps` section (or skipped — no prior specs)

### Phase 0.7: Question Generation

**Prerequisites:** `research.md` complete (Phase 0 + 0.5 done)

**Goal**: Surface remaining ambiguities — those resolvable from code automatically, and those requiring a human tradeoff decision. Keeps downstream phases (design, tasks, implement) free of assumptions.

1. **Collect open questions** from three sources:
   - `## Open Questions` section in spec.md (if present — written by apeekkit.specify)
   - Unresolved unknowns remaining in research.md after Phase 0
   - Impact Analysis items flagged HIGH risk with no clear implementation path

2. **Classify each question**:
   - `resolution: auto` — answerable from existing codebase (pattern found via grep, constitution prescribes the standard, analogy exists in current code)
   - `resolution: user` — requires a tradeoff decision only the product owner/developer can make (e.g., which of two valid approaches, scope boundary, auth policy choice)

3. **Auto-resolve `resolution: auto` questions**:
   - For each: research the answer (Grep/Read existing code), document decision in `research.md` under `## Clarified Decisions`:
     ```
     - Q: {question} → A: {answer} (auto-resolved via {source file:line})
     ```
   - Remove the question from spec.md `## Open Questions` once resolved

4. **Check `--interactive` flag** (passed via orchestrator context):

   **If `--interactive` is NOT set** (default — autonomous mode):
   - Auto-resolve ALL remaining questions using best judgement + code research
   - Document all decisions in `research.md` under `## Clarified Decisions`
   - Log each: `"[auto] Q: {question} → A: {decision}"`
   - Proceed to Phase 1 immediately — no user pause

   **If `--interactive` IS set** AND `resolution: user` questions remain after auto-resolution:
   - Group all user-resolution questions and return JSON block:

     ```json
     {
       "status": "questions",
       "round": 1,
       "questions": [
         {
           "id": "Q1",
           "topic": "short topic name",
           "question": "full question text",
           "context": "quote from spec or code that makes this ambiguous",
           "options": [
             "A: option description",
             "B: option description",
             "C: Custom answer"
           ]
         }
       ],
       "summary": "{N} decisions needed before proceeding to design"
     }
     ```

   - STOP — do not proceed to Phase 1 yet
   - On re-dispatch with answers in `$ARGUMENTS` (format: `"Q1=A, Q2=Custom: details"`):
     - Encode each answer into `research.md` under `## Clarified Decisions`
     - Remove resolved questions from spec.md `## Open Questions`
     - Proceed to Phase 1

   **Round limit**: Max 3 rounds (tracked by orchestrator). If round 3 has unanswered questions → auto-resolve with best judgement, log WARNING.

**Output**: `research.md` updated with `## Clarified Decisions` section, OR `status: questions` YAML (interactive mode only)

### Phase 1: Design & Contracts

**Prerequisites:** `research.md` complete

1. **Extract entities from feature spec** → `data-model.md`:
   - Entity name, fields, relationships
   - Validation rules from requirements
   - State transitions if applicable
   - **Business Term → DB Path mapping (FIX-013)**: If the project uses Prisma/ORM and shared-research.md contains a `Business Term → Prisma Path` table, include it in data-model.md. If not already researched, build it now:
     - For each business term in spec.md (e.g., "manager", "supervisor"), map to the actual DB relation path
     - If a term does NOT map to a direct field, document the chain explicitly (e.g., `Employee → department → Department.head → Employee`)
     - This table is consumed by `apeekkit.implement` to prevent generating invalid Prisma queries

2. **Define interface contracts** (if project has external interfaces) → `/contracts/`:
   - Identify what interfaces the project exposes to users or other systems
   - Document the contract format appropriate for the project type
   - Examples: public APIs for libraries, command schemas for CLI tools, endpoints for web services, grammars for parsers, UI contracts for applications
   - Skip if project is purely internal (build scripts, one-off tools, etc.)

3. **Agent context update**:
   - Run `.apeekkit/scripts/bash/update-agent-context.sh claude`
   - These scripts detect which AI agent is in use
   - Update the appropriate agent-specific context file
   - Add only new technology from current plan
   - Preserve manual additions between markers

4. **Fill Test Strategy section** in plan.md:
   - Read constitution (`.apeekkit/memory/constitution.md`) for test requirements (coverage target, safety tests, E2E)
   - From the Source Code file tree in plan.md, identify ALL service files with business logic (not routers, not glue, not static schemas)
   - For each service file: assign test priority (CRITICAL/HIGH/MEDIUM), map to FR refs from spec.md, list 2-3 key test scenarios
   - Identify cross-service journeys from spec.md user stories → fill Integration Tests table with services involved, which phase completes the journey, and FR refs
   - If constitution mentions safety/compliance tests → fill Safety Tests table with concrete test assertions
   - Set Coverage Target from constitution
   - List files NOT to test (routers, glue) with reason
   - **If no constitution or no testing section**: write "No formal test requirements" in Coverage Target, still fill Unit Tests table (best practice)

**Output**: data-model.md, /contracts/\*, quickstart.md, agent-specific file, plan.md Test Strategy section

## Bootstrap Rule (001-\* features)

When the feature branch has a `001-*` prefix, load and apply the Bootstrap Rule from the constitution ("Bootstrap Rule (001-\* features)" section). Activate automatically by branch/directory name without user prompt. Enrich the plan with architectural decisions derived from the constitution's tech stack and principles as needed.

### Log Observations

During impact analysis (Phase 0.5) you read existing codebase files. Before returning,
write anything notable you **observed but did NOT address** in plan artifacts
to `{FEATURE_DIR}/verification/observations.md`.

**Create or append** a section:

```markdown
## plan ({date})

- [medium/consistency] `server/src/commands/token.ts` — broadcast uses target:'all', spec says owner-only visibility
- [low/performance] `src/hooks/useTokens.ts` — O(n²) filter inside map on token list
```

Categories: `consistency` | `security` | `performance` | `convention`
Severity: `info` | `low` | `medium`

Rules:

- **Only log what you SAW** during Phase 0.5 reads — do NOT search for problems
- Max **5 observations** — plan reads fewer files than implement
- Focus on things that could affect THIS feature or that implement should be aware of
- If no observations — skip, do NOT create an empty file/section

## Return contract

This command returns one of three statuses:

- `status: success` — all phases complete, artifacts written to disk
- `status: questions` — Phase 0.7 found `resolution: user` questions (only when `--interactive` flag is set). Returns YAML with `questions[]` array. Orchestrator presents them to user, then re-dispatches plan with answers in `$ARGUMENTS`.
- `status: failure` — unrecoverable error (missing spec.md, gate failure, etc.)

**`status: questions` is ONLY valid when `--interactive` is present in orchestrator context.** Without that flag, plan MUST always return `status: success` — auto-resolving all questions.

## Key rules

- Use absolute paths
- ERROR on gate failures
- Phase 0.6 runs only in epic mode (skip when no `## Prior Specs Context` in `$ARGUMENTS`)
- Phase 0.7 auto-resolves all questions unless `--interactive` flag is explicitly set in orchestrator context

<!-- GENERATED FROM CONTRACT — do not edit this block manually.
     Source of truth: .apeekkit/contracts/phase-contracts.yaml → PHASE_PLAN.
     Regenerate via: bash .apeekkit/scripts/bash/generate-spec-stubs.sh
     Manual edits inside this block will be overwritten. -->

## Phase Contract (PHASE_PLAN)

### Consumes

- `{FEATURE_DIR}/spec.md`

### Produces

- `{FEATURE_DIR}/plan.md` — required
- `{FEATURE_DIR}/research.md` — optional
- `{FEATURE_DIR}/data-model.md` — optional
- `{FEATURE_DIR}/contracts/*.md` — optional

### Post-conditions (validated by bash gate)

- **`PlanMdPresent`**: plan.md created and > 500 bytes
- **`PlanHasTechStackSection`**: plan.md contains '## Technical Context' or '## Stack' (tech stack ref)
- **`PlanHasProjectStructure`**: plan.md contains '## Project Structure' (or equivalent)

<!-- /GENERATED FROM CONTRACT -->
