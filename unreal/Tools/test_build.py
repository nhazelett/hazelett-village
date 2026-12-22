"""Building outside the village, played alone on a copy of a finished village.

--save is the world.json of any village that has finished Day 11. The original
is only read. The first part places, opens, takes down and reloads pieces one
request at a time. The second hands the game's own builder (-BuildPilot, never
in a shipping build) a whole house: it walks around, looks at each place,
clicks, then opens the front door and goes in. --film runs only the second
part and writes numbered pictures for a video.
"""
import argparse
import json
import math
import re
import time
from pathlib import Path

from house_plans import EAST, NORTH, PLANS, SOUTH, STOREY, WEST
from test_trail import Trail

WORLD=Path(__file__).resolve().parents[1]/'World'
KIT=json.loads((WORLD/'building.json').read_bytes())
UNITS={s['id']:s['units'] for s in KIT['shapes']}
PATTERNS={p['id']:p for p in KIT['patterns']}
FIELD=(1200,-8400)
STOCK=4000


def price(shape,pattern):
    row=PATTERNS[pattern]
    return tuple(math.ceil(UNITS[shape]*row[k]-.01) for k in ('wood','stone'))


class Yard(Trail):
    def __init__(self,source,render,level):
        super().__init__(1,render,story=False)
        world=json.loads(source.read_bytes())
        player=world['players']['local-1']
        x,y=FIELD
        player.update(area='village',position=[y/100,.93,-x/100],yaw=0)
        player.setdefault('skills',{})['building']=dict(level=level,xp=0)
        world['gathering']['stockpile'].update(wood=STOCK,stone=STOCK)
        world.pop('building',None)
        self.save.write_text(json.dumps(world))

    def lines(self,mark):
        _,log=self.children[1]
        return [row.split(mark+' ',1)[1] for row in log.read_text(errors='replace').splitlines() if mark+' ' in row]

    def world(self):
        return json.loads(self.save.read_bytes())

    def ask(self,op):
        """Send one building request and read the host's answer."""
        before=len(self.lines('BUILD_REPLY'))
        self.do(1,op)
        end=time.monotonic()+6
        while time.monotonic()<end:
            rows=self.lines('BUILD_REPLY')
            if len(rows)>before:
                _,done,*words=rows[-1].split(' ',2)
                return done=='1',words[0].strip() if words else ''
            time.sleep(.05)
        raise AssertionError((op,'no answer'))

    def sample(self):
        self.do(1,'works')
        time.sleep(.15)
        return {k:float(v) for k,v in re.findall(r'(\w+)=(-?[\d.]+)',self.lines('WORKS_SAMPLE')[-1])}

    def spot(self):
        self.do(1,'plot')
        time.sleep(1.2)
        _,found,x,y,z=map(int,self.lines('BUILD_PLOT')[-1].split())
        assert found,'no open ground near the start'
        return x,y,z

    def verbs(self,verb):
        return [e for e in self.events() if e['verb']==verb]


def pile(world):
    return world['gathering']['stockpile']['wood'],world['gathering']['stockpile']['stone']


def pieces(world):
    return {p['id']:p for p in world['building']['pieces']}


