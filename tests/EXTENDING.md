# Extending the Apeek-Kit Tests

How to add new sensors without breaking the existing ones.

Audience: anyone editing `apeek-kit/tests/` or contemplating it.
Companion doc to [README.md](README.md) (usage) and
[CHANGELOG.md](CHANGELOG.md) (history). The apeek-kit-side entry point is
[`apeek-kit/docs/index.md`](../docs/index.md).

## Contents

1. [Decision tree — what kind of sensor?](#decision-tree--what-kind-of-sensor)
2. [The five patterns](#the-five-patterns)
   - [Pattern A: structural sensor](#pattern-a-structural-sensor)
   - [Pattern B: CLI surface sensor](#pattern-b-cli-surface-sensor)
   - [Pattern C: LLM cassette sensor](#pattern-c-llm-cassette-sensor)
   - [Pattern D: discovery-turned-lint](#pattern-d-discovery-turned-lint)
   - [Pattern E: assertion tightening](#pattern-e-assertion-tightening)
3. [Workflow: develop → test → commit](#workflow-develop--test--commit)
4. [Performance budget](#performance-budget)
5. [Anti-patterns](#anti-patterns)
6. [What to pursue next — prioritised roadmap](#what-to-pursue-next--prioritised-roadmap)
7. [Templates](#templates)

---

## Decision tree — what kind of sensor?

Walk down this list. Stop at the first "yes".

1. **Did I just fix a bug in apeek-kit?** → write the scenario that would
   have caught it. Without a sensor, someone will reintroduce the bug.
   [Pattern A](#pattern-a-structural-sensor) or [Pattern E](#pattern-e-assertion-tightening).
2. **Is the bug a class** (multiple files, same shape — e.g. `local`
   outside function in two scripts)? → [Pattern D](#pattern-d-discovery-turned-lint):
   build a lint check + baseline, commit known instances, guard against
   recurrence.
3. **Is the bug in an LLM-driven code path** (anywhere in
   `.claude/commands/apeekkit.*.md`)? → [Pattern C](#pattern-c-llm-cassette-sensor):
   cassette scenario. Hand-craft the expected response; rerecord when
   prompt changes.
4. **Is there a `--flag` or non-default CLI path that would silently
   break?** → [Pattern B](#pattern-b-cli-surface-sensor): extend
   historical scenario file or add a new scenario.
5. **Is the existing scenario too loose** (passes on a fabricated
   payload)? → [Pattern E](#pattern-e-assertion-tightening): tighten
   assertions + add a mutation proving the tightening bought coverage.

If none of these fit, the thing you want to guard against probably isn't
a sensor — it's a runtime monitor or a manual test. Don't force it into
the test suite.

---

## The seven patterns

Every scenario in the test suite is one of these. When you're unsure which
to use, look at the closest existing scenario; the patterns are stable.

### Pattern A: structural sensor

**When:** a apeek-kit script takes an input and produces a deterministic
output. You can construct the minimum broken input + assert the output
shape or error.

**Examples:** S01 happy-path, S02 vitest-include-mismatch, S03
critical-in-main, (historical examples removed),
S03 phase-detection, S04 compute-scores.

**Recipe:**

1. `mkdir fixtures/<name>/` — copy the minimum files from a real
   project, or synthesise them. Keep them small — the fixture is the
   contract, commits must stay readable.
2. `scenarios/s<N>-<name>.test.sh` using the [template below](#scenario-template).
3. Run `bash run-single.sh s<N>-<name>` until green.
4. Add a mutation to `scripts/mutate-and-verify.sh` that breaks the
   behaviour you just sensored. It should fail exactly your new
   scenario.
5. Add the target script file to `ALL_MUTATION_TARGETS=( … )` so the
   unconditional-restore trap covers it.

**Common fixture mistakes:**

- **Case-insensitive keyword matching caught by surprise** — e.g. the
  `detect-phase.sh` route detector treats "Req**ui**rements" as a UI
  keyword (`UI` substring match under `-i`). Either avoid the trigger
  words in your fixture or assert against something more specific.
- **Fixture includes transient state** — e.g. a receipt with a
  timestamp that doesn't match your `assertJsonPath`. Either set a
  fixed timestamp in the fixture or assert on non-temporal fields.
- **Scenario depends on tests cwd** — some apeek-kit scripts resolve
  paths relative to cwd. Your scenario should `cd "$SCRATCH"` after
  `setup_scratch_from_fixture`.

### Pattern B: CLI surface sensor

**When:** a apeek-kit script has a non-default flag (`--tier`, `--output`,
`--schema-only`, etc.) whose regression wouldn't be caught by the happy
path.

**Examples:** (historical CLI-surface pattern) is one scenario covering five flags across
three scripts. Add new flag coverage as a new phase inside S13, not as
a new scenario — keeps the cross-reference one-stop.

**Recipe:**

1. Identify the non-default flag.
2. Add a `Phase N` block to historical scenario file that invokes the
   script with the flag.
3. Assert an observable effect unique to that flag
   (e.g. `filter.tier` field in JSON output, output file at a custom
   path, modified exit code).
4. Run. If it passes, great. If the flag didn't produce a unique
   effect, reconsider — maybe the flag is a no-op.

### Pattern C: LLM cassette sensor

**When:** a `.claude/commands/apeekkit.*.md` prompt instructs the LLM to
do something specific (call `run-executors.sh`, declare next phase,
abort on new CRITICAL). Drift in the prompt silently changes LLM
behaviour. You want a sensor that catches "LLM no longer follows the
instruction".

**Examples:** S01 reviewer, S05 verify-structural Step 14c, S06
orchestrate phase, S07 fix convergence.

**Recipe:**

1. Write `llm-scenarios/<id>-<name>.spec.js`:
   - `async function run(client, fixturesRoot) { … }`
   - Construct a prompt mirroring (but abbreviated from) the real
     `.claude/commands/apeekkit.*.md` system message.
   - Call `await client.messages.create({ model, system, messages, … })`.
   - Assert on `response.content`: text matches a required substring, or
     `tool_use` block is present with the expected command.
   - `module.exports = { run };`
2. Hand-craft `llm-scenarios/cassettes/<id>-<name>.cassette.json` —
   an Anthropic Messages response that satisfies the assertions.
   Format matches the real API (`{id, type, role, model, stop_reason, content: […]}`).
3. Copy an existing `scenarios/s##-llm-<name>.test.sh` wrapper
   (e.g. [`s20-llm-fix-convergence.test.sh`](scenarios/s20-llm-fix-convergence.test.sh))
   and rename paths. The wrapper handles the three-mode fallback
   (live → cassette → skip).
4. Run `bash run-single.sh s##-llm-<name>` in cassette mode to verify
   the scenario + cassette agree.
5. **Next time you edit the prompt**, rerun
   `TESTS_RECORD_CASSETTE=1 node run-llm-test.js <spec-file>` with a
   real API key. Commit the regenerated cassette. If the new cassette
   fails your scenario's assertions, you've found a real regression.

**The cassette rerecord step is the only part that catches real
drift.** A hand-crafted cassette in perpetuity will always pass — it's
what we wrote. CI's `llm-smoke` job is scheduled/label-gated to force
periodic rerecording; without that discipline, cassettes become
decorative.

**What each assertion type is good for:**

| Assertion | Catches | Example |
|-----------|---------|---------|
| Required substring in text | Prompt drift that changes LLM's natural-language response | S01: `REJECTED` + `result_card` |
| `tool_use` block present | Prompt no longer instructs the LLM to take an action | S05: `run-executors.sh` tool_use |
| Specific token in decision | Typed output / enum violations | S06: `Next phase: PHASE_TASKS`; S07: `Decision: ABORT` |

### Pattern D: discovery-turned-lint

**When:** you found a bug, and the bug's *shape* (not just the one
instance) plausibly exists in other parts of the codebase.

**Examples:** S08 apeek-kit-lint — `contract-check.sh` had `local`
outside function; a heuristic sweep found another instance in
`collect-context.sh` + 2 scripts missing `set -e`. Class, not one-off.

**Recipe:**

1. Write a detector in `scripts/apeek-kit-lint.sh`:
   - Add an awk/grep block that emits
     `<check-name>|<file>|<line>|<severity>|<snippet>` to `$TMP`.
   - Add `<check-name>` to the `"checks"` JSON array in the emit block.
2. Run the linter, capture current issues:
   ```bash
   bash scripts/apeek-kit-lint.sh \
     | jq '{generated_at: now|todateiso8601, apeekkit_ref: "<sha>", issues: .issues}' \
     > fixtures/apeek-kit-lint-baseline.json
   ```
3. Commit the baseline. This is the snapshot of *accepted* known issues.
4. S08 now guards: any new issue outside baseline fails. Fixed baseline
   issues are fine (non-failing informational note).

**Choosing detection rigour:** err towards false positives over false
negatives. A false positive goes into baseline and costs nothing; a
false negative means bugs keep slipping through. My awk for `local`
outside function is heuristic — uses `^name() {` + `^}` at column 0 to
track function bodies. Covers the common case; may miss
`function name {` style or multi-line conditions. That's fine —
baseline catches its own blindspots.

**Checks worth writing (didn't do, but should):**

- Unquoted `$VAR` in `[ ... ]` tests — classic bash bug on spaces.
- `rm -rf "$VAR"` without `[ -n "$VAR" ]` guard — dangerous on empty.
- Legacy backticks instead of `$(...)` — shellcheck SC2006 equivalent.
- `mktemp` without `trap rm` — leaks tmp files on signals.
- `eval` anywhere — almost always avoidable, always a security smell.

### Pattern F: runtime reproducer (Class D)

**When:** the bug is a composition issue between layers (middleware order,
auth header on browser-driven asset, idempotent endpoint with no
acknowledgement) — invisible to unit/integration tests that mock the
layer boundary. You need a real HTTP request against a real server to
surface it.

**Examples:** (historical), (historical).

**Recipe:**

1. `mkdir fixtures/<name>/` with three pure-Node files (no npm deps —
   keep determinism, no install step):
   - `<server>.js` — minimal `http.createServer` that reproduces the
     production setup (e.g. router-level auth middleware on `/api`)
   - `broken-client.js` (or similar) — spawns the server, makes the
     bug-triggering request, exits 1 + prints a CLASSIFICATION_TOKEN
     (e.g. `ROUTER_COMPOSITION_LEAK`)
   - `fixed-client.js` — same probe but with the fix applied
     (e.g. proper Authorization header), exits 0
2. Add a triage classification in
   `.apeekkit/scripts/bash/triage-failures-impl.js` keyed on the token.
   Emit a remediation block referencing the canonical incident in
   vetscan post-run-hidden-bugs.md.
3. Scenario `s<N>-<name>.test.sh` runs broken (expect exit 1 + token),
   fixed (expect exit 0), feeds a synthetic structural-executor.json
   into `triage-failures.sh` and asserts `.issues[0].type ==
   <classification>`.
4. Mutation testing: revert the classification → triage falls through
   to `executor_failed`, sensor fails. Revert the broken server fix
   → broken-client passes incorrectly, sensor fails.

**Why pure Node http and not Express/Playwright:**

- Pure http = zero install step, zero version drift, runs offline.
- Express adds a 100-200ms cold start + node_modules dirs in fixtures.
- Playwright requires browser binaries (~250 MB) + webServer lifecycle
  (Ryuk, port collisions). Reserve for B.6+ T3-tier scenarios where
  the browser layer itself is what's being tested.

### Pattern G: static heuristic

**When:** the bug is a missing UX signal in code (idempotent update with
no `createdAt` bump and no toast/emit ack), a hardcoded string in a DE-only
locale, or an unused export — anything you can detect by reading source
files without executing them.

**Examples:** (historical) (Node-based heuristic), S08 apeek-kit-lint
(bash-based linter), S29 (TS scanner).

**Recipe:**

1. Implement detector in `.apeekkit/scripts/bash/<check-name>.sh` +
   `<check-name>-impl.js` (or pure bash if regex-only). Walk the
   project tree skipping `node_modules`, `.git`, `dist`, tests/spec
   files. Emit JSON with `issues[]` and exit code 1 on any issue.
2. `mkdir fixtures/<name>/{broken,fixed}/` — two parallel directories.
   `broken/` contains the minimal anti-pattern; `fixed/` is the same
   code with the fix applied. Both should be small enough to skim.
3. Scenario runs the detector against `broken/` (expect 1 issue
   surface, exit 1) and `fixed/` (expect 0 issues, exit 0). Add a
   "negative case" subdirectory to verify false-positive resistance
   (test files skipped, alternative fix path also satisfies, etc.).
4. **State the precision tradeoff in the script docblock.** Static
   heuristics are deliberately not AST-perfect — document what they
   miss (e.g. `oldRecord` instead of `existing*` variable name).

**When NOT to use:**

- The bug requires runtime values to surface (e.g. response status
  code) — use Pattern F instead.
- The detector needs full TypeScript type info — that's an AST job,
  not a heuristic. Punt to a real linter (eslint plugin) and just
  sensor whether it runs.

### Pattern E: assertion tightening

**When:** an existing scenario passes against a payload that *looks*
right but is wrong in details. The scenario is a false negative for a
class of subtle regressions.

**Example:** S07 originally asserted
`assertContains "$BLOCKERS" "executor"`. Mutation M9 strips
`" out of ${total}"` from the blocker message → output is
`"2 executors failed"` which still contains `"executor"` → mutation
would have survived. Tightening to
`assertContains "$BLOCKERS" "2 executor(s) failed out of 2"` catches it.

**Recipe:**

1. Identify the loose assertion. Usually: `contains "word"`, or
   `.status == "X"` without `.blockers[]` content check, or
   `length >= 1` without `.type` check.
2. Tighten. Require the exact expected substring, or add a companion
   assertion on a sibling field.
3. Add a mutation that slips past the loose assertion but fails the
   tight one. This **empirically proves** the tightening earned its
   keep — otherwise it's just cosmetic strictness.
4. Run `scripts/mutate-and-verify.sh --yes`; the new mutation should
   be caught exclusively by the tightened scenario (or show up in its
   "caught by" list for the first time).

**How tight is too tight:**

- Asserting timestamps, byte counts, duration_ms — too tight. Flaky.
- Asserting `.results[0].task_id == "T001"` when task order is stable —
  fine.
- Asserting `.predicate_evaluation.reason` word-for-word — usually fine
  (apeek-kit's impl controls the reason string). But comment the
  assertion: "tied to run-executors-impl.js `evaluatePredicate` output
  format — keep in sync when that function changes".

---

## Workflow: develop → test → commit

1. **Pick a pattern** via the decision tree.
2. **Build fixture + scenario** in isolation. `run-single.sh <name>`
   until green. Use `TESTS_KEEP_SCRATCH=1` to debug.
3. **Run full suite**: `bash run-all.sh`. No regressions. New count
   matches expected (`N/N passed` where `N` grew by 1).
4. **Add mutation(s)** if Pattern A or E. `bash scripts/mutate-and-verify.sh --yes`.
   New mutation's expected_fail list must include your new scenario.
5. **Update docs**:
   - `README.md` scenario table — one row.
   - `CHANGELOG.md` — dated entry explaining what/why.
   - `../docs/index.md` (apeek-kit-side entry) — scenario table +
     any new notes on coverage.
   - `../docs/backlog/apeek-kit-tests.md` History section —
     date-stamped summary.
6. **Commit** with a message referencing the scenario id.

---

## Performance budget

The full suite **must** stay under 30 seconds on a reasonable dev
machine. Currently ~10-15 seconds for 42 integration scenarios + 138 BATS unit
cases. Reasons:

- Tests are meant to be a pre-commit / pre-push gate. >30 seconds,
  developers will skip it.
- Mutation testing runs the full suite per mutation. Per-mutation budget
  matters when sweeping ~50 mutations per file.
- CI per-PR budget — the suite shares budget with project tests.

**Cost centres to avoid:**

- `npm install` inside a scenario. Use `node:test` (built-in, Node 20+)
  for fixtures. If you need a heavy dep, write a tiny shell emulator
  that mimics the relevant output shape (see
  [`fixtures/vitest-include-mismatch/scripts/vitest-emulator.sh`](fixtures/vitest-include-mismatch/scripts/vitest-emulator.sh) — 6 lines of bash replaces
  a 200MB vitest install).
- Docker containers.
- Real HTTP calls (use cassettes — [Pattern C](#pattern-c-llm-cassette-sensor)).
- Large fixtures (>100 files). Split into multiple focused fixtures
  instead.

Running the whole suite every time is cheap. Keep it that way.

---

## Anti-patterns

Things that have been tried and rejected:

### Don't assert on timestamps / durations / byte counts

Flaky by nature. CI machines are slower, clocks drift, bytes change on
unrelated edits. Assert on *shape* and *semantic content*, not on
*magnitude*.

### Don't embed the apeek-kit `.md` prompt directly in cassette scenarios

The real `apeekkit.verify-structural.md` is 300+ lines; loading it
verbatim makes the scenario brittle and slow. Construct a minimal
system prompt that encodes the one rule being tested (see S05's
prompt: 5 lines that capture Step 14c's essence).

### Don't write a "test that tests the test"

S08 could have had a a hypothetical `scenarios/sNN-lint-detects-real-bug.test.sh` that
introduces a mutation, runs S08, asserts it fails. Don't. Adds
complexity for no coverage — if S08's linter has a bug, the mutation
catalogue already covers `apeek-kit-lint.sh` file paths. One layer of
meta-testing is enough.

### Don't silently skip missing dependencies

S01 / S11 skip with a visible `⏭  SKIPPED` message. This is necessary
(not every environment has python / Anthropic SDK). But a skip that
looks like a pass in CI — no message, just exit 0 — is worse than a
failure. The skip must be loud.

### Don't commit scratch files

`output/` is gitignored. `scratch/` sits under it. Never put
computation outputs (lint.json, keys.txt, diffs) in cwd — always in
`$SCRATCH`. Pattern A scenarios do this automatically;
meta-scenarios like S08 need explicit `cd "$SCRATCH"`.

### Don't use `bash -x` in published scenarios

Debugging is fine; published scenarios should be readable. If you need
tracing, use explicit `echo "[debug] …" >&2` with a removable flag.

---

## What to pursue next — prioritised roadmap

Current state (2026-05-22): 42 integration scenarios + 138 BATS unit cases
(all green). Mutation coverage and roadmap below describe extension paths.

### Cheap wins (1-3 hours each)

1. **audit-collect.sh sensor** — S04 covers compute-scores.sh; the
   collect half of the audit pipeline is uncovered. Fixture: a
   feature-dir with spec.md + plan.md + bugs.yml + minimal git state.
   Assert audit-data.json has expected structure.
2. **Fix the 2 remaining S08 MEDIUM issues** — `common.sh` and
   `detect-ui-tasks.sh` without `set -e`. Upstream-fix in apeek-kit,
   regenerate baseline. 30 minutes.
3. **Add unquoted-`$VAR`-in-test lint check** to S08 — canonical bash
   bug not yet detected. Write the awk pattern, sweep, add to baseline.

### Medium (half-day each)

4. **Third RC-02 cassette pair**: S22 `apeekkit.tasks` (task generation
   produces expected task IDs from a spec) and S23 `apeekkit.implement`
   (implementer invokes the right tools for the declared task). Same
   pattern as S05-S07.
5. **prop-not-wired assertion tightening** — S12 currently asserts a
   type + name. Add a mutation that returns issues with wrong file
   path; tighten to check `.file` ends with `OrphanView.tsx`.
6. **Split S13 into per-script scenarios** if it grows past 8 phases —
   currently 5, but new CLI flags on every new script would bloat it.
   Threshold for splitting: 10 phases or 200 lines.

### Harder (1-2 days each)

7. **`contract-check.sh` fix + S09 RC-13 contract-drift sensor** — the
   original S03 target, blocked by `local`-outside-function bug.
   Upstream fix in apeek-kit (6 lines to refactor into a function),
   then write the contract-drift scenario. Covers RC-13 class of bugs
   that currently have zero coverage.
8. **Mini-Stryker for `*-impl.js`** — Babel-based mutator generating
   ~50 mutations per file, running the test suite against each, emitting
   mutation score. 3 hours for POC, 1-2 days for robust integration.
   Delivers honest mutation-score metric to replace current 12/12
   hand-picked.
9. **Catch-rate time-series** — each `run-all.sh` / mutate run appends
   `{timestamp, sha, scenarios_passed, mutations_caught}` to
   `output/metrics.jsonl`. Plot weekly via jq + gnuplot. Visible
   regression trend.

### Always-uncovered (don't bother)

- **Cumulative context pressure** — by design unfixable in short
  scenarios. A real epic remains the only way. Accept this.
- **Prompt semantic drift at constant size** — S02 catches size
  inflation; a reworded-same-size prompt with opposite intent slips
  through. Fix would require LLM-based prompt intent diffing, which is
  more expensive than rerunning the epic.

---

## Templates

### Scenario template (Pattern A)

```bash
#!/usr/bin/env bash
# s<N>-<name>.test.sh — what this sensor catches.
#
# Fixture <name>/ contains: <minimum bits>.
# Expected behaviour: <apeek-kit script> <invocation> produces <output>.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TESTS_ROOT="${TESTS_ROOT:-$(cd "$SCRIPT_DIR/.." && pwd)}"
export TESTS_ROOT

source "$TESTS_ROOT/lib/assert.sh"
source "$TESTS_ROOT/lib/setup.sh"

APEEKKIT_HOME="${APEEKKIT_HOME:-$TESTS_ROOT/..}"
APEEKKIT_SCRIPTS="$APEEKKIT_HOME/.apeekkit/scripts/bash"

SCRATCH=$(setup_scratch_from_fixture <name>)
trap 'cleanup_scratch "$SCRATCH"' EXIT
cd "$SCRATCH"

echo "Phase 1: <what>"
bash "$APEEKKIT_SCRIPTS/<script>.sh" <args>
assertJsonPath <output.json> '.<path>' '<expected>' "<msg>"

# More phases as needed…

echo ""
echo "  ✅ S<N> <name> PASS"
```

### Cassette scenario template (Pattern C)

`llm-scenarios/s<N>-<name>.spec.js`:

```js
const MODEL = 'claude-sonnet-4-6';
const MAX_TOKENS = 1024;

async function run(client, _fixturesRoot) {
  const systemPrompt = `<5-10 lines mirroring the rule the real .md enforces>`;
  const userMessage = `<concrete scenario state>`;

  const resp = await client.messages.create({
    model: MODEL, max_tokens: MAX_TOKENS, temperature: 0,
    system: systemPrompt,
    messages: [{ role: 'user', content: userMessage }],
  });

  const text = (resp.content || []).filter(c => c.type === 'text').map(c => c.text).join('\n');
  if (!/<required substring>/.test(text)) {
    throw new Error(`expected <X>, got: ${text.substring(0, 300)}`);
  }
}
module.exports = { run };
```

`llm-scenarios/cassettes/s<N>-<name>.cassette.json`:

```json
{
  "_note": "Hand-crafted. Regenerate via TESTS_RECORD_CASSETTE=1 after any edit to apeekkit.<command>.md.",
  "id": "msg_cassette_sN",
  "type": "message",
  "role": "assistant",
  "model": "claude-sonnet-4-6",
  "stop_reason": "end_turn",
  "content": [
    { "type": "text", "text": "<response that satisfies the assertion>" }
  ],
  "usage": { "input_tokens": 200, "output_tokens": 60 }
}
```

### Mutation template

Append to `MUTATIONS=( … )` in `scripts/mutate-and-verify.sh`, **single-quoted**:

```
'M<N>|<relpath>|<sed-pattern>|<comma-separated-scenarios>|<rationale>'
```

Add the target relpath to `ALL_MUTATION_TARGETS=( … )` if not already there.

See M1-M12 for real examples. Single quotes prevent double-escape hell
on `$`, `{`, `}`, `(`, `)`.

### Lint check template (Pattern D)

In `scripts/apeek-kit-lint.sh`, append a check block:

```bash
# ─── Check N: <name> ─────────────────────────────────────────────────────
# <what it catches, and why>
for f in "$BASH_DIR"/*.sh; do
  if <condition triggers>; then
    echo "<check-name>|$f|<line-or-0>|<severity>|<snippet>" >> "$TMP"
  fi
done
```

Add `"<check-name>"` to the `"checks"` array in the JSON emit block.
Regenerate `fixtures/apeek-kit-lint-baseline.json`.

---

## Questions, edge cases?

Look at the closest existing scenario first; the patterns are stable.
When in doubt, err towards:

- smaller fixtures, tighter assertions, fewer phases per scenario
- single-quoted sed patterns
- loud skips over silent ones
- discovered bugs → permanent sensor, not one-off fix
- mutations that empirically prove their assertion's value, not
  cosmetic additions

The test suite's value is proportional to how trustworthy the signal is.
Prefer "narrow and reliable" over "wide and flaky".
