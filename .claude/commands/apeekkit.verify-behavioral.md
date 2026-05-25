---
description: Behavioral verification — journey tracing, handler consistency, persistence contracts, shared contracts fidelity, wire completeness. Module 2 of modular verify (ADR-011).
handoffs: []
---

## User Input

```text
$ARGUMENTS
```

You **MUST** consider the user input before proceeding (if not empty).

## Language

All **produced project documentation** MUST be written in **English**.
Source operational artifacts MUST remain in English.
Do **NOT** translate product/service names, technology names, library/framework names, acronyms.

## Context

This is the behavioral verification module, dispatched after `verify-structural` completes. It verifies that the feature works as a **coherent system**, not just that individual tasks are done.

## Inputs

- `{FEATURE_DIR}/spec.md` — user stories, acceptance scenarios
- `{FEATURE_DIR}/data-model.md` — entities, persistence requirements
- `{FEATURE_DIR}/contracts/` — API contracts (if exists)
- `{FEATURE_DIR}/verification/report-structural.md` — structural verification results (for context)
- Code files modified by this feature (from git diff)
- `shared/types.ts` — shared type definitions (for contract fidelity)

## Output

This module writes to `{FEATURE_DIR}/verification/report-behavioral.md`. The orchestrator merges per-module reports into `verification/report.md` after all modules complete.

## Prerequisites

1. Run `.apeekkit/scripts/bash/check-prerequisites.sh --json --require-tasks` from repo root. Parse FEATURE_DIR.
2. Determine merge base: `mergeBase=$(git merge-base HEAD main 2>/dev/null || echo "HEAD~20")`

## Behavioral Passes

### Pass 1 — Journey Tracing (16a)

Verify that user journeys from spec.md have complete code paths:

1. **Extract journeys**: Parse user stories (US-\*) from spec.md. For each US, identify the action sequence.
2. **Trace through code**: For each journey step, find the code path:
   - UI component → hook → WS message send → server handler → business logic → broadcast → client receive → state update → render
   - REST: UI component → fetch → Express route → handler → response → client state update → render
3. **Identify gaps**:
   - Step described in spec but no code path found → `journey_gap`
   - Code path exists but ends abruptly (handler doesn't broadcast, client doesn't handle) → `journey_incomplete`
   - Multi-step operation with no rollback/error recovery → `journey_non_atomic`
4. **Limit scope**: Only THIS feature's spec. Max 7 most critical journeys.

Issue types: `journey_gap` (high), `journey_incomplete` (high), `journey_non_atomic` (medium).

### Pass 2 — Handler Consistency (16b)

Verify handlers within this feature follow consistent patterns:

1. **Identify handlers**: From spec.md/contracts, extract WS command types. Find handler functions.
2. **Extract patterns**: Auth (requiredRole), broadcast target, dirty marker, error handling, response filtering.
3. **Detect internal drift**:
   - CRUD where Create/Update filter but Delete doesn't → `handler_inconsistent_filtering`
   - Some handlers validate, others don't → `handler_inconsistent_validation`
   - Mixed broadcast targets without rationale → `handler_inconsistent_broadcast`
   - Some mark dirty, others don't → `handler_inconsistent_persistence`
4. **Report only intra-feature drift**.

Issue severity: broadcast/filtering = high, validation/persistence = medium.

### Pass 3 — Persistence Contracts (16c)

Verify entities declared in spec/data-model are properly persisted:

1. **Extract persistence contracts**: From spec.md and data-model.md, identify entities that MUST be persisted.
2. **For each entity, verify**:
   - **Schema**: Prisma model exists or entity in SessionState with migration
   - **Save path**: `flushDirty` has case for entity's dirty marker
   - **Load path**: `loadSession` hydrates entity from DB (not hardcoded to empty)
3. **Check migration**: If entity modifies SessionState → migration function exists.

Issue types: `persistence_no_schema`, `persistence_no_save`, `persistence_no_load`, `persistence_no_migration` (all critical).

### Pass 4 — Shared Contracts Fidelity (16e)

**When to run**: Feature modified `shared/types.ts`, has `shared-contracts/`, or has WS event declarations in spec.md.

1. **Collect new/modified types** from `shared/types.ts` diff.
2. **Collect spec-side declarations** from shared-contracts/, spec.md, plan.md.
3. **Diff: implementation vs spec docs**:
   - Field in impl not in docs → `RC13_DRIFT` (medium)
   - Field in docs not in impl → `RC13_PHANTOM` (high)

Issue prefix: `C-` (C-001, C-002).

### Pass 5 — Wire Completeness (16f)

**When to run**: Feature added new WS types, REST endpoints, EventEmitter subclasses, setInterval/setTimeout.

**Step 1 — WS type inventory**:
For each new type in ClientMessage/ServerMessage unions:

- **Emitter scan**: grep ALL source workspaces for emission pattern. If 0 → `wire_no_emitter`
- **Consumer scan**: direction-aware grep. If 0 → `wire_no_consumer`

