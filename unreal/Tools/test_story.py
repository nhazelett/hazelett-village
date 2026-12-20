"""Drive the twelve step types through real game inputs in isolated Development worlds."""
import argparse
from collections import namedtuple
import json
import time

from test_trail import Trail
from test_skills import harvest, saved

View=namedtuple('View','day phase finished present beds hands focus score need eligible current wood stone scores')


def view(group, seat):
    n=group.send(seat,'story')
    group.wait(seat)
    token=f'STORY_SAMPLE {seat} {n} '
    for line in reversed(group.children[seat][1].read_text(errors='replace').splitlines()):
        if token in line:
            row=line.split(token)[1].split()
            return View(*(s if i in (1,6,10) else int(s) for i,s in enumerate(row[:13])),tuple(map(int,row[13:])))
    raise AssertionError(token)


def until(group, seat=1, timeout=12, **fields):
    end=time.monotonic()+timeout
    while True:
        actual=view(group,seat)
        if all(getattr(actual,k)==v for k,v in fields.items()):
            return actual
        if time.monotonic()>=end:
            raise AssertionError((seat,fields,actual,group.seen[seat]))
        time.sleep(.08)


def agree(group, step, **fields):
    group.agree(0)
    present=sum(1<<(seat-1) for seat in group.children)
    for seat in group.children:
        until(group,seat,present=present,current=step,focus=step,**fields)


def work(group, seat=1, choice=0):
    # Release and press are separate so a test can hold together for a real interval.
    group.do(seat,f'work {choice}')
    time.sleep(.17)


def check(count, render):
    group=Trail(count,render,story=False)
    group.seed([(885,12,-172),(730,-380,90),(194,-213,0),(100,100,0),
                (179,242,0),(22,-227,0),(427,235,0),(610,90,0)])
    try:
        for seat in range(1,count):
            group.launch(seat,['-StoryDay=90'])
        agree(group,'find_bench',day=90,phase='day')
        group.shot(1)
        group.do(2,'claim find_bench')
        group.do(2,'claim light_pole')
        until(group,2,focus='find_bench')
        group.do(1,'walk 1.13 -173',lambda s:s.x<535)
        until(group,focus='ask_bramble')
        work(group,2)  # the guest is too far from the bench
        until(group,focus='ask_bramble')
        work(group)
        until(group,2,focus='pine_logs')
        group.do(2,'claim pine_logs')
        until(group,focus='pine_logs',score=0,wood=0)
        harvest(group,2,'clearing-pine-east','tree_felled')
        until(group,focus='spend_logs',wood=4)
        work(group)
        until(group,2,focus='start_reel',wood=2)
        work(group,2)
        until(group,focus='tie_knots',need=count-1)
        work(group)
        until(group,focus='tie_knots',score=1)
        group.launch(count)
        agree(group,'tie_knots',score=1,need=count-1,wood=2)
        print(f'PASS {count} peers, late seat sees 1/{count-1}, no remote talk, fake gather or skipped step')
        group.stop()
        before=saved(group)
        assert before['story']['progress'][-1]['counts']==[1]
        group.start()
        agree(group,'tie_knots',day=90,score=1,need=count-1,wood=2)
        print(f'PASS full {count}-peer restart mid-step including prior wood debit and original target')
        for seat in range(2,count):
            work(group,seat)
        agree(group,'make_rib')
        group.close(count)
        group.agree(0)
        for seat in range(1,count):
            work(group,seat)
        agree(group,'hoist_line',score=0)
        group.launch(count)
        group.agree(0)
        until(group,count,current='hoist_line',focus='make_rib',score=0)
        work(group,count)
        agree(group,'hoist_line')
        print('PASS returning camper made the missing personal piece without replaying a family reward')
        work(group,1)
        time.sleep(.5)
        group.do(1,'letgo')
        partial=until(group,hands=0,focus='hoist_line')
        assert 0 < partial.score < partial.need, partial
        group.do(1,'save')
        assert saved(group)['story']['progress'][-1]['counts']==[partial.score]
        until(group,2,score=partial.score)
        start=time.monotonic()
        group.send(1,'work')
        group.send(2,'work')
        group.wait(1)
        group.wait(2)
        until(group,hands=3)
        group.shot(1)
        until(group,focus='watch_bird')
        assert time.monotonic()-start < (partial.need-partial.score)*.001
        group.do(1,'letgo')
        group.do(2,'letgo')
        group.shot(1)
        until(group,focus='shoo_moth')
        for _ in range(3):
            work(group)
        agree(group,'choose_colour')
        group.shot(2)
        group.do(2,'work 8')
        until(group,2,score=0)
        for seat in group.children:
            work(group,seat,1+seat%3)
        agree(group,'light_pole')
        print(f'PASS interrupted hold kept its progress, two workers faster, quiet study and {count} personal choices')
        work(group)
        until(group,phase='dusk')
        group.shot(1)
        agree(group,'-',phase='night')
        group.shot(2)
        for seat in range(1,count):
            work(group,seat)
        until(group,count,beds=(1<<(count-1))-1,phase='night')
        work(group,count)
        until(group,phase='sleep')
        agree(group,'-',phase='morning',finished=1,beds=0)
        group.stop()
        last=saved(group)['story']
        assert last['finished'] and len(last['progress'])==12 and all(p['closed'] for p in last['progress'])
        assert last['progress'][-2]['picks'][:count]==[1+i%3 for i in range(1,count+1)]
        group.start()
        agree(group,'-',phase='morning',finished=1,wood=2)
        group.stop()
        assert saved(group)['story']==last
        print(f'PASS all {count} peers reloaded the finished morning with the same personal choices')
        events=group.events()
        for action,expected in [('mission_started',3),('step_done',10+2*count),('mission_done',3),('day_ended',1)]:
            rows=[e for e in events if e['verb']==action]
            assert len(rows)==expected and all(e['v']==1 and e['game_day']==90 for e in rows),(action,len(rows))
        assert [e['target'] for e in events if e['verb']=='story_phase']==['morning','day','dusk','night','sleep','morning']
        assert sum(e['details'].get('catch_up') is True for e in events if e['verb']=='step_done')==1
        print(f'PASS all 12 types, 3 missions, moon to night, sleep waited for all {count}, one v1 day_ended')
    finally:
        group.stop()
    group.check_logs()


if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('count',type=int,choices=(4,8))
    parser.add_argument('--render',type=int,choices=(0,2),default=0)
    args=parser.parse_args()
    check(args.count,args.render)
