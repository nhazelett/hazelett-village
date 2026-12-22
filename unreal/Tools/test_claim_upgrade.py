"""Resume old Day 2 playtests on both sides of the retired land claim.

Pass one or more archived format 2 JSON snapshots from Saved/Tests/<id>.
The game runs on a fresh copy of each. No production profile is opened.
"""
import argparse
import json
from pathlib import Path

from test_lessons import finish, page, pick, talk
from test_story import agree
from test_thorns import Battle


def check(path):
    path=path.resolve(strict=True)
    assert path.parent.name.isdecimal() and path.parents[1].name=='Tests' and path.suffix=='.json'
    source=path.read_bytes()
    world=json.loads(source)
    old=world['story']
    assert old['format']==2 and old['day']==2 and old['phase']=='day'
    assert len(world['players'])==1
    step=old['progress'][-1]['step']
    assert step in ('claim_home','town_plan','band_post','cottage_look')
    at_music=step!='cottage_look'
    expected='band_post' if at_music else 'cottage_look'
    mission='music_home' if at_music else 'first_nail'
    g=Battle(1,story=False)
    g.save.write_bytes(source)
    try:
        for n in (1,2):
            g.start()
            agree(g,expected,day=2,phase='day')
            page(g,offer=mission,kind='none',blocked=0)
            g.do(1,'claim claim_home')
            g.do(1,'claim town_plan')
            agree(g,expected,day=2)
            latest=g.checkpoint()
            story=latest['story']
            assert story['format']==5 and story['homes']==old['homes']
            assert story['lots']==old['lots'] and story['porch']==old['porch']
            assert latest['gathering']['stockpile']==world['gathering']['stockpile']
            assert all(s['step'] not in ('claim_home','town_plan') for s in story['progress'])
            mark=story['progress'][-1]
            assert not mark['closed'] and not any(mark['briefing']+mark['counts']+mark['picks'])
            assert len(g.actors('world_loaded'))==n
            assert all(e['details']['source']=='primary' for e in g.actors('world_loaded'))
            assert not g.actors('homestead_staked') and not g.actors('mission_started')
            if n==1:g.stop()
        if at_music:
            talk(g,mission)
            pick(g,1)
            finish(g,mission)
            agree(g,'cottage_look',day=2)
        latest=g.checkpoint()['story']
        assert latest['homes']==old['homes'] and latest['porch']
        assert not any(e['target'] in ('own_place','claim_home','town_plan') for e in g.events())
    finally:
        g.stop()
    g.check_logs()
    assert path.read_bytes()==source
    print('PASS',step,'to',expected,'through two primary loads, Band House choice saved, no stake required')


if __name__=='__main__':
    p=argparse.ArgumentParser()
    p.add_argument('snapshots',type=Path,nargs='+')
    for snapshot in p.parse_args().snapshots:
        check(snapshot)
