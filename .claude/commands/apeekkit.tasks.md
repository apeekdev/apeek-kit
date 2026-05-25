---
description: Generate an actionable, dependency-ordered tasks.md for the feature based on available design artifacts.
handoffs:
  - label: Implement Project
    agent: apeekkit.implement
    prompt: Start the implementation in phases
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

If `--input` files are present, they become the main source for task context. The positional text in `$ARGUMENTS` serves as a brief label/supplement.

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

## Pre-Execution Checks

**Check for extension hooks (before tasks generation)**:

- Check if `.apeekkit/extensions.yml` exists in the project root.
- If it exists, read it and look for entries under the `hooks.before_tasks` key
- If the YAML cannot be parsed or is invalid, skip hook checking silently and continue normally
- Filter to only hooks where `enabled: true`
- For each remaining hook, do **not** attempt to interpret or evaluate hook `condition` expressions:
  - If the hook has no `condition` field, or it is null/empty, treat the hook as executable
  - If the hook defines a non-empty `condition`, skip the hook and leave condition evaluation to the HookExecutor implementation
- For each executable hook, output the following based on its `optional` flag:
  - **Optional hook** (`optional: true`):

    ```
    ## Extension Hooks

    **Optional Pre-Hook**: {extension}
    Command: `/{command}`
    Description: {description}

    Prompt: {prompt}
    To execute: `/{command}`
    ```

  - **Mandatory hook** (`optional: false`):

    ```
    ## Extension Hooks

    **Automatic Pre-Hook**: {extension}
    Executing: `/{command}`
    EXECUTE_COMMAND: {command}

    Wait for the result of the hook command before proceeding to the Outline.
    ```

- If no hooks are registered or `.apeekkit/extensions.yml` does not exist, skip silently

## Outline

1. **Setup**: Run `.apeekkit/scripts/bash/check-prerequisites.sh --json` from repo root and parse FEATURE_DIR and AVAILABLE_DOCS list. All paths must be absolute. For single quotes in args like "I'm Groot", use escape syntax: e.g 'I'\''m Groot' (or double-quote if possible: "I'm Groot").

2. **Load design documents**: Read from FEATURE_DIR:
   - **Required**: plan.md (tech stack, libraries, structure), spec.md (user stories with priorities)
   - **Optional**: data-model.md (entities), contracts/ (interface contracts), research.md (decisions), quickstart.md (test scenarios)
   - **Optional**: ui/\*.md (UI component specifications) — see step 2b
   - Note: Not all projects have all documents. Generate tasks based on what's available.

   **If ui/ directory does NOT exist** and spec.md contains UI-related User Stories:
   - **SUGGEST**: "UI specs not found. Run `/apeekkit.ui` with Figma URLs to create component specifications before generating tasks."
   - Continue without UI tasks if user chooses to proceed.

2b. **Load UI specifications** (if FEATURE_DIR/ui/ exists):

a. **Validate UI specs first**: - Run `.apeekkit/scripts/bash/validate-ui-specs.sh --ui-dir FEATURE_DIR/ui --strict` - If validation fails (has [TODO] markers in strict mode): - **WARN**: "UI specs incomplete. Run human review first." - Ask user: "Generate tasks anyway? UI tasks will have [INCOMPLETE] marker. (yes/no)" - If "no", halt and suggest completing UI specs first

b. **Read all UI component specs** (excluding \_index.md): - For each `ui/*.md` file, extract: - **Component name** from `# UI Component: [NAME]` - **Type** (Atom/Molecule/Organism) from `**Type**:` - **User Story** reference from `**User Story**:` - **Dependencies** from Dependencies section

c. **Generate UI tasks for each component**:

````text
For each UI component from ui/\*.md:

      1. If Type = "Atom" (simple template):
         - [ ] TXXX [P] [USY] Create ComponentName in {path from plan.md}/ComponentName.tsx
         - [ ] TXXX [P] [USY] Add ComponentName tests in {path}/ComponentName.test.tsx

      2. If Type = "Molecule" or "Organism" (full template):
         - [ ] TXXX [P] [USY] Create ComponentName in {path}/ComponentName.tsx
         - [ ] TXXX [USY] Implement ComponentName states (list from States table)
         - [ ] TXXX [USY] Add ComponentName event handlers (from Behavior table)
         - [ ] TXXX [USY] Add ComponentName accessibility (from Accessibility section)
         - [ ] TXXX [P] [USY] Add ComponentName tests in {path}/ComponentName.test.tsx
      ```

d. **Group UI tasks by User Story** in the appropriate phase: - Match component's User Story reference to spec.md stories - Place tasks in that story's phase - If no User Story reference → place in "UI Components" sub-phase

e. **Generate [UI] styling tasks** for non-Atom components: - Run `.apeekkit/scripts/bash/detect-ui-tasks.sh --ui-dir "$FEATURE_DIR/ui" --json` - For each returned component, create a styling task:
`- [ ] TXXX [P] [USY] [UI] Style {ComponentName} in {path/to/Component.tsx}` - [UI] tasks come AFTER the corresponding create task - [UI] tasks are parallelizable [P] if they don't share dependencies

3. **Execute task generation workflow**:
   - Load plan.md and extract tech stack, libraries, project structure
   - Load spec.md and extract user stories with their priorities (P1, P2, P3, etc.)
   - If data-model.md exists: Extract entities and map to user stories
   - If contracts/ exists: Map interface contracts to user stories
     **Contract enrichment**: For each contract endpoint, extract and embed in task descriptions:
     - Auth requirement: `[auth: {role}]` or `[auth: none]`
     - Expected response code: `[response: {code}]`
     - Response shape summary: `[shape: {field1, field2, ...}]`
     Example enriched task:
     ```
     - [ ] T015 [P] [US2] Implement POST /api/alerts in server/src/commands/alert.ts [auth: gm] [response: 201] [shape: {id, type, triggeredAt}]
     ```
     This ensures implement has contract details inline, preventing contract fidelity gaps (RC-13).
   - If research.md exists: Extract decisions for setup tasks
   - If research.md contains `## Impact Analysis`: Extract behavioral invariants (see step 3b)
   - If ui/\*.md exists: Generate UI component tasks (from step 2b)
   - Generate tasks organized by user story (see Task Generation Rules below)
   - Generate dependency graph showing user story completion order
   - Create parallel execution examples per user story
   - Validate task completeness (each user story has all needed tasks, independently testable)

3b. **Behavioral invariant guard tasks** (if research.md has `### Behavioral Invariants`):

   For each `BI-NNN` invariant with risk `high` or `medium`:
   - Generate a **verification task** in the same phase as the story that modifies the file:
     ```
     - [ ] TXXX [USY] Verify BI-NNN: {invariant description} after changes to {file}
     ```
   - These tasks come AFTER the implementation task that modifies the file
   - They instruct implement to: read the modified file + its importers, confirm the invariant still holds
   - `low` risk invariants: no explicit task, but listed in the `## Behavioral Invariants` section of tasks.md for implement to reference

3c. **Wire tasks for cross-spec interfaces** (CRITICAL — prevents "code exists but doesn't work"):

   If this spec is part of an epic (detected via `## Epic Context` in orchestrator prompt or `epic.md` in parent dir):
   1. Read `epic.md` → check `## Integration Contracts` section
   2. For each contract where THIS spec is the **owner**:
      - Generate an explicit **wire task** with the target file and function:
        ```
        - [ ] TXXX [USY] Wire {interface} to {target file}: {specific modification description}
        ```
      - Example: `- [ ] T010 [US2] Wire SelectionContext to CanvasArea.tsx: update handleTokenClick, handleNoteClick, handleDrawingClick to call selectionCtx.select({ type, id, pageId })`
      - Wire tasks are NOT optional — they are the highest priority tasks in the spec
      - Place wire tasks in the phase where the interface is first used (not in Polish)
   3. For contexts/hooks that register shortcuts or callbacks:
      - Registration MUST be in centralized hooks (e.g., useAppShortcuts), NOT inside the component that consumes the shortcut
      - Anti-pattern: shortcut registered inside component that only renders when shortcut already fired (circular dep / deadlock)
   4. If no `## Integration Contracts` → skip silently

