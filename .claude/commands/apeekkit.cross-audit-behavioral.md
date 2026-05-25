---
description: Perform behavioral cross-feature analysis — user journeys, business rules, permissions, UI ownership, and state lifecycle conflicts across multiple specs.
---

## User Input

```text
$ARGUMENTS
```

You **MUST** consider the user input before proceeding (if not empty).
User input should contain feature numbers to audit (e.g., `005 007 008 009`, `005-009`, `*`).

### Depth Flag

Parse `$ARGUMENTS` for `--deep` flag before passing feature numbers to setup script:

- `--deep` → Use **pass-based** agent splitting (slower, ~67% more findings). See "Agent Strategy" below.
- (no flag) → Use **domain-based** agent splitting (faster, good for first pass).

Strip the flag from arguments before passing to the setup script.

## Language

All **produced project documentation** (new files you create or updates you write into markdown docs) MUST be written in **English**.

Source operational artifacts MUST remain in English:

- Commands (`.claude/commands/**`)
- Memory (`.apeekkit/memory/**`)
- Document templates (`.apeekkit/templates/**`)

Do **NOT** translate product/service names, technology names, library/framework names, acronyms, or other proper technical terms—keep their original spelling.

## Goal

Analyze **behavioral, conceptual, and security** cross-feature coherence across N feature specifications. This includes:

- User journey conflicts and impossible workflows
- Business rule contradictions
- Permission model gaps and data visibility leaks
- UI ownership collisions
- State lifecycle assumptions
- **Conceptual product-level contradictions** (feature promises that conflict at UX level)
- **Data visibility/security gaps** (what data leaks to whom)
- **End-to-end workflow gaps** (multi-step user workflows that span 3+ features)
- **Domain mechanics completeness** (game/business rules referenced but never defined)
- **Scale/limits gaps** (unbounded growth, missing caps, cleanup gaps)

Output a structured `cross-audit-behavioral.md` with spec-level AND code-level evidence.

## Operating Constraints

- Output is written to `FEATURE_DIR/cross-audit-behavioral.md`
- Each finding MUST include **spec evidence** (quotes from spec.md of both features) AND should include **code evidence** where implementation exists
- Findings without any evidence are marked [UNVERIFIED] and ranked lower
- Load `spec.md` for all features. Also load `plan.md`, `data-model.md` when they exist — they contain critical behavioral contracts (persistence, FK cascades, limits)

## Execution Steps

### 1. Setup

Run `.apeekkit/scripts/bash/cross-audit-setup.sh --json --behavioral <feature-numbers>` from repo root. Parse JSON for:

- `REPO_ROOT`, `CURRENT_BRANCH`, `FEATURE_DIR`
- `AUDIT_TARGETS[]` — array of feature objects with paths
- `WARNINGS[]` — any setup warnings
- `TARGET_COUNT` — number of resolved targets

If `AUDIT_TARGETS` is empty or has fewer than 2 entries, abort with error: "Cross-audit requires at least 2 features."

### 1b. Scale-Aware Routing

Based on `TARGET_COUNT`, select execution strategy:

| Targets  | Strategy               | Rationale                                                                            |
| -------- | ---------------------- | ------------------------------------------------------------------------------------ |
| **2–5**  | **DIRECT**             | All specs fit in context. Full 5-pass analysis in single context.                    |
| **6–15** | **SCENARIO-CLUSTERED** | Build action×domain matrix → cluster by user action → per-cluster behavioral agents. |
| **16+**  | **SCENARIO-PHASED**    | Same as SCENARIO-CLUSTERED but parallel dispatch + cross-cluster scenario stitching. |

#### DIRECT strategy (2–5 targets)

Skip to Step 2. All subsequent steps execute as-is (backward compatible).
Agent strategy (domain-based vs pass-based) selected by `--deep` flag as before.

#### SCENARIO-CLUSTERED strategy (6–15 targets)

Execute Steps 1c–1g below, then skip to Step 8 (Save to Memory).

#### SCENARIO-PHASED strategy (16+ targets)

Same as SCENARIO-CLUSTERED, but in Step 1f dispatch cluster agents in **parallel**, and add cross-cluster scenario stitching in Step 1g.

---

### 1c. Shallow Behavioral Extraction (SCENARIO-CLUSTERED/PHASED only)

