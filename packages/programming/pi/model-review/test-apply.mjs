import assert from 'node:assert/strict';
import {mkdtempSync,mkdirSync,writeFileSync,readFileSync,readdirSync,rmSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {SessionManager} from '/usr/lib/node_modules/@earendil-works/pi-coding-agent/dist/core/session-manager.js';
import {applyApproved,setDefault,targetListed} from './apply.mjs';

const temp=mkdtempSync(join(tmpdir(),'pi-test-apply-'));
try {
  const root=join(temp,'sessions'),base=join(temp,'backups');
  mkdirSync(root); mkdirSync(base);
  const current=join(root,'active.jsonl'),closed=join(root,'closed.jsonl'),legacy=join(root,'legacy.jsonl');
  const make=version=>[
    {type:'session',version,id:'fixture',cwd:temp},
    {type:'model_change',id:'a',parentId:null,provider:'fixture',modelId:'old'},
    {type:'message',id:'b',parentId:'a',message:{role:'user',content:'synthetic'}}
  ].map(entry=>JSON.stringify(entry)).join('\n')+'\n';
  for (const f of [current,closed]) writeFileSync(f,make(3));
  writeFileSync(legacy,make(2));
  const from={provider:'fixture',model:'old'},to={provider:'fixture',model:'new'};
  assert.equal(targetListed('provider  model  context  max-out  thinking  images\nfixture new 10K 2K yes no\n',to),true);
  assert.equal(targetListed('provider  model  context  max-out  thinking  images\nfixture newer 10K 2K yes no\n',to),false);
  const opts={root,base,activeFile:current,from,to,SessionManager,scan:()=>({matches:[12],unreadable:0})};
  let calls=0;
  assert.deepEqual(await applyApproved({...opts,confirm:async()=>++calls===1}),{cancelled:true});
  assert.equal(calls,2);
  assert.deepEqual(readdirSync(base),[]);
  let scans=0;
  const race=await applyApproved({...opts,confirm:async()=>true,scan:()=>({matches:++scans===1?[]:[25],unreadable:0})});
  assert.equal(race.interrupted,'new likely Pi instance');
  assert.equal(readFileSync(closed,'utf8'),make(3));
  const result=await applyApproved({...opts,confirm:async()=>true});
  assert.equal(result.updated,1); assert.equal(result.active,1); assert.equal(result.legacy,1);
  assert.equal(readFileSync(current,'utf8'),make(3)); assert.equal(readFileSync(legacy,'utf8'),make(2));
  const journal=readFileSync(join(result.backup,'journal.jsonl'),'utf8').trim().split('\n').map(JSON.parse);
  const record=journal.find(entry=>entry.state==='prepared');
  assert.equal(record.path,closed);
  assert.equal(readFileSync(join(result.backup,record.backup),'utf8'),make(3));
  assert.equal(SessionManager.open(closed).buildSessionContext().model.modelId,'new');
  const agent=join(temp,'agent'); mkdirSync(agent);
  const settings=join(agent,'settings.json');
  const beforeSettings='{"defaultProvider":"fixture","defaultModel":"old","unrelated":true}\n';
  writeFileSync(settings,beforeSettings);
  assert.deepEqual(await setDefault(agent,to,async()=>false),{cancelled:true});
  assert.equal(readFileSync(settings,'utf8'),beforeSettings);
  const defaults=await setDefault(agent,to,async()=>true);
  assert.equal(readFileSync(join(defaults.backup,'settings.json'),'utf8'),beforeSettings);
  assert.deepEqual(JSON.parse(readFileSync(settings,'utf8')),{defaultProvider:'fixture',defaultModel:'new',unrelated:true});
  assert.deepEqual(await setDefault(agent,to,async()=>{throw Error('already selected');}),{unchanged:true});
  await assert.rejects(setDefault(agent,from,async()=>{writeFileSync(settings,'{"unrelated":false}');return true;}),/Settings changed/);
  assert.deepEqual(JSON.parse(readFileSync(settings,'utf8')),{unrelated:false});
  console.log('PASS: exact catalogue match, warning and refusal, new-process stop, backup journal, reopen, active and v2 skips, default merge and race refusal');
} finally {rmSync(temp,{recursive:true,force:true});}
