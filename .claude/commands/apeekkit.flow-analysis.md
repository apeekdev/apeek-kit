---
description: User flow completeness analysis — dead end detection, back-path verification, error state coverage, implied navigation gaps, consumer wiring, and cascade impact propagation. Runs after specify, before plan (Layer 1 — spec only, no code or data model).
---

## User Input

```text
$ARGUMENTS
```

You **MUST** consider the user input before proceeding (if not empty).

Supported flags:

- `--questions` — instead of just reporting findings, generate actionable questions and append them to spec.md under `## Open Questions`

## Language

All **produced project documentation** (new files you create or updates you write into markdown docs) MUST be written in **English**.

Source operational artifacts MUST remain in English:

- Commands (`.claude/commands/**`)
- Memory (`.apeekkit/memory/**`)
- Document templates (`.apeekkit/templates/**`)

Write all output documents in English.

Do **NOT** translate product/service names, technology names, library/framework names, acronyms, or other proper technical terms — keep their original spelling (typically English).

## Goal

Verify that every user interaction point described in the spec has a complete outcome, every flow has a return path, and no dead ends exist. This is a **Layer 1 analysis** — it reads ONLY the spec. It does NOT read code, plan, tasks, or data model artifacts.

This command runs **after `/apeekkit.specify`** and **before `/apeekkit.plan`** to catch flow gaps early, before architecture decisions are made.

## Operating Constraints

- **Spec-only**: Read ONLY `spec.md`. Do NOT read plan.md, tasks.md, data-model.md, or any source code.
- **No graph construction**: Use a checklist-based traversal. Do not attempt to build a formal state graph or FSM — checklist per interaction point is more reliable for LLM analysis.
- **Findings limit**: Cap at 40 individual findings. Aggregate overflow into a summary count.
- **Deterministic IDs**: Finding IDs use prefix by type (`DE-` dead end, `BP-` back-path, `EH-` error handling, `IG-` implied gap, `MC-` missing consumer, `CI-` cascade impact). Rerunning without changes should produce consistent IDs.

## Execution Steps

### 1. Initialize Analysis Context

Run `.apeekkit/scripts/bash/check-prerequisites.sh --json --require-spec --include-spec` once from repo root and parse JSON for `FEATURE_DIR` and `AVAILABLE_DOCS`. Derive absolute paths:

- SPEC = FEATURE_DIR/spec.md

Abort with an error message if spec.md is missing (instruct the user to run `/apeekkit.specify` first).

For single quotes in args, use escape syntax or double-quote the argument.

### 2. Load Spec Sections

Load the following sections from spec.md (progressive disclosure — do not dump the entire file):

- **Overview / Context** — product domain, user roles
- **Functional Requirements** (FR-\*) — primary interaction descriptions
- **User Stories** (US-\*) — action sequences and acceptance criteria
- **UI/UX Requirements** — screen descriptions, navigation, component behavior
- **Edge Cases** — explicitly described error/boundary scenarios
- **Non-Functional Requirements** — permissions, concurrency, offline behavior (if present)

### 3. Extract Interaction Points

Build an **interaction point inventory** from the loaded spec. An interaction point (IP) is any described moment where a user performs an action or the system responds to one:

- Button clicks, form submissions, navigation actions
- Drag-and-drop, context menus, inline edits
- Modal opens/closes, drawer toggles
- List item selections, tree node expansions
- Error states triggered by user action
- Permission-gated actions (what happens when denied?)

For each IP, record:

- **ID**: Derive from the FR/US reference (e.g., `IP:FR-021:click-page`)
- **Source**: FR/US/section reference
- **Action**: What the user does
- **Described outcome**: What the spec says happens (or "NONE" if not described)

### 4. Pass A — Checklist Evaluation

For EACH interaction point, evaluate five questions. A "finding" is generated when the answer reveals a gap.

#### Q1: What happens on interaction? (Dead End Check)

The IP is described but has no specified result — the user clicks/taps and the spec is silent about what occurs next.

