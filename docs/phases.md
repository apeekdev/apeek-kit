# Pipeline Phases — Architecture, Contracts & Contribution Guide

Everything you need to add a phase, write a contract, debug a gate failure, or extend the validator.

**Source of truth**: [`.apeekkit/contracts/phase-contracts.yaml`](../.apeekkit/contracts/phase-contracts.yaml).
**Validator**: [`.apeekkit/scripts/bash/check-phase-contract.sh`](../.apeekkit/scripts/bash/check-phase-contract.sh) → [`check-phase-contract-impl.js`](../.apeekkit/scripts/bash/check-phase-contract-impl.js).
**Sync generator**: [`.apeekkit/scripts/bash/generate-spec-stubs.sh`](../.apeekkit/scripts/bash/generate-spec-stubs.sh).

---

## 1. Pipeline architecture

### Single-spec pipeline

```mermaid
graph TD
    subgraph "Single-Spec Pipeline"
        INTAKE[PHASE_INTAKE<br/>apeekkit.intake]
        SPECIFY[PHASE_SPECIFY<br/>apeekkit.specify]
        FLOW[PHASE_FLOW_ANALYSIS<br/>apeekkit.flow-analysis]
        PLAN[PHASE_PLAN<br/>apeekkit.plan]
        UI[PHASE_UI<br/>apeekkit.figma-extract + apeekkit.ui]
        TASKS[PHASE_TASKS<br/>apeekkit.tasks]
        TASKS_REVIEW[PHASE_TASKS_REVIEW<br/>apeekkit.tasks-review]
        IMPLEMENT[PHASE_IMPLEMENT<br/>apeekkit.implement + implement-ui]
        VERIFY[PHASE_VERIFY<br/>modular dispatch]
        AUDIT[PHASE_AUDIT<br/>apeekkit.audit-spec]
        FIX[PHASE_FIX<br/>apeekkit.fix]
        DONE[PHASE_DONE]
    end

    INTAKE --> SPECIFY
    SPECIFY --> FLOW
    FLOW --> PLAN
    PLAN --> UI
    UI --> TASKS
    TASKS --> TASKS_REVIEW
    TASKS_REVIEW --> IMPLEMENT
    IMPLEMENT --> VERIFY
    VERIFY --> AUDIT
    AUDIT --> FIX
    FIX --> DONE

    subgraph "PHASE_VERIFY (modular)"
        V_STRUCT[verify-structural<br/>report-structural.md]
        V_BOUND[verify-boundary<br/>report-boundary.md]
        V_BEHAV[verify-behavioral<br/>report-behavioral.md]
        V_FOCUS[verify-focused-review<br/>report-focused.md]
        V_AUDIT_RPT[report-audit.md]
        V_MERGE[Merge → report.md]
    end

    V_STRUCT --> V_BOUND
    V_BOUND --> V_BEHAV
    V_BEHAV --> V_FOCUS
    V_FOCUS --> V_MERGE
    V_AUDIT_RPT --> V_MERGE

    subgraph "Skip Rules"
        LITE["--lite skips:<br/>INTAKE<br/>FLOW_ANALYSIS<br/>TASKS_REVIEW<br/>verify-behavioral<br/>verify-focused<br/>AUDIT"]
        BACKEND["BACKEND_ONLY skips:<br/>PHASE_UI<br/>verify-ui<br/>implement-ui"]
    end

    style TASKS_REVIEW fill:#fef3c7
    style AUDIT fill:#fef3c7
    style LITE fill:#fee2e2
    style BACKEND fill:#fee2e2
```

### Epic pipeline

