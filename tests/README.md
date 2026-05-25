# apeek-kit test suite

Regression-testing suite for the [apeek-kit](..) pipeline. Single entry point for both **unit** and **integration** test layers.

## Two layers

| Layer | What | Where | How many |
|---|---|---|---|
| **Unit (BATS)** | Tests individual bash scripts in isolation (input → output) | `unit/bash/*.bats` | 138 cases / 8 files |
| **Integration (scenarios)** | Tests full pipeline — orchestrator + LLM cassettes + Figma MCP mock + phase contracts | `scenarios/*.test.sh` | 42 scenarios |

Both run together via `bash run-all.sh`. Each layer can also be run alone — see below.

## Prerequisites

- `bash` (git-bash on Windows is fine)
- `node` ≥ 20 (for built-in `node:test`)
- `jq` in PATH
- The test suite lives inside apeek-kit (`apeek-kit/tests/`), so `APEEKKIT_HOME` defaults to one level up. Override only if running against a different apeek-kit checkout.
- Optional: `@anthropic-ai/sdk` + `ANTHROPIC_API_KEY` for S01/S05-S07/S09 live mode (without it — cassette replay).

## Running

```bash
cd tests          # from apeek-kit root

# Both layers (recommended — CI entrypoint)
bash run-all.sh

# Only unit tests (BATS)
../node_modules/.bin/bats unit/bash/*.bats

# Only one integration scenario (skip BATS layer — already covered by run-all)
bash run-single.sh s10-runner-modes

# Keep scratch dirs for debugging
TESTS_KEEP_SCRATCH=1 bash run-single.sh s13-phase-gate-logic

# Override apeek-kit location (rare — testing against a different checkout)
APEEKKIT_HOME=/path/to/other-apeek-kit bash run-all.sh

# Empirical baseline (checks an older apeek-kit ref to prove test sensitivity)
bash scripts/baseline-tests.sh --baseline-ref df628de^          # dry-run
bash scripts/baseline-tests.sh --baseline-ref df628de^ --yes    # actually checkout
```

Exit 0 = all green (skipped scenarios count as pass). Exit 1 = at least one failure; see `output/run-all.log`.

## Usage workflow

### When to run

| Situation                                        | What to run                                                          |
| ------------------------------------------------ | -------------------------------------------------------------------- |
| Modified `.apeekkit/scripts/bash/*.sh`            | `bash run-all.sh` before commit                                      |
| Modified `.claude/commands/apeekkit.*.md`        | `bash run-all.sh` (catches prompt bloat + smoke-wiring)              |
| Modified `.apeekkit/templates/*.md`               | `bash run-single.sh s12-constitution-blocks s02-prompt-bloat`        |
| Modified `.apeekkit/contracts/phase-contracts.yaml` | `bash run-single.sh s13-phase-gate-logic s16-generate-spec-stubs`  |
| Modified orchestrate-headless modes (lite/landing) | `bash run-single.sh s10-runner-modes s03-phase-detection`          |
| Before PR                                        | `bash run-all.sh` (full 4-7 sec)                                     |
| In CI                                            | `.github/workflows/test.yml` already set up                          |

### Fast cycle when editing apeek-kit

1. Edit `.apeekkit/scripts/bash/orchestrate-headless.sh`
2. `cd tests && bash run-all.sh`
3. If fail — `bash run-single.sh <failing-scenario>` for quick retry
4. If unclear — `TESTS_KEEP_SCRATCH=1 bash run-single.sh <name>`,
   then inspect `output/scratch/<name>-<timestamp>/` manually — has exact state after failure
5. Green → commit

### What to do when a test fails

- `cat output/run-all.log` — which scenario failed
- Read the `scenarios/<name>.test.sh` itself — understand what was asserted
- Run in isolation: `TESTS_KEEP_SCRATCH=1 bash run-single.sh <name>`
- In `output/scratch/<name>-<ts>/` is the scratch directory with exact state after failure — repeat commands manually and find the diff
- LLM scenarios (S01/S05/S06/S07/S09) without `ANTHROPIC_API_KEY` → skip (not fail, this is OK)

### Pre-commit hook (optional)

```bash
cat > .git/hooks/pre-commit <<'EOF'
#!/usr/bin/env bash
cd "$(git rev-parse --show-toplevel)/tests" && bash run-all.sh
EOF
chmod +x .git/hooks/pre-commit
```

Adds ~5 sec to each commit in apeek-kit.

## Layout

