"""Strike all eight outdoor tree models and three boulder shapes from the ground."""
import argparse
import math
from pathlib import Path
import time

from test_valley import Visits, choose, expect, key, position, sample, slot, spawn, start, survey


def check(worlds,render,giant):
    g=Visits(worlds,render)
    if g.count==1:g.play(g.names,False)
    try:
        start(g)
        sites=survey(g)
        old=next(s for s in sites if s.id=='valley-tree-9200-36400')
        assert old.variant==3 and old.size>2.5 and old.hits==5
        work=[old]
        if not giant:
            def find(kind,variant):
                return choose(sites,kind,variant,(52100,19800),25000,83700)
            work.extend(find('pine',v) for v in [0,1,2,4,5,6,7])
            work.extend(find('boulder',v) for v in [0,1,4])
        g.stop()
        for i in range(0,len(work),g.count):
            batch=dict(enumerate(work[i:i+g.count],1))
            position(g,{seat:spawn(s,s.width+155) for seat,s in batch.items()})
            start(g)
            for seat,s in batch.items():
                assert expect(g,s,0).opened
                assert sample(g,seat,s).nearest==s.id,(s,g.wait(seat))
                if seat<=render:
                    g.do(seat,'key M down')
                    time.sleep(.25)
                    g.shot(seat)
                    g.do(seat,'key M up')
                    g.do(seat,'look 7 0')
                    g.shot(seat)
                    g.do(seat,'look -11 18')
                    g.shot(seat)
            for seat,s in batch.items():
                key(g,seat,'E' if s.kind=='pine' else 'Click')
            if render:
                time.sleep(1.)
                for seat in batch:g.shot(seat)
            for seat,s in batch.items():
                expect(g,s,-1)
                verb='tree_felled' if s.kind=='pine' else 'rock_mined'
                events=[e for e in g.actors(verb) if e['target']==s.id]
                assert len(events)==1 and events[0]['actor']==slot(seat),events
                assert events[0]['details']['amount']>=s.hits
                print('PASS',s.kind,s.variant,s.size,'at',round(math.hypot(s.x,s.y)/100),'metres',s.id,flush=True)
                if seat<=render:
                    time.sleep(.95)
                    g.shot(seat)
            if render:
                time.sleep(2.7)
                for seat in batch:g.shot(seat)
            g.stop()
        start(g)
        for s in work:
            expect(g,s,-1)
        assert set(g.checkpoint()['gathering']['sites']).issuperset(s.id for s in work)
        print('PASS all',g.count,'peers still saw',len(work),'cleared sites after a restart')
    finally:
        g.stop()
    g.inspect()


if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('--world',action='append',type=Path,required=True)
    parser.add_argument('--render',type=int,default=0,choices=(0,1,2))
    parser.add_argument('--giant',action='store_true')
    args=parser.parse_args()
    check(args.world,args.render,args.giant)