```mermaid
graph TD
    DECOMPOSE[PHASE_DECOMPOSE<br/>apeekkit.decompose]
    RESEARCH[PHASE_RESEARCH_EPIC<br/>apeekkit.research-epic]
    SPECIFY_ALL[PHASE_SPECIFY_ALL<br/>batch specify]
    PER_SPEC["per spec:<br/>PLAN → UI → TASKS →<br/>IMPLEMENT → VERIFY → FIX"]
    INTEGRATE[PHASE_INTEGRATE<br/>tsc + tests + cross-audit]
    EPIC_FIX[PHASE_EPIC_FIX]
    EPIC_DONE[PHASE_EPIC_DONE<br/>final cross-audit]

    DECOMPOSE --> RESEARCH
    RESEARCH --> SPECIFY_ALL
    SPECIFY_ALL --> |per spec| PER_SPEC
    PER_SPEC --> INTEGRATE
    INTEGRATE --> EPIC_FIX
    EPIC_FIX --> EPIC_DONE

    style DECOMPOSE fill:#f3e8ff
    style RESEARCH fill:#f3e8ff
    style SPECIFY_ALL fill:#f3e8ff
    style INTEGRATE fill:#f3e8ff
    style EPIC_DONE fill:#f3e8ff
```

### Landing pipeline

```
PHASE_INTAKE → PHASE_SPECIFY → PHASE_FIGMA_EXTRACT → PHASE_ASSET_DOWNLOAD →
PHASE_PLAN_LITE → PHASE_UI → PHASE_TASKS_LITE → PHASE_IMPLEMENT →
PHASE_IMPLEMENT_UI → PHASE_VERIFY_VISUAL → PHASE_FIX_VISUAL → PHASE_DONE
```

### File wiring

```mermaid
graph LR
    subgraph "Per Agent"
        CMD[".claude/commands/<br/>apeekkit.{agent}.md<br/><i>28 files</i>"]
    end

    subgraph "Orchestration"
        ORC[".claude/commands/<br/>apeekkit.orchestrate.md<br/><i>Phase sequence + dispatch</i>"]
        RUN[".apeekkit/scripts/bash/<br/>orchestrate-headless.sh<br/><i>PHASES array + handlers</i>"]
    end

    subgraph "Infrastructure"
        DET[".apeekkit/scripts/bash/<br/>detect-phase.sh<br/><i>Artifact → phase mapping</i>"]
        BLD[".apeekkit/scripts/bash/<br/>build-agent-prompt.sh<br/><i>CMD → prompt builder</i>"]
        YAML[".apeekkit/contracts/<br/>phase-contracts.yaml<br/><i>Source of truth</i>"]
        VAL[".apeekkit/scripts/bash/<br/>check-phase-contract.sh<br/><i>Gate validator</i>"]
    end

    subgraph "Documentation"
        CLM["CLAUDE.md<br/><i>Command table + pipeline</i>"]
        PHS["docs/phases.md<br/><i>This file</i>"]
    end

    YAML -->|"generate-spec-stubs.sh"| CMD
    CMD -->|"phase table + dispatch"| ORC
    CMD -->|"PHASES + handler"| RUN
    BLD -->|"reads"| CMD
    RUN -->|"calls"| BLD
    RUN -->|"calls"| DET
    RUN -->|"calls"| VAL
    VAL -->|"reads"| YAML
    ORC -->|"calls"| DET
    CMD -->|"command reference"| CLM
```

**File counts** (current):
- Commands: 28 (`.claude/commands/apeekkit.*.md`)
- Bash scripts: 27 (`.apeekkit/scripts/bash/*.sh`)
- Templates: 23 (`.apeekkit/templates/*.md`)
- Integration scenarios: 42 (`tests/scenarios/*.test.sh`)

---

## 2. Phase model

Each phase declares (in `phase-contracts.yaml`):

| Field | What it is |
|---|---|
| `agent` | Who executes — LLM spec `apeekkit.<name>` or `bash (<script>.sh)` |
| `consumes` | Files/data required as input |
| `produces` | Files/artifacts expected as output |
| `post_conditions` | Machine-checkable invariants after execution |

Between phases, `orchestrate-headless.sh` inserts a gate that calls `check_phase_gate PHASE_X` — the validator runs all post_conditions and reports pass/fail.

### Gate behavior

| Mode | On gate fail |
|---|---|
| **LANDING** | **Block + retry** — re-invokes the agent with injected `CONTRACT_FAILURES` diagnostic, up to `MAX_GATE_RETRIES` (default 2). If still failing → `update_phase_log $phase blocked_contract` + exit 1 |
| **FULL** | **Warn-only** — logs `❌ Gate FAIL: $phase`, pipeline continues. For backward compatibility with projects not yet adapted to contracts |

