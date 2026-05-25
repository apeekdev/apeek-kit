---
description: Structural verification — task completion, FR coverage, graph analysis, security lint, contract enforcement. Module 1 of modular verify (ADR-011).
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

You **MUST** consider the user input before proceeding (if not empty).

**Supported arguments:**

- `story:US3` — Scope to specific user story
- `phase:2` — Scope to specific phase
- `--deep` — Override: Deep verification for all tasks
- `--full` — Ignore cache, verify all from scratch
- `--recheck V001` — Re-verify specific issue after fix
- `--skip-graph` — Skip graph connectivity check
- `--smoke` — Run runtime smoke tests
- `--smoke-url URL` — Override server base URL for smoke tests
- `--smoke-auth "Header: value"` — Auth header for smoke tests

## Language

All **produced project documentation** MUST be written in **English**.
Source operational artifacts MUST remain in English.
Do **NOT** translate product/service names, technology names, library/framework names, acronyms.

## Output

This module writes to `{FEATURE_DIR}/verification/report-structural.md`. The orchestrator merges per-module reports into `verification/report.md` after all modules complete.

## Outline

1. **Load Prerequisites**
   Run `.apeekkit/scripts/bash/check-prerequisites.sh --json --require-tasks --include-tasks` from repo root.
   Parse FEATURE_DIR and AVAILABLE_DOCS. All paths must be absolute.

2. **Parse Tasks**
   Run `.apeekkit/scripts/bash/parse-tasks.sh --feature-dir "$FEATURE_DIR" --status completed --json`.

3. **Load MCP Memory State**
   Load `verify_{feature_id}_state` and `verify_{feature_id}_issues` entities.
   If `--full` flag: ignore state, verify all.
   If `--recheck V001`: load specific issue, verify only affected files.

3b. **Load Prior Observations**
If `{FEATURE_DIR}/verification/observations.md` exists, read it.
Use observations as supplementary hints:

- `[medium/security]` → bump related files to L4
- `[medium/wiring]` → prioritize call-site verification
- `[medium/scope]` → cross-check FR coverage
  Do NOT create issues directly from observations.

4. **Determine Scope**
   Apply user arguments: `story:US3`, `phase:2`, or all completed tasks.

4b. **Route-specific verification mode**
Detect `DOCS_ONLY` vs `CODE` route from spec.md/orchestration.md/task content.

**DOCS_ONLY verification** (replaces steps 5-14):

1.  YAML/frontmatter lint → `docs_yaml_invalid`
2.  Link validity → `docs_broken_link` (severity: high)
3.  Cross-reference coverage → `docs_fr_not_referenced` (severity: high)
4.  Template compliance → `docs_missing_section` (severity: medium)
5.  Content completeness → `docs_placeholder_found` (severity: medium)
    After docs verification → skip to step 15.

**Step 5-bis — New Workspace Scope Detection**

1. Determine merge base: `git merge-base HEAD main`
2. Diff root `package.json` workspaces field
3. For each new workspace: add files to scope, run per-workspace tsc
4. Report scope in output
5. Coverage gate: `files_reviewed < 0.8 × files_in_diff` → `incomplete_scope_coverage`

6. **Risk-Based Level Selection**

   | Risk     | Markers                                           | Level       | Confidence |
   | -------- | ------------------------------------------------- | ----------- | ---------- |
   | CRITICAL | critical path, 100% coverage, security, auth, pii | L4 Deep     | 95%        |
   | STANDARD | All other                                         | L2 Standard | 80%        |

   Adaptive Depth Rules:
   1. CRITICAL markers → L4
   2. New file → L4
   3. Modified >10 lines → L4
   4. All other → L2 + grep

7. **Execute Verification with Progress**
   For each task: read file, verify structure, imports/exports, logic review.
   L4: + full logic vs spec, edge cases, security.

8. **Create Issues for Failures**
   Issue schema: `{ id: "V0XX", task_id, file, verification_level, confidence, severity, type, description, source_of_truth, fix_context, status }`

9. **Update tasks.md Markers**
   `✅ VERIFIED` / `⚠️ ISSUE:V001` / `🔲 PENDING`

