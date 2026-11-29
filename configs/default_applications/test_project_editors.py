#!/usr/bin/env python3
"""Real XDG/GIO MIME lookup on fake entries, no projects/editor/Pi launches."""
import os,subprocess,tempfile
from pathlib import Path
script=Path(__file__).with_name('configure_project_editors.py')
with tempfile.TemporaryDirectory(prefix='native-project-default-') as d:
 h=Path(d);config=h/'config';config.mkdir();apps=h/'data/applications';apps.mkdir(parents=True)
 env={'HOME':d,'PATH':'/usr/bin:/bin','LC_ALL':'C','LANG':'C','XDG_CURRENT_DESKTOP':'','XDG_CONFIG_HOME':str(config),'XDG_DATA_HOME':str(h/'data'),'XDG_DATA_DIRS':str(h/'data'),'XDG_CACHE_HOME':str(h/'cache'),'XDG_STATE_HOME':str(h/'state'),'XDG_RUNTIME_DIR':str(h/'run'),'DBUS_SESSION_BUS_ADDRESS':'unix:path='+str(h/'no-bus')}
 for name in ['filmcraft','photocraft']:
  for desktop in ['ai.storyteller.'+name+'.desktop',name+'-ai.desktop']:
   (apps/desktop).write_text('[Desktop Entry]\nType=Application\nName='+desktop+'\nExec=/bin/false %f\nMimeType=application/x-'+name+';\n')
 p=config/'mimeapps.list';old=b'# personal comment\n[Default Applications]\napplication/x-filmcraft=filmcraft-ai.desktop\napplication/x-photocraft=photocraft-ai.desktop\nimage/png=my-viewer.desktop\ntext/plain=my-editor.desktop\n\n[Removed Associations]\napplication/x-filmcraft=filmcraft-ai.desktop;other.desktop;\n';p.write_bytes(old)
 desktop_before={x:x.read_bytes() for x in apps.iterdir()}
 subprocess.run(['python3',str(script),'--apply'],env=env,check=True)
 after=p.read_bytes();assert b'# personal comment' in after and b'image/png=my-viewer.desktop' in after and b'text/plain=my-editor.desktop' in after
 for name in ['filmcraft','photocraft']:
  mime='application/x-'+name;native='ai.storyteller.'+name+'.desktop'
  assert subprocess.check_output(['xdg-mime','query','default',mime],env=env,text=True).strip()==native
  result=subprocess.check_output(['gio','mime',mime],env=env,text=True)
  assert result.splitlines()[0].endswith(native),result
  assert name+'-ai.desktop' in result,result
 assert b'application/x-filmcraft=other.desktop;' in after
 for x,data in desktop_before.items():assert x.read_bytes()==data
 subprocess.run(['python3',str(script),'--apply'],env=env,check=True);assert p.read_bytes()==after
 backups=list((h/'state/linux-setup/project-editor-upgrades').iterdir());assert len(backups)==1 and (backups[0]/'mimeapps.list').read_bytes()==old
 p.unlink();protected=h/'protected';protected.write_bytes(old);p.symlink_to(protected)
 assert subprocess.run(['python3',str(script),'--apply'],env=env,capture_output=True).returncode!=0;assert protected.read_bytes()==old
print('Native project defaults + assistant Open With: real XDG/GIO lookups, unrelated entries/comments preserved, no desktop rewrites, backup/idempotence/symlink guards; no editor/Pi/project opened.')
