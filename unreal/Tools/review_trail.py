"""Rehearse the trail and fight in one uninterrupted listen-server take."""
import argparse
import math
import re
import subprocess
import wave
from pathlib import Path

from play import ROOT, SHIPPING, launch_prefix
from test_trail import Trail, road


def check(folder):
    command = launch_prefix()
    if Path(command[0]) == SHIPPING:
        raise ValueError('Requires the Development game')
    if folder and (not folder.is_dir() or any(folder.iterdir())):
        raise ValueError('Use an empty scratch frames directory')
    group = Trail(1, story=False)
    group.seed([road(86,-1168)])
    log = group.path/'journey.log'
    options = ['-game','-NoLiveCoding','-NoSteam','-NoSplash','-NoMessaging','-unattended',
               '-MULTIHOME=127.0.0.1','-port=17907',f'-CampTest={group.path.name}',
               '-FORCELOGFLUSH',f'-abslog={log}','-TrailPeers','-TrailReview','-UseFixedTimeStep','-FPS=30']
    if folder:
        options += [f'-TrailFrames={folder.resolve()}','-windowed','-ResX=1280','-ResY=720','-RenderOffscreen',
                    '-NonRealtimeAudio','-AudioMixer','-ini:Engine:[Audio]:UnfocusedVolumeMultiplier=1.0']
    else:
        options += ['-nullrhi','-nosound','-NoZenAutoLaunch','-DDC=CampTest','-DDC-ForceMemoryCache']
    subprocess.run([*command,'/Engine/Maps/Entry?listen?Slot=1',*options],cwd=ROOT,check=True,timeout=480,
                   creationflags=getattr(subprocess,'CREATE_NO_WINDOW',0))
    group.logs.append(log)
    group.check_logs()
    lines = log.read_text(errors='replace')
    result = re.search(r'TRAIL_REVIEW frames=(\d+) defeated=1 village=1 cards=2',lines)
    assert result, '\n'.join(row for row in lines.splitlines() if 'TRAIL_FRAME ' in row)[-960:]
    n = int(result[1])
    trace = [e['verb'] for e in group.events()]
    for name in ('area_entered','sword_parried','perfect_dodge','area_left'):
        assert trace.count(name)==1, (name,trace)
    assert trace.count('thornling_defeated')==2,trace
    print(f'PASS lantern to gate, parry, dodge, two defeats, return in {n} frames')
    if folder:
        files = sorted(folder.iterdir())
        assert len(files)==n and all(p.name==f'{i:06d}.jpg' for i,p in enumerate(files))
        with wave.open(str(group.path/'Whisperwood.wav'),'rb') as w:
            duration=w.getnframes()/w.getframerate()
            assert math.isclose(duration, n/30, abs_tol=.09), (duration,n/30)
        print(f'PASS {n} sequential JPEGs, {duration:.2f}s mixer capture')


if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('--frames',type=Path)
    check(parser.parse_args().frames)