For each target in `AUDIT_TARGETS`, read **only**:

- `spec.md` first 60 lines (user stories, scope, roles)
- `epic.md` first 30 lines if spec.md missing (epic overview)

Extract per feature (~300 chars each):

- **Feature number + name**
- **Actor(s)**: GM, player, all, system
- **User actions**: what the user does (e.g., "moves token", "casts spell", "toggles door")
- **State touched**: what state changes (e.g., "token.x/y", "sheet.hp", "fog.explored")
- **UI areas claimed**: sidebar tab, toolbar slot, dialog, canvas overlay
- **depends-on**: from frontmatter

Store as `featureBehaviors[]`.

### 1d. Build Action×Domain Matrix (SCENARIO-CLUSTERED/PHASED only)

Cross-reference `featureBehaviors[]` to build a matrix:

**Rows**: Concrete user actions (derived from extracted user actions)
**Columns**: Features that are affected by that action

Example:

```
| User Action           | Features Affected                        |
|-----------------------|------------------------------------------|
| Token moves           | canvas, visibility, fog, initiative, triggers |
| Character takes damage| sheet, death-saves, effects, conditions, vision |
| GM switches page      | pages, fog, walls, tokens, lighting, pins |
| Spell cast            | spellbook, effects, concentration, sheet  |
```

**Key rule**: A feature is "affected" if the action changes state it owns OR the action's result depends on state it owns — even without explicit `depends-on`.

### 1e. Cluster by Scenario (SCENARIO-CLUSTERED/PHASED only)

Group matrix rows into scenario clusters:

1. For each row (user action), collect all affected features → this is a natural cluster
2. Merge overlapping clusters: if cluster A and B share ≥2 features → merge
3. If a merged cluster has >8 features, keep the two largest non-overlapping sub-clusters
4. Features not in any action row → group into "infrastructure" cluster
5. Target: 2–6 features per cluster, each cluster centered on a user journey

Output: `scenarioClusters[]` — each with a scenario name, feature numbers, and the triggering actions.

Log:

```
Scenario clusters: {N} from {TARGET_COUNT} features
  "Combat Flow": 014, 019, 037, 046 (actions: damage, death-saves, initiative, vision)
  "Map Interaction": 039, 045, 046 (actions: token move, wall draw, fog toggle)
  "Character Management": 003, 004, 011, 017 (actions: level up, equip, cast spell)
```

### 1f. Per-Cluster Behavioral Audit (SCENARIO-CLUSTERED/PHASED only)

For each scenario cluster, dispatch an **Agent** subagent with:

**Prompt structure**:

```
## Behavioral Cross-Audit: Scenario "{scenarioName}"

Features: {feature_numbers}
Triggering actions: {action_list}
Repo root: {REPO_ROOT}

### Task

Perform a FULL behavioral cross-audit on these {N} features, focused on the "{scenarioName}" user journey.

For each feature, read:
- spec.md (or epic.md + phase-*/spec.md for epics)
- plan.md, data-model.md if they exist

Then execute ALL 5 behavioral passes:

**Pass A — Pairwise Conflicts**: For each feature pair, check journey×journey, rule×rule, permission×permission, UI×UI, state×state conflicts.

**Pass B — Data Visibility**: For every shared entity, check: initial sync filtered by role? Broadcasts filtered? Private data in shared containers?

**Pass C — End-to-End Journeys**: Define 2-3 end-to-end workflows within this scenario. Trace each step through code. Find gaps, atomicity issues, missing handoffs.

**Pass D — Domain Mechanics**: Identify triggers/events referenced but never defined. Half-specified workflows.

**Pass E — Scale & Limits**: Enumerate enforced vs missing limits. Check cleanup paths.

### QA Gate

After generating findings, re-verify every CRITICAL and HIGH:
- Re-read cited code lines
- Check for false positives (handled elsewhere?)
- Remove confirmed false positives with note

### Output Format

Return as markdown:

## Scenario: {scenarioName}

### Finding BF-{N}: {title}
**Type**: {type} | **Severity**: {severity} | **Features**: {numbers}
**Spec Evidence**: {quote from spec.md}
**Code Evidence**: `{file}:{line}` — {code quote}
**Description**: {what and why}

End with:
### Scenario Summary
| Type | Count | Critical | High | Medium | Low |
...
QA: {N} false positives removed
```

