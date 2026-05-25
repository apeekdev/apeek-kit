# Commands reference (28)

Complete catalogue of `/apeekkit.*` slash commands grouped by role in the pipeline. Each command runs in Claude Code; the headless and chat orchestrators dispatch the same commands under the hood.

> Looking for a higher-level overview? → [README.md](../README.md). Phase mechanics and contracts → [phases.md](phases.md). Detailed flow comparison and pipeline modes → [flows.md](flows.md).

---

## Pre-flight (1)

| Command            | Purpose                                                                                       |
| ------------------ | --------------------------------------------------------------------------------------------- |
| `/apeekkit.intake` | Codebase discovery + Figma `get_metadata` (landing) + gigaspec parsing + Open Questions block |

Runs before `specify` to ground the upcoming work in reality. Scans the existing code for relevant types, commands, and files; for landing mode pulls Figma section/mobile-pair structure via `get_metadata`; can ingest gigaspec/customer-brief files via `--input`. Writes `intake.md` (≤6000 chars artifact) with an **Open Questions** block — HIGH-severity OQs block the pipeline until answered (override with `--skip-oq` or `--answers <file.yaml>`). Modes: `--mode {single|landing|epic}`.

> `apeekkit.research-epic` is deprecated — alias for `/apeekkit.intake --mode epic`.

---

## Core (9)

| Command                   | Purpose                                                |
| ------------------------- | ------------------------------------------------------ |
| `/apeekkit.specify`       | Feature specification from natural-language description |
| `/apeekkit.flow-analysis` | User-flow completeness (dead ends, cascades, gaps)      |
| `/apeekkit.plan`          | Technical plan + research + data model + contracts      |
| `/apeekkit.tasks`         | Tasks with priorities and dependencies                  |
| `/apeekkit.tasks-review`  | Blind reverse-engineering of `tasks.md` — find gaps     |
| `/apeekkit.implement`     | Implementation from `tasks.md`                          |
| `/apeekkit.verify`        | Verify-module dispatcher                                |
| `/apeekkit.audit-spec`    | Semantic audit: FR values in code vs spec               |
| `/apeekkit.fix`           | Fix issues from `report-*.md`                           |

### `/apeekkit.specify`

Reads the feature description (or `intake.md` if present) and writes `spec.md` — user stories, functional requirements, acceptance criteria, user scenarios. This is the "business analytics" artifact. If anything is underspecified, the agent records an **Open Questions** block; downstream phases either prompt for answers or convert them to `[NEEDS DECISION]` markers (with `--skip-oq`).

### `/apeekkit.flow-analysis`

