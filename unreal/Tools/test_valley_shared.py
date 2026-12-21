"""Compete for the same oak, then join its village again after the cut."""
import argparse
import math
from pathlib import Path
import time

from test_valley import Visits, expect, position, sample, slot, spawn, start, survey


def check(worlds,render):
    g=Visits(worlds,render)
    assert g.count in (2,4,8)
    try:
        start(g)
        oak=next(s for s in survey(g) if s.id=='valley-tree-9200-36400')
        g.stop()
        position(g,{i:spawn(oak,oak.width+144,(i-1)*360/g.count) for i in range(1,g.count+1)})
        start(g)
        before=expect(g,oak,0)
        for seat in g.children:
            view=sample(g,seat,oak)
            assert view.nearest==oak.id,(seat,view)
        if render:
            g.do(1,'key M down')
            time.sleep(.3)
            g.shot(1)
            g.do(1,'key M up')
        for action in ['down','up']:
            for seat in g.children:
                g.send(seat,'key E '+action)
            for seat in g.children:
                g.wait(seat)
        after=expect(g,oak,-1)
        # Let all the pending swings land. Even an extra direct request
        # aimed at the depleted site must pay nothing.
        for seat in g.children:g.send(seat,'gather '+oak.id)
        time.sleep(1.3)
        g.shot(1)
        assert expect(g,oak,-1).wood==after.wood
        hits=[e for e in g.actors('gather_hit') if e['target']==oak.id]
        cut=[e for e in g.actors('tree_felled') if e['target']==oak.id]
        assert len(hits)==oak.hits-1 and len(cut)==1,(hits,cut)
        assert len({h['actor'] for h in hits+cut})>=2
        assert cut[0]['details']['amount']==after.wood-before.wood
        assert set(e['actor'] for e in hits+cut)<=set(map(slot,g.children))
        print('PASS',g.count,'campers swung at one old oak,',oak.hits,'hits, one payout, no duplicate after late requests')
        # Make one observer reconnect to the live host before a full restart.
        g.close(g.count)
        g.launch(g.count)
        g.agree(0)
        assert expect(g,oak,-1).wood==after.wood
        g.stop()
        start(g)
        assert expect(g,oak,-1).wood==after.wood
        assert len([e for e in g.actors('tree_felled') if e['target']==oak.id])==1
        print('PASS no duplicate wood or phantom trunk after late arrival and cold restart')

        # A guest leaves on a stump and the host plays on. Once the trunk
        # has regrown, rejoining at its exact centre would trap the guest.
        due=g.checkpoint()['gathering']['sites'][oak.id]['regrow_at']
        g.stop()
        position(g,{2:spawn(oak,0)},seconds=due+1)
        g.launch(1)
        assert expect(g,oak,0).wood==after.wood
        g.launch(2)
        g.agree(0)
        back=g.wait(2)
        radius=math.hypot(back.x-oak.x,back.y-oak.y)
        assert oak.width+32<radius<oak.width+148,(back,oak)
        angle=math.degrees(math.atan2(back.y-oak.y,back.x-oak.x))
        g.do(2,f'walk 1.3 {angle:.2f}')
        g.wait(2,lambda p:math.hypot(p.x-oak.x,p.y-oak.y)>310,8)
        for i in range(3,g.count+1):g.launch(i)
        g.agree(0)
        assert expect(g,oak,0).wood==after.wood
        assert len([e for e in g.actors('resource_regrown') if e['target']==oak.id])==1
        print('PASS visitor returned beside the regrown oak, walked clear and saw the same tree as the host')
    finally:
        g.stop()
    g.inspect()


if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('--world',action='append',type=Path,required=True)
    parser.add_argument('--render',type=int,default=0,choices=(0,1,2))
    args=parser.parse_args()
    check(args.world,args.render)
