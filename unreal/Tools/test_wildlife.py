"""Extra coverage on disposable copies of a finished day-four bot camp."""
import argparse
import json
import time

from play import ROOT
from test_hunt import Battle, agree, field, saved, watch, go


def check(source,count,render):
    # Restrict input to the isolated bot area. Never open a real village save.
    assert source.isdecimal() and len(source)>11
    original=ROOT/'Saved/Tests'/source/'world.json'
    before=original.read_bytes()
    data=json.loads(before)
    assert data['story']['day']==4 and data['story']['phase']=='night'
    assert len(data['players'])==count and count>=4
    hunt=data['story']['hunt']
    # A known rare coat, ready to spot. No rewards, hits or XP are seeded.
    hare=hunt['animals'][0]
    assert hare.get('id',hare.get('iD'))=='hare'
    hare.update(gone=False,away=False,wounds=0,remaining=0,fine=True,mark=6)
    player=hunt['players'][1]
    old=player['bag']['goods']
    old_total=sum(item['count'] for item in old if item['item']=='Tail tuft' and item['fine'] and item['mark']==6)
    for i,(x,y) in enumerate([(-218,465),(786,-546),(-954,-835),(-2305,425)],1):
        data['players'][f'local-{i}']['position']=[.01*y,.93,-.01*x]
    g=Battle(count,render,story=False)
    g.save.write_text(json.dumps(data))
    try:
        g.start()
        agree(g,'-',phase='night')
        g.do(2,'etch $$$')
        assert field(g,2).players[2].name==player['sword']
        for seat in range(1,5):
            g.do(seat,'bow')
            watch(g,seat,lambda h:h.players[seat].drawn)
        g.do(1,'aim owl fire')
        time.sleep(.8)
        g.do(1,'aim lesson fire')
        assert not g.actors('animal_hit') and len(g.actors('bow_fired'))==2
        print('PASS arrows through the owl and teaching hare, no wounds. Invalid sword names rejected')
        for seat,key in [(2,'hare'),(3,'doe'),(4,'boar')]:
            g.do(seat,'aim '+key+' fire')
            if key=='hare':
                watch(g,seat,lambda h:h.animals[key].gone)
            else:
                watch(g,seat,lambda h:h.animals[key].wounds==1 and h.animals[key].away)
        g.stop()
        first=saved(g)['story']['hunt']
        tag=next(it for it in first['players'][1]['bag']['goods']
                 if it['item']=='Tail tuft' and it['fine'] and it['mark']==6)
        assert tag['maker']==player['owner'] and tag['origin']=='Home Meadows' and tag['count']==old_total+1
        assert all(any(it['item']==key and it['fine'] for it in first['stock']['goods']) for key in ['Hare meat','Soft fur'])
        assert all(p['bag']==q['bag'] for i,(p,q) in enumerate(zip(first['players'],hunt['players'])) if i!=1)
        g.start()
        agree(g,'-',phase='night')
        for seat in g.children:
            h=field(g,seat)
            assert h.players[2].goods==len(first['players'][1]['bag']['goods'])
            assert h.animals['doe'].wounds==1 and h.animals['boar'].wounds==1
        assert g.checkpoint()['story']['hunt']['players'][1]['bag']==first['players'][1]['bag']
        print('PASS marked Fine trophy, exact catcher and place, shared Fine drops and two wounded animals on reload')
        for seat,key,hits,point in [(3,'doe',2,(-1140,-1037)),(4,'boar',3,(-2227,-681))]:
            go(g,seat,point,135)
            g.do(seat,'bow')
            watch(g,seat,lambda h:h.players[seat].drawn)
            for _ in range(hits-1):
                time.sleep(.74)
                g.do(seat,'aim '+key+' fire')
            watch(g,seat,lambda h:h.animals[key].gone)
            assert len([e for e in g.actors('animal_hit') if e['target']==key])==hits
        assert [e['target'] for e in g.actors('creature_taken')]==['hare','doe','boar']
        assert all(e['details']['source']=='primary' for e in g.actors('world_loaded'))
        print('PASS doe and boar ran on first hit, took two and three arrows respectively')
    finally:
        g.stop()
    assert before==original.read_bytes()
    g.check_logs()


if __name__=='__main__':
    p=argparse.ArgumentParser()
    p.add_argument('source')
    p.add_argument('count',type=int,choices=(4,8))
    p.add_argument('--render',type=int,default=0)
    options=p.parse_args()
    check(options.source,options.count,options.render)
