---
description: Execute the implementation plan by processing and executing all tasks defined in tasks.md
handoffs:
  - label: Verify Implementation
    agent: apeekkit.verify
    prompt: Verify all completed tasks
    send: true
  - label: Style UI Components
    agent: apeekkit.implement-ui
    prompt: Apply visual styling to components with [STYLE_TODO] markers
    send: true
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

Write all output documents in English.

Target specs MUST remain in English:

- Constitution (`.apeekkit/memory/constitution.md`)
- Output specs (`specs/**`)

Do **NOT** translate product/service names, technology names, library/framework names, acronyms, or other proper technical terms—keep their original spelling (typically English).

## Pre-Execution Checks

**Check for extension hooks (before implementation)**:

- Check if `.apeekkit/extensions.yml` exists in the project root.
- If it exists, read it and look for entries under the `hooks.before_implement` key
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

1. Run `.apeekkit/scripts/bash/check-prerequisites.sh --json --require-tasks --include-tasks` from repo root and parse FEATURE_DIR and AVAILABLE_DOCS list. All paths must be absolute. For single quotes in args like "I'm Groot", use escape syntax: e.g 'I'\''m Groot' (or double-quote if possible: "I'm Groot").

2. **Check checklists status** (if FEATURE_DIR/checklists/ exists):
   - Scan all checklist files in the checklists/ directory
   - For each checklist, count:
     - Total items: All lines matching `- [ ]` or `- [X]` or `- [x]`
     - Completed items: Lines matching `- [X]` or `- [x]`
     - Incomplete items: Lines matching `- [ ]`
   - Create a status table:

     ```text
     | Checklist | Total | Completed | Incomplete | Status |
     |-----------|-------|-----------|------------|--------|
     | ux.md     | 12    | 12        | 0          | ✓ PASS |
     | test.md   | 8     | 5         | 3          | ✗ FAIL |
     | security.md | 6   | 6         | 0          | ✓ PASS |
     ```

   - Calculate overall status:
     - **PASS**: All checklists have 0 incomplete items
     - **FAIL**: One or more checklists have incomplete items

   - **If any checklist is incomplete**:
     - Display the table with incomplete item counts
     - **STOP** and ask: "Some checklists are incomplete. Do you want to proceed with implementation anyway? (yes/no)"
     - Wait for user response before continuing
     - If user says "no" or "wait" or "stop", halt execution
     - If user says "yes" or "proceed" or "continue", proceed to step 3

   - **If all checklists are complete**:
     - Display the table showing all checklists passed
     - Automatically proceed to step 3

3. Load and analyze the implementation context:
   - **REQUIRED**: Read tasks.md for the complete task list and execution plan
   - **REQUIRED**: Read plan.md for tech stack, architecture, and file structure
   - **IF EXISTS**: Read data-model.md for entities and relationships
   - **IF EXISTS**: Read contracts/ for API specifications and test requirements
   - **IF EXISTS**: Read research.md for technical decisions, constraints, and **impact analysis**
   - **IF EXISTS**: Read quickstart.md for integration scenarios
   - **IF EXISTS**: Read ui/\*.md for UI component specifications (see step 3b)

3a. **Endpoint Reuse Check** (RT-001 root cause):

Before creating any new API endpoint (`router.get/post/put/delete`), check if an equivalent endpoint already exists:

```bash
grep -rn "router\.\(get\|post\|put\|patch\|delete\)" --include="*.ts" --include="*.tsx" {src_dirs}
```

- If an endpoint with similar purpose exists (e.g., `/employees/search`, `/employees` with query params) → **USE IT**, do not create a duplicate
- If shared-research.md mentions existing hooks/services for this data → use those
- If no existing endpoint matches → create new one
- **⛔ NEVER invent endpoint paths** (e.g., `/api/employees/search`) **without verifying** they exist in the codebase. Phantom endpoints = 404 at runtime.

3b. **Behavioral Invariants** (if research.md has `### Behavioral Invariants`):

Load the invariant list (`BI-NNN` items). During implementation:

- Before modifying a file with HIGH/MEDIUM risk invariants, **read the file and its importers first**
- After modifying the file, verify each invariant still holds:
  - Public API signatures unchanged (or callers updated)
  - Side effects (broadcasts, DB writes) still filtered/guarded as before
  - Auth/visibility logic preserved
- For `Verify BI-NNN` tasks: read the modified file + listed importers, confirm the invariant, mark task `[X]`
- If an invariant MUST be broken to implement the feature → document the break and update all callers

3c. **UI Components** (if task creates `.tsx` component):

For UI component tasks, `/apeekkit.implement` generates **structure and logic only**:

- TypeScript interface from ui/\*.md Props Interface table
- State type/enum from ui/\*.md States table
- Event handlers from ui/\*.md Behavior table
- ARIA attributes from ui/\*.md Accessibility section
- Import statements from ui/\*.md Dependencies section

**Fallback (shadcn-pattern) components**:

If a task is marked as "Add [Component] to DS using shadcn pattern" (from `design-system.json → fallback`):

