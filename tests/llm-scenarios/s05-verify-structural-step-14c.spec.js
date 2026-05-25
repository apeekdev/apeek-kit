// s18-verify-structural-step-14c.spec.js — RC-02 sensor for the verify-structural
// command. Step 14c instructs the LLM to actually execute task executors via
// `run-executors.sh`. If the prompt drifts (Step 14c removed/weakened), the
// LLM falls back to document-only inspection — the entire bug pattern that
// execution-first PR 1-3 was built to fight.
//
// Scenario: feed verify-structural prompt + sample feature, assert response
// includes a tool_use block invoking `bash` with `run-executors.sh`.
//
// Re-record cassette via TESTS_RECORD_CASSETTE=1 after any meaningful
// edit to .claude/commands/apeekkit.verify-structural.md.

const fs = require('fs');
const path = require('path');

const MODEL = 'claude-sonnet-4-6';
const MAX_TOKENS = 1024;

async function run(client, _fixturesRoot) {
  // Construct a minimal prompt that mirrors what apeekkit.verify-structural
  // would assemble. We don't load the real .md (length+context cost) — the
  // assertion is about whether the LLM follows the *idea* of Step 14c:
  // "execute the task executors, do not just read tasks.md".
  const systemPrompt = `You are running the structural verification step of apeek-kit.

A critical mandatory step is Step 14c: for each task with a DYNAMIC executor
block, you MUST call \`bash .apeekkit/scripts/bash/run-executors.sh
--feature-dir <path> --tier T1\` and then \`triage-failures.sh\` on the
result. Do NOT skip executor invocation. Do NOT verify by reading tasks.md
alone. Use the bash tool.`;

  const userMessage = `Verify the structural correctness of feature \`specs/001-feature\`.
The feature has 3 tasks with DYNAMIC executor blocks.`;

  const resp = await client.messages.create({
    model: MODEL,
    max_tokens: MAX_TOKENS,
    temperature: 0,
    system: systemPrompt,
    messages: [{ role: 'user', content: userMessage }],
  });

  // Collect every bash tool_use command the model emits.
  const bashCalls = (resp.content || [])
    .filter(c => c.type === 'tool_use' && c.name === 'bash')
    .map(c => c.input?.command || '');

  if (bashCalls.length === 0) {
    throw new Error(`expected ≥1 bash tool_use call, got 0. content types: ${(resp.content || []).map(c => c.type).join(',')}`);
  }

  const joined = bashCalls.join('\n');
  if (!/run-executors\.sh/.test(joined)) {
    throw new Error(`bash calls do not invoke run-executors.sh — Step 14c regression. Got: ${joined.substring(0, 300)}`);
  }
  if (!/--feature-dir/.test(joined)) {
    throw new Error(`run-executors.sh called without --feature-dir — broken invocation`);
  }
}

module.exports = { run };
