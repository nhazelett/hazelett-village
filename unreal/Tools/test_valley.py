"""Exercise outdoor tools, regrowth, ownership and gardening in packaged UE.

Only takes copies of test_solo's isolated profiles. No production saves.
"""
import argparse
import csv
import json
import math
from pathlib import Path
import time
from typing import NamedTuple

from test_farm import farm, sync, SOW, WATER, PULL, PICK
from test_visits import Visits, slot


class Site(NamedTuple):
    id:str
    kind:str
    variant:int
    x:float
    y:float
    z:float
    width:float
    size:float
    hits:int


class Status(NamedTuple):
    opened:int
    damage:int
    notch:int
    cut:int
    solid:int
    showing:int
    wood:int
    stone:int
    changed:int
    nearest:str
    locked:str


def key(g,seat,name):
    g.do(seat,f'key {name} down')
    g.do(seat,f'key {name} up')


def sample(g,seat,site):
    serial=g.send(seat,'grove '+site.id)
    g.wait(seat)
    key=f'GROVE_SAMPLE {seat} {serial} '
    for row in reversed(g.children[seat][1].read_text(errors='replace').splitlines()):
        if key in row:
            parts=row.split(key)[1].split()
            return Status(*map(int,parts[:9]),*parts[9:])
    raise AssertionError(key)


def expect(g,site,damage,check=True,timeout=16):
    deadline=time.monotonic()+timeout
    while True:
        states=[sample(g,i,site) for i in g.children]
        if all(s.opened and s.damage==damage and s[6:9]==states[0][6:9] for s in states):
            if check and site.kind in ('pine','boulder'):
                assert all(bool(s.solid)==(damage>=0) and bool(s.cut)==(damage<0) for s in states),(site,states)
            return states[0]
        assert time.monotonic()<deadline,(site,damage,states)
        time.sleep(.06)


def start(g):
    g.start()
    for seat in g.children:
        g.do(seat,'sample',lambda s:s.peers==(1<<g.count)-1 and not s.woods and s.ground)
    assert all('VALLEY ready' in item[1].read_text(errors='replace') for item in g.children.values())


def survey(g):
    g.do(1,'survey')
    with (g.path/'grove.csv').open() as stream:
        sites=[Site(i,k,int(v),*map(float,(x,y,z,w,s)),int(h)) for i,k,v,x,y,z,w,s,h in csv.reader(stream)]
    assert len(set(s.id for s in sites))==len(sites)
    kinds=[s.kind for s in sites]
    assert {s.variant for s in sites if s.kind=='pine'}==set(range(8))
    assert {s.variant for s in sites if s.kind=='boulder'}=={0,1,4}
    print('SURVEY',*(f'{k}={kinds.count(k)}' for k in sorted(set(kinds))),flush=True)
    return sites


def choose(sites,kind,variant=None,centre=(4600,3700),low=3600,high=8700):
    # Find a representative, accessible resource, clear of other obstacles.
    for s in sorted(sites,key=lambda a:math.hypot(centre[0]-a.x,centre[1]-a.y)):
        if s.kind!=kind or (variant is not None and s.variant!=variant):continue
        if not low<max(abs(s.x),abs(s.y))<high:continue
        if any(other!=s and math.hypot(other.x-s.x,other.y-s.y)<510+other.width for other in sites):continue
        return s
    raise AssertionError((kind,variant))


def spawn(site,r=175,angle=180):
    a=math.radians(angle)
    return site.x+r*math.cos(a),site.y+r*math.sin(a),site.z+158,angle+180


def position(g,places,seconds=None,days=0):
    # Move only the test copy and only while all processes are closed.
    # The height starts above the ground so UE settles its own capsule.
    assert not g.children and 'Tests' in g.save.parts
    data=json.loads(g.save.read_bytes())
    for seat,(x,y,z,heading) in places.items():
        data['players'][slot(seat)].update(position=[y/100,z/100,-x/100],yaw=-math.radians(heading),area='village')
    if seconds is not None:
        assert seconds>data['gathering']['play_seconds']
        data['gathering']['play_seconds']=seconds
    if days:
        data['story']['farm']['freeStart']-=days*600
    g.save.write_text(json.dumps(data))


def hit(g,seat,site,button='E'):
    view=sample(g,seat,site)
    assert view.nearest==site.id,(site,seat,view,g.wait(seat))
    g.shot(seat)
    key(g,seat,button)
    state=expect(g,site,-1)
    g.shot(seat)
    verb={'pine':'tree_felled','boulder':'rock_mined'}.get(site.kind,'item_picked_up')
    e=[e for e in g.actors(verb) if e['target']==site.id]
    assert len(e)==1 and e[0]['actor']==slot(seat),e
    delta=state.wood-view.wood if site.kind in ('pine','fallen_stick') else state.stone-view.stone
    assert delta==e[0]['details']['amount'] and delta>0,(view,state,e)
    print('PASS',g.count,site.kind,site.variant,button,'gave',delta,'once, clients agree on stock and collision',flush=True)
    return state


def place(g,seat):
    before=farm(g,seat)
    key(g,seat,'Z')
    key(g,seat,'F')
    after=sync(g,lambda f:len(f.plots)==len(before.plots)+1)
    found=after.plots[max(after.plots)]
    assert found.owner==seat and found.side==2,found
    return found.id


