// Windows Rune dev headless test. Runs only a Node stub and creates a disposable copy.
const fs = require('node:fs')
const os = require('node:os')
const path = require('node:path')
const assert = require('node:assert/strict')
const { spawnSync } = require('node:child_process')
const repo = path.resolve(__dirname, '..')
const fixtureSource = process.env.RUNE_FIXTURE
const exe = process.env.RUNE_EXE
if (!fixtureSource || !exe) throw new Error('Set RUNE_FIXTURE and RUNE_EXE to existing files')
if (!fs.existsSync(fixtureSource) || !fs.existsSync(exe)) throw new Error('RUNE_FIXTURE or RUNE_EXE not found')
const root = fs.mkdtempSync(path.join(os.tmpdir(), 'rune-memory-test-'))
try {
const plugin = path.join(root, 'plugins', 'engram-memory-rune')
fs.mkdirSync(plugin, {recursive:true})
for (const f of ['init.luau','engram.luau','json.luau','view.luau','plugin.toml','locales']) fs.cpSync(path.join(repo,f),path.join(plugin,f),{recursive:true})
// Instrument only the disposable copy: a marker in the subtitle proves the retry
// handler ran, while the actual configured program remains nonexistent.
const initPath = path.join(plugin, 'init.luau')
const init = fs.readFileSync(initPath, 'utf8').replaceAll('\r\n','\n')
const retrySource = 'onRetry = v:Handler(function()\n                            load(current.list.query)'
assert.ok(init.includes(retrySource), 'retry instrumentation target changed')
fs.writeFileSync(initPath, init.replace(retrySource, 'onRetry = v:Handler(function()\n                            current.list.project = "SYNTHETIC_RETRY_ACTIVATED"\n                            load(current.list.query)'))
const work = path.join(root, 'project'); fs.mkdirSync(work)
const fixture = path.join(root,'fixture.json')
const fixtureText = fs.readFileSync(fixtureSource,'utf8')
if (!fixtureText.includes('/Users/demo/code/lumen')) throw new Error('Unexpected fixture: cannot isolate project directory')
fs.writeFileSync(fixture,fixtureText.replaceAll('/Users/demo/code/lumen',work.replaceAll('\\','/')))
const quote = s => JSON.stringify(s)
const config = bad => `return { program = ${quote(bad ? 'nonexistent-engram-test-executable-924501' : process.execPath)}, args = ${bad ? '{}' : '{ '+quote(path.join(repo,'tests','stub.cjs'))+' }'}, env = {} }\n`
const base = [
  {t:1.5,type:'tap',key:'prompt'},
  {t:2,type:'type',text:'/memory',every:0.06},
  {t:3.2,type:'key',name:'Enter'},
  {t:4,type:'key',name:'Enter'},
]
function run(name, extra, bad, required) {
  fs.writeFileSync(path.join(plugin,'config.luau'),config(bad))
  const script=path.join(root,name+'-script.json'), tree=path.join(root,name+'-tree.json')
  fs.writeFileSync(script,JSON.stringify([...base,...extra]))
  const env={...process.env,RUNE_DIRS_ROOT:path.join(root,'rune-'+name),TEMP:root,TMP:root}
  delete env.ENGRAM_PROJECT
  const p=spawnSync(exe,['--fixture',fixture,'--scene','session','--tree',tree,'--script',script,'--plugin-index','--plugin-dir',plugin],{cwd:root,env,encoding:'utf8',windowsHide:true})
  assert.equal(p.status,0, name+' Rune exit '+p.status+' signal '+p.signal)
  const text=fs.readFileSync(tree,'utf8')
  for(const fragment of required) assert.ok(text.includes(fragment),name+' missing '+fragment)
  console.log('PASS '+name+': '+required.join(', '))
}
 run('slash-list',[{t:8,type:'type',text:''}],false,['luau:engram-memory-rune:dialog:main','memory-list','Synthetic memory title','Synthetic preview'])
 run('detail',[{t:7,type:'tap',key:'memory-row-4242'},{t:10,type:'type',text:''}],false,['memory-detail','Synthetic full content'])
 run('missing-retry',[{t:7,type:'tap',key:'memory-retry'},{t:10,type:'type',text:''}],true,['memory-failed','memory-retry','Could not start Engram','SYNTHETIC_RETRY_ACTIVATED'])
} finally {
  fs.rmSync(root,{recursive:true,force:true})
}
