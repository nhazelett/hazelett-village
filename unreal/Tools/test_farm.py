"""Day five through the packaged game's real inputs and loopback clients."""
import argparse
from test_lessons import talk, finish
from collections import namedtuple
import json
import math
import time

from test_skills import ranks, saved
from test_story import agree, until, work
from test_thorns import Battle
from test_welcome import WORLD, go, snap
from test_hunt import face
from test_lots import PLAN

DATA=json.loads((WORLD/'farm.json').read_bytes())
PAGE=json.loads((WORLD/'story/day-05.json').read_bytes())
CROW,TABLE,STRAW,BED=(PAGE['targets'][key]['at_cm'][:2] for key in ('crow','display','straw',PAGE['bed']))
STAND=TABLE[0],TABLE[1]+150
Bed=namedtuple('Bed','id owner side crop plants wet grade amount grams x y')
Farm=namedtuple('Farm','checksum winner trophy hat patches visible action id option side plots')
FIELD=PAGE['targets']['field']['at_cm'][:2]
SPOTS=[(FIELD[0]+x,FIELD[1]-86+y,0)
       for x,rows in [(-120,(-282,-128,58,212)),(-405,(-357,-172,191,366))] for y in rows]
PLACE,SOW,WATER,PULL,RAISE,DRESS,HAT,CARRY,MOVE,PACK,CLAIM,DONATE,PICK,READ,REAP=range(1,16)


def board(g,seat,visible):
    n=g.send(seat,'board')
    g.wait(seat)
    key=f'BOARD_SAMPLE {seat} {n} '
    line=g.children[seat][1].read_text(errors='replace').rsplit(key,1)[-1].splitlines()[0]
    assert line==('1 1' if visible else '0 0'),(key,line)


def read_board(g):
    # Reading at the noticeboard and through the journal are local views
    # of the same save. Reading must never donate a vegetable or take a turn.
    before=sync(g)
    target=PLAN['board']['at_cm'][:2]
    seat=min(2,g.count)
    yaw=aim(g,seat,target,184)
    g.do(seat,f'look -10 {yaw+180}')
    assert farm(g,seat).action!=READ
    g.do(seat,f'look -10 {yaw}')
    assert farm(g,seat).action==READ
    if seat==1 and g.render:
        snap(g,yaw+28,-9)
        g.do(seat,f'look -10 {yaw}')
    step(g,seat,'use')
    board(g,seat,True)
    if seat!=1: board(g,1,False)
    step(g,seat,'journal')
    board(g,seat,False)
    assert before.checksum==sync(g).checksum
    print('PASS',g.count,'village board after reload, turn away disables E, reading is local and preserves crops',flush=True)


def farm(g,seat=1):
    n=g.send(seat,'farm')
    g.wait(seat)
    key=f'FARM_SAMPLE {seat} {n} '
    for row in reversed(g.children[seat][1].read_text(errors='replace').splitlines()):
        if key in row:
            args=row.split(key)[1].split()
            beds=[Bed(*map(int,b.split(','))) for b in args[10:]]
            return Farm(*map(int,args[:10]),{b.id:b for b in beds})
    raise AssertionError(key)


def sync(g,check=lambda v:True,timeout=10):
    deadline=time.monotonic()+timeout
    while True:
        seen=[farm(g,i) for i in g.children]
        if all(check(v) and v.checksum==seen[0].checksum for v in seen):
            return seen[0]
        assert time.monotonic()<deadline,[(i,a) for i,a in zip(g.children,seen)]
        time.sleep(.1)


def request(g,seat,action,bed=0,option=0):
    g.do(seat,f'requestbed {action} {bed} {option}')
    time.sleep(.21)


def roll(g):
    seat=1
    n=g.send(seat,'plantings')
    g.wait(seat)
    key=f'GARDEN_DRAW {seat} {n} '
    a,b=[tuple(map(int,row.split(key)[1].split())) for row in g.children[seat][1].read_text(errors='replace').splitlines() if key in row]
    assert (a[0],b[0])==(1,30) and 0<a[1]<b[1] and 0<a[2]<b[2] and 1000<=a[3]<b[3]<=2000,(a,b)
    print(f'PASS 1,000 one-seed plantings at each level in Unreal. Level 1 vs 30 Prize {a[1]}/{b[1]}, Fine {a[2]}/{b[2]}, yield {a[3]}/{b[3]}',flush=True)


def aim(g,seat,where,reach=185):
    go(g,seat,where,reach)
    yaw=face(g,seat,where)
    time.sleep(.18)
    return yaw


