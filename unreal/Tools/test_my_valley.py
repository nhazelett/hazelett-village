"""Use the personal valley preview from the real title with isolated story saves.

Pass one --world per completed test_solo camper. The packaged game reads two
distinct numeric test folders. Neither side points at a player's actual save.
"""
import argparse
import json
from pathlib import Path
import subprocess
import time

from play import launch_prefix, ROOT, wait_for
import test_trail
from test_lessons import page
from test_solo import standalone
from test_thorns import Battle
from test_visits import Visits, equipment, rename, slot


class Preview(Visits):
    def __init__(self,source,render):
        while str(time.time_ns()//1_000_000)==source.path.name:
            time.sleep(.001)
        Battle.__init__(self,len(source.names),render,story=False)
        assert self.path!=source.path and self.path.parent==source.path.parent
        self.source=source
        self.names=source.names
        self.homes={n:self.path/f'Worlds/camper-{n.lower()}/world.json' for n in self.names}
        self.seeds=source.seeds
        self.originals={p:p.read_bytes() for p in source.homes.values()}
        self.play(self.names)

    def destination(self,seat):
        flags=['-ProfileProof','-JoinProof',f'-ValleyFrom={self.source.path.name}',
               f'-CampSeat={seat}',f'-CampPlayer={self.current[seat-1]}']
        if seat>1:flags.append(f'-port={test_trail.PORT}')
        if not self.host:flags.append('-PreviewSolo')
        return flags,self.host and seat==1


def locked(g,name,reason):
    log=g.path/f'locked-{reason}.log'
    cmd=[*launch_prefix(),'-game','-unattended','-nullrhi','-nosound','-NoSplash','-NoSteam',
         '-NoLiveCoding','-NoMessaging','-NoZenAutoLaunch','-DDC=CampTest','-DDC-ForceMemoryCache',
         '-ExecCmds=t.MaxFPS 30','-MULTIHOME=127.0.0.1',f'-abslog={log}','-FORCELOGFLUSH',
         f'-CampTest={g.path.name}',f'-ValleyFrom={g.source.path.name}',
         '-ProfileProof','-JoinProof','-CampSeat=1',f'-CampPlayer={name}','-PreviewSolo']
    proc=subprocess.Popen(cmd,cwd=ROOT,creationflags=getattr(subprocess,'CREATE_NO_WINDOW',0))
    try:
        out=wait_for(log,proc,'MY_VALLEY locked',50)
        assert 'CAMP_PLAY ready' not in out
        assert not any('listening on port' in line and 'LogTrace:' not in line for line in out.splitlines())
    finally:
        # This instance has only a title screen. It has no pawn or active save.
        if proc.poll() is None:proc.terminate()
        proc.wait(timeout=35)
    print('PASS locked',reason)


def refusals(g):
    # Selecting a name, even an eligible one in the same list, must not copy it.
    bad='Unfinished'
    unready=g.source.path/'Worlds/camper-unfinished/world.json'
    unready.parent.mkdir()
    locked(g,bad,'missing')
    for why in ('not-finished','missing-card','future-story','different-owner','missing-level'):
        doc=g.source.home(g.names[0])
        doc['players'][slot(1)]['name']=bad
        if why=='not-finished':doc['story']['finished']=False
        if why=='missing-card':doc['story']['progress'][-1]['ending'][0]=0
        if why=='future-story':doc['story']['format']=999
        if why=='missing-level':doc['players'][slot(1)]['skills']['building']['xp']=999999
        if why=='different-owner':doc['players'][slot(1)]['name']='Elsewhere'
        raw=json.dumps(doc).encode()
        unready.write_bytes(raw)
        locked(g,bad,why)
        assert unready.read_bytes()==raw
        assert not list(g.path.rglob('world.json'))


def inspect(paths,render,negative):
    source=Visits(paths)
    g=Preview(source,render)
    host,guest=g.names[:2]
    swords={n:source.home(n)['story']['hunt']['players'][0]['sword'] for n in g.names}
    try:
        if negative:refusals(g)
        g.play([host],False)
        g.start()
        assert page(g).ready and 'CAMP_MENU ready' in g.logs[-1].read_text(errors='replace')
        equipment(g,swords)
        assert not any(g.homes[n].exists() for n in g.names[1:])
        assert len(g.actors('preview_created'))==1
        g.shot(1)
        rename(g,1,'Hillside')
        swords[host]='Hillside'
        g.stop()
        standalone(g.logs[-1].read_text(errors='replace'))
        assert g.home(host)['story']['lots']==source.home(host)['story']['lots']
        assert g.home(host)['story']['farm']['beds']==source.home(host)['story']['farm']['beds']
        print('PASS one selected village copied, original buildings and beds, valley open without a listener')

        g.play(g.names)
        g.start()
        g.agree(0)
        for seat in g.children:
            assert page(g,seat).ready
            g.shot(seat)
        equipment(g,swords)
        rename(g,2,'Meadow')
        swords[guest]='Meadow'
        g.stop()
        assert len(g.actors('joined_village'))==len(paths)-1
        assert not any(e['details']['stake'] for e in g.actors('joined_village'))
        print('PASS',len(paths),'personal previews on one host, separate profiles and equipment, no land claim')

        g.play([guest],False)
        g.start()
        equipment(g,swords)
        g.stop()
        standalone(g.logs[-1].read_text(errors='replace'))
        g.play(g.names)
        g.start()
        g.agree(0)
        equipment(g,swords)
        g.stop()
        print('PASS visit changes followed the guest home and both new sword names survived a full restart')
        for path in g.homes.values():
            entries=(path.parent/'events.jsonl').read_bytes().splitlines()
            created=[e for e in map(json.loads,entries) if e['verb']=='preview_created']
            assert len(created)==1 and created[0]['v']==1 and created[0]['actor']=='world'
            assert created[0]['details']=={} and created[0]['game_day']==6
        if negative:
            # Do not replace an existing preview with a fresh import, even if
            # the source is healthy and the preview needs a newer version.
            existing=g.homes[host]
            newer=g.home(host)
            newer['story']['format']=999
            raw=json.dumps(newer).encode()
            existing.write_bytes(raw)
            locked(g,host,'newer-preview')
            assert existing.read_bytes()==raw
    finally:
        g.stop()
    g.inspect()
    source.inspect()
    print('PASS original story snapshots unchanged in both source folders')


if __name__=='__main__':
    p=argparse.ArgumentParser()
    p.add_argument('--world',action='append',type=Path,required=True)
    p.add_argument('--render',type=int,choices=(0,1,2),default=0)
    p.add_argument('--negative',action='store_true')
    a=p.parse_args()
    assert 2<=len(a.world)<=8
    inspect(a.world,a.render,a.negative)