1. Create the component in the DS library path (e.g., `packages/frontend/ui/src/components/`)
2. Follow existing DS patterns: Radix primitive + CVA variants + `cn()` + forwardRef
3. If `fallback.available_components[name].install` exists → run the install command first
4. Export from DS index.ts
5. Apply project tokens from `globals.css` (not shadcn defaults)
6. After creating → the component is used in feature code via `import { Component } from '@library'`

**[STYLE_TODO] Convention**:
Leave markers where visual styling is needed:

```tsx
// [STYLE_TODO] Container: layout, spacing
<div className="">
  {/* [STYLE_TODO] Button: colors, hover, focus */}
  <button type="submit">Submit</button>
</div>
```

Visual styling (colors, spacing, typography) → handled by `/apeekkit.implement-ui`

**DS Token Awareness** (FIX-024):
When writing Tailwind classes for structure/logic (even before implement-ui):

- Prefer semantic tokens (`text-muted-foreground`) over raw hex (`text-[#737373]`)
- Prefer size classes (`text-sm`, `text-base`) over arbitrary (`text-[14px]`, `text-[16px]`)
- NEVER hardcode `font-['FontName']` — if the project defines font-family via CSS variable / tailwind fontFamily.sans, the font is inherited from body automatically
- Read `tailwind.config.*` if unsure which tokens exist

**[DIM_TODO] Convention**:
If `ui/*.md` has `[DIM_TODO]` markers for dimensions not yet extracted from Figma `get_design_context`,
preserve them in code. Do NOT estimate from screenshots:

```tsx
{/* [DIM_TODO] modal width — extract from get_design_context */}
<div className="max-w-[640px]">
```

Dimension values (width, height, padding, gap, border-radius) → handled by `/apeekkit.implement-ui`
using `get_design_context` JSX classNames as primary source.

**[TEXT_TODO] Convention**:
If `ui/*.md` has `[TEXT_TODO]` markers for text content not yet extracted from Figma,
preserve them in code as JSX comments. Do NOT replace with invented text:

```tsx
<h1>{/* [TEXT_TODO] page title — extract from Figma */}</h1>
<EmptyState message={/* [TEXT_TODO] empty state text */""} />
```

Text replacement with actual Figma content → handled by `/apeekkit.implement-ui`

4. **Project Setup Verification**:
   - **REQUIRED**: Create/verify ignore files based on actual project setup:

   **Detection & Creation Logic**:
   - Check if the following command succeeds to determine if the repository is a git repo (create/verify .gitignore if so):

     ```sh
     git rev-parse --git-dir 2>/dev/null
     ```

   - Check if Dockerfile\* exists or Docker in plan.md → create/verify .dockerignore
   - Check if .eslintrc\* exists → create/verify .eslintignore
   - Check if eslint.config.\* exists → ensure the config's `ignores` entries cover required patterns
   - Check if .prettierrc\* exists → create/verify .prettierignore
   - Check if .npmrc or package.json exists → create/verify .npmignore (if publishing)
   - Check if terraform files (\*.tf) exist → create/verify .terraformignore
   - Check if .helmignore needed (helm charts present) → create/verify .helmignore

   **If ignore file already exists**: Verify it contains essential patterns, append missing critical patterns only
   **If ignore file missing**: Create with full pattern set for detected technology

   **Common Patterns by Technology** (from plan.md tech stack):
   - **Node.js/JavaScript/TypeScript**: `node_modules/`, `dist/`, `build/`, `*.log`, `.env*`
   - **Python**: `__pycache__/`, `*.pyc`, `.venv/`, `venv/`, `dist/`, `*.egg-info/`
   - **Java**: `target/`, `*.class`, `*.jar`, `.gradle/`, `build/`
   - **C#/.NET**: `bin/`, `obj/`, `*.user`, `*.suo`, `packages/`
   - **Go**: `*.exe`, `*.test`, `vendor/`, `*.out`
   - **Ruby**: `.bundle/`, `log/`, `tmp/`, `*.gem`, `vendor/bundle/`
   - **PHP**: `vendor/`, `*.log`, `*.cache`, `*.env`
   - **Rust**: `target/`, `debug/`, `release/`, `*.rs.bk`, `*.rlib`, `*.prof*`, `.idea/`, `*.log`, `.env*`
   - **Kotlin**: `build/`, `out/`, `.gradle/`, `.idea/`, `*.class`, `*.jar`, `*.iml`, `*.log`, `.env*`
   - **C++**: `build/`, `bin/`, `obj/`, `out/`, `*.o`, `*.so`, `*.a`, `*.exe`, `*.dll`, `.idea/`, `*.log`, `.env*`
   - **C**: `build/`, `bin/`, `obj/`, `out/`, `*.o`, `*.a`, `*.so`, `*.exe`, `*.dll`, `autom4te.cache/`, `config.status`, `config.log`, `.idea/`, `*.log`, `.env*`
   - **Swift**: `.build/`, `DerivedData/`, `*.swiftpm/`, `Packages/`
   - **R**: `.Rproj.user/`, `.Rhistory`, `.RData`, `.Ruserdata`, `*.Rproj`, `packrat/`, `renv/`
   - **Universal**: `.DS_Store`, `Thumbs.db`, `*.tmp`, `*.swp`, `.vscode/`, `.idea/`

   **Tool-Specific Patterns**:
   - **Docker**: `node_modules/`, `.git/`, `Dockerfile*`, `.dockerignore`, `*.log*`, `.env*`, `coverage/`
   - **ESLint**: `node_modules/`, `dist/`, `build/`, `coverage/`, `*.min.js`
   - **Prettier**: `node_modules/`, `dist/`, `build/`, `coverage/`, `package-lock.json`, `yarn.lock`, `pnpm-lock.yaml`
   - **Terraform**: `.terraform/`, `*.tfstate*`, `*.tfvars`, `.terraform.lock.hcl`
   - **Kubernetes/k8s**: `*.secret.yaml`, `secrets/`, `.kube/`, `kubeconfig*`, `*.key`, `*.crt`

