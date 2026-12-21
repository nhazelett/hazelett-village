"""Day six. Drive the host and actual packaged clients through Mags' kitchen."""
import argparse
from collections import namedtuple
import json
import math
import time

from test_forge import press
from test_lots import door, sample_lots
from test_skills import harvest, ranks, saved
from test_story import agree, until, work
from test_thorns import Battle
from test_welcome import WORLD, go, snap

RULES=json.loads((WORLD/'cooking.json').read_bytes())
PAGE=json.loads((WORLD/'story/day-06.json').read_bytes())
MUD,POT,OVEN,BLANKET=[PAGE['targets'][k]['at_cm'][:2] for k in ('mud','pot','stove','blanket')]
DOOR=door('kitchen')
SPOTS=[(MUD[0]+x,MUD[1]+y,180) for x in (225,97) for y in (49,-65,169,-182)]
Kitchen=namedtuple('Kitchen','checksum book shelf sold pot maximum energy fed ready action option food journal row playing lights')
SHARE,TASTE,PICK,BAKE,ADD,UNDO,SIMMER,EAT=range(1,9)


def kitchen(g,seat=1):
    n=g.send(seat,'kitchen')
    g.wait(seat)
    token=f'COOK_SAMPLE {seat} {n} '
    row=g.children[seat][1].read_text(errors='replace').rsplit(token,1)[-1].splitlines()[0].split()
    return Kitchen(*(x if i==11 else float(x) if i in (6,7) else int(x) for i,x in enumerate(row)))


def sync(g,check=lambda k:True,timeout=12):
    end=time.monotonic()+timeout
    while True:
        result=[kitchen(g,s) for s in g.children]
        if len({x.checksum for x in result})==1 and all(map(check,result)):
            return result
        assert time.monotonic()<end,result
        time.sleep(.12)


def tap(g,seat,key='F'):
    for edge in ('down','up'):
        g.do(seat,f'key {key} {edge}')
    time.sleep(.16)


def photo(g,where,pitch=-13):
    if g.render:
        p=g.do(1,'sample')
        snap(g,math.degrees(math.atan2(where[1]-p.y,where[0]-p.x)),pitch)


def build(g):
    agree(g,'push_cart',day=6,phase='day')
    for seat in g.children:
        go(g,seat,MUD,302)
    photo(g,MUD)
    if g.render:
        snap(g,-155,-8)
    g.do(g.count,'askcook 8 0 first_stew')
    assert kitchen(g,g.count).maximum==100
    start=time.monotonic()
    press(g,g.children)
    until(g,hands=sum(1<<(s-1) for s in g.children))
    until(g,focus='stall_1',hands=0)
    elapsed=time.monotonic()-start
    press(g,g.children,False)
    assert 6.6/len(g.children)<=elapsed<7.5/len(g.children)+1.5,elapsed
    photo(g,(MUD[0]-500,MUD[1]))
    print('PASS',g.count,'campers pushed the cart together in',round(elapsed,2),'seconds',flush=True)
    lumber(g)


def lumber(g):
    # The regular party can bring lumber from earlier days. A direct
    # start can get all thirty wood from the trees outside the village.
    carrier=g.count
    felled=saved(g)['gathering']['sites']
    for i in (16,15,14,13,12,11,10,8,7,5,4,3,17,18,19,20,2):
        if until(g,focus='stall_1').wood>=30:
            break
        key=f'pine-{i:03d}'
        if key in felled and 'regrow_at' in felled[key]:
            continue
        go(g,carrier,key,216)
        harvest(g,carrier,key,'tree_felled')
    wood=until(g,focus='stall_1').wood
    assert wood>=30,wood
    for i in range(3):
        go(g,carrier,'pile',242)
        work(g,carrier)
        assert sample_lots(g,carrier)[2]==10
        go(g,carrier,DOOR,196)
        work(g,carrier)
        until(g,focus=['stall_2','stall_3','first_pot'][i],wood=wood-10*(i+1))
        photo(g,(DOOR[0],DOOR[1]-264))
        carrier=1
    for seat in g.children:
        lot=sample_lots(g,seat)[3]['kitchen']
        assert lot[:3]==(3,30,0),lot
    print('PASS',g.count,'three loads paid for the beams, roof and shelf in the village',flush=True)

