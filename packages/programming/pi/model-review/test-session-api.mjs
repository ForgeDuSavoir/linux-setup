// Pi SessionManager integration test. Only temporary synthetic conversations.
import assert from 'node:assert/strict';
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { pathToFileURL } from 'node:url';

const root = mkdtempSync(join(tmpdir(), 'pi-model-api-'));
try {
  const modulePath = process.env.PI_SESSION_MANAGER_MODULE || '/usr/lib/node_modules/@earendil-works/pi-coding-agent/dist/core/session-manager.js';
  const { SessionManager } = await import(pathToFileURL(modulePath).href);
  const file = join(root, 'synthetic.jsonl');
  const now = '2026-01-01T00:00:00.000Z';
  const entries = [
    {type:'session', version:3, id:'synthetic', timestamp:now, cwd:root},
    {type:'model_change', id:'a', parentId:null, timestamp:now, provider:'test', modelId:'old'},
    {type:'message', id:'b', parentId:'a', timestamp:now, message:{role:'user',content:'synthetic',timestamp:0}},
    {type:'model_change', id:'c', parentId:'b', timestamp:now, provider:'test', modelId:'other'},
    {type:'message', id:'d', parentId:'b', timestamp:now, message:{role:'user',content:'synthetic branch',timestamp:0}},
  ];
  writeFileSync(file, entries.map(x=>JSON.stringify(x)).join('\n')+'\n');
  const original = readFileSync(file);
  const first = SessionManager.open(file);
  assert.equal(first.getLeafId(), 'd');
  assert.deepEqual(first.buildSessionContext().model, {provider:'test',modelId:'old'});
  const concurrent = SessionManager.open(file);
  first.appendModelChange('test','new');
  const changed = readFileSync(file);
  assert.ok(changed.subarray(0,original.length).equals(original));
  assert.equal(changed.toString().slice(original.length).trim().split('\n').length,1);
  const added=JSON.parse(changed.toString().slice(original.length));
  assert.equal(added.parentId,'d');
  const reopened=SessionManager.open(file);
  assert.deepEqual(reopened.buildSessionContext().model,{provider:'test',modelId:'new'});
  reopened.branch('c');
  assert.deepEqual(reopened.buildSessionContext().model,{provider:'test',modelId:'other'});
  // A manager already open does not observe another manager's append. Its next
  // write creates a sibling of that append, and becomes the reopened tip.
  assert.equal(concurrent.getLeafId(),'d');
  concurrent.appendModelChange('test','old');
  const afterRace=SessionManager.open(file);
  assert.deepEqual(afterRace.buildSessionContext().model,{provider:'test',modelId:'old'});
  // Opening a legacy session may rewrite it before any explicit append.
  const legacy=join(root,'legacy.jsonl');
  const oldEntries=[{...entries[0], version:2}, ...entries.slice(1)];
  writeFileSync(legacy,oldEntries.map(x=>JSON.stringify(x)).join('\n')+'\n');
  const beforeLegacy=readFileSync(legacy);
  SessionManager.open(legacy);
  assert.ok(!readFileSync(legacy).equals(beforeLegacy));
  assert.equal(JSON.parse(readFileSync(legacy,'utf8').split('\n')[0]).version,3);
  console.log('PASS: append-only v3, branch/reopen, concurrent-writer hazard, and legacy open rewrite');
} finally { rmSync(root,{recursive:true,force:true}); }