def step(g,seat,op='work'):
    g.do(seat,op)
    time.sleep(.23)


def restart(g,key,phase='day',same=True):
    before=sync(g)
    g.stop()
    g.start()
    agree(g,key,day=5,phase=phase)
    after=sync(g)
    if same:
        assert before.checksum==after.checksum,(before,after)
    assert g.actors('world_loaded')[-1]['details']['source']=='primary'
    return after


def lesson_bed(view,seat):
    # Guests can arrive in any order. A bed ID is not a seat number.
    bed, = (b for b in view.plots.values() if b.owner==seat)
    return bed


def sow(g):
    agree(g,'sow_pouch',day=5)
    roll(g)
    guest=min(2,g.count)
    # Hazel has a two by two bed ready for each camper. Building more waits
    # until the lesson is over.
    s=sync(g,lambda a:len(a.plots)==g.count)
    assert {b.owner for b in s.plots.values()}==set(g.children)
    assert all(b.side==2 and not b.plants for b in s.plots.values())
    places=[(b.x,b.y) for b in s.plots.values()]
    assert all(math.dist(p,q)>=160 for i,p in enumerate(places) for q in places[:i]),places
    assert len(g.actors('bed_ready'))==g.count and not g.actors('bed_placed')
    own=lesson_bed(s,guest).id
    for op,bed,option in ((PLACE,0,2),(PLACE,0,DATA['sizes'][1]['side']),(MOVE,own,0),(PACK,own,0)):
        request(g,guest,op,bed,option)
    assert s.checksum==sync(g).checksum
    talk(g,'mystery_seeds')
    b=lesson_bed(s,1)
    aim(g,1,(b.x,b.y),190)
    if g.count>1:
        for op in (SOW,MOVE,PACK):
            request(g,guest,op,b.id)
        assert s.checksum==sync(g).checksum
    for seat in g.children:
        b=lesson_bed(s,seat)
        yaw=aim(g,seat,(b.x,b.y),190)
        if seat==1:
            snap(g,yaw,-18)
        work(g,seat)
    agree(g,'first_splash')
    now=restart(g,'first_splash')
    assert now.patches==g.count and all(b.plants==1 and b.crop==-1 and not b.wet and not b.amount for b in now.plots.values())
    assert not now.visible
    # A friend's splash gives the owner credit and can't be spent twice.
    if g.count>1:
        b=lesson_bed(now,1)
        aim(g,guest,(b.x,b.y),220)
        request(g,guest,WATER,b.id)
        until(g,score=1)
        request(g,guest,WATER,b.id)
    else:
        work(g)
    for seat in range(2,g.count+1):
        b=lesson_bed(now,seat)
        aim(g,seat,(b.x,b.y),190)
        work(g,seat)
    agree(g,'cut_straw')
    wet=sync(g,lambda f:all(b.wet for b in f.plots.values()))
    assert not wet.visible and len(g.actors('bed_watered'))==g.count
    for b in wet.plots.values():
        assert b._replace(wet=0)==now.plots[b.id]
    if g.count>1:
        assert saved(g)['story']['farm']['people'][0]['feed'][-1].endswith('watered your mystery seed.')
    print('PASS',g.count,'beds ready before the lesson, early building, moving and foreign requests refused, mystery pouch, cold restart and one splash per bed',flush=True)

