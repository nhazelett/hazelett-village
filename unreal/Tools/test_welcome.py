"""Local Unreal play through the family's first evenings, including two cold restarts."""
import argparse
from collections import namedtuple
import json
import math
from pathlib import Path
import time

from play import ROOT
from test_homecoming import check_words
from test_lots import PLAN, door, sample_lots
from test_skills import harvest
from test_story import Trail, agree, saved, until, work

Town = namedtuple('Town','inspected front back porch lean pace movie dye homes')
WORLD = Path(__file__).resolve().parents[1]/'World'
PAGES = [json.loads((WORLD/f'story/day-{day:02d}.json').read_bytes()) for day in (1,2)]
POINTS = {k:door(t['lot']) if 'lot' in t else t['at_cm'][:2] for page in PAGES for k,t in page['targets'].items()}
POINTS['pile'] = PLAN['stockpile']['at_cm'][:2]
SCENERY=json.loads((WORLD/'clearing.json').read_bytes())['objects']
for obj in SCENERY:
    x,_,z = obj['pos']
    POINTS[obj['id']] = -z*100, x*100


def town(g, seat=1):
    serial = g.send(seat,'town')
    g.wait(seat)
    token = f'TOWN_SAMPLE {seat} {serial} '
    for row in reversed(g.children[seat][1].read_text(errors='replace').splitlines()):
        if token in row:
            values = row.split(token)[1].split()
            return Town(*map(int,values[:6]),float(values[6]),values[7],tuple(values[8:]))
    raise AssertionError(token)


def together(g, **fields):
    for seat in g.children:
        end = time.monotonic()+8
        while True:
            here = town(g,seat)
            if all(getattr(here,k)==v for k,v in fields.items()):
                break
            assert time.monotonic()<end, (fields,here)
            time.sleep(.08)


