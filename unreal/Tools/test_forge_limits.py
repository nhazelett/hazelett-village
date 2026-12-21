"""Exercise contested iron and the two tool checks separately from the playthrough."""
import argparse
import json
import time

from test_forge import DOOR, PAGE, RULES, Trail, agree, forge, go, harvest, press, saved, work
from test_welcome import POINTS


def seed(g):
    players=[(DOOR[0]+x,DOOR[1]+y,-90) for x,y in [(-132,95),(132,95)]]
    for k in ['pine-009','stone-13']:
        x,y=POINTS[k]
        players.append((x+174,y-72,0))
    g.seed(players+[(-265,94,0),(-400,-220,0),(-534,67,0),(221,518,0)])
    data=saved(g)
    steps=[]
    for m in PAGE['missions']:
        for s in m['steps']:
            if s['id']=='repair_4':
                # Old fully paid workshop, before the village began doing the work.
                steps.extend(dict(step=f'repair_{i}',need=10,counts=[10],
                                  roster=(1<<g.count)-1,closed=True,picks=[]) for i in range(1,5))
                continue
            need=int(1000*s['seconds']) if 'seconds' in s else s.get('amount',1)
            shared=s['scope']=='shared'
            steps.append(dict(step=s['id'],need=need,counts=[need] if shared else [0]*8,
                              roster=(1<<g.count)-1,closed=shared,picks=[]))
    bags=[dict(geodes=0,missed=0,work_ms=0,choice=0,heads=[]) for _ in range(8)]
    bags[1]['missed']=RULES['geode']['guaranteed_by']-1
    lots=[dict(id='forge',stage='finished',wood=20,stone=20,contributors=3,quarters=4),
          dict(id='band_house',stage='roofed',wood=0,stone=0,contributors=0,quarters=0)]
    data.update(schema_version=4,story=dict(format=1,day=3,phase='day',beds=0,finished=False,
                progress=steps,lots=lots,bundles=[0]*8,smiths=bags),
                gathering=dict(play_seconds=1,stockpile=dict(wood=0,stone=0,iron=1),sites={}))
    g.save.write_text(json.dumps(data))


def check(count):
    g=Trail(count,story=False)
    seed(g)
    targets={3:'pine-009',4:'stone-13'}
    try:
        g.start()
        agree(g,'tool_heads',day=3)
        assert forge(g)[0]==1
        for seat,site in targets.items():
            work(g,seat,1)
            g.do(seat,'gather '+site)
        time.sleep(.82)
        assert all(not b[1] for b in forge(g)[3])
        assert not any(e['verb']=='gather_hit' for e in g.events())
        for seat in (1,2):
            work(g,seat,1)
        press(g,(1,2))
        time.sleep(4.3)
        press(g,(1,2),False)
        iron,_,_,bags=forge(g)
        assert iron==0 and sum(len(b[4]) for b in bags)==1 and not any(b[3] for b in bags),bags
        assert sum(e['verb']=='tool_forged' for e in g.events())==1
        g.stop()
        g.start()
        agree(g,'tool_heads',day=3)
        for seat in g.children:
            assert forge(g,seat)[3]==bags
        print(f'PASS {count} peers, remote selection denied, two smiths on one iron produced one head across restart')
        go(g,2,'stone-01',217)
        harvest(g,2,'stone-01','rock_mined')
        assert forge(g)[3][1][0]==1
        go(g,2,RULES['outcrop'][0],219)
        harvest(g,2,RULES['outcrop'][0],'rock_mined')
        for seat in targets:
            go(g,seat,DOOR,248)
            work(g,seat,seat-2)
        press(g,targets)
        time.sleep(4.4)
        press(g,targets,False)
        for seat,key in targets.items():
            go(g,seat,key,222)
            harvest(g,seat,key,'tree_felled' if seat==3 else 'rock_mined')
        g.stop()
        data=saved(g)
        assert data['story']['smiths'][1]['geodes']>=1
        for seat,key in targets.items():
            hits=[e['details']['tool'] for e in g.events() if e['target']==key and e['verb']=='gather_hit']
            assert hits and set(hits)=={RULES['recipes'][seat-3]['id']},hits
        print('PASS ordinary rock broke the saved dry spell, both tier 2 sites blocked until the right tool then harvested')
    finally:
        g.stop()
    g.check_logs()


if __name__=='__main__':
    p=argparse.ArgumentParser()
    p.add_argument('count',type=int,choices=[4,8])
    check(p.parse_args().count)