def scarecrow(g):
    if g.count==1:
        # Hazel is still talking, so nobody wanders off.
        here=g.do(1,'walk .3 180')
        time.sleep(.48)
        stayed=g.do(1,'sample')
        assert math.hypot(stayed.x-here.x,stayed.y-here.y)<4
    finish(g,'mystery_seeds')
    talk(g,'keep_watch')
    aim(g,1,STRAW,185)
    snap(g,face(g,1,STRAW),-14)
    for bundle in range(3):
        until(g,focus='cut_straw',score=bundle)
        # The lesson owns the front row. E must neither cut nor count here.
        assert farm(g).action!=REAP,farm(g)
        step(g,1,'use')
        request(g,1,REAP,100+bundle)
        until(g,focus='cut_straw',score=bundle)
        step(g,1)
    agree(g,'raise_crow')
    story=saved(g)['story']
    assert not g.actors('wheat_harvested') and not story['farm']['reaped']
    assert not [v for v in produce(story,1) if v['item']=='Wheat']
    snap(g,face(g,1,STRAW),-14)
    for seat in g.children:
        aim(g,seat,CROW,205)
    snap(g,face(g,1,CROW),-11)
    work(g)
    agree(g,'dress_crow')
    request(g,1,DRESS,0,999)
    until(g,score=0)
    for seat in g.children:
        if seat%2==0:
            g.do(seat,'select')
        work(g,seat)
    agree(g,'mend_hat')
    before=sync(g)
    assert not before.winner and not before.trophy
    work(g)
    until(g,focus='mend_hat')
    g.shot(1)
    gifts=[p['gift']['item'] for p in saved(g)['story']['farm']['people'][:g.count]]
    assert all(gifts) and len(set(gifts))>=min(g.count,2),gifts
    time.sleep(DATA['chewSeconds'])
    work(g)
    agree(g,'pull_roots')
    finish(g,'keep_watch')
    talk(g,'first_harvest')
    ripe=sync(g,lambda f:f.winner!=0)
    assert [b.owner for b in ripe.plots.values() if b.grade==2]==[ripe.winner]
    assert len({b.crop for b in ripe.plots.values()})==g.count
    assert all(b.amount and b.grams for b in ripe.plots.values())
    if g.render:
        time.sleep(.4)
        assert farm(g).visible==g.count
        g.shot(1)
    big=lesson_bed(ripe,ripe.winner)
    yaw=aim(g,1,[big.x,big.y],212)
    snap(g,yaw,-23)
    restart(g,'pull_roots')
    assert gifts==[p['gift']['item'] for p in saved(g)['story']['farm']['people'][:g.count]]
    print('PASS',g.count,'gifts chosen from real bags, hat eaten then mended, distinct crops and exactly one large Prize after reload',flush=True)

def harvest(g):
    ripe=sync(g)
    if g.count>1:
        # A guest leaves. Pull the crop for them and verify a delivery on rejoining.
        b=lesson_bed(ripe,2)
        g.close(2)
        until(g,present=(1<<g.count)-3)
        aim(g,1,[b.x,b.y])
        request(g,1,PULL,b.id)
        after=saved(g)['story']
        assert after['farm']['people'][1]['delivery']['goods'][0]['count']==b.amount
        assert 'harvested your' in after['farm']['people'][1]['feed'][-1]
        assert not produce(after,2)
        g.launch(2)
        g.agree(0)
        until(g,2,score=1)
        assert not sync(g).plots[b.id].plants
    for seat in sorted(g.children):
        if seat==2: continue
        b=lesson_bed(ripe,seat)
        aim(g,seat,[b.x,b.y],213)
        work(g,seat)
    agree(g,'show_harvest')
    sync(g,lambda f:all(not b.plants for b in f.plots.values()))
    snap(g,180,-16)
    if g.count>1:
        state=saved(g)['story']
        site=next((home for home in state['homes'] if home['seat']==2),None)
        if site:
            where=site['x'],site['y']
        else:
            where=[DATA['seedTable'][axis] for axis in ('x','y')]
        aim(g,2,where,104)
        assert farm(g,2).action==CLAIM
        step(g,2,'use')
        assert not saved(g)['story']['farm']['people'][1]['delivery']['goods']
    record=saved(g)['story']
    for b in ripe.plots.values():
        seat=b.owner
        assert record['farm']['people'][seat-1]['best'][b.crop-1]==b.grams
        found=produce(record,seat)
        assert len(found)==1 and found[0]['count']==b.amount and found[0]['item']==DATA['crops'][b.crop-1]['name']
    # Earlier chapters also record trees, mining and the two challenges.
    records=[e for e in g.actors('record_set') if e['game_day']==5]
    assert len(g.actors('crop_harvested'))==len(records)==g.count
    assert all(e['details']['item']=='village' for e in records)
    assert {e['target'] for e in records}=={e['target'] for e in g.actors('crop_harvested')}
    assert not any(v['item'] in NAMES for v in record['hunt']['stock']['goods'])
    print('PASS',g.count,'records and personal harvests. Offline helpers and crate checked when playing together.',flush=True)
    for index,seat in enumerate(sorted(g.children)):
        aim(g,seat,TABLE,120)
        work(g,seat)
        # Keep a clear approach to the same small display for the last
        # four campers. Everyone still walks up to it and hands in a crop.
        if index+4<g.count:
            go(g,seat,(TABLE[0]+(index-1.5)*200,TABLE[1]-480),90)
    finish(g,'first_harvest',card=True)
    agree(g,'-',phase='night')
    if g.render:
        g.shot(1)
        time.sleep(4.25)
        g.shot(1)
    night=restart(g,'-','night')
    assert night.trophy==lesson_bed(ripe,night.winner).crop and not night.hat and not night.visible
    snap(g,face(g,1,STAND),-9)
    g.do(1,'journal')
    g.do(1,'select')
    board(g,1,True)
    g.shot(1)
    g.do(1,'journal')
    board(g,1,False)
    read_board(g)
    readings=ranks(g)
    assert all(p==readings[1] for p in readings.values())
    assert all(p['farming']['xp']>0 or p['farming']['level']>1 for p in readings[1].values())
    assert len(g.actors('scarecrow_dressed'))==g.count and len(g.actors('harvest_shown'))==g.count
    assert len([e for e in g.actors('mission_done') if e['game_day']==5])==3
    assert sum(e['game_day']==5 for e in g.actors('job_card_seen'))==1
    assert sum(e['game_day']==5 for e in g.actors('briefing_heard'))==3
    assert len([e for e in g.actors('day_ended') if e['game_day']==5])==1
    assert all(e['v']==1 for e in g.events())
    print('PASS',g.count,'everyone saw the Prize on the village display, journal records and Farming XP after night reload',flush=True)


