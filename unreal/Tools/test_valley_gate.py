"""Walk the same road in a real solo save on each side of graduation."""
import argparse
import json
import math
from pathlib import Path
import time

from test_visits import Visits, slot
from test_lessons import page


class Road(Visits):
    def __init__(self,world,finish,render):
        super().__init__([world],render)
        self.play(self.names,False)
        self.finished=finish
        # Put an isolated copy on the wagon road. From here the only
        # movement across either edge is normal character input.
        data=self.home(self.names[0])
        data['players'][slot(1)].update(position=[26.,.93,0.],yaw=-math.pi/2)
        self.save.write_text(json.dumps(data))

    def destination(self,seat):
        args,listen=super().destination(seat)
        if not self.finished:args.remove('-JoinProof')
        return args,listen


def crossing(world,finish,render):
    g=Road(world,finish,render)
    try:
        g.start()
        g.agree(0)
        assert page(g,1).ready==finish
        before=g.do(1,'look -9 90')
        assert abs(before.y-2600)<10,before
        g.shot(1)
        g.do(1,'walk 4.5 90')
        if finish:
            reached=g.wait(1,lambda s:s.y>4030 and s.ground,15)
        else:
            time.sleep(3)
            reached=g.wait(1)
            assert 2900<reached.y<2990 and reached.ground,reached
        g.do(1,'walk 0 90')
        time.sleep(.6)
        here=g.wait(1)
        g.shot(1)
        if render:
            g.do(1,'key M down')
            time.sleep(.25)
            g.shot(1)
            g.do(1,'key M up')
        doc=g.checkpoint()
        position=doc['players'][slot(1)]['position']
        assert abs(position[0]*100-here.y)<10,(position,here)
        g.stop()
        assert any('VALLEY ready' in p.read_text(errors='replace') for p in g.logs)==finish
        g.start()
        after=g.wait(1)
        assert abs(here.y-after.y)<8 and abs(here.z-after.z)<8,(here,after)
        assert page(g,1).ready==finish
        g.stop()
        print('PASS','walked through into the open valley' if finish else 'tutorial held the wagon road closed',
              'at',round(here.y/100,2),'m and resumed on solid ground in the same place')
    finally:
        g.stop()
    g.inspect()


if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('--world',type=Path,required=True)
    parser.add_argument('--render',type=int,choices=(0,1),default=0)
    args=parser.parse_args()
    for finish in [False,True]:crossing(args.world,finish,args.render)
