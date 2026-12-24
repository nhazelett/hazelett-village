"""Hear a new solo without a jump on each tree, then a four-seat festival."""
import argparse
import math
import re
import time

from test_days import Battle, go, play, until
from test_lessons import talk
from test_welcome import harvest


class Band(Battle):
    # NonRealtimeAudio takes its delta once at startup. Match its
    # 1/30 s step so rendered music and measured poses stay together.
    frame_limit=30
    # Record the host. A joining guest needs a real device clock, since
    # an offline render advances by one fixed step even on a long frame.
    realtime_guests=True

    def launch(self,seat,extras=()):
        super().launch(seat,[*extras,'-DuetPeers'])


def report(g,seat=1):
    proc,log=g.children[seat]
    assert proc.poll() is None
    return log.read_text(encoding='utf8',errors='replace')


def starts(g,day,seat=1):
    return [s.split('BAND start ',1)[1] for s in report(g,seat).splitlines() if f'BAND start day={day} ' in s]


def in_time(g,seconds):
    last=g.do(1,'sample').song
    deadline=time.monotonic()+25
    while last<seconds:
        assert time.monotonic()<deadline,last
        time.sleep(.085)
        last=g.do(1,'sample').song


def posed(g,seat):
    pattern=r'BAND sample=([\d.]+) set=(\d+) voices=(\d+) prop=([\d.-]+) pitch=([\d.]+) clem=([\d.-]+),([\d.-]+) bramble=([\d.-]+),([\d.-]+) bass=([\d.-]+),([\d.-]+)'
    return [tuple(map(float,row)) for row in re.findall(pattern,report(g,seat))]


def faces(g):
    parts=posed(g,1)
    assert any(18<=x[0]<=32 for x in parts),parts[:2]
    assert any(2<=x[0]<=10 for x in parts),parts[:2]
    for row in parts:
        at,_,active,prop,pitch,cx,cy,bx,by,tx,ty=row
        assert (cx,cy,bx,by,tx,ty)==(264,-100,264,48,202,188),row
        if 2<=at<=10:
            assert prop<.001,row
        if 18<=at<=32:
            assert prop>.99 and active==111 and pitch==1.,row
    print('PASS three seats at the fire, fiddle put away through the rest, playing at the entrance')


def first():
    g=Band(1,1,story=False)
    try:
        g.start(['-StoryDay=1'])
        until(g,day=1,phase='day',focus='meet_bramble')
        go(g,1,(118,169),105)
        g.do(1,'look -9 -42')
        g.shot(1)
        g.audio(1)
        talk(g,'first_fire')
        until(g,focus='ten_wood')
        for tree in ('clearing-pine-west','pine-003','clearing-pine-east'):
            go(g,1,tree,213)
            harvest(g,1,tree,'tree_felled')
            print('Tree down at',g.do(1,'sample').song,flush=True)
        until(g,focus='feed_fire')
        go(g,1,'fire',221)
        time.sleep(1.6)
        seq=starts(g,1)
        assert len(seq)==1 and 'from=0.0000' in seq[0] and 'solo=1' in seq[0],seq
        bars=posed(g,1)
        assert len(bars)>=10 and all(row[2]==100 and row[4]==1. for row in bars),bars[-3:]
        assert all(a[0]<b[0] for a,b in zip(bars,bars[1:]))
        print('PASS three trees and one solo start',seq[0])
    finally:
        g.stop()
    g.check_logs()


def music(g):
    for seat in g.children:
        until(g,seat,day=10,phase='night',timeout=60)
    time.sleep(3)
    rows=[]
    for seat in range(1,g.render+1):
        seq=starts(g,10,seat)
        assert len(seq)==1 and 'bass=1' in seq[0] and 'house=0' in seq[0],seq
        if seat==1:
            assert 'from=0.0000' in seq[0],seq
        else:
            assert float(re.search(r'from=([0-9.]+)',seq[0])[1])>1.,seq
        p=re.findall(r'DUET_SYNC epoch=([\d.-]+) sample=([\d.]+) timestamp=([\d.]+)',report(g,seat))
        assert len(p)>=2
        rows.append(tuple(map(float,p[-1])))
        print('Music',seat,seq[0],rows[-1][:2],flush=True)
    offsets=[at-wall for epoch,at,wall in rows]
    assert len({row[0] for row in rows})==1 and max(offsets)-min(offsets)<.20,rows
    print(f'PASS {g.count} seats, {g.render} rendered, late join within {max(offsets)-min(offsets):.3f} seconds')


def festival():
    g=Band(1,2,story=False)
    g.floor=True
    try:
        g.start(['-StoryDay=10'])
        play(g,10)
        go(g,1,(-410,-188),108)
        g.do(1,'look -7 19')
        g.shot(1)
        in_time(g,18)
        g.shot(1)
        g.audio(1)
        g.shot(1)
        for seat in (2,3,4):
            g.launch(seat)
            g.wait(seat,lambda s:s.ground,120)
        g.count=4
        until(g,present=15,phase='night',timeout=60)
        music(g)
        faces(g)
        g.do(1,'save')
        g.stop()
        g.start()
        until(g,present=15,phase='night',timeout=60)
        music(g)
        g.shot(1)
        assert len(g.actors('ribbon_won'))==1
        assert all(e['details']['source']=='primary' for e in g.events() if e['verb']=='world_loaded')
        print('PASS four festival seats and one ribbon after cold restart')
    finally:
        g.stop()
    g.check_logs()


if __name__=='__main__':
    cli=argparse.ArgumentParser()
    cli.add_argument('show',choices=['solo','festival'])
    args=cli.parse_args()
    (first if args.show=='solo' else festival)()