NAMES={c['name'] for c in DATA['crops']}


def produce(story,seat):
    return [v for v in story['hunt']['players'][seat-1]['bag']['goods'] if v['item'] in NAMES]

def next_morning(g):
    # A short sack plants three of four spaces. Neither watering again
    # nor picking up an occupied bed may change it.
    b=lesson_bed(farm(g),1)
    yaw=aim(g,1,(b.x,b.y),187)
    assert farm(g).action==SOW,farm(g)
    for _ in range(3):
        if farm(g).option==2:break
        g.do(1,'select')
    assert farm(g).option==2
    step(g,1,'use')
    assert farm(g).action==WATER
    step(g,1,'use')
    before=sync(g)
    assert not before.visible and before.plots[b.id].plants==3 and before.plots[b.id].wet
    request(g,1,WATER,b.id)
    request(g,1,PACK,b.id)
    assert before.checksum==sync(g).checksum
    restart(g,'-','night')
    for seat in sorted(g.children):
        go(g,seat,BED,PAGE['targets'][PAGE['bed']]['radius_cm']-24)
        work(g,seat)
        if seat<g.count:until(g,seat,beds=(1<<seat)-1)
    until(g,phase='sleep')
    tomorrow=(WORLD/'story/day-06.json').exists()
    if tomorrow:
        until(g,day=6,phase='morning')
    else:
        until(g,day=5,phase='morning',finished=1)
    after=sync(g,lambda f:f.hat and f.plots[b.id].amount>0)
    potato=after.plots[b.id]
    assert potato.crop==2 and 6<=potato.amount<=12
    assert len(g.actors('hat_returned'))==1
    g.stop()
    g.start()
    g.agree(0)
    assert after.checksum==sync(g).checksum
    assert len(g.actors('hat_returned'))==1
    assert all(e['details']['source']=='primary' for e in g.actors('world_loaded'))
    print('PASS',g.count,'short sack filled three squares, one watering, empty until morning, hat back and potato harvest ready after cold restart',flush=True)

def front_row(g):
    # The same row stands again next morning. Now E cuts it, once, and F
    # has nothing to do there.
    # Mags holds everyone still while the cart rolls in, so hear them out first.
    until(g,phase='day',day=6,timeout=25)
    talk(g,'muddy_wheels')
    aim(g,1,STRAW,185)
    wheat=lambda:sum(v['count'] for v in produce(g.checkpoint()['story'],1) if v['item']=='Wheat')
    had,ready=wheat(),farm(g)
    assert ready.action==REAP and ready.id in (100,101,102),ready
    step(g,1)
    assert not g.actors('wheat_harvested')
    step(g,1,'use')
    sync(g,lambda f:f.id!=ready.id)
    request(g,1,REAP,ready.id)
    assert len(g.actors('wheat_harvested'))==1 and wheat()==had+1
    print('PASS the front row belongs to F in the lesson and to E from the next morning',flush=True)


def check(count, render):
    g=Battle(count,render,story=False)
    g.seed(SPOTS)
    try:
        g.start(['-StoryDay=5'])
        sow(g)
        scarecrow(g)
        harvest(g)
        next_morning(g)
        front_row(g)
    finally:
        g.stop()
    g.check_logs()


if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('count',type=int,choices=(1,4,8))
    parser.add_argument('--render',type=int,default=0)
    args=parser.parse_args()
    check(args.count,args.render)