- Finding type: `dead_end`
- Severity: HIGH if on a primary flow (FR marked as core/required), MEDIUM otherwise

#### Q2: How does the user return? (Back-Path Check)

The user entered a state (modal, detail view, nested page, wizard step) but the spec does not describe how to go back or dismiss.

- Finding type: `missing_back_path`
- Severity: MEDIUM for modals/drawers (usually have implicit close), LOW for nested navigation

#### Q3: What happens on error? (Error State Check)

The interaction involves a network call, permission check, or data mutation, but the spec does not describe what happens on failure (network error, 403, concurrent edit conflict, validation failure).

- Finding type: `missing_error_handling`
- Severity: MEDIUM for data mutations, LOW for read-only operations

#### Q4: Does the data model imply children/relations not navigated? (Implied Navigation Gap)

The spec mentions a hierarchy (parent-child pages, nested departments, related entities) but does not describe how users navigate to children or related items.

- Finding type: `implied_navigation_gap`
- Severity: HIGH if the hierarchy is central to the feature, MEDIUM otherwise

#### Q5: For each described endpoint/event — is there a consumer? (Wiring Check)

The spec describes an API endpoint, WebSocket event, or backend action, but no UI element or user flow references consuming it.

- Finding type: `missing_consumer`
- Severity: MEDIUM (orphan endpoints may indicate spec incompleteness)

### 5. Pass B — Chain Propagation

After Pass A produces individual findings, perform a **second pass** to detect cascade failures.

For each finding from Pass A, ask: **"If this is broken, what breaks downstream?"**

Trace the impact chain:

1. Start with the finding
2. Identify what depends on the broken interaction point functioning correctly
3. Follow the dependency chain through the spec (up to 4 hops)
4. If the chain reaches a critical user journey endpoint (e.g., the user cannot complete the feature primary goal), escalate severity

**Escalation rules:**

- Chain length >= 3 AND reaches a primary flow endpoint — escalate original finding to CRITICAL
- Chain length >= 2 AND affects data integrity — escalate to HIGH
- Chain length 1 or affects only cosmetic/secondary flows — no escalation

For each chain found, generate a `cascade_impact` finding:

- **ID**: `CI-{N}`
- **Chain**: `"{original finding}" → "{consequence 1}" → "{consequence 2}" → ...`
- **Escalated severity**: The new severity of the original finding after chain analysis
- **Original finding ref**: The Pass A finding ID that triggered the chain

### 6. Severity Summary

Final severity assignment after chain propagation:

| Severity | Criteria                                                                                  |
| -------- | ----------------------------------------------------------------------------------------- |
| CRITICAL | Chain propagation escalated: cascade reaches primary flow endpoint (3+ hops)              |
| HIGH     | Dead end on primary flow; implied navigation gap on core hierarchy                        |
| MEDIUM   | Missing error handling on mutations; orphan endpoint; back-path gap on complex navigation |
| LOW      | Minor back-path gap on simple modals; missing error handling on read-only ops             |

### 7. Produce Flow Analysis Report

Write the report to `FEATURE_DIR/verification/flow-report.md`.

Create the `verification/` directory if it does not exist.

Report structure:

```markdown
# Flow Analysis Report

**Feature**: {feature name from spec}
**Date**: {ISO date}
**Interaction Points Analyzed**: {count}
**Findings**: {count} ({critical} CRITICAL, {high} HIGH, {medium} MEDIUM, {low} LOW)

## Interaction Point Inventory

| IP ID                | Source | Action             | Outcome Described |
| -------------------- | ------ | ------------------ | ----------------- |
| IP:FR-021:click-page | FR-021 | Click page in list | YES / NO          |

## Findings (Pass A — Checklist)

| ID     | Type     | Severity | IP Reference         | Description                                       |
| ------ | -------- | -------- | -------------------- | ------------------------------------------------- |
| DE-001 | dead_end | HIGH     | IP:FR-021:click-page | FR-021 describes flat list but no action on click |

## Cascade Impact (Pass B — Chain Propagation)

| ID     | Chain                                                                                                | Escalated Severity | Original Finding |
| ------ | ---------------------------------------------------------------------------------------------------- | ------------------ | ---------------- |
| CI-001 | "DE-001: no click action" → "children unreachable" → "nested content invisible" → "feature unusable" | CRITICAL           | DE-001           |

## Severity Summary

| Severity | Count | Finding IDs |
| -------- | ----- | ----------- |
| CRITICAL | N     | CI-001, ... |
| HIGH     | N     | DE-001, ... |
| MEDIUM   | N     | EH-001, ... |
| LOW      | N     | BP-001, ... |

## Next Actions

{recommendations based on findings}
```

