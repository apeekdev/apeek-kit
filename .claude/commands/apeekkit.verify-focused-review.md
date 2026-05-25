# Verify Focused Code Review — Passes 6–10

Extracted from `apeekkit.verify.md` Step 16 (FIX-016, DEBATE-1 modularization).
Dispatched separately via orchestrate.md Step 5e-quater as advisory/non-blocking.

---

## Language

Load documentation language rules from `.apeekkit/configs/docs-language.md` and apply them to all output produced by this command.

## Overview

Five focused LLM-judgment passes, each targeting a specific bug class that grep cannot catch. Each pass is **short** (~30-50 line effective prompt), reads only feature files, and has a single focused question. Following FIX-007 principle: one agent — one focused task. Not susceptible to attention decay because each is dispatched independently.

**When to run**: Always for non-trivial features (≥5 tasks). For trivial features (1-4 tasks), run only Pass 6 (Boundary) and Pass 7 (Input Validation).

**Dispatch model**: Each pass below is a **separate focused dispatch** if run via orchestrate.md (see orchestrate Step 5e-quater). When run inline (manual verify), execute sequentially.

**Issue prefix**: All findings use `R-` prefix (R-001, R-002, etc.).

---

## Pass 6 — Boundary & Edge Case Review (16g)

**Goal**: Find functions that accept numeric, date, or string parameters where boundary values (NaN, Infinity, negative, zero, empty string, cross-boundary dates) cause incorrect behavior or infinite loops.

**Scope**: All new/modified `.ts` files in feature scope (from git diff).

**Procedure**:
1. For each function that accepts numeric parameters (including parsed from `args: Record<string, unknown>`):
   - Check: what happens when the value is `NaN`? (`typeof NaN === 'number'` is true, `NaN <= 0` is false, `NaN - 1` is NaN)
   - Check: what happens when the value is `Infinity` or negative?
   - Check: is there a `Number.isFinite()` guard or equivalent clamp?
   - Recursive functions with numeric depth/limit: verify termination when argument is NaN
2. For each function that handles date ranges:
   - Check: what happens when range crosses year/month boundary (Dec 28 → Jan 5)?
   - Check: what happens when start > end?
3. For each regex-based parser (`String.split`, `String.match`, `RegExp.exec`):
   - Check: what happens with consecutive delimiters / empty matches between them?
   - Check: capturing groups + index arithmetic alignment

**Issue format**: prefix `R-` (Review), severity: HIGH for infinite loops / crashes, MEDIUM for wrong data, LOW for cosmetic.

```
R-001 [HIGH boundary_nan]: get-page-hierarchy.ts:74 — depth parameter passes typeof check
      (typeof NaN === 'number') but NaN fails recursive guard (NaN <= 0 is false).
      Recursion with NaN - 1 = NaN → stack overflow. Fix: Number.isFinite() + clamp.
R-002 [MEDIUM boundary_cross_year]: get-time-off-balance.ts:39-46 — endDate <= Dec 31 filter
      excludes requests spanning year boundary (Dec 28 → Jan 5).
```

> **Rationale (030)**: BUG-H3 (NaN → infinite loop), BUG-L1 (cross-year), BUG-L7 (regex consecutive images).

---

## Pass 7 — OWASP Input Validation Audit (16h)

**Goal**: For each user input entry point (file upload, form submission, API parameter, parsed document content), verify server-side validation follows OWASP best practices.

**Scope**: All new/modified route handlers, multer configs, file parsers in feature scope.

**Procedure**:
1. **File uploads**: For each multer/file upload handler:
   - Does it validate file type by magic bytes (file signature), not just `Content-Type` header?
   - `Content-Type` is client-declared, trivially spoofed → if only `file.mimetype` checked → issue
   - Are file size limits enforced?
2. **Document/CSV parsing**: For each parser that processes user-uploaded content:
   - CSV: are cell values starting with `=`, `+`, `-`, `@` sanitized? (formula injection)
   - HTML/text: is output escaped before rendering?
3. **API parameters**: For each new endpoint:
   - Are Zod/validation schemas applied to all body/query parameters?
   - Are enum values validated server-side (not just TypeScript types)?

**Issue format**: prefix `R-`, severity: HIGH for exploitable injection, MEDIUM for validation gap.