def market_change(old,new):
    """A real sale can come due while the last guest is reconnecting."""
    import copy
    expected=copy.deepcopy(old)
    elapsed=new['time']-old['time']
    assert elapsed>=0
    expected['time']=new['time']
    if old['shelf']==new['shelf']:
        assert expected==new
        return
    removed=len(old['shelf'])-len(new['shelf'])
    assert removed==1 and old['sale']<=new['time'] and old['sale']>old['time']
    first=expected['shelf'].pop(0)
    person=expected['people'][first['seat']-1]
    buyer=RULES['buyers'][expected['customer']]
    pie=next(b['pie'] for b in RULES['berries'] if b['fruit']==first['fruit'])
    person['sold']+=1
    person['lastSale']=f"{buyer} bought {first['maker']}'s {pie}"
    expected['customer']=(expected['customer']+1)%len(RULES['buyers'])
    if expected['shelf']:
        assert old['sale']+RULES['saleSeconds']<=new['sale']<=new['time']+RULES['saleSeconds']
    else:
        assert new['sale']==0
    expected['sale']=new['sale']
    assert expected==new
    print('PASS sale during reconnection paid the first maker once and preserved all other records',flush=True)


def reload(g,key,phase='day'):
    sync(g)
    original=g.checkpoint()['story']['kitchen']
    g.stop()
    old=saved(g)['story']['kitchen']
    g.start()
    agree(g,key,day=6,phase=phase)
    sync(g)
    new=g.checkpoint()['story']['kitchen']
    market_change(original,old)
    market_change(old,new)
    assert all(e['details']['source']=='primary' for e in g.actors('world_loaded'))
    return new


def soup(g):
    count=g.count
    for seat in g.children:
        go(g,seat,POT,192)
    photo(g,POT)
    for seat in g.children:
        for _ in range((seat-1)%3):
            tap(g,seat,'T')
        k=kitchen(g,seat)
        assert k.action==SHARE and k.food==RULES['basket'][(seat-1)%3],(seat,k)
        # A continuing camper can have any of the eight vegetables.
        # No one owns pie fruit before the first berry lesson.
        g.do(seat,'askcook 1 1 Bilberry')
        time.sleep(.16)
        assert kitchen(g,seat).action==SHARE
        tap(g,seat)
        if seat<count:
            assert kitchen(g,seat).action!=SHARE
    agree(g,'taste_stew')
    g.do(count,'askcook 2 0 -')
    assert kitchen(g,count).maximum==100
    sync(g,lambda k:k.action==TASTE)
    photo(g,POT)
    assert len(g.actors('stew_contributed'))==count
    tasting(g)


def tasting(g):
    count=g.count
    k=reload(g,'taste_stew')
    recipe,=k['book']
    assert recipe['iD']=='first_stew' and len(set(recipe['finders']))==count,recipe
    assert recipe['ingredients']==[RULES['basket'][j%3] for j in range(count)]
    assert recipe['title']==' & '.join(dict.fromkeys(recipe['ingredients']))+' Stew'
    for seat in g.children:
        tap(g,seat)
    agree(g,'pie_berries')
    after=sync(g,lambda x:x.maximum==101 and x.energy==101 and x.fed>0)
    assert all(1180<x.fed<=1200 for x in after),after
    if g.render:
        assert after[0].lights==count
        tap(g,1,'P')
        photo(g,POT)
        tap(g,1,'P')
    assert len(g.actors('first_taste'))==count
    print('PASS',count,'names and ingredients survived restart before supper, each ate once for 101 stamina and 20 minutes Well Fed',flush=True)


def pies(g):
    count=g.count
    for seat in g.children:
        patch=RULES['berries'][(seat-1)%3]
        at=patch['at']
        go(g,seat,(at['x'],at['y']),187)
        if seat==1:
            photo(g,(at['x'],at['y']))
        k=kitchen(g,seat)
        assert k.action==PICK and k.food==patch['fruit'],(seat,k)
        tap(g,seat)
        g.do(seat,f"askcook {PICK} {k.option} {k.food}")
        assert kitchen(g,seat).action!=PICK
    agree(g,'bake_pie')
    assert len(g.actors('pie_fruit_picked'))==count
    for seat in g.children:
        go(g,seat,OVEN,178)
        k=kitchen(g,seat)
        assert k.action==BAKE and k.food==RULES['berries'][(seat-1)%3]['fruit'],(seat,k)
    photo(g,OVEN)
    press(g,g.children)
    press(g,g.children,False)
    sync(g,lambda k:k.ready)
    assert len(g.actors('pie_started'))==count
    photo(g,OVEN)
    sync(g,lambda k:k.shelf==count and not k.ready)
    agree(g,'-',phase='night')
    if g.render:
        start=time.monotonic()
        for sec in (.35,1.71,2.88,4.42,5.33,6.39,7.31,8.81,10.7):
            time.sleep(max(.01,start+sec-time.monotonic()))
            g.shot(1)
    old=g.checkpoint()['story']['kitchen']
    shelf=old['shelf']
    assert sorted(p['seat'] for p in shelf)==list(g.children),shelf
    for pie in shelf:
        i=pie['seat']-1
        assert pie['maker']==old['people'][i]['name'] and pie['fruit']==RULES['berries'][i%3]['fruit']
        assert not old['people'][i]['fruit']['goods']
    assert len(g.actors('pie_baked'))==count
    if g.render:
        go(g,1,(DOOR[0],DOOR[1]+110),94)
        photo(g,(DOOR[0],DOOR[1]-125),-10)
    market_change(old,reload(g,'-','night'))
    books=ranks(g)
    assert all(b['cooking']['xp']>0 or b['cooking']['level']>1 for row in books.values() for b in row.values())
    print('PASS',count,'fruit picked once, pies and makers in the same shelf order on every peer after night and restart, Cooking XP',flush=True)