Runs after `specify` and before `plan`. Reads `spec.md` and looks for **dead ends** (states with no exit), missing **back-paths**, missing **error states**, **implied navigation** without explicit definition, and **cascade impacts** (state X affects state Y but Y isn't updated). Writes findings into `spec.md`'s Open Questions section. This is the "clarify" step — it catches design holes before architecture is committed.

### `/apeekkit.plan`

Reads `spec.md` (and `intake.md` if present) and writes the technical plan: `plan.md` (architecture, decisions), `research.md` (rationale for technology choices), `data-model.md` (database schema, entities, relationships), `contracts/` (API specifications, OpenAPI/GraphQL). Honors `.apeekkit/memory/constitution.md`. This is the "system analytics" output.

### `/apeekkit.tasks`

Reads `plan.md` (and `ui/*.md` if applicable) and emits `tasks.md` — an ordered, dependency-aware breakdown with risk levels (`[critical]`, `[high]`, `[medium]`, `[low]`). Each task can include an `<!-- exec: -->` block describing a deterministic verification command (e.g. `npx tsc --noEmit`).

### `/apeekkit.tasks-review`

Performs a **blind reverse-engineering** check: given only `tasks.md`, the agent attempts to reconstruct what was intended; the reconstruction is compared against `spec.md`. Catches requirements lost in translation between specify and tasks. Skip on features <5 tasks.

### `/apeekkit.implement`

Executes the actionable tasks in `tasks.md`: writes code, edits files, runs tests as it goes, ticks off `[X]` per task. For non-UI features this is the final code-writing step.

### `/apeekkit.verify`

Dispatcher that runs 4 verify modules sequentially: `verify-structural` → `verify-boundary` → `verify-behavioral` → `verify-focused-review`. Each writes its own `report-{module}.md`; the dispatcher merges them into `verification/report.md`. With `--lite` only `structural` + `boundary` run.

### `/apeekkit.audit-spec`

Deep semantic comparison: takes each functional requirement in `spec.md` with concrete values (numbers, strings, regex patterns) and verifies the **actual implementation** matches. Catches UI semantic bugs that grep-based verify modules miss (e.g. spec says "300ms debounce" but code has `setTimeout(…, 500)`). Writes `verification/report-audit.md`.

### `/apeekkit.fix`

Reads `verification/report.md` (and `report-audit.md`) findings and applies fixes. Cross-references the **source of truth** for each finding (spec.md, ui/*.md, contracts/, design system) so the fix aligns with the original requirement, not just makes the error message go away. Loops up to `MAX_FIX_CYCLES` (default 2).

---

## Verify modules (6 + dispatcher)

| Command                           | Catches                                                              |
| --------------------------------- | -------------------------------------------------------------------- |
| `/apeekkit.verify-structural`     | Task completion, FR coverage, dependency graph, security, contracts  |
| `/apeekkit.verify-boundary`       | Response shapes, Zod ↔ logic, route conflicts, unique indexes        |
| `/apeekkit.verify-behavioral`     | User journeys, handlers, persistence, wire completeness              |
| `/apeekkit.verify-focused-review` | Edge cases, OWASP, concurrency, privacy, scope creep                 |
| `/apeekkit.verify-ui`             | UI components vs `ui/*.md` + design system                           |
| `/apeekkit.verify-visual`         | Playwright + Figma MCP: responsive, overflow, z-index                |

### `/apeekkit.verify-structural`

Static checks: every task `[X]`-ed, every FR has corresponding code, dependency graph has no orphans, OWASP basics (input validation, output escaping, secrets), contract enforcement (Zod schemas match data-model). Fast, deterministic — runs even in `--lite` mode.

### `/apeekkit.verify-boundary`

Boundary contract verification: response shape matches the consumer's expectation, Zod schemas align with manual validation logic, no two routes resolve to the same path, unique indexes declared where uniqueness is asserted in business logic. Catches API/form bugs invisible to per-file review.

### `/apeekkit.verify-behavioral`

Behavioral consistency: each user journey is traced end-to-end, every handler in the spec has an implementation and is wired into the correct route, persistence contracts (what's saved, where, when) match the spec, shared contracts have identical implementations across consumers.

### `/apeekkit.verify-focused-review`

LLM-driven code review focused on the 5 categories most often missed by grep-based checks: edge cases, OWASP top-10, concurrency hazards, privacy/PII leaks, and scope creep (code that does more than the spec asks). Skipped under `--lite`.

### `/apeekkit.verify-ui`

Compares each rendered component against its `ui/<Name>.md` spec — markup structure, design tokens (colors, spacing, typography), state coverage (hover, focus, disabled), responsive behavior described in the spec. Requires `ui/*.md` to exist.

### `/apeekkit.verify-visual`

Landing-mode verification: takes Playwright screenshots at the canonical viewports, retrieves Figma frame images via MCP, computes per-section diffs. Catches mobile responsive bugs, overflow, z-index issues, absolute-positioning misuse — things `verify-ui` misses because they require pixels, not markup.

---

## UI / Landing (6)

| Command                    | Purpose                                                  |
| -------------------------- | -------------------------------------------------------- |
| `/apeekkit.figma-extract`  | Read-only Figma data extraction to `figma-extract/`      |
| `/apeekkit.asset-download` | Download Figma assets + update `_index.md` Asset Mapping |
| `/apeekkit.ui`             | UI specs from `spec.md` + Figma URL                      |
| `/apeekkit.ui-plan`        | UI specs without Figma (from `spec.md` + `plan.md`)      |
| `/apeekkit.implement-ui`   | Style components per Figma and `ui/*.md`                 |
| `/apeekkit.fix-visual`     | Fix visual discrepancies (CSS only, not logic)           |

### `/apeekkit.figma-extract`

Parallel, read-only extraction of Figma design data into `figma-extract/_index.md` + per-section JSON files. Walks frames, captures component metadata, colors, typography, asset references — but downloads no binary assets. Used as input by `/apeekkit.ui` and `/apeekkit.asset-download`.

### `/apeekkit.asset-download`

Downloads Figma assets (logos, icons, mockups, decorative SVGs) listed in `_index.md` Asset Mapping into `public/images/`, then updates Asset Mapping with concrete file paths. Gated by `PHASE_ASSET_DOWNLOAD` contract — Asset Mapping must be 100% complete before downstream phases run.

### `/apeekkit.ui`

Generates `ui/<Component>.md` component specifications from `spec.md` + `plan.md` + Figma URL. Each spec captures markup structure, design tokens, state coverage, responsive behavior, max content width, container constraints.

### `/apeekkit.ui-plan`

Same as `/apeekkit.ui` but without Figma — derives UI specs from `spec.md` + `plan.md` only. Use when no Figma source exists.

### `/apeekkit.implement-ui`

Style and structure components per Figma design and `ui/*.md` specs. Runs after `/apeekkit.implement` (which handles non-UI code).

### `/apeekkit.fix-visual`

Closes findings from `/apeekkit.verify-visual` — applies targeted CSS corrections for mobile responsive, overflow, z-index, absolute-positioning issues. Does not touch component logic.

---

## Orchestration (5)

| Command                            | Purpose                                                                                              |
| ---------------------------------- | ---------------------------------------------------------------------------------------------------- |
| `/apeekkit.orchestrate`            | Chat Orchestrator (alternative to Headless Orchestrator)                                              |
| `/apeekkit.decompose`              | Decompose epic into 2–5 sub-specs with shared contracts                                              |
| `/apeekkit.cross-audit`            | Cross-feature dependency & conflict analysis across multiple specs                                   |
| `/apeekkit.cross-audit-behavioral` | Behavioral cross-feature analysis: journeys, business rules, permissions, UI ownership, lifecycles   |
| `/apeekkit.research-epic`          | _(deprecated — use `/apeekkit.intake --mode epic`)_                                                  |

### `/apeekkit.orchestrate`

Chat-based pipeline driver: reads the feature description, walks phases inside one Claude Code session, dispatches sub-agents via the Agent tool. Accepts `--lite`, `--landing`, `--input`, `--resume`, `--from`, `--single`, `--specs N`, `--interactive`. See [flows.md](flows.md) for flag details.

### `/apeekkit.decompose`

Splits a large feature (epic) into 2–5 ordered sub-specs with shared contracts and a data-model plan. Used as the first phase of epic mode.

### `/apeekkit.cross-audit`

After all sub-specs of an epic are implemented, looks for dependency and conflict issues across them — duplicate definitions, missing wire-ups, contract mismatches. Runs in the `CROSS_AUDIT` phase of epic pipeline.

### `/apeekkit.cross-audit-behavioral`

Behavioral counterpart to `cross-audit` — focuses on user journeys, business rules, permissions, UI ownership boundaries, and state lifecycle conflicts across multiple features.

---

## Init (1)

| Command                  | Purpose                                                          |
| ------------------------ | ---------------------------------------------------------------- |
| `/apeekkit.constitution` | Create or update `.apeekkit/memory/constitution.md` from blocks  |

Assembles the project's constitution from modular blocks under `.apeekkit/configs/constitutions/blocks/`. Supports presets (`preset-web-fullstack`, `preset-frontend-demo-mvp`) or custom block selection. The constitution captures TDD/testing rules, stack constraints, security baselines, code-quality principles — read by `plan` and enforced by `verify`/`fix` at every iteration. Run once per project (or whenever conventions change).
