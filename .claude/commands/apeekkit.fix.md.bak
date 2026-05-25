---
description: Fix issues found by apeekkit.verify with full context awareness and source of truth validation
handoffs:
  - label: Re-verify fixed issues
    agent: apeekkit.verify
    prompt: Re-verify the fixed issue
    send: true
---

## User Input

```text
$ARGUMENTS
```

You **MUST** consider the user input before proceeding (if not empty).

**Supported arguments:**

- `--issue V001` — Fix specific issue
- `--batch US3` — Fix all issues in story
- `--dry-run` — Show what would be fixed without applying
- `--feature-dir PATH` — Explicit feature directory (for epic fix cycles)
- `--input FILENAME` — Alternative input report (default: `verification/report.md`). Examples: `cross-audit-behavioral.md`, `cross-audit.md`, `audit/run-report.md`. Useful for epic-level fix cycle (PHASE_EPIC_FIX) that processes cross-audit findings.

## Language

All **produced project documentation** (new files you create or updates you write into markdown docs) MUST be written in **English**.

Source operational artifacts MUST remain in English:

- Commands (`.claude/commands/**`)
- Memory (`.apeekkit/memory/**`)
- Document templates (`.apeekkit/templates/**`)

Write all output documents in English.

Target specs MUST remain in English:

- Constitution (`.apeekkit/memory/constitution.md`)
- Output specs (`specs/**`)

Do **NOT** translate product/service names, technology names, library/framework names, acronyms, or other proper technical terms—keep their original spelling (typically English).

## Outline

1. **Load Prerequisites**
   Run `.apeekkit/scripts/bash/check-prerequisites.sh --json --require-tasks --include-tasks` from repo root.
   Parse FEATURE_DIR. All paths must be absolute.
   For single quotes in args like "I'm Groot", use escape syntax: e.g 'I'\''m Groot' (or double-quote if possible: "I'm Groot").

2. **Load Issues from MCP Memory**
   MCP Memory is a semantic store with tags. Use tag-based search:

   ```
   issues = mcp_memory.search_by_tag(
       tags=["feature:{feature_id}", "apeekkit", "issues"],
       match_all=true
   )
   if not issues:
       ERROR: "Run /apeekkit.verify first to detect issues"
   ```

   Filter by arguments:
   - `--issue V001` → single issue
   - `--batch US3` → all issues where task is in US3
   - No filter → all issues with status "detected"

3. **Load Fix Context**
   MCP Memory is a semantic store. Use tag-based search:

   ```
   # Single search returns all fix-related memories
   memories = mcp_memory.search_by_tag(
       tags=["feature:{feature_id}", "apeekkit"],
       match_all=true
   )

   # Extract by memory_type
   sot_cache = memories.find(type="sot_cache")
   fix_history = memories.find(type="fix_decisions")
   project_knowledge = memories.find(type="project_patterns")
   ```

   **Latency**: Single search = 200-500ms (vs 900-1500ms sequential)

   Run `.apeekkit/scripts/bash/collect-context.sh --issue V001 --feature-dir "$FEATURE_DIR"` to get:
   - Source of truth content
   - Files to modify
   - Related files (read-only)
   - Similar patterns in project

   **Cross-audit context** (epic mode only):
   If `cross-audit.md` exists in `FEATURE_DIR` (or parent epic dir), load its findings.
   When processing multiple issues, prioritize by cross-audit severity:
   - CONFLICT findings → fix first (data corruption risk)
   - DEPENDENCY findings → fix second (cascade risk)
   - CONTRACT_DRIFT → fix third (interface mismatch)
   - DRIFT / OVERLAP → fix last (pattern consistency)

   This ensures cross-feature issues that affect multiple specs are resolved before isolated issues.

4. **Fix Decision Tree**

   ```
   Issue received
        │
        ▼
   ┌─────────────────────────────────────┐
   │ Source of Truth defined?            │
   └──────────────┬──────────────────────┘
            YES   │   NO
        ┌─────────┴─────────┐
        ▼                   ▼
   ┌─────────┐    ┌──────────────────────┐
   │ FIXABLE │    │ severity == CRITICAL? │
   └────┬────┘    └──────────┬───────────┘
        │              YES   │   NO
        │         ┌─────────┴─────────┐
        │         ▼                   ▼
        │    ┌─────────┐    ┌─────────────────┐
        │    │  BLOCK  │    │ PROMPT for spec │
        │    │ (human) │    │ update decision │
        │    └─────────┘    └────────┬────────┘
        │                        YES │ NO
        │                   ┌───────┴───────┐
        ▼                   ▼               ▼
   ┌─────────────┐   ┌───────────┐   ┌───────────┐
   │ CODE_FIX    │   │ SPEC_     │   │ FIX with  │
   │             │   │ UPDATE    │   │ TODO note │
   └─────────────┘   └───────────┘   └───────────┘
   ```

