"""Day four with real post contacts, bow aim, simulated keys and saved worlds."""
import argparse
from test_lessons import talk, finish, film
from collections import namedtuple
import json
import math
import time

from test_lots import door, sample_lots
from test_story import agree, saved, until, work
from test_thorns import Battle
from test_trail import EDGE
from test_welcome import WORLD, go, snap

DATA=json.loads((WORLD/'hunt.json').read_bytes())
PAGE=json.loads((WORLD/'story/day-04.json').read_bytes())
POST,WREN,LESSON,BED=(PAGE['targets'][k]['at_cm'][:2] for k in ['quintain','feathers','lesson',PAGE['bed']])
PAGE_STUDY=next(s['seconds'] for m in PAGE['missions'] for s in m['steps'] if s['id']=='watch_hare')
GATE=EDGE['at_cm'][:2]
Player=namedtuple('Player','owner name bow hits block roll contest rounds score post medal mark bow_medal goods drawn')
Animal=namedtuple('Animal','finder taken studied wounds gone away fine coat')
Hunt=namedtuple('Hunt','elapsed perch trail players animals stock')


def field(g,seat=1):
    n=g.send(seat,'hunt')
    g.wait(seat)
    token=f'HUNT_SAMPLE {seat} {n} '
    for line in reversed(g.children[seat][1].read_text(errors='replace').splitlines()):
        if token in line:
            head,wild,stock=line.split(token)[1].split(' |')
            clock,perch,trail,*rows=head.split()
            players={}
            for i,row in enumerate(rows,1):
                owner,name,*values=row.split(',')
                players[i]=Player(owner,name,*map(int,values))
            animals={}
            for row in wild.split():
                key,finder,*values=row.split(',')
                animals[key]=Animal(finder,*map(int,values))
            return Hunt(float(clock),int(perch),int(trail),players,animals,stock.split())
    raise AssertionError(token)


def watch(g,seat,condition,timeout=10):
    end=time.monotonic()+timeout
    while True:
        state=field(g,seat)
        if condition(state):
            return state
        assert time.monotonic()<end,(seat,state.players[seat],state.animals['lesson'],g.seen[seat])
        time.sleep(.09)


def face(g,seat,point):
    p=g.do(seat,'sample')
    yaw=math.degrees(math.atan2(point[1]-p.y,point[0]-p.x))
    g.do(seat,f'look -9 {yaw}')
    return yaw


def spin(g,seat,outcome):
    go(g,seat,POST,196)
    watch(g,seat,lambda f:f.elapsed>DATA['teaching']['turn_s']+.07)
    face(g,seat,POST)
    before=len(g.actors('post_return'))
    g.do(seat,'post'+outcome)
    if seat==1:
        g.shot(1)
    end=time.monotonic()+4
    while len(g.actors('post_return'))==before and time.monotonic()<end:
        time.sleep(.08)
    g.do(seat,'lower')
    returns=g.actors('post_return')[before:]
    result='roll' if outcome=='away' else outcome
    assert len(returns)==1 and returns[0]['actor']==f'local-{seat}' and returns[0]['details']['result']==result, (seat,outcome,returns,g.seen[seat])


