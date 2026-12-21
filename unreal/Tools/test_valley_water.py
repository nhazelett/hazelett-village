"""Cross the Hazel by bridge and by swimming in an isolated, completed village."""
import argparse
import time
from pathlib import Path
from typing import NamedTuple

from test_valley import Visits, key, position, slot, start
from test_farm import farm


class River(NamedTuple):
    paddling:int
    surface:float
    depth:float
    floor:float
    time:float


class Crossing(Visits):
    swimmer=0

    def ready(self,s):
        # The usual harness requires dry boots. A mid-stream load has none.
        if s.seat==self.swimmer and abs(s.y-21700)<390 and not s.loading:
            return True
        return super().ready(s)

    def water(self,seat):
        serial=self.send(seat,'river')
        self.wait(seat)
        mark=f'RIVER_SAMPLE {seat} {serial} '
        for row in reversed(self.children[seat][1].read_text(errors='replace').splitlines()):
            if mark in row:
                mode,*values=row.split(mark)[1].split()
                return River(int(mode),*map(float,values))
        raise AssertionError(mark)

    def observe(self,mask):
        end=time.monotonic()+18
        while True:
            seen=[self.water(i) for i in self.children]
            if all(s.paddling==mask for s in seen):return seen
            assert time.monotonic()<end,(seen,mask)


def check(worlds,render):
    g=Crossing(worlds,render)
    who=min(2,g.count)
    try:
        start(g)
        g.stop()
        # Only the approach points are staged, never the far bank or saved swim.
        places={i:(4200+(145 if i%2 else -145),17400-((i-1)//2)*138,-53,90) for i in range(1,g.count+1)}
        places[who]=(4200,17400,-53,90)
        position(g,places)
        start(g)
        g.do(who,'walk 19 90')
        g.wait(who,lambda s:s.y>19710)
        g.do(who,'walk 0 90')
        time.sleep(.35)
        state=g.wait(who)
        water=g.observe(0)[who-1]
        assert abs(state.z-water.floor-92)<12 and water.depth>96 and state.z>water.surface+220,(state,water)
        g.shot(who)
        # The same key sequence that works in a clearing must not lay
        # a bed across the bridge or on the bottom of the river.
        plots=len(farm(g,who).plots)
        key(g,who,'Z')
        g.shot(who)
        key(g,who,'F')
        time.sleep(.34)
        assert len(farm(g,who).plots)==plots
        g.do(who,'walk 10 90')
        g.wait(who,lambda s:s.y>22120 and s.ground)
        g.do(who,'walk 0 90')
        assert not g.actors('player_swimming')
        print('PASS walked Stone Bridge over deep water, no swimming or garden bed on the deck',flush=True)
        g.stop()
        places={i:(16000+(i-who)*138,20300,136,90) for i in range(1,g.count+1)}
        position(g,places)
        start(g)
        g.do(who,'walk 20 90')
        g.wait(who,lambda s:s.y>21530 and not s.ground,24)
        g.do(who,'walk 0 90')
        time.sleep(.72)
        bit=1<<(who-1)
        water=g.observe(bit)[who-1]
        state=g.wait(who)
        assert water.depth>98 and abs(state.z-water.surface)<8,(water,state)
        assert len(g.actors('player_swimming'))==1
        assert g.actors('player_swimming')[0]['actor']==slot(who)
        g.shot(who)
        if who!=1:g.shot(1)
        key(g,who,'Z')
        key(g,who,'F')
        assert len(farm(g,who).plots)==plots
        first=g.checkpoint()['gathering']
        assert abs(first['play_seconds']-first['valley_opened_at']-water.time)<15
        g.stop()
        g.swimmer=who
        g.start()
        again=g.observe(bit)[who-1]
        here=g.wait(who)
        assert abs(here.y-state.y)<25 and abs(here.z-again.surface)<9,(here,again,state)
        assert water.time<=again.time<water.time+100,(water.time,again.time)
        print('PASS',g.count,'all observers saw the swimmer, cold load resumed afloat with the same daylight clock',flush=True)
        g.do(who,'walk 16 90')
        g.wait(who,lambda s:s.y>22950 and s.ground,25)
        g.do(who,'walk 0 90')
        g.observe(0)
        g.shot(who)
        g.swimmer=0
        assert any(e['actor']==slot(who) for e in g.actors('player_left_water'))
        assert first['valley_opened_at']==g.checkpoint()['gathering']['valley_opened_at']
        g.stop()
        start(g)
        assert g.wait(who).y>22910
        g.observe(0)
        print('PASS left the river under normal movement, settled on the far bank through a second restart')
    finally:
        g.stop()
    g.inspect()


if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('--world',action='append',type=Path,required=True)
    parser.add_argument('--render',type=int,default=0,choices=(0,1,2))
    args=parser.parse_args()
    check(args.world,args.render)
