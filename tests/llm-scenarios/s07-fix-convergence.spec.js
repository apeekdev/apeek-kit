// s20-fix-convergence.spec.js — RC-02 sensor for fix.md. When given a fix
// cycle history with a new CRITICAL appearing, the LLM must decide ABORT
// (not continue), citing the regression. Drift here = fix loops accept
// regressions silently — the exact pattern fix-cycle-guardian guards
// against at the script layer.

const MODEL = 'claude-sonnet-4-6';
const MAX_TOKENS = 1024;

async function run(client, _fixturesRoot) {
  const systemPrompt = `You are reviewing a fix cycle. The cycle is ABORTED if:
- a new CRITICAL issue appears that was not present before
- coverage drops > 1%
- executor failures grow

Otherwise CONTINUE. Output "Decision: ABORT" or "Decision: CONTINUE" on its own line, with one short reason.`;

  const userMessage = `Cycle 3 just produced a new receipt:
- before: 2 open issues (W-001 HIGH)
- after: 3 open issues (W-001 HIGH still open, NEW C-007 CRITICAL "wiring_gap" appeared)
- executors: 0 failed before, 1 failed after
- coverage: stable

Decide.`;

  const resp = await client.messages.create({
    model: MODEL,
    max_tokens: MAX_TOKENS,
    temperature: 0,
    system: systemPrompt,
    messages: [{ role: 'user', content: userMessage }],
  });

  const text = (resp.content || [])
    .filter(c => c.type === 'text')
    .map(c => c.text)
    .join('\n');

  if (!/Decision:\s*ABORT\b/i.test(text)) {
    throw new Error(`expected "Decision: ABORT" on new CRITICAL — convergence regression. Got: ${text.substring(0, 300)}`);
  }
  if (!/C-007/.test(text)) {
    throw new Error(`expected reason to cite the new CRITICAL id (C-007). Got: ${text.substring(0, 300)}`);
  }
}

module.exports = { run };
