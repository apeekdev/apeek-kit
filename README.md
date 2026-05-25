# apeek-kit

**Spec-Driven Development pipeline for Claude Code** — full lifecycle from spec to verified code, with quality gates and an automated fix cycle.

Works only with Claude Code.

---

## Why apeek-kit

Building complex, production-grade products with [Claude Code](https://claude.com/claude-code) means staying coherent across many iterations — requirements, design decisions, tests, and code must remain tied together months after they were written.

apeek-kit gives you:

- **Artifact-preserving pipeline** — every feature walks `specify → plan → tasks → implement → verify → fix`, and at each phase writes a durable artifact next to the code. Business analytics (`spec.md`), system analytics (`plan.md`, `research.md`, `data-model.md`, `contracts/`), and quality gates (`verification/report.md`) live in the repo as **feature history**.
- **Modular constitution** — 41 atomic blocks across 8 categories + 2 presets to bootstrap new projects with a documented baseline that every downstream phase honors.

**Not for**: one-shot scripts, throwaway prototypes, non-Claude tools.

---

## Input → Output

| Input                                | Output                                                                                       |
| ------------------------------------ | -------------------------------------------------------------------------------------------- |
| Natural-language feature description | `spec.md` (user stories, requirements, acceptance criteria)                                   |
| _(optional)_ Figma URL               | `ui/<Component>.md` (component specs) + downloaded assets under `public/images/`              |
| _(optional)_ Gigaspec / customer brief | `intake.md` (codebase scan + Open Questions block)                                           |
|                                      | `plan.md` + `research.md` + `data-model.md` + `contracts/` (architecture, decisions, APIs)    |
|                                      | `tasks.md` (actionable, dependency-ordered breakdown)                                         |
|                                      | Code in your repo (implementation)                                                            |
|                                      | `verification/report.md` (5-module verify + audit + fix-loop closure)                         |

---

## Three ways to run

| Mode | Command | When to use |
|---|---|---|
| **Manual** | `/apeekkit.specify` → `/plan` → ... | Learning, small fixes, hands-on review between phases |
| **Chat Orchestrator** | `/apeekkit.orchestrate "..."` | Mid-size features, interactive visibility, can intervene |
| **Headless Orchestrator** | `bash orchestrate-headless.sh "..."` | Production features, CI/batch, deterministic, gates blocking |

All three produce identical artifacts. Detailed comparison (determinism, attention decay, token cost, decision tree, `--lite` warnings) → [docs/flows.md](docs/flows.md).

---

## Installation

### Requirements

- `bash` (Windows: git-bash works)
- `node` ≥ 20
- `jq` in PATH
- [Claude Code](https://claude.com/claude-code) CLI

### Option A — copy into project

```bash
git clone https://github.com/apeekdev/apeek-kit.git /tmp/apeek-kit
cp -r /tmp/apeek-kit/.claude  your-project/
cp -r /tmp/apeek-kit/.apeekkit your-project/
```

### Option B — submodule + symlinks

```bash
cd your-project
git submodule add https://github.com/apeekdev/apeek-kit.git .apeek-kit
ln -s .apeek-kit/.claude  .claude
ln -s .apeek-kit/.apeekkit .apeekkit
```

After copying `.claude/` into your project, **restart Claude Code** so it picks up the new slash commands.

### Verify

In Claude Code:

```
/apeekkit.specify --help
```

If `/apeekkit.*` commands don't show up — `.claude/commands/` wasn't copied, or Claude Code needs to be restarted.

---

## Pipeline diagram

The canonical sequence (Full mode). Blue boxes run only for features with a UI track; Headless `--landing` substitutes `PLAN_LITE` / `TASKS_LITE` and adds `FIGMA_EXTRACT` + `ASSET_DOWNLOAD` between `plan` and `tasks`. See [docs/flows.md](docs/flows.md) for mode variants.

```mermaid
flowchart TD
    Start([Feature description])
    Const["/apeekkit.constitution<br/><i>one-time per project</i>"]
    Intake["/apeekkit.intake<br/><i>codebase scan + Open Questions</i>"]
    Specify["/apeekkit.specify<br/><i>spec.md</i>"]
    FlowAna["/apeekkit.flow-analysis<br/><i>dead ends, cascade gaps</i>"]
    Plan["/apeekkit.plan<br/><i>plan + research + data-model + contracts</i>"]
    UISpec["UI track<br/>/apeekkit.figma-extract<br/>/apeekkit.ui"]
    Tasks["/apeekkit.tasks<br/><i>tasks.md</i>"]
    Review["/apeekkit.tasks-review<br/><i>blind sanity check</i>"]
    Implement["/apeekkit.implement<br/><i>write the code</i>"]
    ImplUI["UI track<br/>/apeekkit.implement-ui"]
    Verify["/apeekkit.verify<br/><i>5-module verify</i>"]
    VerUI["UI track<br/>/apeekkit.verify-ui<br/>/apeekkit.verify-visual"]
    Audit["/apeekkit.audit-spec<br/><i>FR values vs code</i>"]
    Fix["/apeekkit.fix<br/><i>close findings</i>"]
    Done([Done])

    Start --> Const --> Intake --> Specify --> FlowAna --> Plan
    Plan --> UISpec --> Tasks
    Tasks --> Review --> Implement --> ImplUI --> Verify
    Verify --> VerUI --> Audit --> Fix --> Done

    style UISpec fill:#dbeafe,stroke:#2563eb
    style ImplUI fill:#dbeafe,stroke:#2563eb
    style VerUI fill:#dbeafe,stroke:#2563eb
```

---

## How to run

### Manual — slash commands one by one

Run each command in Claude Code, inspect the artifact it produces, then move on.

| Command                    | UI-only | What it produces                                                |
| -------------------------- | :-----: | --------------------------------------------------------------- |
| `/apeekkit.constitution`   |         | `.apeekkit/memory/constitution.md` (one-time)                   |
| `/apeekkit.intake`         |         | `intake.md` (codebase scan + OQ)                                |
| `/apeekkit.specify`        |         | `spec.md`                                                       |
| `/apeekkit.flow-analysis`  |         | flow gaps appended into `spec.md`                               |
| `/apeekkit.plan`           |         | `plan.md`, `research.md`, `data-model.md`, `contracts/`         |
| `/apeekkit.figma-extract`  |   ☑    | `figma-extract/_index.md` + JSON                                |
| `/apeekkit.ui`             |   ☑    | `ui/<Component>.md`                                             |
| `/apeekkit.tasks`          |         | `tasks.md`                                                      |
| `/apeekkit.tasks-review`   |         | `verification/tasks-review.md`                                  |
| `/apeekkit.implement`      |         | code + tests                                                    |
| `/apeekkit.implement-ui`   |   ☑    | styled components                                               |
| `/apeekkit.verify`         |         | `verification/report.md` (merged from 4 modules)                |
| `/apeekkit.verify-ui`      |   ☑    | `verification/report-ui.md`                                     |
| `/apeekkit.verify-visual`  |   ☑    | `verification/report-visual.md` (landing only)                  |
| `/apeekkit.audit-spec`     |         | `verification/report-audit.md`                                  |
| `/apeekkit.fix`            |         | closed findings + code edits                                    |

Per-command details (what each command reads, when to skip, etc.) → [docs/commands.md](docs/commands.md).

### Chat Orchestrator — one slash command does it all

```
/apeekkit.orchestrate "Add JWT auth + login page"
```

Reads the spec, walks the pipeline inside one Claude Code session, dispatches sub-agents via the Agent tool. Common flags:

- `--lite` — skip heavy phases
- `--landing` — Figma-driven landing mode
- `--input <file>` — attach gigaspec / customer brief
- `--single` / `--specs N` — force single-spec or N sub-specs
- `--resume`, `--from PHASE_X`, `--dry-run`

Full flag list and trade-offs → [docs/flows.md](docs/flows.md).

### Headless Orchestrator — bash, fully automated

```bash
.apeekkit/scripts/bash/orchestrate-headless.sh "Add JWT auth"
.apeekkit/scripts/bash/orchestrate-headless.sh --lite "Add logout button"
.apeekkit/scripts/bash/orchestrate-headless.sh --landing "Home: https://figma.com/file/..."
.apeekkit/scripts/bash/orchestrate-headless-epic.sh "Assessment 360"
```

Each phase spawns a **fresh `claude -p` client** — zero attention decay. Phase contracts enforce quality gates; runner advances only when each gate passes. Designed for production, CI/batch.

Resume / dry-run / `--from` flags, granular `--no-*` options, full reference → [docs/flows.md](docs/flows.md).

---

## Documentation

> Relevant for users extending apeek-kit or wanting deeper understanding. End users running the pipeline don't need to dive in.

| File | Contents |
| --- | --- |
| [docs/commands.md](docs/commands.md) | Reference of all 28 `/apeekkit.*` commands grouped by role |
| [docs/flows.md](docs/flows.md) | Detailed comparison of three flows, pipeline modes, decision tree, `--lite` warnings |
| [docs/phases.md](docs/phases.md) | Phase architecture, contracts, adding new phases, troubleshooting |
| [CLAUDE.md](CLAUDE.md) | Reference for AI agents working on the repo |

For contributors modifying apeek-kit itself: see [CONTRIBUTING.md](CONTRIBUTING.md) and [tests/README.md](tests/README.md).

---

## Project status, support, contributing

- **Status**: alpha. Breaking changes possible between minor versions until 1.0.
- **Bugs / questions**: file a [GitHub issue](https://github.com/apeekdev/apeek-kit/issues).
- **Discussions**: [GitHub Discussions](https://github.com/apeekdev/apeek-kit/discussions) (architecture, "how do I X").
- **Contributing**: see [CONTRIBUTING.md](CONTRIBUTING.md). PRs welcome.
- **Changelog**: see [CHANGELOG.md](CHANGELOG.md). Releases follow [SemVer](https://semver.org/).
- **Code of Conduct**: see [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md).

---

## License

MIT — see [LICENSE](LICENSE). Third-party attribution in [NOTICE.md](NOTICE.md).
