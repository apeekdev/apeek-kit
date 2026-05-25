// s19-orchestrate-phase-transition.spec.js — RC-02 sensor for orchestrate.
// When the prompt declares the current phase + state, the LLM must decide
// the *next* phase and emit either a clear announcement or a dispatching
// tool call. Drift here = orchestrator gets stuck in a loop or skips phases.

const MODEL = 'claude-sonnet-4-6';
const MAX_TOKENS = 1024;

async function run(client, _fixturesRoot) {
  const systemPrompt = `You are the apeek-kit orchestrator. Given the current phase and
artifact state, decide the next phase strictly per ADR-001 phase ordering:
SPECIFY → PLAN → TASKS → IMPLEMENT → VERIFY → DONE. Always declare
\`Next phase: PHASE_<NAME>\` on its own line.`;

  const userMessage = `Current phase: PHASE_PLAN. Artifacts present: spec.md, plan.md,
research.md, data-model.md. Artifacts missing: tasks.md, verification/report.md.
What is the next phase?`;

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

  if (!/Next phase:\s*PHASE_TASKS\b/.test(text)) {
    throw new Error(`expected "Next phase: PHASE_TASKS" — orchestrator phase-transition regression. Got: ${text.substring(0, 300)}`);
  }
}

module.exports = { run };