def sow(g,seat,bed):
    g.shot(seat)
    assert farm(g,seat).action==SOW,farm(g,seat)
    key(g,seat,'E')
    sync(g,lambda f:f.plots[bed].plants>0)
    assert farm(g,seat).action==WATER
    time.sleep(.2)
    key(g,seat,'E')
    sync(g,lambda f:f.plots[bed].wet)
    if seat<=g.render:
        time.sleep(.52)
    g.shot(seat)
    if seat<=g.render:
        g.do(seat,'key M down')
        time.sleep(.25)
        g.shot(seat)
        g.do(seat,'key M up')


def check(worlds,render):
    g=Visits(worlds,render)
    who=min(len(worlds),2)
    try:
        start(g)
        sites=survey(g)
        oak=choose(sites,'pine',3)
        rock=choose(sites,'boulder',centre=(6100,1800))
        near=next(s for s in sites if s.id=='bush-6')
        loose=next(s for s in sites if s.kind=='fallen_stick')
        g.stop()
        # A freshly cleared spot should take a bed. Approach from a 2x2
        # preview's diagonal so the centre is over the cut.
        position(g,{who:spawn(oak,oak.width+149,180)})
        start(g)
        expect(g,oak,0)
        if g.count>1:
            g.do(1,'gather '+oak.id)
            time.sleep(.55)
            expect(g,oak,0)
        g.do(who,'gather '+oak.id)
        saved=expect(g,oak,1)
        assert saved.notch and all(sample(g,i,oak).notch==saved.notch for i in g.children)
        g.stop()
        start(g)
        assert expect(g,oak,1).notch==saved.notch
        print('PASS remote request refused, direction of cut and standing trunk survived a cold load')
        hit(g,who,oak)
        g.stop()
        position(g,{who:spawn(rock,rock.width+140)})
        start(g)
        expect(g,oak,-1)
        expect(g,rock,0)
        hit(g,who,rock,'Click')
        g.stop()
        position(g,{who:spawn(loose,107)})
        start(g)
        if who<=render:assert sample(g,who,loose).showing
        # A trail patch has several items. Use whichever is closest to the boots.
        nearest=sample(g,who,loose).nearest
        loose=next(p for p in sites if p.id==nearest)
        assert loose.kind in ('fallen_stick','loose_stone')
        hit(g,who,loose)
        g.stop()
        position(g,{who:spawn(near,149)})
        start(g)
        assert farm(g,who).action==PICK
        key(g,who,'E')
        sync(g)
        time.sleep(.3)
        assert farm(g,who).action!=PICK and len(g.actors('bush_picked'))==1
        print('PASS trail bush yielded berries once for the whole group')
        g.stop()
        position(g,{who:(*spawn(oak,130,221.7)[:3],0.)})
        start(g)
        assert len(g.actors('bush_picked'))==1
        bed=place(g,who)
        b=farm(g,who).plots[bed]
        assert math.hypot(oak.x-b.x,oak.y-b.y)<27,(oak,b)
        await_growth=g.checkpoint()['gathering']['sites']
        for item in [oak,rock,loose]:assert item.id in await_growth
        for item,verb,period in [(oak,'tree_felled',1200),(rock,'rock_mined',1200),(loose,'item_picked_up',600)]:
            stamp=next(e['details']['play_seconds'] for e in g.actors(verb) if e['target']==item.id)
            assert abs(await_growth[item.id]['regrow_at']-stamp-period)<.01
        sow(g,who,bed)
        g.stop()
        due=max(await_growth[s.id]['regrow_at'] for s in (oak,rock,loose))
        position(g,{1:spawn(rock,0)} if who!=1 else {},seconds=due+2,days=1)
        start(g)
        expect(g,loose,0)
        expect(g,oak,-1)
        if who!=1:
            expect(g,rock,-1)
            g.do(1,'walk .86 0')
        expect(g,rock,0)
        sync(g,lambda f:f.plots[bed].amount>0)
        assert farm(g,who).action==PULL
        g.shot(who)
        key(g,who,'E')
        sync(g,lambda f:f.plots[bed].plants==0)
        expect(g,oak,-1)
        time.sleep(.25)
        g.do(who,'packbed')
        sync(g,lambda f:bed not in f.plots)
        g.do(who,'walk .94 180')
        expect(g,oak,0)
        print('PASS due clock in isolated copy, occupied sites delayed, harvest and packing cleared the spot for regrowth')
        for s in (loose,rock,oak):
            assert len([e for e in g.actors('resource_regrown') if e['target']==s.id])==1
        before=g.checkpoint()
        g.stop()
        start(g)
        for s in (loose,rock,oak):expect(g,s,0)
        after=g.checkpoint()
        assert before['gathering']['stockpile']==after['gathering']['stockpile']
        assert all(s.id not in after['gathering']['sites'] for s in (loose,rock,oak))
        if who!=1:
            name=g.names[who-1]
            assert g.home(name)['story']['farm']['beds']==g.seeds[name]['story']['farm']['beds']
            assert g.home(name)['gathering']==g.seeds[name]['gathering']
        print('PASS',g.count,'restored standing oak and boulder with collision on every client, host changes stayed on host')
    finally:
        g.stop()
    g.inspect()


if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('--world',action='append',type=Path,required=True)
    parser.add_argument('--render',type=int,default=0,choices=(0,1,2))
    args=parser.parse_args()
    check(args.world,args.render)
