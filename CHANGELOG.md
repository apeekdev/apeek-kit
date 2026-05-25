# Changelog

All notable changes to apeek-kit are documented here.

Format based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/), project follows [Semantic Versioning](https://semver.org/).


---

## [Unreleased]

### Changed

**Constitution & template system restructure:**

- Consolidated documentation language policy into a single
  `.apeekkit/configs/docs-language.md`. All 28 `/apeekkit.*` slash commands
  now load language rules from this file instead of inlining them in their
  own `## Language` section. Single source of truth for documentation
  language.
- Renamed constitution block `build-deploy/gitlabci.md` →
  `build-deploy/gitlab-ci.md` and rewrote it around the "no infrastructure
  in deployment pipelines" rule.
- Removed `build-deploy/env-local.md` (folded into `environments.md`).
- Removed standalone `configs/constitution-config-web.md` and
  `configs/shadcn/*` (superseded by modular blocks and presets).
- Updated all `/speckit.*` references in constitution config files →
  `/apeekkit.*` for branding consistency.

**Agent-context filename refresh:**

- Renamed `update-agent-context.sh` output filenames `specify-rules.{md,mdc}`
  → `apeekkit-rules.{md,mdc}` and `specify-agents.md` → `apeekkit-agents.md`
  (Cursor, Windsurf, Kilocode, Auggie, Roo, Antigravity, Vibe integrations).
  Multi-agent support is preserved — only the output filename changed.

**Count adjustments (reflected in README / CLAUDE.md):**

- Modular constitution blocks: 41 → **40** (after `env-local.md` removal).

### Added

- `.apeekkit/configs/docs-language.md` — central documentation language
  policy referenced by all `/apeekkit.*` commands.

### Documentation

- **README rewrite** — shorter, structured as Why → Input/Output → Three
  ways to run → Installation → Mermaid pipeline diagram → How to run →
  Documentation index. Detailed comparisons and operational warnings moved
  to `docs/`.
- New `docs/commands.md` — reference of all 28 `/apeekkit.*` commands
  grouped by role, with inputs/outputs and when-to-skip notes for each.
- New `docs/flows.md` — detailed comparison of the three flows, pipeline
  modes (Full / Lite / Landing / Epic), decision tree, `--lite` safety
  rules, granular `--no-*` flag reference.
- Merged `docs/add-pipeline-phase.md` and
  `docs/phase-contracts-migration-guide.md` into a single unified
  `docs/phases.md` (architecture, contracts, adding phases, troubleshooting).
- Simplified `docs/index.md` to a single hub linking the three docs files.
- Added GitHub Discussions link to README support section.

---

## [0.1.0] - 2026-05-21

### First public release

Initial open-source release of apeek-kit — a toolkit for Spec-Driven Development (SDD) with AI assistants.

### Added

**Pipeline commands (28):**

- Pre-flight — `intake`
- Core (9) — `specify`, `plan`, `flow-analysis`, `tasks`, `tasks-review`,
  `implement`, `verify`, `audit-spec`, `fix`
- Verification modules (6) — `verify-structural`, `verify-boundary`,
  `verify-behavioral`, `verify-focused-review`, `verify-ui`, `verify-visual`
- UI / Landing (6) — `figma-extract`, `asset-download`, `ui`, `ui-plan`,
  `implement-ui`, `fix-visual`
- Orchestration (3) — `orchestrate` (Chat Orchestrator), `decompose`, `research-epic`
- Init (1) — `constitution`

**Three execution flows:**

- **Step by step commands (Manual)** — drive `/apeekkit.*` slash commands
  phase by phase yourself
- **Chat Orchestrator** (`/apeekkit.orchestrate`) — adaptive coordination
  inside one Claude Code session
- **Headless Orchestrator** (`bash orchestrate-headless.sh`) — deterministic
  bash state machine, terminal-driven, CI-ready

**Pipeline modes (4):**

- **Full** — complete feature pipeline with all verification stages
- **Lite** — fast pipeline for non-critical changes (skips 6 phases)
- **Landing** — Figma-driven landing pages with visual verification
- **Epic** — multi-spec decomposition for large features

**Infrastructure:**

- 41 modular constitution blocks across 8 categories with 2 ready presets
- Phase contracts framework with deterministic gates
- Headless Orchestrator state machine (`orchestrate-headless.sh`,
  `orchestrate-headless-epic.sh`) with `--resume`, `--from`, and granular
  skip flags
- Regression test suite with 43 scenarios (`tests/`)
- GitHub Actions CI workflow for test validation

**Documentation:**

- `README.md`, `docs/index.md`
- `CONTRIBUTING.md`, `CODE_OF_CONDUCT.md`, `AUTHORS.md`
- `LICENSE` (MIT), `NOTICE.md` (third-party attribution)

See [README.md](README.md) for installation and usage.
