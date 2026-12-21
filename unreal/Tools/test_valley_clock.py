"""An unaccelerated soak. Play twenty minutes with one real reload and no clock changes."""
import argparse
from pathlib import Path
import time

from test_valley import Visits, start, survey, choose, spawn, position, hit, expect, sample


def check(world,render):
    g=Visits([world],render)
    g.play(g.names,False)
    try:
        start(g)
        oak=choose(survey(g),'pine',3)
        g.stop()
        position(g,{1:spawn(oak,oak.width+145)})
        start(g)
        hit(g,1,oak)
        then=time.monotonic()
        stamp=next(e['details']['play_seconds'] for e in g.actors('tree_felled') if e['target']==oak.id)
        due=g.checkpoint()['gathering']['sites'][oak.id]['regrow_at']
        assert abs(due-stamp-1200)<.01
        print('PASS scheduled for 1200 seconds of active play',flush=True)
        slept=False
        while True:
            data=g.checkpoint()['gathering']
            left=due-data['play_seconds']
            if left<=0:break
            assert data['sites'][oak.id]['regrow_at']==due
            if left>3:
                view=sample(g,1,oak)
                assert view.cut and view.damage<0 and not view.solid,view
            print('Clock',round(left,1),'seconds left',flush=True)
            if not slept and left<660:
                g.stop()
                start(g)
                expect(g,oak,-1)
                slept=True
                print('PASS resumed from the primary save without resetting the deadline',flush=True)
            assert time.monotonic()-then<2250
            time.sleep(min(35.,max(.5,left-.2)))
        expect(g,oak,0)
        events=[e for e in g.actors('resource_regrown') if e['target']==oak.id]
        assert len(events)==1
        delay=events[0]['details']['play_seconds']-stamp
        assert 1200<=delay<1203,delay
        assert oak.id not in g.checkpoint()['gathering']['sites']
        print(f'PASS tree returned on its own in {delay:.2f} play seconds with collision and one regrowth event')
        g.shot(1)
    finally:
        g.stop()
    g.inspect()


if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('--world',type=Path,required=True)
    parser.add_argument('--render',type=int,default=0,choices=(0,1))
    args=parser.parse_args()
    check(args.world,args.render)
