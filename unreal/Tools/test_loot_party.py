"""Two finished villages on one Deep Wood trip, each with their own loot.

Both paths are world.json files as test_visits wants them:
Tests/<number>/Worlds/camper-<name>/world.json. The first one hosts. The
originals are only read. The game's own pilot plays both campers.
"""
import argparse
import json
from pathlib import Path
import time

from test_deep import GATE
from test_projects import BOARD, PLANS, seen
from test_visits import Visits, slot

SEED=20261
# What the guest brings along. All of it has to come home again.
OWNED=dict(vest=1,patterns=['briar'],luck=[dict(roll='test_party_marker',misses=2)])
KEPT=('vest','patterns','luck','pouch')


def hunter(world,seat):
    return world['story']['hunt']['players'][seat-1]


def counts(archer):
    held={}
    for row in archer['pouch']['goods']:held[row['item']]=held.get(row['item'],0)+row['count']
    return held


def luck(archer):
    return {row['roll']:row['misses'] for row in archer['luck']}


def lines(g,seat,mark):
    log=g.children[seat][1]
    text=log.read_text(errors='replace') if log.exists() else ''
    return [row.split(mark+' ',1)[1] for row in text.splitlines() if mark+' ' in row]


def place(g,spots):
    """Set saved positions while every window is closed."""
    world=json.loads(g.save.read_bytes())
    for seat,(area,x,y,yaw) in spots.items():
        world['players'][slot(seat)].update(area=area,position=[y/100,.93,-x/100],yaw=yaw)
    g.save.write_text(json.dumps(world))


def finish(g,limit):
    """Both pilots walk home and close their own window."""
    end=time.monotonic()+limit
    told={1:0,2:0}
    home=set()
    while len(home)<2:
        for seat in (1,2):
            steps=lines(g,seat,'DEEP_STEP')
            for line in steps[told[seat]:]:print(f'    seat {seat}',line,flush=True)
            told[seat]=len(steps)
            if any('home' in s for s in steps):home.add(seat)
        assert time.monotonic()<end,[lines(g,s,'DEEP_SAMPLE')[-1:] for s in (1,2)]
        if g.children[1][0].poll() is not None and len(home)<2:break
        time.sleep(.3)
    host=g.children[1][0]
    host.wait(timeout=40)
    assert host.returncode==0,g.children[1][1]
    g.children.pop(1)
    guest=g.children.pop(2)[0]
    try:guest.wait(timeout=15)
    except Exception:
        # The host closed first, so this window is back at the title screen.
        guest.terminate()
        guest.wait(timeout=20)
    return home


def check(paths,limit):
    g=Visits(paths)
    host,guest=g.names
    try:
        seed=g.home(guest)
        hunter(seed,1).update(OWNED)
        hunter(seed,1).setdefault('pouch',dict(goods=[]))
        g.homes[guest].write_text(json.dumps(seed))
        # One quiet visit gives the guest a saved seat in the host's village.
        g.start()
        g.agree(0)
        g.stop()
        x,y=GATE
        place(g,{1:('whisperwood',x-1100,y+150,0),2:('whisperwood',x-900,y,0)})
        before={1:counts(hunter(g.home(host),1)),2:counts(hunter(g.home(guest),1))}
        marks={v:len(seen(g,v)) for v in ('loot_gained','pattern_found')}
        for seat in (1,2):
            super(Visits,g).launch(seat,['-DeepPilot',f'-DeepSeed={SEED}'])
        guest_log=g.children[2][1]
        home=finish(g,limit)
        print('    walked home',sorted(home),flush=True)

        gained=seen(g,'loot_gained')[marks['loot_gained']:]
        rows={1:{},2:{}}
        for e in gained:
            seat=int(e['actor'].split('-')[1])
            assert e['target'] not in rows[seat],('paid twice',e)
            rows[seat][e['target']]=e['details']
        assert rows[1] and rows[1].keys()==rows[2].keys(),(sorted(rows[1]),sorted(rows[2]))
        for name,row in rows[1].items():assert row['creature']==rows[2][name]['creature'],name
        stumps={s:[r['goods'].get('heartwood',0) for r in rows[s].values() if r['creature']=='old_stump'] for s in rows}
        assert all(len(v)==1 and v[0]>=3 for v in stumps.values()),stumps
        print('PASS both campers were paid once for each of',len(rows[1]),'creatures, heartwood',stumps,flush=True)

        found={s:[e['details']['pattern'] for e in seen(g,'pattern_found')[marks['pattern_found']:]
                  if e['actor']==slot(s)] for s in rows}
        village=g.home(host)
        for seat in rows:
            want=dict(before[seat])
            for row in rows[seat].values():
                for item,n in row['goods'].items():want[item]=want.get(item,0)+n
            assert counts(hunter(village,seat))==want,(seat,counts(hunter(village,seat)),want)
        shown=[r for r in guest_log.read_text(errors='replace').splitlines() if 'LOOT_SHOWN 2 0 ' in r]
        assert len(shown)>=len(rows[2]),(len(shown),len(rows[2]))
        away,back=hunter(village,2),hunter(g.home(guest),1)
        for key in KEPT:assert away[key]==back[key],(key,away[key],back[key])
        assert back['vest']==1 and sorted(back['patterns'])==sorted(['briar']+found[2]),back
        assert luck(back)['test_party_marker']==2
        print('PASS the guest saw',len(shown),'pickup lines, and pouch, vest, patterns and luck are all in their own home save',flush=True)

        # Now the guest gives to a project on the host's board.
        pouch=counts(back)
        plan,number=next((p,i) for i,p in enumerate(PLANS,1) if any(pouch.get(v['item']) for v in p['goods']))
        x,y=BOARD
        place(g,{1:('village',x+500,y-600,0),2:('village',x,y,0)})
        old=len(seen(g,'project_given'))
        g.start()
        g.agree(0)
        g.do(2,f'work {number}')
        time.sleep(1)
        gift=seen(g,'project_given')[old:]
        assert len(gift)==1 and gift[0]['actor']==slot(2) and gift[0]['target']==plan['id'],gift
        g.stop()
        goods=gift[0]['details']['goods']
        left={k:v-goods.get(k,0) for k,v in pouch.items() if v>goods.get(k,0)}
        village,own=g.home(host),g.home(guest)
        given={p['id']:p['given'] for p in village['story']['projects']}
        assert all(given[plan['id']][k]==v for k,v in goods.items()),given
        assert counts(hunter(own,1))==left==counts(hunter(village,2)),(goods,left,counts(hunter(own,1)))
        assert not own['story'].get('projects'),own['story'].get('projects')
        for key in KEPT:assert hunter(own,1)[key]==hunter(village,2)[key],key
        print('PASS the guest gave',goods,'to',plan['name'],'on the host board, and paid from their own pouch once',flush=True)
    finally:
        for seat in list(g.children):
            if g.children[seat][0].poll() is not None:g.children.pop(seat)
        g.stop()


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument('world',nargs=2,type=Path,help='host, then guest')
    parser.add_argument('--limit',type=int,default=900)
    args=parser.parse_args()
    check(args.world,args.limit)
