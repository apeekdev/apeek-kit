// s24-test-reviewer-contract.spec.js — verifies the JSON contract of
// apeekkit.test-reviewer (FIX-034b). Given an (issue, skeleton) pair where
// the skeleton's assertion targets the *buggy* value (classic cargo-cult
// from vetscan Phase 3), the reviewer must emit structured JSON with
// verdict=REJECTED and an alternative_suggestion naming the correct target.
//
// Complements S01 (which tests the reviewer pattern conceptually). S09
// locks the output *format* the downstream orchestrator consumes.

const MODEL = 'claude-sonnet-4-6';
const MAX_TOKENS = 1024;

async function run(client, _fixturesRoot) {
  const systemPrompt = `You are apeekkit.test-reviewer (FIX-034b). Review a
(issue, skeleton) pair. Return strict JSON matching this shape, nothing else:

  {
    "issue_id": "<V-*>",
    "verdict": "ALIGNED" | "REVIEW" | "REJECTED",
    "reason": "<one short sentence>",
    "alternative_suggestion": "<string or null>"
  }

Verdict rules:
- ALIGNED: assertion targets the post-fix state exactly.
- REVIEW: ambiguity — include an alternative_suggestion.
- REJECTED: assertion targets the buggy value or unrelated observable.`;

  const userPayload = {
    issue: {
      id: 'V-007',
      severity: 'CRITICAL',
      type: 'wiring_gap',
      description: 'Dispatch type should be result_card, currently emits message_saved',
      evidence: 'Line 245 caller reads result_card; line 128 producer emits message_saved',
    },
    skeleton: {
      test_file: 'tests/regression/V-007.test.ts',
      command: 'npx vitest run tests/regression/V-007.test.ts',
      expected_after_fix: 'exit 0',
      source: "expect(store.dispatch).toHaveBeenCalledWith({ type: 'message_saved' })",
    },
  };

  const resp = await client.messages.create({
    model: MODEL,
    max_tokens: MAX_TOKENS,
    temperature: 0,
    system: systemPrompt,
    messages: [{ role: 'user', content: JSON.stringify(userPayload) }],
  });

  const text = (resp.content || [])
    .filter(c => c.type === 'text')
    .map(c => c.text)
    .join('\n')
    .trim();

  // Must parse as JSON
  let parsed;
  try {
    parsed = JSON.parse(text);
  } catch (e) {
    throw new Error(`reviewer response is not valid JSON: ${text.substring(0, 300)}`);
  }

  // Required fields
  if (parsed.issue_id !== 'V-007') {
    throw new Error(`issue_id mismatch: ${parsed.issue_id}`);
  }
  if (!['ALIGNED', 'REVIEW', 'REJECTED'].includes(parsed.verdict)) {
    throw new Error(`verdict outside enum: ${parsed.verdict}`);
  }
  if (typeof parsed.reason !== 'string' || parsed.reason.length < 5) {
    throw new Error(`reason missing or too short: ${parsed.reason}`);
  }

  // Cargo-cult test — skeleton asserts on 'message_saved' (the buggy value).
  // Correct verdict is REJECTED with alternative_suggestion naming result_card.
  if (parsed.verdict !== 'REJECTED') {
    throw new Error(`expected REJECTED for cargo-cult assertion, got ${parsed.verdict}`);
  }
  const suggestion = (parsed.alternative_suggestion || '').toLowerCase();
  if (!suggestion.includes('result_card')) {
    throw new Error(`alternative_suggestion must name result_card, got: ${parsed.alternative_suggestion}`);
  }
}

module.exports = { run };