3d. **NFR Processing** (if spec.md has Non-Functional Requirements):

   1. **Parse NFRs**: Scan `{FEATURE_DIR}/spec.md` for patterns:
      - `**NFR-XXX**:` (bold format, e.g., `**NFR-001**: Response time < 200ms`)
      - Section header `## Non-Functional Requirements`
   2. **For each NFR found**:
      - Extract ID, description, category (performance, security, accessibility, etc.)
      - Generate corresponding `[NFR]` verification task:
        ```
        - [ ] TXXX [P] [NFR] Verify NFR-{ID}: {description} in {affected_files}
        ```
      - Place NFR tasks in the **Final Phase** (Polish & Cross-Cutting Concerns)
      - NFR tasks are parallelizable `[P]` if they target different files
   3. **Gate check**: After tasks.md generation (step 4):
      - Count `NFR-XXX` in spec.md → `nfrSpecCount`
      - Count `[NFR]` tasks in tasks.md → `nfrTaskCount`
      - If `nfrSpecCount > 0` AND `nfrTaskCount == 0` → WARN:
        `"⚠️ spec.md has {nfrSpecCount} NFR requirements but tasks.md has 0 [NFR] tasks. NFR requirements may be lost during implementation."`
   4. If no NFRs found → skip silently

4. **Generate tasks.md**: Use `.apeekkit/templates/tasks-template.md` as structure, fill with:
   - Correct feature name from plan.md
   - Phase 1: Setup tasks (project initialization)
   - Phase 2: Foundational tasks (blocking prerequisites for all user stories)
   - Phase 3+: One phase per user story (in priority order from spec.md)
   - Each phase includes: story goal, independent test criteria, tests (if requested), implementation tasks
   - Final Phase: Polish & cross-cutting concerns
   - All tasks must follow the strict checklist format (see Task Generation Rules below)
   - Clear file paths for each task
   - Dependencies section showing story completion order
   - Parallel execution examples per story
   - Implementation strategy section (MVP first, incremental delivery)

4b. **Sub-spec task limit validation** (epic mode):

   After generating tasks.md, validate task count for epic sub-specs:

   1. Count total tasks: `grep -c "^- \[" {featureDir}/tasks.md` → `taskCount`

   2. **Hard limit check** (epic sub-spec mode only):
      - Epic sub-spec is detected via `## Epic Context` section in the orchestrator prompt
      - If `taskCount > 16` → **STOP**:
        ```
        ⛔ Task limit exceeded: {taskCount} tasks (limit: 16 per sub-spec).
        Recommendation: re-decompose this sub-spec into smaller units.
        ```
        Set status: failure in YAML response. Do NOT proceed to implementation.
      - If `taskCount > 12` → WARNING:
        `"⚠️ {taskCount} tasks approaching sub-spec limit (16). Consider batching similar tasks."`

   3. **Aggressive batching**: Scan for groups of >5 tasks with same-pattern descriptions (beyond Over-Decomposition Guard from step 4). For each qualifying group → batch into single task:
      ```
      - [ ] TXXX [P] [USY] {Operation} ({file1, ..., fileN}) — {N} files, ~{M} lines
      ```
      Re-count after batching.

   4. **Single-spec mode**: No hard limit (existing soft limit 30 from Over-Decomposition Guard still applies).

5. **Report**: Output path to generated tasks.md and summary:
   - Total task count
   - Task count per user story
   - Parallel opportunities identified
   - Independent test criteria for each story
   - Suggested MVP scope (typically just User Story 1)
   - Format validation: Confirm ALL tasks follow the checklist format (checkbox, ID, labels, file paths)

6. **Check for extension hooks**: After tasks.md is generated, check if `.apeekkit/extensions.yml` exists in the project root.
   - If it exists, read it and look for entries under the `hooks.after_tasks` key
   - If the YAML cannot be parsed or is invalid, skip hook checking silently and continue normally
   - Filter to only hooks where `enabled: true`
   - For each remaining hook, do **not** attempt to interpret or evaluate hook `condition` expressions:
     - If the hook has no `condition` field, or it is null/empty, treat the hook as executable
     - If the hook defines a non-empty `condition`, skip the hook and leave condition evaluation to the HookExecutor implementation
   - For each executable hook, output the following based on its `optional` flag:
     - **Optional hook** (`optional: true`):
       ```
       ## Extension Hooks

       **Optional Hook**: {extension}
       Command: `/{command}`
       Description: {description}

       Prompt: {prompt}
       To execute: `/{command}`
       ```
     - **Mandatory hook** (`optional: false`):
       ```
       ## Extension Hooks

       **Automatic Hook**: {extension}
       Executing: `/{command}`
       EXECUTE_COMMAND: {command}
       ```
   - If no hooks are registered or `.apeekkit/extensions.yml` does not exist, skip silently

