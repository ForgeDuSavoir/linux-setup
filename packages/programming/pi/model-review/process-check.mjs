import { readdirSync, readFileSync, readlinkSync } from 'node:fs';
import { resolve } from 'node:path';

// Advisory only: processes may appear after the scan, or hide their metadata.
// Return only PIDs, never argument contents or conversation paths.
export function otherPiProcesses(proc = '/proc', ownPid = process.pid, parentPid = process.ppid) {
  const matches = [];
  let unreadable = 0;
  for (const name of readdirSync(proc)) {
    if (!/^\d+$/.test(name)) continue;
    const pid = Number(name);
    if (pid === ownPid || pid === parentPid) continue;
    try {
      const comm = readFileSync(resolve(proc, name, 'comm'), 'utf8').trim();
      const args = readFileSync(resolve(proc, name, 'cmdline')).toString('utf8').split('\0').filter(Boolean);
      let executable = '';
      try { executable = readlinkSync(resolve(proc, name, 'exe')); } catch { /* process may have exited */ }
      const isPiPath = value => /(?:^|\/)pi(?:\.js)?$/.test(value) || /(?:^|\/)pi-coding-agent\/(?:dist\/bundle\/cli\.js|dist\/cli\.js)$/.test(value);
      if (comm === 'pi' || isPiPath(executable) || args.slice(0, 2).some(isPiPath)) matches.push(pid);
    } catch { unreadable++; }
  }
  return { matches: matches.sort((a,b)=>a-b), unreadable };
}
