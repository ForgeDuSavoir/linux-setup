// Single-file updater used only after interactive approval. No network requests.
import { constants, openSync, closeSync, fstatSync, fsyncSync, readFileSync, writeFileSync, lstatSync } from 'node:fs';

export function replaceOne({path, backupPath, activeFile, from, to, SessionManager, beforeAppend = () => {}}) {
  // No symlinks/hardlinks; read through a held FD and reject legacy before Pi opens it.
  const fd=openSync(path,constants.O_RDONLY|constants.O_NOFOLLOW|constants.O_NONBLOCK);
  try {
    const st=fstatSync(fd);
    if(!st.isFile() || st.uid!==process.getuid() || st.nlink!==1 || st.size===0 || st.size>128*1024*1024) return 'unsafe';
    if(activeFile) {
      const current=lstatSync(activeFile);
      if(current.dev===st.dev && current.ino===st.ino) return 'active';
    }
    const bytes=readFileSync(fd), text=bytes.toString('utf8');
    if(!Buffer.from(text).equals(bytes)||!text.endsWith('\n')) return 'invalid';
    const entries=text.slice(0,-1).split('\n').map(JSON.parse);
    if(entries[0]?.type!=='session'||entries[0].version!==3) return 'legacy';
    const byId=new Map();
    for(const e of entries.slice(1)) {
      if(!e || e.type==='session'||typeof e.id!=='string'||!e.id||byId.has(e.id)|| (e.parentId!==null&&!byId.has(e.parentId))) return 'invalid';
      byId.set(e.id,e);
    }
    let e=entries.at(-1), selection=null; const visited=new Set();
    while(e && e.type!=='session') {
      if(visited.has(e.id)) return 'invalid'; visited.add(e.id);
      if(e.type==='model_change') {selection=e;break;}
      if(e.parentId===null) break;
      if(typeof e.parentId!=='string'||!byId.has(e.parentId)) return 'invalid';
      e=byId.get(e.parentId);
    }
    if(!selection) return 'unknown';
    if(selection.provider!==from.provider||selection.modelId!==from.model) return 'unmatched';
    const out=openSync(backupPath,constants.O_WRONLY|constants.O_CREAT|constants.O_EXCL|constants.O_NOFOLLOW,0o600);
    try {writeFileSync(out,bytes);fsyncSync(out);} finally {closeSync(out);}
    const current=lstatSync(path);
    if(!current.isFile()||current.dev!==st.dev||current.ino!==st.ino||current.nlink!==1||!readFileSync(path).equals(bytes)) return 'changed-before-apply';
    beforeAppend(); // durable path-to-backup index before invoking Pi
    const manager=SessionManager.open(path);
    const model=manager.buildSessionContext().model;
    const checked=lstatSync(path);
    if(checked.dev!==st.dev||checked.ino!==st.ino||checked.nlink!==1||!readFileSync(path).equals(bytes)) return 'uncertain';
    if(model?.provider!==from.provider||model?.modelId!==from.model||manager.getLeafId()!==entries.at(-1).id) return 'changed-before-apply';
    manager.appendModelChange(to.provider,to.model);
    const after=readFileSync(path);
    if(!after.subarray(0,bytes.length).equals(bytes)) return 'uncertain';
    const suffix=after.subarray(bytes.length).toString('utf8');
    const extra=suffix.trimEnd().split('\n');
    if(!suffix.endsWith('\n')||extra.length!==1) return 'uncertain';
    const added=JSON.parse(extra[0]);
    if(added.type!=='model_change'||added.provider!==to.provider||added.modelId!==to.model||added.parentId!==entries.at(-1).id) return 'uncertain';
    return 'updated';
  } finally {closeSync(fd);}
}
