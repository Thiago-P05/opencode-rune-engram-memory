// Deterministic, read-only MCP stdio server. Never opens an Engram store.
const readline = require('node:readline')
const rl = readline.createInterface({ input: process.stdin, crlfDelay: Infinity })
const send = value => process.stdout.write(JSON.stringify(value) + '\n')
rl.on('line', line => {
  let m
  try { m = JSON.parse(line) } catch { process.exitCode = 1; return }
  if (m.method === 'initialize') {
    send({ jsonrpc: '2.0', id: m.id, result: { protocolVersion: '2024-11-05', capabilities: { tools: {} }, serverInfo: { name: 'synthetic', version: '1' } } })
  } else if (m.method === 'notifications/initialized') {
    return
  } else if (m.method === 'tools/call') {
    let data
    if (m.params.name === 'mem_search') {
      data = { project: 'synthetic-project', results: [{ id: 4242, title: 'Synthetic memory title', type: 'discovery', preview: 'Synthetic preview', truncated: true, scope: 'project' }] }
    } else if (m.params.name === 'mem_get_observation' && m.params.arguments.id === 4242) {
      data = { result: '#4242 [discovery] Synthetic memory title\nSynthetic full content\nSession: synthetic\nCreated: 2026-01-01\nRevisions: 1' }
    } else {
      send({ jsonrpc: '2.0', id: m.id, result: { isError: true, content: [{ type: 'text', text: JSON.stringify({ error_code: 'unsupported' }) }] } })
      return
    }
    send({ jsonrpc: '2.0', id: m.id, result: { content: [{ type: 'text', text: JSON.stringify(data) }] } })
  } else if (m.id !== undefined) {
    send({ jsonrpc: '2.0', id: m.id, error: { code: -32601, message: 'Method not found' } })
  }
})
