"""Days seven to eleven through real movement, keys, picks, sword and first spell.

test_solo.py continues into play() from the first six days. Run this file by
itself to open an isolated world on one of the later days.
"""
import argparse
import json
import math
import time

from test_forge import RULES as ORE, press as hold
from test_lessons import finish, page, pick, press, talk
from test_lots import door
from test_skills import harvest
from test_story import agree, until, work
from test_thorns import Battle
from test_trail import EDGE
from test_welcome import WORLD, go, route

OFFSET=327680
LAST=json.loads((WORLD/'village.json').read_bytes())['tutorial_days']
# One pick for each choice, counted from zero.
PICKS=dict(pick_hazel=0,pick_mags=1,pick_wren=0,take_oath=1,pick_hall=1,enter_fair=0,pick_object=0)


def book(day):
    return json.loads((WORLD/f'story/day-{day:02}.json').read_bytes())


def spot(info,key):
    t=info['targets'][key]
    return tuple(door(t['lot']) if 'lot' in t else t['at_cm'][:2])


def turn(g,yaw,pitch=-9):
    g.do(1,f'look {pitch} {yaw}')


def stroll(g,point,reach):
    """Walk between the trees. Sidestep when something is in the way."""
    stuck=0
    for _ in range(70):
        b=g.blade(1,op='sample')
        gap=math.dist((b.x,b.y),point)
        if gap<=reach:return b
        if b.health==0:return b
        yaw=math.degrees(math.atan2(point[1]-b.y,point[0]-b.x))
        if stuck:yaw+=[70,-70,115,-115][stuck%4]
        g.do(1,f'walk {min(1.5,max(.2,gap/430)):.2f} {yaw:.1f}')
        time.sleep(min(1.5,max(.2,gap/430))+.12)
        after=g.blade(1,op='sample')
        stuck=stuck+1 if math.dist((after.x,after.y),(b.x,b.y))<25 else 0
    raise AssertionError((point,b))


def arrive(g,point,reach):
    """Walk up to a door. The choice opens on the way and holds the camper still."""
    for _ in range(28):
        if page(g).kind=='choice':return
        now=g.do(1,'sample')
        here=now.x,now.y
        if math.dist(here,point)<=reach:return
        x,y=route(g,1,here,point,reach)
        seconds=max(.12,min(1.4,math.dist(here,(x,y))/380))
        g.do(1,f'walk {seconds} {math.degrees(math.atan2(y-now.y,x-now.x))}')
        time.sleep(seconds+.19)
    raise AssertionError((point,now))


def wood(g):
    if not g.do(1,'sample').view:
        go(g,1,EDGE['at_cm'][:2],221)
        g.do(1,'use',lambda s:s.loading)
        g.wait(1,lambda s:s.view and not s.loading and s.ground)


def village(g):
    if g.do(1,'sample').view:
        g.approach(1)
        g.do(1,'use',lambda s:s.loading)
        g.wait(1,lambda s:not s.view and not s.loading and s.ground)


def fight(g,done,seconds=150):
    """Read the warning colour. Gold gets the shield, red gets a roll."""
    end=time.monotonic()+seconds
    falls=0
    while not done():
        assert time.monotonic()<end,g.read(1)
        b=g.blade(1,op='sample')
        if b.health==0:
            falls+=1
            assert falls<5,'the fight should be fair'
            g.do(1,'rise')
            g.wait(1,lambda s:not s.view and not s.loading and s.ground,60)
            g.do(1,'cancelrise')
            return falls
        foes=[(b.a,b.phase,b.target,b.red,b.ax,b.ay),(b.b,b.other,b.victim,b.spin,b.bx,b.by)]
        live=[f for f in foes if f[0]]
        if not live:
            time.sleep(.2)
            continue
        danger=[f for f in live if f[1]==2 and f[2]==1]
        if danger:
            g.do(1,'dodgered' if danger[0][3] else 'parrygold')
            time.sleep(.7)
            g.do(1,'lower')
            continue
        near=min(live,key=lambda f:math.dist((b.x,b.y),f[4:]))
        gap=math.dist((b.x,b.y),near[4:])
        yaw=math.degrees(math.atan2(near[5]-b.y,near[4]-b.x))
        if gap>225:
            g.do(1,f'walk {min(.7,(gap-170)/430):.2f} {yaw:.1f}')
            time.sleep(min(.7,(gap-170)/430)+.05)
            continue
        turn(g,yaw)
        g.do(1,'tap')
        time.sleep(.2)
    return falls


def stump(g,info):
    before=len(g.actors('boss_defeated'))
    falls=0
    done=lambda:len(g.actors('boss_defeated'))>before
    while not done():
        assert falls<5
        wood(g)
        stroll(g,spot(info,'old_stump'),560)
        g.shot(1)
        falls+=fight(g,done)
    assert len(g.actors('boss_first'))==1
    until(g,focus='walk_home')
    print('PASS the Old Stump fell to sword, shield and roll,',falls,'falls')


