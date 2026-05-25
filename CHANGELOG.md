# Changelog

All notable changes to apeek-kit are documented here.

Format based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/), project follows [Semantic Versioning](https://semver.org/).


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
