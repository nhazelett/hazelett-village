"""Play Tobin's chapter and read back what each real Unreal peer sees."""
import argparse
import json
import time

from test_lots import door, sample_lots
from test_skills import harvest, ranks
from test_story import Trail, agree, saved, until, work
from test_welcome import WORLD, go, snap

RULES = json.loads((WORLD/'forge.json').read_bytes())
DOOR = door('forge')
PAGE = json.loads((WORLD/'story/day-03.json').read_bytes())
BED = PAGE['targets'][PAGE['bed']]['at_cm'][:2]


def forge(g, seat=1):
    n=g.send(seat,'forge')
    g.wait(seat)
    token=f'FORGE_SAMPLE {seat} {n} '
    for line in reversed(g.children[seat][1].read_text(errors='replace').splitlines()):
        if token in line:
            iron,cat,trio,*rows=line.split(token)[1].split()
            bags=[]
            for row in rows:
                geodes,choice,work_ms,held,*tools=row.split(',')
                bags.append((int(geodes),int(choice),int(work_ms),int(held),tools))
            return int(iron),int(cat),int(trio),bags
    raise AssertionError(token)


def check_pet_view(g,seat,petter,active):
    n=g.send(seat,'closeview')
    g.wait(seat)
    token=f'CLOSE_SAMPLE {seat} {n} '
    line=g.children[seat][1].read_text(errors='replace').rsplit(token,1)[-1].splitlines()[0]
    who,camera,hidden=map(int,line.split())
    assert who==petter and camera==int(active) and bool(hidden)==active,(seat,petter,active,line)


def press(g, seats, down=True):
    for seat in seats:
        g.send(seat,'key F '+('down' if down else 'up'))
    for seat in seats:
        g.wait(seat)


