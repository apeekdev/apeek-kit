#!/usr/bin/env node
// generate-spec-stubs-impl.js — regenerate <!-- GENERATED FROM CONTRACT --> blocks in apeekkit.*.md
// from phase-contracts.yaml. Keeps spec prose in sync with the formal contract.
//
// Usage:
//   node generate-spec-stubs-impl.js [--dry-run] [--check]
//
// Flags:
//   --dry-run: print what would change, don't write
//   --check:   exit 1 if any file would change (pre-commit / CI mode)
//
// For each phase in YAML:
//   1. Find the spec file: .claude/commands/apeekkit.{agent-short-name}.md
//      Mapping: agent string "apeekkit.figma-extract" → .claude/commands/apeekkit.figma-extract.md
//      For bash-only phases (PLAN_LITE, TASKS_LITE) — skip (no LLM agent spec).
//   2. Locate <!-- GENERATED FROM CONTRACT --> marker block (end marker: <!-- /GENERATED FROM CONTRACT -->).
//      If not present → append to end of file.
//   3. Render contract summary block: Consumes / Produces / Post-conditions sections.
//   4. Replace or insert.

'use strict';

const fs = require('fs');
const path = require('path');
const yaml = require('yaml');

const realScriptPath = (() => { try { return fs.realpathSync(__filename); } catch (_) { return __filename; } })();
const scriptDir = path.dirname(realScriptPath);
const repoRoot = path.resolve(scriptDir, '..', '..', '..');
const yamlPath = path.join(repoRoot, '.apeekkit', 'contracts', 'phase-contracts.yaml');
const commandsDir = path.join(repoRoot, '.claude', 'commands');

if (!fs.existsSync(yamlPath)) {
  console.error(`phase-contracts.yaml not found at ${yamlPath}`);
  process.exit(2);
}

const argv = process.argv.slice(2);
const DRY_RUN = argv.includes('--dry-run');
const CHECK = argv.includes('--check');

const contracts = yaml.parse(fs.readFileSync(yamlPath, 'utf8'));
const phases = contracts.phases || {};

const GEN_START = '<!-- GENERATED FROM CONTRACT — do not edit this block manually.';
const GEN_END = '<!-- /GENERATED FROM CONTRACT -->';

// Map agent name (from YAML agent:) → spec file
function resolveSpecFile(agentRef) {
  // "apeekkit.figma-extract" → apeekkit.figma-extract.md
  // "bash (generate-plan-lite.sh)" → null (skip — no LLM spec)
  const m = agentRef.match(/^apeekkit\.([a-z0-9.-]+)$/);
  if (!m) return null;
  return path.join(commandsDir, `apeekkit.${m[1]}.md`);
}

function renderContractBlock(phaseName, phaseDef) {
  const lines = [];
  lines.push(GEN_START);
  lines.push(`     Source of truth: .apeekkit/contracts/phase-contracts.yaml → ${phaseName}.`);
  lines.push(`     Regenerate via: bash .apeekkit/scripts/bash/generate-spec-stubs.sh`);
  lines.push(`     Manual edits inside this block will be overwritten. -->`);
  lines.push('');
  lines.push(`## Phase Contract (${phaseName})`);
  lines.push('');

  // Consumes
  const consumes = phaseDef.consumes || [];
  if (consumes.length) {
    lines.push('### Consumes');
    lines.push('');
    for (const c of consumes) {
      const p = c.path || '(unspecified)';
      const bits = [];
      if (c.required === true) bits.push('required');
      if (c.include_mobile === true) bits.push('**mobile-aware** — MUST read `*_mobile.md` files alongside desktop');
      if (c.required === false) bits.push('optional');
      const suffix = bits.length ? ` — ${bits.join('; ')}` : '';
      lines.push(`- \`${p}\`${suffix}`);
    }
    lines.push('');
  }

  // Produces
  const produces = phaseDef.produces || [];
  if (produces.length) {
    lines.push('### Produces');
    lines.push('');
    for (const p of produces) {
      const pth = p.path || '(unspecified)';
      const bits = [];
      if (p.required === true) bits.push('required');
      if (p.cardinality) bits.push(`cardinality: ${p.cardinality}`);
      if (p.required === false) bits.push('optional');
      const suffix = bits.length ? ` — ${bits.join('; ')}` : '';
      lines.push(`- \`${pth}\`${suffix}`);
    }
    lines.push('');
  }

  // Post-conditions
  const pcs = phaseDef.post_conditions || [];
  if (pcs.length) {
    lines.push('### Post-conditions (validated by bash gate)');
    lines.push('');
    for (const pc of pcs) {
      const sev = pc.check?.severity === 'warn' ? ' **(warn)**' : '';
      lines.push(`- **\`${pc.id}\`**${sev}: ${pc.description || ''}`);
    }
    lines.push('');
  }

  lines.push(GEN_END);
  return lines.join('\n');
}

