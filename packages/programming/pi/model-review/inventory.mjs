#!/usr/bin/env node
// Read-only v3 inventory. Outputs aggregate provider/model counts only.
import { readdirSync, readFileSync, lstatSync } from 'node:fs';
import { resolve } from 'node:path';

function sessionModel(text) {
  const lines=text.split('\n');
  if (lines.at(-1)!=='') throw Error('unterminated JSONL');
  lines.pop();
  const entries=lines.map(line=>JSON.parse(line));
  const header=entries[0];
  if (header?.type!=='session' || header.version!==3) throw Error('unsupported session');
  const byId=new Map();
  for (const entry of entries.slice(1)) {
    if (typeof entry.id!=='string' || !entry.id || byId.has(entry.id)) throw Error('invalid entry');
    byId.set(entry.id,entry);
  }
  let entry=entries.at(-1), seen=new Set();
  while (entry && entry.type!=='session') {
    if (seen.has(entry.id)) throw Error('cyclic branch');
    seen.add(entry.id);
    if (entry.type==='model_change') {
      if (typeof entry.provider!=='string' || !entry.provider || typeof entry.modelId!=='string' || !entry.modelId) throw Error('invalid model');
      return [entry.provider,entry.modelId];
    }
    if (entry.parentId===null) break;
    if (typeof entry.parentId!=='string' || !byId.has(entry.parentId)) throw Error('missing parent');
    entry=byId.get(entry.parentId);
  }
  return null;
}
function run(root) {
  const counts=new Map(); let unknown=0, skipped=0;
  function walk(path) {
    let st; try {st=lstatSync(path);} catch {skipped++;return;}
    if (st.isSymbolicLink()) {skipped++;return;}
    if (st.isDirectory()) {let names;try {names=readdirSync(path);} catch {skipped++;return;} for (const n of names) walk(resolve(path,n));return;}
    if (!st.isFile() || !path.endsWith('.jsonl')) return;
    try {
      if (st.size>128*1024*1024 || st.nlink!==1) throw Error('unsafe file');
      const model=sessionModel(readFileSync(path,'utf8'));
      if (!model) {unknown++;return;}
      const key=JSON.stringify(model); counts.set(key,(counts.get(key)||0)+1);
    } catch {skipped++;}
  }
  walk(root);
  return {models:[...counts].map(([key,count])=>({provider:JSON.parse(key)[0],model:JSON.parse(key)[1],count})).sort((a,b)=>a.provider.localeCompare(b.provider)||a.model.localeCompare(b.model)),unknown,skipped};
}
if (process.argv.length!==3 || !process.argv[2].startsWith('/')) {console.error('Usage: inventory.mjs ABSOLUTE_SESSION_DIRECTORY');process.exit(2);}
const root=resolve(process.argv[2]);
if (!lstatSync(root).isDirectory()) {console.error('Session directory must be a real directory');process.exit(1);}
console.log(JSON.stringify(run(root),null,2));
