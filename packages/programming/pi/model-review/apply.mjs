#!/usr/bin/env node
import { spawnSync } from 'node:child_process';
import { closeSync, constants, fsyncSync, lstatSync, mkdirSync, mkdtempSync, openSync, readFileSync, readdirSync, realpathSync, renameSync, rmSync, writeFileSync } from 'node:fs';
import { homedir } from 'node:os';
import { dirname, isAbsolute, join, resolve } from 'node:path';
import { createInterface } from 'node:readline/promises';
import { fileURLToPath } from 'node:url';
import { otherPiProcesses } from './process-check.mjs';
import { replaceOne } from './update-one.mjs';

const sdk = '/usr/lib/node_modules/@earendil-works/pi-coding-agent/dist/core/session-manager.js';
const id = value => typeof value === 'string' && /^[!-~]{1,200}$/.test(value);
const model = (provider, model) => {
  if (!id(provider) || !id(model)) throw Error('Invalid provider or model ID');
  return {provider, model};
};
const syncDir = dir => { const fd = openSync(dir, constants.O_DIRECTORY | constants.O_RDONLY); try { fsyncSync(fd); } finally { closeSync(fd); } };
function writePrivate(path, data) {
  const fd = openSync(path, 'wx', 0o600);
  try { writeFileSync(fd, data); fsyncSync(fd); } finally { closeSync(fd); }
}
function ownedDirectory(path) {
  const info = lstatSync(path);
  if (!info.isDirectory() || info.uid !== process.getuid() || info.mode & 0o022 || realpathSync(path) !== path) throw Error('Unsafe directory');
}
function backupRoot() {
  const state = process.env.XDG_STATE_HOME || join(homedir(), '.local/state');
  if (!isAbsolute(state)) throw Error('State directory must be absolute');
  const base = resolve(state, 'linux-setup/pi-model-review');
  mkdirSync(base, {recursive:true, mode:0o700});
  ownedDirectory(base);
  return base;
}
export function targetListed(stdout, to) {
  const lines = stdout.split('\n');
  const header = lines.findIndex(line => /^provider\s+model\s+context\s+max-out\s+thinking\s+images\s*$/.test(line));
  return header >= 0 && lines.slice(header+1).some(line => {
    const cells = line.trim().split(/\s+/);
    return cells.length === 6 && cells[0] === to.provider && cells[1] === to.model;
  });
}
function verifyTarget(to, agentDir) {
  const res = spawnSync('pi', ['--agent-dir',agentDir,'--no-extensions','--no-skills','--list-models'], {cwd:homedir(), encoding:'utf8', timeout:25000, maxBuffer:8*1024*1024});
  if (res.status !== 0 || !targetListed(res.stdout, to)) throw Error('Target not verified in Pi’s available model list (extensions disabled); no changes made');
}
// Dependencies can be substituted by the isolated test without running Pi or touching /proc.
export async function applyApproved({root, activeFile, from, to, base, SessionManager, scan, confirm}) {
  ownedDirectory(root);
  const tasks = [];
  let skipped = 0;
  function walk(dir) {
    ownedDirectory(dir);
    for (const ent of readdirSync(dir,{withFileTypes:true}).sort((a,b)=>a.name.localeCompare(b.name))) {
      const path = join(dir,ent.name);
      if (ent.isDirectory()) walk(path);
      else if (ent.isFile() && ent.name.endsWith('.jsonl')) tasks.push(path);
      else if (ent.isSymbolicLink()) skipped++;
    }
  }
  walk(root);
  if (!await confirm(`Apply ${from.provider}/${from.model} -> ${to.provider}/${to.model} in the selected directory? Confirm all other Pi instances are closed.`)) return {cancelled:true};
  const observed = scan();
  if ((observed.matches.length || observed.unreadable) && !await confirm(`Advisory scan: ${observed.matches.length} likely Pi process(es), ${observed.unreadable} unverified. Proceed despite the warning?`)) return {cancelled:true};
  const allowed = new Set(observed.matches);
  const summary = {skipped, updated:0};
  const backup = mkdtempSync(join(base,'sessions-'));
  const fd = openSync(join(backup,'journal.jsonl'),'wx',0o600);
  const record = event => { writeFileSync(fd,JSON.stringify(event)+'\n'); fsyncSync(fd); };
  try {
    record({from,to});
    syncDir(backup); syncDir(base);
    for (const [i,path] of tasks.entries()) {
      let result;
      if (path === activeFile) result = 'active';
      else {
        const latest = scan();
        if (latest.matches.some(pid=>!allowed.has(pid))) { summary.interrupted='new likely Pi instance'; break; }
        const name = `${i}.jsonl`;
        try {
          result = replaceOne({path,backupPath:join(backup,name),activeFile,from,to,SessionManager,
            beforeAppend:()=>{syncDir(backup);record({state:'prepared',path,backup:name});}});
        } catch { result = 'error'; }
        if (result !== 'unmatched') record({state:result,path});
      }
      summary[result]=(summary[result] || 0)+1;
      if (['error','uncertain','changed-before-apply'].includes(result)) { summary.interrupted=result; break; }
    }
    record({summary});
  } finally { closeSync(fd); }
  return {...summary,backup};
}

