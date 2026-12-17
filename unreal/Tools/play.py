"""Launch Unreal co-op windows and run local replication checks with separate saves."""
import argparse
import json
import os
from pathlib import Path
import re
import subprocess
import time

ROOT = Path(__file__).resolve().parents[1]
PROJECT = ROOT / 'Village.uproject'


def editor():
    locations = [Path(os.environ['UE_59'])] if 'UE_59' in os.environ else []
    locations += [Path.home() / 'Epic Games/UE_5.9', Path('C:/Program Files/Epic Games/UE_5.9')]
    for loc in locations:
        exe = loc / 'Engine/Binaries/Win64/UnrealEditor.exe'
        if exe.is_file():
            return exe
    raise SystemExit('Set UE_59 to your Unreal Engine 5.9 installation folder.')


def wait_for(path, process, pattern, timeout=180):
    end = time.monotonic() + timeout
    while time.monotonic() < end:
        if path.exists():
            log = path.read_text(encoding='utf-8-sig', errors='replace')
            if re.search(pattern, log):
                return log
            if 'CAMP_FAIL' in log or 'Fatal error:' in log:
                break
        if process.poll() is not None:
            break
        time.sleep(.4)
    raise RuntimeError(f'Expected {pattern} in {path}')


def run(count, test, reload=False, join=None, outfits=False, rejoin=False):
    exe = editor()
    folder = ROOT / 'Saved/Logs' / str(time.time_ns())
    folder.mkdir(parents=True)
    (folder/'world.txt').write_text(str(test or 'campfire'), encoding='ascii')
    children = []
    port = 17891 if test else 17791
    try:
        print('Session', folder.name, 'world', test or 'campfire', flush=True)
        for slot in ([join] if join else range(1, count + 1)):
            url = '/Engine/Maps/Entry?listen' if slot == 1 else f'127.0.0.1:{port}'
            log = folder / f'instance-{slot}.log'
            args = [str(exe), str(PROJECT), url + f'?Slot={slot}', '-game', '-NoLiveCoding',
                    '-NoSplash', '-NoSteam', '-NoSound', '-MULTIHOME=127.0.0.1',
                    '-FORCELOGFLUSH', f'-abslog={log}']
            if outfits:
                args.append('-CampOutfits')
            if slot == 1:
                args.append(f'-port={port}')
            if test:
                args += ['-nullrhi','-unattended','-NoZenAutoLaunch','-DDC=CampTest','-DDC-ForceMemoryCache',f'-CampTest={test}',f'-CampPeers={count}']
                if reload:
                    args.append('-CampReload')
            else:
                args += ['-windowed','-ResX=740','-ResY=390',f'-WinX={10+760*((slot-1)%2)}',
                         f'-WinY={30+445*((slot-1)//2)}']
            if test and count > 4 and slot > 2:
                time.sleep(2)
            proc = subprocess.Popen(args, cwd=ROOT)
            children.append((slot,log,proc))
            if slot == 1:
                wait_for(log,proc,rf'IpNetDriver listening on port {port}\b')
        if test:
            locations = []
            for slot,log,proc in children:
                line = f'CAMP_PASS owner={slot} peers={count} reload={int(reload)}'
                report = wait_for(log,proc,line)
                match = re.search(line + r' second=X=([-\d.]+) Y=([-\d.]+) Z=([-\d.]+)',report)
                if not match:
                    raise RuntimeError(f'Missing coordinates for {slot}')
                position = tuple(map(float, match.groups()))
                if locations and any(abs(a-b)>5 for a,b in zip(position,locations[0])):
                    raise RuntimeError('Peer position disagreement exceeds 5 cm')
                locations.append(position)
                print(line, position, flush=True)
            world = ROOT / 'Saved/Tests' / str(test)
            save = json.loads((world / 'world.json').read_bytes())
            if set(save['players']) != {f'local-{n}' for n in range(1,count+1)}:
                raise RuntimeError('Roster mismatch')
            events = [json.loads(line) for line in (world / 'events.jsonl').read_bytes().splitlines()]
            if any(e['v'] != 1 or not {'ts','game_day','actor','verb','target','pos','details'} <= e.keys() for e in events):
                raise RuntimeError('Event schema mismatch')
            if reload and not any(e['verb']=='world_loaded' for e in events):
                raise RuntimeError('World did not reload')
            x,y,z = save['players']['local-2']['position']
            if any(abs(a-b)>5 for a,b in zip((-100*z,100*x,100*y),locations[0])):
                raise RuntimeError('Saved pose does not match the host')
            if rejoin and not reload:
                _, _, guest = children[1]
                guest.terminate()
                guest.wait(timeout=30)
                _, host_log, host = children[0]
                wait_for(host_log,host,'Camp player_left slot=2')
                again = folder / 'instance-2-rejoin.log'
                args = [arg for arg in guest.args if not arg.startswith('-abslog=')]
                guest = subprocess.Popen([*args,'-CampReload',f'-abslog={again}'],cwd=ROOT)
                children.append((2,again,guest))
                report = wait_for(again,guest,rf'CAMP_PASS owner=2 peers={count} reload=1')
                pos = re.search(r'CAMP_PASS .*?second=X=([-\d.]+) Y=([-\d.]+) Z=([-\d.]+)',report)
                if not pos or any(abs(float(a)-b)>5 for a,b in zip(pos.groups(),locations[0])):
                    raise RuntimeError('Rejoining guest lost its position')
                print('PASS guest reconnected to the same host', pos.groups(),flush=True)
            return [x,y,z]
    finally:
        if test:
            for _,_,proc in reversed(children):
                if proc.poll() is None:
                    proc.terminate()
                proc.wait(timeout=30)


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('count', type=int, choices=(2,4,8), default=4, nargs='?')
    parser.add_argument('--test', action='store_true')
    parser.add_argument('--join', type=int, choices=range(2,9))
    parser.add_argument('--outfits', action='store_true')
    parser.add_argument('--rejoin', action='store_true')
    parser.add_argument('--backup', action='store_true')
    opts = parser.parse_args()
    if (opts.rejoin or opts.backup) and not opts.test:
        parser.error('--rejoin and --backup require --test')
    if opts.test:
        key = int(time.time())
        tests = ROOT / 'Saved/Tests'
        (tests / str(key)).mkdir(parents=True, exist_ok=False)
        first = run(opts.count, key, rejoin=opts.rejoin)
        second = run(opts.count, key, True)
        if any(abs(a-b) > .05 for a,b in zip(first,second)):
            raise SystemExit('Reload drift exceeded 5 cm')
        print('PASS saved position and event format')
        if opts.backup:
            recovery_id = int(time.time())
            probe = tests / str(recovery_id)
            probe.mkdir(exist_ok=False)
            (probe/'world.json.bak').write_bytes((tests/str(key)/'world.json').read_bytes())
            (probe/'world.json').write_bytes(b'{"truncated":')
            restored = run(opts.count, recovery_id, True)
            events = [json.loads(s) for s in (probe/'events.jsonl').read_bytes().splitlines()]
            if not any(e['verb']=='world_loaded' and e['details'].get('source')=='backup' for e in events):
                raise RuntimeError('Backup was not loaded')
            if not any(p.read_bytes()==b'{"truncated":' for p in probe.glob('world.json.corrupt-*')):
                raise RuntimeError('Damaged save was not preserved')
            if any(abs(a-b)>.05 for a,b in zip(first,restored)):
                raise RuntimeError('Recovered position mismatch')
            print('PASS backup recovery with original damaged bytes preserved')
    else:
        run(opts.count,None,join=opts.join,outfits=opts.outfits)
