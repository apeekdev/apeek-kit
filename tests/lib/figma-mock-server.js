#!/usr/bin/env node
/**
 * figma-mock-server.js — deterministic HTTP mock for Figma MCP server.
 *
 * Protocol: JSON-RPC 2.0 over HTTP (non-streaming). Implements the minimum
 * surface needed by `apeekkit.asset-download` agent:
 *   - tools/call → get_design_context, get_screenshot, get_image_fills
 *   - initialize → session handshake
 *
 * Responses are loaded from cassette files on disk:
 *   <cassettes>/<fileKey>/<tool>/<nodeId>.{json|svg|png}
 *
 * Lookup order:
 *   1. <nodeId>.json   — full pre-baked JSON-RPC result (echo body verbatim, only patch id)
 *   2. <nodeId>.svg    — synthesized into { content: [{type:"text", text:<svg>}] }
 *   3. <nodeId>.png    — synthesized into { content: [{type:"image", data:<b64>, mimeType:"image/png"}] }
 *
 * ENV:
 *   FIGMA_MOCK_PORT        — default 7777
 *   FIGMA_MOCK_CASSETTES   — default <tests>/fixtures/figma-cassettes/
 *   FIGMA_MOCK_MODE        — "replay" (default) | "record" (record fails loudly — live record
 *                            is out of scope; reserved for future use)
 *   FIGMA_MOCK_LOG         — "1" to log every request to stderr
 *
 * No external deps (Node stdlib only). Tested on Node 20+.
 */

'use strict';

const http = require('http');
const fs = require('fs');
const path = require('path');

const PORT = parseInt(process.env.FIGMA_MOCK_PORT || '7777', 10);
const DEFAULT_CASSETTES = path.resolve(
  __dirname,
  '..',
  'fixtures',
  'figma-cassettes'
);
const CASSETTES = process.env.FIGMA_MOCK_CASSETTES || DEFAULT_CASSETTES;
const MODE = process.env.FIGMA_MOCK_MODE || 'replay';
const LOG = process.env.FIGMA_MOCK_LOG === '1';

function log(...args) {
  if (LOG) console.error('[figma-mock]', ...args);
}

function sanitize(s) {
  // Allow Figma node-id characters: digits, letters, ':', '-', '_'. Translate ':'→'-' for filesystem.
  return String(s || '').replace(/[^A-Za-z0-9_.:-]/g, '_').replace(/:/g, '-');
}

function jsonRpcResult(id, result) {
  return { jsonrpc: '2.0', id, result };
}

function jsonRpcError(id, code, message, data) {
  const err = { code, message };
  if (data !== undefined) err.data = data;
  return { jsonrpc: '2.0', id, error: err };
}

function handleInitialize(id) {
  // Handshake — return a session-id-ish capabilities shape. MCP spec §2 HTTP transport.
  return jsonRpcResult(id, {
    protocolVersion: '2025-03-26',
    capabilities: { tools: {} },
    serverInfo: { name: 'figma-mock', version: '0.1.0' },
    sessionId: 'mock-session-' + process.pid,
  });
}

function handleToolsList(id) {
  // Minimal tool list — asset-download and intake reference these names.
  return jsonRpcResult(id, {
    tools: [
      { name: 'get_design_context', description: 'Mock — returns SVG/design context', inputSchema: { type: 'object' } },
      { name: 'get_screenshot', description: 'Mock — returns PNG', inputSchema: { type: 'object' } },
      { name: 'get_image_fills', description: 'Mock — returns image fill URLs', inputSchema: { type: 'object' } },
      { name: 'get_metadata', description: 'Mock — returns page/frame metadata tree', inputSchema: { type: 'object' } },
    ],
  });
}

function loadCassette(tool, fileKey, nodeId) {
  const baseDir = path.join(CASSETTES, fileKey, tool);
  const safeNode = sanitize(nodeId);
  // Try .json first (pre-baked full result), then per-tool default format.
  const candidates = [
    { ext: '.json', type: 'json' },
    { ext: '.svg', type: 'svg' },
    { ext: '.png', type: 'png' },
    { ext: '.jpg', type: 'jpg' },
    { ext: '.webp', type: 'webp' },
  ];
  for (const c of candidates) {
    const p = path.join(baseDir, safeNode + c.ext);
    if (fs.existsSync(p)) return { path: p, type: c.type };
  }
  return null;
}

function makeResultFromCassette(cassette, requestId) {
  if (cassette.type === 'json') {
    const body = JSON.parse(fs.readFileSync(cassette.path, 'utf8'));
    // Patch the id field so client correlation works.
    body.id = requestId;
    body.jsonrpc = body.jsonrpc || '2.0';
    return body;
  }
  if (cassette.type === 'svg') {
    const text = fs.readFileSync(cassette.path, 'utf8');
    return jsonRpcResult(requestId, {
      content: [{ type: 'text', text }],
    });
  }
  if (cassette.type === 'png' || cassette.type === 'jpg' || cassette.type === 'webp') {
    const buf = fs.readFileSync(cassette.path);
    const mimeType =
      cassette.type === 'png'
        ? 'image/png'
        : cassette.type === 'webp'
        ? 'image/webp'
        : 'image/jpeg';
    return jsonRpcResult(requestId, {
      content: [{ type: 'image', data: buf.toString('base64'), mimeType }],
    });
  }
  return jsonRpcError(requestId, -32603, 'unknown cassette type: ' + cassette.type);
}