export async function setDefault(agentDir, to, confirm) {
  ownedDirectory(agentDir);
  const path = join(agentDir,'settings.json');
  let original = null, originalStat;
  try {
    const st = lstatSync(path);
    if (!st.isFile() || st.nlink!==1 || st.uid!==process.getuid() || st.size>4*1024*1024) throw Error('Unsafe Pi settings file');
    original = readFileSync(path);
    originalStat = st;
  } catch(e) { if (e.code!=='ENOENT') throw e; }
  const settings = original ? JSON.parse(original.toString('utf8')) : {};
  if (!settings || typeof settings !== 'object' || Array.isArray(settings)) throw Error('Invalid Pi settings');
  if (settings.defaultProvider===to.provider && settings.defaultModel===to.model) return {unchanged:true};
  if (!await confirm(`Set the global default for new conversations to ${to.provider}/${to.model}?`)) return {cancelled:true};
  const backup = mkdtempSync(join(backupRoot(),'settings-'));
  writePrivate(join(backup, original ? 'settings.json' : 'previously-absent'), original || '');
  syncDir(backup); syncDir(dirname(backup));
  const tmp = mkdtempSync(join(agentDir,'.pi-model-default-'));
  try {
    const staged = join(tmp,'settings.json');
    writePrivate(staged,JSON.stringify({...settings,defaultProvider:to.provider,defaultModel:to.model},null,2)+'\n');
    let current = null;
    try {
      const st=lstatSync(path);
      if (!originalStat || !st.isFile() || st.nlink!==1 || st.uid!==process.getuid() || st.ino!==originalStat.ino || st.dev!==originalStat.dev) throw Error('Settings changed');
      current=readFileSync(path);
    }
    catch(e) { if (e.code!=='ENOENT') throw e; }
    if (original ? !current?.equals(original) : current) throw Error('Settings changed; no retry');
    renameSync(staged,path); syncDir(agentDir);
  } finally { rmSync(tmp,{recursive:true,force:true}); }
  return {updated:true,backup};
}
async function main(args) {
  const [action,...params] = args;
  if (!(action==='replace' && params.length===5 || action==='default' && params.length===2)) throw Error('Usage: apply.mjs replace ABS_SESSION_DIR OLD_PROVIDER OLD_MODEL NEW_PROVIDER NEW_MODEL | default PROVIDER MODEL');
  if (!process.stdin.isTTY || !process.stderr.isTTY) throw Error('Run from an interactive terminal, not via the agent’s tool');
  const agentDir = process.env.PI_CODING_AGENT_DIR || join(homedir(),'.pi/agent');
  if (!isAbsolute(agentDir)) throw Error('Pi agent directory must be absolute');
  const to = model(...params.slice(-2));
  const rl = createInterface({input:process.stdin,output:process.stderr});
  const confirm = async prompt => (await rl.question(`${prompt} [y/N] `)).trim().toLowerCase()==='y';
  try {
    verifyTarget(to,resolve(agentDir));
    let result;
    if (action==='default') result = await setDefault(resolve(agentDir),to,confirm);
    else {
      const [root, ...ids] = params;
      const from = model(...ids.slice(0,2));
      if (!isAbsolute(root) || from.provider===to.provider && from.model===to.model) throw Error('Require an absolute session directory and distinct source and target');
      const activeFile = process.env.PI_SESSION_FILE || null;
      if ((process.env.PI_CODING_AGENT || process.env.PI_SESSION_ID || activeFile) && !isAbsolute(activeFile || '')) throw Error('Cannot identify the invoking Pi session');
      const {SessionManager,CURRENT_SESSION_VERSION} = await import(sdk);
      if (CURRENT_SESSION_VERSION !== 3) throw Error('Unsupported installed Pi session format');
      result = await applyApproved({root:resolve(root),activeFile,from,to,base:backupRoot(),SessionManager,scan:otherPiProcesses,confirm});
    }
    console.log(JSON.stringify(result,null,2));
    if (result.cancelled || result.interrupted) process.exitCode=1;
  } finally { rl.close(); }
}
if (process.argv[1] && resolve(process.argv[1])===fileURLToPath(import.meta.url)) {
  main(process.argv.slice(2)).catch(error=>{ console.error(error.message); process.exitCode=1; });
}
