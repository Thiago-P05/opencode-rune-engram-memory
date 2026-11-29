const assert = require('node:assert/strict')
const { spawnSync } = require('node:child_process')
const path = require('node:path')
const messages = [
  { jsonrpc:'2.0', id:1, method:'initialize', params:{} },
  { jsonrpc:'2.0', method:'notifications/initialized' },
  { jsonrpc:'2.0', id:2, method:'tools/call', params:{ name:'mem_search', arguments:{query:'synthetic'} } },
  { jsonrpc:'2.0', id:3, method:'tools/call', params:{ name:'mem_get_observation', arguments:{id:4242} } },
  { jsonrpc:'2.0', id:4, method:'tools/call', params:{ name:'mem_save', arguments:{} } },
]
const p = spawnSync(process.execPath, [path.join(__dirname,'stub.cjs')], {input:messages.map(JSON.stringify).join('\n')+'\n', encoding:'utf8'})
assert.equal(p.status,0)
const out = p.stdout.trim().split(/\r?\n/).map(JSON.parse)
assert.equal(out.length,4)
assert.equal(out[0].result.serverInfo.name,'synthetic')
assert.equal(JSON.parse(out[1].result.content[0].text).results[0].id,4242)
assert.match(JSON.parse(out[2].result.content[0].text).result,/Synthetic full content/)
assert.equal(out[3].result.isError,true)
console.log('PASS stub initialize, search, detail, rejects write')
