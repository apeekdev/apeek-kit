---
description: Deep semantic audit — LLM code review per-spec, comparing each FR's concrete values against implementation code. Catches UI semantic bugs that grep-based verify misses.
handoffs:
  - label: Fix found issues
    agent: apeekkit.fix
    prompt: Fix all detected issues
    send: true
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

PHASE_AUDIT runs after PHASE_VERIFY and before PHASE_FIX. Verify checks structure (files exist, imports correct, journeys complete). Audit checks **semantic correctness** — do concrete values in code match concrete values in spec?

**Why this exists**: Run 032-assessment-360-v2 deep audit found 19 issues (2C 4H 6M 7L) that verify-structural, verify-behavioral, verify-boundary, and cross-audit all missed. Root cause: verify checks code-vs-code and code-vs-tasks, but never **code-vs-spec-FR-details** (badge variants, navigation targets, displayed data).

## Output

Write to `{FEATURE_DIR}/verification/report-audit.md`. Orchestrator merges into `verification/report.md`.

Issue prefix: `A-` (A-001, A-002, ...).

## Prerequisites

1. Run `.apeekkit/scripts/bash/check-prerequisites.sh --json --require-tasks` from repo root. Parse FEATURE_DIR.
2. Read `{FEATURE_DIR}/spec.md` — extract ALL Functional Requirements (FR-XXX lines).
3. Read `{FEATURE_DIR}/tasks.md` — extract file paths from task descriptions.

## Procedure

### Step 1 — Build FR Checklist

Parse spec.md for all FR-XXX entries. For each FR, extract:

- FR ID (e.g., FR-005)
- Full description text
- **Concrete values** mentioned: badge variants, text strings, navigation paths, enum values, component props, dimensions, colors

```
FR-005: Status-Badge: ACTIVE — variant="success" (green), COMPLETED — variant="info" (blue), DRAFT — variant="secondary" (grey).

Concrete values:
  - ACTIVE → variant="success"
  - COMPLETED → variant="info"
  - DRAFT → variant="secondary"
```

Skip FRs that are purely structural ("MUST exist", "MUST contain") — verify already handles these.

Focus on FRs with **specific UI values, behavior descriptions, data mappings**.

### Step 2 — Map FR to ALL Code Files (extended, FIX-023)

**CRITICAL**: each FR may apply in **multiple** code locations. Mapping to one
file per FR is a common blind spot (production case post-mortem: audit
checked `putAccessSchema.exclude` but missed `granteeSearchQuerySchema.exclude`
which applied the same FR).

For each FR with concrete values, build a **list** of candidate files:

1. **Task-based candidates**: find ALL tasks in tasks.md that reference the FR
   (by FR ID `FR-XXX` in description OR by keyword match). Extract all file
   paths — a single FR may span multiple tasks.
2. **Grep-based candidates** (always run, even if task-based found results):
   - Extract distinctive identifiers from FR text: component names (PascalCase),
     function names (camelCase), literal values (enum strings, schema names,
     validation keys), prop names.
   - `grep -r "identifier" src/ server/src/ packages/ --include="*.ts" --include="*.tsx"`
   - Include every file that contains ANY of the identifiers.
3. **Shared-schema candidates**: if FR mentions a validation constraint (e.g.,
   "arrays ≤500 items", "max length 256"), search for `z.array(`, `z.string()`,
   `.max(`, or similar schema patterns across `shared/`, `schemas/`, `validation/`.
   Flag every occurrence that applies the same domain (users, departments,
   access grantees, etc.).
4. **De-duplicate** the combined list. Each (FR, file) pair goes through Step 3
   independently.

**Output of Step 2**:

```
FR-018 → [
  src/schemas/putAccessSchema.ts       (from task T-042)
  src/schemas/granteeSearchQuery.ts    (grep: contains "exclude")
  server/src/validation/shared.ts      (grep: contains "z.array")
]
```

**Why this matters**: a narrow map gives false PASS on audit. Widening the map
turns audit from "spot-check first hit" into "cross-cutting validation".

