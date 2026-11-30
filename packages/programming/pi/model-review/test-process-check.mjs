import assert from 'node:assert/strict';
import { mkdtempSync, mkdirSync, rmSync, symlinkSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { otherPiProcesses } from './process-check.mjs';
const root = mkdtempSync(join(tmpdir(), 'pi-process-check-'));
try {
  const add=(pid,comm,args,exe)=>{const d=join(root,String(pid));mkdirSync(d);writeFileSync(join(d,'comm'),comm+'\n');writeFileSync(join(d,'cmdline'),args.join('\0')+'\0');symlinkSync(exe,join(d,'exe'));};
  add(10,'pi',['pi'],'/usr/bin/node');
  add(11,'node',['node','/usr/lib/node_modules/@earendil-works/pi-coding-agent/dist/bundle/cli.js'],'/usr/bin/node');
  add(12,'bash',['bash','-c','pi'],'/usr/bin/bash');
  add(13,'node',['node','/some/other.js'],'/usr/bin/node');
  mkdirSync(join(root,'14')); // disappeared or inaccessible; must not claim a clean scan
  assert.deepEqual(otherPiProcesses(root,10,13),{matches:[11],unreadable:1});
  console.log('PASS: Pi process heuristics, current-process exclusion, inaccessible process');
} finally { rmSync(root,{recursive:true,force:true}); }
