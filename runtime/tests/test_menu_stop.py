#!/usr/bin/env python3
"""Actual desktop CLI with private core/native doubles and exact Lua close guards."""
import json, subprocess, tempfile, time, fcntl
from pathlib import Path
from test_desktop_parity import Environment, cases, BIN

FAKE = r'''#!/usr/bin/python3
import json,os,sys,subprocess
from pathlib import Path
sys.path.insert(0, TESTS)
from desktop_fixture import cli
h=Path(os.environ['HOME']); p=h/'world'; w=json.loads(p.read_text()); a=sys.argv[1:]
if a[0]=='eval' and 'Window changed' in a[1]:
    rows=w['clients']; objs={}
    for c in rows:
        if c.get('pid'):objs['address:'+c['address']]=c
    def lua(v):
        if isinstance(v,str):return json.dumps(v,ensure_ascii=False)
        if isinstance(v,dict):return '{'+','.join('['+lua(k)+']='+lua(x) for k,x in v.items())+'}'
        return str(v).lower()
    for obj in objs.values():obj['mapped']=True
    if w.get('native_race'):
        next(iter(objs.values()))['workspace']={'id':8,'name':'8'}
    code='local objs='+lua(objs)+"\nhl={get_monitors=function() return {{}} end,get_window=function(s) return objs[s] end, dispatch=function(s) print(s.window) end,dsp={window={close=function(s) return s end}}}\n"+a[1]
    r=subprocess.run(['/usr/bin/lua','-'],input=code,text=True,capture_output=True)
    if r.returncode: print('error: '+r.stderr);sys.exit(1)
    (h/'requests').write_text(r.stdout)
    if not w.get('hold'):
        w['clients']=[c for c in rows if 'address:'+c.get('address','') not in r.stdout.splitlines()]
        if w.get('new_window'):w['clients'].append({'address':'0xff','pid':56,'workspace':{'id':3,'name':'3'}})
        p.write_text(json.dumps(w))
    print('ok')
else:
    sys.argv=[sys.argv[0],*[x for x in a if x!='-j']];cli('native')
'''.replace('TESTS',repr(str(Path(__file__).resolve().parent)))

def client(address, ws, name):
    return {'address':address,'pid':123,'workspace':{'id':ws,'name':name}}
for mode in ['empty','occupied','changed','native-race','new-window','last','pending']:
    data=cases()['start_neutral']
    if mode!='empty':data['world']['clients'] += [client('0xaa',3,'3'),client('0xbb',-9,'special:sm-B-ai')]
    if mode=='last':data['world']['sessions']=['B']
    with tempfile.TemporaryDirectory(prefix='menu-stop-') as tmp:
        e=Environment(tmp,data); e.env.update({f'XDG_{key}':str(e.root/key.lower()) for key in ('STATE_HOME','DATA_HOME','CACHE_HOME','CONFIG_HOME','DATA_DIRS')})
        (e.root/'bin/hyprctl').write_text(FAKE)
        def run(*a):return subprocess.run([str(BIN),*a],env=e.env,capture_output=True,text=True,timeout=15)
        r=run('menu-stop','B'); requests=e.root/'requests'; assert not requests.exists()
        if mode=='last':assert r.returncode!=0 and 'last open session' in r.stderr;continue
        assert r.returncode==0,r.stderr
        reply=json.loads(r.stdout)
        if mode=='empty':assert reply['stopped_session_id']=='B';continue
        assert reply['count']==2 and reply['id']=='B'
        assert run('stop','B').returncode!=0 and not requests.exists()
        w=json.loads(e.file.read_text())
        if mode=='changed':w['clients'].append(client('0xcc',3,'3'))
        else:w.update(native_race=mode=='native-race',new_window=mode=='new-window',hold=mode=='pending')
        e.file.write_text(json.dumps(w));args=[str(BIN),'menu-stop','B',reply['confirmation']]
        if mode=='pending':
            with subprocess.Popen(args,env=e.env,stderr=subprocess.PIPE,text=True) as p:
                deadline=time.monotonic()+4
                while not requests.exists():assert p.poll() is None and time.monotonic()<deadline;time.sleep(.01)
                with (e.directory/'workspace-columns.lock').open('r+b') as lock:
                    while True:
                        try:fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB);break
                        except BlockingIOError:assert time.monotonic()<deadline;time.sleep(.01)
                    assert p.poll() is None
                _,err=p.communicate(timeout=13);assert p.returncode!=0 and 'left open' in err,err
        else:
            r=run(*args[1:]);assert (r.returncode==0)==(mode=='occupied'),r.stderr
        final=json.loads(e.file.read_text());assert ('B' not in final['sessions'])==(mode=='occupied')
        if mode in ('changed','native-race'):assert not requests.exists()
        else:assert requests.read_text().splitlines()==['address:0xaa','address:0xbb']
        assert any(c.get('address')=='legacy' for c in final['clients'])
print('Menu stop: empty/confirmation, scoped windows, race guards, new/pending windows, last-session protection and free lock passed.')