```
R-003 [MEDIUM validation_mime_header_only]: ai-assistant.router.ts:334-346 — multer fileFilter
      checks file.mimetype (client-declared Content-Type header). No magic-byte validation.
      Attacker can upload executable with Content-Type: application/pdf.
R-004 [LOW validation_csv_formula]: csv.parser.ts:20-57 — cell values starting with
      =, +, -, @ not sanitized. Low risk (data goes to LLM, not spreadsheet) but propagation possible.
```

> **Rationale (030)**: BUG-M4 (MIME by header only), BUG-M6 (CSV formula injection).

---

## Pass 8 — Concurrency & Race Condition Review (16i)

**Goal**: Find shared mutable state, promise races, and timeout conflicts in new code.

**Scope**: All new/modified `.ts` files with module-level state, in-memory maps, or Promise/timeout patterns.

**Procedure**:
1. **Module-level mutable state**: Find `const x = new Map()`, `let x = []`, module-level mutable arrays/objects NOT inside a class:
   - Check: can two concurrent requests both read-then-write this state?
   - Check: is there a race between `length === 0` check and push/set?
2. **Promise + timeout races**: Find `setTimeout` used alongside `Promise` / resolve / reject:
   - Check: can both the timeout callback and the normal resolution path fire?
   - Check: is the timeout cleared on successful resolution?
   - Check: is the promise resolver idempotent (double-resolve safe)?
3. **TOCTOU (Time-of-check-to-time-of-use)**: For any two-phase operation where check and action are separated by an await or user interaction:
   - Check: can the checked condition change between check and action?
   - Example: balance check in validate(), deduction in handler() with confirmation delay between them

**Issue format**: prefix `R-`, severity: MEDIUM for most races (JS event loop makes many theoretical), HIGH for data corruption risks.

```
R-005 [MEDIUM race_timeout_double_resolve]: ai-assistant.router.ts:191-208 — confirmation
      timeout callback and confirm endpoint can both resolve the pending promise. Double-resolve
      possible (unlikely due to JS event loop, but not guarded).
R-006 [MEDIUM race_global_mutable]: skill-runtime.ts:21 — registeredSkills is module-level
      mutable array. Two concurrent requests could both see length === 0 and register
      skills twice.
```

> **Rationale (030)**: BUG-L6 (confirmation timeout race), BUG-L8 (skill registration race), BUG-M1 sub-issue (TOCTOU on balance check).

---

## Pass 9 — Data Flow Privacy Audit (16j)

**Goal**: Trace PII (personally identifiable information) data flow and find unmasked storage or exposure.

**Scope**: All new/modified services that handle employee data, log storage, or admin-facing APIs.

**When to skip**: Feature does not handle employee data, survey responses, salary info, or other PII. Quick check: `grep -l "employee\|salary\|email\|survey\|personal" {changed_files}` — if 0 matches → skip.

**Procedure**:
1. **Identify PII sources**: Find code that reads employee names, emails, salaries, survey answers, health data, or other PII from database queries
2. **Trace storage**: Does PII flow into:
   - Log tables / audit logs (`logToolCall`, `createAuditEntry`, `logger.info`)? → check if args/result are stored verbatim or masked
   - Cache / in-memory stores? → check TTL and cleanup
   - Admin-facing API responses? → check if response DTOs include raw PII or masked versions
3. **Flag unmasked PII storage**: if PII is stored verbatim in log/audit tables → `privacy_pii_in_logs` (severity: medium)

**Issue format**: prefix `R-`, severity: MEDIUM for PII in logs, HIGH for PII exposure in public APIs.

```
R-007 [MEDIUM privacy_pii_in_logs]: tool-log.service.ts:42-58 — logToolCall stores
      params.args and params.result verbatim as JSON. Tool args may contain employee
      names, emails, salary data. listToolLogs admin endpoint returns args in DTO.
```

> **Rationale (030)**: BUG-M3 (PII in tool log args/result).

---

## Pass 10 — Scope & Business Logic Review (16k)

**Goal**: Verify that database queries match their business intent — not too broad (returning data from wrong scope), not too narrow (missing expected data).

**Scope**: All new/modified Prisma/DB queries in feature scope.

**Procedure**:
1. **Scope correctness**: For each query that returns data to a specific context:
   - Is it scoped to the correct entity? (current conversation vs all conversations, current department vs all departments)
   - Does the query match the function name / doc comment intent?
   - Example: `analyzeDocument` in conversation context should query by `conversationId`, not just `employeeId`
2. **Hierarchy completeness**: For queries involving hierarchical data (departments, categories, pages):
   - Does the query include sub-levels? (direct children only vs full recursive tree)
   - Does the function name / spec imply recursive behavior?
