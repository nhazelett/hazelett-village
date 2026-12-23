"""Exercise the host's checks directly, bypassing the disabled title button."""
import argparse
import json
from pathlib import Path
import subprocess

from play import launch_prefix, ROOT, wait_for
import test_trail
from test_visits import Visits, slot, rename, equipment
from test_lessons import page
from test_story import until


def refused(g,who,why,suffix=''):
    before=len(g.actors('joined_village'))
    log=g.path/f'rejected-{why}.log'
    cmd=[*launch_prefix(),f'127.0.0.1:{test_trail.PORT}?Camper={who}'+suffix,'-game',
         '-NoLiveCoding','-NoSteam','-NoSplash','-NoMessaging','-unattended','-MULTIHOME=127.0.0.1',
         f'-CampTest={g.path.name}','-ProfileProof','-JoinProof','-FORCELOGFLUSH',f'-abslog={log}',
         '-nullrhi','-nosound','-NoZenAutoLaunch','-DDC=CampTest','-DDC-ForceMemoryCache','-ExecCmds=t.MaxFPS 30']
    proc=subprocess.Popen(cmd,cwd=ROOT,creationflags=getattr(subprocess,'CREATE_NO_WINDOW',0))
    try:
        text=wait_for(log,proc,'Finish your own tutorial|Local slot unavailable|Choose a different player',45)
        assert 'TRAIL_SAMPLE' not in text and 'Fatal error:' not in text
        g.agree(0)
        assert before==len(g.actors('joined_village'))
        print('PASS refused',why)
    finally:
        # This deliberately refused connection has no pawn or owned save.
        if proc.poll() is None:proc.terminate()
        proc.wait(timeout=30)


def exercise(paths):
    g=Visits(paths)
    host,guest=g.names
    visitor=g.homes[guest]
    seed=visitor.read_bytes()
    def inject(doc):
        visitor.write_text(json.dumps(doc))
    try:
        # The same game mode creates an actual new character, isolated from both inputs.
        g.homes['Novice']=g.path/'Worlds/camper-novice/world.json'
        g.play(['Novice'],False)
        g.start()
        until(g,day=1,phase='day')
        assert not page(g).ready
        g.stop()
        locked=g.homes['Novice'].read_bytes()
        g.play([host,guest])
        g.launch(1)
        g.agree(0)
        refused(g,'Novice','day-one')
        refused(g,'Missing','unknown-name')
        refused(g,host,'host-alias')
        refused(g,guest,'slot-spoof','?Slot=3')
        assert locked==g.homes['Novice'].read_bytes()
        cases=['unknown-item','unknown-pouch','unknown-pattern','bad-vest','over-cap','unknown-tool','bad-xp','bad-unlock','missing-receipt','future-story']
        if json.loads(seed)['story']['format']==2:
            cases+=['missing-mailbox','bad-claim']
        for reason in cases:
            doc=json.loads(seed)
            personal=doc['players'][slot(1)]
            hunter=doc['story']['hunt']['players'][0]
            if reason=='unknown-item':hunter['bag']['goods'][0]['item']='Imaginary ore'
            if reason=='unknown-pouch':hunter['pouch']={'goods':[dict(item='imaginary_ore',count=1,fine=False,maker='',origin='',mark=0)]}
            if reason=='unknown-pattern':hunter['patterns']=['imaginary_wall']
            if reason=='bad-vest':hunter['vest']=900
            if reason=='over-cap':personal['vitals']['stamina']=9999
            if reason=='unknown-tool':doc['story']['smiths'][0]['heads'][0]['id']='nonexistent'
            if reason=='bad-xp':personal['skills']['building']['xp']=999999
            if reason=='bad-unlock':personal['pending_unlocks']=['made_up']
            if reason=='missing-receipt':doc['story']['progress'][-1]['ending'][0]=0
            if reason=='future-story':doc['story']['format']=99
            if reason=='missing-mailbox':doc['story']['homes']=[]
            if reason=='bad-claim':
                claim=next(s for s in doc['story']['progress'] if s['step']=='claim_home')
                claim['briefing']=[0]*8
            inject(doc)
            raw=visitor.read_bytes()
            refused(g,guest,reason)
            assert visitor.read_bytes()==raw
        visitor.write_bytes(seed)
        g.launch(2)
        g.agree(0)
        refused(g,guest,'duplicate')
        rename(g,2,'Newest')
        g.stop()
        newer=g.home(host)['players'][slot(2)]['profile_revision']
        assert g.home(guest)['players'][slot(1)]['profile_revision']==newer
        visitor.write_bytes(seed)
        g.start()
        g.agree(0)
        equipment(g,{host:g.seeds[host]['story']['hunt']['players'][0]['sword'],guest:'Newest'})
        g.stop()
        assert g.home(guest)['story']['hunt']['players'][0]['sword']=='Newest'
        assert any(e['details']['direction']=='in' and e['details']['source']=='host'
                   for e in g.actors('profile_carried'))
        print('PASS recovered the more recent host copy after an older home file was restored')
    finally:g.stop()
    g.inspect()


if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('world',nargs=2,type=Path)
    exercise(parser.parse_args().world)