**Step 1b — Union Exhaustiveness**:
For each modified discriminated union:

- Extract all variant type values
- Find all consumers, extract handled variants
- Missing variants → `union_incomplete_handler` (high if new in this feature)

**Step 2 — REST endpoint inventory**:
New route paths → grep for callers. If 0 → `endpoint_orphan` (medium).

**Step 3 — Resource lifecycle audit**:

- `setInterval` without `clearInterval` → `resource_leak` (medium)
- EventEmitter without `removeAllListeners` → `listener_leak` (medium)
- Stateful constructor without paired destroy → `stateful_resource_leak` (medium)
- Class with cleanup but no cleanup method → `class_no_cleanup` (medium)

**Step 3b — Call-site cleanup reachability**:

- Class has cleanup method but 0 calls found at instantiation sites → `call_site_cleanup_missing` (high)
- Cleanup called only in error/rare path → `call_site_cleanup_unreachable` (medium)

Issue prefix: `W-` (W-001, W-002).

### Pass 6 — Flow Integration (16g)

**When to run**: Feature has UI components AND plan.md contains `## Navigation Implications` section.

**Purpose**: Verify that navigable relationships annotated in plan are implemented with UI paths in both directions. Catches data-model-implies-navigation gaps (e.g., `hasChildren=true` but no expand mechanism) and integration breaks (new feature disrupts existing navigation).

**Step 1 — Load Navigation Implications**:
Read plan.md `## Navigation Implications` table. For each row marked `navigable`:

- Extract: relationship, direction, expected UI path

**Step 2 — Verify annotated paths**:
For each navigable relationship:

- **Forward path**: grep for UI component/handler that navigates in the declared direction. If 0 → `flow_nav_missing`
- **Reverse path**: check that reverse direction also has a UI path. If 0 → `flow_nav_one_way`
- Example: `Page.parentId down → sidebar expand` — grep for expand/toggle handler in sidebar component for child pages

**Step 3 — Shape consistency check**:
For each new API endpoint:

- Compare backend response type (from service return type or Zod schema) with frontend expected type (from hook/query type)
- Structural mismatch (e.g., backend returns `{items}`, frontend expects `{plans}`) → `flow_shape_mismatch` (high)
- Calibrated against 029 cross-audit patterns: key name mismatches, flat vs nested progress objects, missing joins

**Step 4 — Event wiring check**:
For each SSE/WS event type in shared union:

- Verify frontend handler has a case/branch for this event type
- Missing case → `flow_event_unwired` (high)
- Calibrated against 030-H1: 5 SSE event types defined but frontend handler didn't process them

**Step 5 — Chain propagation**:
For each finding from Steps 2-4:

- Trace downstream impact: "if this navigation/shape/event is broken, what user journey breaks?"
- Escalate severity if chain length ≥ 2 (e.g., missing nav → user can't reach children → subtree invisible → CRITICAL)

Issue prefix: `F-` (F-001, F-002).

### Behavioral Summary (16d)

After all passes, output summary:

```
Behavioral Verification:
  Journey Tracing: {N} journeys traced, {gaps} gaps, {incomplete} incomplete
  Handler Consistency: {M} handlers checked, {drifts} inconsistencies
  Persistence Contracts: {K} entities checked, {missing} gaps
  Shared Contracts Fidelity: {N} types, {drift} RC13_DRIFT, {phantom} RC13_PHANTOM
  Wire Completeness: {W} wires, {dead} dead, {L} leaks
  Union Exhaustiveness: {U} unions, {incomplete} incomplete
  Flow Integration: {F} paths checked, {missing} gaps, {shape} mismatches, {unwired} events
  Total behavioral issues: {total}
```

## Report Generation

Write `{FEATURE_DIR}/verification/report-behavioral.md` with sections:

```markdown
## Behavioral Verification

### Journey Tracing

{journey results table}

### Handler Consistency

{handler results table}

### Persistence Contracts

{persistence results table}

### Contract Fidelity

{C-prefix issues}

### Wire Completeness (Pass 5)

{W-prefix issues}

### Behavioral Summary

{summary block}

### Behavioral Issues

{all V/C/W issues from this module}
```

## Critical Rules

1. **Anti-Hallucination**: If confidence < 80%, add `[UNCERTAIN]` to description
2. **Source of Truth**: Never invent SOT — if not found, `type: "none"`
3. **Intra-feature only**: Do NOT check cross-feature interactions (cross-audit's job)
4. **Evidence required**: Every issue must include `file:line` evidence
5. **Max 7 journeys**: Prioritize CRITICAL path tasks
6. **Conditional passes**: Skip Pass 4/5 if prerequisites not met (no shared types, no new WS types)
7. **Prefix consistency**: V- for task issues, C- for contract drift, W- for wire/resource issues

## Issue ID Generation

Issue IDs continue from structural module's registry. Read `verify_{feature_id}_issues` from MCP Memory to get `next_id`, then increment. Behavioral uses same V-prefix for behavioral issues, C-prefix for contract drift, W-prefix for wire/resource.