```
tests/   (lives inside apeek-kit)
├── unit/                              # Layer 1 — BATS unit tests
│   ├── bash/                          # 8 *.bats files, 138 cases
│   └── fixtures/                      # tasks-sample.md + ui/* + design-system/
├── scenarios/                         # Layer 2 — 42 *.test.sh integration scenarios
├── fixtures/                          # 12 immutable test-state directories
│   ├── asset-download-gates/          # s18 — PHASE_ASSET_DOWNLOAD gates
│   ├── compute-scores/                # s04 — compute-scores.sh
│   ├── figma-cassettes/               # s19, s27 — Figma MCP pre-baked responses
│   ├── figma-mock-asset-download/     # s19 — simulated-asset-download-agent driver
│   ├── intake-basic/                  # s26 — basic PHASE_INTAKE
│   ├── intake-epic/                   # s28 — epic mode intake
│   ├── intake-landing/                # s27 — landing mode intake
│   ├── landing-contracts-integration/ # s15, s17 — end-to-end landing
│   ├── landing-lite-generators/       # s11 — generate-plan-lite/tasks-lite
│   ├── phase-detect/                  # s03 — detect-phase.sh
│   ├── phase-gate-logic/              # s13 — check-phase-contract.sh
│   ├── runner-modes/                  # s10, s14, s17 — orchestrate-headless modes
│   ├── apeek-kit-lint-baseline.json   # s08 — known-allowed lint warnings
│   └── prompt-baseline.json           # s02 — prompt size baselines
├── llm-scenarios/                     # LLM cassette replay tests
│   ├── run-llm-test.js                # Anthropic SDK wrapper (live + cassette modes)
│   ├── *.spec.js                      # 5 specs (s01, s05, s06, s07, s09)
│   ├── cassettes/                     # 5 *.cassette.json deterministic replays
│   └── package.json
├── lib/                               # shared helpers
│   ├── assert.sh                      # _pass, assertEq, assertContains, ...
│   ├── setup.sh                       # setup_scratch_from_fixture, cleanup_scratch
│   ├── figma-mock-server.js           # HTTP JSON-RPC mock of Figma MCP
│   ├── figma-mock.sh                  # bash helpers to start/stop mock
│   └── simulated-asset-download-agent.js  # deterministic LLM stand-in
├── scripts/                           # devtools (not part of run-all)
│   ├── build-fixtures.sh
│   ├── baseline-tests.sh              # empirical baseline against old ref
│   ├── mutate-and-verify.sh           # behavioral sensitivity check
│   ├── update-prompt-baseline.sh
│   └── apeek-kit-lint.sh
├── run-all.sh                         # CI entrypoint (BATS + scenarios)
├── run-single.sh                      # single scenario for debugging
├── output/                            # scratch + logs (gitignored)
├── README.md / EXTENDING.md / CHANGELOG.md
```

## Scenario coverage

42 integration scenarios grouped by domain. List `ls scenarios/*.test.sh` for the canonical inventory.

### LLM scenarios (cassette-replay) — 5 scenarios

| ID  | Name                            | Tests                                                            |
| --- | ------------------------------- | ---------------------------------------------------------------- |
| S01 | llm-test-reviewer               | `apeekkit.tasks-review` rejects assertion-target mismatch        |
| S05 | llm-verify-structural           | `apeekkit.verify-structural` step 14c regression                 |
| S06 | llm-orchestrate-phase           | Chat Orchestrator phase transition logic                         |
| S07 | llm-fix-convergence             | `apeekkit.fix` converges within `MAX_FIX_CYCLES`                 |
| S09 | llm-test-reviewer-contract      | `apeekkit.tasks-review` JSON contract + REJECTED verdict         |

Run live with `ANTHROPIC_API_KEY` set, otherwise fall back to cassette replay. Every spec has a matching cassette in `llm-scenarios/cassettes/`.

### Runner + orchestrator + lint — 8 scenarios

| ID  | Name                            | Tests                                                                       |
| --- | ------------------------------- | --------------------------------------------------------------------------- |
| S02 | prompt-bloat                    | `.claude/commands/apeekkit.*.md` size vs baseline                           |
| S03 | phase-detection                 | `detect-phase.sh` artifact → phase mapping                                  |
| S04 | compute-scores                  | `compute-scores.sh` dual-score rubric (ADR-012)                             |
| S08 | apeek-kit-lint                  | bash smell regressions (missing `set -e`, `local` outside function, …)      |
| S10 | runner-modes                    | `--lite` / `--landing` / `--full` mode behavior                             |
| S11 | landing-lite-generators         | `generate-plan-lite.sh` + `generate-tasks-lite.sh` deterministic output     |
| S12 | constitution-blocks             | preset → block reference integrity + no duplicates + orphan warn            |
| S22 | regex-patterns-lint             | regex SSoT patterns lint (FIX-035)                                          |

