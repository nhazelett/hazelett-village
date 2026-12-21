"""Take independent solo saves into one village and then home on real clients.

With no paths each camper first plays the six available days. --world may
supply existing test_solo outputs for repeat runs. Never open production saves.
"""
import argparse
import json
import math
from pathlib import Path
import time

import test_trail
from test_thorns import Battle
from test_lessons import page, visit
from test_skills import agree, harvest, saved
from test_welcome import go, town, together
from test_forge import forge
from test_hunt import field, watch
from test_solo import run

NAMES=['Willow','River','Cedar','Maple','Aspen','Holly','Alder','Birch']
SWORDS=['Ember','Current','Fir','Leaf','Sky','Ivy','Briar','Bark']


def slot(seat):
    return f'local-{seat}'


class Visits(Battle):
    def __init__(self,paths,render=0):
        super().__init__(len(paths),render,story=False)
        self.names=[]
        self.homes={}
        self.originals={}
        self.seeds={}
        for path in map(Path,paths):
            path=path.resolve(strict=True)
            assert path.name=='world.json' and path.parent.parent.name=='Worlds'
            assert path.parents[3].name=='Tests' and path.parents[2].name.isdecimal()
            raw=path.read_bytes()
            doc=json.loads(raw)
            name=doc['players'][slot(1)]['name']
            assert name not in self.names and name.isalnum()
            assert doc['story']['finished'] and len(doc['players'])==1
            self.names.append(name)
            self.originals[path]=raw
            self.homes[name]=self.path/'Worlds'/('camper-'+name.lower())/'world.json'
            self.homes[name].parent.mkdir(parents=True)
            self.homes[name].write_bytes(raw)
            self.seeds[name]=doc
        self.play(self.names)

    def play(self,names,host=True):
        assert not self.children
        self.current=list(names)
        self.count=len(names)
        self.host=host
        self.save=self.homes[self.current[0]]

    def destination(self,seat):
        url=('/Engine/Maps/Entry?'+('listen?' if self.host else '')+'Slot=1' if seat==1
             else f'127.0.0.1:{test_trail.PORT}')
        return [url+'?Camper='+self.current[seat-1],'-ProfileProof','-JoinProof'],seat==1 and self.host

    def launch(self,seat,extras=()):
        # The host assigns new seats, not the client URL. Avoid making a race
        # between process startups part of the expected name-to-seat order.
        super().launch(seat,extras)
        self.wait(seat,self.ready,100)

    def home(self,name):
        return json.loads(self.homes[name].read_bytes())

    def inspect(self):
        self.check_logs()
        for log in self.logs:
            assert 'saved in host village only' not in log.read_text(errors='replace')
        for source,raw in self.originals.items():
            assert source.read_bytes()==raw
        for path in self.homes.values():
            if not (path.parent/'events.jsonl').exists():continue
            for line in (path.parent/'events.jsonl').read_bytes().splitlines():
                event=json.loads(line)
                if event['verb']=='world_loaded': assert event['details']['source']=='primary'


def equipment(g,swords):
    state=g.checkpoint()
    for seat in g.children:
        f=field(g,seat)
        assert f.trail
        bags=forge(g,seat)[3]
        for i,name in enumerate(g.current,1):
            row=f.players[i]
            assert row.owner==name and row.name==swords[name] and row.bow,(seat,i,row)
            home=g.home(name)
            personal=home['story']['hunt']['players'][0]
            assert row.goods==len(personal['bag']['goods'])
            assert row.post==personal['post']['score'] and row.mark==personal['mark']['score']
            assert state['story']['hunt']['players'][i-1]['bag']==personal['bag']
            tools=home['story']['smiths'][0]
            assert bags[i-1][0]==tools['geodes']
            assert bags[i-1][-1]==['/'.join((t['id'],t['maker'],t['quality'])) for t in tools['heads']]
            assert state['players'][slot(i)]['look']==home['players'][slot(1)]['look']
    agree(g,{i:g.home(n)['players'][slot(1)]['skills'] for i,n in enumerate(g.current,1)})


def rename(g,seat,name):
    time.sleep(.24)
    g.do(seat,'etch '+name)
    for observer in g.children:
        watch(g,observer,lambda s:s.players[seat].name==name)


