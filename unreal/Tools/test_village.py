"""Take the new lane at walking speed and test all three personal building tools."""
import argparse
from test_lessons import finish, talk
import json
import math
import time

from test_farm import PLACE, MOVE, request, sync
from test_lots import PLAN, sample_lots
from test_skills import BASE, saved
from test_story import Trail, agree, until, work
from test_unlocks import observed
from test_welcome import go, town, together

LAND=PLAN['district']
X,Y,_=LAND['at_cm']
ENTRY=X+LAND['half_depth_cm']
END=X-LAND['half_depth_cm']
WEST=END-750


def setup(count,render,soil=False):
    g=Trail(count,render,story=False)
    team=[(140+seat*178,-835,0) for seat in range(count)]
    player=min(2,count)
    team[player-1]=(-200,Y,180)
    if soil and count>1:
        team[0]=(X,Y,0)
    g.seed(team)
    initial=saved(g)
    initial.update(schema_version=4,gathering=dict(play_seconds=12,stockpile=dict(wood=4,stone=5),sites={}))
    for row in initial['players'].values():
        row['skills']=dict(BASE,building=dict(level=15,xp=0))
    g.save.write_text(json.dumps(initial))
    return g,player


def check(count,render):
    g,seat=setup(count,render)
    try:
        g.start(['-StoryDay=2'])
        agree(g,'claim_home',day=2)
        talk(g,'own_place')
        if seat==1:go(g,seat,(-200,Y),38)
        def refuse():
            work(g,seat)
            g.do(seat,'place')  # bypass the local fence preview
            time.sleep(.3)
            assert not town(g).homes
            assert all(observed(g,i)[0]==4 for i in g.children)
            assert not [e for e in g.events() if e['verb'] in ('homestead_staked','piece_placed')]
        refuse()
        g.do(seat,'look -10 180')
        time.sleep(.3)
        g.shot(seat)
        assert town(g,seat).pace==380
        start=g.do(seat,'walk 16.3 180')
        assert abs(start.x+200)<50 and abs(start.y-Y)<30,start
        if render:
            g.wait(seat,lambda s:s.x<-1370)
            g.shot(seat)
            g.wait(seat,lambda s:s.x<-3700)
            g.shot(seat)
        reached=g.wait(seat,lambda s:s.x<=ENTRY,timeout=21)
        elapsed=reached.song-start.song
        assert 13.5<elapsed<16.5 and not reached.loading and abs(reached.y-Y)<40,(start,reached)
        print(f'PASS {count} players. Seat {seat} walked the continuous road in {elapsed:.2f} seconds. No sprint, no travel.',flush=True)
        g.shot(seat)
        time.sleep(1.9)
        refuse()
        g.do(seat,'key M down')
        time.sleep(.34)
        g.shot(seat)
        g.do(seat,'key M up')
        print('PASS host rejected both a stake and a direct fence request at the bonfire and again in the village',flush=True)
        go(g,seat,(WEST,Y),101)
        g.do(seat,'look -15 180')
        time.sleep(.25)
        work(g,seat)
        until(g,seat,focus='claim_home' if count>1 else 'town_plan')
        actor=town(g,seat)
        assert len(actor.homes)==1,actor
        together(g,homes=actor.homes)
        g.do(seat,'place')
        time.sleep(.35)
        line=observed(g,seat)
        assert line[0]==3 and len(line)==8 and line[7].endswith(','+str(seat)),line
        for client in g.children:
            assert observed(g,client)==line
        g.stop()
        state=saved(g)
        assert state['story']['homes'][0]['seat']==seat
        assert len(state['trade']['fences'])==1
        g.start()
        g.agree(0)
        together(g,homes=actor.homes)
        assert abs(g.do(seat,'sample').x-WEST)<160
        for client in g.children:
            assert observed(g,client)==line
        assert sum(e['verb']=='homestead_staked' for e in g.events())==1
        placed=[e for e in g.events() if e['verb']=='piece_placed']
        assert len(placed)==1 and placed[0]['details']['sector']>0
        assert all(e['details']['source']=='primary' for e in g.events() if e['verb']=='world_loaded')
        print('PASS every peer and the new session saw one owned fence and one mailbox in the meadow beyond the village',flush=True)
    finally:
        g.stop()
    g.check_logs()


def garden(count):
    g,seat=setup(count,0,True)
    try:
        g.start(['-StoryDay=5'])
        agree(g,'set_bed',day=5)
        talk(g,'break_ground')
        go(g,1,(X,Y) if seat!=1 else (-200,Y),48)
        for i in g.children:
            assert {k:v[0] for k,v in sample_lots(g,i)[3].items()}==dict(cabin=3,band_house=3,cottage=2,forge=3)
        for i in {seat,1}:
            for side in (2,3,4):request(g,i,PLACE,0,side)
        assert not sync(g).plots
        # A diagonal plot with its centre outside, but a corner inside.
        go(g,seat,(ENTRY+244,Y),33)
        g.do(seat,'look -13 135')
        time.sleep(.22)
        q=g.do(seat,'sample')
        angle=math.radians(135)
        center=q.x+151*math.cos(angle)-86.4*math.sin(angle)
        assert center-153<ENTRY<center,center
        request(g,seat,PLACE,0,4)
        assert not sync(g).plots
        go(g,seat,(ENTRY+830,Y-837),130)
        g.do(seat,'look -14 90')
        time.sleep(.19)
        request(g,seat,PLACE,0,4)
        before=sync(g,lambda f:len(f.plots)==1)
        assert before.plots[1].owner==seat and before.plots[1].side==4
        if count==1:
            here=g.do(1,'walk .3 180')
            time.sleep(.48)
            stayed=g.do(1,'sample')
            assert math.hypot(stayed.x-here.x,stayed.y-here.y)<4
            finish(g,'break_ground')
        go(g,seat,(ENTRY-750,Y),134)
        request(g,seat,MOVE,1)
        assert sync(g).checksum==before.checksum
        g.stop()
        g.start()
        g.agree(0)
        assert sync(g).checksum==before.checksum
        assert g.do(seat,'sample').x<ENTRY
        print('PASS',count,'players saw four earlier buildings on day five. Bed sizes 2, 3 and 4 checked, diagonal corner blocked, legal bed saved, move into town refused')
    finally:
        g.stop()
    g.check_logs()


if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('count',type=int,choices=(1,4,8))
    parser.add_argument('--render',type=int,default=0)
    args=parser.parse_args()
    check(args.count,args.render)
    garden(args.count)
