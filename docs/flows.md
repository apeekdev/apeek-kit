# Flows in depth — comparison, modes, decision tree

apeek-kit ships three execution flows. They produce the same artifacts and walk the same phase sequence, but optimize for different operational contexts. This doc covers the detailed trade-offs, pipeline modes, decision tree, and `--lite` safety rules.

> Looking for a brief overview? → [README.md](../README.md). Per-command details → [commands.md](commands.md). Phase mechanics and contracts → [phases.md](phases.md).

---

## Comparison

| Parameter             | Step by step (Manual)                          | Chat Orchestrator                           | Headless Orchestrator                 |
| --------------------- | ---------------------------------------------- | ------------------------------------------- | ------------------------------------- |
| **Command**           | `/apeekkit.specify` → `/plan` → `/tasks` → ... | `/apeekkit.orchestrate "..."`               | `bash orchestrate-headless.sh "..."`  |
| **State**             | In Claude session (growing context)            | In orchestrator session (JSON state + chat) | On disk (`phase-log.md`, artifacts)   |
| **LLM contexts**      | 1 growing                                      | 1 main + N sub-agents                       | N **completely fresh** `claude -p`    |
| **Attention decay**   | High risk on long runs                         | Medium (session grows)                      | **Zero** (each phase fresh)           |
| **Determinism**       | None                                           | Low                                         | **High**                              |
| **Verify rigor**      | Optional (user decides)                        | Best-effort (LLM may skip)                  | **Strict** (gates blocking)           |
| **Resume failed run** | Manual                                         | `--resume`                                  | `--resume` (from disk state)          |
| **Setup**             | Claude Code only                               | Claude Code only                            | + `bash`, `jq`, `claude` CLI          |
| **Inline visibility** | Full (everything in chat)                      | Full (everything in chat)                   | Log output only                       |

---

## Speed vs quality tradeoff

| Flow                  | Real time (avg feature) | Bugs caught before commit                       |
| --------------------- | ----------------------- | ----------------------------------------------- |
| Step by step (Manual) | 15-30 min               | Depends on your discipline — verify is optional |
| Chat Orchestrator     | 30-60 min               | LLM does best-effort verify, may skip phases    |
| Headless Orchestrator | 60-120 min              | All verify modules mandatory, gates blocking    |

Headless takes longer because it is **guaranteed** thorough. Manual is faster — but bugs surface later (in code review / production / next sprint).

---

## Token cost (honest)

All three flows read the same files and write the same artifacts — token count does not differ much **in content**. What differs:

- **Manual** — single session, max prompt cache reuse → cheapest for small features
- **Chat Orchestrator** — single main session + Agent dispatches → balanced
- **Headless Orchestrator** — N **fresh** `claude -p` calls → cold-start prompts, **usually more expensive** in API cost

**Headless Orchestrator does NOT save tokens.** Its real advantages are _determinism_, _resilience_, _no attention decay_ — not _cost_.

---

## Decision tree

```
Learning / experiment / trivial fix:        → Manual
Bug fix / small feature in known code:      → Manual or Headless --lite
Regular feature (mid size, single module):  → Chat Orchestrator
Large feature (multi-module, integration):  → Headless Orchestrator
Landing with Figma:                         → Headless Orchestrator --landing
Epic (2-5 sub-specs):                       → Headless Orchestrator (epic mode)
Production-grade with mandatory gates:      → Headless Orchestrator
CI / batch / automation:                    → Headless Orchestrator
Security/auth/payment/PII feature:          → Headless Orchestrator (full, NOT --lite)
```

---

## Pipeline modes

apeek-kit defines **four canonical phase sequences**. Headless Orchestrator selects them via flags (`--lite`, `--landing`; epic uses a separate runner). Chat Orchestrator honors the same flags. In Manual flow modes are a recommended convention — you run whichever phases you need.

```
Full     (default)        : INTAKE → SPECIFY → FLOW_ANALYSIS → PLAN → [UI] → TASKS
                            → TASKS_REVIEW → IMPLEMENT → VERIFY → AUDIT → FIX → DONE

Lite     (--lite)         : SPECIFY → PLAN → [UI] → TASKS → IMPLEMENT
                            → VERIFY (structural + boundary) → FIX → DONE
                            (--lite implies --no-intake)

Landing  (--landing)      : INTAKE → SPECIFY → FIGMA_EXTRACT → ASSET_DOWNLOAD
                            → PLAN_LITE → UI → TASKS_LITE → IMPLEMENT
                            → IMPLEMENT_UI → VERIFY_VISUAL → FIX_VISUAL → DONE

Epic     (epic runner)    : DECOMPOSE → RESEARCH_EPIC (intake --mode epic)
                            → SPECIFY_ALL → [single-spec ×N]
                            → INTEGRATE → CROSS_AUDIT → EPIC_FIX → DONE

INTAKE  = codebase research + Figma discovery (landing) +
          decomposition proposal (epic) + Open Questions block
          (read-only, ≤6000 chars artifact)
VERIFY  = verify-structural → verify-boundary → verify-behavioral
          → verify-focused-review → merge report.md
AUDIT   = audit-spec (FR values in code vs spec)
```

