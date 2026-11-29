#!/usr/bin/env python3
"""Native media-project defaults; assisted desktop entries remain Open With choices."""
import argparse,os,tempfile,time
from pathlib import Path
APPS={'filmcraft':('application/x-filmcraft','ai.storyteller.filmcraft.desktop','filmcraft-ai.desktop'),'photocraft':('application/x-photocraft','ai.storyteller.photocraft.desktop','photocraft-ai.desktop')}
def safe(p):
 if not p.is_absolute() or any(x.is_symlink() for x in [p,*p.parents]):raise RuntimeError('unsafe settings path')
 if p.exists() and (not p.is_file() or p.stat().st_uid!=os.getuid()):raise RuntimeError('invalid settings target')
def value(lines,group,key):
 active=False;found=[]
 for line in lines:
  if line.strip().startswith('['):active=line.strip()=='['+group+']'
  elif active and line.split('=',1)[0]==key:found.append(line.rstrip('\r\n').split('=',1)[1])
 if len(found)>1:raise RuntimeError('duplicate MIME entry')
 return found[0] if found else ''
def put(lines,group,key,val):
 active=False;start=None
 for i,line in enumerate(lines):
  if line.strip().startswith('['):
   if active:break
   active=line.strip()=='['+group+']'
   if active:start=i+1
  elif active and line.split('=',1)[0]==key:
   lines[i]=key+'='+val+'\n';return
 else:i=len(lines)
 if start is None:
  if lines and not lines[-1].endswith('\n'):lines[-1]+='\n'
  lines.extend(['\n['+group+']\n',key+'='+val+'\n'])
 else:
  if i and not lines[i-1].endswith('\n'):lines[i-1]+='\n'
  lines.insert(i,key+'='+val+'\n')
def apply(app):
 home=Path.home();config=Path(os.environ.get('XDG_CONFIG_HOME') or home/'.config');data=Path(os.environ.get('XDG_DATA_HOME') or home/'.local/share');state=Path(os.environ.get('XDG_STATE_HOME') or home/'.local/state')
 target=config/'mimeapps.list';safe(target)
 old=target.read_bytes() if target.exists() else b'';lines=old.decode().splitlines(keepends=True)
 paths=[data/'applications',*[Path(x)/'applications' for x in os.environ.get('XDG_DATA_DIRS','/usr/local/share:/usr/share').split(':') if x]]
 if any(not p.is_absolute() for p in paths):raise RuntimeError('absolute XDG data paths required')
 for name in ([app] if app else APPS):
  mime,native,assistant=APPS[name]
  if not any((p/native).is_file() for p in paths):
   if app:raise RuntimeError('native '+name+' desktop entry missing')
   continue
  enabled=[native]+([assistant] if any((p/assistant).is_file() for p in paths) else [])
  put(lines,'Default Applications',mime,native+';')
  extra=[x for x in value(lines,'Added Associations',mime).split(';') if x and x not in enabled]
  put(lines,'Added Associations',mime,';'.join([*enabled,*extra])+';')
  removed=value(lines,'Removed Associations',mime)
  if removed:put(lines,'Removed Associations',mime,';'.join(x for x in removed.split(';') if x and x not in enabled)+';')
 new=''.join(lines).encode()
 if new==old:print('Native project defaults already configured.');return
 base=state/'linux-setup/project-editor-upgrades'
 if not base.is_absolute() or any(x.is_symlink() for x in [base,*base.parents]):raise RuntimeError('unsafe backup path')
 base.mkdir(parents=True,exist_ok=True);backup=Path(tempfile.mkdtemp(prefix=time.strftime('%Y%m%dT%H%M%S-'),dir=base));backup.chmod(0o700)
 if old:(backup/'mimeapps.list').write_bytes(old);(backup/'mimeapps.list').chmod(0o600)
 safe(target)
 if (target.read_bytes() if target.exists() else b'')!=old:raise RuntimeError('settings changed; no overwrite')
 target.parent.mkdir(parents=True,exist_ok=True);fd,tmp=tempfile.mkstemp(prefix='mimeapps.tmp.',dir=target.parent)
 try:
  with os.fdopen(fd,'wb') as f:f.write(new);f.flush();os.fsync(f.fileno());os.fchmod(f.fileno(),0o600)
  os.replace(tmp,target)
 finally:Path(tmp).unlink(missing_ok=True)
 print('Private project association backup:',backup)
 print('Native project defaults configured; assisted launchers retained. No apps/projects/Pi launched.')
if __name__=='__main__':
 p=argparse.ArgumentParser();p.add_argument('--apply',action='store_true');p.add_argument('--app',choices=APPS);a=p.parse_args()
 if a.apply:apply(a.app)
 else:print('Plan: native FilmCraft/PhotoCraft project defaults, assistant as Open With option; use --apply.')
