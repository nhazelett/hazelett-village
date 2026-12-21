"""Keep a party spread across the forest, valley and village through a restart."""
import argparse
import math
from pathlib import Path

from test_trail import road
from test_valley import Visits, expect, hit, position, slot, spawn, start, survey


def check(worlds,render):
    g=Visits(worlds,render)
    assert g.count in (2,4,8)
    try:
        start(g)
        oak=next(s for s in survey(g) if s.id=='valley-tree-9200-36400')
        g.stop()
        x,y,yaw=road(93,-218)
        places={1:(x,y,93,yaw),2:spawn(oak,oak.width+145,180)}
        if g.count>2:places[3]=(4200,17400,-53,90)
        position(g,places)
        start(g)
        assert g.wait(1).gate
        g.do(1,'use',lambda s:s.loading)
        g.agree(1)
        g.shot(1)
        # The host can see and hear only the forest. Logging and collisions
        # for the distant valley must keep running while its host is away.
        after=hit(g,2,oak)
        if g.count>2:
            g.do(3,'walk 10 90')
            g.wait(3,lambda p:p.y>19710)
            g.do(3,'walk 0 90')
        state=g.checkpoint()
        assert state['players'][slot(1)]['area']=='whisperwood'
        assert all(state['players'][slot(i)]['area']=='village' for i in range(2,g.count+1))
        print('PASS',g.count,'campers, the host in Whisperwood, a visitor earned wood in the valley')
        g.stop()
        g.start()
        g.agree(1)
        assert expect(g,oak,-1).wood==after.wood
        assert len(g.actors('area_entered'))==1
        assert math.hypot(g.seen[2].x-oak.x,g.seen[2].y-oak.y)<350
        if g.count>2:assert g.seen[3].y>19700
        g.shot(1)
        g.shot(2)
        g.approach(1)
        g.do(1,'use',lambda p:p.loading)
        g.agree(0)
        g.shot(1)
        assert expect(g,oak,-1).wood==after.wood
        assert len(g.actors('area_left'))==1
        assert len([e for e in g.actors('tree_felled') if e['target']==oak.id])==1
        print('PASS all positions, one crossing each way and one tree payout after a cold restart')
    finally:
        g.stop()
    g.inspect()


if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('--world',type=Path,action='append',required=True)
    parser.add_argument('--render',type=int,default=0,choices=(0,1,2))
    args=parser.parse_args()
    check(args.world,args.render)
