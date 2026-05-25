---
description: Verify implementation completeness — dispatcher for modular verify modules (structural → behavioral → focused review). See ADR-011.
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
- `--no-behavioral` — Skip behavioral passes (Passes 1-5) AND focused code review (Passes 6-10)
- `--smoke` — Run runtime smoke tests
- `--smoke-url URL` — Override server base URL for smoke tests
- `--smoke-auth "Header: value"` — Auth header for smoke tests

## Language

All **produced project documentation** MUST be written in **English**.
Source operational artifacts MUST remain in English.
Do **NOT** translate product/service names, technology names, library/framework names, acronyms.

## Architecture (ADR-011)

Verify is split into 3 focused modules to prevent attention decay (FIX-007: 87.5% of runs skipped behavioral passes in monolithic verify). Each module <600 lines, well below the 1200-line decay threshold.

| Module             | File                            | Scope                                                            | Output                 |
| ------------------ | ------------------------------- | ---------------------------------------------------------------- | ---------------------- |
| **Structural**     | `apeekkit.verify-structural.md` | Steps 1-15e: tasks, FR coverage, graph, security lint, contracts | `report-structural.md` |
| **Behavioral**     | `apeekkit.verify-behavioral.md` | Steps 16a-16f: journey, handler, persistence, wire completeness  | `report-behavioral.md` |
| **Focused Review** | `verify-focused-review.md`      | Steps 16g-16k: boundary, OWASP, concurrency, privacy, scope      | `report-focused.md`    |

## Dispatch Sequence

When invoked manually (`/apeekkit.verify`), this command runs all 4 modules **sequentially**:

### Step 1 — Structural Verification

Read and execute `.claude/commands/apeekkit.verify-structural.md` with all user arguments forwarded.
Wait for completion. Artifact: `{FEATURE_DIR}/verification/report-structural.md`.

### Step 1b — Boundary Verification

Read and execute `.claude/commands/apeekkit.verify-boundary.md`.
Wait for completion. Artifact: `{FEATURE_DIR}/verification/report-boundary.md`.

### Step 2 — Behavioral Verification (conditional)

**Skip if**: `--no-behavioral` flag provided.

Read and execute `.claude/commands/apeekkit.verify-behavioral.md`.
Wait for completion. Artifact: `{FEATURE_DIR}/verification/report-behavioral.md`.

### Step 3 — Focused Code Review (conditional)

**Skip if**: `--no-behavioral` flag provided OR feature has <5 tasks.

Read and execute `.claude/commands/verify-focused-review.md`.
Wait for completion. Artifact: `{FEATURE_DIR}/verification/report-focused.md`.

### Step 4 — Merge Reports

Merge all per-module reports into final `verification/report.md`:

```bash
FEATURE_DIR="{resolved feature dir}"

# Start with structural (always present)
cp "$FEATURE_DIR/verification/report-structural.md" "$FEATURE_DIR/verification/report.md"

# Append boundary (if exists)
if [ -f "$FEATURE_DIR/verification/report-boundary.md" ]; then
  echo "" >> "$FEATURE_DIR/verification/report.md"
  cat "$FEATURE_DIR/verification/report-boundary.md" >> "$FEATURE_DIR/verification/report.md"
fi

# Append behavioral (if exists)
if [ -f "$FEATURE_DIR/verification/report-behavioral.md" ]; then
  echo "" >> "$FEATURE_DIR/verification/report.md"
  cat "$FEATURE_DIR/verification/report-behavioral.md" >> "$FEATURE_DIR/verification/report.md"
fi

# Append focused review (if exists)
if [ -f "$FEATURE_DIR/verification/report-focused.md" ]; then
  echo "" >> "$FEATURE_DIR/verification/report.md"
  cat "$FEATURE_DIR/verification/report-focused.md" >> "$FEATURE_DIR/verification/report.md"
fi
```

### Step 5 — Final Summary

Output combined summary:

```
═══ Verification Complete ═══
Structural: ✅ (report-structural.md)
Behavioral: ✅ | ⏭️ skipped (report-behavioral.md)
Focused:    ✅ | ⏭️ skipped (report-focused.md)

Merged: verification/report.md
Issues: {total V + C + W + R issues}
Next: /apeekkit.fix (if issues > 0)
```

## Orchestrator Note

When dispatched by `apeekkit.orchestrate`, the orchestrator calls each module **directly** (not through this wrapper). This wrapper exists for manual `/apeekkit.verify` invocations only. See `apeekkit.orchestrate.md` Step 5c for modular dispatch logic.

## Handoff to verify-ui

If `ui/*.md` files exist in feature directory, suggest:

```
💡 UI specs detected. Run /apeekkit.verify-ui for visual/props/states verification.
```

<!-- GENERATED FROM CONTRACT — do not edit this block manually.
     Source of truth: .apeekkit/contracts/phase-contracts.yaml → PHASE_VERIFY.
     Regenerate via: bash .apeekkit/scripts/bash/generate-spec-stubs.sh
     Manual edits inside this block will be overwritten. -->

## Phase Contract (PHASE_VERIFY)

### Consumes

- `{FEATURE_DIR}/tasks.md`
- `{FEATURE_DIR}/spec.md`
- `{FEATURE_DIR}/plan.md`
- `src/**/*.{ts,tsx,js,jsx}`

### Produces

- `{FEATURE_DIR}/verification/report-structural.md` — required
- `{FEATURE_DIR}/verification/report-behavioral.md` — optional
- `{FEATURE_DIR}/verification/report-focused.md` — optional
- `{FEATURE_DIR}/verification/report.md` — required

### Post-conditions (validated by bash gate)

- **`StructuralReportPresent`**: verification/report-structural.md created
- **`MergedReportPresent`**: verification/report.md (merged) created

<!-- /GENERATED FROM CONTRACT -->
