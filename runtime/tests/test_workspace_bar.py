#!/usr/bin/env python3
"""Workspace bar projection and exact click Lua; no live compositor."""
import json, subprocess
from test_workspace_parity import FIXTURE, client, scenario

OWNER='12345678-1234-1234-1234-123456789abc'
OTHER='aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'

def run(*args, owner=OWNER, active_special=''):
    c=scenario({'op':'run','args':list(args)})
    c['state']['order']=[2,8,1]; c['state']['owners']={'1':owner,'2':owner,'8':OTHER}
    w=c['world']; w['special']=active_special
    names=[f'special:sm-{OTHER}-ai', 'special:session-ai' if owner!= 'neutral' else 'special:sm-'+OWNER+'-ai', 'special:global', 'special:session-notes' if owner=='neutral' else f'special:sm-{owner}-notes']
    for i,name in enumerate(names):
        w['clients'].append({'address':f'0xa{i}','workspace':{'name':name,'id':-90-i}})
    c['raw']=c['state']
    result=json.loads(subprocess.check_output([str(FIXTURE)],input=json.dumps(c),text=True,timeout=5))
    assert result['ok'], result
    return result

for owner,prefix in [(OWNER,f'special:sm-{OWNER}-'),('neutral','special:session-')]:
    r=run('bar-snapshot',owner=owner,active_special=prefix+'notes')
    assert r['output']=={'active_workspace_id':1,'special_visible':True,'workspaces':[{'id':2},{'id':1}],'scratchpads':[{'slot':2,'active':True}]}
    assert not r['codes']
    r=run('bar-snapshot',owner=owner)
    assert not r['output']['scratchpads'][0]['active'] and not r['output']['special_visible']
    assert not run('bar-focus','1','8',owner=owner)['codes']
    for args in [('bar-scratchpad','1','2'),('bar-focus','1','2'),('bar-focus','1','1')]:
        code=run(*args,owner=owner)['codes'][0][1]
        for current,count,expected in [(1,1,True),(2,1,False),(1,0,True)]:
            wanted=[] if current!=1 else (['toggle:'+prefix[8:]+'notes'] if count else []) if args[0]=='bar-scratchpad' else ['toggle:global']+(['focus:2'] if args[-1]=='2' else [])
            lua=f'''local log={{}}
hl={{get_active_workspace=function()return {{id={current}}} end,get_monitors=function()return {{{{}}}} end,
get_workspace=function(id)assert(id==2 or id==1 or id=={json.dumps(prefix+'notes')});return {{id=-93}} end,
get_active_special_workspace=function()return {{id=-92,name='special:global'}} end,
get_workspace_windows=function(id)assert(id==-93);return {'{{}}' if count else '{}'} end,
dispatch=function(s) log[#log+1]=s end,
dsp={{focus=function(s)return 'focus:'..s.workspace end, workspace={{toggle_special=function(s)return 'toggle:'..s end}}}}}}
local ok=pcall(function()
{code}
end)
assert(ok=={str(expected).lower()});assert(table.concat(log,',')=={json.dumps(','.join(wanted))})
'''
            subprocess.run(['lua','-'],input=lua,text=True,check=True)
print('Workspace bar: slot 2 only, scoped isolation, ordering/highlight, current and stale clicks, empty and cross-owner guards.')