Warn → block migration for FULL: when a project consistently catches fails on stable code, remove the `|| true` suffix in the handler.

---

## 3. Adding a new phase — unified checklist

Adding phase `PHASE_X` with agent `apeekkit.x`. Every item must be completed — skipping any item = inconsistency bug.

### 3.1. Declare in contracts YAML

```yaml
# .apeekkit/contracts/phase-contracts.yaml
phases:
  PHASE_X:
    agent: apeekkit.x   # or "bash (x-script.sh)" for bash-only phases
    consumes:
      - path: "{FEATURE_DIR}/prereq.md"
        required: true
      - path: "{FEATURE_DIR}/*_mobile.md"
        include_mobile: true   # signal for consumers: read mobile files too
    produces:
      - path: "{FEATURE_DIR}/x-artifact.md"
        required: true
    post_conditions:
      - id: XArtifactPresent
        description: "x-artifact.md created and > 200 bytes"
        check:
          type: min-file-size
          target: "{FEATURE_DIR}/x-artifact.md"
          min_bytes: 200
```

### 3.2. Generate spec stubs

```bash
bash .apeekkit/scripts/bash/generate-spec-stubs.sh
```

Adds/updates the `<!-- GENERATED FROM CONTRACT -->` block in `.claude/commands/apeekkit.x.md`. Bash-only phases (agent in `bash (...)` format) are intentionally skipped — no `.md` spec needed.

### 3.3. Write command spec

