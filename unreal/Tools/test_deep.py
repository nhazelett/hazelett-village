"""One whole trip through the deep wood, played alone with real buttons.

The game's own pilot (-DeepPilot, never in a shipping build) walks, blocks,
rolls and swings. This script only sets the start, watches the logs and reads
the save. --film writes numbered pictures for a video.
"""
import argparse
import json
import re
import shutil
import time

from test_trail import Trail

OFFSET=327680
GATE=(5310,-1190)
FIGHTS=6


class Trip(Trail):
    def __init__(self,seed,render,source=None):
        super().__init__(1,render,story=False)
        self.deep=seed
        self.owned={}
        self.known=[]
        x,y=GATE[0]-900,GATE[1]
        self.seed([(x,y,0)])
        if source:
            world=json.loads(source.read_bytes())
            world['players']['local-1'].update(position=[y/100,.93,-x/100],yaw=0)
        else:world=json.loads(self.save.read_bytes())
        world['players']['local-1']['area']='whisperwood'
        self.save.write_text(json.dumps(world))

    def lines(self,mark):
        _,log=self.children[1]
        return [row.split(mark+' ',1)[1] for row in log.read_text(errors='replace').splitlines() if mark+' ' in row]


def sample(row):
    clock,rest=row.split(' ',1)
    return dict(clock=float(clock),**{k:float(v) for k,v in re.findall(r'(\w+)=(-?[\d.]+)',rest)})


def play(g,level,film,limit,trips=None):
    """One trip at this level. trips counts every trip so far, this one too."""
    trips=trips or level
    best=max(level,json.loads(g.save.read_bytes()).get('deep_wood',{}).get('best',0))
    extras=['-DeepPilot',f'-DeepSeed={g.deep}']
    if best>level:extras.append(f'-DeepLevel={level}')
    if film:extras+=['-dumpmovie','-UseFixedTimeStep','-FPS=30']
    g.launch(1,extras)
    process,log=g.children[1]
    end=time.monotonic()+limit
    told=0
    while process.poll() is None:
        assert time.monotonic()<end,(log,g.lines('DEEP_SAMPLE')[-1:])
        steps=g.lines('DEEP_STEP')
        for line in steps[told:]:print('   ',line,flush=True)
        told=len(steps)
        time.sleep(1)
    assert process.returncode==0,log
    rows=[sample(r) for r in g.lines('DEEP_SAMPLE')]
    inside=[r for r in rows if r['in']]
    assert inside and all(r['level']==level for r in inside if r['level']),rows[-1]
    # A camper's middle never leaves the trail, the clearings or the pockets.
    assert max(r['margin'] for r in inside)<20,max(inside,key=lambda r:r['margin'])
    assert any('home' in s for s in g.lines('DEEP_STEP')),rows[-1]
    g.children.pop(1)
    events=g.events()
    seen=lambda verb:[e for e in events if e['verb']==verb]
    assert len(seen('deep_trip_won'))==len(seen('deep_trip_started'))==trips
    assert len(seen('deep_clearing_won'))==FIGHTS*trips
    assert len(seen('deep_forage'))==2*trips and len(seen('deep_fire_lit'))==trips
    world=json.loads(g.save.read_bytes())
    assert world['deep_wood']['best']==best and 'trip' not in world['deep_wood'],world['deep_wood']
    assert world['players']['local-1']['area']=='village'
    if world.get('story'):
        pouch(g,world)
    attacks={}
    for e in seen('foe_attack'):
        key=e['details']['attack'],e['details']['result']
        attacks[key]=attacks.get(key,0)+1
    print('    attacks',' '.join(f'{a}:{r}={n}' for (a,r),n in sorted(attacks.items())))
    print(f"PASS level {level} trip, seed {g.deep}, {inside[-1]['clock']:.0f} s in the wood, {rows[-1]['falls']:.0f} falls",flush=True)


