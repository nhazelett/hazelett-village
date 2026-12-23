"""Exercise the conversation and card controls on an isolated, playable save."""
import argparse
from collections import namedtuple
import json
import time

from test_story import until
from test_trail import Trail, ROOT

Page=namedtuple('Page','mission kind line total selected zoom blocked offer x y near ready')


def page(g, seat=1, **want):
    end=time.monotonic()+15
    while True:
        n=g.send(seat,'lesson')
        g.wait(seat)
        token=f'LESSON_SAMPLE {seat} {n} '
        latest=next(s for s in reversed(g.children[seat][1].read_text(errors='replace').splitlines()) if token in s)
        fields=latest.split(token)[1].split()
        result=Page(*(v if i in (0,1,7) else float(v) if i in (5,8,9) else int(v) for i,v in enumerate(fields)))
        if all(getattr(result,k)==v for k,v in want.items()):return result
        assert time.monotonic()<end,(want,result)
        time.sleep(.06)


def press(g,key='f',seat=1):
    g.do(seat,'read '+key)
    time.sleep(.09)


def visit(g,seat=1,other=None):
    from test_welcome import go
    go(g,seat,'old_man',184)
    g.do(seat,'key G down')
    g.do(seat,'key G up')
    page(g,seat,kind='speech',mission='visit',blocked=1)
    if seat<=g.render:
        page(g,seat,zoom=1)
        g.shot(seat)
    if other:
        assert page(g,other).kind=='none'
        assert page(g,other).zoom==0 and not page(g,other).blocked
    press(g,'esc',seat)
    page(g,seat,kind='none',blocked=0,zoom=0)
    print('PASS close-up and return for player',seat,'while visiting Bramble')


def show(g,kind,wait=.55):
    if g.render:
        time.sleep(wait)
        g.shot(1)
        print('PHOTO',kind,g.sequence)


def scenes():
    found={}
    for path in sorted((ROOT/'World/story').glob('day-*.json')):
        for m in json.loads(path.read_bytes())['missions']:
            for field in ('scene','finale'):
                if field in m:found[m['id'],field]=m[field]['lines']
    return found


def film(g,mission,field='scene'):
    """Click through an introduction. Nothing happens the second time."""
    lines=scenes().get((mission,field))
    if not lines:return
    ended=lambda:sum(e['verb']=='scene_finished' and e['target']==mission for e in g.events())
    before=ended()
    if field=='scene' and before:return
    page(g,kind='scene',mission=mission,line=0,total=len(lines),blocked=1)
    seen=-1
    stop=time.monotonic()+len(lines)*12
    while True:
        now=page(g)
        if now.kind!='scene':break
        assert time.monotonic()<stop and (now.mission,now.total,now.blocked)==(mission,len(lines),1) and now.line>=seen,now
        if now.line==seen:
            time.sleep(.08)
            continue
        seen=now.line
        if seen==0:
            # A film plays by itself. Leave the first beat alone to prove it.
            show(g,f'{mission} {field} 1',1.1)
            row=lines[0]
            end=time.monotonic()+row.get('seconds',1.7+len(row.get('line',''))/13.5)+6
            while page(g).line==0:
                assert time.monotonic()<end,'the first beat never ended'
                time.sleep(.2)
            continue
        if seen in (1,len(lines)-1) or 'cam' in lines[seen]:show(g,f'{mission} {field} {seen+1}',1.1)
        press(g,['f','space','click'][seen%3])
    end=time.monotonic()+8
    while ended()==before:
        assert time.monotonic()<end,(mission,field)
        time.sleep(.1)
    assert ended()==before+1
    print('PASS',mission,field,len(lines),'beats, the first by itself')


def start(g,mission):
    from test_welcome import go
    film(g,mission)
    p=page(g,offer=mission)
    # Give a moving teacher (for instance Mags with her cart) time to arrive.
    end=time.monotonic()+22
    while True:
        if p.near:
            press(g)
            current=page(g)
            # Hale can leave talking range between our sample and the key press.
            # Only follow if no page opened and the same teacher has moved away.
            if current.kind!='none' or current.offer!=mission or current.near:break
            p=current
        assert time.monotonic()<end,(mission,p)
        go(g,1,(p.x,p.y),210)
        p=page(g,offer=mission)
        if not p.near:time.sleep(.4)
    line=page(g,kind='speech',mission=mission,line=0,blocked=1)
    assert 2<=line.total<=4
    return line


