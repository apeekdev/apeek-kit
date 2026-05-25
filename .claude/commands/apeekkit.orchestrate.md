---
description: Chat Orchestrator — automatically run the full apeek-kit pipeline (specify → verify) inside a Claude Code session, with question router, fix cycle, and orchestration journal. Epic mode adds shared pre-research and batch specify. Alternative flow: Headless Orchestrator (`bash .apeekkit/scripts/bash/orchestrate-headless.sh`) — deterministic, terminal-driven, blocking gates.
handoffs: []
---

## User Input

```text
$ARGUMENTS
```

The first positional argument is the **feature description** (e.g., `"Add JWT authentication"`).

**Supported flags:**

- `--resume` — Resume an interrupted pipeline run from orchestration.md state
- `--from PHASE` — Start from a specific phase (e.g., `--from PHASE_PLAN`)
- `--dry-run` — Show planned pipeline without executing
- `--single` — Force single-spec mode (skip decompose). Use for small features (≤15 tasks expected)
- `--specs N` — Decompose into exactly N specs (N ∈ [2, 5])
- `--input <file>` — Attach input file(s) as primary source for PHASE_INTAKE (may appear multiple times). Files are forwarded to `apeekkit.intake` as `--input` args and serve as the primary feature description / gigaspec / customer brief. The positional text becomes a supplementary label. Also forwarded to downstream agents (`apeekkit.specify`, `apeekkit.plan`, `apeekkit.tasks`) per FR-012.
- `--interactive` — Enable interactive question rounds in PHASE_PLAN (Phase 0.7). Without this flag, plan auto-resolves all questions autonomously. With this flag, plan may pause to present `resolution: user` questions as a batch before proceeding to design.
- `--metrics` — **DEPRECATED, now default-on.** Per-phase token & duration tracking is enabled automatically for all runs. This flag is retained for backwards compatibility but has no effect. See Step 5c-metrics and Step 11 Metrics Report for details.
- `--no-metrics` — Explicitly disable metrics capture (escape hatch for minimal-overhead runs; NOT recommended — metrics are cheap and power anomaly detection)

> **Default mode is epic.** The orchestrator always runs decompose first. If the feature is too small for decomposition, decompose auto-downgrades to single-spec mode (returns 1 spec). Use `--single` to skip decompose overhead for trivially small features.

## Language

All **produced project documentation** (new files you create or updates you write into markdown docs) MUST be written in **English**.

Source operational artifacts MUST remain in English:

- Commands (`.claude/commands/**`)
- Memory (`.apeekkit/memory/**`)
- Document templates (`.apeekkit/templates/**`)

Do **NOT** translate product/service names, technology names, library/framework names, acronyms, or other proper technical terms—keep their original spelling (typically English).

## Implementation: `runSubagent()` = Agent tool

**CRITICAL**: Every `runSubagent()` call in this document MUST be implemented using the **Agent tool** (subagent subprocess), NEVER the Skill tool.

- **Agent tool** runs a subprocess → returns result → orchestrator continues automatically.
- **Skill tool** hijacks conversation context → orchestrator LOSES CONTROL and STOPS. This is a BUG.

```
// CORRECT — Agent tool:
Agent({ prompt: contextPrompt, description: "PHASE_PLAN apeekkit.plan" })

// WRONG — Skill tool:
Skill({ skill: "apeekkit.plan" })  // ← NEVER DO THIS — causes orchestrator to stop
```

The sub-agent's prompt MUST include the full context prompt (from 5b) and the Return Format (JSON block). The Agent returns the JSON response, and the orchestrator parses it and continues.

## Context Discipline (CRITICAL)

The orchestrator runs long epic pipelines (5 specs × 6+ phases). Context overflow mid-epic is a recurring failure mode. Follow these rules:

1. **NEVER `Read` full artifact files** (spec.md, plan.md, tasks.md, data-model.md, epic.md). Always use `Read` with `limit` parameter matching Artifact Cache limits from 5b:
   - spec.md → `limit: 120` (~5000 chars)
   - plan.md → `limit: 100` (~4000 chars)
   - data-model.md → `limit: 75` (~3000 chars)
   - Total Artifact Cache ≤ 15000 chars

2. **On `--resume`**: rely on orchestration state JSON block for phase tracking and decisions — do NOT re-read artifact files "to understand the situation." The JSON state + `accumulatedContext` IS the orchestrator's memory.

3. **For specific checks** (route detection, marker scanning, task counting) use `Grep` or `Bash` — NOT full file reads.

4. **Subagents read their own ARTIFACT files.** The Agent tool runs in an isolated subprocess. Pass **artifact file paths** (spec.md, plan.md, tasks.md, research.md, data-model.md) in the context prompt; the subagent will `Read` them in its own context window.

> ⛔ **EXCEPTION — command files are NOT artifact files.** `.claude/commands/apeekkit.{agent}.md` files MUST be read by the orchestrator, stripped of frontmatter, and **injected as text** into the context prompt (see 5b-bis). NEVER pass a command file path for the subagent to read — this is degraded mode and a known recurring failure (observed in runs 040, where PHASE_TASKS and PHASE_IMPLEMENT received path-only prompts, missing critical execution logic like phase-orchestrator mode and behavioral invariants).
>
> **Rule of thumb**: artifact files = pass paths (variable, project-specific). Command files = inject content (fixed, apeek-kit instructions).

> **Why**: In observed runs, reading full artifacts consumed ~50K chars of orchestrator context per spec. With 5 specs this caused context overflow and repeated `--resume` interruptions. The 15K Artifact Cache limit in 5b exists precisely to prevent this.

## Outline

### Step 1 — Bootstrap

1. **Check for existing feature**:
   Run `.apeekkit/scripts/bash/check-prerequisites.sh --json 2>&1`
   - If exit code 0 → FEATURE_DIR exists, skip to Step 2
   - If exit code non-0 → feature needs to be created

2. **Create feature via specify sub-agent** (FR-011):

   ```
   runSubagent("apeekkit.specify", {
     prompt: buildContextPrompt({
       task: "Create feature specification from description: {$ARGUMENTS}",
       featureName: "{extracted name}",
       route: "UNKNOWN",
       previousSteps: [],
       suppressHandoffs: true
     })
   })
   ```

3. **Re-check prerequisites**:
   Run `.apeekkit/scripts/bash/check-prerequisites.sh --json` again.
   If still failing → abort: "Failed to create feature. Run /apeekkit.specify manually."

4. Parse FEATURE_DIR from output. All paths must be absolute.

### Step 2 — Initialize Orchestration Journal

1. **Check for existing orchestration.md** in FEATURE_DIR:
   - If exists → parse JSON state block (regex: `<!--\s*ORCHESTRATION_STATE\s*\n([\s\S]*?)\n-->`)
   - Extract `currentPhase`, `completedSteps`, `route`, `failCount`, `issueCount`
   - This is the **primary source of truth** (R-004)

2. **If no orchestration.md** → create from template:
   - Read `.apeekkit/templates/orchestration-template.md`
   - Replace placeholders: `[FEATURE_NAME]`, `[FEATURE_ID]`, `[BRANCH_NAME]`, `[ISO8601_TIMESTAMP]`
   - Write to `FEATURE_DIR/orchestration.md`
   - Initialize state: `currentPhase: "PHASE_SPECIFY"`, empty completedSteps

**2b. Capture apeekKitVersion**:

- Determine the apeek-kit root directory (the directory containing `.claude/commands/apeekkit.orchestrate.md`)
- Run: `git -C {apeek-kit-root} rev-parse --short HEAD`
- If successful → store result as `apeekKitVersion` in the orchestration.md JSON state block
- If not a git repo or git command fails → set `apeekKitVersion` to `"unknown (no git)"`

**2c. Drift Detection**:

- Verify `.claude/commands/` directory contains all expected apeekkit command files
  - If any expected command file missing → log WARNING

**2d. Create .apeek-kit-version file**:

- At pipeline start, create `FEATURE_DIR/.apeek-kit-version` with the following content:
  ```
  apeek-kit-sha: {apeekKitVersion}
  branch: {current git branch name}
  started: {ISO8601 timestamp}
  ```
- If file already exists (resume scenario) → do not overwrite

### Step 3 — Route Detection (FR-004, US3)

1. **If route already in state** (from orchestration.md) → use it

2. **If spec.md exists, detect route** (multi-signal heuristic):
   - Read spec.md content

   **2a. Canonical UI nouns** (component-style vocabulary — case-insensitive):
   `form`, `page`, `modal`, `component`, `screen`, `UI`, `interface`, `button`, `menu`, `panel`, `sidebar`, `toolbar`, `dashboard`, `tab`, `dialog`, `widget`, `toast`, `popup`, `dropdown`, `slider`, `checkbox`, `radio`

   **2b. User-action/visibility verbs** (journey-style vocabulary — case-insensitive):
   `sees`, `displays`, `shows`, `appears`, `renders`, `clicks`, `selects`, `enters`, `opens`, `closes`, `toggles`, `drags`, `receives notification`, `sees status`, `sees warning`, `in UI`, `in interface`, `in panel`, `in settings`, `in modal`, `on screen`

   **2c. FR-level scan** — grep spec.md for Functional Requirements containing visibility verbs:
   Pattern: `FR-\d+.*\b(MUST|CAN|SHOULD).*\b(show|display|render|see|view)\b`
   OR: `\bGM (sees|gets|clicks|selects|maps)\b`
   OR: `\buser (sees|clicks|selects|enters)\b`

   **2d. Figma detection** (URL OR structured format):
   - URL regex: `figma\.com/(design|file|board|make)/`
   - Structured: `## Figma` section heading in spec.md
   - Structured: `fileKey:` field in spec.md
   - Structured: table with `node-id` column
     Any of these → Figma = yes

   **Decision** (first match wins, in priority order):
   - **UI keywords (2a OR 2b) found + Figma URL → `UI_WITH_FIGMA`**
   - **UI keywords (2a OR 2b) found, no Figma → `UI_NO_FIGMA`**
   - **FR-scan (2c) matches ≥1 FR with visibility verb → `UI_NO_FIGMA`** (override: even without explicit keywords)
   - **Tie-breaker for ambiguous specs** (1-2 weak signals, mixed backend/UI phrases): default to `UI_NO_FIGMA`, NOT `BACKEND_ONLY`. Rationale: extra UI tasks are fixed in fix-cycle, missing UI is never fixed.
   - **Only if 0 signals from 2a/2b/2c/2d → `BACKEND_ONLY`**
   - Update route in orchestration state
   - **Log signals found** to orchestration.md Step Log:
     `Route detected: {route} (signals: nouns={count_2a}, verbs={count_2b}, FR-visibility={count_2c}, figma={yes|no})`

3. **If spec.md doesn't exist yet** → route = `"UNKNOWN"`, will be determined after PHASE_SPECIFY

### Step 3-bis — Route Audit (Post-Plan Reconciliation)

**When to run**: After PHASE_PLAN completes and `plan.md` exists on disk. BEFORE PHASE_TASKS dispatch.

**Goal**: Detect contradiction between plan.md Constitution Check self-grade and spec.md reality. Plan-agent can falsely claim "Backend-only ✅" when spec contains UI-facing user stories — this gate catches it.

**Steps**:

1. **Read plan.md Constitution Check table**. Grep for rows containing:
   - `no UI` claim
   - `"Separation of concerns" ✅`

2. **If plan claims no-UI AND current route is `BACKEND_ONLY`**:
   a. Re-run the FR-scan from Step 3 (2c) — fresh grep of spec.md for visibility verbs
   b. Count matches
   c. **If ≥2 UI indicators found** (FR-scan hits + journey verbs in US) → **HARD FAIL**:
   - Log to orchestration.md: `⛔ Route audit failed: plan.md claims Backend-only but spec.md has {N} UI indicators: {list first 3 FR IDs}`
   - Reclassify route from `BACKEND_ONLY` → `UI_NO_FIGMA`
   - Re-dispatch PHASE_PLAN with override: `"Previous plan incorrectly classified as Backend-only. Spec contains {N} UI requirements: {IDs}. Regenerate plan acknowledging UI components needed."`
   - Set `routeReclassified: true` in orchestration state

3. **If plan claims UI AND current route is UI_NO_FIGMA/UI_WITH_FIGMA** → no audit needed, plan is consistent with route.

4. **If plan does not contain Constitution Check table** → skip audit (non-standard plan format).

> **Rationale**: Constitution Check is plan self-grade without independent verification. 055 run showed plan.md claiming `"II. Separation of concerns ✅ Backend-only, no UI components"` while spec.md contained 4 UI-facing user stories (`GM sees status`, `GM maps participants`, `GM receives warning`). Without this audit, PHASE_UI was skipped entirely, and 3 user stories had no frontend implementation.

### Step 4 — Phase Detection (FR-001, FR-022)

Determine where to resume the pipeline:

1. **Primary**: Read `currentPhase` from orchestration.md JSON state block
2. **Secondary (fallback)**: Run `bash .apeekkit/scripts/bash/detect-phase.sh --json --feature-dir "$FEATURE_DIR"`
3. **On divergence** → use the **more conservative** (earlier) phase. Add note to journal:
   `"Phase divergence detected: state={X}, disk={Y}. Using conservative: {min}"`