### Phase contracts — 12 scenarios

| ID  | Name                            | Tests                                                                       |
| --- | ------------------------------- | --------------------------------------------------------------------------- |
| S13 | phase-gate-logic                | `check-phase-contract.sh` validator pass/fail logic                         |
| S14 | gate-retry                      | gate retry + idempotency, `MAX_GATE_RETRIES` honored                        |
| S15 | landing-contracts-integration   | end-to-end `--landing` runner with active phase gates                       |
| S16 | generate-spec-stubs             | `generate-spec-stubs.sh` syncs YAML → `apeekkit.*.md` blocks                |
| S17 | full-pipeline-gates             | `--full` mode runner + warn-only gates                                      |
| S18 | asset-download-gate             | `PHASE_ASSET_DOWNLOAD` gate on `_index.md` Asset Mapping completeness       |
| S19 | figma-mock-asset-download       | Figma MCP mock + simulated agent + PHASE_ASSET_DOWNLOAD end-to-end          |
| S20 | pass5-gates                     | pass-5 phase-contract gates (font, asset-usage)                             |
| S21 | pass6-epic-gates                | epic-mode contract gates                                                    |
| S23 | pass7-gates                     | pass-7 SVG-dimension gates                                                  |
| S24 | pass8-gates                     | pass-8 SVG-viewBox gates                                                    |
| S25 | pass9-gates                     | pass-9 PNG alpha + multi-viewport coverage                                  |

### PHASE_INTAKE coverage — 17 scenarios

| ID  | Name                            | Tests                                                                       |
| --- | ------------------------------- | --------------------------------------------------------------------------- |
| S26 | intake-basic                    | basic flow with answered OQs                                                |
| S27 | intake-landing                  | landing mode + Figma `get_metadata` via mock                                |
| S28 | intake-epic                     | epic mode decomposition proposal                                            |
| S29 | intake-oq-block                 | unanswered HIGH OQs block the runner                                        |
| S30 | intake-resume                   | resume detects `intake.md` → next phase = SPECIFY                           |
| S31 | intake-skip-oq                  | `--skip-oq` flag converts OQs into `[NEEDS DECISION]` markers               |
| S32 | intake-answers                  | `--answers file.yaml` pre-supplies OQ answers                               |
| S33 | intake-input-flag               | `--input <file>` reads gigaspec / customer brief                            |
| S34 | intake-input-limits             | `--input` file size limit enforcement                                       |
| S35 | intake-confidence               | landing confidence levels (high/med/low)                                    |
| S36 | intake-no-intake                | `--no-intake` flag skips PHASE_INTAKE                                       |
| S37 | intake-greenfield               | greenfield repo handling (no existing code)                                 |
| S38 | intake-conflict                 | conflict between gigaspec and codebase reality                              |
| S39 | intake-overwrite                | overwrite existing intake.md on re-run                                      |
| S40 | gate-no-unanswered-oq           | gate: NoUnansweredOQ blocks if HIGH OQs remain                              |
| S41 | gate-confidence                 | gate: ConfidenceNotLow blocks in LANDING                                    |
| S42 | gate-baseline-present           | gate: ExistingCodeBaselinePresent enforced                                  |

Every bash scenario runs in <2s. Full local pass: ~10-15s (LLM scenarios + landing-integration take longer).

## Figma MCP Mock

S19 uses a tiny Node-stdlib HTTP server (`lib/figma-mock-server.js`) to replay Figma MCP responses deterministically, without hitting the live `mcp.figma.com` endpoint. This lets us exercise `PHASE_ASSET_DOWNLOAD` end-to-end in the test suite without the Claude CLI or network access.

**When to use it.** Any scenario that would otherwise need to invoke `apeekkit.asset-download` (which calls `mcp__figma__get_design_context`, `get_screenshot`, `get_image_fills`). Instead, drive a simulated agent against the mock.

**How it works.**

