"""Play from the first fire through the last available lesson on one named save.

There is no listener, day jump, starter inventory or injected mission progress.
The only redirection is from Saved/Worlds to Saved/Tests/<run>/Worlds.
"""
import argparse
import json
import time

import test_cooking as cook
import test_days as later
import test_farm as farm
import test_forge as smith
import test_hunt as hunt
import test_welcome as welcome
from test_lessons import book, finish, page, pick, talk, visit
from test_skills import harvest, saved
from test_story import agree, until, work
from test_thorns import Battle
from test_welcome import go, WORLD


LAST=json.loads((WORLD/'village.json').read_bytes())['tutorial_days']


class Profile(Battle):
    visits=False

    def __init__(self, name, render=0):
        super().__init__(1,render,story=False)
        self.select(name)

    def select(self,name):
        assert not self.children and name.isalnum() and len(name)<=16
        self.name=name
        self.save=self.path/'Worlds'/('camper-'+name.lower())/'world.json'

    def destination(self,seat):
        assert seat==1
        flags=['-JoinProof'] if self.visits else []
        return [f'/Engine/Maps/Entry?Slot=1?Camper={self.name}','-ProfileProof',*flags],False


def ends(g):
    # The isolated visiting switch keeps its shorter, six-day set of lessons.
    return 6 if g.visits else LAST


def rest(g,day):
    agree(g,'-',day=day,phase='night')
    info=json.loads((WORLD/f'story/day-{day:02}.json').read_bytes())
    target=info['targets'][info['bed']]
    go(g,1,target['at_cm'][:2],target['radius_cm']-24)
    work(g)
    until(g,phase='sleep')
    if day<ends(g):
        until(g,phase='day',day=day+1,timeout=25)
    else:
        until(g,day=ends(g),phase='morning',finished=1)


def forge(g):
    agree(g,'soot',day=3)
    talk(g,'chimney',restart=True)
    pick(g,2)
    finish(g,'chimney')
    talk(g,'iron')
    for rock in smith.RULES['outcrop'][:2]:
        go(g,1,rock,206)
        harvest(g,1,rock,'rock_mined')
    agree(g,'bellows')
    finish(g,'iron')
    talk(g,'wake_fire')
    go(g,1,smith.DOOR,249)
    smith.press(g,[1])
    until(g,hands=1)
    until(g,focus='tool_heads',timeout=17)
    smith.press(g,[1],False)
    for i in (1,2):
        work(g,1,i)
        smith.press(g,[1])
        if i==1:until(g,score=1)
        else:until(g,phase='dusk')
        smith.press(g,[1],False)
    finish(g,'wake_fire',card=True)
    agree(g,'-',day=3,phase='night')
    assert len(smith.forge(g)[3][0][4])==2
    print('PASS continued through Tobin from the first two nights with both tools')


def standalone(text):
    # Unreal Trace has a separate local diagnostics port in Development.
    loads=[s for s in text.splitlines() if 'LogLoad: LoadMap:' in s]
    assert any('?Slot=1?Camper=' in s for s in loads)
    assert all('?listen' not in s.lower() for s in loads)
    assert not any('listening on port' in s and 'LogTrace:' not in s for s in text.splitlines())


def verify(g):
    state=g.checkpoint()
    assert list(state['players'])==['local-1']
    assert state['players']['local-1']['name']==g.name
    assert state['story']['finished'] and state['story']['day']==ends(g)
    assert state['story']['format']==4 and not state['story']['homes']
    assert not g.actors('homestead_staked') and not g.actors('mailbox_admired')
    assert all(e['v']==1 for e in g.events())
    missions=[m for i in range(1,ends(g)+1) for m in json.loads((WORLD/f'story/day-{i:02}.json').read_bytes())['missions']]
    ids=[m['id'] for m in missions]
    cards=[m['id'] for m in missions if 'job_card' in m]
    for verb in ('conversation_started','briefing_heard','mission_started','mission_done'):
        assert [e['target'] for e in g.actors(verb)]==ids,verb
    timeline=[(e['verb'],e['target']) for e in g.events() if e['verb'] in
              ('conversation_started','briefing_heard','mission_started','mission_done')]
    assert timeline==[(v,m) for m in ids for v in
                      ('conversation_started','briefing_heard','mission_started','mission_done')]
    assert [e['target'] for e in g.actors('job_card_seen')]==cards
    assert len(g.actors('tutorial_completed'))==1
    assert page(g).ready==1
    from test_lessons import scenes
    told=[k[0] for k in scenes() if k[0] in ids]
    assert [e['target'] for e in g.actors('scene_finished')]==told
    for p in g.logs:
        standalone(p.read_text(errors='replace'))
    assert all(e['details']['source']=='primary' for e in g.actors('world_loaded'))
    book(g,len(cards))
    visit(g)
    print('PASS',len(missions),'briefings and missions in order,',len(cards),'cards exactly once and reread after restart')
    if g.visits:
        print('PASS isolated preview unlocked after the final sleep and stayed unlocked on restart')
    else:
        print('PASS no listener, co-op opened only after the last lesson, one unchanged player identity through all eleven solo days')


def run(name,render,visits=False):
    g=Profile(name,render)
    g.visits=visits
    try:
        welcome.check(1,render,False,g)
        g.start()
        rest(g,2)
        forge(g)
        rest(g,3)
        hunt.weapons(g,1)
        hunt.follow(g,1)
        hunt.forest(g)
        rest(g,4)
        farm.sow(g)
        farm.scarecrow(g)
        farm.harvest(g)
        farm.next_morning(g)
        until(g,day=6,phase='day')
        cook.build(g)
        cook.soup(g)
        cook.discoveries(g)
        cook.pies(g)
        assert not page(g).ready and not g.actors('tutorial_completed')
        assert all('VALLEY ready' not in p.read_text(errors='replace') for p in g.logs)
        for day in range(6,ends(g)):
            rest(g,day)
            assert not page(g).ready and not g.actors('tutorial_completed')
            later.play(g,day+1)
        rest(g,ends(g))
        # The gate changes on the final morning in the running solo world.
        # A reload or a hosting request must never be needed to open it.
        assert page(g).ready==1
        live=g.children[1][1].read_text(errors='replace')
        assert live.count('VALLEY ready')==1
        assert len(g.actors('tutorial_completed'))==1
        print('PASS final morning opened the valley and visits together before a restart')
        g.shot(1)
        g.stop()
        g.start()
        until(g,phase='morning',day=ends(g),finished=1)
        verify(g)
        g.stop()
        closed=g.save.read_bytes()
        g.select('Rowan' if name!='Rowan' else 'Heather')
        g.start()
        agree(g,'meet_bramble',day=1,phase='day',wood=0)
        talk(g,'first_fire',restart=True)
        g.stop()
        assert saved(g)['story']['day']==1
        g.select(name)
        assert g.save.read_bytes()==closed
        g.start()
        until(g,phase='morning',day=ends(g),finished=1)
        print('PASS another player started day one, restarted during speech and left the first village byte-identical')
    finally:
        g.stop()
    g.check_logs()
    return g.save


if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('name',nargs='?',default='Willow')
    parser.add_argument('--render',type=int,choices=(0,1),default=0)
    parser.add_argument('--visits',action='store_true',help='Use the isolated end-of-lessons test switch')
    args=parser.parse_args()
    start=time.monotonic()
    run(args.name,args.render,args.visits)
    print('PASS including',6 if args.visits else LAST,'chapters and all cold launches,',round((time.monotonic()-start)/60,1),'minutes')