**For SCENARIO-CLUSTERED**: dispatch agents sequentially.
**For SCENARIO-PHASED**: dispatch agents in **parallel**.

### 1g. Merge and Cross-Cluster Stitching (SCENARIO-CLUSTERED/PHASED only)

Collect findings from all cluster agents. Then:

1. **Deduplicate**: Same `file:line` evidence → keep higher severity
2. **Cross-cluster journey check** (PHASED only): For features that appear in 2+ clusters, check if any cluster agent found different issues for the same feature — merge and cross-reference
3. **Cross-cluster scenario gaps**: Check matrix for user actions that span 3+ clusters — these are highest-risk workflows. If no cluster fully covered them, note as `JOURNEY_GAP` finding.
4. **Re-rank**: Findings affecting 3+ clusters → bump severity by one level (max CRITICAL)
5. **Compile**: Merge all scenario sections into final `cross-audit-behavioral.md`

Proceed to Step 8 (Save to Memory), then Step 9 (Write Output), Step 10 (Report).

---

### 2. Load Memory

Search MCP Memory for prior behavioral cross-audit results:

```
mcp_memory.search_nodes("behavioral-cross-audit")
```

If found, use prior findings as baseline to detect NEW findings vs previously known.

### 3. Load Specs & Artifacts

For each target in `AUDIT_TARGETS`:

- Read `spec.md` (required — already validated by setup script)
- Read `data-model.md` if it exists — extract entity limits, FK cascades, persistence contracts
- Read `plan.md` headers if it exists — extract architectural decisions that create behavioral contracts

### 4. Extract Behavioral Model

For each feature, extract from `spec.md`:

**a) User Stories & Journeys** — parse user stories into structured journeys:

- Journey steps (action sequence)
- Preconditions (what state must exist before journey starts)
- Postconditions (what state changes after journey completes)
- Actor (which role performs the journey: DM, player, all)

**b) Business Rules** — extract explicit and implicit rules:

- Visibility rules (who sees what, under what conditions)
- Calculation rules (dice mechanics, formulas, ordering)
- Validation rules (constraints, limits, required fields)
- Scope claims (e.g., "fog hides ALL elements" — what is "all"?)

**c) Permission Model** — extract access control:

- Action → role mapping (who can do what)
- Data → role mapping (who can see/edit what)
- Implicit assumptions (e.g., "only DM can..." without explicit check)

**d) UI Ownership** — extract UI element claims:

- Exclusive claims (this feature owns this UI slot)
- Shared claims (this feature adds to a shared UI area like toolbar)
- Modal/panel behavior (what opens, when, does it block?)
- Platform-specific UI (desktop sidebar vs mobile bottom sheet — count tabs/slots)

**e) State Lifecycle Assumptions** — extract state dependencies:

- What state this feature assumes exists (from other features)
- What state this feature creates/modifies/deletes
- Lifecycle expectations (persist across X? cleaned up when Y?)
- **Persistence contracts** (what MUST be saved to DB vs in-memory only)

**f) Domain Mechanics References** — extract references to external domain rules:

- Rules referenced but not defined (e.g., "on death", "concentration save", "attack of opportunity")
- Mechanics that span multiple features without a single authoritative definition
- Triggers/events that are declared but never emitted

### 5. Cross-Behavioral Analysis

Use **Agent subagents** when analyzing 4+ features. Strategy depends on `--deep` flag:

**Domain-based** (default — fast first pass):

- Split features into 3 domain groups (e.g., core/session, character system, map/UI/content)
- Each agent loads specs + code for its domain, extracts behavioral models, finds intra-domain issues
- Good for: initial audit, smaller codebases, quick iteration
- Weakness: misses cross-domain cascade issues, systematic filtering gaps, handler-by-handler patterns

**Pass-based** (`--deep` — thorough audit, ~67% more findings):

- Agent 1: **Pass B** — systematic handler-by-handler data visibility audit (read ALL WS/API handlers, check every broadcast/response for role filtering)
- Agent 2: **Pass C** — end-to-end journey tracing (define 7+ workflows, trace step-by-step through code, find gaps/atomicity/error-recovery issues)
- Agent 3: **Passes A + D + E** — pairwise conflicts, domain mechanics completeness, scale/limits enumeration
- Each agent receives the full baseline of known findings to avoid duplication
- Good for: thorough audit, security-sensitive codebases, pre-release review
- Strength: catches cross-cutting concerns (data leaks across domains, cascade cleanup between domains, unbounded growth patterns)

