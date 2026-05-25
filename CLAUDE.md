# apeek-kit

Toolkit for Spec-Driven Development (SDD) with Claude Code.

> **User-facing docs:** [README.md](README.md) | [CONTRIBUTING.md](CONTRIBUTING.md)

## Workflow Overview

```
Full:    INTAKE → SPECIFY → FLOW_ANALYSIS → PLAN → [UI] → TASKS → TASKS_REVIEW → IMPLEMENT → VERIFY → AUDIT → FIX → DONE
Lite:    SPECIFY → PLAN → [UI] → TASKS → IMPLEMENT → VERIFY (structural+boundary) → FIX → DONE   (--lite implies --no-intake)
Landing: INTAKE → SPECIFY → FIGMA_EXTRACT → ASSET_DOWNLOAD → PLAN_LITE → UI → TASKS_LITE → IMPLEMENT → IMPLEMENT_UI → VERIFY_VISUAL → FIX_VISUAL → DONE
Epic:    DECOMPOSE → RESEARCH_EPIC (intake --mode epic) → SPECIFY_ALL → [single-spec ×N] → INTEGRATE → CROSS_AUDIT → EPIC_FIX → DONE

INTAKE = codebase research + Figma get_metadata (landing) + decomposition proposal (epic)
         + Open Questions block (read-only, ≤6000 chars)
VERIFY = verify-structural → verify-boundary → verify-behavioral → verify-focused-review → merge report.md
AUDIT  = audit-spec (semantic: FR values vs code)
```

## Commands (28)

### Pre-flight (1)

| Command            | Purpose                                                                                                                                                                                                                                                             |
| ------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `/apeekkit.intake` | Universal pre-phase. Mode-routing: `--mode {single\|landing\|epic}`. Reads `--input` files, scans codebase for related types/commands, for landing — Figma `get_metadata` discovery + section/mobile-pair detection. Auto-runs first in PHASES_FULL/PHASES_LANDING. |

> `apeekkit.research-epic` deprecated — alias for `/apeekkit.intake --mode epic`.

### Core (9)

| Command                   | Purpose                                                  |
| ------------------------- | -------------------------------------------------------- |
| `/apeekkit.specify`       | Feature spec from description                            |
| `/apeekkit.plan`          | Tech plan + research + data-model + contracts            |
| `/apeekkit.flow-analysis` | User-flow completeness (dead ends, cascades, gaps)       |
| `/apeekkit.tasks`         | Break plan into actionable tasks                         |
| `/apeekkit.tasks-review`  | Blind reverse-engineering of tasks.md                    |
| `/apeekkit.implement`     | Execute tasks (logic + structure)                        |
| `/apeekkit.verify`        | Dispatcher: structural → boundary → behavioral → focused |
| `/apeekkit.audit-spec`    | Semantic audit: FR values vs code                        |
| `/apeekkit.fix`           | Fix issues from `report-*.md`                            |

### Verify modules (7)

| Command                           | Catches                                                       |
| --------------------------------- | ------------------------------------------------------------- |
| `/apeekkit.verify-structural`     | Task completion, FR coverage, graph, security, contracts      |
| `/apeekkit.verify-boundary`       | Response shapes, Zod ↔ logic, route conflicts, unique indexes |
| `/apeekkit.verify-behavioral`     | User journeys, handlers, persistence, wire completeness       |
| `/apeekkit.verify-focused-review` | Edge cases, OWASP, concurrency, privacy, scope creep          |
| `/apeekkit.verify-ui`             | UI components vs `ui/*.md` + design system                    |
| `/apeekkit.verify-visual`         | Playwright + Figma MCP: responsive, overflow, z-index         |

### UI / Landing (7)

| Command                    | Purpose                                                  |
| -------------------------- | -------------------------------------------------------- |
| `/apeekkit.figma-extract`  | Read-only parallel Figma extraction                      |
| `/apeekkit.asset-download` | Download Figma assets + update `_index.md` Asset Mapping |
| `/apeekkit.ui`             | UI specs from spec.md + Figma URL                        |
| `/apeekkit.ui-plan`        | UI specs without Figma (from spec + plan)                |
| `/apeekkit.implement-ui`   | Style components per Figma + `ui/*.md`                   |
| `/apeekkit.fix-visual`     | Fix visual findings (CSS only)                           |

