---
description: Boundary contract verification — response shape matching, route conflicts, validation-logic consistency. Catches bugs at code-to-code boundaries that per-spec verify misses.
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

This module catches bugs at **boundaries between code layers** — backend response shape vs frontend consumer type, Zod validation vs service business logic, route registration conflicts. These are mechanical, grep-based checks with near-zero false positive rate.

**Why this exists**: Run 031-assessment-360 cross-audit found 5 HIGH bugs (route shadowing, response shape drift, unique constraint collision, Zod-service mismatch) that verify-structural and verify-behavioral both missed. Simple research agents found them in minutes by reading two files side-by-side. The pipeline had no pass that does this comparison.

## Output

Write to `{FEATURE_DIR}/verification/report-boundary.md`. The orchestrator merges into `verification/report.md`.

## Prerequisites

1. Run `.apeekkit/scripts/bash/check-prerequisites.sh --json` from repo root. Parse FEATURE_DIR.
2. Determine merge base: `mergeBase=$(git merge-base HEAD main 2>/dev/null || echo "HEAD~20")`
3. Get changed files: `git diff --name-only $mergeBase..HEAD`

## Checks

### Check 1 — Response Shape Matching

**Goal**: Verify that backend API response shape matches what frontend consumers expect.

**Procedure**:

1. **Find API endpoints** in changed files:

   ```bash
   grep -rn "router\.\(get\|post\|put\|patch\|delete\)" --include="*.ts" {changed_files}
   ```

2. **For each endpoint handler**, extract response shape:
   - Find Prisma query: `grep -A20 "prisma\.\w\+\.\(findMany\|findFirst\|findUnique\|create\|update\)" {handler_file}`
   - Extract `select` or `include` fields — these define the actual response shape
   - If no select/include → entire model returned (all fields)
   - If `res.json(result)` directly → response = Prisma output shape
   - If mapped/transformed → extract the mapping (look for object spread, pick, or explicit construction)

3. **Find frontend consumer** for this endpoint:

   ```bash
   grep -rn "{endpoint_path}" --include="*.ts" --include="*.tsx" {frontend_src}
   ```

   - Extract the TypeScript type used to consume the response (generic on fetch/axios, or explicit cast)
   - If typed as `any` → skip (no contract to check)

4. **Compare field-by-field**:
   - **Nested vs flat**: Backend returns `{ employee: { firstName, position: { name } } }` but frontend type expects `{ firstName, position }` → `boundary_shape_mismatch` (severity: HIGH)
   - **Missing field**: Backend doesn't include field in select/include but frontend reads it → `boundary_missing_field` (severity: HIGH)
   - **Extra field**: Backend returns field frontend doesn't use → skip (informational only)
   - **Type mismatch**: Backend returns `string` but frontend expects `number` → `boundary_type_mismatch` (severity: HIGH)

**Issue format**:

```json
{
  "id": "B-001",
  "type": "boundary_shape_mismatch",
  "severity": "high",
  "description": "GET /assessment-360 returns { employee: { position: { name } } } but Assessment360ListItem expects flat { position: string }. Frontend will show [object Object].",
  "backend_file": "assessment-360.router.ts:45",
  "frontend_file": "useAssessments.ts:12",
  "fix_context": {
    "suggested_approach": "Either flatten in backend response mapping, or update frontend type to match nested shape"
  }
}
```

### Check 2 — Route Conflict Detection

**Goal**: Detect overlapping route patterns with different auth/roles that cause shadowing.

**Procedure**:

1. **Collect all routes** in changed router files:

   ```bash
   grep -n "router\.\(get\|post\|put\|patch\|delete\)" {router_files}
   ```

   Extract: method, path pattern, middleware (auth, role requirements).

2. **Detect shadowing**: For each pair of routes with same HTTP method:
   - If path A = `/assessment-360/:id/results` (admin, specific)
   - And path B = `/assessment-360/my` (employee, general)
   - And B is registered AFTER A in same router → Express matches A first for `/assessment-360/my` (`:id` captures "my" as id)
   - → `boundary_route_shadow` (severity: HIGH)

3. **Detect auth conflicts**: Routes on same path pattern with different `requiredRole`:
   - If same path serves both admin and employee → check route ordering
   - If employee route is shadowed by admin route → `boundary_route_auth_conflict` (severity: HIGH)

**Common patterns**:

- Param routes (`/:id`) registered before literal routes (`/my`, `/pending`) → shadowing
- Multiple routers mounted on same base path with conflicting auth middleware

### Check 3 — Validation-Logic Consistency