#### Pass A: Pairwise Analysis

For each feature pair (A, B):

**a) Journey × Journey**:

- Does journey A's precondition conflict with journey B's postcondition?
- Can both journeys be active simultaneously? If so, do they fight for exclusive UI or state?
- Does completing journey A make journey B impossible or broken?

**b) Business Rule × Business Rule**:

- Same action governed by different rules in A vs B?
- Same domain concept defined differently?
- Scope claims overlap? (A says "hides ALL", B says "visible to ALL" — what wins?)

**c) Permission × Permission**:

- Feature A restricts access to resource R, but feature B accesses R without checking?
- Different role models for the same resource?
- One feature grants implicit access that another feature assumes is denied?

**d) UI Ownership × UI Ownership**:

- Two features claim exclusive ownership of same UI slot?
- Conflicting modal behaviors (both want to show modal on same trigger)?
- Tab/slot count overflow (desktop sidebar has N tabs, but N+M features need tabs)?
- **Platform parity**: feature accessible on desktop but absent on mobile (or vice versa)?

**e) State Lifecycle × State Lifecycle**:

- Feature A soft-deletes data that feature B assumes always exists?
- Feature A modifies state that is an invariant for feature B?
- Different cleanup/persistence expectations for same state?
- **Persistence mismatch**: spec says "MUST persist" but no DB table exists?

#### Pass B: Data Visibility & Security

For every data entity that crosses feature boundaries:

1. **Initial state sync**: What data is sent to client on connect/reconnect? Is it filtered by role?
2. **Real-time updates**: Are broadcasts filtered per-recipient role? (Check: join filters vs update broadcasts — inconsistency = leak)
3. **Private data in shared containers**: Private items (whisper rolls, GM notes) stored in shared containers (chat array, page.notes) — are they filtered on read?
4. **Cross-page data exposure**: Multi-page apps — does the client receive data for pages/screens it hasn't visited?

For each potential leak, verify in code:

- Check the initial state handler (session:joined, connect, etc.)
- Check the real-time broadcast handler (token:created, sheet:updated, etc.)
- Compare filtering logic between the two — inconsistencies are findings

5. **Cross-feature handler consistency**: Compare handler patterns ACROSS feature boundaries for same-category operations:
   - **Broadcast targets**: Do all CRUD handlers across features use consistent broadcast targets for similar operations?
   - **Validation patterns**: Do similar handlers across features validate input consistently?
   - **Dirty marker conventions**: Are dirty markers set consistently across features for similar entity types?
   - **Error response format**: Do handlers across features return errors in the same shape?

   Finding type: `HANDLER_DRIFT` (severity: MEDIUM — pattern inconsistency across features, not data corruption)

#### Pass C: End-to-End User Journeys

Define 3–5 critical end-to-end user workflows that span 3+ features. For each:

1. **List all steps** and which features they touch
2. **Identify handoff points** between features
3. **Check for gaps**: Is there a step that no feature covers? Is there a transition that requires the user to do 3+ manual actions that should be one?
4. **Check atomicity**: Multi-step operations that should be atomic but aren't (e.g., "cast spell" = spend slot + set concentration + add effect = 3 separate commands with no rollback)

Example workflows to check (adapt to project domain):

- New user → create account → join session → play → reconnect → resume
- GM prep → create map → place tokens → configure NPCs → start combat → resolve combat → rest
- Player character → level up → equip gear → cast spell → take damage → concentration save → death saves

#### Pass D: Domain Mechanics Completeness

Identify domain concepts referenced across specs but never fully defined:

1. **Collect all domain triggers/events** mentioned in any spec (e.g., "on death", "on critical hit")
2. **Check if each trigger has**: (a) a definition of when it fires, (b) an implementation that emits it, (c) at least one consumer
3. **Identify domain workflows** that are half-specified: some steps defined, others assumed
4. **Cross-check limits**: one spec says "recommended 100", another tests with 200 — are they aligned?