def firewood(g,amount):
    """An empty pile means a walk to the pines, the same as it does for a player."""
    felled={e['target'] for e in g.events() if e['verb']=='tree_felled'}
    for tree in ('pine-083','pine-155','pine-153','pine-081','pine-084'):
        if until(g).wood>=amount:return
        if tree in felled:continue
        go(g,1,tree,206)
        harvest(g,1,tree,'tree_felled')
    assert until(g).wood>=amount,until(g)


def step(g,info,row):
    key,kind=row['id'],row['type']
    until(g,focus=key,timeout=20)
    if kind=='defeat':
        stump(g,info)
        return
    deep=info['targets'][row['target']].get('area')=='whisperwood'
    point=spot(info,row['target'])
    reach=info['targets'][row['target']]['radius_cm']*(1 if kind=='go' else .72)  # arriving ends a walk at the edge
    if deep:
        wood(g)
        stroll(g,point,reach)
        if g.read(1).health==0:raise AssertionError('fell on the way to '+key)
    elif kind=='gather':
        village(g)
        for rock in ORE['outcrop'][:2]:
            if until(g).focus!=key:break
            go(g,1,rock,206)
            harvest(g,1,rock,'rock_mined')
        return
    else:
        village(g)
        (arrive if kind=='choose' else go)(*((g,point,reach) if kind=='choose' else (g,1,point,reach)))
    if kind=='go':return
    if kind=='choose':
        count=len(row.get('options') or ())
        chosen=PICKS[key]
        assert page(g,kind='choice',total=count).total==count
        pick(g,chosen,count)
        if row.get('confirm'):
            # Nothing is decided by the first yes.
            time.sleep(.3)
            assert until(g).focus==key
            g.shot(1)
            press(g)
        return
    if kind=='together':
        if key=='sharpen':go(g,1,(-6720,-990),112)
        hold(g,[1])
        until(g,hands=1)
        g.shot(1)
        end=time.monotonic()+row['seconds']*2+9
        while until(g).focus==key:
            assert time.monotonic()<end,key
            time.sleep(.2)
        hold(g,[1],False)
        return
    if kind=='deliver':
        now=until(g)
        if row['material']=='wood':firewood(g,now.need-now.score)
        end=time.monotonic()+300
        while until(g).focus==key:
            assert time.monotonic()<end,until(g)
            go(g,1,'pile',227)
            work(g)
            go(g,1,point,reach)
            work(g)
        return
    if key=='cast_first':
        work(g)
        time.sleep(.3)
        assert until(g).focus==key,'F must not count as doing it on purpose'
        p=g.blade(1,op='sample')
        turn(g,math.degrees(math.atan2(point[1]-p.y,point[0]-p.x)))
        g.shot(1)
        g.do(1,'cast')
        time.sleep(.25)
        g.shot(1)
        assert len(g.actors('spell_cast'))==1
        return
    work(g)


def play(g,day):
    info=book(day)
    until(g,day=day,phase='day',timeout=30)
    for m in info['missions']:
        until(g,focus=m['steps'][0]['id'],timeout=20)
        village(g)
        talk(g,m['id'])
        for row in m['steps']:
            if row['type']=='talk':continue
            step(g,info,row)
            g.floor=g.__dict__.get('floor') or row['id']=='heave'
            print('PASS',day,row['id'],flush=True)
        finish(g,m['id'],card='job_card' in m)
        g.shot(1)
    village(g)
    agree(g,'-',day=day,phase='night')
    g.shot(1)
    check(g,day)
    print('PASS day',day,info.get('entrance'),flush=True)


def check(g,day):
    state=g.checkpoint()
    me=state['players']['local-1']
    if day==8:
        assert me['bonus_health']==5 and me['keen_until']>0
    if day==9:
        assert me['specialty']=='building' and len(g.actors('oath_taken'))==1
        assert not any(lot['id']=='tobin_home' for lot in state['story']['lots'])
    if day==10:
        assert me['hazels']>=30 and len(g.actors('ribbon_won'))==len(g.actors('item_sold'))==1
    if day==11:
        assert me['school']=='matchstick' and len(g.actors('school_chosen'))==1


def sleep(g,day):
    info=book(day)
    t=info['targets'][info['bed']]
    go(g,1,t['at_cm'][:2],t['radius_cm']-24)
    work(g)
    until(g,phase='sleep')


def run(first,render):
    g=Battle(1,render,story=False)
    g.floor=first>9
    try:
        g.start([f'-StoryDay={first}'])
        for day in range(first,LAST+1):
            play(g,day)
            sleep(g,day)
            until(g,phase='day' if day<LAST else 'morning',day=min(day+1,LAST),timeout=25)
        # Everything the later days gave must come back from disk.
        g.stop()
        g.start()
        until(g,phase='morning',day=LAST,finished=1)
        for day in range(max(8,first),LAST+1):check(g,day)
        assert g.blade(1,op='sample').health>100-40
        print('PASS oath, spell, coins, extra health and edge survived a cold restart')
    finally:
        g.stop()
    g.check_logs()


if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('--first',type=int,choices=range(7,LAST+1),default=7)
    parser.add_argument('--render',type=int,choices=(0,1),default=0)
    args=parser.parse_args()
    run(args.first,args.render)