Context for task generation: $ARGUMENTS

The tasks.md should be immediately executable - each task must be specific enough that an LLM can complete it without additional context.

## Bootstrap Rule (001-* features)

When the feature branch has a `001-*` prefix, load and apply the Bootstrap Rule from the constitution ("Bootstrap Rule (001-* features)" section). Activate automatically by branch/directory name without user prompt. Enrich the task list with scaffolding and infrastructure tasks derived from the constitution's tech stack and principles as needed.

## Task Generation Rules

**CRITICAL**: Tasks MUST be organized by user story to enable independent implementation and testing.

**Tests are MANDATORY** when the project constitution defines testing standards (Section II: Testing Standards). If constitution has no testing section or is absent → tests are optional.

**Test task generation from plan.md Test Strategy (FIX-027)**:
1. Read plan.md `## Test Strategy` section. If present:
   - For each row in `### Unit Tests` table → generate ONE test task per service file in the user story that implements it. Use markers: `[TEST:Tnnn][FR:FR-NNN]` where Tnnn = implementation task ID, FR-NNN = spec FR refs from plan table.
   - For each row in `### Integration Tests` table → generate integration test task in the user story whose phase matches "Completes In Phase" column. Mark: `[TEST:Tnnn,Tmmm][FR:FR-NNN]` referencing ALL implementation tasks in the journey.
   - For each row in `### Safety Tests` table → generate safety test task in the relevant user story.
2. If plan.md has no Test Strategy but constitution requires tests:
   - Fallback: generate test tasks for hooks, services, utils, key UI components.
   - Log in tasks.md header: "⚠️ Plan Test Strategy missing — generating test tasks from constitution requirements"
3. **ONE test task per service file. NEVER combine multiple services in one test task.**

### Checklist Format (REQUIRED)

Every task MUST strictly follow this format:

```text
- [ ] [TaskID] [P?] [Story?] Description with file path
```

**Format Components**:

1. **Checkbox**: ALWAYS start with `- [ ]` (markdown checkbox)
2. **Task ID**: Sequential number (T001, T002, T003...) in execution order
3. **[P] marker**: Include ONLY if task is parallelizable (different files, no dependencies on incomplete tasks)
4. **[UI] marker**: Include for styling tasks (component created, needs visual styling per Figma)
5. **[Story] label**: REQUIRED for user story phase tasks only
   - Format: [US1], [US2], [US3], etc. (maps to user stories from spec.md)
   - Setup phase: NO story label
   - Foundational phase: NO story label
   - User Story phases: MUST have story label
   - Polish phase: NO story label
6. **Description**: Clear action with exact file path

**Examples**:

- ✅ CORRECT: `- [ ] T001 Create project structure per implementation plan`
- ✅ CORRECT: `- [ ] T005 [P] Implement authentication middleware in src/middleware/auth.py`
- ✅ CORRECT: `- [ ] T012 [P] [US1] Create User model in src/models/user.py`
- ✅ CORRECT: `- [ ] T014 [US1] Implement UserService in src/services/user_service.py`
- ✅ CORRECT: `- [ ] T020 [P] [US1] [UI] Style LoginForm in src/components/auth/LoginForm.tsx`
- ❌ WRONG: `- [ ] Create User model` (missing ID and Story label)
- ❌ WRONG: `T001 [US1] Create model` (missing checkbox)
- ❌ WRONG: `- [ ] [US1] Create User model` (missing Task ID)
- ❌ WRONG: `- [ ] T001 [US1] Create model` (missing file path)

### Task Organization

