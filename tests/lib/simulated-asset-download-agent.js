#!/usr/bin/env node
/**
 * simulated-asset-download-agent.js — deterministic stand-in for the LLM
 * `apeekkit.asset-download` agent. Used by s44 to exercise the mock MCP
 * server + PHASE_ASSET_DOWNLOAD gates without invoking Claude CLI.
 *
 * Reads {feature-dir}/figma-extract/_manifest.json, dispatches JSON-RPC
 * tools/call requests to the mock at ENV FIGMA_MOCK_URL (default
 * http://127.0.0.1:7777/mcp), writes binary/text content to target paths,
 * and regenerates {feature-dir}/figma-extract/_index.md Asset Mapping with
 * concrete paths.
 *
 * Usage:
 *   node simulated-asset-download-agent.js --feature-dir specs/001-demo
 *
 * Exit code: 0 on success, 1 on any request failure (unless
 * --allow-unavailable is set, in which case failed assets get
 * [ASSET_UNAVAILABLE] markers in the mapping and are not written).
 */

'use strict';

const fs = require('fs');
const path = require('path');
const http = require('http');

function parseArgs(argv) {
  const args = { featureDir: null, allowUnavailable: false, unavailableNodes: [] };
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (a === '--feature-dir') args.featureDir = argv[++i];
    else if (a === '--allow-unavailable') args.allowUnavailable = true;
    else if (a === '--mark-unavailable') args.unavailableNodes.push(argv[++i]);
  }
  if (!args.featureDir) {
    console.error('usage: simulated-asset-download-agent.js --feature-dir <path> [--allow-unavailable] [--mark-unavailable <nodeId>]');
    process.exit(2);
  }
  return args;
}

function postJson(url, body) {
  return new Promise((resolve, reject) => {
    const u = new URL(url);
    const data = Buffer.from(JSON.stringify(body));
    const req = http.request(
      {
        hostname: u.hostname,
        port: u.port || 80,
        path: u.pathname + (u.search || ''),
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          'Content-Length': data.length,
        },
      },
      (res) => {
        let chunks = [];
        res.on('data', (c) => chunks.push(c));
        res.on('end', () => {
          const text = Buffer.concat(chunks).toString('utf8');
          try {
            resolve({ status: res.statusCode, body: JSON.parse(text) });
          } catch (e) {
            reject(new Error(`json parse: ${e.message} — raw: ${text.slice(0, 200)}`));
          }
        });
      }
    );
    req.on('error', reject);
    req.write(data);
    req.end();
  });
}

async function main() {
  const args = parseArgs(process.argv.slice(2));
  const cwd = process.cwd();
  const manifestPath = path.join(cwd, args.featureDir, 'figma-extract', '_manifest.json');
  const indexPath = path.join(cwd, args.featureDir, 'figma-extract', '_index.md');
  if (!fs.existsSync(manifestPath)) {
    console.error('manifest not found:', manifestPath);
    process.exit(2);
  }
  const manifest = JSON.parse(fs.readFileSync(manifestPath, 'utf8'));
  const mockUrl = process.env.FIGMA_MOCK_URL || 'http://127.0.0.1:7777/mcp';
  const unavailableSet = new Set(args.unavailableNodes);

  // Handshake.
  const init = await postJson(mockUrl, {
    jsonrpc: '2.0',
    id: 1,
    method: 'initialize',
    params: { protocolVersion: '2025-03-26' },
  });
  if (!init.body || !init.body.result) {
    console.error('initialize failed:', JSON.stringify(init.body));
    process.exit(1);
  }

  const results = [];
  let reqId = 2;
  for (const entry of manifest.assets) {
    const section = entry.section;
    const nodeId = entry.nodeId;
    const tool = entry.tool || 'get_design_context';
    const target = entry.target;

    let status = 'downloaded';
    // Allow selectively marking nodes as unavailable for negative-path tests.
    if (unavailableSet.has(nodeId)) {
      status = 'unavailable';
      results.push({ section, nodeId, target, status });
      continue;
    }

    const resp = await postJson(mockUrl, {
      jsonrpc: '2.0',
      id: reqId++,
      method: 'tools/call',
      params: {
        name: tool,
        arguments: { fileKey: manifest.fileKey, nodeId },
      },
    });
    if (resp.body && resp.body.error) {
      if (args.allowUnavailable) {
        status = 'unavailable';
        results.push({ section, nodeId, target, status });
        continue;
      }
      console.error('request failed for', nodeId, ':', JSON.stringify(resp.body.error));
      process.exit(1);
    }
    const content = resp.body && resp.body.result && resp.body.result.content;
    if (!Array.isArray(content) || content.length === 0) {
      console.error('empty content for', nodeId);
      process.exit(1);
    }
    const block = content[0];
    const absTarget = path.join(cwd, target);
    fs.mkdirSync(path.dirname(absTarget), { recursive: true });
    if (block.type === 'text' && typeof block.text === 'string') {
      fs.writeFileSync(absTarget, block.text, 'utf8');
    } else if (block.type === 'image' && typeof block.data === 'string') {
      fs.writeFileSync(absTarget, Buffer.from(block.data, 'base64'));
    } else {
      console.error('unknown content block for', nodeId, ':', JSON.stringify(block).slice(0, 200));
      process.exit(1);
    }
    results.push({ section, nodeId, target, status });
  }

  // Regenerate _index.md Asset Mapping.
  const header = fs.readFileSync(indexPath, 'utf8').split('## Asset Mapping')[0];
  const rows = results.map((r) => {
    const statusMark =
      r.status === 'downloaded'
        ? 'downloaded'
        : '[ASSET_UNAVAILABLE]';
    return `| ${r.section} | ${r.target} | ${r.section}/${path.basename(r.target)} | ${statusMark} |`;
  });
  const table = [
    '## Asset Mapping',
    '',
    '| Section | Asset Path | JSX Target Hint | Status |',
    '|---------|------------|-----------------|--------|',
    ...rows,
    '',
    `Total: ${results.length} entries (${results.filter((r) => r.status === 'downloaded').length} downloaded, ${results.filter((r) => r.status !== 'downloaded').length} marked [ASSET_UNAVAILABLE]).`,
    '',
  ].join('\n');
  fs.writeFileSync(indexPath, header + table, 'utf8');

  const ok = results.filter((r) => r.status === 'downloaded').length;
  const unavail = results.length - ok;
  console.log(`asset-download simulated: ${ok} downloaded, ${unavail} unavailable, ${results.length} total`);
}

main().catch((e) => {
  console.error('fatal:', e.stack || e.message);
  process.exit(1);
});
