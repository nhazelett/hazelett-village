"""Exercise a real shared building choice, its stage gate and a server restart."""
import argparse
import json
import time
from test_days import Battle, book, step, talk, until, finish, PICKS
from test_lots import sample_lots
from test_trail import ROOT

PLAN=json.loads((ROOT/'World/village.json').read_bytes())
LOOKS=next(x['looks'] for x in PLAN['lots'] if x['id']=='town_hall')


def check_choice(g,seat,look,stage):
    end=time.monotonic()+40
    while True:
        lots=sample_lots(g,seat)[-1]
        log=g.children[seat][1].read_text(errors='replace')
        line=next((x for x in reversed(log.splitlines()) if f'LOT_LOOKS {seat} {g.sequence} ' in x),'')
        if 'town_hall='+look in line.split() and lots.get('town_hall',[-1])[0]==stage:
            break
        assert time.monotonic()<end,(seat,line,lots)
        time.sleep(.2)
    if seat<=g.render:
        marker='LOT exterior town_hall VillageLot_'+look
        if stage<3:
            assert 'LOT exterior town_hall ' not in log
        else:
            while marker not in log:
                assert time.monotonic()<end,marker
                time.sleep(.2)
                log=g.children[seat][1].read_text(errors='replace')
    print('PASS seat',seat,look,'stage',stage,flush=True)


def check_reveal(g,seat,expected):
    if seat>g.render:
        return
    end=time.monotonic()+20
    while True:
        text=g.children[seat][1].read_text(errors='replace')
        started=text.count('LOT reveal town_hall ')
        finished=text.count('LOT settled town_hall ')
        if finished>=expected:
            break
        assert time.monotonic()<end,(seat,started,finished)
        time.sleep(.1)
    assert started==finished==expected,(seat,started,finished)
    print('PASS seat',seat,'saw',expected,'town hall reveals')


def check(index,count,render):
    info=book(10)
    mission=next(m for m in info['missions'] if m['id']=='hall_raising')
    look=LOOKS[index]['id']
    PICKS['pick_hall']=index
    g=Battle(1,render,story=False)
    try:
        g.start(['-StoryDay=10','-nosound'])
        until(g,day=10,phase='day',timeout=60)
        talk(g,mission['id'])
        for stage,row in enumerate(mission['steps'],1):
            step(g,info,row)
            check_choice(g,1,look,stage)
        finish(g,mission['id'],card='job_card' in mission)
        check_reveal(g,1,1)
        if render:
            time.sleep(.95)
        g.shot(1)
        for seat in range(2,count+1):
            g.launch(seat,['-nosound'])
            g.wait(seat,lambda s:s.ground,120)
            check_choice(g,seat,look,3)
            check_reveal(g,seat,0)
        until(g,present=(1<<count)-1,timeout=45)
        before=g.checkpoint()['story']
        def verify(state):
            assert next(r for r in state['progress'] if r['step']=='pick_hall')['picks']==[index+1]
            assert next(r for r in state['lots'] if r['id']=='town_hall')['stage']=='finished'
        verify(before)
        g.stop()
        g.count=count
        g.start(['-nosound'])
        until(g,present=(1<<count)-1,timeout=60)
        for seat in range(1,count+1):
            check_choice(g,seat,look,3)
            check_reveal(g,seat,0)
        verify(g.checkpoint()['story'])
        g.shot(1)
    finally:
        g.stop()
    g.check_logs()
    print('PASS',look,count,'seats and cold restart')


if __name__=='__main__':
    arg=argparse.ArgumentParser()
    arg.add_argument('--peers',type=int,choices=[1,4],default=4)
    arg.add_argument('--choice',type=int,choices=[1,2,3],default=2)
    arg.add_argument('--render',type=int,choices=[0,1,2],default=0)
    args=arg.parse_args()
    check(args.choice-1,args.peers,args.render)
