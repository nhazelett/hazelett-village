"""Exercise the menu, pause controls, name replication, and shutdown in a private world."""
import argparse
import json
import subprocess
import time
from play import ROOT, launch_prefix, wait_for

def check(opening=False):
    key = int(time.time())
    path = ROOT / 'Saved/Tests' / str(key)
    path.mkdir(parents=True)
    children = []
    try:
        for number in range(1, 5):
            log = path / f'menu-{number}.log'
            args = [*launch_prefix(), '-game', '-NoLiveCoding', '-NoSplash',
                    '-NoSteam', '-NoSound', '-MULTIHOME=127.0.0.1', '-port=17971',
                    '-FORCELOGFLUSH', f'-abslog={log}', '-unattended', '-NoZenAutoLaunch',
                    '-DDC=CampTest', '-DDC-ForceMemoryCache', f'-CampTest={key}',
                    f'-MenuProof={number}', '-windowed', '-ResX=1100', '-ResY=620',
                    '-ExecCmds=t.MaxFPS 30']
            if opening:
                args.extend(['-MenuOpening', '-RenderOffscreen'])
            if number > 1:
                args.append('-nullrhi')
            proc = subprocess.Popen(args, cwd=ROOT)
            children.append((log,proc))
            if number==1:
                wait_for(log,proc,'CAMP_MENU ready')
                assert not (path/'world.json').exists()
                print('PASS title leaves the world untouched',flush=True)
                wait_for(log,proc,'IpNetDriver listening on port 17971')
        log, host = children[0]
        for file, child in children:
            wait_for(file,child,'CAMP_PLAY ready',120)
        wait_for(log,host,'CAMP_PAUSE resume')
        if opening:
            wait_for(log,host,'OPENING input restored')
            print('PASS title, opening, menu skip, restored camera and controls',flush=True)
        wait_for(log,host,'Camp player_joined slot=4',30)
        print('PASS host, three guests and resume',flush=True)
        for file, child in children[1:]:
            wait_for(file,child,'CAMP_MENU ready Host closed the world',60)
        # Headless guests can finish their return before the rendered host
        # has finished unloading the camp. Wait for the host's own title.
        host_log = wait_for(log, host, r'(?s)CAMP_PLAY ready.*?CAMP_MENU ready', 60)
        assert host_log.count('CAMP_MENU ready')==2
        assert 'CAMP_FAIL' not in host_log
        save = json.loads((path/'world.json').read_bytes())
        assert {row['name'] for row in save['players'].values()}=={f'Camper{i}' for i in range(1,5)}
        print('PASS host returned to menu, guests notified and all four names saved')
    finally:
        for _,child in reversed(children):
            if child.poll() is None:
                child.terminate()
            child.wait(timeout=30)

if __name__=='__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--opening', action='store_true')
    check(parser.parse_args().opening)