`PHASE_INTAKE` runs first in almost all modes — codebase scan, reads `--input` files (gigaspec/notes); for landing, Figma `get_metadata` discovery with auto-detection of sections and mobile-pairs.

---

## Examples

```bash
# Manual (Claude Code)
/apeekkit.constitution                ← one-time
/apeekkit.intake Add JWT auth + login page
/apeekkit.specify Add JWT auth + login page
/apeekkit.flow-analysis
/apeekkit.plan
/apeekkit.figma-extract <figma-url>   ← only if UI is involved
/apeekkit.ui <figma-url>              ← only if UI is involved
/apeekkit.tasks
/apeekkit.tasks-review
/apeekkit.implement
/apeekkit.implement-ui                ← only if UI is involved
/apeekkit.verify
/apeekkit.verify-ui                   ← only if UI is involved
/apeekkit.verify-visual               ← only for landing
/apeekkit.audit-spec
/apeekkit.fix

# Chat Orchestrator (Claude Code)
/apeekkit.orchestrate "Add JWT auth + login page"
/apeekkit.orchestrate --lite "Add logout button"
/apeekkit.orchestrate --landing "Home: https://figma.com/file/..."

# Headless Orchestrator (terminal)
.apeekkit/scripts/bash/orchestrate-headless.sh "Add JWT auth"
.apeekkit/scripts/bash/orchestrate-headless.sh --lite "Add logout button"
.apeekkit/scripts/bash/orchestrate-headless.sh --landing "Home: https://figma.com/file/..."
.apeekkit/scripts/bash/orchestrate-headless-epic.sh "Assessment 360"
```

---

## Resume / dry-run

```bash
# Show which phases will run (without executing)
.apeekkit/scripts/bash/orchestrate-headless.sh --dry-run --feature-dir specs/042-auth

# Continue an interrupted run from the current phase
.apeekkit/scripts/bash/orchestrate-headless.sh --resume --feature-dir specs/042-auth

# Start from a specific phase
.apeekkit/scripts/bash/orchestrate-headless.sh --from PHASE_VERIFY --feature-dir specs/042-auth
```

---

## Headless flags reference

| Flag                  | Effect                                                            |
| --------------------- | ----------------------------------------------------------------- |
| `--lite`              | Lite mode (skip intake, flow-analysis, tasks-review, behavioral, audit) |
| `--landing`           | Landing mode (use `PHASES_LANDING`)                               |
| `--feature-dir <path>` | Work with a specific feature directory                            |
| `--resume`            | Continue interrupted run from current phase                        |
| `--from PHASE_X`      | Start from specified phase                                         |
| `--to PHASE_X`        | Stop at specified phase                                            |
| `--input <file>`      | Feed gigaspec/notes/brief into PHASE_INTAKE (repeatable)           |
| `--no-intake`         | Skip PHASE_INTAKE                                                  |
| `--skip-oq`           | Open Questions → `[NEEDS DECISION]` markers (no block-and-resume)  |
| `--answers <file>`    | Pre-supplied OQ answers (YAML)                                     |
| `--no-review`         | Skip tasks-review                                                  |
| `--no-audit`          | Skip audit-spec                                                    |
| `--no-behavioral`     | Skip verify-behavioral                                             |
| `--no-flow-analysis`  | Skip flow-analysis                                                 |
| `--no-visual`         | Skip verify-visual (landing only)                                  |
| `--dry-run`           | Show plan without executing                                        |
| `--install-hooks`     | One-shot install of git pre-commit hooks                           |

Chat Orchestrator additionally supports `--single` (force single-spec), `--specs N` (force decompose into N sub-specs), `--interactive` (enable interactive question rounds in PHASE_PLAN), `--no-metrics`.

---

## ⚠ When NOT to use `--lite`

`--lite` skips **5 phases**: intake, flow-analysis, tasks-review, verify-behavioral, verify-focused-review, audit-spec. Saves ~30-60 minutes of pipeline at the cost of 3-5× more bugs reaching production.

**Do not use `--lite` for:**

- Auth / authz / permissions
- Payments / billing
- PII / privacy
- Multi-step user journeys
- WebSocket / real-time state sync
- Migrations changing existing data
- Refactors touching >5 files

`--lite` is for **localized changes in known code** that do not cross any of these categories.

### Granular alternative

Instead of `--lite` (drops all 5 phases) you can disable selectively:

```bash
--no-flow-analysis    # skip user-flow gap detection
--no-review           # skip tasks-review (blind reverse-engineering)
--no-behavioral       # skip behavioral verify (journeys, persistence)
--no-audit            # skip audit-spec (FR values vs code)
--no-visual           # skip visual verify (landing only)
```

Combine as needed: e.g. `--no-review --no-behavioral` is faster than full but stricter than `--lite`.