5. **Quality Gates (Check Before Fix)**

   | Gate           | Check                                                                                    | On Fail                        |
   | -------------- | ---------------------------------------------------------------------------------------- | ------------------------------ |
   | **Context**    | All required files loaded?                                                               | HALT                           |
   | **Confidence** | >= 70%?                                                                                  | WARN, ask confirmation         |
   | **Scope**      | Fix only touches affected_files? (anti-pattern auto-fixes may extend scope — see Step 7) | HALT                           |
   | **Spec**       | Fix doesn't contradict spec?                                                             | HALT                           |
   | **Edge Cases** | If adding guard/reject/throw: read spec Edge Cases section                               | HALT if guard contradicts spec |

6. **Apply Fix with Progress Streaming**

   ```
   🔧 Fixing V001: Missing edge case for empty input
   📋 Source of Truth: spec.md §FR-015
   📂 Files: parser.py, test_parser.py

   ⚙️ Analyzing fix approaches...
      Option 1: Add early return (confidence: 94%)
      Option 2: Throw custom exception (confidence: 72%)
      → Selected: Option 1

   ✏️ Applying fix to parser.py...
   ✏️ Adding test case to test_parser.py...
   ```

   **⛔ Guard/Reject Rule** (BF-004 root cause): If the fix adds `throw`, `reject`, status guard, or any condition that blocks a user action:
   1. Read `{FEATURE_DIR}/spec.md` — find the "Edge Cases" or "Acceptance Scenarios" section
   2. Check if the blocked action is explicitly allowed by spec (e.g., "upsert permitted", "re-evaluation allowed")
   3. If spec allows it but fix blocks it → **HALT**: the fix contradicts spec. Choose a different approach (e.g., upsert instead of reject).

   If `--dry-run`: show changes without applying, then stop.

7. **Anti-Pattern Scan (Post-Fix)**

   After applying fix, scan the changes for known RC anti-patterns.
   Fix already knows `files_changed` and what was modified — use this context.

   Run these checks **sequentially** (stop on first BLOCK):

   ```
   changed_files = fix.files_changed  # from Step 6
   changed_exports = extract_new_or_modified_exports(changed_files)
   ```

   **Check 1 — Call-Site Sweep (RC-11, 67% of all bugs)**
   For each changed export (function, component, type, prop):

   ```
   consumers = grep -rl "{export_name}" src/ server/ --include="*.ts" --include="*.tsx"
   consumers -= changed_files  # already handled
   consumers -= test files

   for file in consumers:
     if file uses old signature/props but not new:
       WARN: "RC-11: {file} uses {export_name} but wasn't updated"
       auto_fix if confidence >= 80%, else PROMPT
   ```

   **Check 2 — Shared Contract Fidelity (RC-13)**
   If any `changed_files` is in `shared/` or defines WS message types:

   ```
   importers = grep -rl "from.*shared" src/ server/ --include="*.ts"
   for importer in importers:
     if importer uses changed type but with old field names/shape:
       BLOCK: "RC-13: {importer} uses stale contract shape"
   ```

   **Check 3 — Dead Export Detection (RC-14)**
   For each NEW export added by the fix:

   ```
   usages = grep -rl "{new_export}" . --include="*.ts" --include="*.tsx"
   usages -= defining_file

   if usages.length == 0:
     WARN: "RC-14: {new_export} in {file} has zero consumers — dead code"
   ```

   **Check 4 — Handler/Component Registration (RC-11 subtype)**
   If fix created a new handler, command, component, or hook:

   ```
   # Check registration patterns:
   if new_handler:    grep "registry" for handler registration
   if new_component:  grep for JSX render of component name
   if new_command:    grep "CommandRegistry\|dispatch\|case.*:" for command type
   if new_hook:       grep for hook invocation

   if not registered:
     BLOCK: "RC-11: {name} created but not registered/rendered anywhere"
   ```

   **Check 5 — Export Blast Radius (RC-12)**
   If fix CHANGED (not added) an existing export signature:

   ```
   old_signature = git diff --cached | extract changed signatures
   consumers = grep -rl "{changed_export}" . --include="*.ts"

   for consumer in consumers:
     if consumer not in changed_files:
       WARN: "RC-12: {consumer} imports {changed_export} — verify compatibility"
   ```

   **Output format:**

   ```
   🔍 Anti-Pattern Scan (5 checks)
   ✅ RC-11 Call-site sweep: 3 consumers checked, all updated
   ✅ RC-13 Contract fidelity: no shared types changed
   ⚠️ RC-14 Dead export: formatTimeline() has 0 consumers — auto-wiring...
   ✅ RC-11 Registration: TimelineHandler registered in registry.ts
   ✅ RC-12 Blast radius: no signature changes

   Result: 1 warning (auto-fixed), 0 blockers
   ```

   **Severity responses:**

   **On BLOCK**: revert ALL changes (main fix + any prior auto-fixes from earlier checks),
   return `status: failure` with anti-pattern details in `warnings[]`. Do NOT trigger recheck.

   **On WARN with auto-fix (confidence >= 80%)**: apply additional changes, add to `files_changed`.
   These files extend the Scope gate from Step 5 — anti-pattern auto-fixes are the ONLY exception
   to the "affected_files only" rule. Report in `antipattern_scan.auto_fixes`.

   **On WARN without auto-fix (confidence < 80%)**: continue but include warning in output summary.
   Let verify recheck catch it if real.

   **Cascading revert rule**: Checks run sequentially. If Check N BLOCKs, revert changes from
   the main fix (Step 6) AND all auto-fixes from Checks 1..(N-1). The fix attempt is fully atomic.

