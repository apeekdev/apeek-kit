---
description: Blind reverse-engineering review — reconstruct feature intent from tasks.md alone, compare with spec.md to find lost requirements and invented assumptions.
handoffs: []
---

## User Input

```text
$ARGUMENTS
```

## Language

All **produced project documentation** MUST be written in **English**.
Source operational artifacts MUST remain in English.
Do **NOT** translate product/service names, technology names, library/framework names, acronyms.

## Context

This phase runs after PHASE_TASKS and before PHASE_IMPLEMENT. It's a **blind test**: you receive tasks.md WITHOUT seeing spec.md first. You reconstruct what the feature does from tasks alone, then compare with spec to find gaps.

**Why blind**: If you read spec.md first, you'll confirm tasks match (confirmation bias). By reconstructing intent from tasks alone, you discover what tasks ACTUALLY communicate vs what spec INTENDED.

## Output

Write to `{FEATURE_DIR}/verification/tasks-review.md`. If gaps found → also output a patch list for tasks.md.

## Procedure

### Phase 1 — Blind Reconstruction (DO NOT read spec.md yet)

1. **Read ONLY** `{FEATURE_DIR}/tasks.md`
2. **Reconstruct** the feature from tasks alone. Write:

```markdown
## Blind Reconstruction (from tasks.md only)

### Feature Summary

{What does this feature do? 2-3 sentences.}

### User Journeys

{What can users do? List each end-to-end flow.}

### Data Model

{What entities exist? What fields? What relationships?}

### State Transitions

{What status/state changes exist? Who triggers them?}

### UI Components

{What screens/components? What do they display?}

### Concrete Values

{Badge variants, text labels, navigation paths, dimensions — anything specific mentioned in tasks}

### API Endpoints

{What endpoints? What do they do?}
```

3. **Flag uncertainties**: Mark anything you had to **guess** because tasks didn't specify it clearly:

```markdown
### Uncertainties (from tasks alone)

- [ ] Badge variants per role — not specified in any task
- [ ] Navigation target after creation — not clear which page/tab
- [ ] Deadline clearing — no task for removing deadline
```

### Phase 2 — Compare with Spec

4. **NOW read** `{FEATURE_DIR}/spec.md`
5. **Compare** section by section:

```markdown
## Gap Analysis

### Lost Requirements (in spec, NOT reconstructable from tasks)

| #   | FR     | Spec says                          | Tasks say                      | Severity                               |
| --- | ------ | ---------------------------------- | ------------------------------ | -------------------------------------- |
| 1   | FR-012 | PATCH DRAFT→ACTIVE with validation | No task for activation UI      | HIGH — user can't activate assessments |
| 2   | FR-004 | COLLEAGUE→success badge            | No variant mapping in any task | MEDIUM — implement will guess wrong    |

### Invented Assumptions (in tasks, NOT in spec)

| #   | Task | Assumes                        | Spec says                | Risk                    |
| --- | ---- | ------------------------------ | ------------------------ | ----------------------- |
| 1   | T015 | /api/employees/search endpoint | No such endpoint in spec | HIGH — phantom endpoint |

### Concrete Values Lost

| #   | FR     | Value in spec                        | In tasks? | Risk                       |
| --- | ------ | ------------------------------------ | --------- | -------------------------- |
| 1   | FR-005 | ACTIVE→variant="success"             | ❌        | Implement will guess       |
| 2   | FR-003 | Avatar 98px                          | ❌        | Implement will use default |
| 3   | FR-019 | Navigate to "Pending Assessment" tab | ❌        | Wrong tab post-navigate    |

### State Transitions Coverage

| Entity        | Transition       | In spec?         | In tasks?  | Gap?    |
| ------------- | ---------------- | ---------------- | ---------- | ------- |
| Assessment360 | DRAFT→ACTIVE     | ✅ FR-012        | ❌ No task | ⚠️ GAP  |
| Assessment360 | ACTIVE→COMPLETED | ✅ FR-012 (auto) | ❌ No task | ℹ️ Auto |
```

### Phase 3 — Recommendations

6. **For each gap**, recommend fix:

```markdown
## Recommended Task Patches

### PATCH-1: Add activation task (DRAFT→ACTIVE)

Priority: HIGH
Add to tasks.md:

- [ ] T0XX [P1] [US1] Add "Activate" button on Assessment360DetailPage (DRAFT status only). PATCH /:id with status=ACTIVE. FR-012: validate evaluators + questions present.

### PATCH-2: Add FR concrete values to UI tasks

Priority: MEDIUM  
Update T012 description to include:
FR-004: Badge variants: COLLEAGUE→success, MANAGER→info, SUBORDINATE→secondary
FR-003: Avatar 98px, deadline format "Until DD.MM.YYYY", button text "Start Assessment"

### PATCH-3: Remove phantom endpoint

Priority: HIGH
T015 references /api/employees/search — endpoint doesn't exist.
Replace with existing /api/admin-settings/employees or /api/learning/backoffice/employees/search.
```

### Phase 4 — Summary

```markdown
## Summary

| Metric                         | Count     |
| ------------------------------ | --------- |
| FRs in spec                    | {N}       |
| FRs reconstructable from tasks | {M}       |
| **Lost requirements**          | **{N-M}** |
| Invented assumptions           | {K}       |
| Concrete values lost           | {V}       |
| State transitions uncovered    | {T}       |
| Recommended patches            | {P}       |

Coverage: {M/N \* 100}% of spec requirements are clearly expressed in tasks.
```

## Critical Rules

1. **Phase 1 is BLIND** — do NOT read spec.md, plan.md, or any other artifact. Tasks.md only.
2. **Be honest about uncertainties** — if you have to guess from tasks, that IS the gap.
3. **Concrete values matter** — "create Badge component" ≠ "create Badge with COLLEAGUE→success". Missing values = implement will guess.
4. **State transitions** — list ALL entities with status fields, check ALL transitions have tasks.
5. **Phantom endpoints** — if task references an API path, it must exist in spec or current codebase.
6. **Patches are optional** — this review is diagnostic. If 0 gaps found, that's a valid result.

<!-- GENERATED FROM CONTRACT — do not edit this block manually.
     Source of truth: .apeekkit/contracts/phase-contracts.yaml → PHASE_TASKS_REVIEW.
     Regenerate via: bash .apeekkit/scripts/bash/generate-spec-stubs.sh
     Manual edits inside this block will be overwritten. -->

## Phase Contract (PHASE_TASKS_REVIEW)

### Consumes

- `{FEATURE_DIR}/tasks.md`
- `{FEATURE_DIR}/spec.md`

### Produces

- `{FEATURE_DIR}/verification/tasks-review.md` — required

### Post-conditions (validated by bash gate)

- **`TasksReviewPresent`**: verification/tasks-review.md created

<!-- /GENERATED FROM CONTRACT -->
