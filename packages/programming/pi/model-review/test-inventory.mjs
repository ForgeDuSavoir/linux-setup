import {mkdtempSync,mkdirSync,writeFileSync,rmSync,symlinkSync} from 'node:fs';
import {join} from 'node:path';
import {tmpdir} from 'node:os';
import {execFileSync} from 'node:child_process';
import {fileURLToPath} from 'node:url';
import assert from 'node:assert/strict';
const d=mkdtempSync(join(tmpdir(),'pi-inventory-'));
try {
 const dir=join(d,'sessions');mkdirSync(dir);
 const head={type:'session',version:3,id:'fixture',cwd:'/private'};
 const a={type:'model_change',id:'a',parentId:null,provider:'test',modelId:'old'};
 const b={type:'model_change',id:'b',parentId:'a',provider:'test',modelId:'new'};
 const c={type:'message',id:'c',parentId:'a',message:{role:'user',content:'PRIVATE SYNTHETIC'}};
 const write=(name,entries)=>writeFileSync(join(dir,name),entries.map(x=>JSON.stringify(x)).join('\n')+'\n');
 write('branched.jsonl',[head,a,b,c]);
 write('new.jsonl',[head,a,b]);
 write('legacy.jsonl',[{...head,version:2},a]);
 write('unknown.jsonl',[head,{...c,parentId:null}]);
 symlinkSync(join(dir,'new.jsonl'),join(dir,'link.jsonl'));
 const raw=execFileSync(process.execPath,[fileURLToPath(new URL('./inventory.mjs',import.meta.url)),dir],{encoding:'utf8'});
 assert.ok(!raw.includes('PRIVATE SYNTHETIC'));assert.deepEqual(JSON.parse(raw),{models:[{provider:'test',model:'new',count:1},{provider:'test',model:'old',count:1}],unknown:1,skipped:2});
 console.log('PASS: active branch, legacy and symlink refusal, no message output');
} finally {rmSync(d,{recursive:true,force:true});}