function updateSpecFile(specPath, newBlock) {
  if (!fs.existsSync(specPath)) {
    return { action: 'skip', reason: 'spec file not found' };
  }
  const content = fs.readFileSync(specPath, 'utf8');
  const startIdx = content.indexOf(GEN_START);
  const endIdx = content.indexOf(GEN_END);

  let updated;
  let action;
  if (startIdx >= 0 && endIdx > startIdx) {
    // Replace existing block (include the closing marker)
    const before = content.slice(0, startIdx);
    const after = content.slice(endIdx + GEN_END.length);
    updated = before + newBlock + after;
    action = 'replace';
  } else if (startIdx >= 0 && endIdx < 0) {
    // Half-corrupt block — old-style (no closing marker). Heuristic:
    // find the next `## ` heading after start and insert closing marker before it.
    const afterStart = content.slice(startIdx);
    const nextHeading = afterStart.search(/\n##\s+[^C]/); // next ## that isn't our "## Phase Contract"
    // This is too risky. Instead just append fresh and leave the old block — user will clean up.
    updated = content.trimEnd() + '\n\n' + newBlock + '\n';
    action = 'append_duplicate';
  } else {
    // No block at all — append to end
    updated = content.trimEnd() + '\n\n' + newBlock + '\n';
    action = 'append';
  }

  if (updated === content) {
    return { action: 'no-change' };
  }

  if (!DRY_RUN && !CHECK) {
    fs.writeFileSync(specPath, updated);
  }
  return { action };
}

// ── run ─────────────────────────────────────────────────────────────────────
const summary = { updated: [], appended: [], unchanged: [], skipped: [], would_change: [] };

for (const [phaseName, phaseDef] of Object.entries(phases)) {
  const agentRef = phaseDef.agent || '';
  const specFile = resolveSpecFile(agentRef);
  if (!specFile) {
    summary.skipped.push(`${phaseName} (bash-only: ${agentRef})`);
    continue;
  }
  const block = renderContractBlock(phaseName, phaseDef);
  const result = updateSpecFile(specFile, block);
  const rel = path.relative(repoRoot, specFile).replace(/\\/g, '/');
  if (result.action === 'no-change') summary.unchanged.push(rel);
  else if (result.action === 'skip') summary.skipped.push(`${phaseName} (${result.reason})`);
  else if (result.action === 'replace' || result.action === 'append' || result.action === 'append_duplicate') {
    (CHECK ? summary.would_change : (result.action === 'replace' ? summary.updated : summary.appended)).push(rel + (result.action === 'append_duplicate' ? ' (old block untouched)' : ''));
  }
}

console.log('generate-spec-stubs:');
console.log(`  ${summary.updated.length} updated, ${summary.appended.length} appended, ${summary.unchanged.length} unchanged, ${summary.skipped.length} skipped`);
for (const f of summary.updated) console.log(`    updated: ${f}`);
for (const f of summary.appended) console.log(`    appended: ${f}`);
for (const f of summary.skipped) console.log(`    skipped: ${f}`);

if (CHECK && summary.would_change.length > 0) {
  console.error('\n❌ CHECK mode: the following spec files have drift from YAML and need regeneration:');
  for (const f of summary.would_change) console.error(`    ${f}`);
  console.error('\nRun: bash .apeekkit/scripts/bash/generate-spec-stubs.sh');
  process.exit(1);
}

process.exit(0);