10. **Save State to MCP Memory**
    Save `verify_{feature_id}_state` and `verify_{feature_id}_issues` entities.

11. **Runtime Smoke Verification (if `--smoke`)**
    GATE: Skip if `--smoke` not provided.
    10a. Extract endpoints from contracts/
    10b. Detect base URL
    10c. Health check
    10d. Execute smoke tests (classify: PASS/PASS_ROUTING/WARN/FAIL)
    10e. Auto-auth attempt
    10f. Diagnose failures
    10g. Create issues (types: `smoke_route_not_found`, `smoke_runtime_error`, `smoke_build_wiring`, `smoke_codegen_stale`)

12. **FR Coverage Analysis**
    11a. Parse FRs from spec.md
    11b. Extract key entities per FR
    11c. Cross-reference with tasks.md (evidence: `explicit_id` | `entity_match` | `file_content`)
    11d. Generate FR Coverage Matrix (COVERED / WEAK_COVERAGE / NOT_COVERED / CLARIFICATION_PENDING)
    11e. Create issues for uncovered FRs (`fr_not_covered`, severity: high)

13. **Automated Domain-Specific Grep**
    Determine domain from spec.md (i18n, CSS migration, error codes, imports).
    Execute grep, classify findings (true/false positive), include in report.

14. **Usage/Route Verification**
    For tasks with placement semantics: trace import chain (2 levels) from target to entry point.
    If unreachable → `usage_not_reachable` (severity: high)

15. **Graph Verification (Dead Code)**
    Run `graph-check.sh "$FEATURE_DIR" "$SRC_DIR" --mode=universal`.
    Issue types: `graph_unused_export`, `graph_imported_not_used` (severity: high).

14b. **Stale Types Scan**
Check type exports replaced/renamed but not cleaned up.
Issue types: `stale_type_export` (severity: medium), `stale_type_import` (severity: high).

15. **Behavioral Invariants Verification**
    Load `research.md` BI-NNN items. For HIGH/MEDIUM: read file + importers, verify invariant holds.
    Issue type: `behavioral_invariant_violated`.

15b. **Security Lint Pass**
15b-1. Handler input schema consistency → `security_schema_mismatch`
15b-2. Broadcast echo detection → `security_broadcast_echo`
15b-3. Command result extraction → `security_stale_id`
15b-4. Auth escalation check → `security_auth_bypass`
15b-5. Fail-closed safety gate check (conditional gate: skip Patterns 1-2 if no tool/command registry in diff): - Pattern 1: Confirmation gate fail-open → `security_failopen_gate` (critical) - Pattern 2: Runtime role enforcement → `security_missing_runtime_role_check` (critical) - Pattern 3: Endpoint ownership → `security_missing_ownership` (high)

15c. **Contract Fidelity Check**
GATE: Skip if contracts/ doesn't exist.
Compare contract endpoints vs implementation: auth, response codes, response shape.
Issue types: `contract_auth_missing`, `contract_response_code_mismatch`, `contract_response_shape_mismatch`, `contract_extra_fields`.