4. **If `--from PHASE` specified** → override to that phase (only if it's ≥ current phase in state machine order)
5. **If `--resume` specified** → read primary source, then run **state reconciliation** (Step 4a)

### Step 4a — State Reconciliation (on `--resume` only)

JSON state may be stale if the previous run crashed mid-update. Cross-check state against disk before trusting it.

**Single-spec mode**:

1. Read `currentPhase` and `completedSteps` from JSON state
2. Check artifact existence on disk for phases that SHOULD be completed:
   - `spec.md` exists + >100 bytes → PHASE_SPECIFY was done
   - `plan.md` + `research.md` exist → PHASE_PLAN was done
   - `figma-extract/_index.md` exists + >50 bytes → figma-extract sub-step was done (add to completedSteps as `apeekkit.figma-extract`)
   - `ui/_index.md` exists → apeekkit.ui sub-step was done (add to completedSteps as `apeekkit.ui`). If both figma-extract + ui done → PHASE_UI was done
   - `tasks.md` exists → PHASE_TASKS was done
   - `git log --oneline --grep="{featureId}" -1` returns commit → PHASE_IMPLEMENT was done
   - `verification/report.md` exists + >500 bytes → PHASE_VERIFY was done
3. If disk shows a phase completed but JSON state doesn't:
   - Log: `"⚠️ State reconciliation: {phase} completed on disk but not in JSON state. Updating."`
   - Update JSON state to match disk reality
   - Advance `currentPhase` to next unfinished phase
4. If JSON state shows a phase completed but artifact is missing:
   - Log: `"⚠️ State reconciliation: {phase} marked complete but artifact missing. Re-running."`
   - Reset `currentPhase` to that phase

**Epic mode** (additional checks):

1. **New phases reconciliation**:
   - `shared-research.md` exists + >200 bytes → PHASE_RESEARCH_EPIC done, set `researchEpicArtifact`
   - Count spec.md files in `phase-*/` dirs → if count matches `specifyCompleted` length AND `epicPhase = "impl_loop"` → PHASE_SPECIFY_ALL done
   - If spec.md files exist but `epicPhase != "impl_loop"` → reconcile: set `specifyCompleted` from existing spec.md files, set `epicPhase = "impl_loop"`
2. For each spec in `specStates`:
   - If status = `"not-started"` but `{specDir}/spec.md` exists → check further artifacts
   - If `{specDir}/verification/report.md` exists + >500 bytes AND git log shows commit → mark as `"completed"`, record commitSha
   - If partial artifacts exist → mark as `"in-progress"`, detect sub-phase from artifacts
3. Cross-check `currentSpec` against `specStates` — if earlier specs are actually completed, advance `currentSpec`
4. Log all reconciliation changes to Step Log

> **Why**: In run 040, JSON state showed spec 1 = "not-started" while disk had all artifacts through verification/report.md and a commit (f0614fb). Without reconciliation, the orchestrator would have re-run the entire spec.

**Phase ordering** (for comparison):

```
PHASE_INTAKE < PHASE_SPECIFY < PHASE_FLOW_ANALYSIS < PHASE_PLAN < PHASE_UI < PHASE_TASKS < PHASE_TASKS_REVIEW < PHASE_IMPLEMENT < PHASE_VERIFY < PHASE_AUDIT < PHASE_FIX < PHASE_DONE
# PHASE_INTAKE: universal pre-phase (codebase discovery, Figma structure, gigaspec parsing). Runs before specify. Skipped with --lite or --no-intake.
# OQ handling: unanswered HIGH OQs displayed inline in chat; user answers inline; orchestrator updates intake.md.
# PHASE_FOLLOWUP is optional (after PHASE_DONE), not part of the strict ordering
# Epic-only phases (before sub-spec loop): PHASE_RESEARCH_EPIC < PHASE_SPECIFY_ALL
# Backward compat: --from PHASE_CLARIFY is treated as --from PHASE_PLAN
# PHASE_FLOW_ANALYSIS: user flow completeness check (dead ends, missing back-paths, cascade chains). Runs after specify, before plan.
```

### Step 4b — Dry-Run Check

If `--dry-run` specified:

1. Compute the remaining phases from current phase to PHASE_DONE (applying skip rules from 5a)
2. Print plan:
   ```
   🔍 Dry-run for {featureName} (route: {route})
   Current phase: {phase}
   Planned steps:
     1. PHASE_PLAN → apeekkit.plan
     2. PHASE_TASKS → apeekkit.tasks
     ...
   Skipped: PHASE_UI (backend-only)
   ```
3. **STOP** — do not execute any sub-agents. Exit.

### Step 5 — State Machine Execution (FR-003)

Execute the pipeline phase by phase. For each phase:

**5a. Check if phase should be skipped:**

- `PHASE_FLOW_ANALYSIS`: Skip if `--lite` or `--no-flow-analysis` flag
- `PHASE_UI`: Skip if route = `BACKEND_ONLY`
- `PHASE_TASKS_REVIEW`: Skip if `--lite` or `--no-review` flag
- `PHASE_AUDIT`: Skip if `--lite` or `--no-audit` flag
- `PHASE_FIX`: Skip if verify + audit report 0 issues

**NEVER-SKIP phases** — these MUST always execute, no exceptions:

- `PHASE_SPECIFY`
- `PHASE_PLAN`
- `PHASE_TASKS`
- `PHASE_IMPLEMENT`
- `PHASE_VERIFY` ← **⛔ MANDATORY. Do NOT merge into implement. Do NOT skip. Violation = audit failure.**

If skipping an allowed phase → record in `skippedPhases` and advance.

**5b. Build context prompt** (per `contracts/context-prompt.md`):

```markdown
## Orchestrator Context

- **Feature**: {featureName}
- **Feature Dir**: {absolutePathToFeatureDir}
- **Route**: {route}
- **Current Phase**: {phase}

### Previous Steps

{last 5 completedSteps as bullet list}

- [x] PHASE_SPECIFY → apeekkit.specify (success, timestamp)

### Constitution Highlights

{first ~500 chars of .apeekkit/memory/constitution.md or "Constitution not available."}

### Constitution Test Requirements

If constitution contains Section II (Testing Standards):

- Extract test levels and coverage targets (Unit, Integration, E2E)
- Extract mandatory gates (block merge, block deploy)

{extracted test requirements or "No testing standards in constitution."}

> Sub-agents MUST generate test tasks and validate that tests exist for business logic.
> PHASE_TASKS must include test tasks. PHASE_IMPLEMENT must execute them.
> PHASE_VERIFY must flag missing test files as HIGH severity issue.

> ⚠️ **Orchestrator controls routing — do NOT follow handoffs. Complete your task and return.**

### Accumulated Context (from previous phases)

If `accumulatedContext` exists in orchestration state AND has non-empty content:

**Decisions made:**
{accumulatedContext.decisions as bullet list, most recent last}

**Active constraints:**
{accumulatedContext.constraints}

**Defined interfaces:**
{accumulatedContext.interfaces}

> Respect these decisions unless you have a strong reason to diverge. If diverging, explain why in your response.

If `accumulatedContext` is empty or all fields are empty → omit this section entirely.

### Artifact Cache (phases ≥ PHASE_TASKS only)

If current phase is PHASE_TASKS or later AND artifacts exist, read once and embed:

- **spec summary**: first ~5000 chars of `{featureDir}/spec.md` (Requirements + Key Entities)
- **plan summary**: first ~4000 chars of `{featureDir}/plan.md` (Summary + Technical Context)
- **impact analysis**: `## Impact Analysis` section from `{featureDir}/research.md` (behavioral invariants + high-risk files). Extract from `## Impact Analysis` heading to next `##` heading or EOF. If section missing or research.md absent → skip.
- **data-model excerpt**: first ~3000 chars of `{featureDir}/data-model.md` (type changes)
- **contracts index**: list filenames in `{featureDir}/contracts/` with first line of each

Skip any file that does not exist. Total cache MUST NOT exceed 15000 chars — truncate if needed.
This avoids redundant disk reads by sub-agents (saves ~15-25K tokens per full run).

### Feature Coverage (PHASE_VERIFY only, epic mode)

If epic mode AND `{featureDir}/../epic.md` contains `## Feature Coverage` matrix:

- Extract the matrix rows assigned to THIS spec
- Include in context so verify can cross-check: each assigned feature has implementation evidence

{Feature coverage rows for this spec, or "N/A — single-spec mode"}

### Changed Files (phases ≥ PHASE_VERIFY only)

If `filesChanged` exists in orchestration state:
```

Files modified during implementation ({N} files):

- {file1}
- {file2}
- ...and {M} more (if truncated)

````
> Focus verification on these files. Do not scan the entire project.

## Command Instructions

Read /tmp/apeekkit-{agentName}-prompt.txt and execute ALL instructions from that file.

## Return Format (MANDATORY)
Respond with ONLY this JSON block — no prose before or after:
```json
{
  "status": "success | failure | needs_agents",
  "artifact": "relative path to main artifact created/modified",
  "decisions": ["key design decision 1, ≤120 chars", "key design decision 2"],
  "warnings": ["any issue or risk, ≤120 chars"],
  "summary": "1-2 sentence summary of what was done, ≤200 chars",
  "context_export": {
    "constraints": "key constraints discovered during this phase, ≤500 chars",
    "interfaces": "key interfaces defined or consumed, ≤500 chars"
  },
  "agents": [
    {"agent": "apeekkit.{name}", "args": "...", "description": "...", "depends_on": ""}
  ],
  "resume_from": "PHASE_NAME",
  "spec_context": {"spec_id": 0, "spec_name": "", "spec_dir": ""}
}
```

Rules:
- `context_export`: OPTIONAL — omit if nothing meaningful to export
- `agents` + `resume_from`: ONLY when `status: "needs_agents"` (yield to top-level)
- `spec_context`: ONLY in epic mode (identifies which sub-spec is yielding)
- Omit null/empty fields. Total response MUST NOT exceed 2000 chars (except needs_agents).
- Use valid JSON — double quotes, no trailing commas, no comments.

```

**5b-bis. Load command file content** (FR-012):

Before dispatch, build the complete command file prompt using `build-agent-prompt.sh`:

1. **Run the script**:
   ```bash
   bash .apeekkit/scripts/bash/build-agent-prompt.sh {agentName} "{task}" > /tmp/apeekkit-{agentName}-prompt.txt
   ```
   - `{agentName}` = agent name without `apeekkit.` prefix (e.g., `verify`, `implement`, `plan`)
   - `{task}` = task string from Phase→Agent→Task mapping in 5c
   - The script reads `.claude/commands/apeekkit.{agentName}.md`, strips frontmatter, replaces `$ARGUMENTS` with task, outputs processed content

2. **Verify file exists and is non-empty**:
   ```bash
   test -s /tmp/apeekkit-{agentName}-prompt.txt
   ```
   - If file is empty or missing → log WARNING: `"build-agent-prompt.sh failed for {agentName}. Using task-only prompt (degraded mode)."` and fall back to injecting just the task string as `## Task\n{task}`

3. **Reference in contextPrompt**: In the `## Command Instructions` section of the context prompt, write:
   ```
   ## Command Instructions

   Read /tmp/apeekkit-{agentName}-prompt.txt and execute ALL instructions from that file.
   ```

4. **Agent dispatch uses file reference**:
   ```
   Agent({ prompt: contextPrompt })
   // contextPrompt contains "Read /tmp/apeekkit-{agentName}-prompt.txt and execute ALL instructions"
   // This is compatible with PreToolUse hook (validate-agent-dispatch.sh)
   ```

> **Why script, not inline injection**: (a) `build-agent-prompt.sh` is the single source of truth for command file processing — no duplicate strip/replace logic. (b) File reference is compatible with `validate-agent-dispatch.sh` PreToolUse hook, which blocks Agent dispatches mentioning "apeekkit" without `/tmp/apeekkit-*-prompt.txt` reference. (c) Agent reads the full file in its own context window via `Read` tool — no truncation or compression by the orchestrator.

> **Rationale**: Each command file (e.g., `apeekkit.implement.md`) contains domain-specific logic — phase-orchestrator mode, behavioral invariants, extension hooks, [STYLE_TODO] conventions, full-sweep migration rules, etc. Without this content, the sub-agent operates in degraded mode, missing critical execution logic. The orchestrator context provides routing and accumulated decisions; the command file provides HOW to execute.

**5c. Dispatch sub-agent** (FR-002, FR-012):

Phase→Agent→Task mapping (from `contracts/context-prompt.md`):

| Phase | Agent | Task |
|-------|-------|------|
| PHASE_SPECIFY | apeekkit.specify | `"Create feature specification from description: {description}"` |
| PHASE_FLOW_ANALYSIS | apeekkit.flow-analysis | `"--questions"` (auto-generate Open Questions from dead-end findings) |
| PHASE_PLAN | apeekkit.plan | `"Generate implementation plan for feature in {featureDir}"` + (if `--interactive` flag) append `" --interactive"` to task string |
| PHASE_UI (no Figma) | apeekkit.ui-plan | `"Generate UI specifications from spec.md + plan.md without Figma"` |
| PHASE_UI (with Figma, sub-step 1) | apeekkit.figma-extract | `"{figmaUrls}\n--feature-dir {featureDir}"` — all Figma URLs from spec.md, one per line |
| PHASE_UI (with Figma, sub-step 2) | apeekkit.ui | `"{figmaUrls}\n{--from-extract if extract succeeded}\n{--overlay if re-run}"` — see Step 8 for flag logic |

**PHASE_UI re-run guard**: If `ui/*.md` files already exist in `{featureDir}/ui/` (e.g. `--from PHASE_UI` re-run):
- Pass `--overlay` in `$ARGUMENTS` to preserve non-marked sections
- Log: `"PHASE_UI re-run: overlay mode (existing ui/*.md preserved)"`
- Note: `--overlay` and `--from-extract` are orthogonal and may coexist. `--overlay` controls ui/*.md preservation; `--from-extract` controls Figma data source.

| PHASE_TASKS | apeekkit.tasks | `"Create tasks.md from plan and specifications"` |
| PHASE_IMPLEMENT | apeekkit.implement | `"Implement all tasks from tasks.md"` |
| PHASE_IMPLEMENT (UI sub-step) | apeekkit.implement-ui | `"Apply visual styling to UI components"` |
| PHASE_VERIFY (structural) | apeekkit.verify-structural | `"Structural verification: task completion, FR coverage, graph analysis, security lint, contract enforcement."` |
| PHASE_VERIFY (behavioral) | apeekkit.verify-behavioral | `"Behavioral verification: journey tracing, handler consistency, persistence contracts, wire completeness."` |
| PHASE_VERIFY (focused) | verify-focused-review | `"Focused code review: boundary, OWASP, concurrency, privacy, scope."` |
| PHASE_VERIFY (UI sub-step) | apeekkit.verify-ui | `"Verify UI implementation against specs"` |
| PHASE_TASKS_REVIEW | apeekkit.tasks-review | `"Blind reverse-engineering: reconstruct feature from tasks.md, compare with spec.md, find gaps."` |
| PHASE_AUDIT | apeekkit.audit-spec | `"Deep semantic audit: compare each FR concrete value against implementation code."` |
| PHASE_FIX | apeekkit.fix | `"Fix issues: {issue_ids}. Then return for re-verification."` |

**⛔ Pre-dispatch validation** (before EVERY `runSubagent()` call):

1. Verify `contextPrompt` contains `## Command Instructions` section with reference to `/tmp/apeekkit-{agentName}-prompt.txt`
2. Verify the prompt file exists on disk: `test -s /tmp/apeekkit-{agentName}-prompt.txt`
3. If `## Command Instructions` is missing OR prompt file doesn't exist → STOP. Run `build-agent-prompt.sh` (5b-bis), rebuild prompt.
4. This check applies to BOTH single-spec and epic sub-spec pipelines equally.

> **Why this gate exists**: In multiple observed runs (027, 031, 040), the orchestrator skipped command file injection under context pressure. With the `build-agent-prompt.sh` + file reference flow, the PreToolUse hook (`validate-agent-dispatch.sh`) provides a second safety net — it blocks any Agent dispatch mentioning "apeekkit" without a `/tmp/apeekkit-*-prompt.txt` reference. This double gate (orchestrator check + hook) makes degraded mode physically impossible.

Call via `runSubagent()`:
```

result = runSubagent("{agentName}", { prompt: contextPrompt })

```

**5c-metrics. Metrics Capture** (DEFAULT-ON, skip only if `--no-metrics`):

Before and after each `runSubagent()` call, capture metrics:

```

// BEFORE dispatch:
phaseStartTime = Date.now() // wall-clock start (use ISO8601 timestamp)
contextPromptChars = contextPrompt.length // approximate input size in chars

// AFTER dispatch:
phaseEndTime = Date.now()
phaseDurationSec = (phaseEndTime - phaseStartTime) / 1000
responseChars = rawYamlResponse.length // approximate output size in chars

// Record in state:
phaseMetrics[currentPhase] = {
agent: "{agentName}",
startedAt: phaseStartTime, // ISO8601
completedAt: phaseEndTime, // ISO8601
durationSec: phaseDurationSec,
contextPromptChars: contextPromptChars,
responseChars: responseChars,
status: "{success|failure|needs_clarification}",
attempt: failCount.retries[agent] || 1 // which attempt (1 = first try)
}

````

**Proxy metrics** (recorded alongside, to correlate with token consumption):

- `contextPromptChars`: Approximate input tokens ≈ chars / 3.5 (English) or chars / 2 (Russian/mixed)
- `responseChars`: Approximate output tokens ≈ chars / 3.5
- `durationSec`: Wall-clock time — correlates with compute cost and agent complexity
- `artifactFilesRead`: Count of files the context prompt references (from `accumulatedContext`)

These are **proxies**, not exact token counts. Exact token counts require Agent SDK integration (see ADR-008). The proxy metrics provide enough signal to compare efficiency across runs: if PHASE_PLAN takes 120s with 4K context in run A but 45s with 2K context in run B, run B is more efficient regardless of exact token count.

**5c-bis. Command Hash Capture**:
Before each dispatch, compute a hash of the command file for forensic traceability:

1. Resolve the command file path: `.claude/commands/{agentName}.md` (replace dots with directory separators if needed)
2. Read the first 1000 characters of the command file
3. Compute SHA-256 hash of those characters
4. After dispatch completes, record the hash in `completedSteps[].commandHash`
5. Also update the top-level `commandHashes` object in JSON state: `commandHashes[agentName] = hash` (convenience lookup by agent name)
6. If the command file is not found → set `commandHash` to `"N/A — file not found"` and log WARNING

**5d. Handle result (parse JSON response):**
Extract `status`, `artifact`, `decisions`, `warnings`, `context_export` from the JSON block.
Discard any text outside the JSON block. Parse with `jq` or equivalent JSON parser.

- `status: success` → record in `completedSteps` (store only `artifact` + `decisions`), advance to next phase
- `status: failure` → 1 retry allowed (`failCount.retries[agent] <= 1`). If retry fails → `currentPhase = "BLOCKED"`
- `status: questions` → route to Question Router (Step 6). Only valid from PHASE_PLAN when `--interactive` flag is set. If received without `--interactive` → treat as `failure` (plan should never return questions in autonomous mode).
- `status: needs_agents` → **yield to top-level for Agent dispatch** (see 5d-yield below)

**5d-yield. Handle `needs_agents`** (orchestrator yields control):

> **Why this exists**: Sub-agents do not have access to the Agent tool — they cannot dispatch
> other sub-agents. When a phase requires multiple independent agents (e.g., PHASE_UI needs
> figma-extract → ui as separate contexts), the orchestrator MUST yield to top-level.

When orchestrator returns `status: needs_agents`:

1. **Parse `agents[]` list** from YAML response. Each entry has: `agent`, `args`, `description`, `depends_on`
2. **Parse `resume_from`** — the phase to `--resume` from after agents complete
3. **Update orchestration.md**: set `currentPhase` to the phase that yielded, record `pendingAgents` in JSON state
4. **Top-level dispatches agents** (the caller — whether Skill-context or user):
   - For each agent in order (respecting `depends_on`):
     a. Read command file: `.claude/commands/apeekkit.{agent}.md`
     b. Strip frontmatter, replace `$ARGUMENTS` with `args` from the yield
     c. Build context prompt (same structure as 5b, include orchestrator context)
     d. Dispatch: `Agent({ prompt: contextPrompt, description: description })`
     e. Parse YAML result, accumulate context
     f. Record in orchestration.md `completedSteps`
   - If agent with `depends_on` — wait for dependency to complete first
   - **Failure recovery for depends_on chain**:
     - If figma-extract fails AND ui depends_on figma-extract:
       a. Remove `--from-extract` from ui's args
       b. Clear ui's depends_on (set to "")
       c. Dispatch ui independently (legacy MCP fallback)
       d. Log: `"figma-extract failed → dispatching ui without --from-extract"`
     - For other depends_on failures: skip dependent agent, log WARNING
5. **After all agents complete**: Re-dispatch orchestrate with `--resume`
   - The orchestrator reads orchestration.md, sees completedSteps for the yielded agents, advances past them

**When does orchestrator yield `needs_agents`?**

- PHASE_UI with route `UI_WITH_FIGMA` → yields figma-extract + ui (Step 8)
- PHASE_IMPLEMENT with taskCount > 10 → MAY yield phase sub-agents (future, not implemented yet)
- For BACKEND_ONLY and UI_NO_FIGMA routes → orchestrator never yields (handles everything inline)

**Context accumulation** (after recording completedStep, on `status: success` only):

If YAML response contains `context_export`:

1. Read current `accumulatedContext` from orchestration.md JSON state
2. Merge:
   - `constraints` → overwrite with latest (most recent phase wins)
   - `interfaces` → append new entries, keep existing
3. Append current phase `decisions` (from top-level YAML field) to `accumulatedContext.decisions`
4. Cap total `accumulatedContext` size at 5000 chars — if exceeded, drop oldest decisions first
5. Write updated `accumulatedContext` to orchestration.md JSON state

If YAML response does NOT contain `context_export` but has `decisions`:

- Still append `decisions` to `accumulatedContext.decisions` (decisions are always worth preserving)

**5d-bis. Post-implement tasks.md check** (PHASE_IMPLEMENT only):

After PHASE_IMPLEMENT returns `status: success`:

1. Count completed tasks: `grep -c "^\- \[X\]" {featureDir}/tasks.md` → completedCount
2. Count total tasks: `grep -c "^\- \[" {featureDir}/tasks.md` → totalCount
3. If completedCount < totalCount \* 0.5:
   - Log WARNING: `"⚠️ Only {completedCount}/{totalCount} tasks marked [X] in tasks.md"`
   - Scan tasks.md for `- [ ]` items whose target files exist on disk (check file paths in task description)
   - Mark found items as `[X]`
4. Continue to next phase

**5d-ter. Changed files snapshot** (PHASE_IMPLEMENT only, after 5d-bis):

After all PHASE_IMPLEMENT sub-steps complete (including implement-ui if UI route):

1. Capture changed files: `git diff --name-only HEAD`
2. Store result as `filesChanged` array in orchestration.md JSON state
3. If list > 100 entries → truncate to 100, log WARNING: `"⚠️ filesChanged truncated: {total} files"`
4. This list is injected into context prompt for PHASE_VERIFY and later (see 5b)

**5e. Validate artifact** (FR-005):
After each phase, verify expected artifact exists **on disk** and is non-empty:

- PHASE_SPECIFY → `{featureDir}/spec.md`
- PHASE_PLAN → `{featureDir}/plan.md` + `research.md` + `data-model.md`
- PHASE_UI (extract sub-step) → `{featureDir}/figma-extract/_index.md` (WARNING if missing, NOT a blocker)
- PHASE_UI (ui sub-step) → `{featureDir}/ui/_index.md`
- PHASE_TASKS → `{featureDir}/tasks.md`
- PHASE_IMPLEMENT → at least 1 file in `filesChanged` (from git diff)
- PHASE_VERIFY → `{featureDir}/verification/report-structural.md` (+ `report-behavioral.md` and `report-focused.md` if dispatched, merged into `report.md`)

**5e-bis. Disk existence check** (after YAML response parse, before recording success):

1. Extract `artifact` field from sub-agent's YAML response
2. Resolve to absolute path: `{featureDir}/{artifact}`
3. Check file exists on disk: `test -f "{absolutePath}"`
4. Check file is non-empty: `test -s "{absolutePath}"`
5. **If file missing or empty**:
   - Log: `"⚠️ Artifact '{artifact}' reported by sub-agent but NOT found on disk"`
   - **Retry once**: re-dispatch the same sub-agent with additional instruction:
     `"Previous run reported artifact '{artifact}' but file was not found on disk. Ensure the file is written to disk before completing."`
   - After retry → re-check disk existence
   - If still missing → record FAILURE: `"Artifact '{artifact}' not created after retry"`
6. If file exists and non-empty → proceed normally

> This catches cases where sub-agent reports success in YAML but fails to actually write the file (observed in runs 023, 025 with Copilot agent).

**5e-ter. Modular PHASE_VERIFY dispatch** (ADR-011):

PHASE_VERIFY is split into 3 focused modules dispatched sequentially. Each module writes its own report file. This replaces the monolithic verify dispatch + behavioral re-dispatch pattern (FIX-007).

**Step 1 — Structural verification** (MANDATORY):

```
runSubagent("apeekkit.verify-structural", {
  prompt: buildContextPrompt({
    task: "Structural verification: task completion, FR coverage, graph analysis, security lint, contract enforcement.",
    ...standardContext
  })
})
```

After dispatch → validate artifact:

```bash
test -s "{featureDir}/verification/report-structural.md"
```

If missing → retry once. If still missing → BLOCKED.

**Step 1b — Boundary verification** (MANDATORY):

```
runSubagent("apeekkit.verify-boundary", {
  prompt: buildContextPrompt({
    task: "Boundary contract verification: response shape matching, route conflicts, validation-logic consistency, unique constraints.",
    ...standardContext
  })
})
```

After dispatch → validate artifact:

```bash
test -s "{featureDir}/verification/report-boundary.md"
```

If missing → LOG WARNING (non-blocking — feature may have no API boundaries).

> **Why mandatory**: Run 031-assessment-360 showed 5 HIGH boundary bugs (response shape drift, route shadowing, unique constraint collision) missed by structural and behavioral verify. Simple code-to-code comparison catches these mechanically.

**Step 2 — Behavioral verification** (conditional):

**Skip if**: `--no-behavioral` flag provided. In future: skipped in LITE mode (ADR-011 Phase 2).

```
runSubagent("apeekkit.verify-behavioral", {
  prompt: buildContextPrompt({
    task: "Behavioral verification: journey tracing, handler consistency, persistence contracts, shared contracts fidelity, wire completeness.",
    ...standardContext
  })
})
```

After dispatch → validate artifact:

```bash
test -s "{featureDir}/verification/report-behavioral.md"
```

If missing → LOG WARNING (behavioral may have no findings for simple features). Non-blocking for pipeline.

Check behavioral section presence in the report:

```bash
grep -c "Journey Tracing" {featureDir}/verification/report-behavioral.md
grep -c "Handler Consistency" {featureDir}/verification/report-behavioral.md
grep -c "Persistence Contracts" {featureDir}/verification/report-behavioral.md
```

If ALL 0 → **HARD BLOCK**: `"⛔ Behavioral verification ran but produced no sections."` Set `currentPhase = "BLOCKED"`.

**Step 3 — Focused code review** (conditional, non-blocking):

**Skip if**: `--no-behavioral` flag provided OR feature has <5 tasks.

```
runSubagent("verify-focused-review", {
  prompt: buildContextPrompt({
    task: "Focused code review: boundary & edge cases, OWASP input validation, concurrency, data flow privacy, scope & business logic.",
    ...standardContext
  })
})
```

After dispatch → verify per-pass presence:

```bash
focusedPasses=0
grep -qc "Pass 6.*Boundary" {featureDir}/verification/report-focused.md && focusedPasses=$((focusedPasses+1))
grep -qc "Pass 7.*OWASP" {featureDir}/verification/report-focused.md && focusedPasses=$((focusedPasses+1))
grep -qc "Pass 8.*Concurrency" {featureDir}/verification/report-focused.md && focusedPasses=$((focusedPasses+1))
grep -qc "Pass 9.*Privacy" {featureDir}/verification/report-focused.md && focusedPasses=$((focusedPasses+1))
grep -qc "Pass 10.*Scope" {featureDir}/verification/report-focused.md && focusedPasses=$((focusedPasses+1))
```

If `focusedPasses < 3` → LOG WARNING (non-blocking).

**Step 4 — Merge reports**:

```bash
cp "{featureDir}/verification/report-structural.md" "{featureDir}/verification/report.md"

if [ -f "{featureDir}/verification/report-boundary.md" ]; then
  echo "" >> "{featureDir}/verification/report.md"
  cat "{featureDir}/verification/report-boundary.md" >> "{featureDir}/verification/report.md"
fi

if [ -f "{featureDir}/verification/report-behavioral.md" ]; then
  echo "" >> "{featureDir}/verification/report.md"
  cat "{featureDir}/verification/report-behavioral.md" >> "{featureDir}/verification/report.md"
fi

if [ -f "{featureDir}/verification/report-focused.md" ]; then
  echo "" >> "{featureDir}/verification/report.md"
  cat "{featureDir}/verification/report-focused.md" >> "{featureDir}/verification/report.md"
fi
```

Log: `"✅ PHASE_VERIFY complete. Merged {N} reports → verification/report.md"`

> **Why modular, not monolithic** (ADR-011): Monolithic verify.md grew to 1876 lines. In 87.5% of observed runs, behavioral passes (Steps 16a-16f) were silently skipped due to attention decay. FIX-007 introduced re-dispatch as workaround. ADR-011 eliminates the root cause: each module is <600 lines, well below the ~1200-line decay threshold. Behavioral is dispatched as a first-class module, not a fallback re-dispatch.

**5f. Task Count Warning** (`--single` mode only):
After PHASE_TASKS completes and `tasks.md` exists, count total tasks:
`grep -c "^\- \[" {featureDir}/tasks.md` → taskCount

- If **taskCount > 30**:
  - Log warning: `⚠️ {taskCount} tasks in --single mode. Quality may degrade. Recommended: restart without --single.`
  - Add to orchestration.md: `> ⚠️ High task count ({taskCount}) in --single mode. Default epic mode recommended.`
  - Continue execution (user explicitly chose --single)

**Epic mode**: Also run this check per sub-spec after PHASE_TASKS. If any sub-spec has >30 tasks:

- Log warning: `⚠️ Sub-spec {name} has {taskCount} tasks — quality may degrade. Consider further decomposition.`
- Continue execution (not blocking)
- Record in epic-orchestration.md step log

**5f-bis. PHASE_TASKS_REVIEW — Blind Reverse-Engineering Check**

**When**: After PHASE_TASKS (and 5f task count warning). Before PHASE_IMPLEMENT.
**Skip if**: `--lite` flag OR `--no-review` flag.

```
runSubagent("apeekkit.tasks-review", {
  prompt: buildContextPrompt({
    task: "Blind reverse-engineering: reconstruct feature from tasks.md alone, then compare with spec.md. Find lost requirements, invented assumptions, missing concrete values.",
    ...standardContext
  })
})
```

After dispatch → check output:

1. Read `{featureDir}/verification/tasks-review.md`
2. Parse `## Summary` → extract `Lost requirements` count
3. **If lost requirements > 0 with severity HIGH**:
   - Parse `## Recommended Task Patches`
   - Apply PATCH entries to tasks.md (add missing tasks, inline FR values)
   - Log: `"⚠️ Tasks review found {N} gaps. Applied {P} patches to tasks.md."`
4. **If lost requirements = 0**: Log: `"✅ Tasks review: {coverage}% spec requirements expressed in tasks."`
5. **If phantom endpoints found**: Log: `"⚠️ {K} phantom endpoints in tasks — will cause 404. Patching."`

> **Why before implement**: Lost requirements caught here = add a task (cheap). Same gap caught after implement = rewrite code (expensive). Concrete values inlined in tasks = implement reads them directly, no guessing.

**5f-ter. ⛔ Pre-implement TASKS_REVIEW gate** (structural enforcement):

Skip if `--lite` or `--no-review`.

```
test -f "{featureDir}/verification/tasks-review.md"
```

If file missing → PHASE_TASKS_REVIEW was skipped (attention decay). Dispatch `apeekkit.tasks-review` NOW, before PHASE_IMPLEMENT. Do NOT proceed to implement without this file.

> **Why a gate here**: 5f-bis is prose at line ~780 of a 2000-line file. Attention decay skips it 30-40% of the time. This gate catches the skip BEFORE implement, when correction is still cheap.

**5g. Mandatory commit after PHASE_IMPLEMENT** (all routes):

After PHASE_IMPLEMENT completes (including PHASE_IMPLEMENT_UI for UI routes):

1. Check for uncommitted changes: `git status --porcelain`
2. **If changes exist**:
   - Stage implementation files: `git add -A`
   - Create commit:

     ```
     git commit -m "feat({featureId}): implement phase complete

     Tasks completed: {completedCount}/{totalCount}
     Files changed: {filesChangedCount}"
     ```

   - Record `implementCommitSha` in orchestration.md JSON state
   - Log: `"✅ PHASE_COMMIT: implementation committed ({sha})"`

3. **If no changes** (implement reported success but nothing changed):
   - Log WARNING: `"⚠️ PHASE_IMPLEMENT reported success but no files changed. Possible no-op."`
4. **All routes**: This step applies to BACKEND_ONLY, UI_NO_FIGMA, UI_WITH_FIGMA equally.
   For UI routes: commit happens AFTER both `apeekkit.implement` AND `apeekkit.implement-ui` complete.

> In epic mode, the checkpoint commit in Epic Step 3 point 7 serves the same purpose. Both are mandatory — single-spec uses 5g, epic uses checkpoint commit.

**5g-test. Test gate** (after commit, before dead code scan):

After commit (5g), run test suite:

1. Detect test runner: check `package.json` scripts for `test` command
2. Run: `npm test -- --run` (or equivalent non-interactive mode)
3. **If tests pass** → log: `"✅ Tests passed"`
4. **If tests fail** → log test failures, do NOT block (PHASE_VERIFY will handle)
5. **If no test files found for new business logic files** → log WARNING:
   `"⚠️ No test files found for: {files}. Constitution requires test coverage."`
   Check: for each new `.ts`/`.tsx` file (excluding index.ts, types.ts, constants.ts, .d.ts),
   look for corresponding `__tests__/{stem}.test.ts(x)` or `{stem}.test.ts(x)`.
6. Pass test results to PHASE_VERIFY context prompt.

> This applies to BOTH single-spec and epic modes. In epic mode, this runs as part of PHASE_INTEGRATE (already has test gate at point 2).
> In single-spec mode, this is the ONLY test gate — do NOT skip it.

**5g-bis. Dead code scan** (after commit, before PHASE_VERIFY):

After commit (5g), scan for unreachable code created during implementation:

1. Get new files: `git diff --name-only --diff-filter=A {implementCommitSha}^..{implementCommitSha}` → filter `.ts`/`.tsx`, exclude `.test.`, `.d.ts`, `index.ts`, `specs/`, `docs/`
2. For each new file, extract stem and check import reachability:
   ```
   grep -rl "from.*/{stem}" src/ server/src/ --include="*.ts" --include="*.tsx" | grep -v ".test."
   ```
3. If NOT imported by any non-test file → log WARNING: `"⚠️ Dead code: {file} created but never imported"`
4. Collect all dead code warnings. If count > 0:
   - Record in orchestration.md step log
   - **Pass to PHASE_VERIFY context**: `"Dead code detected: {files}. Verify if these files are reachable from entry points."`
5. Does NOT block pipeline — informational only

**5h. State sync review** (if feature modifies SessionState):

After commit (5g), before PHASE_VERIFY dispatch:

1. **Detect**: Check `{featureDir}/data-model.md` or `spec.md` for SessionState/state migration mentions
2. **If new entities added to SessionState**:
   - Extract new entity names from data-model.md
   - **Check sync points** (grep in implementation files + `server/src/`):
     - `session:joined` / `joinSession` / `initialState` handler → does it include the new entity?
     - Serialization: `serialize()` / `toJSON()` / `getState()` → does it include the new entity?
     - Broadcast: CRUD handlers for the new entity → appropriate broadcast targets?
   - For each missing sync point → log WARNING (not blocking):
     `"⚠️ State sync gap: {entityName} not found in {syncPoint}. Verify will check this."`
   - **Pass warnings to PHASE_VERIFY context prompt**: include sync gap warnings so verify can specifically validate these areas
3. **If no SessionState changes** → skip silently

### Step 6 — Question Router (`--interactive` mode only)

**When**: PHASE_PLAN returns `status: questions`. Only active when `--interactive` flag was passed to orchestrate.

**If `--interactive` is NOT set**: PHASE_PLAN always returns `status: success` (auto-resolves all questions). This step is never reached. Skip entirely.

**If `--interactive` IS set** and plan returns `status: questions`:

1. **Parse the questions YAML** from plan's response:
   - Extract `round` number (1, 2, or 3)
   - Extract `questions[]` array with `id`, `topic`, `question`, `context`, `options`

2. **Present all user questions as a batch** — do NOT ask one at a time:

   ```
   📋 Plan Phase 0.7 — Round {N} questions ({K} total):

   **Q1: {topic}**
   {question}
   Context: {context}
   Options: {options list}

   **Q2: {topic}**
   ...

   Answer all questions (e.g.: "Q1: A, Q2: Custom — I want to use JWT")
   ```

3. **Wait for user response** — single reply covering all questions in the batch.

4. **Dispatch PHASE_PLAN continuation**:

   ```
   task = "Generate implementation plan for feature in {featureDir} --interactive. Question answers round {N}: {Q1=answer1, Q2=answer2, ...}. Continue from Phase 0.7 to Phase 1."
   runSubagent("apeekkit.plan", { prompt: buildContextPrompt({ task }) })
   ```

5. **Handle response**:
   - `status: success` → record PHASE_PLAN as complete, advance to next phase
   - `status: questions` → repeat from step 1 (next round). Increment round counter.
   - If `round >= 3` on next `status: questions` → **force completion**: re-dispatch with `"Round 3 limit reached. Auto-resolve remaining questions and proceed to Phase 1."`

6. **Round tracking**: Store `planQuestionRound` in orchestration.md JSON state. Cap at 3.

> **Why batch not sequential**: Presenting all questions at once lets the user see the full scope of ambiguity and give coherent answers. Questions within a round are typically independent. Round-based structure handles the rare case where Q2's answer depends on Q1's (answer both in round 1, plan asks follow-ups in round 2 if needed).

### Step 7 — Checklist Gate (FR-008)

**When**: Before dispatching PHASE_IMPLEMENT sub-agent.

1. Check if `FEATURE_DIR/checklists/` directory exists
2. If absent → skip gate
3. If present → scan all `*.md` files:
   - Count `- [ ]` (incomplete) and `- [x]`/`- [X]` (complete) items
   - If ANY incomplete items found:
     - Display list of unchecked items with file names
     - **Block**: "Checklist items are incomplete. Resolve them before implementation."
     - Set `currentPhase = "BLOCKED"`, add note to journal
   - If all complete → proceed

### Step 8 — Dual Handoff for UI Routes (FR-010)

For routes `UI_NO_FIGMA` or `UI_WITH_FIGMA`, certain phases have sub-steps dispatched sequentially.

> **⛔ CRITICAL — TWO SEPARATE Agent dispatches required for UI_WITH_FIGMA.**
> figma-extract and apeekkit.ui MUST be dispatched as TWO SEPARATE `runSubagent()` calls.
> Do NOT combine them into one Agent call. Do NOT skip figma-extract. Do NOT call Figma MCP
> directly from the orchestrator context — that defeats the purpose (per-section fresh context).
> This is the #1 observed failure mode: orchestrator "optimizes" by skipping figma-extract
> and calling get_design_context inline, causing context overflow and content fabrication
> by section 5+. See RC-1, RC-2 in verification/ui-fixes-log.md.

**PHASE_UI sequence** (route = `UI_WITH_FIGMA` only):

> **⛔ YIELD REQUIRED**: Sub-agents do not have access to the Agent tool. figma-extract needs
> its own Agent context (parallel section extraction). The orchestrator MUST yield here.

1. Extract all Figma URLs from spec.md (regex `https://figma\.com/[^\s)]+`)
   - Also check `spec_draft/` directory for additional Figma URLs and node-id maps
   - Build `figmaUrls` string: one URL per line

2. **Update orchestration.md**: record `currentPhase: "PHASE_UI"`, update state

3. **Yield `needs_agents`**: Return JSON with `status: "needs_agents"`:

   ```json
   {
     "status": "needs_agents",
     "summary": "PHASE_UI requires figma-extract + ui as separate Agent contexts",
     "agents": [
       {"agent": "apeekkit.figma-extract", "args": "{figmaUrls}\n--feature-dir {FEATURE_DIR}", "description": "Extract Figma design data", "depends_on": ""},
       {"agent": "apeekkit.ui", "args": "{figmaUrls}\n--from-extract", "description": "Generate UI specs", "depends_on": "apeekkit.figma-extract"}
     ],
     "resume_from": "PHASE_TASKS",
     "spec_context": {"spec_id": 0, "spec_name": "", "spec_dir": ""}
     spec_dir: "{absolute path to phase-N-slug/}"
   ```

   > **Top-level handling**:
   >
   > 1. Dispatch agents in order (respect depends_on)
   > 2. If agent with depends_on fails → dispatch dependent WITHOUT the flag
   >    (e.g., figma-extract fails → dispatch ui without `--from-extract`)
   > 3. Record each agent result in orchestration.md completedSteps
   > 4. Re-dispatch orchestrate with `--resume`
   >    - Single-spec: `--resume` (orchestrate resumes from PHASE_TASKS)
   >    - Epic mode: `--resume` (orchestrate resumes epic loop at spec N, PHASE_TASKS)

4. **On `--resume` after yield**: orchestrator reads completedSteps, sees figma-extract + ui done → advance to PHASE_TASKS

**PHASE_UI sequence** (route = `UI_NO_FIGMA`): unchanged — dispatch `apeekkit.ui-plan` only.

**PHASE_IMPLEMENT sequence**:

1. Dispatch `apeekkit.implement` → record `completedSteps[].agent = "apeekkit.implement"`
2. Dispatch `apeekkit.implement-ui` → record `completedSteps[].agent = "apeekkit.implement-ui"`
3. Phase complete when BOTH sub-steps recorded with `result: "success"`

**PHASE_VERIFY sequence** (ADR-011 modular dispatch):

1. Dispatch `apeekkit.verify-structural` → record `completedSteps[].agent = "apeekkit.verify-structural"`
2. Dispatch `apeekkit.verify-behavioral` (skip if `--no-behavioral`) → record `completedSteps[].agent = "apeekkit.verify-behavioral"`
3. Dispatch `verify-focused-review` (skip if `--no-behavioral` or <5 tasks, non-blocking) → record `completedSteps[].agent = "verify-focused-review"`
4. Merge reports → `verification/report.md` (see Step 5e-ter Step 4)
5. Dispatch `apeekkit.verify-ui` → record `completedSteps[].agent = "apeekkit.verify-ui"`
6. Phase complete when structural + merge done, and verify-ui done (if UI route)

**On resume**: Check `completedSteps` to determine which sub-step was already completed. Only dispatch the missing one. For PHASE_UI specifically:

- If `completedSteps` contains `apeekkit.figma-extract` with `success` → skip extract, dispatch only apeekkit.ui
- If `completedSteps` contains `apeekkit.figma-extract` with `failure` → skip extract, dispatch apeekkit.ui WITHOUT `--from-extract`
- If `completedSteps` contains `apeekkit.ui` with `success` → phase already complete
- Cross-check: if `figma-extract/_index.md` exists on disk but NOT in completedSteps → trust disk (conservative)

**--from PHASE_UI re-run**: When `--from PHASE_UI` is specified, BOTH sub-steps re-run (extract + ui). Extract overwrites existing `figma-extract/*.md` files.

### Step 8b — PHASE_AUDIT (Deep Semantic Audit)

**When**: After PHASE_VERIFY merge (Step 5e-ter Step 4). Before PHASE_FIX.
**Skip if**: `--lite` flag OR `--no-audit` flag.

```
runSubagent("apeekkit.audit-spec", {
  prompt: buildContextPrompt({
    task: "Deep semantic audit: compare each FR concrete value against implementation code. Check badge variants, navigation state propagation, placeholder data, form payload completeness.",
    ...standardContext
  })
})
```

After dispatch → validate artifact:

```bash
test -s "{featureDir}/verification/report-audit.md"
```

If missing → LOG WARNING (non-blocking — audit may find 0 issues).

**Merge**: Append `report-audit.md` to merged `verification/report.md`:

```bash
if [ -f "{featureDir}/verification/report-audit.md" ]; then
  echo "" >> "{featureDir}/verification/report.md"
  cat "{featureDir}/verification/report-audit.md" >> "{featureDir}/verification/report.md"
fi
```

> **Why separate from verify**: Verify = mechanical (grep-based, deterministic). Audit = LLM code review (reads FR values, compares with code values). Different failure modes, different skip conditions. Verify catches structural bugs, audit catches semantic bugs. Fix handles issues from both.

### Step 9 — Fix Cycle (FR-009, US1-AC3, SC-005)

**When**: After PHASE_VERIFY + PHASE_AUDIT (+ PHASE_VERIFY_UI for UI routes).

0. **Verify report gate**: Check `{featureDir}/verification/report.md` exists on disk.
   - If missing AND PHASE_VERIFY in `completedSteps` with `success` → run fallback minimal verify (same as Epic Step 3 point 0b): tsc + import check, create minimal report
   - If missing AND PHASE_VERIFY not completed → BLOCKED: `"verification/report.md missing and PHASE_VERIFY not completed"`

1. **Count issues**: Combined issue count from verify report + verify-ui report (if applicable)
   - Parse `verification/report.md` for issues with status `detected`
   - Update `issueCount.current`

2. **If issues > 0**:
   - **Classify scope**: scan issue file paths in the verify report
     - If ALL issues reference the same single file → `maxFixCycles = 5` (simple, localized)
     - Otherwise (multi-file or integration issues) → `maxFixCycles = 3` (hard limit per FR-009)
   - Check `failCount.fix < maxFixCycles` — if limit reached → BLOCKED
   - Check progress: `issueCount.current < issueCount.previous` (strict decrease, R-007). If no decrease → still counts as an attempt, `failCount.fix` incremented
   - Dispatch `apeekkit.fix` with issue list
   - After fix → dispatch PHASE_VERIFY again (loop back)
   - Increment `failCount.fix`
   - Update `issueCount.previous = issueCount.current`

3. **If issues == 0** → advance to PHASE_DONE

### Step 10 — Journal Updates (FR-006, US5)

After **every** step (success, failure, skip):

1. **Append checklist entry** to orchestration.md:
   ```markdown
   - [x] PHASE_PLAN → apeekkit.plan (success, 2026-03-11T14:35:00Z)
   ```

````

Or for failures:

```markdown
- [ ] PHASE_IMPLEMENT → apeekkit.implement (failure, 2026-03-11T15:00:00Z) — artifact missing
```

**Extended breadcrumb fields** (append after the base format above):

- `~duration`: approximate wall-clock time for the step (e.g., `~45s`)
- `artifact: X`: the primary artifact file from the sub-agent's YAML response
- `decisions: N`: count of decisions from the sub-agent's YAML response
- `error: "reason"`: for failures, the reason from the sub-agent or artifact validation

Full extended example:

```markdown
- [x] PHASE_PLAN → apeekkit.plan (success, 2026-03-11T14:35:00Z, ~45s, artifact: plan.md, decisions: 3)
- [ ] PHASE_IMPLEMENT → apeekkit.implement (failure, 2026-03-11T15:00:00Z, ~120s, error: "artifact missing")
```

**With `--metrics`** — append metrics breadcrumb after base format:

```markdown
- [x] PHASE_PLAN → apeekkit.plan (success, 2026-03-11T14:35:00Z, ~45s, artifact: plan.md, decisions: 3) [metrics: ctx=2.1K, resp=1.8K]
```

Where `ctx` = context prompt chars (K = /1000), `resp` = response chars. These are compact proxies for token consumption visible in the journal.

2. **Update JSON state block** at end of file:
   - Update `currentPhase`
   - Append to `completedSteps`
   - Update `failCount` and `issueCount` if applicable
   - Update `updatedAt` timestamp

3. **State block format** (per `contracts/orchestration-state.md`):
   ```
   <!-- ORCHESTRATION_STATE
   {
     "version": 1,
     ...updated state...
   }
   -->
   ```

### Step 11 — Completion

When `currentPhase` reaches `PHASE_DONE`:

1. Mark all remaining pipeline checklist items in orchestration.md as `[x]` (except PHASE_FOLLOWUP)
2. Update state: `currentPhase: "PHASE_DONE"`, `updatedAt: now()`
3. **Finalize .apeek-kit-version**: Append completion date to `FEATURE_DIR/.apeek-kit-version`:
   ```
   completed: {ISO8601 timestamp}
   ```
4. Report summary:

   ```
   ✅ Pipeline complete for {featureName}

   📋 Route: {route}
   📊 Steps: {completedSteps.length} completed, {skippedPhases.length} skipped
   🔧 Fix iterations: {failCount.fix}
   📁 Artifacts:
   - spec.md ✓
   - plan.md ✓
   - tasks.md ✓
   - ui/*.md ✓ (if UI route)
   - verification/report.md ✓
   - orchestration.md ✓
   ```

   **Observations summary** (if `{featureDir}/verification/observations.md` exists):
   - Count observations by severity: `grep -c "^\- \[medium" observations.md` etc.
   - If any medium-severity observations exist, list them explicitly:
     ```
     📋 Agent observations: {total} ({medium_count} medium, {low_count} low, {info_count} info)
     Medium:
     - [plan] server/src/commands/token.ts — broadcast target:'all', spec says owner-only
     - [implement] server/src/commands/alert.ts — create/update validation asymmetry
     ```
   - If no observations file exists — omit this block entirely

5. **Present Step 12 proposals** — optional post-pipeline actions (audit, doc sync, GitHub).

6. **Metrics report** (DEFAULT-ON, skip only if `--no-metrics`):

   After the base summary, compute and output metrics table:

   ```
   📊 Pipeline Metrics:

   | Phase | Agent | Duration | Context | Response | Attempt |
   |-------|-------|----------|---------|----------|---------|
   | PHASE_SPECIFY | apeekkit.specify | 45s | 1.2K | 2.8K | 1 |
   | PHASE_PLAN | apeekkit.plan | 62s | 3.1K | 4.2K | 1 |
   | PHASE_TASKS | apeekkit.tasks | 38s | 2.8K | 3.5K | 1 |
   | PHASE_IMPLEMENT | apeekkit.implement | 480s | 3.9K | 1.1K | 1 |
   | PHASE_VERIFY | apeekkit.verify | 150s | 2.2K | 1.4K | 1 |
   | PHASE_FIX | apeekkit.fix | 90s | 2.5K | 0.9K | 1 |
   | PHASE_VERIFY | apeekkit.verify | 120s | 2.2K | 1.2K | 2 |
   | **TOTAL** | — | **985s** | **17.9K** | **15.1K** | — |

   Estimated tokens: ~5.1K in / ~4.3K out (chars ÷ 3.5)
   Wall-clock: 16m 25s
   Fix cycles: 1
   ```

   Also **write metrics to file** `{FEATURE_DIR}/orchestration-metrics.json`:

   ```json
   {
     "featureId": "{FEATURE_ID}",
     "route": "{ROUTE}",
     "apeekKitVersion": "{SHA}",
     "startedAt": "{ISO8601}",
     "completedAt": "{ISO8601}",
     "totalDurationSec": 985,
     "fixIterations": 1,
     "phases": [
       {
         "phase": "PHASE_SPECIFY",
         "agent": "apeekkit.specify",
         "durationSec": 45,
         "contextPromptChars": 1200,
         "responseChars": 2800,
         "status": "success",
         "attempt": 1
       }
     ],
     "totals": {
       "durationSec": 985,
       "contextPromptChars": 17900,
       "responseChars": 15100,
       "phaseCount": 7,
       "estimatedInputTokens": 5114,
       "estimatedOutputTokens": 4314
     }
   }
   ```

   This file enables cross-run comparison: diff two `orchestration-metrics.json` files to see which command changes improved/degraded efficiency.

7. **Anomaly Detection** (DEFAULT-ON, skip only if `--no-metrics`):

   After writing `orchestration-metrics.json`, compare current run against historical baseline to flag suspiciously fast or shallow phases. Output anomalies as warnings in orchestration.md (non-blocking — signals for human review, not automatic blockers).

   **7a. Collect baseline**:

   1. Glob adjacent features for metrics files: `specs/*/orchestration-metrics.json`
   2. Filter by similarity heuristic:
      - Same `route` (BACKEND_ONLY / UI_NO_FIGMA / UI_WITH_FIGMA / DOCS_ONLY)
      - Task count within ±50% of current run's task count
      - Exclude incomplete runs (status != "PHASE_DONE")
   3. Require minimum 3 similar runs for baseline; if fewer → skip anomaly detection, log: `"Baseline too small ({N} runs), anomaly detection skipped"`
   4. Compute per-phase statistics:
      - `median_durationSec` per phase
      - `median_contextPromptChars` per phase
      - `median_responseChars` per phase

   **7b. Detect anomalies** (per phase):

   For each phase in current run, compare against baseline:

   - **Duration anomaly**: if `current.durationSec < 0.4 × baseline.median_durationSec` → flag `phase_too_fast`
     - Rationale: rushed agent runs are 2-3× faster than baseline, indicating shallow scan
   - **Response anomaly**: if `current.responseChars < 0.3 × baseline.median_responseChars` → flag `phase_response_too_small`
     - Rationale: small response = agent returned early, likely dropped sections
   - **Context anomaly**: if `current.contextPromptChars > 2.0 × baseline.median_contextPromptChars` → flag `context_bloat`
     - Rationale: indicates prompt is getting longer over time, agent may hit attention limits

   **7c. Verify-specific anomalies** (PHASE_VERIFY only):

   Additional checks specific to verify phase:

   1. **Issue count anomaly**: grep `{FEATURE_DIR}/verification/report.md` for severity counts. If `critical + high < 1` for non-trivial feature (≥10 tasks) → flag `verify_no_findings_suspicious`
      - Rationale: large features with zero critical/high issues are statistically unusual
   2. **Files reviewed anomaly**: grep report.md for file references. If `files_mentioned < 0.3 × files_in_diff` → flag `verify_partial_scope`
      - Rationale: verify should touch most changed files
   3. **Behavioral sections presence**: grep for `Journey Tracing`, `Handler Consistency`, `Persistence Contracts`, `Wire Completeness`. If any missing → flag `behavioral_sections_missing`
      - Note: orchestrate.md Step 5e-ter already has a focused re-dispatch gate for this; Anomaly Detection is a second-layer safety net

   **7d. Write anomalies to orchestration.md**:

   Append `## Anomalies Detected` section with flagged items:

   ```markdown
   ## Anomalies Detected (non-blocking)

   | Phase | Anomaly | Current | Baseline (median) | Deviation | Severity |
   |-------|---------|---------|-------------------|-----------|----------|
   | PHASE_VERIFY | phase_too_fast | 30s | 95s | -68% | warning |
   | PHASE_VERIFY | verify_partial_scope | 2 files | ~15 files | -87% | critical |
   | PHASE_VERIFY | behavioral_sections_missing | 0/4 | 4/4 | — | critical |

   **Action**: Consider manual re-review of PHASE_VERIFY. These signals suggest the agent may have returned prematurely.
   ```

   Also append to orchestration-metrics.json under `anomalies` array:

   ```json
   {
     "anomalies": [
       {
         "phase": "PHASE_VERIFY",
         "type": "phase_too_fast",
         "currentValue": 30,
         "baselineMedian": 95,
         "deviation": -0.68,
         "severity": "warning",
         "message": "PHASE_VERIFY duration (30s) is 68% faster than baseline median (95s) for similar features"
       }
     ]
   }
   ```

   **7e. Exit behavior**:

   - Anomalies are **non-blocking warnings**, not errors
   - Pipeline continues to PHASE_DONE regardless
   - Anomalies surface in final orchestration.md summary for user attention
   - Critical anomalies (≥1 "critical" severity) add a note to the summary output:
     `⚠️ {N} critical anomalies detected — recommend manual re-review of flagged phases`

   > **Rationale**: 055 run had verify phase 2.6× faster than baseline, reviewed 2/15 changed files, and dropped all behavioral sections — but pipeline marked PHASE_DONE successfully. Mechanical anomaly detection would have flagged all three, giving human reviewer objective signal to investigate before accepting "done" status.

### Step 12 — Post-Pipeline Proposals

After PHASE_DONE (or PHASE_EPIC_DONE in epic mode), the orchestrator presents **optional next steps** to the user. These are NOT executed automatically — the user chooses which to run.

**12a. Detect context for proposals:**

1. Collect all files changed during the run:
   - Single mode: `filesChanged` from orchestration.md state
   - Epic mode: union of `git diff --name-only {firstCommitSha}^..HEAD`
2. Detect affected domains by scanning changed file paths:
   - `shared/types.ts` or `server/src/migrations.ts` → SessionState migration detected
   - `src/hooks/use*.ts` → new/modified hooks
   - `src/components/*.tsx` → new/modified components
   - `server/src/commands/*.ts` → WS command changes
   - `server/src/ai/` → AI tool changes
3. Scan spec.md (all sub-specs in epic mode) for issue references: `#(\d+)`
4. Check `gh` CLI availability: `which gh && gh auth status 2>/dev/null`

**12b. Present proposal menu:**

After the pipeline completion summary, output a numbered menu of optional actions:

```
📋 Optional follow-up steps:

  1. Follow-up: Doc Sync   — Update CLAUDE.md (SessionState versions, Recent Changes), backlog statuses
  2. Follow-up: GitHub      — Comment on GitHub issues #{list}
  3. Skip             — Complete without additional steps

Which steps to run? (numbers separated by commas, e.g.: 1,2)
```

**Conditional items** — include only when relevant:
- Item 1 (doc sync): Shown if any of these detected:
  - SessionState version bump (migration files changed)
  - New hooks/components created
  - Issue references in spec (`#NN`)
  - Stale `## Recent Changes` in CLAUDE.md (placeholder entries)
- Item 2 (GitHub): Shown only if `gh` CLI available AND issue references found
- Item 3 (skip): Always shown

**12c. Execute selected actions:**

User responds with numbers (e.g., "1,2" or "all" or "skip"). For each selected:

**Action 1: Doc Sync** — execute directly (no sub-agent needed):

1. **CLAUDE.md SessionState Version History**:
   - `grep "SESSION_STATE_VERSION" shared/types.ts` → extract current version
   - Compare with last version in CLAUDE.md version table
   - If newer → append row(s): `| v{N} | {featureId} | {summary from data-model.md} |`

2. **CLAUDE.md Recent Changes**:
   - Remove stale placeholder entries (lines matching `Added [if applicable`)
   - Append: `- {featureId}: {1-line summary}`

3. **Backlog issue status sync**:
   - For each `#(\d+)` referenced in spec.md:
     - Search `docs/backlog/*.md` for the issue number
     - If found with status 🔴 OPEN or ❓ NEEDS VERIFY → update to `✅ FIXED ({commitSha})`

4. **Documentation scope advisory** (log only, no auto-edit):
   - New hooks not in `docs/hooks.md` → log: `"📝 docs/hooks.md: add {name}"`
   - New components not in `docs/components.md` → log: `"📝 docs/components.md: add {name}"`

5. **Commit**:
   ```
   git add CLAUDE.md docs/backlog/
   git commit -m "docs({featureId}): post-pipeline doc sync"
   ```

6. **Write Follow-Up Checklist** to orchestration.md:
   ```markdown
   ## Follow-Up Checklist (auto-generated)
   - [x] CLAUDE.md: SessionState version table updated
   - [x] CLAUDE.md: Recent Changes updated
   - [x] Backlog: issue statuses updated
   - [ ] docs/hooks.md: add useVoiceInput (manual)
   - [ ] docs/components.md: add TextInputOverlay (manual)
   - [ ] Verify fixes in production
   - [ ] Close GitHub issues after verification
   ```

**Action 2: GitHub Issues** — execute directly:
- For each issue `#N` from spec.md:
  ```
  gh issue comment {N} --body "Implemented in {featureId} ({commitSha}).
  Changes: {1-line summary from spec}
  Auto-generated by apeek-kit orchestrate."
  ```
- Do NOT auto-close — leave for manual verification after deploy
- Log each: `"📋 Commented on #{N}"`

**Action 3: Skip** — do nothing, pipeline complete.

**12d. "all" shortcut:**

If user responds with "all" or "*" → run actions 1 + 2 (all available).

**12e. Idempotency:**

If follow-up was already run (detected by `## Follow-Up Checklist` in orchestration.md), show:
```
ℹ️ Follow-up already executed. Repeat? (y/n)
```

> **Design rationale**: Follow-ups are _proposed_, not forced. The user controls what runs after the pipeline. Doc sync keeps project state consistent; GitHub sync connects pipeline results to issue tracker. Both are independent and can be run in any combination.

## Idempotency (Constitution X, SC-004)

- On restart, **always** read state from orchestration.md first
- Do NOT recreate existing artifacts
- Resume from the current phase, not from the beginning
- If completedSteps shows a sub-step done, skip it on resume
- Append-only journal: never delete or rewrite existing entries

### Resume Version Check

On every resume (`--resume` or restart):

1. Compute current apeek-kit version: `git -C {apeek-kit-root} rev-parse --short HEAD`
2. Read `apeekKitVersion` from orchestration.md JSON state block
3. If they differ → log WARNING in Step Log: `"apeek-kit version changed: {old} → {new}. Command behavior may differ from initial run."`
4. Continue execution (version change is informational, not blocking)

## Error Handling

| Situation                            | Action                                         |
| ------------------------------------ | ---------------------------------------------- |
| Feature dir not found, specify fails | Abort with clear error                         |
| Sub-agent fails once                 | Retry once (failCount.retries)                 |
| Sub-agent fails twice                | Set BLOCKED, report                            |
| Artifact missing after phase         | Retry phase once                               |
| Fix cycle no progress × 3            | Set BLOCKED, report                            |
| Phase divergence (state vs disk)     | Use conservative, add journal note             |
| Checklist incomplete                 | Block before implement, report unchecked items |
| Unknown route                        | Run specify first, then detect                 |

## Blocked State

When `currentPhase = "BLOCKED"`:

1. Update orchestration.md with block reason
2. Report to user:

   ```
   ⛔ Pipeline BLOCKED at {phase}
   Reason: {reason}

   Suggested actions:
   - {specific suggestion based on block reason}
   - Run /apeekkit.orchestrate --resume after resolving
   ```

3. Do NOT attempt further phases

---

## Epic Mode (default)

The orchestrator runs in **epic mode by default**: it decomposes the feature into multiple sub-specs, each running a full pipeline. If the feature is too small for decomposition, `apeekkit.decompose` auto-downgrades to single-spec mode (returns 1 spec). Use `--single` to skip decompose for trivially small features.

> **CRITICAL**: Epic mode runs **autonomously to completion**. The orchestrator MUST NOT stop, summarize, or ask the user for input between specs. The ONLY valid stop conditions are: PHASE_EPIC_DONE (success) or BLOCKED (failure). Any other stop is a bug.

### Flag Validation

1. **`--specs N`** requires epic mode (default). If `--specs` with `--single` → error: "--specs and --single are mutually exclusive"
2. **`--specs N`** must be in range [2, 5]:
   - N > 5 → error: "Too many specs. Split into separate epics or use --specs ≤ 5"
   - N = 1 → error: "For a single spec use --single"
   - N < 1 → error: "Invalid --specs value"
3. **Default (no flags)** → epic mode, auto decompose (decomposer decides target 2-5)
4. **`--single`** → skip decompose, run standard pipeline (Steps 2-11)

### Epic Step 0 — Mode Detection

Before Step 1 (Bootstrap), determine mode:

1. Parse flags from `$ARGUMENTS`:
   - If `--single` present → set `epicMode = false` (forced single-spec)
   - Otherwise → set `epicMode = true` (default: epic)
   - If `--specs N` present → parse N, validate range [2, 5]
2. If resuming (`--resume`):
   - Check for `epic-orchestration.md` in FEATURE_DIR
   - If found and contains `"mode": "epic"` → set `epicMode = true`
   - If NOT found → set `epicMode = false` (was single-spec run)
   - Read epic state: `currentSpec`, `totalSpecs`, `specStates`

> **Rationale**: Epic mode is default because data shows single-spec with >30 tasks degrades quality (8.0/10 vs 8.8/10 epic). Decompose auto-downgrades to single if feature is small enough (returns 1 spec). `--single` is an explicit opt-out for trivial features.

### Epic Step 1 — PHASE_DECOMPOSE

After Bootstrap (Step 1) establishes FEATURE_DIR:

1. **Check for existing epic.md**:
   - If exists → skip decompose, parse spec list from epic.md
   - If not → proceed with decompose

2. **Dispatch apeekkit.decompose**:

   ```
   result = runSubagent("apeekkit.decompose", {
     prompt: buildContextPrompt({
       task: "Decompose feature into sub-specs: {description}" +
             (specsN ? " --specs " + specsN : ""),
       featureName: "{featureName}",
       featureDir: "{absoluteFeatureDir}",
       route: "UNKNOWN",
       previousSteps: [],
       suppressHandoffs: true
     })
   })
   ```

3. **Parse decompose result**:
   - Read `epic.md` → extract spec list (names, dirs, dependencies, **source:** paths)
   - Extract `epicType` from `**Epic Type**:` field in epic.md (VERTICAL/HORIZONTAL/MIXED)
   - Count specs returned

4. **Downgrade check**:
   - If decompose returned 1 spec → **downgrade to single-mode pipeline**:
     - Log: "⚠️ Task does not require decomposition. Switching to standard mode."
     - Continue with standard pipeline (Steps 2-11) for the single spec
     - Do NOT create epic-orchestration.md
     - EXIT epic flow

5. **Initialize epic-orchestration.md**:
   - Read `.apeekkit/templates/epic-orchestration-template.md`
   - Replace placeholders with feature info and spec list
   - Initialize `specStates` from parsed epic.md (include `source` path per spec if present)
   - Set `currentSpec: 1`, `totalSpecs: N`
   - Store `epicType` (VERTICAL/HORIZONTAL/MIXED) in JSON state
   - If `--specs` was provided, store in `requestedSpecs`

6. **Validate artifacts**:
   - `epic.md` exists and contains spec list
   - `data-model-epic.md` exists
   - `shared-contracts/` directory exists with at least `types.md`

### Epic Step 1.5 — PHASE_RESEARCH_EPIC

After PHASE_DECOMPOSE completes and epic-orchestration.md is initialized:

1. **Check for existing shared-research.md**:
   - If `{FEATURE_DIR}/shared-research.md` exists and is >200 bytes → skip, log: `"✅ shared-research.md already exists — skipping PHASE_RESEARCH_EPIC"`
   - Mark `researchEpicArtifact` in JSON state, advance to PHASE_SPECIFY_ALL

2. **Dispatch apeekkit.research-epic**:

   ```
   result = runSubagent("apeekkit.research-epic", {
     prompt: buildContextPrompt({
       task: "{featureName} — {epic domain from epic.md} --epic-dir {absoluteFeatureDir}",
       featureName: "{featureName}",
       featureDir: "{absoluteFeatureDir}",
       route: "UNKNOWN",
       previousSteps: [],
       suppressHandoffs: true
     })
   })
   ```

3. **Validate artifact**:
   - Check `{FEATURE_DIR}/shared-research.md` exists and is >200 bytes
   - If missing → retry once with same prompt
   - If still missing → log WARNING: `"⚠️ shared-research.md not created. Sub-specs will proceed without shared research."` — do NOT block epic
   - Record `researchEpicArtifact` in JSON state (path or null)

4. **Record in epic-orchestration.md**:
   ```
   - [x] PHASE_RESEARCH_EPIC → apeekkit.research-epic (success, {timestamp}, artifact: shared-research.md)
   ```

> **Context discipline**: Do NOT read shared-research.md content into orchestrator context. Pass the path to sub-specs; they read it in their own context window.

---

### Epic Step 1.6 — PHASE_SPECIFY_ALL

After PHASE_RESEARCH_EPIC completes:

> **Goal**: All sub-specs write their spec.md BEFORE any implementation starts. Each spec-N's specify sees spec-1..N-1's spec.md, enabling cross-spec awareness at specification time.

1. **Check epicPhase in JSON state**:
   - If `epicPhase = "impl_loop"` → all specifies already done, skip to Epic Step 2
   - Otherwise → proceed

2. **For each spec in order** (where `spec NOT IN specifyCompleted`):

   **2a. Build Prior Specs Context** (for spec N>1):
   ```
   For each M in specifyCompleted:
     Read first 80 lines of {specDir-M}/spec.md
     Extract: spec name, FR list (## Functional Requirements section), Key Entities
   ```
   Format as injection block (≤2000 chars total across all prior specs):
   ```markdown
   ## Prior Specs Context

   ### Spec {M}: {specName}
   **FRs**: FR-001 {text}, FR-002 {text}, ...
   **Key Entities**: {entity1}, {entity2}
   **Adds to SessionState**: {field names or "none"}
   ```

   **2b. Build context prompt** — standard 5b format PLUS:
   - Add `## Prior Specs Context` section (from 2a, only for spec N>1)
   - Add `## Shared Research` note: `"Shared research available at: {FEATURE_DIR}/shared-research.md — read it for existing codebase context"`
   - Epic context (2b) as usual

   **2c. Dispatch specify**:
   ```
   runSubagent("apeekkit.specify", {
     prompt: buildContextPrompt({ task: "Create spec for: {specDescription from epic.md}" })
   })
   ```

   **2d. Validate**:
   - Check `{specDir}/spec.md` exists and >100 bytes
   - Add spec number to `specifyCompleted` in JSON state
   - Record in epic-orchestration.md step log

3. **After all specs specified**:
   - Set `epicPhase = "impl_loop"` in JSON state
   - Record: `"- [x] PHASE_SPECIFY_ALL → {N} specs specified ({timestamp})"`
   - Log: `"✅ PHASE_SPECIFY_ALL complete — all {N} specs specified. Starting implementation loop."`

> **⛔ NO CLARIFY INTERCEPTOR in PHASE_SPECIFY_ALL**: Specs may have `## Open Questions` entries — that is expected and correct. Plan Phase 0.7 handles them. Do NOT pause the specify loop for user questions.

---

### Epic Step 2 — Spec Execution Loop

> **DO NOT STOP between specs.** After each spec completes → integrate → next spec. No summaries, no user prompts, no pauses.

For each spec in order (from `specStates` where `status != "completed"`):

**2a. Create sub-feature directory**:

- Path: `FEATURE_DIR/phase-{N}-{slug}/`
- If directory already exists → skip creation

**2b. Build epic context for sub-spec**:
The context prompt for each sub-spec's pipeline includes additional epic info:

```markdown
## Epic Context

- **Epic Feature**: {featureName}
- **Epic Type**: {epicType} (VERTICAL/HORIZONTAL/MIXED)
- **This is Spec {N} of {totalSpecs}**: {specName}
- **Spec Dir**: {absoluteSpecDir}
- **Epic Dir**: {absoluteFeatureDir} (contains epic.md, data-model-epic.md, shared-contracts/)
- **Previous Specs**: {list of completed specs with summaries}

### Source Document (this spec)

{If this spec has a `Source:` field in epic.md:}
- **Source**: {absolute path to source document}
- Read this document for authoritative feature details — epic.md description is a summary only.

{If no Source field → omit this section}

### Shared Contracts

{content of shared-contracts/types.md — first 500 chars}

### Data Model Plan (this spec)

{relevant section from data-model-epic.md}

### Integration Contracts (this spec)

{Extract rows from `## Integration Contracts` in epic.md where THIS spec is owner or consumer.}
{If no Integration Contracts section or no rows for this spec → omit this section.}

### Decisions So Far

{## Decisions section from epic-orchestration.md — last 10 entries}

### Integration Notes

{## Integration Notes section from epic-orchestration.md}

### Shared Research

{If `{FEATURE_DIR}/shared-research.md` exists:}
- **Shared research available at**: `{FEATURE_DIR}/shared-research.md`
- Read it for existing codebase context: types, commands, behavioral invariants, patterns.
- This file covers the codebase baseline BEFORE this epic. Do NOT treat it as describing what will be built.

{If shared-research.md does not exist → omit this section}

### Common Requirements (cross-cutting)

{Full content of "## Common Requirements for All Specs" from epic.md — do NOT truncate}

> ⚠️ These requirements apply to THIS spec. Verify compliance before completion.
> Follow the shared contracts. If you must deviate, document the change clearly.
```

**2c. Run sub-spec pipeline**:

Each sub-spec MUST be run as **separate sequential Agent tool calls** — one per phase. Do NOT merge phases into a single agent call.

**Required dispatch sequence** (each numbered step is a separate `runSubagent()` call):

```
1.  Route detection on {specDir}/spec.md     → determine route (spec.md already exists from PHASE_SPECIFY_ALL)
2.  runSubagent("apeekkit.plan", ...)          → plan.md + research.md + data-model.md
3a. [if UI_WITH_FIGMA] runSubagent("apeekkit.figma-extract", ...) → figma-extract/_index.md
3b. [if UI_WITH_FIGMA] runSubagent("apeekkit.ui", ... --from-extract) → ui/_index.md
3c. [if UI_NO_FIGMA] runSubagent("apeekkit.ui-plan", ...) → ui/_index.md
3d. ⛔ Post-PHASE_UI gate: verify figma-extract ran (if UI_WITH_FIGMA), re-dispatch if missing
4.  runSubagent("apeekkit.tasks", ...)         → tasks.md
4b. [if not --lite/--no-review] runSubagent("apeekkit.tasks-review", ...) → blind reverse-engineering check
4c. ⛔ Pre-implement gate: [if not --lite/--no-review] check `test -f {specDir}/verification/tasks-review.md` — if missing, dispatch 4b now
5.  runSubagent("apeekkit.implement", ...)     → code changes
6.  [if UI route] runSubagent("apeekkit.implement-ui", ...) → UI styling
7.  git add -A && git commit                 → checkpoint commit
8.  runSubagent("apeekkit.verify-structural") + runSubagent("apeekkit.verify-behavioral") + merge → verification/report.md  ← ⛔ MANDATORY
9.  [if UI route] runSubagent("apeekkit.verify-ui", ...) → UI verification
9b. [if not --lite/--no-audit] runSubagent("apeekkit.audit-spec", ...) → deep semantic audit (PHASE_AUDIT)
10. [if issues] runSubagent("apeekkit.fix", ...) → fix cycle
```

**Step 1** (not a runSubagent — local computation): spec.md already exists from PHASE_SPECIFY_ALL. Scan it for UI keywords + Figma URL regex (same as Step 3). Store route in sub-spec's orchestration.md. This determines whether steps 3, 6, 9 execute.

**Step 3 routing** — same yield as single-spec Step 8:
- `UI_WITH_FIGMA` → **yield `needs_agents`** with figma-extract + ui (same YAML as Step 8 point 3). Top-level dispatches and resumes the epic sub-spec pipeline from Step 4.
- `UI_NO_FIGMA` → execute apeekkit.ui-plan inline (no Agent tool needed — single context is fine)
- `BACKEND_ONLY` → skip

> **Epic yield handling**: When epic sub-spec pipeline yields `needs_agents`, the top-level
> dispatches the agents, then resumes the SAME sub-spec pipeline (not the whole epic).
> After resume, the sub-spec continues from Step 4 (PHASE_TASKS).

**⛔ PHASE MERGING PROHIBITION**: Do NOT combine steps 1-4 into a single agent call. Do NOT combine steps 5-9. Each numbered step above is a SEPARATE `runSubagent()` dispatch (when not skipped by route). Merging phases causes verify to be skipped — this is a known recurring failure mode (observed in runs 027, 031, 032, 033).

Key differences for sub-spec pipeline:

- Skip bootstrap (directory already created)
- **spec.md already exists** (written in PHASE_SPECIFY_ALL) — start from route detection + PHASE_PLAN
- Feature description comes from `epic.md` spec description
- Context prompt includes epic context (2b) including `### Shared Research` pointer
- **Command file injection**: Each `runSubagent()` call MUST follow step 5b-bis — run `build-agent-prompt.sh` to write `/tmp/apeekkit-{agentName}-prompt.txt`, then reference this file in `## Command Instructions`. This is NOT optional for sub-spec pipelines. Without command file content, agents miss critical execution logic (e.g., implement's phase-orchestrator mode, verify's behavioral checks). PreToolUse hook enforces this — dispatch without file reference is blocked.
- On completion (PHASE_DONE) → return to epic loop, proceed to PHASE_INTEGRATE
- On BLOCKED → return to epic loop with failure

**⛔ VERIFY ENFORCEMENT**: PHASE_VERIFY is MANDATORY for every sub-spec. The sub-spec pipeline MUST NOT return PHASE_DONE without `verification/report.md` existing on disk. The tsc+tests gate at PHASE_INTEGRATE is NOT a substitute — it only catches compilation/test regressions, not FR coverage gaps, wiring gaps, or behavioral issues.

**⛔ UI PHASE ENFORCEMENT** (FIX-012): For sub-specs with route `UI_WITH_FIGMA` or `UI_NO_FIGMA`:
1. After step 5 (implement), check that `{specDir}/ui/_index.md` exists on disk.
   If missing → the UI phase (step 3) was skipped. Log: `"⛔ UI sub-spec has no ui/_index.md. Dispatching apeekkit.ui now."` and dispatch step 3 before proceeding.
2. After step 6 (implement-ui), grep component files for `[TEXT_TODO]` markers.
   Any remaining `[TEXT_TODO]` → Figma text was not extracted. Log warning and continue (non-blocking, but visible in journal).
3. This check exists because epic mode has historically skipped UI phases silently, leading to invented UI text content (see FIX-012).

**2c-gate. Post-pipeline completion checks** (before returning to epic loop):
After the sub-spec pipeline returns, before marking the spec as `completed`:

1. **VERIFY gate**:
   - Check `{specDir}/verification/report.md` exists on disk AND is >500 bytes (not a stub)
   - If missing or stub: Log `"⛔ PHASE_VERIFY skipped. Dispatching verify now."` → dispatch verify-structural + verify-behavioral + merge
   - If verify produces issues → dispatch `apeekkit.fix`, then re-verify (standard fix cycle)
2. **AUDIT gate** (skip if `--lite` or `--no-audit`):
   - Check `{specDir}/verification/report-audit.md` exists on disk
   - If missing: Log `"⛔ PHASE_AUDIT skipped. Dispatching apeekkit.audit-spec now."` → dispatch
3. Only after all gates pass → mark spec as `completed`

> **Note**: TASKS_REVIEW gate is at step 4c (pre-implement), NOT here. Running tasks-review post-implement is useless — it's a prevention tool, not an audit tool.

**2d. Update epic state after sub-spec**:

- Mark spec as `completed` or `blocked` in `specStates`
- Advance `currentSpec`
- Update `epic-orchestration.md`

### Epic Step 3 — PHASE_INTEGRATE

After each completed sub-spec:

0. **Verification gate** (before compilation):
   - Check: `{specDir}/verification/report.md` exists on disk (`test -f`) AND is >500 bytes
   - **If exists** AND contains parseable issue summary → proceed to compilation gate
   - **If NOT exists or is a stub (<500 bytes)**:
     a. **⛔ BLOCKED — no fallback.** Log: `"⛔ verification/report.md missing or stub. Running PHASE_VERIFY now."`
     b. Dispatch `apeekkit.verify` for this sub-spec (behavioral runs by default)
     c. After verify completes → re-check report exists. If still missing → BLOCKED permanently.
     d. If verify found issues → dispatch `apeekkit.fix`, then re-verify (standard fix cycle from Step 9)
     e. Once report confirmed → proceed to compilation gate

   > **Why no fallback**: The previous fallback (tsc + import check) caught 0 bugs in 12 runs. It gave false confidence while letting RC-11 wiring gaps through. Full verify with FR coverage matrix is the only effective check. This gate is the last line of defense — do not weaken it.

1. **Compilation gate**:
   - Run `npx tsc -b --noEmit`
   - If fails → record integration failure, attempt quick fix, re-check
   - If still fails → BLOCKED

2. **Test gate**:
   - Run `npm test`
   - If fails → record integration failure
   - Assess: test failures in newly added tests vs. regressions
   - If regressions → BLOCKED

3. **Cross-audit** (for specs 2+):
   - Dispatch `apeekkit.cross-audit` with context and `--full` flag:
     ```
     runSubagent("apeekkit.cross-audit", {
       prompt: buildContextPrompt({
         task: "Cross-audit completed specs: --full " + completedSpecNumbers.join(" "),
         featureName: "{featureName}",
         featureDir: "{absoluteFeatureDir}",
         route: route,
         previousSteps: completedSteps.slice(-5),
         suppressHandoffs: true,
         extraContext: "shared-contracts/: {FEATURE_DIR}/shared-contracts/\ndata-model-epic.md: {FEATURE_DIR}/data-model-epic.md"
       })
     })
     ```
     The `--full` flag runs both technical (CONTRACT_DRIFT, structural) AND behavioral (data leaks, journey breaks) passes.
     Note: `--deep` is omitted here for speed — per-spec integration uses domain-based agents.
     The final cross-audit in PHASE_EPIC_DONE uses `--full --deep` for thorough analysis.
   - Cross-audit checks:
     - Do implemented interfaces match `shared-contracts/` definitions? (CONTRACT_DRIFT)
     - Are there type conflicts or signature mismatches across specs?
     - Were SessionState migrations applied in correct order per `data-model-epic.md`?
     - Are any contracts declared but not yet implemented? (CONTRACT_MISSING)
     - Are there data visibility leaks between specs? (DATA_LEAK — behavioral)
     - Are there broken user journeys spanning completed specs? (JOURNEY_BREAK — behavioral)
   - If CONTRACT_DRIFT detected:
     - If implementation is correct and contract outdated → update `shared-contracts/`
     - If implementation deviates incorrectly → flag for fix in current spec

3b. **Cross-audit artifact gate** (structural enforcement — ADR-011):
   After cross-audit dispatch, verify artifact exists:
   ```bash
   test -s "{featureDir}/cross-audit.md"
   ```
   - If missing AND specNumber ≥ 2 → **HARD BLOCK**: `"⛔ cross-audit.md missing after PHASE_INTEGRATE. Cross-spec wiring bugs undetected."` Set `currentPhase = "BLOCKED"`.
   - If exists → proceed.

   > **Why structural gate**: LLM-orchestrator skipped cross-audit in run 031-v1 (attention decay). Per-spec verify found 2/8 bugs; cross-audit found 6/8 including 2 CRITICAL (employee endpoints on admin router). Cross-audit is not optional for epic mode.

4. **Update ## Decisions section in epic-orchestration.md**:
   - Record key architectural decisions from this spec
   - Format: `D{NNN} | spec {N} | {summary} | {timestamp}`

5. **Update ## Integration Notes section in epic-orchestration.md**:
   - What was implemented (files created/modified)
   - Which interfaces from shared-contracts/ are now closed (implemented)
   - Which interfaces remain open (for future specs)

6. **Record in epic-orchestration.md**:

   ```
   - [x] PHASE_INTEGRATE_{N} (tsc: ✓, tests: ✓, cross-audit: T technical + B behavioral issues, 2026-03-11T14:40:00Z)
   ```

   Update JSON state: add to `integrationResults`

7. **Checkpoint commit**:

   After all gates pass (tsc ✓, tests ✓, cross-audit ✓):
   1. Stage all changes: `git add -A`
      (Safe: epic mode runs autonomously, no concurrent human changes)
   2. Create commit:

      ```
      git commit -m "feat({featureId}): spec {N}/{totalSpecs} — {specName}

      {top 3 decisions from this spec}
      Tests: all passing"
      ```

   3. Record `commitSha` in `specStates[N-1]` of epic-orchestration.md JSON state
   4. If `git commit` fails (no git, nothing to commit) → log WARNING, continue

   On `--resume`: if spec has `commitSha` and status `completed` → confirmed done, skip.

### Epic Step 4 — Failure Handling

If a sub-spec reaches BLOCKED:

1. Record in `epic-orchestration.md`:
   ```
   - [ ] PHASE_SPEC_{N} → BLOCKED (reason, timestamp)
   ```
2. Mark spec as `blocked` in `specStates`
3. **Stop the epic** — do NOT proceed to next spec
4. Report:

   ```
   ⛔ Epic BLOCKED at Spec {N}: {specName}
   Reason: {reason from sub-spec}

   Completed: {completed_count}/{totalSpecs} specs

   Suggested actions:
   - Fix the issue in phase-{N}-{slug}/
   - Run /apeekkit.orchestrate --resume to continue
   ```

### Epic Step 5 — PHASE_EPIC_DONE

> **⛔ MANDATORY GATE**: After the LAST spec's PHASE_INTEGRATE completes, the orchestrator MUST execute Epic Step 5 BEFORE outputting any summary or completion message. Do NOT jump from "last spec done" directly to "✅ Epic complete". Epic Step 5 contains mandatory cross-audit and dead code scan. Skipping this step is a known recurring failure (observed in runs 033, 034).

When all specs complete and all integrations pass:

1. **Dead code scan** (all sub-spec files):
   - For each new `.ts`/`.tsx` file created across ALL sub-specs:
     - Skip: test files (`*.test.ts`, `*.test.tsx`), barrel files (`index.ts`)
     - Check: is file imported by at least one non-test file?
       `grep -rl "from.*/{stem}" src/ server/src/ --include="*.ts" --include="*.tsx" | grep -v ".test."`
     - If NOT imported → WARNING: `"⚠️ Dead code: {file} — created but never imported"`
   - Record count in final report: `Dead code warnings: {N}`
   - Does NOT block pipeline — informational only

2. **⛔ MANDATORY: Run final cross-audit** across all specs:

   This is a SEPARATE `runSubagent()` call — do NOT skip, do NOT merge with dead code scan or summary.

   ```
   runSubagent("apeekkit.cross-audit", {
     prompt: buildContextPrompt({
       task: "Cross-audit all specs: --full --deep " + specDirs.map(s => s.number).join(" "),
       featureName: "{featureName}",
       featureDir: "{absoluteFeatureDir}",
       route: route,
       previousSteps: completedSteps.slice(-5),
       suppressHandoffs: true
     })
   })
   ```

   The `--full` flag runs both technical + behavioral passes.
   The `--deep` flag uses pass-based agent strategy for behavioral audit (~67% more findings vs domain-based).
   Output goes to `FEATURE_DIR/cross-audit.md` (technical) + `FEATURE_DIR/cross-audit-behavioral.md` (behavioral).

   **Cross-audit gate**: After dispatch, verify `{FEATURE_DIR}/cross-audit.md` exists on disk and is >200 bytes.
   If missing → log `"⛔ Cross-audit did not produce output. Re-dispatching."` → retry once.
   If still missing after retry → log WARNING and continue (non-blocking, but recorded as pipeline gap).

3. **Summary gate**: Before outputting the completion summary, verify:
   - `{FEATURE_DIR}/cross-audit.md` exists on disk (from step 2 above)
   - If missing → log `"⛔ Summary blocked: cross-audit.md missing. Epic Step 5 point 2 was skipped. Dispatching now."` → dispatch cross-audit → verify output → then proceed
   - This is the LAST gate before completion — ensures cross-audit cannot be bypassed

4. Update `epic-orchestration.md`: set all items to `[x]`
5. Report summary:

   ```
   ✅ Epic complete for {featureName}

   📋 Mode: epic ({totalSpecs} specs)
   📊 Specs completed: {totalSpecs}/{totalSpecs}
   🔧 Integration checks: {integrationResults.length} passed
   🗒️ Decisions recorded: {decisions.length}
   ⚠️ Dead code warnings: {deadCodeCount}
   📁 Artifacts:
   - epic.md ✓
   - data-model-epic.md ✓
   - shared-contracts/ ✓
   - epic-orchestration.md ✓ (includes ## Decisions + ## Integration Notes)
   - phase-1-*/orchestration.md ✓ (DONE)
   - phase-2-*/orchestration.md ✓ (DONE)
   ...
   ```

### Epic Step 6 — Post-Pipeline Proposals

After PHASE_EPIC_DONE, present the same proposal menu as Step 12 (single mode). Epic-specific differences:

1. **Scope**: `filesChanged` collected via `git diff --name-only {firstCommitSha}^..HEAD` across ALL sub-specs
2. **Issue references**: Scanned from ALL sub-spec `spec.md` files (union of all `#NN`)
3. **Doc sync**: Summary in CLAUDE.md covers all sub-specs; follow-up checklist written to `epic-orchestration.md`
4. **Audit**: Run against the top-level FEATURE_DIR (covers all sub-specs)

All other behavior (menu presentation, action execution, idempotency) identical to Step 12.

### Epic Resume Logic

On `--resume` with epic mode:

1. Read `epic-orchestration.md` → parse JSON state
2. **Run State Reconciliation (Step 4a, epic mode)** — cross-check each spec's JSON status against disk artifacts and git log. Update stale statuses before proceeding.
3. Find `currentSpec` and its status (after reconciliation):
   - If `currentSpec` is `completed` and integration not done → run PHASE_INTEGRATE
   - If `currentSpec` is `in-progress` → resume sub-spec pipeline from its `orchestration.md`
   - If `currentSpec` is `blocked` → retry sub-spec (if manually fixed)
   - If `currentSpec` is `not-started` → start it
4. Continue epic loop from that point

**Source of truth hierarchy**:

1. `epic-orchestration.md` JSON state → which spec is active (after reconciliation with disk)
2. `phase-N-*/orchestration.md` → which phase is active within that spec
3. Disk artifacts + git log → ground truth for what actually happened
4. On conflict → **disk is authoritative over JSON state** (state may be stale from crashed run)

### Epic Dry-Run

If `--dry-run` + `--epic`:

```
🔍 Dry-run (epic mode) for {featureName}
Requested specs: {N | auto}
Flags: {--interactive if set}
Planned steps:
  0. PHASE_DECOMPOSE → apeekkit.decompose
  1. PHASE_RESEARCH_EPIC → apeekkit.research-epic (shared-research.md)
  2. PHASE_SPECIFY_ALL → apeekkit.specify × N (all specs before implementation)
  3. PHASE_SPEC_1 → plan → tasks → impl → verify (spec.md already written)
  4. PHASE_INTEGRATE_1 → tsc + tests + cross-audit
  5. PHASE_SPEC_2 → plan → tasks → impl → verify
  6. PHASE_INTEGRATE_2 → tsc + tests + cross-audit
  ...
  N. PHASE_EPIC_DONE → final cross-audit
```
````
