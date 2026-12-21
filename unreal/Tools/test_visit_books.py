"""Follow two names through the real title actions, books and guest cooking."""
import argparse
from pathlib import Path

import test_trail
from test_cooking import add, tap, kitchen, sync, POT, EAT
from test_hunt import watch, DATA
from test_lessons import book
from test_welcome import go
from test_visits import Visits, rename, equipment


class ThroughMenu(Visits):
    def destination(self,seat):
        if not self.host:
            return super().destination(seat)
        return ['-ProfileProof','-JoinProof',f'-CampSeat={seat}',f'-CampPlayer={self.current[seat-1]}',
                f'-port={test_trail.PORT}'],seat==1


def dish(g,seat,recipe,row):
    go(g,seat,POT,174)
    for item in recipe:
        add(g,seat,item)
    tap(g,seat,'One')
    assert kitchen(g,seat).ready
    sync(g,lambda k:k.book==row+1 and k.pot==k.ready==0)
    tap(g,seat,'P')
    for _ in range(12):
        k=kitchen(g,seat)
        assert k.journal
        if k.row==row:break
        tap(g,seat,'T')
    assert k.action==EAT and k.row==row
    tap(g,seat)
    k=kitchen(g,seat)
    assert k.maximum==row+99 and k.fed>1180,k
    tap(g,seat,'P')


def observe(g,seat,animal,name):
    where=next(a for a in DATA['species'] if a['id']==animal)['at_cm']
    go(g,seat,where[:2],183)
    for peer in g.children:
        watch(g,peer,lambda f:f.animals[animal].finder==name,20)


def check(paths):
    g=ThroughMenu(paths)
    host,guest=g.names
    try:
        g.play([guest],False)
        g.start()
        rename(g,1,'Delta')
        observe(g,1,'pheasant',guest)
        dish(g,1,['Potato'],3)
        g.stop()
        print('PASS visitor earned a new sword name, field entry, recipe and first taste at home')
        g.play([host,guest])
        g.start()
        g.agree(0)
        for p in g.logs[-2:]:
            assert 'CAMP_MENU ready' in p.read_text(errors='replace')
        equipment(g,{host:'Reed',guest:'Delta'})
        for peer in (1,2):watch(g,peer,lambda h:h.animals['pheasant'].finder==guest)
        assert kitchen(g,2).maximum==102 and kitchen(g,1).maximum==101
        assert 0<kitchen(g,2).fed<=1200
        print('PASS title Host and Join, sword and field notes, transferred Well Fed clock and stamina')
        observe(g,2,'stag',guest)
        dish(g,2,['Potato','Leek'],4)
        g.stop()
        for i,n in enumerate(g.names):
            doc=g.home(n)['story']
            assert doc['hunt']['animals'] and all(next(a for a in doc['hunt']['animals'] if a['iD']==animal)['finder']==guest
                 for animal in ('pheasant','stag'))
            cooking=doc['kitchen']
            for key in ('potato_soup','blanket'):
                assert next(e for e in cooking['book'] if e['iD']==key)['finders']==[guest]
            assert cooking['book'][0]['finders']==[n]
            if not i:
                assert cooking['book'][1]['finders']==[host,guest]
                assert len(cooking['people'][0]['tastes'])==1
        g.play([guest])
        g.start()
        g.agree(0)
        assert kitchen(g,1).maximum==103 and kitchen(g,1).fed>0
        book(g,7)
        g.stop()
        print('PASS both villages credit the finder, each kept its own first stew, earned stamina and all seven cards at home')
    finally:g.stop()
    g.inspect()


if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('world',nargs=2,type=Path)
    check(parser.parse_args().world)