- `lib/figma-mock-server.js` — HTTP server, Node stdlib only. Port from `FIGMA_MOCK_PORT` (default 7777), cassette root from `FIGMA_MOCK_CASSETTES` (default `fixtures/figma-cassettes/`).
- `POST /mcp` speaks JSON-RPC 2.0. Supports `initialize`, `tools/list`, `tools/call`. Cassette miss → JSON-RPC error -32004 with the expected path in `data`.
- `lib/figma-mock.sh` — bash helpers `figma_mock_start [port]`, `figma_mock_stop`, `figma_mock_replay <cassette-dir>`, `figma_mock_record <cassette-dir>` (record mode intentionally fails — real capture is out of scope).
- `lib/simulated-asset-download-agent.js` — deterministic stand-in for the LLM agent: reads `<feature-dir>/figma-extract/_manifest.json`, dispatches `tools/call` requests, writes SVG text / decoded PNG to `public/images/<section>/<file>.<ext>`, and regenerates `_index.md` Asset Mapping with concrete paths. Supports `--mark-unavailable <nodeId>` for negative-path tests.

**Cassette layout.**

```
fixtures/figma-cassettes/<fileKey>/<tool>/<nodeId>.<ext>
```

where `<ext>` is one of:

- `.json` — full pre-baked JSON-RPC response body (id gets patched to match request)
- `.svg` → wrapped in `{content:[{type:"text", text:<svg>}]}`
- `.png` / `.jpg` / `.webp` → read as bytes, base64-encoded, wrapped in `{content:[{type:"image", data:<b64>, mimeType:...}]}`

`nodeId` in Figma uses `:` (e.g. `45:685`); on disk it is stored as `45-685` (colons translated for cross-platform filesystem compat).

**Adding new cassettes.** Drop a file at the path above. Minimal SVGs (`<svg xmlns=...><rect/></svg>`) and the canonical 1×1 PNG signature (`iVBORw0KGgo...`) are sufficient for gate testing; you only need real Figma data when a test actually inspects pixels.

## Writing a new scenario

1. Add `fixtures/<name>/` with the minimum files needed. Commit — fixtures are immutable snapshots.
2. Add `scenarios/<name>.test.sh`:

   ```bash
   #!/usr/bin/env bash
   set -euo pipefail
   SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
   TESTS_ROOT="${TESTS_ROOT:-$(cd "$SCRIPT_DIR/.." && pwd)}"
   source "$TESTS_ROOT/lib/assert.sh"
   source "$TESTS_ROOT/lib/setup.sh"

   SCRATCH=$(setup_scratch_from_fixture <name>)
   cd "$SCRATCH"
   # ... run apeek-kit scripts, assert ...
   cleanup_scratch "$SCRATCH"
   ```

3. `chmod +x scenarios/<name>.test.sh` and run `run-single.sh <name>` until green.

**Gotchas:**

- `set -e` aborts on command substitution exits — use `set +e` / `set -e` around `$(...)` that may legitimately exit non-zero (e.g. the commit gate returning 1 on purpose).
- Pass multi-line bodies to Node via env vars, not argv — leading `-` or newlines in argv confuse `node -e`.
- Always `trap 'cleanup_scratch "$SCRATCH"' EXIT` right after `SCRATCH=$(setup_scratch_from_fixture …)` so a failed assertion doesn't leak a scratch dir under `output/scratch/`.

Full guide with patterns + prioritised roadmap: [EXTENDING.md](EXTENDING.md).

## Exec-block format

Each task in `tasks.md` can carry a `<!-- exec: ... -->` block that `run-executors` executes:

```markdown
- [ ] T001 Description
<!-- exec:
class: DYNAMIC
executor: npx tsc --noEmit
expected: exit 0
severity: HIGH
tier: T1
-->
```

Supported `expected` predicates: `exit <N>`, `contains <str>`, `not contains <str>`, `<jsonPath> <op> <value>` (op ∈ `== != >= <= > <`). When Layer 2 enforcement is active, `executor` must match a pattern in `.apeekkit/executors/registry.yml`.

## Gaps and follow-up

- **RC-13 contract drift** — shared types vs `contracts/api.md` mismatches. No scenario yet.
- **Audit module effectiveness** — audit scripts unchanged in PR 1-3; no LLM scenario exercises them.
- **Prop-wiring completeness beyond unused exports** — current S12 catches orphans via `graph-check.sh` regex; full TypeScript AST analysis is future work.
- **Live-cached LLM scenarios** — S01 is one-shot per run; cassette recording for deterministic CI is option C in the backlog.

See [apeek-kit/docs/backlog/apeek-kit-tests.md](../docs/backlog/apeek-kit-tests.md) for the full design doc.
