"""Run the actual Unreal clients on isolated saves. Never read or write a player's world."""
import argparse
import io
import json
import math
import re
from pathlib import Path
import subprocess
import time
from play import ROOT, launch_prefix, wait_for

PORT = 17896
POSITIONS = [(585,-460), (720,-390), (510,-520), (450,-382),
             (-820,100), (750,140), (-480,-600), (-240,850)]


def seed(count):
    key = int(time.time())
    path = ROOT / 'Saved/Tests' / str(key)
    path.mkdir(parents=True, exist_ok=False)
    players = {}
    for i,(x,y) in enumerate(POSITIONS[:count],1):
        yaw = math.atan2(-540-y,730-x) if i<=2 else math.pi
        players[f'local-{i}'] = dict(slot=i, name=f'Camper{i}', position=[y/100,.93,-x/100], yaw=-yaw)
    (path/'world.json').write_text(json.dumps(dict(schema_version=2,world='campfire',players=players)))
    print('Isolated world',key)
    return path


def play(path,count,phase,frames=None):
    children = []
    marker = path/'gather.start'
    if marker.exists():
        marker.unlink()
    try:
        for i in range(1,count+1):
            url = '/Engine/Maps/Entry?listen' if i==1 else f'127.0.0.1:{PORT}'
            log = path/f'{phase}-{i}.log'
            args = [*launch_prefix(),url+f'?Slot={i}','-game','-NoSteam','-NoSplash','-unattended',
                    '-NoSound','-MULTIHOME=127.0.0.1','-FORCELOGFLUSH',f'-abslog={log}',
                    f'-CampTest={path.name}',f'-CampPeers={count}','-GatherProof']
            if i==1:
                args.append(f'-port={PORT}')
            if phase=='continue' and i==count:
                args.append('-OtherClearing')
            if phase=='partial':
                args.append('-GatherOnce')
            elif phase!='harvest':
                args.append('-GatherReload')
            if frames:
                args.remove('-NoSound')
                args += ['-DeterministicAudio','-RenderOffscreen','-GatherFilm',f'-GatherFilmDir={frames}','-windowed','-ResX=1280','-ResY=720',
                         '-UseFixedTimeStep','-FPS=30','-ExecCmds=t.MaxFPS 30']
            else:
                args += ['-nullrhi','-ExecCmds=t.MaxFPS 60']
            proc = subprocess.Popen(args, cwd=ROOT)
            children.append((i,log,proc))
            if i==1:
                wait_for(log,proc,f'listening on port {PORT}',40)
            elif count==8:
                time.sleep(.8)
        for i,log,proc in children:
            wait_for(log,proc,f'GATHER_READY owner={i} count={count} ',45)
        marker.touch(exist_ok=False)
        if frames:
            wait_for(log,proc,'GATHER_FRAMES requested',150)
            recording=path/'Harvest.wav'
            for _ in range(80):
                # Windows can report the final size while the mixer still owns the file.
                try:
                    audio=recording.read_bytes()
                except (FileNotFoundError,PermissionError):
                    audio=b''
                if len(audio)>44100*9*4:
                    break
                time.sleep(.125)
            else:
                raise AssertionError('Harvest recording did not finish')
            assert len(list(frames.glob('*.png')))==300
            import wave
            with wave.open(io.BytesIO(audio)) as track:
                seconds=track.getnframes()/track.getframerate()
                assert 9.8<seconds<10.2 and any(track.readframes(track.getnframes()))
            text=log.read_text(errors='replace')
            rows=re.findall(r'GATHER_GRIP .*?axe=(\d) .*?left_cm=([.\d]+) right_cm=([.\d]+) flex=([.\d]+)',text)
            assert {row[0] for row in rows}=={'0','1'} and len(rows)>=100
            peaks=[max(float(row[n]) for row in rows) for n in (1,2)]
            assert max(peaks)<1 and min(float(row[3]) for row in rows)>.98,peaks
            print('PASS closed grips throughout',len(rows),'samples, max palm offset (cm)',peaks)
            # Sample the rendered tool, including its actual hand fit. At 30 Hz
            # the previous evaluated mesh is visible to the next tick's probe.
            impacts = re.findall(r'GATHER_CONTACT .*?axe=(\d) bank=(-?\d+) at=0\.400 '
                                 r'target=[.\d]+ range_cm=([.\d-]+) forward_cm=([.\d-]+) '
                                 r'up_cm=([.\d-]+) lateral_cm=([.\d-]+)', text)
            assert len(impacts)==8,impacts
            for tool in ('0','1'):
                samples=[row for row in impacts if row[0]==tool]
                assert len(samples)==4,samples
                for _,bank,stance,forward,height,side in samples:
                    assert int(bank)>=0 and abs(float(stance))<2.5,samples
                    if tool=='1':  # edge bites into the near rim, helve to the side
                        assert 1<float(forward)<8 and abs(float(height))<2 and abs(float(side))<7,samples
                    else:  # the point enters the top of the stone
                        assert abs(float(forward))<3 and -4<float(height)<0 and abs(float(side))<2,samples
            print('PASS eight contacts on the trunk cut and boulder surface')
            print(f'PASS 300 frames and {seconds:.3f} seconds of game audio')
            return
        total = 4 if count==4 else 6
        for i,log,proc in children:
            expected = f'GATHER_SYNC owner={i} wood={total} stone={total} pine=-1 rock=-1'
            if phase in ('partial','continue'):
                expected = f'GATHER_SYNC owner={i} wood=0 stone=0 pine=1 rock=1'
            report = wait_for(log,proc,'GATHER_SYNC',25)
            if expected not in report:
                raise AssertionError([l for l in report.splitlines() if 'GATHER_' in l])
        if phase in ('partial','continue'):
            print(f'PASS {phase} {count} peers saw one hit on each site with zero rewards')
            return
        print(f'PASS {phase} {count} players agreed on wood={total} stone={total}, tree and rock depleted')
        if phase=='grow':
            for i,log,proc in children:
                wait_for(log,proc,f'GATHER_GROWN owner={i} wood={total} stone={total}',40)
            print('PASS all peers saw both resources regrow without another award')
    finally:
        for _,_,proc in reversed(children):
            if proc.poll() is None:
                proc.terminate()
            proc.wait(timeout=25)


