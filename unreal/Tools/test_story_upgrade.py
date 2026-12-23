"""Open copies of pre-lesson automated test worlds twice in the actual game."""
import argparse
import copy
import json
from pathlib import Path

from test_thorns import Battle
from test_story import until


def in_transit(previous, number, kitchen=False):
    old=copy.deepcopy(previous)
    story=old['story']
    name='kitchen' if kitchen else 'forge'
    key=('stall_' if kitchen else 'repair_')+str(number)
    steps=story['progress']
    i=next(i for i,r in enumerate(steps) if r['step']==key)
    story['progress']=steps[:i+1]
    story['progress'][-1].update(closed=False,counts=[0])
    story['phase']='day'
    story['bundles']=[10]+[0]*7
    lot=next(lot for lot in story['lots'] if lot['id']==name)
    done=number-1
    if kitchen:
        lot.update(wood=done*10,stage=['staked','framed','roofed'][done],contributors=int(done>0))
        k=story['kitchen']
        k.update(book=[],supper=0,shelf=[],sale=0,customer=0)
        for p in k['people']:
            p.update(name='',firstItem='',pot=[],baking='',ready=0,tastes=[],fedUntil=0,bonus=0,
                     trailFood=False,sold=0,lastSale='')
            for key in ('meals','fruit'):p[key]['goods']=[]
        # This test starts before tasting, so it cannot have bonus stamina.
        for player in old['players'].values():player.pop('vitals',None)
    else:
        lot.update(wood=done//2*10,stone=(done+1)//2*10,stage='staked',quarters=done,contributors=int(done>0))
        story.pop('smiths',None)
    return old,'wood' if kitchen or number%2==0 else 'stone'


def check(old,refund=None):
    g=Battle(1,story=False)
    story=old['story']
    expected=dict(old['gathering']['stockpile'])
    if refund:expected[refund]+=sum(story['bundles'])
    g.save.write_text(json.dumps(old))
    try:
        for attempt in (1,2):
            g.start()
            until(g,day=story['day'],timeout=40)
            data=g.checkpoint()
            g.stop()
            assert len(g.actors('world_loaded'))==attempt
            assert all(x['details']['source']=='primary' for x in g.actors('world_loaded'))
            now=data['story']
            assert now['format']==6
            assert now['homes']==story['homes']
            assert data['gathering']['stockpile']==expected
            assert not any(now['bundles'])
            assert all(x['step'] not in ('claim_home','town_plan','repair_1','repair_2','repair_3','stall_1','stall_2') for x in now['progress'])
            assert not g.actors('job_card_seen') and not g.actors('mission_started')
            for k,v in old['players'].items():
                assert data['players'][k]['skills']==v['skills']
            if 'kitchen' in story:
                assert now['kitchen']['book']==story['kitchen']['book']
            if 'smiths' in story:
                assert now['smiths']==story['smiths']
            for lot in story['lots']:
                current=next(v for v in now['lots'] if v['id']==lot['id'])
                assert all(lot[k]==current[k] for k in ('quarters','wood','stone','contributors'))
            if refund:
                assert now['progress'][-1]['step'] in ('stall_3','repair_4')
                assert not now['progress'][-1]['closed']
        print('PASS day',story['day'],story['progress'][-1]['step'],'format 1 to 6, two primary loads, skills and paid materials intact, refund',refund or 'none')
    finally:
        g.stop()
    g.check_logs()


if __name__=='__main__':
    p=argparse.ArgumentParser()
    p.add_argument('legacy',type=Path,help='Earlier Development package Village folder')
    p.add_argument('runs',nargs='+',help='Only numeric IDs in the isolated Saved/Tests folder')
    p.add_argument('--deliveries',action='store_true')
    a=p.parse_args()
    for run in a.runs:
        assert run.isdecimal() and 12<=len(run)<=16
        path=a.legacy/'Saved/Tests'/run/'world.json'
        source=path.read_bytes()
        original=json.loads(source)
        s=original['story']
        assert s['format']==1
        check(original)
        if a.deliveries and len(original['players'])==1 and s['phase']=='night' and s['day'] in (3,6):
            for i in range(1,5 if s['day']==3 else 4):
                check(*in_transit(original,i,s['day']==6))
        assert path.read_bytes()==source