### Orchestration (5)

| Command                            | Purpose                                                           |
| ---------------------------------- | ----------------------------------------------------------------- |
| `/apeekkit.orchestrate`            | Chat Orchestrator (alt to Headless Orchestrator)                  |
| `/apeekkit.decompose`              | Decompose epic into 2-5 sub-specs                                 |
| `/apeekkit.cross-audit`            | Cross-feature dependency + conflict analysis (epic CROSS_AUDIT)   |
| `/apeekkit.cross-audit-behavioral` | Behavioral cross-feature: journeys, rules, permissions, lifecycle |
| `/apeekkit.research-epic`          | _(deprecated — alias for `/apeekkit.intake --mode epic`)_         |

### Init (1)

| Command                  | Purpose                                      |
| ------------------------ | -------------------------------------------- |
| `/apeekkit.constitution` | Project principles (TDD, stack, constraints) |

## Three flows mental model

Three execution flows produce identical artifacts but differ operationally. The three exist because the trade-offs between control, interactivity, and determinism are real — and one tool cannot win on all three axes:

> **Step by step commands (Manual)** = you are the driver. Phase-by-phase, full inspection between steps.
> **Chat Orchestrator** = autopilot in one Claude Code session. Adaptive, interactive, can intervene.
> **Headless Orchestrator** = N independent pilots, coordinated by bash. Deterministic, CI-ready, zero attention decay.

| Parameter          | Manual          | Chat Orch.          | Headless Orch.              |
| ------------------ | --------------- | ------------------- | --------------------------- |
| LLM contexts       | 1 growing       | 1 main + N subagent | N fresh                     |
| Attention decay    | High            | Med                 | None                        |
| Determinism        | None            | Low                 | High                        |
| Verify rigor       | Optional        | Best-effort         | **Strict** (gates blocking) |
| Token cost (small) | **Cheapest**    | Cheap               | Average                     |
| Token cost (large) | Hits ctx limit  | Hits ctx limit      | **Only viable**             |
| Production fit     | Side / learning | Mid features        | **Critical path**           |

**Rule of thumb**: Manual for learning/small, Chat Orchestrator for mid features, Headless Orchestrator for production-grade / large / CI.

Headless is dearer in tokens but more resilient — _determinism_, _no attention decay_, _recoverable_. NOT cheaper (cold-start prompts).

## Headless Orchestrator

Deterministic state machine — each phase runs as fresh `claude -p` context (zero attention decay):

```bash
.apeekkit/scripts/bash/orchestrate-headless.sh "Add JWT authentication"           # Full (~60-120 min)
.apeekkit/scripts/bash/orchestrate-headless.sh --lite "Add filter to table"       # Lite (~30-50 min)
.apeekkit/scripts/bash/orchestrate-headless.sh --landing "Landing: <figma-url>"   # Landing
.apeekkit/scripts/bash/orchestrate-headless-epic.sh "Assessment 360"              # Epic
```

Flags: `--resume`, `--from PHASE_X`, `--no-intake`, `--no-behavioral`, `--no-review`, `--no-audit`, `--no-visual`, `--dry-run`, `--install-hooks`.

**INTAKE-specific flags:**

- `--input <file>` — feed gigaspec/notes/brief; intake reads + cross-refs with codebase. Multiple files OK (`--input a.md b.md`).
- `--skip-oq` — Open Questions become `[NEEDS DECISION]` markers in spec.md (instead of block-and-resume).
- `--answers <file.yaml>` — pre-supplied answers for CI/batch mode.

**`--lite` skips 6 phases**: intake, flow-analysis, tasks-review, verify-behavioral, verify-focused-review, audit-spec. ⚠ NOT for: auth, payment, PII, multi-step journeys, WebSocket, migrations changing data, refactors >5 files. Use granular `--no-X` flags for precision skipping.

## Constitution

Modular blocks in `.apeekkit/configs/constitutions/blocks/` — 40 atomic blocks across 8 categories (stack, data, security, ux-ui, principles, build-deploy, developing, bootstrap). 2 presets:

- `preset-web-fullstack.md` — Postgres + Express/Next + Docker
- `preset-frontend-demo-mvp.md` — frontend MVP demo

`/apeekkit.constitution` supports both monolithic legacy configs and modular block assembly.

## Tests