Create `.claude/commands/apeekkit.x.md` with content **outside** the generated block:
- Frontmatter: `description`, `handoffs`
- `$ARGUMENTS` placeholder
- Language section (project's primary natural language for output, English for source)
- Output: what file does it write? (`verification/report-x.md`, `verification/tasks-review.md`, etc.)
- Return format: JSON (not YAML) if consumed by orchestrator
- Critical Rules section

Do **not** edit between `<!-- GENERATED FROM CONTRACT -->` and `<!-- /GENERATED FROM CONTRACT -->` — the pre-commit hook will block the commit. Behavior lives in prose outside that block (preserved on regeneration).

### 3.4. Update orchestrate-headless.sh

**Five locations** to update:

1. **`PHASES_*` array** — add `PHASE_X` in correct position
   ```bash
   PHASES_FULL=(... PHASE_X ... PHASE_DONE)
   # or PHASES_LANDING / PHASES_LITE
   ```

2. **Flag variable**
   ```bash
   NO_X=false
   ```

3. **Flag parsing** — add `--no-x` case + include in `--lite`
   ```bash
   --lite) LITE=true; NO_BEHAVIORAL=true; NO_REVIEW=true; NO_X=true; ...
   --no-x) NO_X=true; shift ;;
   ```

4. **Phase handler** — `if [[ "$phase" == "PHASE_X" ]]` block
   ```bash
   if [[ "$phase" == "PHASE_X" ]]; then
     echo ""
     echo "═══ PHASE_X ═══"
     if [[ "$DRY_RUN" == true ]]; then
       echo "  [DRY RUN] Would dispatch: x"
     else
       run_phase "x" "" "PHASE_X" || {
         echo "❌ BLOCKED — x failed"
         exit 1
       }
       check_phase_gate "PHASE_X" || true    # FULL = warn-only
     fi
     update_phase_log "PHASE_X"
     continue
   fi
   ```

   For LANDING phases — use `run_phase_with_gate` (blocking with retry):
   ```bash
   run_phase_with_gate "x" "$args" "PHASE_X" "PHASE_X" || {
     echo "❌ BLOCKED (contract retry exhausted)"
     exit 1
   }
   ```

5. **Help text** — update usage section with new flag

### 3.5. Update PHASE_AGENT map

```bash
declare -A PHASE_AGENT=(
  ...
  [PHASE_X]="x"
)
```

### 3.6. Update detect-phase.sh

Only if the phase has a disk artifact:
- Add artifact detection (`has_x=false; [[ -f "..." ]] && has_x=true`)
- Add to phase determination logic
- Add to JSON output
- Add to text output

### 3.7. Update templates

- **`.apeekkit/templates/orchestration-template.md`** — add `PHASE_X` checkbox in Pipeline Progress section
  ```markdown
  - [ ] PHASE_X → apeekkit.x *(skip if --lite or --no-x)*
  ```
- **`.apeekkit/templates/epic-orchestration-template.md`** — if phase applies to epic-level (not sub-spec), add to Epic Pipeline Progress

### 3.8. Update chat orchestrator (`apeekkit.orchestrate.md`)

Six edits:

1. **Phase sequence** — add `PHASE_X` in ordering line
   ```
   PHASE_SPECIFY < ... < PHASE_X < ... < PHASE_DONE
   ```

2. **Skip rules**
   ```
   - `PHASE_X`: Skip if `--lite` or `--no-x` flag
   ```

3. **Phase dispatch table**
   ```
   | PHASE_X | apeekkit.x | `"task description"` |
   ```

4. **Dispatch section** — numbered step (e.g., `5f-bis`, `Step 8b`) with:
   - When to run
   - Skip conditions
   - `runSubagent()` call
   - Artifact validation (`test -s`)
   - Merge logic (if writes to report)

5. **Report merge** (if verification phase) — add to merge step
   ```bash
   if [ -f "report-x.md" ]; then
     cat "report-x.md" >> "report.md"
   fi
   ```

6. **Epic sub-spec pipeline** — update step list in epic loop if applicable

### 3.9. Update CLAUDE.md command table

Add the new command to Commands Quick Reference.

### 3.10. Epic runner (`orchestrate-headless-epic.sh`)

- If phase applies to sub-spec pipeline → no changes (single-spec runner handles it)
- If phase is epic-level only (e.g., `INTEGRATE`, `DECOMPOSE`) → add handler in epic runner

### 3.11. Write a test

Create a fixture with post_conditions happy path + mutation for each check. Use `s38-phase-gate-logic.test.sh` as a template.

### 3.12. Consumer project sync

- Copy updated files to all consumer projects (monorepos using apeek-kit)
- Verify consumer CLAUDE.md references new phase (if it has a pipeline section)

### 3.13. Verification — grep recipe

After all edits:

```bash
# Phase sequence matches
grep "PHASE_SPECIFY < " orchestrate.md
grep "PHASES=" orchestrate-headless.sh

# Command exists
test -f .claude/commands/apeekkit.x.md

# References in orchestrate
grep -c "PHASE_X" orchestrate.md         # ≥ 3 (sequence + skip + dispatch)
grep -c "apeekkit.x" orchestrate.md       # ≥ 1 (dispatch table)

# References in runner
grep -c "PHASE_X" orchestrate-headless.sh   # ≥ 2 (PHASES + handler)
grep -c "NO_X" orchestrate-headless.sh      # ≥ 3 (init + parse + use)

# Templates updated
grep "PHASE_X" .apeekkit/templates/orchestration-template.md   # ≥ 1

# Contract sync
grep "PHASE_X" .apeekkit/contracts/phase-contracts.yaml   # ≥ 1

# build-agent-prompt works
bash build-agent-prompt.sh x "" | head -3

# Syntax valid
bash -n orchestrate-headless.sh

# Dry-run shows phase
bash orchestrate-headless.sh --dry-run "test" | grep "PHASE_X"
```

---

## 4. Adding a new check type

### 4.1. Declare in YAML (any phase)

```yaml
post_conditions:
  - id: MyCustomCheck
    check:
      type: my-custom-check
      target: "{FEATURE_DIR}/foo.md"
      expected_property: "bar"
```

### 4.2. Implement in `check-phase-contract-impl.js`

Add a handler to the `CHECKS` object:

```javascript
const CHECKS = {
  // ... existing checks
  "my-custom-check": (cfg, ctx) => {
    const target = expandTemplate(cfg.target, ctx);
    // ... logic
    return {
      pass: true | false,
      detail: "human-readable summary of what was checked and result",
    };
  },
};
```

### 4.3. Conventions

- Return `{pass: boolean, detail: string}`
- `detail` — one line for `--format summary`, human-readable (agents read this for self-diagnostics on retry)
- If the check is not applicable in the current context (e.g. mode-specific or content-specific) → return `{pass: true, detail: '... → skipped'}` instead of fail
- Helpers available in the file: `globToFiles`, `readFileSafe`, `expandTemplate`, `pascalToKebab`, `countItems`, `extractTextInBranch`, `textOverlapRatio`

### 4.4. Tests

Add positive + negative scenarios for the new type to `s38-phase-gate-logic.test.sh`.

---

## 5. Updating a phase contract

1. Change YAML (add/remove post-condition, consumes, produces)
2. `bash .apeekkit/scripts/bash/generate-spec-stubs.sh` — regenerates blocks in corresponding specs
3. Commit YAML + regenerated `apeekkit.*.md` together

**Do NOT edit** sections between `<!-- GENERATED FROM CONTRACT -->` markers manually — the pre-commit hook blocks the commit. Behavior (not contract) lives in prose outside the generated block — those sections are preserved on regeneration.

---

## 6. Troubleshooting

### Common mistakes when adding a phase

| Mistake | Consequence | How to catch |
|---|---|---|
| Forgot `PHASES_*` array in runner | Phase never executes | `grep PHASES= runner` |
| Forgot `--lite` skip | Lite mode runs heavy phase | `grep "LITE=true" runner` |
| Wrong position in sequence | Phase runs before its input exists | Compare with `orchestrate.md` ordering |
| No artifact validation | Phase "succeeds" without writing output | `test -s` after dispatch |
| No merge step | `report-x.md` not in merged `report.md` | `grep "report-x" orchestrate.md` |
| YAML return format | Headless Orchestrator can't parse | `grep yaml command.md` = 0 |
| Forgot CLAUDE.md | User doesn't know command exists | `grep "apeekkit.x" CLAUDE.md` |
| Forgot `orchestration-template.md` | New runs miss phase in journal checklist | `grep "PHASE_X" orchestration-template.md` |
| Forgot consumer project sync | Consumers use stale templates | `diff` templates between repos |

### Common diagnostic errors

**"Cannot read properties of undefined"** — check `type` in YAML does not match any handler in `CHECKS`. Look for typos.

**"glob pattern returned no files"** — path in YAML is relative to runner CWD (feature-dir or repo root). Ensure correct `{FEATURE_DIR}` template layout.

**Gate passes when it should fail (false negative)**
- Regex too broad — add `\b` boundaries
- For `required_patterns_any` → add `explicitly_not_enough` for style-only patterns that should be rejected
- For content-branch checks — enable `check_content_diff: true` for text-overlap subcheck

**Gate blocks when it shouldn't (false positive)**
- `required_patterns_any` may match legit code — reinforce regex with `\b` boundaries
- `only_when` conditions — add a narrow condition (`mode: LANDING`, `phase_artifacts_present: ...`)

**`apeekkit.*.md` doesn't receive a generated block**
- Agent name in YAML does not match format `apeekkit.<name>` (regex `^apeekkit\.[a-z0-9.-]+$`)
- Bash-only phases (`bash (<script>.sh)`) are intentionally skipped

**Pre-commit hook blocks commit with incorrect diagnostics**
- `bash .apeekkit/scripts/bash/generate-spec-stubs.sh` regenerates. Commit again.

---

## 7. Versioning

YAML file header:

```yaml
version: 1
scope: LANDING + FULL
```

**Breaking change** (removed check type, changed semantic):
- Bump `version: N+1`
- Update validator `check-phase-contract-impl.js` — add handling for old format with warning "deprecated, upgrade to v{N+1}"
- Update "Breaking changes" section of this guide

**Non-breaking** additions (new check types, new post_conditions on existing phases, new phases) — no version bump needed.

---

## Related

- [`.apeekkit/contracts/phase-contracts.yaml`](../.apeekkit/contracts/phase-contracts.yaml) — source contracts
- [`check-phase-contract.sh`](../.apeekkit/scripts/bash/check-phase-contract.sh) / [`check-phase-contract-impl.js`](../.apeekkit/scripts/bash/check-phase-contract-impl.js) — validator
- [CLAUDE.md](../CLAUDE.md) — pipeline reference for AI agents
- [CHANGELOG.md](../CHANGELOG.md) — release history