#### Pass E: Scale & Limits

1. **Enumerate all enforced limits** (from code: MAX\_\*, size checks, array caps)
2. **Enumerate all entities WITHOUT limits** (tokens per page, drawings per page, file uploads per session)
3. **Check cleanup paths**: when entity is deleted, are all related files/records cleaned up? Check actual file paths vs assumed paths
4. **Check persistence contracts**: spec says "MUST persist" → verify DB table exists, loadSession restores it, flushDirty saves it

### 6. Verify Findings

For each potential finding:

1. **Spec evidence** (required for non-LOW severity):
   - Quote the specific FR/US/acceptance criteria from BOTH specs that conflict
   - Show the contradiction explicitly

2. **Code evidence** (required for CRITICAL/HIGH — strongly recommended for all):
   - Use Grep/Read to find `file:line` showing the conflict in code
   - For data leaks: show both the filtering code AND the non-filtering code
   - If code doesn't exist yet, note as [PRE-IMPLEMENTATION]

3. **No evidence** → mark [UNVERIFIED], set severity to LOW max

### 7. QA Self-Verification

**CRITICAL STEP — do NOT skip.**

After generating all findings, re-verify every CRITICAL and HIGH finding:

1. **Re-read the exact code lines** cited in evidence. Confirm the code actually says what the finding claims.
2. **Check for false positives**: Does the code handle the issue elsewhere? Is there a middleware, guard, or migration that addresses it?
3. **Check counts**: If finding says "N out of M are broken", recount. Off-by-one errors in audit findings erode trust.
4. **Merge related findings**: If two findings share the same root cause, link them with cross-references. Keep both if they have different fix paths; merge if fixing one automatically fixes the other.
5. **Remove false positives** with explicit note of why they were removed.

### 8. Classify and Rank

Assign each finding:

- **Type**: CONFLICT | DEPENDENCY | DRIFT | OVERLAP | DATA_LEAK | JOURNEY_BREAK | DOMAIN_GAP | SCALE_GAP | HANDLER_DRIFT
- **Severity**: CRITICAL | HIGH | MEDIUM | LOW
  - CRITICAL: data loss (persistence missing), data integrity (broken cascades), security (private data leaks to wrong role)
  - HIGH: user sees broken behavior, impossible user journey, domain mechanic undefined but referenced, cleanup path broken
  - MEDIUM: semantic drift causing user confusion, minor permission inconsistency, missing limits, platform parity gap, HANDLER_DRIFT (cross-feature handler pattern inconsistency)
  - LOW: cosmetic inconsistency, edge-case journey break, spec-vs-code limit mismatch

### 9. Save to Memory

```
mcp_memory.create_entities([{
  name: "behavioral-cross-audit:{branch}",
  entityType: "behavioral-cross-audit",
  observations: [
    "features: {feature_list}",
    "strategy: {DIRECT|SCENARIO-CLUSTERED|SCENARIO-PHASED}",
    "clusters: {cluster_count} (if applicable)",
    "conflicts: {count}",
    "data_leaks: {count}",
    "journey_breaks: {count}",
    "domain_gaps: {count}",
    "scale_gaps: {count}",
    "drifts: {count}",
    "date: {ISO date}",
    "false_positives_removed: {count}"
  ]
}])
```

### 10. Write Output

Load `.apeekkit/templates/cross-audit-behavioral-template.md` and fill all sections. Write to `FEATURE_DIR/cross-audit-behavioral.md`.

For SCENARIO-CLUSTERED/PHASED: include a `## Scenario Clusters` section before findings showing the action×domain matrix and cluster assignments.

### 11. Report

Output summary to user:

```
═══ Behavioral Cross-Feature Audit Complete ═══
Strategy: {DIRECT|SCENARIO-CLUSTERED|SCENARIO-PHASED}
Features analyzed: N {(in K scenario clusters) if applicable}
Findings: M total (C critical, H high, M medium, L low)
  CONFLICT: N
  DATA_LEAK: N
  JOURNEY_BREAK: N
  DOMAIN_GAP: N
  SCALE_GAP: N
  DRIFT: N
  DEPENDENCY: N
QA: F false positives removed, R findings re-verified

Written to: {FEATURE_DIR}/cross-audit-behavioral.md
```

## Context

$ARGUMENTS