def route(g, seat, start, end, reach):
    """Plan ordinary movement around colliders. Replan after every real input."""
    import heapq
    solids = [(0,0,143), (264,48,105), (264,-100,105), (*PLAN['fire_basket']['at_cm'][:2],86)]
    for key in ('lane_a','lane_b','lane_c','lane_d'):
        solids.append((*POINTS[key],73))
    for other in g.children:
        if other!=seat:
            s = g.wait(other)
            solids.append((s.x,s.y,91))
    for obj in SCENERY:
        if obj['kind'] in ('pine','boulder'):
            radius = 30 if obj['kind']=='pine' else 72
            solids.append((*POINTS[obj['id']],radius*obj.get('scale',1)+49))
    # Pre-index only the portion of the map the test will use.
    boxes = {}
    for x,y,r in solids:
        for i in range(int((x-r)//300),int((x+r)//300)+1):
            for j in range(int((y-r)//300),int((y+r)//300)+1):
                boxes.setdefault((i,j),[]).append((x,y,r*r))
    def free(p):
        a,b=p
        return PLAN['district']['west_edge_cm']+80<a<2880 and abs(b)<2880 and all((a-x)**2+(b-y)**2>=r for x,y,r in boxes.get((a//300,b//300),()))
    def visible(p):
        n=math.ceil(math.dist(p,start)/22)
        return all(free((start[0]+(p[0]-start[0])*i/n,start[1]+(p[1]-start[1])*i/n)) for i in range(2,n+1))
    # Anchor the search to the world. A grid that follows the camper can
    # alternately reveal and hide the narrow gap beside the hearth.
    todo=[(0.,0.,start)]
    best={start:0}
    back={}
    while todo:
        _,cost,point=heapq.heappop(todo)
        if cost>best[point]:
            continue
        if math.dist(point,end)<=reach*.90:
            while back.get(point)!=start and not visible(point):
                point=back[point]
            return point
        anchor=(50*round(point[0]/50),50*round(point[1]/50))
        for dx in (-50,0,50):
            for dy in (-50,0,50):
                child=anchor[0]+dx,anchor[1]+dy
                total=cost+math.dist(point,child)
                if total>=best.get(child,math.inf) or not free(child):
                    continue
                best[child]=total
                back[child]=point
                heapq.heappush(todo,(total+math.dist(child,end),total,child))
    return end


def go(g,seat,where,reach=163,pace=380):
    end=POINTS[where] if isinstance(where,str) else where
    now=g.do(seat,'sample')
    stuck=0
    for _ in range(28):
        start=now.x,now.y
        if math.dist(start,end)<=reach and now.ground:
            return now
        x,y=route(g,seat,start,end,reach)
        yaw=math.degrees(math.atan2(y-now.y,x-now.x))
        duration=max(.12,min(2.6,math.dist(start,(x,y))/pace))
        if stuck:
            yaw+=[101,-125,160,70][(stuck-1)%4]
            duration=.42
        g.do(seat,f'walk {duration} {yaw}')
        time.sleep(duration+.19)
        now=g.do(seat,'sample')
        stuck=stuck+1 if math.dist((now.x,now.y),start)<26 else 0
    raise AssertionError((seat,where,now))


def snap(g, yaw, pitch=-9):
    if g.render:
        g.do(1,f'look {pitch} {yaw}')
        time.sleep(.56)
        g.shot(1)


def movie(g, run, split, watch):
    for seat in g.children:
        g.wait(seat,lambda s:s.story and s.take==run,timeout=10)
        t = town(g,seat).movie
        assert (t>=50)==split, (run,seat,t)
    check_words(g,(ROOT/'Homecoming.txt').read_bytes())
    print(f'PASS all 41 captions match the host across {len(g.children)} player screens, take {run}')
    if watch:
        for t in ([53,59,68,83,95,112,125] if split else [5,15,34,44]):
            deadline = time.monotonic()+55
            while town(g).movie<t:
                assert time.monotonic()<deadline
                time.sleep(.26)
            g.shot(1)
    else:
        for seat in g.children:
            g.do(seat,'skip')
    for seat in g.children:
        g.wait(seat,lambda s:not s.story and s.take==run,timeout=38)
    print(f'PASS opening run {run}, ' + ('played through' if watch else 'everyone could skip'))


def check(count, render, watch):
    g = Trail(count,render,story=False)
    partner = min(2,count)
    try:
        g.start(['-StoryDay=1'])
        agree(g,'meet_bramble',day=1,phase='day',wood=0)
        snap(g,-10)
        assert not g.do(1,'sample').take
        go(g,1,(118,169),105)
        snap(g,-42)
        g.do(1,'key F down')
        until(g,focus='ten_wood')
        g.do(1,'key F up')
        for tree in ('clearing-pine-west','pine-003','clearing-pine-east'):
            go(g,partner,tree,213)
            harvest(g,partner,tree,'tree_felled')
        until(g,focus='feed_fire')
        go(g,partner,'fire',221)
        work(g,partner)
        until(g,focus='first_load')
        for step in ['first_load','first_load','last_board']:
            go(g,partner,'pile',227)
            work(g,partner)
            assert until(g,partner,focus=step).current==step
            go(g,partner,'walls',231)
            work(g,partner)
            if step=='first_load' and until(g).current=='first_wall':
                go(g,1,'walls',229)
                work(g,1)
                if partner!=1:
                    work(g,partner)
                until(g,hands=1 if partner==1 else 3)
                snap(g,180)
                until(g,focus='last_board')
        until(g,focus='build_bed')
        go(g,1,'earth')
        work(g)
        until(g,focus='seed_pouch')
        for seat in g.children:
            go(g,seat,'old_man',264)
            g.do(seat,'key F down')
            g.do(seat,'key F up')
            if seat!=count:
                until(g,seat,score=1)
            # Leave room beside the banjo for the next guest.
            if seat>1:
                go(g,seat,(463+seat*106,-216 if seat%2 else 152),159)
        agree(g,'lamp_a')
        print(f'PASS {count} campers from fresh spawn, three trees, fire, shared wall, completed cabin, garden and individual pouches')
        for letter in 'abcd':
            until(g,focus='lamp_'+letter)
            go(g,1,'lane_'+letter,178)
            if letter=='d':
                snap(g,80)
            work(g)
        movie(g,1,False,watch)
        agree(g,'-',day=1,phase='night')
        snap(g,-98)
        for seat in g.children:
            go(g,seat,'blanket',324)
            work(g,seat)
            if seat<count:
                until(g,beds=(1<<seat)-1)
        movie(g,2,True,watch)
        agree(g,'claim_home',day=2)
        work(g,partner)
        until(g,partner,score=0)
        assert not town(g).homes
        print('PASS the fire stays clear and neither half of the opening ran early')
        for seat in g.children:
            a = (seat-1)*math.pi/4
            go(g,seat,(-2010*math.cos(a),2010*math.sin(a)),176)
            work(g,seat)
            if seat!=count:
                until(g,seat,score=1)
            if seat==1:
                snap(g,180)
        agree(g,'town_plan')
        initial=town(g)
        assert len(initial.homes)==count and len(set(h.split(',')[-1] for h in initial.homes))==count, initial
        together(g,homes=initial.homes)
        g.stop()
        assert len(saved(g)['story']['homes'])==count
        g.start()
        agree(g,'town_plan',day=2)
        check_words(g,(ROOT/'Homecoming.txt').read_bytes())
        together(g,homes=initial.homes)
        for seat in {1,partner}:
            go(g,seat,'tailgate',238)
        work(g)
        until(g,focus='band_post')
        px,py=POINTS['pile']
        go(g,1,(px-110,py-78),72)
        work(g)
        together(g,front=1,back=0)
        assert town(g).pace==PLAN['post']['solo_cm_s']
        if count>1:
            go(g,partner,(px-97,py+83),74)
            work(g,partner)
            together(g,front=1,back=partner)
            actor=g.do(partner,'sample')
            x,y=door('band_house')
            seconds=(math.dist((actor.x,actor.y),(x,y))-119)/PLAN['post']['pair_cm_s']
            yaw=math.degrees(math.atan2(y-actor.y,x-actor.x))
            for seat in (1,partner):
                assert town(g,seat).pace==PLAN['post']['pair_cm_s']
                g.send(seat,f'walk {seconds} {yaw}')
            time.sleep(seconds+.24)
            together(g,front=1,back=partner)
            work(g,partner)
        else:
            go(g,1,'music',204,PLAN['post']['solo_cm_s'])
            work(g,1,2)
        until(g,focus='steady_wall')
        together(g,porch=-1)
        print(f'PASS all {count} names and stakes survive restart, checked carry speed and road end down first')
        go(g,1,'new_wall',216)
        g.do(1,'key F down')
        until(g,hands=1)
        time.sleep(.87)
        g.do(1,'key F up')
        mark=until(g,hands=0)
        slipped=1000-1000*mark.score//mark.need
        assert 0<slipped<1000
        together(g,lean=slipped)
        snap(g,40)
        work(g)
        until(g,focus='pick_ribbon')
        for seat in g.children:
            go(g,seat,'ribbons',264)
            work(g,seat,1+(seat-1)%4)
            if seat!=count:
                until(g,seat,score=1)
            if seat>1:
                go(g,seat,(410+seat*155,-301 if seat%2 else 338),171)
        dye='12341234'[:count].ljust(8,'0')
        together(g,dye=dye)
        for letter in 'abcd':
            until(g,focus='flag_'+letter)
            go(g,1,'pin_'+letter,166)
            work(g)
        agree(g,'-',day=2,phase='night')
        snap(g,-43,-5)
        end=time.monotonic()+110
        while town(g).inspected!=count:
            assert time.monotonic()<end
            time.sleep(.5)
        together(g,inspected=count,lean=slipped,dye=dye,porch=-1)
        g.stop()
        state=saved(g)['story']
        assert state['day']==2 and state['phase']=='night' and state['lean']==slipped
        g.start()
        agree(g,'-',day=2,phase='night')
        together(g,inspected=count,lean=slipped,dye=dye,homes=initial.homes,porch=-1)
        for seat in g.children:
            lots=sample_lots(g,seat)[3]
            assert {k:r[0] for k,r in lots.items()}=={'cabin':3,'band_house':1,'cottage':1}
        events=g.events()
        for v,n in [('mission_started',8),('mission_done',8),('day_ended',2),('opening_started',2),
                    ('homestead_staked',count),('mailbox_admired',count),('wall_slipped',1),('porch_set',1)]:
            assert sum(e['verb']==v and e['v']==1 for e in events)==n,v
        for key in ('seed_pouch','pick_ribbon','claim_home'):
            assert sum(e['verb']=='step_done' and e['target']==key for e in events)==count
        assert not any(e['verb']=='world_loaded' and e['details']['source']!='primary' for e in events)
        print(f'PASS {count} real peers through second night, eight missions, {count} mailbox visits, lean {slipped}/1000, colours {dye}, reload and event counts')
        if render:
            logs=''.join(p.read_text(errors='replace') for p in g.logs)
            for token in ('VILLAGER VillageBramble motion=Bramble','VILLAGER VillageHale motion=VillageHale',
                          'VILLAGER VillageHale motion=VillageWalk1','OPENING ready duration=129.0'):
                assert token in logs,token
            print('PASS private Bramble, cinematic and walking Mayor on the shared rig in the illustrated build')
    finally:
        g.stop()
    g.check_logs()
    # A fresh cook must pick up the same input classes as the editor.
    for log in g.logs:
        assert 'LogEnhancedInput: Error:' not in log.read_text(errors='replace'), log
    print(f'PASS {len(g.logs)} game launches without input errors')


if __name__=='__main__':
    p=argparse.ArgumentParser()
    p.add_argument('count',type=int,choices=(1,4,8))
    p.add_argument('--render',type=int,default=0)
    p.add_argument('--watch',action='store_true')
    a=p.parse_args()
    check(a.count,a.render,a.watch)
