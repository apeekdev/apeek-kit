---
description: Perform cross-feature dependency and conflict analysis across multiple feature specs.
---

## User Input

```text
$ARGUMENTS
```

You **MUST** consider the user input before proceeding (if not empty).
User input should contain targets to audit. Accepts mixed inputs:

- Feature numbers: `005 007 008 009`, `005-009`, `*` (all specs incl. archive)
- Paths: `specs/045-*`, `docs/fixes/`, `docs/adr/`, `docs/backlog/tech-debt-*`
- Mix freely: `045 046 docs/fixes/ docs/adr/007-*`

## Mode Selection

Parse `$ARGUMENTS` for mode flags **before** passing feature numbers to the setup script:

- `--behavioral` → **Delegate entirely** to `apeekkit.cross-audit-behavioral` command with remaining arguments (including `--deep` if present). Do NOT execute any steps below.
- `--full` → Execute ALL steps below (technical pass), then execute `apeekkit.cross-audit-behavioral` with same feature numbers (and `--deep` if present). After both complete, append the behavioral findings section to `FEATURE_DIR/cross-audit.md` under a `## Behavioral Findings` heading.
- `--deep` → Pass through to behavioral command. Switches agent strategy from domain-based (fast) to pass-based (thorough, ~67% more findings). Can combine: `--behavioral --deep`, `--full --deep`.
- (no flag) → Execute steps below as-is (backward compatible, technical only).

Strip the mode flag from arguments before passing to the setup script.

## Language

All **produced project documentation** (new files you create or updates you write into markdown docs) MUST be written in **English**.

Source operational artifacts MUST remain in English:

- Commands (`.claude/commands/**`)
- Memory (`.apeekkit/memory/**`)
- Document templates (`.apeekkit/templates/**`)

Do **NOT** translate product/service names, technology names, library/framework names, acronyms, or other proper technical terms—keep their original spelling.

## Goal

Analyze cross-feature dependencies, conflicts, overlapping functionality, and pattern drift across N feature specifications. Output a structured `cross-audit.md` documenting all findings with code evidence.

## Operating Constraints

- Output is written to `FEATURE_DIR/cross-audit.md`
- Each finding MUST include `file:line` evidence from the actual codebase
- Findings without code evidence are marked [UNVERIFIED] and ranked lower

## Execution Steps

### 1. Setup

Run `.apeekkit/scripts/bash/cross-audit-setup.sh --json <feature-numbers>` from repo root. Parse JSON for:

- `REPO_ROOT`, `CURRENT_BRANCH`, `FEATURE_DIR`
- `AUDIT_TARGETS[]` — array of feature objects with paths
- `WARNINGS[]` — any setup warnings
- `TARGET_COUNT` — number of resolved targets

If `AUDIT_TARGETS` is empty or has fewer than 2 entries, abort with error: "Cross-audit requires at least 2 features."

### 1b. Scale-Aware Routing

Based on `TARGET_COUNT`, select execution strategy:

| Targets  | Strategy      | Rationale                                                                                     |
| -------- | ------------- | --------------------------------------------------------------------------------------------- |
| **2–5**  | **DIRECT**    | All specs fit in context. Proceed to Step 2 (current flow).                                   |
| **6–15** | **CLUSTERED** | Too many for single-context pairwise. Entity extraction → clustering → per-cluster agents.    |
| **16+**  | **PHASED**    | Full project audit. Same as CLUSTERED but with parallel dispatch and cross-cluster stitching. |

#### DIRECT strategy (2–5 targets)

Skip to Step 2. All subsequent steps execute as-is (backward compatible).

#### CLUSTERED strategy (6–15 targets)

Execute Steps 1c–1g below, then skip to Step 8 (Save to Memory).

#### PHASED strategy (16+ targets)

Same as CLUSTERED, but in Step 1f dispatch cluster agents in **parallel** (multiple Agent tool calls in one message), and add a cross-cluster pass in Step 1g.

---

### 1c. Shallow Entity Extraction (CLUSTERED/PHASED only)

For each target in `AUDIT_TARGETS`, read based on `type`:

**spec/epic targets**: read `spec` field path frontmatter + first 30 lines; `data_model` first 40 lines if exists; `shared-contracts/` listing if exists.

**fix/adr/backlog/doc targets**: read `primary` field path frontmatter + first 30 lines.

Extract per target (lightweight, ~200 chars each):

- **Number + name + type**
- **Entities created/modified**: type names, table names
- **Files modified**: from "Files" section, frontmatter, or fix body
- **depends-on / related spec**: from frontmatter (`branch:`, `spec:`, `depends-on:`)
- **WS commands added**: from spec or shared-contracts
- **SessionState version**: migration version if mentioned

Store as a structured list: `featureFingerprints[]`.

### 1d. Build Dependency Graph (CLUSTERED/PHASED only)

From `featureFingerprints[]`, build edges:

1. **Explicit dependency**: feature A lists `depends-on: [B]` → edge A→B
2. **Shared entity**: features A and B both mention same type/table → edge A↔B
3. **Shared file**: features A and B both modify same source file → edge A↔B
4. **Migration chain**: features with consecutive SessionState versions → ordered edge
5. **WS namespace overlap**: features with same WS command prefix (e.g., `wall:*`) → edge

### 1e. Cluster by Connectivity (CLUSTERED/PHASED only)

Group features into clusters using the dependency graph:

1. Find connected components (features linked by any edge type)
2. If a component has >8 features, split by strongest sub-grouping:
   - By WS command prefix domain (e.g., `token:*`, `sheet:*`, `fog:*`, `wall:*`)
   - By file path domain (e.g., `server/src/commands/`, `src/hooks/`, `src/lib/`)
3. Isolated features (no edges) → group into one "misc" cluster
4. Target: 2–5 features per cluster

Output: `clusters[]` — each with feature numbers, cluster name, shared entities list.

Log clustering result:

```
Clusters: {N} clusters from {TARGET_COUNT} features
  Cluster "lighting": 045, 046 (shared: Wall, FogState, visibility.ts)
  Cluster "sheets": 003, 004, 009, 011 (shared: CharacterSheet, sheet.ts)
  Cluster "misc": 020, 023 (no shared entities)
```

### 1f. Per-Cluster Deep Audit (CLUSTERED/PHASED only)

For each cluster, dispatch an **Agent** subagent with:

**Prompt structure** (follows orchestrate command-injection pattern):

```
## Cross-Audit: Cluster "{clusterName}"

Features: {feature_numbers}
Shared entities: {shared_entities_list}
Repo root: {REPO_ROOT}

### Task

Perform a FULL technical cross-audit on these {N} features.
For each feature, read:
- spec.md (or epic.md for epics, + phase-*/spec.md for sub-specs)
- plan.md if exists
- data-model.md if exists
- shared-contracts/ if exists

Then:
1. Extract entities, FK relationships, API endpoints, frontend state, patterns
2. Build pairwise dependency graph
3. Detect: CONFLICT, OVERLAP, DRIFT, DEPENDENCY, CONTRACT_DRIFT, CONTRACT_MISSING
4. Verify each finding in code with exact file:line evidence
5. Classify severity: CRITICAL / HIGH / MEDIUM / LOW

### Output Format

Return findings as a markdown section:

## Cluster: {clusterName}

### Finding F-{N}: {title}
**Type**: {type} | **Severity**: {severity} | **Features**: {numbers}
**Evidence**: `{file}:{line}` — {code quote}
**Description**: {what and why}

Repeat for each finding. End with:

### Cluster Summary
| Type | Count | Critical | High | Medium | Low |
...
```

**For CLUSTERED**: dispatch agents sequentially (one at a time).
**For PHASED**: dispatch agents in **parallel** (all cluster agents in one message using multiple Agent tool calls).

### 1g. Merge and Deduplicate (CLUSTERED/PHASED only)

Collect findings from all cluster agents. Then:

1. **Deduplicate**: If two findings reference the same `file:line` evidence → keep the higher-severity one
2. **Cross-cluster findings** (PHASED only): Check if any feature appears in multiple clusters (shouldn't happen, but defensive). If a shared entity spans clusters, note as a cross-cluster dependency.
3. **Re-rank**: Findings that affect 3+ features across clusters → bump severity by one level (max CRITICAL)
4. **Compile**: Merge all cluster sections into final `cross-audit.md`

Proceed to Step 8 (Save to Memory), then Step 9 (Write Output), Step 10 (Report).

---

### 2. Load Memory

Search MCP Memory for prior cross-audit results:

```
mcp_memory.search_nodes("cross-audit")
```

If found, use prior dependency graph as baseline to detect NEW findings vs previously known.

### 3. Load Target Artifacts

Each target has a `type` field from setup. Load artifacts based on type:

#### type: `spec`

1. Read `spec` file (path from target's `spec` field)
2. Read `plan` if `has_plan: true` (path from `plan` field)
3. Read `data_model` if `has_data_model: true` (path from `data_model` field)
4. Skim `research.md` headers if `has_research: true`
5. If `has_contracts: true`: read all `.ts` / `.md` from `contracts_dir`

#### type: `epic`

Same as `spec`, plus:

- Read `phase-*/spec.md` sub-specs (`sub_spec_count` tells how many)
- If `has_contracts: true`: read `shared-contracts/` — these are **source of truth** for cross-spec interface matching
- In Step 5, additionally check for CONTRACT_DRIFT

#### type: `fix`

1. Read the file (path from `primary` field)
2. Extract: **which spec/feature it fixes** (usually in header or `branch:` frontmatter), **files changed**, **root cause**
3. Cross-reference: does the fix contradict any spec's design? Does the fix address a known cross-audit finding?

#### type: `adr`

1. Read the file (path from `primary` field)
2. Extract: **decision made**, **alternatives rejected**, **which specs implement this decision**
3. Cross-reference: is the ADR actually followed in code? Do any specs contradict the decision?

#### type: `backlog`

1. Read the file (path from `primary` field)
2. Extract: **status**, **priority**, **entities/files mentioned**, **depends-on**
3. Cross-reference: does the backlog item conflict with or duplicate any active spec?

#### type: `doc`

1. Read the file (path from `primary` field)
2. Extract: any entities, patterns, or decisions mentioned
3. Treat as supplementary context (lower weight than spec/epic)

#### Extract from each target (regardless of type):

- **Entities**: database tables, models, types mentioned
- **FK relationships**: foreign keys, references between entities
- **API endpoints**: routes, controllers
- **Frontend state**: query keys, stores, shared hooks
- **Files touched**: source files mentioned or modified
- **Patterns used**: cache invalidation, error handling, architectural patterns

### 4. Build Dependency Graph

Cross-reference extracted data to identify:

**Shared Entities** — same entity appears in multiple features:

- Table name matches across data-model.md / schema references
- DTO types shared across feature boundaries

**FK Cross-Feature** — foreign key from one feature's entity to another's:

- `employees.positionId → positions` (008 → 007)
- `employees.departmentId → departments` (008 → 009)

**Shared Services** — same backend service/utility used across features:

- S3 service patterns, email service, etc.

**Shared Frontend State** — query keys, stores referenced across modules:

- `DEPARTMENTS_KEY` used in departments module AND positions module

### 5. Detect Conflicts

For each cross-feature relationship, check for:

**CONFLICT** — contradictory decisions:

- Different `onDelete` strategies for the same FK
- Different error handling for the same error type
- Incompatible DTO types for the same entity

**OVERLAP** — duplicated functionality:

- Same query/function implemented in multiple modules
- Same API endpoint logic duplicated

**DRIFT** — same problem solved differently:

- One feature uses presigned URLs, another uses public URLs
- One feature has application guard, another relies on DB constraint

**DEPENDENCY** — implicit coupling:

- Feature A assumes Feature B's data model unchanged
- Frontend cache keys not invalidated cross-feature

**CONTRACT_DRIFT** (epic mode only) — implementation deviates from shared contract:

- Interface signature mismatch (extra/missing fields, different types)
- Function return type changed vs contract definition
- Contract declares required field, implementation makes it optional

**CONTRACT_MISSING** (epic mode only) — contract declared but not implemented:

- Interface exists in `shared-contracts/` but no spec implements it yet
- Expected export not found in any completed spec's code

### 6. Verify in Code

For each finding, use Grep and Read to find **concrete evidence**:

- Exact `file:line` with code quote
- If evidence not found → mark [UNVERIFIED]

This step is MANDATORY. Findings based purely on spec analysis without code verification are second-class.

### 7. Classify and Rank

Assign each finding:

- **Type**: CONFLICT | OVERLAP | DRIFT | DEPENDENCY | CONTRACT_DRIFT | CONTRACT_MISSING
- **Severity**: CRITICAL | HIGH | MEDIUM | LOW
  - CRITICAL: contradictory FK constraints, data corruption risk, CONTRACT_DRIFT on SessionState / migration chain types
  - HIGH: duplicated logic with divergent behavior, missing cross-cache invalidation, CONTRACT_DRIFT on handler signatures / shared hooks
  - MEDIUM: pattern drift, type mismatches covered by structural typing, CONTRACT_DRIFT on UI component props, CONTRACT_MISSING for non-critical interfaces
  - LOW: cosmetic inconsistencies, naming conventions

### 8. Save to Memory

```
mcp_memory.create_entities([{
  name: "cross-audit:{branch}",
  entityType: "cross-audit",
  observations: [
    "features: {feature_list}",
    "strategy: {DIRECT|CLUSTERED|PHASED}",
    "clusters: {cluster_count} (if applicable)",
    "conflicts: {count}",
    "overlaps: {count}",
    "drifts: {count}",
    "dependencies: {count}",
    "date: {ISO date}"
  ]
}])
```

### 9. Write Output

Load `.apeekkit/templates/cross-audit-template.md` and fill all sections. Write to `FEATURE_DIR/cross-audit.md`.

For CLUSTERED/PHASED: include a `## Clustering` section before findings showing the dependency graph and cluster assignments.

### 10. Report

Output summary to user:

```
═══ Cross-Feature Audit Complete ═══
Strategy: {DIRECT|CLUSTERED|PHASED}
Features analyzed: N {(in K clusters) if applicable}
Findings: M total (C critical, H high, M medium, L low)
  CONFLICT: N
  OVERLAP: N
  DRIFT: N
  DEPENDENCY: N

Written to: {FEATURE_DIR}/cross-audit.md
```

## Context

$ARGUMENTS
