"""Raise a sword at Tobin's anvil with real keys, on a copy of a finished village.

--save is the world.json of any village that has finished Day 11. The original
is only read.
"""
import argparse
import json
import time
from pathlib import Path

from test_forge import DOOR, press
from test_trail import Trail

GOODS=['Heartwood','Thorns','Wisp glow','Mossback tusk']
IDS=dict(zip(GOODS,['heartwood','thorns','wisp_glow','mossback_tusk']))


def price(level):
    """The same prices as DeepWood::Reforge."""
    return dict(zip(GOODS,[2+level//4,6+min(level//3,3),4,0 if (level+1)%5 else 1]))


def stock(world):
    """What player one can spend: their own pouch, then the stockpile."""
    totals=dict.fromkeys(GOODS,0)
    for item in world['story']['hunt']['players'][0].get('pouch',{'goods':[]})['goods']:
        for name,key in IDS.items():
            if item['item']==key:totals[name]+=item['count']
    for item in world['story']['hunt']['stock']['goods']:
        if item['item'] in totals:totals[item['item']]+=item['count']
    return totals


def edge(world):
    return world['story']['hunt']['players'][0]['edge']


def hammer(g,want):
    """Choose the sword and hold F until the level changes."""
    g.do(1,'work 3')
    press(g,[1])
    end=time.monotonic()+12
    while len(reforged(g))<want and time.monotonic()<end:time.sleep(.2)
    press(g,[1],False)


def vest(g):
    """Raise the trail vest once from the pouch, on the same world."""
    world=json.loads(g.save.read_bytes())
    archer=world['story']['hunt']['players'][0]
    assert archer['vest']==0 and archer['patterns']==[]
    row=lambda item,count:dict(item=item,count=count,fine=False,maker='',origin='',mark=0)
    archer['pouch']['goods']=[row('moss_hide',3),row('bramble_fiber',3)]
    level=archer['edge']
    g.save.write_text(json.dumps(world))
    g.launch(1)
    g.wait(1,g.ready)
    raised=lambda:[e for e in g.events() if e['verb']=='vest_raised']
    # One bill was put in, so the second try has nothing to spend.
    for _ in range(2):
        g.do(1,'work 4')
        press(g,[1])
        time.sleep(6)
        press(g,[1],False)
    g.close(1)
    rows=raised()
    assert len(rows)==1 and rows[0]['details']['level']==2,rows
    assert rows[0]['details']['spent']=={'moss_hide':2,'bramble_fiber':3},rows
    archer=json.loads(g.save.read_bytes())['story']['hunt']['players'][0]
    assert archer['vest']==1 and archer['edge']==level,archer['vest']
    assert [(v['item'],v['count']) for v in archer['pouch']['goods']]==[('moss_hide',1)]
    print('PASS the trail vest rises one level, spends its goods once and leaves the sword alone')


def reforged(g):
    return [e for e in g.events() if e['verb']=='sword_reforged']


def check(source,render):
    g=Trail(1,render,story=False)
    try:
        world=json.loads(source.read_bytes())
        archer=world['story']['hunt']['players'][0]
        assert archer['owner'],'player one needs a sword'
        # An older save has none of these. Loading it has to give level 1.
        for key in ('edge','pouch','luck','vest','patterns'):archer.pop(key,None)
        goods=world['story']['hunt']['stock']['goods']
        goods[:]=[v for v in goods if v['item'] not in GOODS]
        start=price(1)
        for name in GOODS:
            count=start[name]+(1 if name=='Thorns' else 0)
            if count:goods.append(dict(item=name,count=count,fine=False,maker='',origin='',mark=0))
        x,y=DOOR
        world['players']['local-1'].update(area='village',position=[y/100,.93,-x/100],yaw=0)
        g.save.write_text(json.dumps(world))
        g.launch(1)
        g.do(1,'sample')
        if render:g.shot(1)
        # Letting go early keeps the goods.
        g.do(1,'work 3')
        press(g,[1])
        time.sleep(1.2)
        press(g,[1],False)
        assert not reforged(g)
        hammer(g,1)
        rows=reforged(g)
        assert len(rows)==1 and rows[0]['details']['level']==2,rows
        assert rows[0]['details']['spent']=={k:v for k,v in start.items() if v},rows
        if render:g.shot(1)
        # Nothing left to pay with, so a second try does nothing.
        g.do(1,'work 3')
        press(g,[1])
        time.sleep(5)
        press(g,[1],False)
        assert len(reforged(g))==1
        g.close(1)
        after=json.loads(g.save.read_bytes())
        assert edge(after)==1 and stock(after)=={**dict.fromkeys(GOODS,0),'Thorns':1},stock(after)
        g.launch(1)
        g.do(1,'sample')
        g.close(1)
        again=json.loads(g.save.read_bytes())
        assert edge(again)==1 and again['story']['hunt']['players'][0]['sword']==archer['sword']
        print('PASS an older save starts at level 1, letting go early costs nothing, one reforge spends the exact goods once')
        assert again['story']['hunt']['players'][0]['pouch']=={'goods':[]}
        # Goods split between the pouch and the stockpile: the pouch goes first.
        need=price(2)
        row=lambda item,count:dict(item=item,count=count,fine=False,maker='',origin='',mark=0)
        again['story']['hunt']['players'][0]['pouch']['goods']=[row('heartwood',need['Heartwood']+1),
            row('thorns',need['Thorns']-1),row('wisp_glow',need['Wisp glow'])]
        again['story']['hunt']['stock']['goods']+=[row('Heartwood',5)]
        (g.save.parent/'events.jsonl').unlink()
        g.save.write_text(json.dumps(again))
        g.launch(1)
        g.wait(1,g.ready)
        hammer(g,1)
        assert len(reforged(g))==1
        g.close(1)
        last=json.loads(g.save.read_bytes())
        pouch={v['item']:v['count'] for v in last['story']['hunt']['players'][0]['pouch']['goods']}
        left={v['item']:v['count'] for v in last['story']['hunt']['stock']['goods'] if v['item'] in GOODS}
        assert edge(last)==2 and pouch=={'heartwood':1} and left=={'Heartwood':5},(pouch,left)
        print('PASS the pouch pays before the stockpile')
        print('PASS the sword keeps its name and level after closing and reopening')
        vest(g)
    finally:
        g.stop()


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--save',type=Path,required=True)
    parser.add_argument('--render',action='store_true')
    args=parser.parse_args()
    check(args.save,int(args.render))