def pouch(g,world):
    """Every creature paid once, and the pouch holds exactly what the log says it got."""
    rows=[e for e in g.events() if e['verb']=='loot_gained']
    trips=0
    paid,total=set(),dict(g.owned)
    for e in g.events():
        if e['verb']=='deep_trip_started':trips+=1
        if e['verb']!='loot_gained':continue
        key=trips,e['target'],e['actor']
        assert key not in paid,key
        paid.add(key)
        for item,count in e['details']['goods'].items():total[item]=total.get(item,0)+count
    hunter=world['story']['hunt']['players'][0]
    found=[e['details']['pattern'] for e in g.events() if e['verb']=='pattern_found']
    assert sorted(hunter['patterns'])==sorted(g.known+found) and len(set(hunter['patterns']))==len(hunter['patterns']),(hunter['patterns'],found)
    held={}
    for item in world['story']['hunt']['players'][0]['pouch']['goods']:
        held[item['item']]=held.get(item['item'],0)+item['count']
    shown=[row.split(' ',3) for row in g.lines('LOOT_SHOWN')]
    assert shown,'nothing on screen'
    print('    pouch',held,'patterns',hunter['patterns'],'lines shown',len(shown))
    assert rows and held==total and held['heartwood']>=3,(held,total)


def back(g):
    """Set the player beside the marker again for the next level."""
    world=json.loads(g.save.read_bytes())
    x,y=GATE[0]-900,GATE[1]
    world['players']['local-1'].update(area='whisperwood',position=[y/100,.93,-x/100],yaw=0)
    g.save.write_text(json.dumps(world))
    g.deep+=1


def middle(g):
    """Close the game inside the wood and open it again. The trip has to carry on."""
    g.launch(1,['-DeepPilot',f'-DeepSeed={g.deep}'])
    end=time.monotonic()+400
    while not any(sample(r)['won'] for r in g.lines('DEEP_SAMPLE')):
        assert time.monotonic()<end and g.children[1][0].poll() is None,g.children[1][1]
        time.sleep(.5)
    g.close(1)
    before=json.loads(g.save.read_bytes())
    trip=before['deep_wood']['trip']
    assert trip['cleared'] and trip['seed']==g.deep and before['players']['local-1']['area']=='whisperwood',before['deep_wood']
    g.launch(1)
    g.do(1,'sample')
    row=json.loads(g.save.read_bytes())
    g.close(1)
    after=json.loads(g.save.read_bytes())
    assert after['deep_wood']==before['deep_wood'] and row['deep_wood']==before['deep_wood'],after['deep_wood']
    assert after['players']['local-1']['area']=='whisperwood'
    if after.get('story'):
        assert after['story']['hunt']['players'][0]['pouch']==before['story']['hunt']['players'][0]['pouch']
        assert after['story']['hunt']['players'][0]['luck']==before['story']['hunt']['players'][0]['luck']
        assert trip['paid'][1],trip
    print('PASS closing and reopening in the middle of a trip',flush=True)


if __name__=='__main__':
    from pathlib import Path
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('seed',type=int,nargs='?',default=20261)
    parser.add_argument('--levels',type=int,default=1)
    parser.add_argument('--easier',action='store_true',help='then pick level 1 again at the marker')
    parser.add_argument('--save',type=Path,help='start from a copy of this world.json')
    parser.add_argument('--render',action='store_true')
    parser.add_argument('--film',action='store_true')
    parser.add_argument('--limit',type=int,default=1500)
    args=parser.parse_args()
    game=Trip(args.seed,int(args.render or args.film),args.save)
    try:
        if not args.film:middle(game)
        if not args.film:
            shutil.copy(game.save,game.save.with_name('middle.json'))
            world=json.loads(game.save.read_bytes())
            world.pop('deep_wood')
            if world.get('story'):
                game.owned={}
                game.known=world['story']['hunt']['players'][0]['patterns']
                for item in world['story']['hunt']['players'][0]['pouch']['goods']:
                    game.owned[item['item']]=game.owned.get(item['item'],0)+item['count']
            game.save.write_text(json.dumps(world))
            (game.save.parent/'events.jsonl').unlink()
            back(game)
        for step in range(1,args.levels+1):
            play(game,step,args.film,args.limit)
            if step<args.levels:back(game)
        if args.easier and args.levels>1:
            back(game)
            play(game,1,args.film,args.limit,args.levels+1)
            print('PASS an easier trip can be picked and keeps the best')
    finally:
        game.stop()