7b. **Reactive Regression Test (FIX-027, cross-phase findings only)**

If the current issue is a BF-\* finding from `cross-audit-behavioral.md` AND involves
services from 2+ phases (cross-phase journey):

1.  After code fix (Step 6) + anti-pattern scan (Step 7):
2.  Write a regression integration test that reproduces the exact scenario:
    - Test file: `server/src/__tests__/integration/{journey-slug}.test.ts` (or project-appropriate path)
    - Test setup: mock/setup services from all involved phases
    - Test assertions: the fixed behavior holds (e.g., metrics match across both paths, alerts fire correctly)
3.  Verify test path count: if BF-\* finding describes N paths/scenarios → test MUST have ≥N `it()` blocks
4.  Run `npm test` (or project test command) — new test must pass

**Rationale**: converts SILENT_BOMB cross-phase findings into LOUD_FAILURE regression tests.
Each BF-\* fix without a regression test is incomplete.

**Skip if**: issue is NOT cross-phase (single-service fix — unit tests already cover it), or
issue is from per-phase verify (not cross-audit).

8. **Update Issue Status**

   ```
   issue.status = "fixed"
   issue.fix_attempts += 1
   issue.last_fix_attempt = now()

   mcp_memory.write("feature_{feature_id}_issues", issues)
   ```

9. **Save Fix Decision to History**

   ```
   mcp_memory.write("feature_{feature_id}_fix_decisions", {
     issue_id: {
       decision: "CODE_FIX",
       approach: "Added empty input handling",
       files_changed: ["parser.py", "test_parser.py"],
       timestamp: now(),
       confidence: 94,
       antipattern_scan: {
         checks_run: 5,
         warnings: 1,
         blocks: 0,
         auto_fixes: ["RC-14: wired formatTimeline() to consumer"],
         rc_detected: ["RC-14"]
       }
     }
   })
   ```

10. **Learn Pattern (if generalizable)**

```
if is_common_pattern(fix):
    patterns = mcp_memory.read("project_knowledge")
    patterns.append({
      type: issue.type,
      fix_template: "if not value: return []",
      frequency: 1
    })
    mcp_memory.write("project_knowledge", patterns)
```

11. **Trigger Recheck**

    ```
    🔍 Running verification recheck...
    /apeekkit.verify --recheck V001
    ```

    If anti-pattern auto-fixes added files beyond the original issue scope,
    include them in recheck context so verify can validate the wiring:

    ```
    /apeekkit.verify --recheck V001 --extra-files "{auto_fixed_files}"
    ```

    If recheck fails:
    - Return `status: failure` with details of what was attempted and why it failed
    - Orchestrator controls retry lifecycle — do NOT self-block after N attempts