def check(count,frames,model=None):
    if frames:
        assert frames.is_dir() and not any(frames.iterdir())
        path=seed(1)
        if model:
            data=json.loads((path/'world.json').read_bytes())
            data['players']['local-1']['look']=dict(model=model,outfit='homespun_01')
            (path/'world.json').write_text(json.dumps(data))
        play(path,1,'harvest',frames.resolve())
        if model:
            expected=1 if model=='portrait_07' else 2
            log=(path/'harvest-1.log').read_text(errors='replace')
            assert set(re.findall(r'GATHER_GRIP look=(\d+)',log))=={str(expected)}
        return
    path=seed(count)
    play(path,count,'partial')
    play(path,count,'continue')
    data=json.loads((path/'world.json').read_bytes())['gathering']
    notch=data['sites']['clearing-pine-east'].pop('cut')
    assert 0<=notch<32
    assert data['sites']=={'clearing-pine-east':{'damage':1,'kind':'pine'},
                           'stone-02':{'damage':1,'kind':'boulder'}}
    assert data['stockpile']=={'wood':0,'stone':0}
    events=[json.loads(row) for row in (path/'events.jsonl').read_bytes().splitlines()]
    assert sum(row['verb']=='gather_hit' for row in events)==2
    path=seed(count)
    play(path,count,'harvest')
    events=[json.loads(row) for row in (path/'events.jsonl').read_bytes().splitlines()]
    work=[e for e in events if e['verb'] in ('tree_felled','rock_mined','gather_hit','item_picked_up')]
    assert len(work)==8+count-4
    assert {e['actor'] for e in work}=={f'local-{n}' for n in range(1,count+1)}
    for verb in ('tree_felled','rock_mined'):
        done=[e for e in work if e['verb']==verb]
        assert len(done)==1 and done[0]['details']['amount']==4
    last={}
    for e in work:
        d=e['details']
        assert e['v']==1 and e['target']!='clearing-pine-west' and d['sector']==1
        assert math.dist(d['actor_pos'],e['pos'])<=2.75
        assert d['play_seconds']-last.get(e['actor'],-1)>=.649
        last[e['actor']]=d['play_seconds']
    print('PASS two contested finishes, cooldown, reach, actors and event fields')
    saved=path/'world.json'
    before=json.loads(saved.read_bytes())
    assert before['schema_version']==4
    snapshot=before['gathering']
    assert len(snapshot['sites'])==count-2
    for e in work:
        if e['verb']!='gather_hit':
            delay=600 if e['verb']=='item_picked_up' else 1200
            assert abs(snapshot['sites'][e['target']]['regrow_at']-e['details']['play_seconds']-delay)<.01
    play(path,count,'reload')
    data=json.loads(saved.read_bytes())
    assert data['gathering']['sites']==snapshot['sites']
    assert data['gathering']['stockpile']==snapshot['stockpile']
    print('PASS v2 upgrade, sparse sites, stockpile, 20 and 10 minute deadlines')
    # Move only the fixture clock forward, leaving the original deadlines untouched.
    data['gathering']['play_seconds']=max(x['regrow_at'] for x in snapshot['sites'].values())-24
    saved.write_text(json.dumps(data))
    play(path,count,'grow')
    data=json.loads(saved.read_bytes())
    assert not data['gathering']['sites'] and data['gathering']['stockpile']==snapshot['stockpile']
    grown=[json.loads(row)['target'] for row in (path/'events.jsonl').read_bytes().splitlines()
           if json.loads(row)['verb']=='resource_regrown']
    assert sorted(grown)==sorted(snapshot['sites'])
    for line in (path/'events.jsonl').read_bytes().splitlines():
        row=json.loads(line)
        if row['verb']=='resource_regrown':
            assert row['details']['play_seconds']>=snapshot['sites'][row['target']]['regrow_at']
    print('PASS each depleted site restored exactly once after its deadline')


if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('count',type=int,choices=[4,8])
    parser.add_argument('--frames',type=Path)
    parser.add_argument('--model',choices=['portrait_07','village_09'])
    opts=parser.parse_args()
    if opts.model and not opts.frames:
        parser.error('--model needs --frames')
    check(opts.count,opts.frames,opts.model)
