# Contributing to apeek-kit

Thank you for your interest in apeek-kit. Contributions to this project are released to the public under the project's [MIT License](LICENSE).

By participating, you agree to abide by the [Code of Conduct](CODE_OF_CONDUCT.md).

> [!NOTE]
> If your pull request introduces a large change that materially affects the pipeline, command interface, phase contracts, or test suite, please **open an issue first** to discuss scope with maintainers. PRs with large unexpected changes may be closed without review.

---

## Quick start

```bash
git clone https://github.com/apeekdev/apeek-kit.git
cd apeek-kit

# Run the test suite — should be green
cd tests && bash run-all.sh
# Expected: Summary: 42/42 passed
```

## Prerequisites

- `bash` (Windows: git-bash)
- `node` ≥ 20
- `jq` in PATH
- [Claude Code](https://claude.com/claude-code) CLI (to run slash commands)

Optional for specific scenarios:

- `python3` + `pytest` (cross-language scenarios)
- `@anthropic-ai/sdk` + `ANTHROPIC_API_KEY` (LLM scenarios in live mode; cassette replay works without them)

---

## PR workflow

1. **Discuss first for non-trivial changes** — open an issue describing the change before writing code.
2. Fork and clone the repository.
3. Create a feature branch from `main`: `git checkout -b feature/my-change`.
4. Make your changes.
5. **Running the test suite is required** (`cd tests && bash run-all.sh` → 42/42 passed).
6. If you changed `.claude/commands/apeekkit.*.md` — verify prompt sizes (the test suite catches prompt-bloat via baseline) and manually test the affected command in Claude Code.
7. Open a PR using the [template](.github/PULL_REQUEST_TEMPLATE.md).

CI runs the test suite on every PR; red tests block merge.

---

## Where to commit what

| Change type            | Location                                                                         |
| ---------------------- | -------------------------------------------------------------------------------- |
| New slash command      | `.claude/commands/apeekkit.<name>.md`                                            |
| New bash utility       | `.apeekkit/scripts/bash/<name>.sh` (+ `<name>-impl.js` if Node logic is involved) |
| New template           | `.apeekkit/templates/<name>-template.md`                                          |
| New constitution block | `.apeekkit/configs/constitutions/blocks/<category>/<name>.md`                     |
| New phase contract     | `.apeekkit/contracts/phase-contracts.yaml` + `check-phase-contract-impl.js`       |
| New unit test          | `tests/unit/bash/<script>.bats` (+ `tests/unit/fixtures/` if needed) |
| New scenario   | `tests/scenarios/sNN-<name>.test.sh` (+ `tests/fixtures/<name>/`)  |

---

## Adding a new slash command

1. Create `.claude/commands/apeekkit.<name>.md`. Use a neighboring command of similar purpose as a template.
2. If the command requires bash logic — add a script to `.apeekkit/scripts/bash/`.
3. If the command becomes a pipeline phase — add it to `.apeekkit/scripts/bash/orchestrate-headless.sh` (`PHASES_FULL` / `PHASES_LANDING` + `PHASE_AGENT` map).
4. Add a description to [README.md](README.md) in the appropriate commands table.
5. Write a scenario verifying smoke-wiring (see below).

See [docs/phases.md](docs/phases.md) for a detailed guide on pipeline phases.

## Adding a verify check

Verify modules live in `.claude/commands/apeekkit.verify-{structural,boundary,behavioral,ui,visual}.md`. Each is a separate prompt agent with a fixed set of checks.

1. Determine which module your check belongs to:
   - **structural** — static: tasks, FR coverage, graph, security lint
   - **boundary** — contracts at boundaries: Zod ↔ logic, route conflicts, response shapes
   - **behavioral** — dynamic: user journeys, persistence, wire completeness
   - **ui** — UI components vs `ui/*.md`
   - **visual** — Playwright + Figma MCP comparison
2. Add the check description to the appropriate `apeekkit.verify-*.md` (Step N).
3. If the check is deterministic (regex, AST) — add a bash helper to `.apeekkit/scripts/bash/`.
4. Add a scenario reproducing the regression.

## Adding a scenario

Each scenario is a self-contained fixture + bash script:

1. **Fixture** — `tests/fixtures/<name>/` with a minimal set of files representing the needed state. Fixtures are immutable; the scenario copies them to a scratch dir.
2. **Scenario** — `tests/scenarios/sNN-<name>.test.sh`:

```bash
#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TESTS_ROOT="${TESTS_ROOT:-$(cd "$SCRIPT_DIR/.." && pwd)}"
source "$TESTS_ROOT/lib/assert.sh"
source "$TESTS_ROOT/lib/setup.sh"

SCRATCH=$(setup_scratch_from_fixture <name>)
trap 'cleanup_scratch "$SCRATCH"' EXIT
cd "$SCRATCH"

echo "Phase 1: <what we're checking>"
OUT=$(bash some-script.sh 2>&1) && ec=0 || ec=$?
assertEq "$ec" "0" "<expected behavior>"
assertContains "$OUT" "<expected substring>" "<what this string's presence means>"
echo "  ✅ s<NN> <name> PASS"
```

3. `chmod +x scenarios/sNN-<name>.test.sh`
4. Run `bash run-single.sh sNN-<name>` until green
5. The scenario is picked up automatically by `run-all.sh` via glob

**Gotchas:**

- `set -e` aborts on command substitution — use `set +e` / `set -e` around `$(...)` if it legitimately may return non-zero
- Pass multi-line bodies via env vars, not argv (leading `-` or newlines in argv break `node -e`)
- `trap 'cleanup_scratch "$SCRATCH"' EXIT` goes **immediately** after `setup_scratch_from_fixture`, otherwise failed assertions leave scratch dirs behind

See [tests/EXTENDING.md](tests/EXTENDING.md) for a deep guide on scenarios and patterns.

---

## AI assistance disclosure

> [!IMPORTANT]
> If you are using **any kind of AI assistance** (Claude, Copilot, ChatGPT, agents, etc.) to contribute to apeek-kit, this must be disclosed in the pull request.

We welcome AI-assisted contributions — apeek-kit itself is a toolkit for AI-driven development. But disclosure is required, along with the extent of AI involvement (e.g., documentation comments vs. full code generation).

**Exception:** trivial spacing or typo fixes don't need disclosure.

Example disclosures:

> This PR was written primarily by Claude Code.

> I consulted ChatGPT to understand the codebase but the solution was fully authored manually.

### What we expect from AI-assisted contributions

- **Clear disclosure** of AI use and degree
- **Human understanding and testing** — you've personally validated the changes
- **Clear rationale** — you can explain why the change is needed
- **Concrete evidence** — test scenarios, test output, or examples demonstrating the improvement

### What we'll close

- Untested changes submitted without verification
- Generic AI-generated suggestions that don't address specific apeek-kit needs
- Bulk submissions that show no human review

The key is demonstrating that you understand and have validated your changes. If a maintainer can easily tell a contribution was generated entirely by AI without human input, it likely needs more work before submission.

---

## Code style

- **Bash**: `set -euo pipefail` required in every script; use `local` for variables in functions; avoid `eval` unless necessary.
- **JS** (impl files): zero-dep Node stdlib preferred; if a library is needed — justify it in the PR.
- **Markdown**: line-wrap is not strict, but keep it readable; tables are space-aligned.
- **Slash commands** (`.claude/commands/*.md`): `## Step N` block structure; explicit I/O contracts at the top of each command.

---

## Releases

Releases are tagged `v<MAJOR>.<MINOR>.<PATCH>` per [SemVer](https://semver.org/).

Breaking changes to the public API (file formats, pipeline phase contracts, `phase-contracts.yaml` schema) → MAJOR bump.

See [CHANGELOG.md](CHANGELOG.md) for the release history.

---

## Resources

- [README.md](README.md) — installation, usage, command reference
- [docs/index.md](docs/index.md) — documentation home
- [docs/phases.md](docs/phases.md) — guide to extending the pipeline (architecture, contracts, troubleshooting)
- [tests/EXTENDING.md](tests/EXTENDING.md) — deep guide on scenarios
- [How to Contribute to Open Source](https://opensource.guide/how-to-contribute/) — general guide
- Code of Conduct — [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md)

---

## Questions

Open an issue with the `question` label or start a [Discussion](https://github.com/apeekdev/apeek-kit/discussions).