12. **Update tasks.md Marker**
    If recheck passed:
    - Change `⚠️ ISSUE:V001` → `✅ VERIFIED`

13. **Output Summary**

    ```markdown
    ## Fix Result: V001

    **Status**: ✅ Fixed and verified
    **Approach**: Added empty input handling
    **Confidence**: 94%

    ### Changes Made

    | File           | Change                                  |
    | -------------- | --------------------------------------- |
    | parser.py      | +5 lines (early return for empty input) |
    | test_parser.py | +12 lines (2 test cases)                |

    ### Anti-Pattern Scan

    | Check             | RC    | Result                         |
    | ----------------- | ----- | ------------------------------ |
    | Call-site sweep   | RC-11 | ✅ 3 consumers, all updated    |
    | Contract fidelity | RC-13 | ✅ no shared types changed     |
    | Dead export       | RC-14 | ⚠️ auto-wired formatTimeline() |
    | Registration      | RC-11 | ✅ registered in registry.ts   |
    | Blast radius      | RC-12 | ✅ no signature changes        |

    ### Pattern Learned

    - Type: `missing_edge_case`
    - Template: `if not value: return []`
    ```

## Critical Rules

1. **No Source of Truth = No Silent Fix**
   - `source_of_truth.type == "none"` + severity >= high → BLOCK or PROMPT
   - Never invent behavior that isn't specified

2. **Anti-Hallucination**
   - If multiple fix paths exist, add `uncertainty.flags`
   - Always explain `why_this_fix` in output

3. **Atomic Changes**
   - One issue → one fix
   - If fix requires multiple issues, suggest splitting

4. **Rollback Ready**
   - Track all changes for potential rollback
   - If recheck fails 3 times → BLOCK

## Fix Decision Matrix

| source_of_truth.type | severity   | Action                                    |
| -------------------- | ---------- | ----------------------------------------- |
| spec/contract        | any        | **CODE_FIX** directly                     |
| interface            | any        | **CODE_FIX** to match interface           |
| test                 | any        | **CODE_FIX** or discuss test validity     |
| none                 | critical   | **BLOCK** — require spec update first     |
| none                 | high       | **WARN** — suggest spec update, allow fix |
| none                 | medium/low | **FIX** — add TODO comment for spec       |

## Spec Update Flow

When `source_of_truth.type === "none"` and severity >= high:

```markdown
## Spec Gap Detected

**Issue**: V001 - Missing edge case for empty input
**Problem**: Behavior for empty input is undefined

### Proposed Spec Addition

**Location**: spec.md §FR-015 (DSL Requirements)

**Add**:

> FR-015.3: The DSL parser MUST handle empty expressions by returning
> an empty result list.

### Options

1. **Accept** - Add to spec, then fix code
2. **Modify** - Edit proposed text, then add
3. **Reject** - Mark as WONT_FIX
4. **Defer** - Skip for now, create TODO

Your choice: [1/2/3/4]
```

## MCP Memory Entities

```typescript
// Read on start
feature_{id}_issues        // Issues to fix
source_of_truth_cache      // Spec references
feature_{id}_fix_decisions // Avoid repeating failed approaches
project_knowledge          // Patterns for similar fixes

// Write on complete
feature_{id}_issues        // Updated status
feature_{id}_fix_decisions // New fix decision
project_knowledge          // Learned pattern (if any)
```

## Fix Confidence Thresholds

- **>= 90%**: Fix without questions
- **70-89%**: Fix with WARNING
- **50-69%**: PROMPT for confirmation
- **< 50%**: BLOCK, insufficient context

<!-- GENERATED FROM CONTRACT — do not edit this block manually.
     Source of truth: .apeekkit/contracts/phase-contracts.yaml → PHASE_FIX.
     Regenerate via: bash .apeekkit/scripts/bash/generate-spec-stubs.sh
     Manual edits inside this block will be overwritten. -->

## Phase Contract (PHASE_FIX)

### Consumes

- `{FEATURE_DIR}/verification/report.md`
- `{FEATURE_DIR}/verification/report-audit.md` — optional

### Produces

- `{FEATURE_DIR}/verification/report-reverify.md` — optional
- `src/**/*.{ts,tsx,js,jsx}`

### Post-conditions (validated by bash gate)

- **`NoCriticalRemainingInReport`**: after fix — report.md (or re-verify report) must not have CRITICAL issues

<!-- /GENERATED FROM CONTRACT -->