15d. **Test Coverage Check (FIX-027 expanded)**

    **15d-1. Task-level test coverage** (mechanical, regex on tasks.md):
    a) Paired tests: for each `[TEST:Tnnn]` marker in tasks.md →
       check implementation task Tnnn completed AND test task completed.
       Missing → issue: `missing_paired_test` (HIGH).
    b) FR coverage: for each FR-NNN in spec.md →
       grep `[FR:FR-NNN]` in tasks.md → at least one test task exists?
       Missing → issue: `fr_without_test` (HIGH).
    c) Degraded mode (no markers): if 0 `[TEST:]` markers found →
       fallback to proximity matching (test task = nearest task with "test"
       after implementation task). Log: "⚠️ No [TEST:] markers — proximity matching".

    **15d-2. File-level test coverage** (mechanical, file system):
    a) Plan services: if plan.md contains `## Test Strategy` →
       extract service files from Unit Tests table →
       for each CRITICAL/HIGH: test file exists AND >50 lines?
       Missing → issue: `missing_test_file` (severity from plan priority).
    b) Integration journeys: extract Integration Tests table →
       for each journey: integration test file exists?
       Missing → issue: `missing_integration_test` (MEDIUM).
    c) Full service scan: find ALL `*.service.ts`, `*.handler*.ts` in repo →
       count those with test files → calculate % →
       if below constitution coverage target → issue: `coverage_below_target` (HIGH).
    d) Strategy guard: plan.md has no `## Test Strategy` AND constitution requires tests →
       issue: `missing_test_strategy` (CRITICAL).
    e) Safety guard: if constitution mentions safety/compliance tests →
       grep test files for safety assertions (forbidden patterns, compliance checks).
       No safety tests found → issue: `missing_safety_test` (CRITICAL).

    **15d-3. Assertion quality** (LLM-based, SAMPLING):
    SAMPLING: pick 5 random test files from 15d-2a. If 0 mismatches → done.
    If 1+ mismatch → expand to full scan.
    For each sampled test file:
    a) Read test + spec FR (from `[FR:*]` marker or proximity to task).
    b) Compare assertion values vs spec concrete values.
       `toBe(4)` vs spec "default: 3" → issue: `test_assertion_mismatch`.
       Confidence gating: ≥90% → HIGH, 70-89% → MEDIUM [REVIEW], <70% → SKIP.
    c) Scenario coverage: FR has N scenarios, test has M `it()` blocks.
       M < N → issue: `incomplete_scenario_coverage` (MEDIUM).

    **15d-4. Coverage summary table**:
    | Service | Plan Priority | FR | Test File | Scenarios N/M | Assertions | Status |
    Escalation: if >30% CRITICAL services untested → overall severity CRITICAL.

15e. **Contract Enforcement Check**
Method A (structured block, preferred): Parse `## Contract Enforcement Rules` from spec.md.
Method B (heuristic, fallback): Grep MUST. Tag issues with `[METHOD_B_HEURISTIC]`, severity -1.
Verify enforcement in code: grep patterns in scope.
Issue type: `contract_enforcement_violation`.

17. **Output Report**
    Generate `verification/report-structural.md` using template sections:
    - `## Scope` (files reviewed, coverage)
    - `## Summary` (task counts, levels, confidence)
    - `## Smoke Test Results` (if --smoke)
    - `## FR Coverage Matrix`
    - `## Automated Checks`
    - `## Behavioral Invariants` (BI-NNN results)
    - `## Security Lint`
    - `## Contract Fidelity`
    - `## Contract Enforcement`
    - `## Issues Found` (all V-prefix issues)
    - `## Verified Tasks`
    - `## Next Actions`

## Critical Rules

1. **Anti-Hallucination**: If confidence < 80%, add `[UNCERTAIN]` to description and escalate to L4 if possible
2. **Source of Truth**: Never invent SOT — if not found, `type: "none"`
3. **Progress Streaming**: Output status for EVERY task before checking
4. **Incremental**: Use MCP Memory to skip already-verified (unless `--full`)
5. **Smoke: Never auto-start servers**: If server is not running, skip smoke phase — do NOT run `docker compose up` or `npm run dev`
6. **Smoke: Never send destructive real data**: Use empty bodies `{}` and fake UUIDs `00000000-...` for path params
7. **Smoke: Sequential execution**: Run curl requests one at a time — some endpoints may have side effects
8. **Smoke: Distinguish 404 types**: Framework 404 (HTML "Cannot POST") = FAIL. Application 404 (JSON "Not found") = PASS
9. **Smoke: Distinguish 401 with/without auth**: 401 with `--smoke-auth` = PASS. 401 without auth = PASS_ROUTING (business logic untested)

## Verification Level Details

### L2: Standard (80% confidence)

- **What agent does**: Read file → analyze content → verify against task
- **Checks performed**:
  - File exists and is non-empty
  - Code structure matches task description
  - Imports/exports are valid
  - Basic logic review
- **Guarantee**: Implementation matches task requirements
- **Use for**: All standard tasks (default level)

### L4: Deep (95% confidence)

- **What agent does**: Full logic review against spec, edge cases, compliance
- **Checks performed**:
  - All L2 checks, plus:
  - Edge case coverage
  - Error handling completeness
  - Security considerations
  - Spec requirement traceability