4b. **Mode Detection** (phase-orchestrator vs single-agent):

Count total tasks in tasks.md:

```sh
grep -c "^- \[" "$FEATURE_DIR/tasks.md"
```

→ `taskCount`

**Decision**:

- If `taskCount <= 10` OR `$ARGUMENTS` contains `--single-agent` → **SINGLE-AGENT MODE** (steps 5–10, unchanged behavior)
- If running inside orchestrate (detect: context prompt contains `## Orchestrator Context` or `Current Phase: PHASE_IMPLEMENT`) → **force SINGLE-AGENT MODE** regardless of taskCount. Log: `"Phase-orchestrator disabled (running as sub-agent — no Agent tool available)"`
- If `taskCount > 10` AND not inside orchestrate → **PHASE-ORCHESTRATOR MODE** (steps 5p–9p below)

Log: `"Mode: {single-agent|phase-orchestrator}, {taskCount} tasks"`

> **Why force single-agent inside orchestrate**: Sub-agents do not have access to the Agent tool.
> Phase-orchestrator mode dispatches Agent({...}) calls which silently fail — the sub-agent
> executes everything inline anyway, but the dispatch code wastes context. Single-agent mode
> is explicit about what actually happens.

---

### PHASE-ORCHESTRATOR MODE (steps 5p–9p)

> Activated when taskCount > 10. Dispatches one sub-agent per phase (or sub-phase) with clean context.
> **CRITICAL**: Use the **Agent tool** for dispatch. NEVER use the Skill tool — it hijacks the current context.

5p. **Parse Phases + Split Giant Phases**:

**Phase parsing**:

- Split tasks.md content by `## ` headings
- Recognize phase headings: `## Phase N`, `## Sprint N` (case-insensitive)
- **Skip non-task sections**: headings containing `Dependencies`, `Execution Order`, `Summary`, `Notes`, `Parallel`, `Strategy`, `Format`, `Risk`, `Implementation Strategy`
- For each phase, extract:
  - `phaseName`: the heading text
  - `tasks[]`: all `- [ ]` and `- [X]` lines in that section
  - `taskCount`: number of tasks
  - `checkpoint`: text after `**Checkpoint**:` if present
  - `isBlocker`: true if section contains `⚠️ CRITICAL` or `BLOCKS`
- Log: `"Phase-orchestrator mode: {N} phases, {M} total tasks"`

**Giant phase splitting** (file-domain grouping):

If any phase has **>8 tasks**:

1.  Extract file path from each task description using regex (common patterns: `src/`, `server/`, `shared/`, `tests/`, `packages/`, etc.)
2.  Group tasks by top-level domain prefix:
    - `server/` → backend group
    - `src/` → frontend group
    - `shared/` → shared types group
    - `tests/` → test group
    - Other / no path → "general" group
3.  Each domain group becomes a separate **sub-phase** dispatch unit
4.  Sub-phases are dispatched **sequentially** (shared → server → src → tests → general)
5.  Tasks without extractable path → "general" group, dispatched last
6.  Preserve original task order within each group
7.  If all tasks share the same domain prefix → no split benefit, dispatch as single unit

Log when splitting: `"Phase '{phaseName}' ({taskCount} tasks) → split into {G} domain groups: {group1}({count1}), {group2}({count2}), ..."`

6p. **Phase Dispatch Loop**:

Initialize accumulated context:

```
accumulatedDecisions = []      // append, cap 5000 chars total (drop oldest on overflow)
accumulatedConstraints = ""    // overwrite (latest phase wins)
accumulatedInterfaces = []     // append, deduplicate
accumulatedFilesChanged = []   // append
completedTasksTotal = 0
phaseResults = []
```

For each phase (or sub-phase from giant phase split):

**a. Build context prompt** using the Phase Sub-Agent Context Prompt Template (see below)

**b. Capture start metrics**: `startTime = Date.now()`

