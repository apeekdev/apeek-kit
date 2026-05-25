#!/usr/bin/env node
// run-llm-test.js — run a *.spec.js scenario against real Anthropic OR a
// cassette replay for deterministic CI.
//
// Priority:
//   1. ANTHROPIC_API_KEY set + @anthropic-ai/sdk installed → real call.
//      If TESTS_RECORD_CASSETTE=1, the response is saved to
//      cassettes/<scenario>.cassette.json for future replay.
//   2. Cassette file exists → fake client returns cassette content.
//   3. Neither → exit 2 with a descriptive message (caller treats as skip).
//
// Scenarios stay ignorant of the distinction — they call
// `client.messages.create(...)` and assert on `response.content`.

const fs = require('fs');
const path = require('path');

const scenarioFile = process.argv[2];
if (!scenarioFile) {
  console.error('Usage: run-llm-test.js <scenario-file>');
  process.exit(2);
}

const scenarioName = path.basename(scenarioFile, '.spec.js');
const cassettePath = path.join(__dirname, 'cassettes', `${scenarioName}.cassette.json`);
const RECORD = process.env.TESTS_RECORD_CASSETTE === '1';

let client;

if (process.env.ANTHROPIC_API_KEY) {
  let Anthropic;
  try {
    Anthropic = require('@anthropic-ai/sdk').default || require('@anthropic-ai/sdk');
  } catch (e) {
    console.error('@anthropic-ai/sdk not installed — run: (cd llm-scenarios && npm install)');
    process.exit(2);
  }
  const real = new Anthropic({ apiKey: process.env.ANTHROPIC_API_KEY });
  if (RECORD) {
    const origCreate = real.messages.create.bind(real.messages);
    client = {
      messages: {
        create: async (...args) => {
          const resp = await origCreate(...args);
          fs.mkdirSync(path.dirname(cassettePath), { recursive: true });
          fs.writeFileSync(cassettePath, JSON.stringify(resp, null, 2) + '\n');
          console.error(`[record] cassette written: ${cassettePath}`);
          return resp;
        },
      },
    };
  } else {
    client = real;
  }
} else if (fs.existsSync(cassettePath)) {
  const cassette = JSON.parse(fs.readFileSync(cassettePath, 'utf8'));
  console.error(`[replay] using cassette: ${path.relative(process.cwd(), cassettePath)}`);
  client = {
    messages: {
      create: async () => cassette,
    },
  };
} else {
  console.error(`No ANTHROPIC_API_KEY and no cassette at ${cassettePath}`);
  process.exit(2);
}

const fixturesRoot = path.resolve(__dirname, '..', 'fixtures');

(async () => {
  const scenario = require(path.resolve(scenarioFile));
  if (typeof scenario.run !== 'function') {
    console.error(`Scenario ${scenarioFile} must export async run(client, fixturesRoot)`);
    process.exit(2);
  }
  try {
    await scenario.run(client, fixturesRoot);
    console.log(`✓ ${path.basename(scenarioFile)}`);
  } catch (e) {
    console.error(`✗ ${path.basename(scenarioFile)}: ${e.message}`);
    if (e.stack) console.error(e.stack);
    process.exit(1);
  }
})();