### 8. Mode: --questions

If `$ARGUMENTS` contains `--questions`:

1. For each finding (Pass A + Pass B), generate a **specific, actionable question** in English
2. Questions must reference the exact FR/US ID and describe the gap concretely
3. Append questions to spec.md under a `## Open Questions` section (create if absent)
4. Format: numbered list with finding ID reference

Example questions:

- `1. [DE-001] FR-021 describes a flat list "Available to me" — when clicking a page with children (hasChildren=true), how does the user navigate to child pages?`
- `2. [EH-003] FR-015 describes drag-and-drop for moving pages — what happens on concurrent conflict (another user moved the same page)?`
- `3. [BP-002] FR-030 describes opening an access rights modal — how does the user close it? X button, click outside, Escape?`

After appending, inform the user how many questions were added and suggest resolving them by editing the spec directly before proceeding to `/apeekkit.plan`.

### 9. Default Mode (no flags)

If no `--questions` flag:

1. Output the findings report (Step 7)
2. Print a summary to the conversation with key statistics
3. Suggest next actions:
   - If CRITICAL findings: "Resolve CRITICAL findings before proceeding to `/apeekkit.plan`"
   - If only MEDIUM/LOW: "Findings are non-blocking. Proceed to `/apeekkit.plan` or run with `--questions` to generate spec clarifications"
4. Ask: "Would you like me to run with `--questions` to append clarification questions to the spec?"

## Operating Principles

### Spec-Only Discipline

- **NEVER read code, plan, or tasks** — this is a pre-plan analysis tool
- **NEVER assume implementation details** — analyze only what the spec explicitly states
- **NEVER hallucinate endpoints or UI elements** — if not described in spec, it does not exist for this analysis
- **Treat silence as a gap** — if the spec does not describe an outcome, that IS the finding

### Analysis Quality

- **Be specific**: Every finding must reference a concrete FR/US/section, not generic patterns
- **Be actionable**: Each finding should make it clear what information is missing from the spec
- **Avoid false positives**: Obvious implicit behaviors (e.g., modal closes on X button when spec describes a modal) should not be flagged unless the modal has complex state that needs preservation
- **Prioritize primary flows**: Evaluate core user journeys first, edge cases second
- **Chain propagation is the key insight**: Individual gaps may seem minor; chains reveal their true impact

### Context Efficiency

- **Progressive disclosure**: Load spec sections incrementally, not the entire file at once
- **Cap findings at 40**: Quality over quantity; aggregate minor issues
- **Deterministic IDs**: Consistent prefixes and numbering for cross-reference stability
- **Token-efficient output**: Tables over prose; structured over narrative

## Context

$ARGUMENTS

<!-- GENERATED FROM CONTRACT — do not edit this block manually.
     Source of truth: .apeekkit/contracts/phase-contracts.yaml → PHASE_FLOW_ANALYSIS.
     Regenerate via: bash .apeekkit/scripts/bash/generate-spec-stubs.sh
     Manual edits inside this block will be overwritten. -->

## Phase Contract (PHASE_FLOW_ANALYSIS)

### Consumes

- `{FEATURE_DIR}/spec.md`

### Produces

- `{FEATURE_DIR}/spec.md`

### Post-conditions (validated by bash gate)

- **`SpecMdStillPresent`**: flow-analysis must not delete spec.md

<!-- /GENERATED FROM CONTRACT -->