### Step 3 — Deep Read & Compare (per FR × per file)

For each (FR, file) pair from Step 2:

1. **Read the code file** (full content, not summary)
2. **For each concrete value in FR**, search code for:
   - Exact match → PASS for this file
   - Different value → `A-XXX` issue
   - Value not found → `A-XXX` issue **only if** the file is clearly the
     intended implementation site (e.g., task explicitly references it, OR
     file name contains the FR-specific identifier). Unrelated files that
     matched grep incidentally are skipped without issue.
3. **Report coverage**: at the end of Step 3, list which (FR, file) pairs
   passed and which failed. If an FR was checked in only one file but Step 2
   found multiple candidates, note the gap.

### Step 4 — Semantic Checks (4 RC categories)

#### RC-SPEC-DETAIL: Concrete values mismatch

For each FR that specifies concrete prop values, check code uses exactly those values:

```
FR says: COLLEAGUE → variant="success"
Code has: COLLEAGUE → variant="secondary"
→ A-001 HIGH: Badge variant mismatch for COLLEAGUE (spec: success, code: secondary)
```

Common patterns:

- Badge/variant mappings
- Button labels and text strings
- Icon names (lucide-react)
- CSS classes and colors
- Enum value → display text mappings

#### RC-NAV: Navigation state dead letter

Find all `navigate(path, { state: { ... } })` calls in code files.
For each:

1. Extract target path
2. Find target component (from router/routes)
3. Check if target component reads `location.state` or `useLocation().state`
4. If target never reads state → issue

```
Code: navigate('/ipr', { state: { tab: 'pending-evaluations' } })
Target: IprMyPlanPage uses <Tabs defaultValue="my-plan"> — never reads location.state
→ A-002 HIGH: Navigation state { tab } passed but never read by target
```

#### RC-SEMANTIC: Placeholder data

For each component that should display dynamic data (from API/props):

1. Check if component actually uses the data prop, not a hardcoded placeholder
2. Check if data mapping is complete (all fields from API response used)
3. Check for hardcoded "—", "Pending", "Coming soon" that should be replaced with real values

```
CompetencyDetailCollapsible builds competencyMap but scores array never populated
→ A-003 MEDIUM: Component shows placeholder "—" instead of actual scores
```

#### RC-PAYLOAD: Form data not submitted

For form/wizard components:

1. Find all `useState` declarations → list of collected fields
2. Find submit handler → extract mutation payload fields
3. Compare: fields in useState but NOT in payload → issue

```
useState: employeeId, evaluatorIds, questions, workPeriod, selfAssessment
Payload: { employeeId, evaluators, questions, selfAssessment }
Missing: workPeriod
→ A-004 LOW: Form field "workPeriod" collected but not included in submit payload
```

### Step 5 — Report

Write `{FEATURE_DIR}/verification/report-audit.md`:

```markdown
## Deep Semantic Audit

**Spec**: {spec name}
**FRs checked**: {N} (of {total} — skipped {skipped} structural-only FRs)
**Issues found**: {count} ({critical}C {high}H {medium}M {low}L)

### FR → Code Mapping (Step 2 coverage)

Shows how many code locations were checked per FR. Multi-location FRs must be checked in ALL places.

| FR     | Candidate files                                                     | Checked | Gaps |
| ------ | ------------------------------------------------------------------- | ------- | ---- |
| FR-005 | 1 (EvaluationCard.tsx)                                              | 1/1     | —    |
| FR-018 | 3 (putAccessSchema.ts, granteeSearchQuery.ts, shared/validation.ts) | 3/3     | —    |

If any row shows `checked < candidates` → audit may have missed instances (FIX-023 pattern).

### FR Value Checks

| FR     | File                  | Concrete Value                        | Code Match          | Status   |
| ------ | --------------------- | ------------------------------------- | ------------------- | -------- |
| FR-005 | EvaluationCard.tsx    | ACTIVE → variant="success"            | variant="secondary" | ❌ A-001 |
| FR-005 | EvaluationCard.tsx    | COMPLETED → variant="info"            | variant="info"      | ✅       |
| FR-005 | EvaluationCard.tsx    | DRAFT → variant="secondary"           | variant="secondary" | ✅       |
| FR-018 | putAccessSchema.ts    | arrays.max(500) on users, departments | .max(500) present   | ✅       |
| FR-018 | granteeSearchQuery.ts | exclude.max(500)                      | no .max()           | ❌ A-005 |

### Navigation State

| #   | Source         | Target        | State Fields | Target Reads? | Issue |
| --- | -------------- | ------------- | ------------ | ------------- | ----- |
| 1   | WizardPage:200 | IprMyPlanPage | { tab }      | ❌ No         | A-002 |

### Semantic Data Binding

| #   | Component                   | Expected Data       | Actual        | Issue |
| --- | --------------------------- | ------------------- | ------------- | ----- |
| 1   | CompetencyDetailCollapsible | scores from answers | hardcoded "—" | A-003 |

### Form Payload Completeness

| #   | Form             | Collected  | Submitted | Missing    | Issue |
| --- | ---------------- | ---------- | --------- | ---------- | ----- |
| 1   | EvaluationWizard | workPeriod | ❌        | workPeriod | A-004 |

### Issues

| ID    | Severity | RC             | FR     | Description                                           | File:Line                          |
| ----- | -------- | -------------- | ------ | ----------------------------------------------------- | ---------------------------------- |
| A-001 | HIGH     | RC-SPEC-DETAIL | FR-005 | Badge variant COLLEAGUE: spec=success, code=secondary | EvaluationCard.tsx:28              |
| A-002 | HIGH     | RC-NAV         | FR-019 | navigate state { tab } not read by IprMyPlanPage      | EvaluationWizardPage.tsx:200       |
| A-003 | MEDIUM   | RC-SEMANTIC    | FR-015 | Placeholder "—" instead of actual scores              | CompetencyDetailCollapsible.tsx:56 |
| A-004 | LOW      | RC-PAYLOAD     | —      | workPeriod collected but not submitted                | EvaluationWizardPage.tsx:160       |
```

## Critical Rules

1. **Read code, not just grep**: This is LLM code review, not grep-based check. Read the actual component file.
2. **Compare concrete values**: "variant" must be exact string match, not "roughly similar".
3. **Skip structural FRs**: "MUST exist" → verify's job. Focus on "MUST display X as Y".
4. **One spec at a time**: Scope = current spec's FRs only. Cross-spec = cross-audit's job.
5. **file:line evidence**: Every issue must include exact file and line number.
6. **No invented issues**: Only flag mismatches you can PROVE by showing FR text vs code text.
7. **All locations, not first hit (FIX-023)**: For each FR, check EVERY candidate file from Step 2. If audit reports a PASS for an FR but checked only 1 of N candidates, that PASS is false. Always include FR→Code Mapping table in report showing coverage.
8. **Domain-wide validation sweeps**: when an FR specifies a cross-cutting constraint (max array length, required field, validation rule), grep the entire domain for similar patterns — not just the file mentioned in the task. A constraint added to one schema but not another is the exact failure mode FIX-023 was designed to catch.

<!-- GENERATED FROM CONTRACT — do not edit this block manually.
     Source of truth: .apeekkit/contracts/phase-contracts.yaml → PHASE_AUDIT.
     Regenerate via: bash .apeekkit/scripts/bash/generate-spec-stubs.sh
     Manual edits inside this block will be overwritten. -->

## Phase Contract (PHASE_AUDIT)

### Consumes

- `{FEATURE_DIR}/verification/report.md`
- `{FEATURE_DIR}/spec.md`
- `src/**/*.{ts,tsx,js,jsx}`

### Produces

- `{FEATURE_DIR}/verification/report-audit.md` — required

### Post-conditions (validated by bash gate)

- **`AuditReportPresent`**: verification/report-audit.md created

<!-- /GENERATED FROM CONTRACT -->
