"""Follow the wagon road all the way to a harvestable tree. No pose edits."""
import argparse
from pathlib import Path
import math
import time

from test_valley import Visits, expect, hit, start, survey
from test_welcome import go


def walk(g,x,y,stop=112):
    # Use the movement component. Sample the actual walker rather than
    # assuming constant speed across slopes or a particular frame rate.
    for _ in range(4):
        before=g.do(1,'sample')
        dx,dy=x*100-before.x,y*100-before.y
        left=math.hypot(dx,dy)
        if left<=stop and before.ground:return before
        yaw=math.degrees(math.atan2(dy,dx))
        duration=max(.12,(left-stop*.45)/380.)
        g.do(1,f'walk {duration} {yaw}')
        try:
            g.wait(1,lambda p:math.hypot(x*100-p.x,y*100-p.y)<=stop,duration+.8)
        except RuntimeError:
            if g.children[1][0].poll() is not None:raise
        g.do(1,f'walk 0 {yaw}')
        time.sleep(.2)
    after=g.do(1,'sample')
    assert after.ground and math.hypot(x*100-after.x,y*100-after.y)<=stop,(x,y,after)
    return after


def check(world,render):
    g=Visits([world],render)
    g.play(g.names,False)
    try:
        start(g)
        oak=next(s for s in survey(g) if s.id=='valley-tree-9200-36400')
        here=g.do(1,'sample')
        assert abs(here.y)<2950 and -11300<here.x<2950,here
        go(g,1,(0,2470),148)
        for x,y in ((0,32),(4,60),(15,91),(13,128),(31,158),(42,173),
                    (42,198),(42,225),(46,242),(52,269),(73,305),(78,333),(76,359)):
            here=walk(g,x,y)
            assert not here.woods and not here.loading,here
            if y in (60,173,198,269,333,359):
                print('PASS on foot at',x,y,'metres',flush=True)
                g.shot(1)
        assert not g.actors('area_entered') and not g.actors('player_swimming')
        walk(g,92,364,277)
        before=expect(g,oak,0)
        assert before.nearest==oak.id,before
        cut=hit(g,1,oak)
        assert cut.wood==before.wood+g.actors('tree_felled')[-1]['details']['amount']
        time.sleep(3.6)
        here=g.do(1,'sample')
        g.shot(1)
        g.checkpoint()
        g.stop()
        start(g)
        after=g.do(1,'sample')
        assert math.dist((here.x,here.y,here.z),(after.x,after.y,after.z))<12,(here,after)
        assert expect(g,oak,-1).wood==cut.wood
        print('PASS continuous walk from the village over Stone Bridge to the old oak, cut once, saved and resumed at the stump')
    finally:
        g.stop()
    g.inspect()


if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('--world',type=Path,required=True)
    parser.add_argument('--render',type=int,default=0,choices=(0,1))
    args=parser.parse_args()
    check(args.world,args.render)
