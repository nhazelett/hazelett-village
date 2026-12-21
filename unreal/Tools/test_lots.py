"""Two real building days, including full process restarts during deliveries."""
import argparse
import json
import math
from pathlib import Path
import time

from test_story import Trail, agree, saved, until, work

PLAN = json.loads((Path(__file__).resolve().parents[1]/'World/village.json').read_bytes())


def door(key):
    lot = next(v for v in PLAN['lots'] if v['id']==key)
    a = math.radians(lot['facing'])
    d = lot['footprint_cm'][0]/2+PLAN['door_clearance_cm']
    x,y,_ = lot['at_cm']
    return x+d*math.cos(a), y+d*math.sin(a)


def walk(g, seat, x, y, reach=115):
    for _ in range(8):
        sample = g.do(seat,'sample')
        distance = math.dist((sample.x,sample.y),(x,y))
        if distance<=reach:
            return sample
        duration = min(1.6,(distance-min(30,reach/2))/380)
        angle = math.degrees(math.atan2(y-sample.y,x-sample.x))
        g.do(seat,f'walk {duration} {angle}')
        time.sleep(duration+.2)
    raise AssertionError((seat,x,y,sample))


def sample_lots(g, seat):
    serial = g.send(seat,'lots')
    g.wait(seat)
    token = f'LOT_SAMPLE {seat} {serial} '
    for row in reversed(g.children[seat][1].read_text(errors='replace').splitlines()):
        if token in row:
            sign,post,held,*items = row.split(token)[1].split()
            return sign,post,int(held),{x.split(',')[0]:tuple(map(int,x.split(',')[1:])) for x in items}
    raise AssertionError(token)


def compare(g, sign, posted, loads, **lots):
    for seat in g.children:
        expect = sign,posted,loads.get(seat,0),lots
        deadline = time.monotonic()+6
        while True:
            seen = sample_lots(g,seat)
            if seen==expect:
                break
            assert time.monotonic()<deadline, (seat,expect,seen)
            time.sleep(.08)


def seed(g):
    px,py,_=PLAN['stockpile']['at_cm']
    g.seed([(px+dx,py+dy,yaw) for dx,dy,yaw in [(106,-32,95),(-123,102,-74),(106,134,-77),
            (-80,-218,0),(239,-215,0),(-293,-188,100),(-80,324,-60),(103,340,50)]])
    world = saved(g)
    world.update(schema_version=4,gathering=dict(play_seconds=12,stockpile=dict(wood=6,stone=2),sites={}))
    g.save.write_text(json.dumps(world))


def check(count, render):
    g = Trail(count,render,story=False)
    seed(g)
    cabin = door('cabin')
    shed = door('old_shed')
    pile = PLAN['stockpile']['at_cm'][:2]
    try:
        g.start(['-StoryDay=94'])
        agree(g,'bring_lumber',day=94,wood=6)
        compare(g,'cabin','cabin',{},cabin=(0,0,0,0,0))
        g.shot(1)
        work(g,2)
        work(g,2)  # cannot drop it back at the stockpile as a delivery
        until(g,wood=4,score=0)
        work(g,1)
        work(g,3)
        agree(g,'bring_lumber',wood=2,score=0)
        compare(g,'cabin','cabin',{1:2,2:2},cabin=(0,0,0,0,0))
        g.shot(1)
        walk(g,1,cabin[0]+63,cabin[1]-77)
        work(g)
        until(g,2,score=2,need=4)
        g.stop()
        assert saved(g)['story']['bundles']==[0,2,0,0,0,0,0,0]
        g.start()
        agree(g,'bring_lumber',day=94,wood=2,score=2)
        compare(g,'cabin','cabin',{2:2},cabin=(0,2,0,1,0))
        print(f'PASS {count} peers reloaded a half-built frame and guest bundle, one sign, no extra claim or remote drop')
        walk(g,2,cabin[0]+70,cabin[1]+110)
        work(g,2)
        agree(g,'brace_posts')
        compare(g,'-','cabin',{},cabin=(1,4,0,3,0))
        g.shot(1)
        work(g,2)
        agree(g,'pick_shingles')
        for seat in g.children:
            work(g,seat,1+seat%2)
        agree(g,'-',phase='night')
        compare(g,'-','-',{},cabin=(1,4,0,3,0))
        for seat in g.children:
            work(g,seat)
        agree(g,'patch_beams',day=95)
        roof = (2,4,0,3,0)
        compare(g,'-','old_shed',{},cabin=roof,old_shed=(0,0,0,0,0))
        g.shot(1)
        print(f'PASS {count} saw wood from two players, framing by mission, builder off at night, roof on waking')
        for index in range(1,5):
            walk(g,2,pile[0]-166,pile[1]+42,90)
            work(g,2)
            compare(g,'-','old_shed',{2:1},cabin=roof,
                    old_shed=(0,min(2,index-1),max(0,index-3),2 if index>1 else 0,index-1))
            walk(g,2,*shed)
            work(g,2)
            result = (3 if index==4 else 0,min(index,2),max(0,index-2),2,index)
            compare(g,'-','-' if index==4 else 'old_shed',{},cabin=roof,old_shed=result)
            if index==2:
                g.shot(2)
                g.stop()
                g.start()
                agree(g,'patch_walls',wood=0,stone=2)
                compare(g,'-','old_shed',{},cabin=roof,old_shed=result)
        agree(g,'inspect_work',wood=0,stone=0)
        g.shot(2)
        print(f'PASS {count} saw each quarter of the shed restored with reload halfway, two wood and two stone spent')
        for seat in g.children:
            work(g,seat)
        agree(g,'hang_door')
        work(g)
        agree(g,'-',phase='night')
        g.shot(1)
        g.stop()
        last = saved(g)['story']
        g.start()
        agree(g,'-',day=95,phase='night',wood=0,stone=0)
        compare(g,'-','-',{},cabin=(3,4,0,3,0),old_shed=(3,2,2,2,4))
        g.stop()
        assert saved(g)['story']==last
        rows = g.events()
        stages = [e['details']['stage'] for e in rows if e['verb']=='lot_stage' and e['target']=='cabin']
        assert stages==['staked','framed','roofed','finished'], stages
        assert len({e['actor'] for e in rows if e['verb']=='lot_delivery' and e['target']=='cabin'})==2
        assert [e['details']['quarters'] for e in rows if e['verb']=='lot_delivery' and e['target']=='old_shed']==[1,2,3,4]
        for verb,n in [('lot_delivery',6),('bundle_taken',6),('builder_posted',2),('lot_stage',6)]:
            assert len([e for e in rows if e['verb']==verb and e['v']==1])==n,verb
        print(f'PASS {count} reloaded both finished lots on night two, all four stages once, v1 events and contributor mask')
    finally:
        g.stop()
    g.check_logs()


if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('count',type=int,choices=(4,8))
    parser.add_argument('--render',type=int,choices=(0,2),default=0)
    args=parser.parse_args()
    check(args.count,args.render)