def recipes(g):
    seat=g.count
    go(g,seat,POT,173)
    cook=lambda:kitchen(g,seat)
    for bad in ('askcook 5 2 Leek','askcook 5 0 Bilberry','askcook 5 -1 Potato','askcook 8 0 garden','askcook 7 0 -'):
        g.do(seat,bad)
        time.sleep(.17)
    assert cook().pot==0 and not cook().ready and cook().maximum==101

    def add(food):
        for _ in range(30):
            k=cook()
            assert k.action==ADD,k
            if k.food==food and k.option==0:
                break
            tap(g,seat,'T')
        else:
            raise AssertionError(food)
        tap(g,seat)
        assert cook().pot==k.pot+1,cook()

    def simmer(items,row,maximum,restart=False):
        for item in items:
            add(item)
        if len(items)==3:
            g.do(seat,'askcook 5 0 Leek')
            time.sleep(.18)
            assert cook().pot==3
        tap(g,seat,'One')
        assert cook().ready,cook()
        if restart:
            doc=g.checkpoint()['story']['kitchen']
            assert doc['people'][seat-1]['ready']>doc['time']
            g.stop()
            g.start()
            agree(g,'-',day=6,phase='night')
        sync(g,lambda k:k.book>=row+1 and k.pot==k.ready==0)
        tap(g,seat,'P')
        for _ in range(12):
            k=cook()
            assert k.journal
            if k.row==row:
                break
            tap(g,seat,'T')
        assert k.row==row and k.action==EAT,k
        if g.render and seat==1:
            photo(g,POT)
        tap(g,seat)
        k=cook()
        assert k.maximum==maximum and k.energy==maximum and k.fed>1190 and k.action!=EAT,k
        tap(g,seat,'P')
        assert not cook().journal

    add('Leek')
    tap(g,seat,'Two')
    assert cook().pot==0
    simmer(['Potato','Carrot','Leek'],1,102,True)
    simmer(['Potato'],2,103)
    simmer(['Leek','Potato'],3,104)
    simmer(['Leek','Leek','Leek'],4,105)
    simmer(['Leek','Potato','Carrot'],1,105)
    print('PASS',g.count,'host checked stock, undo, four-item rejection, timed cooking through restart, P/T/F book, one to three ingredients and Mystery Stew',flush=True)
    sync(g,lambda k:k.shelf<g.count,timeout=55)
    doc=reload(g,'-','night')
    cookname=doc['people'][seat-1]['name']
    ids=['first_stew','garden','potato_soup','blanket','mystery']
    assert [e['iD'] for e in doc['book']]==ids
    for entry in doc['book'][1:]:
        assert entry['finders']==[cookname]
    for i,k in enumerate(sync(g)):
        expected=ids if i+1==seat else ids[:1]
        assert doc['people'][i]['tastes']==expected
        assert k.maximum==100+len(expected) and k.energy==k.maximum and k.fed>0
    assert len(g.actors('dish_cooked'))==5
    assert len(g.actors('meal_eaten'))==g.count+5
    assert len(g.actors('first_taste'))==g.count+4
    assert len(g.actors('recipe_discovered'))==5
    sales=g.actors('pie_sold')
    first=g.actors('pie_baked')[0]
    for j,event in enumerate(sales):
        pie=g.actors('pie_baked')[j]
        assert event['actor']==pie['actor'] and event['target']==pie['target']
        assert event['details']['detail']==RULES['buyers'][j%len(RULES['buyers'])]
    assert 0<len(sales)==g.count-len(doc['shelf'])
    assert sales[0]['details']['detail']==RULES['buyers'][0] and sales[0]['actor']==first['actor']
    assert sum(p['sold'] for p in doc['people'])==len(sales)
    print('PASS',g.count,'peers after reload, five discoveries, all makers, same chowder twice in different orders gave one permanent point, sale credited to first baker',flush=True)

def check(count,render):
    g=Battle(count,render,story=False)
    g.seed(SPOTS)
    try:
        g.start(['-StoryDay=6'])
        build(g)
        soup(g)
        pies(g)
        recipes(g)
    finally:
        g.stop()
    g.check_logs()


if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('count',type=int,choices=(1,4,8))
    parser.add_argument('--render',type=int,default=0)
    args=parser.parse_args()
    check(args.count,args.render)