- **Guarantee**: Behavior matches spec, production-ready
- **Use for**: Critical paths, security, auth, 100% coverage tasks

### SMOKE: Runtime (100% confidence)

- **What agent does**: HTTP requests to endpoints declared in contracts/
- **Checks performed**:
  - Endpoint reachable (non-404)
  - No runtime crash (non-500)
  - Route handler actually mounted in app
  - Build artifacts up to date
  - Codegen artifacts current (Prisma, OpenAPI)
- **Guarantee**: Endpoint exists at runtime, not just in source code. With auth: business logic verified.
- **Note**: Without `--smoke-auth`, endpoints returning 401 are classified as `PASS_ROUTING` — only route registration is confirmed, database/service layer is NOT tested.
- **Requires**: Running dev server, `--smoke` flag
- **Use for**: All API endpoints from contracts/

## Integration Task Verification

**CRITICAL**: Tasks containing keywords like "integrate", "connect", "use in", "add to page" require **semantic verification**, not just file existence checks.

### Detection

Task is an integration task if description contains:

- "integrate"
- "add to"
- "use in"
- "connect"
- "all components"

### Integration Verification Checklist

For each integration task:

- [ ] **Identify target** — find file mentioned in task
- [ ] **Find component index** — locate `index.ts` that exports components to integrate
- [ ] **Verify imports** — each exported component is imported in target file
- [ ] **Verify usage** — each imported component appears in JSX/render (not just imported)
- [ ] **Check TODO markers** — no `// TODO` comments related to integration
- [ ] **Check placeholders** — no `JSON.stringify()`, "Coming soon", empty handlers

### Integration Issue Types

| Type                         | Description                      | Example                                     |
| ---------------------------- | -------------------------------- | ------------------------------------------- |
| `integration_missing_import` | Component not imported           | PageEditor not imported                     |
| `integration_unused_import`  | Imported but not used            | SaveIndicator imported but not in JSX       |
| `integration_todo_marker`    | TODO indicates incompleteness    | `// TODO: Replace with PageEditor`          |
| `integration_placeholder`    | Placeholder code instead of real | `JSON.stringify(content)` instead of Editor |
| `integration_partial`        | Only some components integrated  | TreeView yes, PageEditor no                 |

### Integration Red Flags (Auto-fail)

- `// TODO` referencing integration target
- `JSON.stringify()` for content that should be rendered
- Placeholder text: "Coming soon", "Not implemented"
- Console.log instead of actual functionality
- Empty handlers: `onClick={() => {}}`

## MCP Memory Entities

> **VERIFIED API** — Uses actual MCP Memory knowledge graph API.

```
Entity naming convention:
verify_{feature_id}_state       // Verification state (last run, hashes)
verify_{feature_id}_issues      // Issues registry with next_id counter

Observations format (string arrays):
- "last_verified:2026-01-28T10:30:00Z"
- "verified_tasks:T001,T002,T003"
- "spec_hash:{hash}"
- "contracts_hash:{hash}"
- "total_passed:{count}"
- "total_issues:{count}"
- "apeekkit verify"  // searchable marker

Issues registry observations:
- "feature:{feature_id}"
- "next_id:{N}"
- "last_updated:{ISO date}"
- "V001|task:T094|file:parser.py|severity:high|status:detected"
```

## Issue ID Generation

```python
def generate_issue_id(feature_id: str) -> str:
    # Get issues registry entity by exact name
    try:
        result = mcp_memory.open_nodes(names=[f"verify_{feature_id}_issues"])
        if result.entities:
            # Parse next_id from observations
            for obs in result.entities[0].observations:
                if obs.startswith("next_id:"):
                    next_id = int(obs.split(":")[1])
                    return f"V{str(next_id).zfill(3)}"
    except:
        pass
    return "V001"  # First issue
```

## UI Component Verification

**Note**: For UI-specific verification use `apeekkit.verify-ui.md`.

verify-ui handles:

- Graph connectivity (dead code detection via `graph-check.sh`)
- Props/States verification against ui/\*.md
- Visual verification (Figma markers)
- Negative Specs verification
- Design System Manifest checks
