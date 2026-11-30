import assert from 'node:assert/strict';
import {mkdtempSync,writeFileSync,readFileSync,rmSync,symlinkSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {SessionManager} from '/usr/lib/node_modules/@earendil-works/pi-coding-agent/dist/core/session-manager.js';
import {replaceOne} from './update-one.mjs';
const root=mkdtempSync(join(tmpdir(),'pi-update-one-'));
try {
 const file=join(root,'session.jsonl'), backup=join(root,'backup');
 const entries=[{type:'session',version:3,id:'test',cwd:root},{type:'model_change',id:'a',parentId:null,provider:'x',modelId:'old'},{type:'message',id:'b',parentId:'a',message:{role:'user',content:'synthetic'}}];
 const initial=entries.map(e=>JSON.stringify(e)).join('\n')+'\n';
 const args={path:file,backupPath:backup,activeFile:null,from:{provider:'x',model:'old'},to:{provider:'x',model:'new'},SessionManager};
 writeFileSync(file,initial);
 assert.equal(replaceOne({...args,activeFile:file}),'active');
 assert.equal(readFileSync(file,'utf8'),initial);
 assert.equal(replaceOne(args),'updated');
 assert.equal(readFileSync(backup,'utf8'),initial);
 assert.equal(SessionManager.open(file).buildSessionContext().model.modelId,'new');
 assert.equal(replaceOne({...args,backupPath:join(root,'second')}),'unmatched');
 const legacy=join(root,'legacy');writeFileSync(legacy,initial.replace('"version":3','"version":2'));
 assert.equal(replaceOne({...args,path:legacy,backupPath:join(root,'legacy-backup')}),'legacy');
 const link=join(root,'link');symlinkSync(file,link);
 assert.throws(()=>replaceOne({...args,path:link}));
 console.log('PASS: append, active exclusion, backup, legacy and symlink refusal');
} finally {rmSync(root,{recursive:true,force:true});}