def weapons(g,guest):
    agree(g,'take_sword',day=4)
    talk(g,'swords')
    g.do(guest,'bow')
    g.do(guest,'claim spin_post')
    g.do(guest,'tap')
    assert not g.actors('sword_attack') and not g.actors('bow_fired')
    for seat in g.children:
        go(g,seat,PAGE['targets']['fire']['at_cm'][:2],565)
        work(g,seat)
        if seat==guest:
            # The pop-up a camper sees the moment the sword is theirs.
            g.do(seat,'name')
            if seat<=g.render:
                time.sleep(.4)
                g.shot(seat)
            g.do(seat,'named Reed')
    agree(g,'spin_post')
    g.do(guest,'claim spin_post')
    until(g,guest,score=0)
    assert field(g,guest).players[guest].name=='Reed'
    for seat in tuple(g.children):
        spin(g,seat,'clip')
        if seat==1:
            until(g,score=1)
            g.stop()
            g.start()
            agree(g,'spin_post')
            until(g,score=1)
            for peer in g.children:
                assert field(g,peer).players[1].hits==1
            print('PASS host restart during the first post lesson, no progress from F or a forged request')
        spin(g,seat,'block')
        spin(g,seat,'away' if seat<=2 else 'roll')
        assert field(g,seat).players[seat].roll
        if seat<=2:
            p=g.do(seat,'sample')
            assert math.dist((p.x,p.y),POST)>DATA['teaching']['radius_cm'],p
            print('PASS early roll beyond practice radius still credited for player',seat)
        if seat==g.count:
            finish(g,'swords',card=True)
            film(g,'prints')
        go(g,seat,(50+123*((seat-1)%4),-658+135*((seat-1)//4)),111)
        print('PASS post hits, clip, timed shield and timed roll for player',seat)
    agree(g,'feather_map')


def follow(g,guest):
    go(g,guest,WREN,196)
    face(g,guest,WREN)
    g.shot(guest)
    talk(g,'prints')
    agree(g,'watch_hare')
    assert field(g,guest).perch==1
    g.shot(guest)
    # Walk to the path between the boulders before sprinting at the hare.
    go(g,guest,(-245,1460),80)
    yaw=face(g,guest,LESSON)
    g.do(guest,'run')
    g.do(guest,f'walk .41 {yaw}')
    time.sleep(.56)
    g.do(guest,'slow')
    watch(g,guest,lambda h:h.animals['lesson'].away)
    assert [e['target'] for e in g.actors('animal_bolted')]==['lesson']
    until(g,guest,focus='watch_hare')
    watch(g,guest,lambda h:not h.animals['lesson'].away)
    go(g,guest,LESSON,315)
    face(g,guest,LESSON)
    # Standing nearby is not studying. The hare has to be picked out first.
    time.sleep(PAGE_STUDY+1)
    until(g,guest,focus='watch_hare',score=0)
    g.do(guest,'lock')
    g.shot(guest)
    agree(g,'take_bow')
    assert len(g.actors('animal_bolted'))==1
    assert [e['target'] for e in g.actors('animal_locked')]==['lesson']
    print('PASS running straight at the hare spooked it. Walking and watching for three seconds earned its page')
    for seat in g.children:
        go(g,seat,WREN,220)
        work(g,seat)
        if seat!=guest:
            go(g,seat,(50+seat*131,1200),100)
    agree(g,'waystone')
    finish(g,'prints')
    talk(g,'light_the_path')
    g.do(guest,'bow')
    watch(g,guest,lambda h:h.players[guest].drawn)
    g.do(guest,'aim lesson fire')
    assert not g.actors('animal_hit')
    g.do(guest,'trial')
    watch(g,guest,lambda h:h.players[guest].contest==1)
    time.sleep(.59)
    for i in range(39):
        if g.render and not i:
            g.do(guest,'aim mark')
            g.shot(guest)
        g.do(guest,'aim mark fire')
        a=field(g,guest).players[guest]
        if not a.contest:
            break
        time.sleep(.61)
    assert a.bow_medal and a.mark and a.rounds==DATA['challenge']['rounds'],a
    print("PASS Wren's Mark used real moving targets, score",a.mark)
    go(g,guest,(702,-536),103)
    g.do(guest,'aim hare')
    time.sleep(.62)
    g.shot(guest)
    g.do(guest,'aim hare fire')
    f=watch(g,guest,lambda h:h.animals['hare'].gone)
    assert f.animals['hare'].taken==1 and f.animals['hare'].finder==f.players[guest].owner
    assert len(g.actors('animal_hit'))==1 and len(g.actors('creature_taken'))==1
    assert len(f.stock)==2 and all(any(line.startswith(m+',') for line in f.stock) for m in ['Hare_meat','Soft_fur'])
    g.do(guest,'bow')
    time.sleep(.31)
    for seat in g.children:
        h=field(g,seat)
        assert not h.trail and h.stock==f.stock and h.players[guest].bow_medal==a.bow_medal
    g.stop()
    before=saved(g)
    h=before['story']['hunt']
    person=h['players'][guest-1]
    assert person['owner']==before['players'][f'local-{guest}']['name'] and person['sword']=='Reed'
    assert before['players'][f'local-{guest}']['skills']['hunting']['xp']>0
    assert person['mark']['medal']==a.bow_medal
    assert len(h['stock']['goods'])==2 and len(person['bag']['goods'])==a.goods+int('trophy' in g.actors('creature_taken')[0]['details'])
    g.start()
    agree(g,'waystone')
    for seat in g.children:
        h=field(g,seat)
        assert h.animals['hare'].taken==1 and h.stock==f.stock
        assert h.animals['hare'].finder==f.players[guest].owner
        for i,p in h.players.items():
            for key in ['owner','name','bow','hits','block','roll','post','medal','mark','bow_medal','goods']:
                assert getattr(p,key)==getattr(f.players[i],key),(key,p,f.players[i])
    assert g.checkpoint()['story']['hunt']['players'][guest-1]==person
    print('PASS one arrow, shared meat and fur, any trophy in the personal bag, finder, sword name and the medal after a reload')
    if g.render:
        for op in ['journal','page','page','journal']:
            g.do(1,op)
            g.shot(1)


def clear(g):
    g.blade(1,lambda s:s.lock!=0,op='focus')
    g.do(1,'walk 2.87 -9')
    g.blade(1,lambda s:s.phase==2 or s.other==2)
    g.shot(1)
    g.blade(1,lambda s:s.action==6,op='press')
    g.do(1,'release')
    foe=g.blade(1,lambda s:min(s.a,s.b)<35)
    for _ in range(36):
        if not foe.a and not foe.b:
            break
        assert foe.health,foe
        if not foe.lock:
            g.blade(1,op='focus')
        foe=g.blade(1,op='tap')
        time.sleep(.14)
    g.consensus(0,0,0)
    assert not any(e['details'].get('action')=='light_4' for e in g.actors('sword_attack'))
    assert len(g.actors('thornling_defeated'))==2


def forest(g):
    for seat in g.children:
        go(g,seat,GATE,232)
        if seat==1:
            g.do(1,'use')
            assert not g.do(1,'sample').loading and not g.actors('area_entered')
            snap(g,90)
        work(g,seat)
        if seat!=g.count:
            assert not field(g,seat).trail
            go(g,seat,(-623-110*seat,2083),99)
    agree(g,'clear_glade')
    assert len(g.actors('rune_lit'))==g.count
    assert not field(g,1).trail
    finish(g,'light_the_path')
    talk(g,'glade')
    for seat in g.children:
        assert field(g,seat).trail
    go(g,1,GATE,221)
    g.do(1,'claim clear_glade')
    until(g,score=0)
    g.do(1,'use',lambda s:s.loading)
    g.agree(1)
    clear(g)
    for seat in g.children:
        until(g,seat,focus='leave_glade')
    g.do(1,'claim leave_glade')
    until(g,focus='leave_glade')
    g.approach(1)
    g.do(1,'use',lambda s:s.loading)
    agree(g,'hear_the_trio')
    go(g,1,door('band_house'),PAGE['targets']['band']['radius_cm'])
    until(g,phase='dusk')
    finish(g,'glade',card=True)
    if g.render:
        face(g,1,door('band_house'))
        g.shot(1)
        time.sleep(1.65)
        g.shot(1)
    until(g,phase='night',timeout=DATA['procession_s']+12)
    agree(g,'-',phase='night')
    if g.render:
        go(g,1,(-301,407),95)
        yaw=face(g,1,door('band_house'))
        snap(g,yaw,4)
        go(g,1,(-417,-189),155)
        snap(g,31,-3)
    for seat in g.children:
        assert sample_lots(g,seat)[3]['band_house'][0]==3
    g.stop()
    g.start()
    agree(g,'-',day=4,phase='night')
    for seat in g.children:
        assert field(g,seat).trail and sample_lots(g,seat)[3]['band_house'][0]==3
    for action,count in [('sword_received',g.count),('bow_received',g.count),('mission_done',4),
                         ('medal_earned',1),('briefing_heard',4),('job_card_seen',2),('day_ended',1),('area_entered',1),('area_left',1)]:
        assert sum(e['game_day']==4 for e in g.actors(action))==count,action
    assert all(e['v']==1 for e in g.events())
    assert all(e['details']['source']=='primary' for e in g.actors('world_loaded'))
    print('PASS',g.count,'players, every rune required at the border, two real Thornlings, return and completed Band House through night four and reload')


def check(count,render):
    g=Battle(count,render,story=False)
    guest=min(count,2)
    try:
        g.start(['-StoryDay=4'])
        weapons(g,guest)
        follow(g,guest)
        forest(g)
    finally:
        g.stop()
    g.check_logs()


if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('count',type=int,choices=(1,4,8))
    parser.add_argument('--render',type=int,default=0)
    args=parser.parse_args()
    check(args.count,args.render)