1. **From User Stories (spec.md)** - PRIMARY ORGANIZATION:
   - Each user story (P1, P2, P3...) gets its own phase
   - Map all related components to their story:
     - Models needed for that story
     - Services needed for that story
     - Interfaces/UI needed for that story
     - If tests requested: Tests specific to that story
   - Mark story dependencies (most stories should be independent)

2. **From Contracts**:
   - Map each interface contract → to the user story it serves
   - If tests requested: Each interface contract → contract test task [P] before implementation in that story's phase

3. **From Data Model**:
   - Map each entity to the user story(ies) that need it
   - If entity serves multiple stories: Put in earliest story or Setup phase
   - Relationships → service layer tasks in appropriate story phase

4. **From Setup/Infrastructure**:
   - Shared infrastructure → Setup phase (Phase 1)
   - Foundational/blocking tasks → Foundational phase (Phase 2)
   - Story-specific setup → within that story's phase

### Phase Structure

- **Phase 1**: Setup (project initialization)
- **Phase 2**: Foundational (blocking prerequisites - MUST complete before user stories)
- **Phase 3+**: User Stories in priority order (P1, P2, P3...)
  - Within each story: Tests (if requested) → Models → Services → Endpoints → Integration
  - Each phase should be a complete, independently testable increment
- **Final Phase**: Polish & Cross-Cutting Concerns

### Log Observations

After generating tasks, write any structural concerns to `{FEATURE_DIR}/verification/observations.md`.

**Create or append** a section:

```markdown
## tasks ({date})

- [medium/scope] FR-015 from spec.md not covered by any generated task
- [low/wiring] T012 modifies shared TokenProps but no companion wire task for consumers
```

Categories: `scope` | `consistency` | `wiring`
Severity: `info` | `low` | `medium`

Rules:
- Max **5 observations**
- Cross-check: extract all FR-XXX/NFR-XXX from spec.md, flag any without ≥1 covering task
- If no observations — skip, do NOT create an empty file/section

### Over-Decomposition Guard

After generating the full task list, apply this guard to prevent excessive decomposition:

1. **Scan for similar tasks**: Identify groups of 4+ tasks whose descriptions match at 80%+ after normalization (remove file names, numeric estimates, and path segments).

2. **Batch merge**: For each qualifying group, merge into a single batch task with format:
   ```
   - [ ] TXXX [P] [USY] {Operation} ({file1, file2, ...}) — {N} files, ~{M} lines
   ```
   Example: `- [ ] T045 [P] [US3] Replace hardcoded strings with i18n keys (UserForm.tsx, ProfileCard.tsx, SettingsPanel.tsx, AccountPage.tsx) — 4 files, ~120 lines`

3. **Do NOT merge** tasks with custom logic — tasks containing unique instructions such as "with dynamic imports", "with custom validation", "with special handling for X", or other task-specific implementation notes that differ from the group pattern.

4. **Post-merge validation**: After grouping, total task count MUST be ≤ 30. If still > 30, apply more aggressive batching (threshold 3+ similar tasks). If still > 30 after aggressive batching, log WARNING and continue.

   **Epic mode override**: In epic sub-spec mode, the hard limit is **16 tasks** (see step 4b above). The 30-task limit here applies only to single-spec mode.
````

<!-- GENERATED FROM CONTRACT — do not edit this block manually.
     Source of truth: .apeekkit/contracts/phase-contracts.yaml → PHASE_TASKS.
     Regenerate via: bash .apeekkit/scripts/bash/generate-spec-stubs.sh
     Manual edits inside this block will be overwritten. -->

## Phase Contract (PHASE_TASKS)

### Consumes

- `{FEATURE_DIR}/plan.md`
- `{FEATURE_DIR}/spec.md`
- `{FEATURE_DIR}/ui/*.md` — optional
- `{FEATURE_DIR}/data-model.md` — optional
- `{FEATURE_DIR}/contracts/*.md` — optional

### Produces

- `{FEATURE_DIR}/tasks.md` — required

### Post-conditions (validated by bash gate)

- **`TasksMdPresent`**: tasks.md created and > 500 bytes
- **`TasksMdValidFormat`**: tasks.md contains minimum 5 tasks `- [ ] TNNN`
- **`TasksReferToUserStories`**: tasks are marked with [USn] marker (sorted by user stories)

<!-- /GENERATED FROM CONTRACT -->
