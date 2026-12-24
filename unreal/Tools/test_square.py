"""Walk from the square onto the festival apron and back over the extension."""
import argparse
import json
import math
import time

from test_story import Trail, until
from test_welcome import go
from test_lots import PLAN


def test(count,render):
    g=Trail(count,render,story=False)
    g.floor=True
    x,y,_=next(l for l in PLAN['lots'] if l['id']=='pavilion')['at_cm']
    def walk(seat,dx,dy,height,reach=68):
        p=go(g,seat,(x+dx,y+dy),reach)
        print('At',seat,p.x,p.y,p.z,flush=True)
        assert abs(p.z-92-height)<5 and p.ground,(seat,p)
        return p
    def view(seat,yaw=-90,pitch=-6):
        if seat<=render:
            g.do(seat,f'look {pitch} {yaw}')
            time.sleep(.45)
            g.shot(seat)
    places=[(-225,-1320),(284,-1290),(15,-940),(0,-94)]
    def check():
        g.agree(0)
        for seat in g.children:
            until(g,seat,day=10,phase='day')
            p=g.do(seat,'sample')
            u,v=places[seat-1]
            print('Check',seat,p.x,p.y,p.z,flush=True)
            assert math.dist((x+u,y+v),(p.x,p.y))<116 and abs(p.z-206)<5 and p.ground,(seat,p)
    try:
        g.start(['-StoryDay=10','-nosound'])
        g.agree(0)
        for seat in g.children:
            until(g,seat,day=10,phase='day')
            walk(seat,0,717,0)
            view(seat,-90,6)
            walk(seat,0,31,114)
            if seat<=3:
                walk(seat,0,-506,114)
                view(seat,90)
                walk(seat,0,-896,114)
            walk(seat,*places[seat-1],114)
            view(seat,90)
        check()
        g.do(1,'save')
        g.stop()
        g.start(['-nosound'])
        check()
        print('PASS',count,'players on the forecourt and covered stage after a cold restart',flush=True)
        for seat in reversed(g.children):
            if seat<=3:
                walk(seat,0,-603,114)
            walk(seat,0,116,114)
            walk(seat,0,750,0)
            walk(seat,540+seat*160,800,0,110)
        print('PASS',count,'players returned to street level via the same steps')
    finally:
        g.stop()
    g.check_logs()


def older(work,render):
    # Only edit a test snapshot that this test created itself. Put the
    # camper beside some work in the new footprint, then cold load.
    g=Trail(1,render,story=False)
    try:
        g.start(['-StoryDay=10','-nosound'])
        until(g,day=10,phase='day',timeout=45)
        g.do(1,'save')
        g.stop()
        data=json.loads(g.save.read_bytes())
        f=data['story']['farm']
        fences=data['trade']['fences']
        assert not f['beds'] and not fences
        if work=='fence':
            fences.append(dict(x=-31,y=-11,along_y=True,builder=1,wood=1))
        elif work=='garden':
            f['lastId']=1
            f['beds'].append(dict(id=1,owner=1,at=dict(x=-6200,y=-2200,z=0),facing=35,side=2,
                crop=0,mystery=False,plants=0,planted=0,watered=False,bonus=0,grades=[],amount=0,grams=0,best=0))
        data['players']['local-1']['position']=[-21.2,.92,65.]
        g.save.write_text(json.dumps(data),encoding='utf8')
        g.start(['-nosound'])
        until(g,day=10,phase='day',timeout=45)
        p=g.do(1,'sample')
        assert math.dist((p.x,p.y),(-6500,-2120))<20 and p.ground,p
        assert abs(p.z-(206 if work=='empty' else 92))<5,p
        if render:
            g.do(1,'look -12 2')
            time.sleep(.6)
            g.shot(1)
        g.stop()
        loaded=json.loads(g.save.read_bytes())
        assert loaded['trade']['fences']==fences
        assert loaded['story']['farm']['beds']==f['beds']
        assert all(e['details']['source']=='primary' for e in g.events() if e['verb']=='world_loaded')
        print('PASS prior',work,'height',p.z,'and saved work retained')
    finally:
        g.stop()
    g.check_logs()


if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('--peers',type=int,choices=(1,4),default=4)
    parser.add_argument('--render',type=int,choices=(0,1,2),default=0)
    parser.add_argument('--prior',choices=('fence','garden','empty'))
    a=parser.parse_args()
    if a.prior:
        older(a.prior,min(1,a.render))
    else:
        test(a.peers,a.render)
