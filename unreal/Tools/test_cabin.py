"""Isolated network, persistence, walkthrough and render probes for all building tiers."""
import argparse
import json
from pathlib import Path
import re
import subprocess
import time
from play import ROOT, launch_prefix, wait_for

SEATS=[(1070,200),(1110,58),(870,80),(860,260),(850,405),(1010,390),(860,-80),(1040,-85)]


def seed(count,budget,workshop=False):
    folder=ROOT/'Saved/Tests'/str(int(time.time()))
    folder.mkdir(parents=True,exist_ok=False)
    players={f'local-{i}':dict(slot=i,name=f'Camper{i}',position=[y/100,.93,-(x+7000)/100],yaw=0)
             for i,(x,y) in enumerate(SEATS[:count],1)}
    data=dict(schema_version=3,world='campfire',players=players,
              gathering=dict(play_seconds=0,sites={},stockpile=dict(wood=80,stone=4)))
    if workshop:
        data.update(schema_version=4,next_piece_id=1,object_changes={})
        data['gathering']['stockpile']=dict(wood=150,stone=120)
    if budget:
        data.update(schema_version=4,next_piece_id=budget+1,object_changes={})
        width=25 if budget==500 else 40
        rows=budget//width
        players['local-1']['position']=[0,.93,rows+5]
        for n in range(budget):
            col, row = n%width,n//width
            key=f'wood-{n+1:08d}'
            piece='floor' if row%5<3 else 'wall' if row%5==3 else 'roof'
            pos=[2*(col-width//2),2.58 if piece=='roof' else .18,-2*(row-rows//2)-(1 if piece=='wall' else 0)]
            fields=dict(id=key,piece=piece,kind='building',builder='local-1',level=0,turn=0,
                        open=False,pos=pos,paid=dict(wood=2,stone=0))
            data['object_changes'][key]=dict(op='add',fields=fields)
    (folder/'world.json').write_text(json.dumps(data))
    print('Test world',folder.name,flush=True)
    return folder


def run(folder,count,reload=False,budget=0,frames=None,workshop=False):
    port=17895 if not frames and not budget else 17894
    children=[]
    flag=folder/'wood.start'
    flag.unlink(missing_ok=True)
    phase='reload' if reload else 'build'
    try:
        for i in range(1,count+1):
            url='/Engine/Maps/Entry?listen' if i==1 else f'127.0.0.1:{port}'
            log=folder/f'{phase}-{i}.log'
            args=[*launch_prefix(),url+f'?Slot={i}','-game','-NoSteam','-NoSplash','-unattended',
                  '-NoSound','-MULTIHOME=127.0.0.1','-FORCELOGFLUSH',f'-abslog={log}',
                  f'-CampTest={folder.name}',f'-CampPeers={count}','-BuildProof']
            if i==1:
                args.append(f'-port={port}')
            if workshop:
                args.append('-WorkshopProof')
            if reload:
                args.append('-CabinReload')
            if frames or budget:
                args+=['-windowed','-ResX=1280','-ResY=720','-NoVSync']
                if frames:
                    args+=['-CabinFilm',f'-CabinFrames={frames}','-UseFixedTimeStep','-FPS=24','-ExecCmds=t.MaxFPS 24']
                else:
                    args+=[f'-CabinBudget={budget}','-ExecCmds=t.MaxFPS 0']
            else:
                args+=['-nullrhi','-ExecCmds=t.MaxFPS 60']
            proc=subprocess.Popen(args,cwd=ROOT)
            children.append((i,log,proc))
            if i==1:
                wait_for(log,proc,f'listening on port {port}',60)
            elif count==8:
                time.sleep(.85)
        for i,log,proc in children:
            wait_for(log,proc,f'WOOD_READY slot={i} ',75)
        flag.touch(exist_ok=False)
        if budget:
            data=wait_for(log,proc,'WOOD_BUDGET',90)
            print(re.search(r'WOOD_BUDGET.*',data)[0])
            return
        if frames:
            data=wait_for(log,proc,'WOOD_FILMED',200)
            time.sleep(.7)
            assert 'WOOD_FAIL' not in data and len(list(frames.glob('*.png')))==336
            print('PASS 336 frames')
            return
        for i,log,proc in children:
            data=wait_for(log,proc,'WOOD_SYNC',30)
            summary=re.search('WOOD_SYNC.*',data)[0]
            print(summary)
            expected='count=38 wood=79 stone=70 open=1 workshop=1' if workshop else 'count=26 wood=33 stone=3 open=1'
            assert 'WOOD_FAIL' not in data and expected in summary
            if i==1:
                assert float(summary.split('x=')[-1])>8300,'host did not walk through door'
                if not reload:
                    assert 'WOOD_RULES pass=1' in data
    finally:
        for _,_,proc in reversed(children):
            if proc.poll() is None:
                proc.terminate()
            proc.wait(timeout=30)


def check(count,budget,frames,workshop=False):
    if frames:
        assert frames.is_dir() and not any(frames.iterdir())
        frames=frames.resolve()
    if budget or frames:
        run(seed(1,budget,workshop),1,budget=budget,frames=frames,workshop=workshop)
        return
    folder=seed(count,0,workshop)
    run(folder,count,workshop=workshop)
    doc=json.loads((folder/'world.json').read_bytes())
    pieces=doc['object_changes']
    assert doc['schema_version']==5 and doc['carving_kit'] is workshop
    if workshop:
        assert len(pieces)==38 and doc['next_piece_id']==40
        assert pieces['wood-00000005']['fields']['sign']=="Baxter's Rest"
        assert pieces['wood-00000005']['fields']['piece']=='stone_doorway'
        assert pieces['wood-00000037']['fields']['level']==2
        assert pieces['wood-00000038']['fields']['level']==3
        assert doc['gathering']['stockpile']==dict(wood=79,stone=70)
        assert pieces['wood-00000006']['fields']['open']
    else:
        assert len(pieces)==26 and doc['next_piece_id']==28
        roof=pieces['wood-00000026']['fields']
        assert roof['piece']=='flat_roof' and roof['turn']==3 and roof['pos']==[-2,2.58,-84]
        assert roof['paid']==dict(wood=2,stone=0)
        assert pieces['wood-00000006']['fields']['open']
        assert doc['gathering']['stockpile']==dict(wood=33,stone=3)
    events=[json.loads(x) for x in (folder/'events.jsonl').read_bytes().splitlines()]
    placed=[e for e in events if e['verb']=='piece_placed']
    removed=[e for e in events if e['verb']=='piece_removed']
    assert len(placed)==(39 if workshop else 27) and len(removed)==1 and removed[0]['target']==placed[-1]['target']
    if workshop:
        assert [e['actor'] for e in events if e['verb']=='carving_kit_crafted']==['local-2']
        names=[e for e in events if e['verb']=='building_named']
        assert [e['details']['sign'] for e in names]==['First light',"Baxter's Rest"]
        assert all(e['target']=='wood-00000005' and e['actor']=='local-2' for e in names)
        assert removed[0]['details']['paid']==dict(wood=0,stone=2)
        assert {e['details']['piece'] for e in placed} >= {'stone_floor','stone_pillar','stone_doorway','timber_wall','roof'}
        print('PASS mixed materials, height limits, shared kit, stale edit rejection, guest rename')
    else:
        assert len({e['details']['piece'] for e in placed})==12
    assert len([e for e in placed if e['pos']==placed[0]['pos'] and e['details']['piece']==('stone_floor' if workshop else 'floor')])==1
    assert removed[0]['details']['paid']==placed[-1]['details']['object']['paid']
    assert removed[0]['details']['stockpile']==placed[-2]['details']['stockpile']
    assert all(e['details']['object']['builder']==e['actor'] and e['details']['sector']>0 for e in placed)
    assert [e['actor'] for e in events if e['verb']=='door_opened']==['local-2']
    print('PASS contested floor, exact refund and guest door')
    run(folder,count,reload=True,workshop=workshop)
    restored=json.loads((folder/'world.json').read_bytes())
    assert restored['carving_kit'] is workshop
    assert restored['object_changes']==pieces and restored['gathering']['stockpile']==doc['gathering']['stockpile']
    print('PASS all pieces, stable IDs, receipts, stockpile and open door after restart')


if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('count',type=int,choices=[4,8])
    parser.add_argument('--frames',type=Path)
    parser.add_argument('--budget',type=int,choices=[500,2000],default=0)
    parser.add_argument('--workshop',action='store_true')
    opts=parser.parse_args()
    check(opts.count,opts.budget,opts.frames,opts.workshop)
