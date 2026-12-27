"""Cook, eat and sharpen at the Deep Wood campfire, then reload.

Needs a finished village with the cooking and grindstone lessons done:
    python Tools/test_rest_stop.py --save path/to/world.json
Works on a copy. The pilot plays up to the fire, then real keys take over.
"""
import argparse
import json
import math
from pathlib import Path
import time

from test_cooking import kitchen, tap
from test_deep import Trip


def walk(g,x,y,reach):
    for _ in range(30):
        s=g.do(1,'sample')
        gap=math.dist((s.x,s.y),(x,y))
        if gap<=reach:return
        yaw=math.degrees(math.atan2(y-s.y,x-s.x))
        g.do(1,f'walk {max(.12,min(1.5,(gap-reach*.6)/380))} {yaw}')
        time.sleep(1.6)
    raise AssertionError((s,x,y))


def camp(g):
    g.launch(1,['-DeepPilot',f'-DeepSeed={g.deep}'])
    end=time.monotonic()+600
    while not any(e['verb']=='deep_fire_lit' for e in g.events()):
        assert time.monotonic()<end and g.children[1][0].poll() is None,g.children[1][1]
        time.sleep(.3)
    g.close(1)


def settle(g):
    g.launch(1)
    g.do(1,'sample')
    x,y=map(float,g.lines('REST_STOP')[-1].split()[:2])
    walk(g,x-160,y,60)
    seen=set()
    while True:
        k=kitchen(g)
        assert k.action==5 and k.option==1,('only food from the bag',k)
        if k.food=='Wild_berries':break
        assert k.food not in seen,('no wild berries',seen)
        seen.add(k.food)
        tap(g,1,'T')
    # Mags' basket is at home. Asking for it anyway must do nothing.
    before=kitchen(g).pot
    g.do(1,'askcook 5 0 Potato')
    time.sleep(.3)
    assert kitchen(g).pot==before
    tap(g,1)
    assert kitchen(g).pot==before+1
    tap(g,1,'One')
    assert kitchen(g).ready
    time.sleep(4)
    assert not kitchen(g).ready and kitchen(g).pot==0
    g.do(1,'askcook 8 0 berry')
    time.sleep(.3)
    assert kitchen(g).fed>1100,kitchen(g)
    print('PASS berries from the trail cooked and eaten at the fire',flush=True)
    walk(g,x-85,y-385,70)
    tap(g,1)
    time.sleep(.3)
    rows=[e for e in g.events() if e['verb']=='blade_sharpened']
    assert rows and rows[-1]['target']=='trail_whetstone',rows
    assert g.children[1][0].poll() is None
    g.shot(1)
    print('PASS sword sharpened at the whetstone',flush=True)
    g.close(1)
    saved=json.loads(g.save.read_bytes())
    assert saved['players']['local-1']['keen_until']>saved['story']['kitchen']['time']
    g.launch(1)
    g.do(1,'sample')
    assert kitchen(g).fed>900
    g.close(1)
    again=json.loads(g.save.read_bytes())
    assert again['players']['local-1']['keen_until']==saved['players']['local-1']['keen_until']
    g.check_logs()
    print('PASS meal and edge survive a reload in the wood',flush=True)


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--save',type=Path,required=True)
    parser.add_argument('--seed',type=int,default=20261)
    parser.add_argument('--render',action='store_true')
    args=parser.parse_args()
    game=Trip(args.seed,int(args.render),args.save)
    try:
        camp(game)
        settle(game)
    finally:
        game.stop()