def check(count,render):
    g=Trail(count,render,story=False)
    guest=min(2,count)
    try:
        g.start(['-StoryDay=3'])
        agree(g,'soot',day=3,phase='day',wood=0,stone=0)
        g.do(guest,'claim tool_heads')
        g.do(guest,'pet')
        assert forge(g)[:2]==(0,0)
        go(g,1,DOOR,252)
        snap(g,-90)
        go(g,1,(DOOR[0]-101,DOOR[1]-76),134)
        g.do(1,'pet')
        assert forge(g)[1]
        if render:
            time.sleep(.32)
            for seat in range(1,render+1):
                check_pet_view(g,seat,1,seat==1)
            g.shot(1)
        work(g)
        until(g,focus='repair_1')
        # A forged request cannot start a tool early. Ordinary rocks pay for the ruin.
        g.do(1,'claim tool_heads')
        for key in ('stone-01','stone-02','stone-03','stone-06','stone-05'):
            go(g,guest,key,218)
            harvest(g,guest,key,'rock_mined')
        assert until(g,focus='repair_1').stone>=20
        for key in ('pine-015','pine-014','pine-013','pine-012','pine-011','pine-010'):
            if until(g,focus='repair_1').wood>=20:
                break
            go(g,guest,key,216)
            harvest(g,guest,key,'tree_felled')
        assert until(g,focus='repair_1').wood>=20
        if render:
            check_pet_view(g,1,1,False)
        print(f'PASS {count} peers, Soot accepts a nearby pet, campers gathered the repair bill')
        for i in range(4):
            carrier=guest if i%2 else 1
            go(g,carrier,'pile',245)
            work(g,carrier)
            assert sample_lots(g,carrier)[2]==10
            go(g,carrier,DOOR,238)
            work(g,carrier)
            until(g,focus=f'repair_{i+2}' if i<3 else 'outcrop_ore')
            for seat in g.children:
                lot=sample_lots(g,seat)[3]['forge']
                assert lot[-1]==i+1 and lot[0]==(3 if i==3 else 0),lot
            snap(g,-92)
        assert lot[1:3]==(20,20)
        print('PASS 20 stone and 20 wood in four distinct quarters, paid once')
        ore=RULES['outcrop']
        for key in ore[:2]:
            go(g,guest,key,206)
            snap(g,-113,-25)
            harvest(g,guest,key,'rock_mined')
        agree(g,'bellows')
        iron,_,_,bags=forge(g)
        assert iron>=count*2 and bags[guest-1][0]>0
        for seat in g.children:
            go(g,seat,DOOR,249)
        start=time.monotonic()
        press(g,g.children)
        until(g,hands=(1<<count)-1)
        snap(g,-90)
        until(g,focus='tool_heads',timeout=15)
        elapsed=time.monotonic()-start
        assert elapsed<10/count+2.5,elapsed
        press(g,g.children,False)
        print(f'PASS {iron} iron in shared stock, geode to seat {guest}, {count} hands took {elapsed:.2f}s')
        work(g,guest,9)
        work(g,guest)
        assert forge(g,guest)[3][guest-1][1:4]==(0,0,0)
        work(g,guest,2)
        press(g,[guest])
        time.sleep(.78)
        press(g,[guest],False)
        time.sleep(.28)
        before=forge(g)[3][guest-1]
        assert before[1]==2 and 0<before[2]<2500 and not before[3] and not before[4],before
        g.stop()
        g.start()
        agree(g,'tool_heads',score=0)
        for seat in g.children:
            reloaded=forge(g,seat)
            assert reloaded[0]==iron and reloaded[3][guest-1]==before,reloaded
        print(f'PASS {count} peers restarted with the guest bag and {before[2]} ms of pick work, no premature debit')
        for turn in (0,1):
            for seat in g.children:
                pick=1+(seat+1+turn)%2
                work(g,seat,pick)
            press(g,g.children)
            snap(g,-92,-12)
            if turn==0:
                for seat in g.children:
                    until(g,seat,score=1)
                press(g,g.children,False)
                # The same recipe cannot satisfy both personal requirements.
                work(g,guest,2 if guest==2 else 1)
                assert forge(g,guest)[3][guest-1][1]==0
            else:
                agree(g,'-',day=3,phase='night')
                press(g,g.children,False)
        last=forge(g)
        assert last[0]==iron-count*2
        if render:
            assert last[2],last
            go(g,1,(-250,-145),164)
            snap(g,21,-5)
            g.do(1,'journal')
            g.shot(1)
            g.do(1,'journal')
        g.stop()
        data=saved(g)
        assert data['story']['phase']=='night'
        for seat in range(1,count+1):
            p=data['players'][f'local-{seat}']
            b=data['story']['smiths'][seat-1]
            assert {t['id'] for t in b['heads']}=={'iron_axe','iron_pick'}
            assert all(t['maker']==p['name'] and t['quality'] in ('Normal','Fine','Masterwork') for t in b['heads'])
            assert b['geodes']==bags[seat-1][0] and p['skills']['smithing']['xp']>0
            expect=[f"{t['id']}/{p['name'].replace(' ','_')}/{t['quality']}" for t in b['heads']]
            assert last[3][seat-1][4]==expect
        g.start()
        agree(g,'-',day=3,phase='night')
        for seat in g.children:
            again=forge(g,seat)
            assert again[0]==last[0] and again[3]==last[3],again
            assert sample_lots(g,seat)[3]['forge']==lot
        for book in ranks(g).values():
            assert book[guest]['mining']['level']>1 and all(p['smithing']['xp']>0 for p in book.values())
        events=g.events()
        for action,n in [('mission_done',3),('day_ended',1),('lot_delivery',4),('iron_mined',2),
                         ('soot_petted',1),('tool_forged',count*2),('hammer_paused',1)]:
            assert sum(e['v']==1 and e['verb']==action for e in events)==n,action
        assert all(e['details']['source']=='primary' for e in events if e['verb']=='world_loaded')
        print(f'PASS {count} peers through night 3, all {count*2} heads with personal maker and quality, mining and smithing XP, geode still in seat {guest} bag')
    finally:
        g.stop()
    g.check_logs()


if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('count',type=int,choices=(1,4,8))
    parser.add_argument('--render',type=int,default=0)
    a=parser.parse_args()
    check(a.count,a.render)