def check(paths,render):
    g=Visits(paths,render)
    host,guest=g.names[:2]
    swords=dict(zip(g.names,SWORDS))
    guest_story=g.seeds[guest]['story']
    host_story=g.seeds[host]['story']
    try:
        g.start()
        g.agree(0)
        assert all(page(g,i).ready for i in g.children)
        for seat,name in enumerate(g.names,1):
            rename(g,seat,swords[name])
        equipment(g,swords)
        for seat,name in enumerate(g.names,1):
            initial=g.seeds[name]
            state=saved(g)
            assert initial['players'][slot(1)]['skills']==state['players'][slot(seat)]['skills']
            assert initial['story']['hunt']['players'][0]['bag']==state['story']['hunt']['players'][seat-1]['bag']
            assert initial['story']['smiths'][0]==state['story']['smiths'][seat-1]
            assert initial['story']['kitchen']['people'][0]['tastes']==state['story']['kitchen']['people'][seat-1]['tastes']
            assert initial['story']['kitchen']['people'][0]['meals']==state['story']['kitchen']['people'][seat-1]['meals']
        assert state['story']['lots']==host_story['lots'] and state['story']['homes']==host_story['homes']
        assert state['trade']==g.seeds[host]['trade'] and state['gathering']['stockpile']==g.seeds[host]['gathering']['stockpile']
        assert state['story']['farm']['beds']==host_story['farm']['beds']
        assert len(g.actors('joined_village'))==len(paths)-1
        print('PASS',len(paths),'individual graduates, host village unchanged, gear, maker tags, personal medals, meals and skills on every client')
        if render:
            visit(g,2,1)
            visit(g,1,2)
            print('PASS both local talk cameras remained independent')
        go(g,2,(-1290,1540),100)
        g.do(2,'key F down')
        g.do(2,'key F up')
        time.sleep(.5)
        homes=town(g,2).homes
        assert len(homes)==2,homes
        together(g,homes=homes)
        g.do(2,'claim claim_home')
        time.sleep(.2)
        assert len(g.actors('homestead_staked'))==1
        go(g,2,'stone-10',201)
        harvest(g,2,'stone-10','rock_mined')
        before=g.seeds[guest]['players'][slot(1)]['skills']['mining']['level']
        earned=g.checkpoint()['players'][slot(2)]['skills']['mining']
        assert earned['level']>before,(before,earned)
        equipment(g,swords)
        g.stop()
        assert g.home(guest)['players'][slot(1)]['skills']['mining']==earned
        assert g.home(guest)['story']['homes']==guest_story['homes']
        assert g.home(guest)['story']['lots']==guest_story['lots']
        assert g.home(guest)['story']['farm']['beds']==guest_story['farm']['beds']
        assert g.home(guest)['gathering']['stockpile']==g.seeds[guest]['gathering']['stockpile']
        assert g.home(guest)['trade']==g.seeds[guest]['trade']
        assert g.home(guest)['players'][slot(1)]['position']==g.seeds[guest]['players'][slot(1)]['position']
        assert any(e['details']['direction']=='out' for e in g.actors('profile_carried'))
        print('PASS host kept the stone and one new homestead, visitor kept the level and their own untouched land')

        # Reconnect in a different order. The visiting player keeps their seat.
        g.launch(1)
        for seat in reversed(range(2,len(paths)+1)):
            g.launch(seat)
        g.agree(0)
        together(g,homes=homes)
        equipment(g,swords)
        # River planted a stake. The others must keep their unplaced stake
        # across a disconnect and be able to choose a plot on a later visit.
        arrivals=g.actors('joined_village')[len(paths)-1:]
        assert len(arrivals)==len(paths)-1
        assert {e['details']['name']:e['details']['stake'] for e in arrivals}=={
            name:name!=guest for name in g.names[1:]}
        for seat in range(3,len(paths)+1):
            a=(seat-1)*math.pi/4
            go(g,seat,(-2010*math.cos(a),2010*math.sin(a)),155)
            g.do(seat,'key F down')
            g.do(seat,'key F up')
            time.sleep(.4)
            homes=town(g).homes
            assert len(homes)==seat,(seat,homes)
            together(g,homes=homes)
        assert len(g.actors('homestead_staked'))==len(paths)-1
        g.stop()
        print('PASS reverse-order reconnect kept every seat, used stakes stayed placed, remaining visitors chose their own plots')

        # The visitor can host, earn more, and return with the newer copy.
        g.play([guest,host])
        g.start()
        g.agree(0)
        assert g.checkpoint()['players'][slot(1)]['skills']['mining']==earned
        equipment(g,swords)
        swords[guest]='Homeward'
        rename(g,1,swords[guest])
        g.stop()
        g.play([host,guest])
        g.start()
        g.agree(0)
        equipment(g,swords)
        together(g,homes=homes)
        g.stop()
        events=g.actors('joined_village')+g.actors('profile_carried')
        assert all(e['v']==1 for e in events)
        print('PASS visitor hosted at home with earned level, then brought the newer sword back')
    finally:
        g.stop()
    g.inspect()


if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('count',type=int,choices=(2,4,8))
    parser.add_argument('--world',action='append',type=Path)
    parser.add_argument('--render',type=int,choices=(0,2),default=0)
    args=parser.parse_args()
    worlds=args.world or [run(n,0,True) for n in NAMES[:args.count]]
    assert len(worlds)==args.count
    check(worlds,args.render)
