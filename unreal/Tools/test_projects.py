"""Pay for the village projects at the noticeboard with real keys.

--save is the world.json of any village that has finished Day 11. The original
is only read.
"""
import argparse
import json
from pathlib import Path
import time

from test_trail import Trail

WORLD=Path(__file__).resolve().parents[1]/'World'
PLANS=json.loads((WORLD/'projects.json').read_text(encoding='utf-8'))['projects']
NAMES={i['id']:i['name'] for i in json.loads((WORLD/'items.json').read_text(encoding='utf-8'))['items']}
BOARD=(-6230+130,292-110)


def need(count,players):
    return -int(-count*min(1+.5*(players-1),3)//1)


def row(item,count):
    return dict(item=item,count=count,fine=False,maker='',origin='',mark=0)


def seen(g,verb):
    return [e for e in g.events() if e['verb']==verb]


def given(g):
    return {p['id']:p for p in json.loads(g.save.read_bytes())['story'].get('projects',[])}


def check(source,render):
    g=Trail(1,render,story=False)
    try:
        world=json.loads(source.read_bytes())
        world['story'].pop('projects',None)
        hunt=world['story']['hunt']
        players=sum(bool(a['owner']) for a in hunt['players'])
        archer=hunt['players'][0]
        for item in {good['item'] for plan in PLANS for good in plan['goods']}:
            hunt['stock']['goods']=[v for v in hunt['stock']['goods'] if v['item']!=NAMES[item]]
        bills={p['id']:{v['item']:need(v['count'],players) for v in p['goods']} for p in PLANS}
        # Everything but the last of each good, half of the first in the stockpile.
        pouch,first={},PLANS[0]['goods'][0]['item']
        for bill in bills.values():
            for item,count in bill.items():pouch[item]=pouch.get(item,0)+count
        half=pouch[first]//2
        pouch[first]-=half
        archer.setdefault('pouch',{})['goods']=[row(k,v+(5 if k!=first else 0)) for k,v in pouch.items()]
        hunt['stock']['goods'].append(row(NAMES[first],half+5))
        x,y=BOARD
        world['players']['local-1'].update(area='village',position=[y/100,.93,-x/100],yaw=0)
        g.save.write_text(json.dumps(world))
        g.launch(1)
        g.do(1,'sample')
        g.do(1,'work 1')
        time.sleep(.6)
        rows=seen(g,'project_given')
        step=PLANS[0]['goods'][0]['at_once']
        assert len(rows)==1 and rows[0]['target']==PLANS[0]['id'] and rows[0]['details']['goods']=={first:step},rows
        if render:g.shot(1)
        g.close(1)
        part=given(g)[PLANS[0]['id']]
        assert part['given'][first]==step and not part['paid'],part
        print('PASS one press gives one step, and it is still there after closing')
        g.launch(1)
        g.do(1,'sample')
        for number,plan in enumerate(PLANS,1):
            for _ in range(80):
                if any(e['target']==plan['id'] and e['details']['complete'] for e in seen(g,'project_given')):break
                g.do(1,f'work {number}')
                time.sleep(.2)
            else:raise AssertionError(plan['id'])
            # Nothing more can go in once it has everything.
            before=len(seen(g,'project_given'))
            g.do(1,f'work {number}')
            time.sleep(.3)
            assert before==len(seen(g,'project_given'))
        if render:g.shot(1)
        g.close(1)
        saved=json.loads(g.save.read_bytes())['story']
        for plan in PLANS:
            got=given(g)[plan['id']]
            assert got['given']==bills[plan['id']] and got['paid'] and not got['up'],got
        held={v['item']:v['count'] for v in saved['hunt']['players'][0]['pouch']['goods']}
        spare={k:5 for k in pouch if k!=first}
        stock={v['item']:v['count'] for v in saved['hunt']['stock']['goods']}
        assert held==spare and stock[NAMES[first]]==5,(held,stock)
        assert not seen(g,'project_done')
        print('PASS every project takes exactly its bill, the pouch first and then the stockpile')
        g.launch(1)
        g.do(1,'sample')
        time.sleep(2)
        if render:g.shot(1)
        g.close(1)
        assert sorted(e['target'] for e in seen(g,'project_done'))==sorted(bills)
        assert all(p['up'] for p in given(g).values())
        g.launch(1)
        g.do(1,'sample')
        g.close(1)
        assert len(seen(g,'project_done'))==len(PLANS) and all(p['up'] for p in given(g).values())
        print('PASS all three stand the next morning, once, and stay after another restart')
    finally:
        g.stop()


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument('--save',type=Path,required=True)
    parser.add_argument('--render',action='store_true')
    args=parser.parse_args()
    check(args.save,int(args.render))