**c. Dispatch via Agent tool**:

```
Agent({
  prompt: <built context prompt>,
  description: "implement phase {phaseId}: {shortName}",
  subagent_type: "general-purpose"
})
```

**d. Capture end metrics**: `endTime = Date.now()`, `durationSec = (endTime - startTime) / 1000`

**e. Parse YAML response** from sub-agent. Extract: `status`, `tasks_completed`, `tasks_total`, `files_changed`, `decisions`, `warnings`, `summary`, `context_export`

**f. Accumulate context**:

- `accumulatedDecisions` ← append new decisions (cap total at 5000 chars, drop oldest entries on overflow)
- `accumulatedConstraints` ← overwrite with `context_export.constraints` (latest wins)
- `accumulatedInterfaces` ← append `context_export.interfaces` (deduplicate)
- `accumulatedFilesChanged` ← append `files_changed`
- `completedTasksTotal += tasks_completed`

**g. Write inline journal** to tasks.md below the phase's checkpoint (or at end of phase section):

```
> ✅ Phase {phaseId}: {completed}/{total} tasks, ~{durationSec}s — {first decision or summary}
```

**h. Validate task marks**: Re-read tasks.md, count `[X]` in this phase's section.

- If 0 marked AND status=success → **retry once** with error context: `"Previous attempt reported success but no tasks were marked [X]. You MUST mark completed tasks."`
- If partial (some marked, some not) → log WARNING, batch-mark remaining `[ ]` → `[X]` if the target files exist on disk

**i. Record phaseResult**:

```json
{
  "id": phaseId,
  "name": phaseName,
  "status": "success|failure",
  "tasksCompleted": N,
  "tasksTotal": M,
  "durationSec": D,
  "attempt": 1,
  "filesChanged": [...],
  "decisions": [...],
  "warnings": [...]
}
```

**j. On failure**: Retry once with error context appended to prompt. If retry also fails → **abort** with `status: failure` and summary of what completed.

**k. If phase is a blocker** (`isBlocker = true`) and it failed → abort entire implementation (do not proceed to later phases).

7p. **Write implement-report.json**:

After all phases complete (or on abort), write `{FEATURE_DIR}/implement-report.json`:

```json
{
  "mode": "phase-orchestrator",
  "totalPhases": 9,
  "completedPhases": 9,
  "totalDurationSec": 485,
  "retries": 0,
  "tasksCompleted": 41,
  "tasksTotal": 41,
  "phases": [
    {
      "id": 1,
      "name": "Setup",
      "status": "success",
      "tasksCompleted": 5,
      "tasksTotal": 5,
      "durationSec": 32,
      "attempt": 1,
      "filesChanged": ["server/prisma/schema.prisma"],
      "decisions": ["Added JournalEntry model with CASCADE"],
      "warnings": []
    }
  ]
}
```

8p. **Final Validation**:

- Re-read tasks.md and verify ALL tasks are marked `[X]`
- If any remaining `[ ]` → batch-mark them in a single edit (only if corresponding files exist on disk)
- Log: `"Final: {completedTasksTotal}/{totalTasks} tasks completed across {N} phases"`

8p-test. **Regression Test Gate**:

After all tasks marked [X], run the project test suite to catch regressions in existing code:

1. Detect test runner: check `package.json` for `test` script
2. Run: `npm test -- --run 2>&1 | tail -80` (or equivalent non-interactive command)
3. Parse output: extract pass/fail counts from final summary line
4. **If 0 failures** → log: `"✅ Tests: {passed} passed"`, continue to 8p-bis
5. **If failures > 0**:
   a. Read failing test output to identify root cause
   b. If failure is in code YOU modified or created → **fix it now**, re-run tests
   c. If failure is pre-existing (in code you didn't touch AND test was already failing before your changes) → log WARNING in YAML: `"⚠️ Pre-existing test failure: {test name}"`
   d. Re-run tests after fix. Max 2 fix attempts. If still failing after 2 attempts → log in YAML warnings, continue.
6. Include test pass/fail count in YAML `summary` field

> **Why here, not in orchestrate**: Implement is the only agent that knows what it changed AND can fix regressions in the same context. Orchestrator inline Bash gates are systematically skipped (observed in RUN-055: 29 regressions undetected).

8p-bis. **Prop Completeness Scan (RC-11 mitigation)**:

After all phases complete, scan for the #1 bug pattern: component created with optional props, but parent/container never passes them.

1. **Collect new component files**: from `accumulatedFilesChanged`, filter `.tsx` files that were **created** (not modified) during this run.
2. **For each new component file**:
   a. Extract its props interface — find lines matching `interface.*Props` or `type.*Props`
   b. Find **optional props with falsy defaults**: props ending with `?` whose type is `boolean`, array (`[]`), or nullable. These default to `false`, `[]`, or `undefined` when not passed.
   c. Find all render sites: `grep -rn "{ComponentName}" src/ --include="*.tsx" | grep -v ".test." | grep -v "import"` — filter to lines containing `<{ComponentName}`
   d. For each render site, check: is the optional prop explicitly passed?
3. **If prop NOT passed at any render site**:
   - `WARNING: "RC-11 silent degradation: {Component}.{prop} (default: {falsy}) not passed by {ParentFile}:{line}. Feature may be hidden/empty at runtime."`
   - **Auto-fix if confidence ≥ 80%**: If the data source is obvious from the parent's scope (e.g., `state.characterSheets` for a `characterSheets` prop, or `isGM` for an `aiAvailable` prop), apply the fix and add parent file to `files_changed`.
   - **WARN only if confidence < 80%**: Log the warning, do NOT auto-fix. Include in YAML `warnings[]`.
4. **Skip**: props with non-falsy defaults, callback/handler props (on\*), className, style, children, ref, key.

> **Why this catches RC-11 silent degradation**: When `aiAvailable` defaults to `false`, the AI tab never renders. When `journalEntries` defaults to `[]`, the link picker shows empty lists. Both are valid runtime states — no crash, no type error — but the feature is dead. This scan detects the gap between "component accepts data" and "container actually provides data".

8p-ter. **Log Observations**

While implementing tasks you read many project files. Before returning,
write anything notable you **observed but did NOT fix** (because it wasn't your task)
to `{FEATURE_DIR}/verification/observations.md`.

**Append** a section (do NOT overwrite prior phases' sections):

```markdown
## implement ({date})

- [medium/security] `server/src/commands/alert.ts` — alertUpdateHandler has no sanitization, alertCreateHandler does
- [low/dead_code] `src/components/MobileCanvas.tsx` — MobileCanvasState exported, zero importers
- [info/convention] `src/hooks/useChat.ts` — direct ws.send() bypasses CommandBus pattern
```

Categories: `consistency` | `security` | `dead_code` | `wiring` | `convention` | `performance`
Severity: `info` | `low` | `medium` (never high/critical — those are verify V0XX issues)

Rules:

- **Only log what you SAW** while reading files for tasks — do NOT search for problems
- Max **10 observations** — prioritize medium over low over info
- Do NOT log problems in YOUR changes (verify's job)
- Do NOT log issues already tracked in tasks.md or spec.md
- If no observations — skip this step, do NOT create an empty file/section

9p. **Return JSON** (≤2000 chars, totals only):

```json
{
  "status": "success | failure",
  "artifact": "tasks.md",
  "decisions": ["consolidated from all phases, last 5"],
  "warnings": ["consolidated warnings"],
  "summary": "{N} phases, {completed}/{total} tasks (phase-orchestrator, {duration}s)",
  "context_export": {
    "constraints": "final phase's constraints",
    "interfaces": "accumulated interfaces"
  },
  "implement_report": "implement-report.json"
}
```

The `implement_report` field is a **file reference** — consumers can read the full JSON for per-phase details.

After returning YAML → proceed to step 10 (extension hooks).

---

### Phase Sub-Agent Context Prompt Template

Each sub-agent receives this prompt (filled with actual values):

````markdown
## Phase Implementation Context

- **Feature Dir**: {absoluteFeatureDir}
- **Phase**: {phaseId}/{totalPhases}: {phaseName}
- **Tasks in this phase**: {taskCount}
- **Feature progress**: {completedSoFar}/{totalTasks} tasks done

### Plan Summary

{first ~3000 chars of plan.md}

### Data Model (if applicable)

{first ~2000 chars of data-model.md, or "N/A"}

### Behavioral Invariants (if applicable)

{BI-NNN items relevant to THIS phase's files only, or "None"}

### Previous Phase Decisions

{accumulated decisions, bullet list, most recent last — or "First phase, no prior decisions"}

### Active Constraints

{accumulated constraints — or "None yet"}

### Defined Interfaces

{accumulated interfaces — or "None yet"}

### Files Changed So Far

{list from previous phases — for conflict avoidance, or "None yet"}

## Tasks for This Phase

{literal tasks.md excerpt for this phase only — include all `- [ ]` lines}

## Phase Checkpoint

{checkpoint text from tasks.md, if present — or "Complete all tasks above"}

## Implementation Rules

0. **Prisma Schema Validation (FIX-013)**: Before writing ANY Prisma `include`, `select`, or `where` clause that references a relation field:
   a. `grep` the schema.prisma file for the model name
   b. Read the model definition — list all actual relation fields
   c. If your code uses a field name from spec.md/plan.md (e.g., `employee.manager`) that does NOT exist on the Prisma model — STOP. Check shared-research.md `Business Term → Prisma Path` table for the correct path.
   d. If no mapping exists — grep schema.prisma for the business concept (e.g., grep for "head", "supervisor", "manager") and trace the relation chain.
   e. Common traps: `Employee.manager` (doesn't exist — it's `Employee.department → Department.head`), `Employee.position` as string (it's a relation to Position model).
1. Execute tasks in order. [P] tasks (different files, no deps) can be parallelized.
2. TDD: if test tasks precede implementation tasks, write tests first.
3. Mark completed tasks `[X]` in tasks.md — use BATCH edit (one multi-edit call per phase, not per task).
4. Tasks on same files = sequential.
5. UI component tasks: structure and logic only, leave `[STYLE_TODO]` markers for visual styling.
   - **UI text content**: If `ui/*.md` contains a `### Text Content (from Figma)` table, use those strings VERBATIM for page titles, labels, placeholders, button text, empty states, etc. NEVER invent, paraphrase, shorten, or "improve" UI text. If the table has `[TEXT_TODO]` markers, keep them in code as comments (`{/* [TEXT_TODO] page title */}`) — do NOT substitute guessed text.
   - **⛔ Zero-additions for UI structure**: Do NOT add visual elements that are NOT in `ui/*.md` or `figma-extract/*.md`. Specifically:
     - Do NOT add `border` classes unless the spec/extract explicitly lists border
     - Do NOT add icon components (lucide-react, etc.) unless the spec lists specific icons
     - Do NOT add `shadow` classes unless the spec/extract explicitly lists shadow
     - Do NOT change layout (grid-cols, flex-direction) from what the spec/extract defines
     - Do NOT invent card descriptions or shorten text from spec — use VERBATIM
     - Use `h-[X]` from spec, not `min-h-[X]` (min-h allows content to stretch beyond Figma size)
     - **⛔ Absolute elements — COPY EXACT classes + Z-ORDER**: If `ui/*.md` contains `### Absolute Elements (copy-paste from Figma)` table:
       - Use className strings AS-IS. Do NOT approximate positions.
       - **Preserve Z-Order**: Place elements in DOM in the order specified by Z-Order column (1=first/behind, N=last/front). Or add explicit `z-[N]` classes matching the Z-Order values.
       - Elements with lower Z-Order go BEHIND elements with higher Z-Order. Getting this wrong causes blobs over photos, badges behind text.
       - Add responsive overrides (`max-lg:hidden`, `max-lg:left-0`) after the exact desktop classes.
     - If a section has no `ui/*.md` spec → implement structure from `spec.md` description only, mark `[VISUAL_TODO]`
   - **⛔ Per-section spacing**: If `ui/*.md` or `figma-extract/*.md` contains a `## Section Spacing` block with explicit padding/gap values, use THOSE values. Do NOT use generic `py-16 lg:py-20` across all sections — each section has its own spacing from Figma. If no spacing data available → mark `[SPACING_TODO]` in a comment
   - **⛔ Page Spacing Map**: If `figma-extract/_index.md` contains a `## Page Spacing Map` table, apply inter-section spacing to the `<main>` wrapper or per-section `mt-[X]`. Follow the `Recommendation` line (gap on wrapper vs per-section mt). Do NOT ignore this table — it defines the visual rhythm between sections.
   - **⛔ Asset paths from Asset Mapping**: If `figma-extract/_index.md` contains an `## Asset Mapping` table, use those local file paths for images (`public/images/...`). Do NOT invent image paths or reference files that don't exist. If Asset Mapping is empty or missing → use placeholder `<div>` with descriptive text and `[ASSET_TODO]` comment.
6. Migration tasks: full-sweep grep after explicit changes, mark `[X]` only after sweep confirms zero remaining instances.
7. Log file naming deviations in plan.md: `> Deviation: {spec path} → {actual path} — reason: {convention}`
8. Test Quality: test return values not just side effects, CRUD test symmetry, broadcast target assertions.
9. **Prop wiring sweep (RC-11)**: When creating a NEW component that is rendered by another component (Container/Parent), verify ALL optional props are explicitly passed by the parent. Grep for `<ComponentName` in codebase, check each render site. Optional props with falsy defaults (boolean=false, array=[], nullable=undefined) that are NOT passed create silent degradation — the feature appears to work but data is missing. Wire the data from available sources (context, state, hooks) in the parent.

10. **🚫 HARD PROHIBITIONS (FIX-033 — apply to ALL UI code, not just landing)**

    These were originally landing-only (FIX-028/032) but apply equally to epic/full pipeline UI code whenever `ui/*.md` or `figma-extract/*.md` is available. Violations create the same class of bugs that caused v2 apeek-landing regressions (icons replaced by 2-letter badges, placeholder headers, sections stretched edge-to-edge).
    1. **No abbreviation / initials helpers**: NEVER write `getAbbreviation(name)`, `getInitials(name)`, `name.substring(0,2).toUpperCase()`, or similar fallback that produces a 2-letter text badge in place of a logo/image. If the asset is not on disk → leave `[ASSET_TODO]` marker.
    2. **No invented placeholder text**: NEVER hard-code `"Article Title"`, `"Sample article"`, `"Lorem ipsum..."`, `"Example"` for titles, headings, or card content. Text either comes verbatim from `ui/*.md Text Content` / `figma-extract/*.md` or is marked `[TEXT_TODO]`.
    3. **No synthetic SVG stubs**: NEVER generate inline `<svg>` geometric shapes (circles, rectangles, arrows) to substitute for missing logo files. SVG geometry must come from real asset downloads — if missing, use a real `<img>` fallback or `[ASSET_TODO]` marker.
    4. **No solid-div image placeholders**: NEVER substitute `<div class="bg-[#xxx] aspect-[W/H]">` for a photo/mockup/screenshot position. Either use the real `<img>` / `<Image>` or leave `[ASSET_MISSING: public/images/<section>/<name>.<ext>]` in a JSX comment.
    5. **Container / max-width — MANDATORY**: Every section-level component (pages, page sections, layout shells) MUST either import `@/components/shared/Container` and wrap content in `<Container>…</Container>`, OR use explicit `max-w-[1440px] mx-auto` (or project-specific value from Figma constraints) on the outermost `<div>`. Never leave outermost content as `w-full` without max-width — on viewports >1920px such layouts stretch edge-to-edge and anchor-positioned children break proportions.
    6. **Preserve absolute positions from ui / figma-extract**: If `ui/<Component>.md` or `figma-extract/<Section>.md` contains a `## Positions` table or `(abs, left=N, top=N, w=W)` tuples — reproduce them 1:1 as Tailwind arbitrary classes (`className="absolute left-[Npx] top-[Mpx] w-[Wpx]"`). NEVER collapse per-element coords into a generic `flex-wrap` / `grid` — this loses the designer's intent.

    **Why this matters for epic pipeline**: full/epic mode with Figma (`UI_WITH_FIGMA` route) currently has no automated gate equivalent to `NoInventedFallbacks` / `ContainerComponentUsed` — these prompts are the only safety net.

11. **🚫 HARD PROHIBITIONS (FIX-036 — Tailwind v4 / responsive / empty text)**

    Lessons from v3 landing Playwright audit (apply to full/epic UI code too):

    a. **Tailwind v4 theme utility syntax**: if `globals.css` declares `@theme inline { --font-X: ...; }`, use `font-X` utility class, NOT `font-[var(--font-X)]` arbitrary value. The latter does NOT generate CSS in Tailwind v4 with theme tokens → browser ignores class → wrong font. Check globals.css first.

    b. **Responsive widths for fixed-px siblings**: Figma artboards are usually 1920px. Production viewports are often 1520px (dev default) or 1440px (laptops). If absolute-positioned siblings have fixed widths (e.g., `w-[543px]` + `w-[721px]` + their offsets), they collide when card shrinks below artboard width. Wrap at least one with `w-[min(Npx, calc(100% - <reserved>))]` or `max-w-[...]` so shrinkage is graceful.
    Example CTA collision: card 1760→1360, title `w-[543px]` at `left-[64px]` + form `w-[721px]` at `right-[48px]` overlap by 16px. Fix: `w-[min(543px,calc(100%-721px-48px-64px-32px))]` on title.

    c. **Empty text nodes are forbidden (gate `NonEmptyTextNodes`)**: never set `title=""`, `description=""`, `caption=""` on data objects or JSX. Choose: (i) Figma verbatim text, (ii) `[TEXT_TODO]` comment + distinguishable placeholder ("Example Title 1") that visually renders, (iii) don't render the element at all. Empty string passes `NoInventedFallbacks` but fails `NonEmptyTextNodes`.

## Return Format (MANDATORY)

After completing all tasks, return EXACTLY this JSON block (no other output after it):

```json
{
  "status": "success | failure",
  "tasks_completed": 0,
  "tasks_total": 0,
  "files_changed": ["file1", "file2"],
  "decisions": ["key decision, ≤200 chars"],
  "warnings": ["issue or risk, ≤200 chars"],
  "summary": "1-2 sentences, ≤200 chars",
  "context_export": {
    "constraints": "active constraints for next phase, ≤500 chars",
    "interfaces": "interfaces defined/modified, ≤500 chars"
  }
}
```

---

### SINGLE-AGENT MODE (steps 5–10, original behavior)

> Activated when taskCount ≤ 10 or `--single-agent` flag is present. All tasks executed in a single context.

5. Parse tasks.md structure and extract:
   - **Task phases**: Setup, Tests, Core, Integration, Polish
   - **Task dependencies**: Sequential vs parallel execution rules
   - **Task details**: ID, description, file paths, parallel markers [P]
   - **Execution flow**: Order and dependency requirements

6. Execute implementation following the task plan:
   - **Phase-by-phase execution**: Complete each phase before moving to the next
   - **Respect dependencies**: Run sequential tasks in order, parallel tasks [P] can run together
   - **Execute test tasks**: If tasks.md contains test tasks, they are MANDATORY — do not skip them. Execute test tasks after their corresponding implementation tasks (write code first, then tests that validate it). If tasks.md has no test tasks but constitution requires testing, log WARNING and continue
   - **File-based coordination**: Tasks affecting the same files must run sequentially
   - **Validation checkpoints**: Verify each phase completion before proceeding
   - **Mark completed tasks (BATCH)**: After completing all tasks in a phase (or a batch of parallel [P] tasks), mark them `[X]` in tasks.md using a **single** multi-edit operation. Do NOT edit tasks.md after every individual task — accumulate completions and batch-mark at phase boundaries.
     > ⚠️ CRITICAL: tasks.md is the source of truth for verify. Unmarked tasks = unverified tasks.
     > **Cadence**: mark tasks `[X]` once per phase (or once per parallel batch). One call with N replacements, not N calls with 1 replacement. Track completed task IDs in working memory, then flush to tasks.md at end of phase.
   - **Log file naming deviations**: If creating a file with a different name/path than specified in plan.md, add a note in plan.md: `> Deviation: {spec path} → {actual path} — reason: {convention}`

7. Implementation execution rules:
   - **Setup first**: Initialize project structure, dependencies, configuration
   - **Tests before code**: If you need to write tests for contracts, entities, and integration scenarios
   - **Core development**: Implement models, services, CLI commands, endpoints
   - **Integration work**: Database connections, middleware, logging, external services
   - **Polish and validation**: Unit tests, performance optimization, documentation

   ### Full-Sweep for Migration Tasks

   For batch tasks (marked `[P]`) or tasks with migration keywords (`migration`, `migrate`, `replace`, `rename`, `rename`, `rename`):
   1. **Trigger detection**: Identify migration tasks by:
      - `[P]` marker with multiple files in description (batch task)
      - Keywords: `migration|migrate|replace|rename` in task description

   2. **Execute described changes first**: Perform all explicit replacements/changes described in the task.

   3. **Full-sweep grep**: After completing the described changes, grep each affected file for the migration pattern to find remaining instances:
      - **Error code migration**: Search for hardcoded message strings in error handlers
      - **CSS migration**: Search for `style=` or inline style objects in `.tsx`/`.ts` files
      - **Import migration**: Search for old import paths being replaced
      - Pattern is determined from the task context and migration type

   4. **Replace remaining instances**: If the sweep finds additional instances matching the migration pattern that were not explicitly listed in the task, replace them using the same transformation logic.

   5. **Mark complete only after sweep**: Set task to `[X]` only after the full-sweep confirms zero remaining instances of the migration pattern in affected files.

8. Progress tracking and error handling:
   - Report progress after each completed task
   - Halt execution if any non-parallel task fails
   - For parallel tasks [P], continue with successful tasks, report failed ones
   - Provide clear error messages with context for debugging
   - Suggest next steps if implementation cannot proceed
   - **IMPORTANT** Verify ALL completed tasks are marked `[X]` in tasks.md. If any were missed during phase-end batch marking, batch-mark remaining `[ ]` → `[X]` in a single edit now.

8b. **Regression Test Gate** (same as 8p-test in phase-orchestrator mode):

After all tasks complete, run the project test suite:

1. Run: `npm test -- --run 2>&1 | tail -80` (or equivalent)
2. **If 0 failures** → log: `"✅ Tests: {passed} passed"`
3. **If failures > 0** → read output, fix if caused by your changes (max 2 attempts), log pre-existing failures as warnings
4. Include test pass/fail count in final summary

5. Completion validation:
   - Verify all required tasks are completed
   - Check that implemented features match the original specification
   - Confirm the implementation follows the technical plan
   - Report final status with summary of completed work

9b. **Prop Completeness Scan (RC-11 mitigation)**: Same as step 8p-bis in phase-orchestrator mode. For each new `.tsx` component created during implementation: extract optional props with falsy defaults → grep all render sites → verify props are explicitly passed. Log WARNING for missing props, auto-fix if data source is obvious. This catches "component created but parent doesn't wire data" — the #1 bug pattern (67% of all bugs in cross-run analysis).

Note: This command assumes a complete task breakdown exists in tasks.md. If tasks are incomplete or missing, suggest running `/apeekkit.tasks` first to regenerate the task list.

10. **Check for extension hooks**: After completion validation, check if `.apeekkit/extensions.yml` exists in the project root.
    - If it exists, read it and look for entries under the `hooks.after_implement` key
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

<!-- GENERATED FROM CONTRACT — do not edit this block manually.
     Source of truth: .apeekkit/contracts/phase-contracts.yaml → PHASE_IMPLEMENT.
     Regenerate via: bash .apeekkit/scripts/bash/generate-spec-stubs.sh
     Manual edits inside this block will be overwritten. -->

## Phase Contract (PHASE_IMPLEMENT)

### Consumes

- `{FEATURE_DIR}/tasks.md`
- `{FEATURE_DIR}/ui/*.md`
- `{FEATURE_DIR}/plan.md`

### Produces

- `src/components/sections/*.tsx` — cardinality: 1..n

### Post-conditions (validated by bash gate)

- **`StubsForEveryUITask`**: each [UI] task has a corresponding component file on disk
- **`StubsHaveStyleTodoMarkers`**: stubs contain [STYLE_TODO] or [ASSET_TODO] (not yet styled)

<!-- /GENERATED FROM CONTRACT -->
````