`tests/` — single entry point for both test layers. Run `cd tests && bash run-all.sh` (~10-15 sec).

- **Unit (BATS)**: `unit/bash/*.bats` — 138 cases / 8 files. Tests individual bash scripts in isolation (input → output).
- **Integration (scenarios)**: `scenarios/*.test.sh` — 42 scenarios. Tests full pipeline — orchestrator + LLM cassettes + Figma MCP mock + phase contracts.

Validates: detect-phase, compute-scores, runner-modes (`--lite`/`--landing`/`--full`), prompt-bloat baseline, apeek-kit-lint, constitution-blocks integrity, phase-contracts pass 1-9, asset-download gates, Figma MCP mock, **PHASE_INTAKE: codebase research, gigaspec parsing, Figma section discovery, OQ workflow, --input flag, confidence levels, gates** (s51-s67).

## Manual flow safety net

After `/apeekkit.implement`, run `/apeekkit.verify` → `/apeekkit.audit-spec` → `/apeekkit.fix`.

Selective verify when full pipeline is overkill:

| Change type                             | Run                               |
| --------------------------------------- | --------------------------------- |
| Backend logic only                      | `/apeekkit.verify-structural`     |
| API / form / Zod schema                 | `/apeekkit.verify-boundary`       |
| User journeys (multi-step, events)      | `/apeekkit.verify-behavioral`     |
| Security-sensitive (auth, payment, PII) | `/apeekkit.verify-focused-review` |
| UI changed                              | `/apeekkit.verify-ui`             |
| Landing from Figma                      | `/apeekkit.verify-visual`         |

## Scripts API

All scripts in `.apeekkit/scripts/bash/` support `--json` for structured output. Bash only.

Key utilities:

- `orchestrate-headless.sh` — pipeline state machine
- `check-prerequisites.sh` — feature paths + readiness
- `parse-tasks.sh` — task status filtering
- `detect-phase.sh` — current phase from artifacts
- `detect-ui-tasks.sh` — UI task detection in tasks.md
- `download-figma-assets.sh` — Figma MCP asset fetch
- `graph-check.sh` — dependency graph validation
- `validate-ui-specs.sh` — `ui/*.md` validation
- `generate-plan-lite.sh` / `generate-tasks-lite.sh` — landing pipeline generators
- `check-phase-contract.sh` — phase contracts gate (FIX-025+)
- `install-git-hooks.sh` — installs apeek-kit pre-commit hook (FIX-032)

## Directory Structure

```
.claude/commands/                       # 28 slash commands (all apeekkit.*.md)
.apeekkit/
├── configs/constitutions/              # 40 modular blocks + 2 presets
├── memory/constitution.md              # Project principles
├── scripts/bash/                       # 27 utility scripts (--json API)
├── contracts/                          # phase-contracts.yaml
└── templates/                          # 23 templates (spec, plan, tasks, audit, ui, ...)
specs/NNN-feature/                      # Created by `create-new-feature.sh` or `/apeekkit.specify`
tests/                           # 138 BATS unit + 42 integration scenarios
docs/                                   # index, phases
```

## Conventions

- **Language**: Output docs in English, source artifacts in English where standard
- **Paths**: Always absolute in scripts
- **IPC**: JSON between scripts (`--json` flag)
- **Branch naming**: `NNN-short-name` (e.g., `005-user-auth`)
- **Task status**: `[ ]` pending, `[X]` completed
- **Risk levels**: `[critical]`, `[high]`, `[medium]`, `[low]`

## Key files per feature

| File                     | Purpose                                            |
| ------------------------ | -------------------------------------------------- |
| `constitution.md`        | Project principles (TDD, tech stack, constraints)  |
| `spec.md`                | Feature specification (user stories, requirements) |
| `plan.md`                | Technical implementation plan                      |
| `tasks.md`               | Actionable tasks with risk levels                  |
| `research.md`            | Technical decisions and rationale                  |
| `data-model.md`          | Database schema, entities                          |
| `contracts/`             | API specifications (OpenAPI, GraphQL)              |
| `ui/*.md`                | UI component specifications (from Figma)           |
| `verification/report.md` | Final verification report (merged from modules)    |

## Error Handling

- Scripts return non-zero exit code on failure
- JSON output includes `success: false` and `error` field
- Verify modules log issues with severity: critical > high > medium > low