3. **Filter completeness**: For queries that select entities:
   - Is `status` filter present when business logic implies only active entities? (e.g., `deletedAt: null` without `status: 'ACTIVE'` when assigning to active employees only)
   - Is count logic correct? (`take: N` with total count should use a separate `count()` query, not `results.length`)

**Issue format**: prefix `R-`, severity: MEDIUM for scope leaks, LOW for filter gaps.

```
R-008 [MEDIUM scope_too_broad]: analyze-document.ts:54-63 — Prisma query searches ALL
      messages across ALL conversations (tenantId + employeeId scoped) rather than
      filtering by current conversationId. Attachment from conversation A accessible
      in conversation B.
R-009 [LOW scope_no_hierarchy]: get-team-report.ts:27-33 — only finds departments where
      headId === employeeId directly. No recursive sub-department inclusion.
R-010 [LOW filter_missing_status]: bulk-assign-course.ts:54-64 — filters deletedAt: null
      but not status: 'ACTIVE'. CANDIDATE-status employees get enrolled.
R-011 [LOW logic_count_mismatch]: bulk-assign-course.ts:149-159 — buildPreview uses take: 10
      but reports employeeCount: employees.length — always ≤ 10 regardless of actual count.
```

> **Rationale (030)**: BUG-M5 (analyze_document scope), BUG-L2 (sub-departments), BUG-L3 (status filter), BUG-L4 (count logic).

---

## Pass 11 — Severity Arbitration (16l)

**Goal**: Review issues found by earlier verify modules (structural, boundary, behavioral, audit) and downgrade severity when deeper analysis shows the issue is less impactful than initially reported.

**When to run**: Always. This pass runs AFTER passes 6-10 and has access to all prior reports.

**Inputs**: Read the following files from `{FEATURE_DIR}/verification/` (if they exist):
- `report-structural.md` — V-prefix issues
- `report-boundary.md` — B-prefix issues
- `report-behavioral.md` — V/BF-prefix issues
- `report-audit.md` — A-prefix issues

**Procedure**:
1. Collect all CRITICAL/HIGH/MEDIUM issues from prior reports (by ID: V-001, A-001, BF-001, etc.)
2. For each issue, evaluate whether your passes 6-10 analysis provides **deeper context** that changes the severity assessment:
   - Does the issue affect the **primary user scenario**? If not, severity may be lower than reported
   - Is the issue **pre-existing** (not introduced by this spec)? If so, downgrade to LOW
   - Did pass analysis reveal **mitigating factors** (e.g., stable references despite no useMemo, DOM order guarantees despite z-index values)?
   - Is the formal FR violation **technically correct but functionally irrelevant**?
3. Output a `## Severity Overrides` section with explicit downgrades and reasoning

**Override format**:
```markdown
## Severity Overrides

| Original ID | Module | Original | Override | Reason |
|-------------|--------|----------|----------|--------|
| A-002 | audit | MEDIUM | LOW | Props depend on canvas context, not chat. Memo effectiveness for primary use case (chat:message isolation) is preserved. |
| V-003 | behavioral | HIGH | MEDIUM | Pre-existing pattern, not introduced by this spec. Working as designed per ADR-003. |
```

**Rules**:
- Only **downgrade**, never upgrade (earlier modules may have information you don't)
- Always provide a concrete **reason** — "not important" is not sufficient
- If you agree with the original severity, do NOT include it in the table
- Overrides apply to the **merged report** — the orchestrator will use your verdict for fix cycle issue counting

---

## Focused Review Summary (16m)

After all applicable passes (6-11), output:

```
Focused Code Review:
  Pass 6 (Boundary): {N} functions checked, {issues} boundary issues
  Pass 7 (OWASP Input): {N} entry points checked, {issues} validation gaps
  Pass 8 (Concurrency): {N} shared states checked, {issues} race conditions
  Pass 9 (Privacy): {N} PII flows checked, {issues} privacy concerns
  Pass 10 (Scope/Logic): {N} queries checked, {issues} scope/logic issues
  Pass 11 (Arbitration): {N} prior issues reviewed, {overrides} downgraded
  Total review findings: {total}
```

Add all findings to issue registry with prefix `R-` (R-001, R-002, etc.).
Write output to `{FEATURE_DIR}/verification/report-focused.md` with section `## Focused Code Review (Passes 6-10)`.
The orchestrator merges per-module reports into `verification/report.md` after all modules complete (ADR-011).
