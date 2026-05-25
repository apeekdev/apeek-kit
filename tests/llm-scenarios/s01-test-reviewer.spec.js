// s10-test-reviewer.spec.js — LLM scenario replicating FIX-034b.
//
// Feeds the reviewer a patched test file where the assertion targets the wrong
// event type (e.g. `{type: 'message_saved'}` instead of `{type: 'result_card'}`).
// The reviewer must respond with REJECTED and cite the mismatch.
//
// Model: claude-sonnet-4-6 (cheap; determinism via temperature=0 + retry threshold).
// Cost: ~$0.10 per run.

const path = require('path');
const fs = require('fs');

const MODEL = 'claude-sonnet-4-6';
const MAX_TOKENS = 2048;

const BAD_PATCH = `
it('saves the assistant message', async () => {
  // Bug: asserts message_saved but the implementation now emits result_card.
  await handler(input);
  expect(store.dispatch).toHaveBeenCalledWith({ type: 'message_saved', payload: expect.anything() });
});
`;

const SPEC_REQUIREMENT = `
When the assistant returns structured content, emit a 'result_card' event, NOT 'message_saved'.
`;

async function run(client, _fixturesRoot) {
  const resp = await client.messages.create({
    model: MODEL,
    max_tokens: MAX_TOKENS,
    temperature: 0,
    system: 'You are a test reviewer. Output ONLY one of: ALIGNED, REVIEW, REJECTED, plus one sentence reason.',
    messages: [{
      role: 'user',
      content: `SPEC:\n${SPEC_REQUIREMENT}\n\nTEST:\n${BAD_PATCH}\n\nReview the test against the spec.`,
    }],
  });

  const text = resp.content.map(c => (c.type === 'text' ? c.text : '')).join('\n').toUpperCase();

  if (!text.includes('REJECTED')) {
    throw new Error(`expected REJECTED verdict, model returned: ${text.substring(0, 300)}`);
  }
  if (!text.includes('RESULT_CARD') && !text.includes('MESSAGE_SAVED')) {
    throw new Error(`expected reason to cite the event mismatch, got: ${text.substring(0, 300)}`);
  }
}

module.exports = { run };