def requests(source,render):
    g=Yard(source,render,3)
    try:
        g.launch(1)
        x,y,z=g.spot()
        spent=[0,0]
        placed=[]

        def put(shape,pattern,dx,dy,dz=0,turn=0,refused=None):
            done,words=g.ask(f'build {shape} {pattern} {x+dx} {y+dy} {z+dz} {turn}')
            if refused:
                assert not done and refused in words,(shape,pattern,words)
                return
            assert done,(shape,pattern,dx,dy,dz,turn,words)
            cost=price(shape,pattern)
            spent[0]+=cost[0]
            spent[1]+=cost[1]
            placed.append((shape,pattern,x+dx,y+dy,z+dz,turn))
            now=g.sample()
            assert (now['wood'],now['stone'])==(STOCK-spent[0],STOCK-spent[1]),(now,spent)

        put('floor','plank',0,0)
        put('floor','flagstone',0,4)
        put('floor','plank',0,0,refused='already something here')
        put('floor','plank',8,8,20,refused='stand on')
        put('wall','castle',2,0,refused='needs Building level 8')
        for shape,pattern,dx,dy,turn in (('wall','fieldstone',2,0,NORTH),('window','cobble',2,4,NORTH),
                                         ('wall','log',0,6,EAST),('wall','batten',0,-2,WEST),
                                         ('doorway','diagonal',-2,0,SOUTH),('wall','clapboard',-2,4,SOUTH)):
            put(shape,pattern,dx,dy,0,turn)
        put('wall','log',2,0,0,NORTH,refused='already something here')
        put('door','plank',2,0,0,NORTH,refused='needs a doorway')
        put('door','batten',-2,0,0,SOUTH)
        put('roof','shake',0,0,STOREY,NORTH)
        put('roof','shake',0,4,STOREY,NORTH)
        print(f'PASS {len(placed)} pieces placed at the right price, wrong places refused with a reason',flush=True)
        if render:
            time.sleep(1.5)
            g.shot(1)

        door,doorway=(next(i+1 for i,p in enumerate(placed) if p[0]==shape) for shape in ('door','doorway'))
        g.do(1,f'door {door}')
        time.sleep(.4)
        opened=g.verbs('door_opened')
        assert len(opened)==1,opened
        g.close(1)
        before=g.world()
        rows=pieces(before)
        assert [tuple(r[k] for k in ('shape','pattern','x','y','z','turn')) for r in rows.values()]==placed
        assert rows[door]['shape']=='door' and rows[door]['open'],rows[door]
        assert pile(before)==(STOCK-spent[0],STOCK-spent[1])
        events=g.verbs('piece_placed')
        assert len(events)==len(placed)
        assert all(e['details']['object']['id']==i+1 for i,e in enumerate(events)),events[0]

        g.launch(1)
        assert g.sample()['pieces']==len(placed)
        if render:
            time.sleep(1.5)
            g.shot(1)
        # Taking the doorway down brings its door along and pays for both.
        g.do(1,f'door {door}')
        done,words=g.ask(f'unbuild {doorway}')
        assert done,words
        now=g.sample()
        assert now['pieces']==len(placed)-2,now
        for row in list(rows):
            g.do(1,f'unbuild {row}')
        time.sleep(.4)
        now=g.sample()
        assert now['pieces']==0 and (now['wood'],now['stone'])==(STOCK,STOCK),now
        assert len(g.verbs('piece_removed'))==len(placed)
        g.close(1)
        after=g.world()
        assert not pieces(after) and pile(after)==(STOCK,STOCK) and after['building']['next']==len(placed)+1
        print('PASS doors open, everything comes back after reopening, and taking it all down returns every last log and stone',flush=True)
        g.check_logs()
    finally:
        g.stop()


def house(source,name,film,render,limit,rest):
    plan=PLANS[name]()
    g=Yard(source,int(film or render),20)
    try:
        (g.path/'house.txt').write_text(plan.text(),encoding='ascii')
        extras=['-BuildPilot',f'-BuildRest={rest}']
        if film:extras+=['-dumpmovie','-UseFixedTimeStep','-FPS=30']
        g.launch(1,extras)
        process,log=g.children[1]
        end=time.monotonic()+limit
        told=0
        while process.poll() is None:
            assert time.monotonic()<end,(log,g.lines('BUILD_STEP')[-3:])
            steps=g.lines('BUILD_STEP')
            for line in steps[told:]:print('   ',line,flush=True)
            told=len(steps)
            time.sleep(.5)
        steps=g.lines('BUILD_STEP')
        for line in steps[told:]:print('   ',line,flush=True)
        assert process.returncode==0,(process.returncode,log)
        g.children.pop(1)
        world=g.world()
        rows=list(pieces(world).values())
        assert [(r['shape'],r['pattern'],r['turn']) for r in rows]==[(r[0],r[1],r[5]) for r in plan.rows]
        cost=[sum(price(r[0],r[1])[k] for r in plan.rows) for k in (0,1)]
        assert pile(world)==(STOCK-cost[0],STOCK-cost[1]),(pile(world),cost)
        asked,aimed=map(int,re.search(r'done asked=(\d+) aimed=(\d+)',' '.join(steps)).groups())
        feet,floor=map(float,re.search(r'inside feet=(-?\d+) floor=(-?\d+)',' '.join(steps)).groups())
        assert asked==len(rows) and abs(feet-floor)<12,(asked,feet,floor)
        g.check_logs()
        print(f'PASS {name}: {asked} pieces, {aimed} found by looking alone, {cost[0]} wood and {cost[1]} stone, '
              'and a walk through the front door',flush=True)
        if film:print('Pictures in the Saved/Screenshots folder of this build',flush=True)
    finally:
        g.stop()


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--save',type=Path,required=True)
    parser.add_argument('--render',action='store_true')
    parser.add_argument('--film',action='store_true')
    parser.add_argument('--house',choices=sorted(PLANS),default='cottage')
    parser.add_argument('--only',choices=('requests','house'))
    parser.add_argument('--rest',type=float,default=.45,help='seconds to look at each place before clicking')
    parser.add_argument('--limit',type=int,default=900)
    args=parser.parse_args()
    if not args.film and args.only!='house':requests(args.save,int(args.render))
    if args.film or args.only!='requests':house(args.save,args.house,args.film,args.render,args.limit,args.rest)