**Goal**: Verify that Zod schema accepted values match service business logic guards.

**Procedure**:

1. **Find Zod schemas** in changed files:

   ```bash
   grep -rn "z\.\(enum\|literal\|union\)\|\.refine\|\.transform" --include="*.ts" {changed_files}
   ```

2. **For each schema with enum/union values**, find the corresponding service method that processes validated input:
   - Trace from route handler: `schema.parse(req.body)` → `service.method(parsed)`
   - In service method, find guards/conditions that reject certain values

3. **Compare**:
   - Zod accepts value X but service throws/rejects for X → `boundary_validation_logic_gap` (severity: MEDIUM)
   - Example: Zod schema allows `status: "COMPLETED"` but service has `if (current !== 'DRAFT') throw` → user gets 500 instead of 400
   - Service accepts value Y but Zod doesn't include Y → `boundary_validation_missing` (severity: LOW, informational)

### Check 4 — Unique Constraint Collision

**Goal**: Detect code paths that create duplicate entries violating DB unique constraints.

**Procedure**:

1. **Find Prisma unique constraints** in schema for models changed in this feature:

   ```bash
   grep -B5 -A5 "@@unique\|@unique" prisma/schema.prisma
   ```

   Extract: model name, unique field combination.

2. **Find create/upsert paths** for each model:

   ```bash
   grep -rn "prisma\.{model}\.\(create\|createMany\|upsert\)" --include="*.ts" {changed_files}
   ```

3. **Detect collision scenarios**:
   - Two code paths create same model with potentially same unique fields
   - Example: `selfAssessment=true` auto-creates evaluator with `{ assessmentId, employeeId, role: SELF }`. But `evaluatorIds` array may also contain the same `employeeId` → `create` runs twice with same unique combo → `boundary_unique_violation` (severity: HIGH)
   - Another: bulk create without dedup check on unique fields

4. **Check for guards**:
   - If code has `findFirst` before `create` (existence check) → OK
   - If code has `upsert` instead of `create` → OK
   - If code has `try/catch` with P2002 error handling → OK (but fragile)
   - If none of the above → issue

### Check 5 — Include/Select Completeness

**Goal**: Verify that Prisma include/select in list endpoints includes all fields needed by frontend list components.

**Procedure**:

1. **Find list endpoints** (GET returning arrays):

   ```bash
   grep -B2 -A30 "router\.get.*findMany" {router_files}
   ```

2. **Extract select/include fields** from Prisma query.

3. **Find frontend list component** that renders items:
   - Locate table columns, card fields, list item props
   - Extract field names accessed on each item

4. **Compare**: Frontend accesses `item.department` but Prisma query doesn't include `department` relation → `boundary_include_missing` (severity: HIGH — field will be `undefined` at runtime)

## Report

Write `{FEATURE_DIR}/verification/report-boundary.md`:

```markdown
## Boundary Contract Verification

### Response Shape Matching

| #   | Endpoint | Backend Shape | Frontend Type | Issue |
| --- | -------- | ------------- | ------------- | ----- |

{results}

### Route Conflicts

| #   | Method | Path A | Path B | Issue |
| --- | ------ | ------ | ------ | ----- |

{results}

### Validation-Logic Consistency

| #   | Schema | Service Guard | Gap |
| --- | ------ | ------------- | --- |

{results}

### Unique Constraint Collisions

| #   | Model | Unique Fields | Collision Path |
| --- | ----- | ------------- | -------------- |

{results}

### Include/Select Completeness

| #   | Endpoint | Missing Fields | Frontend Consumer |
| --- | -------- | -------------- | ----------------- |

{results}

### Summary

Boundary checks: {total_checks} performed, {issues_found} issues ({critical} critical, {high} high, {medium} medium)
```

## Issue Prefix

All issues use `B-` prefix (B-001, B-002, ...).

## When to Run

- **Full mode**: Always (after verify-structural, before or parallel with verify-behavioral)
- **Lite mode**: Always (boundary bugs are the highest-ROI check for small features)
- **Landing mode**: Skip (no API boundaries in static sites)

## Critical Rules

1. **Read both sides**: Never judge from one file alone. Always compare backend handler + frontend consumer.
2. **Follow the data**: Prisma query → response mapping → res.json() → frontend type. Full chain.
3. **Nested vs flat is HIGH**: `[object Object]` in UI is a user-visible bug, not cosmetic.
4. **Route ordering matters**: Express evaluates routes top-to-bottom. `:id` before `/literal` = shadow.
5. **Check guards exist**: Unique constraint violation without guard = crash. With `upsert` or existence check = OK.