def talk(g,mission,restart=False,skip=False):
    before=g.events()
    assert not any(e['verb']=='mission_started' and e['target']==mission for e in before),mission
    line=start(g,mission)
    show(g,mission+' first')
    if g.render:assert page(g).zoom>.96
    assert not any(e['verb']=='mission_started' and e['target']==mission for e in g.events())
    if restart:
        press(g,'space')
        page(g,kind='speech',line=1)
        g.stop()
        g.start()
        line=page(g,kind='speech',mission=mission,line=1,blocked=1)
        show(g,mission+' resumed')
        print('PASS',mission,'second line survived restart')
    if skip:press(g,'esc')
    else:
        for index in range(line.line,line.total):
            page(g,kind='speech',line=index,mission=mission)
            press(g,['space','click','f'][index%3])
    for verb in ('briefing_heard','mission_started'):
        assert sum(e['verb']==verb and e['target']==mission and e['v']==1 for e in g.events())==1,(verb,mission)
    print('PASS heard',mission,'and only then started')


def finish(g,mission,card=False):
    p=page(g,kind='speech',mission=mission,blocked=1)
    show(g,mission+' ending')
    for n in range(p.line,p.total):
        page(g,line=n,kind='speech')
        # Keys do nothing while Ezgi is still climbing down. Try again until the line moves on.
        for wait in range(80):
            if wait%8==0:press(g)
            here=page(g)
            if (here.kind,here.mission,here.line)!=('speech',mission,n):break
            time.sleep(.1)
    film(g,mission,'finale')
    if card:
        page(g,kind='card',mission=mission)
        show(g,mission+' card')
        press(g,'click')
        assert sum(e['verb']=='job_card_seen' and e['target']==mission for e in g.events())==1
    # A newcomer can walk in the moment this mission is over.
    end=time.monotonic()+15
    while True:
        p=page(g)
        if p.kind=='none' and not p.blocked:break
        if p.kind=='scene' and p.mission!=mission and p.line==0 and p.total==len(scenes().get((p.mission,'scene'),())):break
        assert time.monotonic()<end,(mission,p)
        time.sleep(.06)


def pick(g,index,count=3):
    p=page(g,kind='choice',total=count)
    for _ in range((index-p.selected)%count):press(g,'right')
    page(g,selected=index)
    show(g,p.mission+' choices')
    press(g)


def book(g,total):
    g.do(1,'journal')
    press(g,'cards')
    for index in reversed(range(total)):
        page(g,kind='archive',total=total,line=index)
        if index==total-1:show(g,'journal')
        press(g,'left')
    press(g,'esc')
    g.do(1,'journal')
    page(g,kind='none',blocked=0)
    print('PASS read all',total,'cards from the journal')


def check(day,render):
    g=Trail(1,render,story=False)
    data=json.loads((ROOT/f'World/story/day-{day:02}.json').read_bytes())
    m=data['missions'][0]
    try:
        g.start([f'-StoryDay={day}'])
        until(g,day=day,phase='day')
        show(g,'offered')
        g.do(1,'claim '+m['steps'][0]['id'])
        assert not any(e['verb']=='mission_started' for e in g.events())
        talk(g,m['id'],restart=True)
        if day==2:
            # A design is now the first task. Leave the choice open across a restart.
            page(g,kind='choice',blocked=1,total=3)
            g.stop()
            g.start()
            page(g,kind='choice',blocked=1,total=3)
            pick(g,1)
            finish(g,'music_home')
        if day==3:
            pick(g,1)
            finish(g,m['id'])
            talk(g,'iron',skip=True)
        show(g,'active')
        page(g,kind='none',blocked=0)
        g.stop()
        g.start()
        page(g,kind='none',blocked=0)
        assert not any(e['verb']=='world_loaded' and e['details']['source']!='primary' for e in g.events())
        print('PASS day',day,'mid-briefing and mid-mission saves and normal gameplay restored')
    finally:
        g.stop()
    g.check_logs()


if __name__=='__main__':
    args=argparse.ArgumentParser()
    args.add_argument('day',type=int)
    args.add_argument('--render',type=int,default=0)
    options=args.parse_args()
    check(options.day,options.render)