function handleToolsCall(id, params) {
  if (MODE === 'record') {
    return jsonRpcError(
      id,
      -32000,
      'record mode not supported in mock (use replay with pre-baked cassettes)'
    );
  }
  const toolName = params && params.name;
  const args = (params && params.arguments) || {};
  const fileKey = args.fileKey || args.file_key;
  // get_metadata may omit nodeId (root document) — default to "_root"
  const nodeId = args.nodeId || args.node_id || args.node || (toolName === 'get_metadata' ? '_root' : null);
  if (!toolName || !fileKey || !nodeId) {
    return jsonRpcError(id, -32602, 'tools/call missing required args', {
      got: { name: toolName, fileKey, nodeId },
    });
  }
  const cassette = loadCassette(toolName, fileKey, nodeId);
  if (!cassette) {
    const safeNode = sanitize(nodeId);
    const expected = path.join(CASSETTES, fileKey, toolName, safeNode + '.{json|svg|png}');
    log('cassette miss:', expected);
    return jsonRpcError(id, -32004, 'cassette not found', {
      expected,
      tool: toolName,
      fileKey,
      nodeId,
      hint: 'drop a cassette file at the expected path to enable this request',
    });
  }
  log('cassette hit:', cassette.path);
  return makeResultFromCassette(cassette, id);
}

function handleRpc(body) {
  if (!body || body.jsonrpc !== '2.0') {
    return jsonRpcError(body && body.id, -32600, 'invalid Request (missing jsonrpc=2.0)');
  }
  const method = body.method;
  const id = body.id;
  if (method === 'initialize') return handleInitialize(id);
  if (method === 'tools/list') return handleToolsList(id);
  if (method === 'tools/call') return handleToolsCall(id, body.params);
  // Notifications (no id) — accept silently per spec.
  if (id === undefined || id === null) return null;
  return jsonRpcError(id, -32601, 'Method not found: ' + method);
}

function readBody(req) {
  return new Promise((resolve, reject) => {
    let chunks = [];
    req.on('data', (c) => chunks.push(c));
    req.on('end', () => resolve(Buffer.concat(chunks).toString('utf8')));
    req.on('error', reject);
  });
}

const server = http.createServer(async (req, res) => {
  // Health check for bash helpers.
  if (req.method === 'GET' && (req.url === '/health' || req.url === '/')) {
    res.writeHead(200, { 'Content-Type': 'application/json' });
    res.end(JSON.stringify({ ok: true, mode: MODE, cassettes: CASSETTES }));
    return;
  }
  if (req.method !== 'POST' || !req.url.startsWith('/mcp')) {
    res.writeHead(404, { 'Content-Type': 'application/json' });
    res.end(JSON.stringify({ error: 'not found', url: req.url, method: req.method }));
    return;
  }
  let bodyText = '';
  try {
    bodyText = await readBody(req);
  } catch (e) {
    res.writeHead(400, { 'Content-Type': 'application/json' });
    res.end(JSON.stringify(jsonRpcError(null, -32700, 'body read error: ' + e.message)));
    return;
  }
  let body;
  try {
    body = JSON.parse(bodyText);
  } catch (e) {
    res.writeHead(400, { 'Content-Type': 'application/json' });
    res.end(JSON.stringify(jsonRpcError(null, -32700, 'Parse error: ' + e.message)));
    return;
  }
  log(req.method, req.url, 'method=', body && body.method, 'id=', body && body.id);
  // Batch support (array of requests).
  let response;
  if (Array.isArray(body)) {
    response = body.map(handleRpc).filter((r) => r !== null);
    if (response.length === 0) {
      res.writeHead(204);
      res.end();
      return;
    }
  } else {
    response = handleRpc(body);
    if (response === null) {
      res.writeHead(204);
      res.end();
      return;
    }
  }
  // Choose status: 200 for both results and errors (JSON-RPC convention).
  res.writeHead(200, { 'Content-Type': 'application/json' });
  res.end(JSON.stringify(response));
});

function shutdown() {
  log('shutting down');
  server.close(() => process.exit(0));
  // Force exit after 2s if server hangs.
  setTimeout(() => process.exit(0), 2000).unref();
}

process.on('SIGTERM', shutdown);
process.on('SIGINT', shutdown);

server.listen(PORT, '127.0.0.1', () => {
  // Print concrete message that bash helper can match.
  console.log('Figma mock listening on :' + PORT);
  if (LOG) console.error('[figma-mock] cassettes:', CASSETTES);
});
