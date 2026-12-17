"""Launch Unreal co-op windows and run local replication checks with separate saves."""
import argparse
import json
import os
from pathlib import Path
import re
import subprocess
import time

ROOT = Path(os.environ.get('CAMP_PACKAGE', Path(__file__).resolve().parents[1]))
BINARY = ROOT / 'Binaries/Win64/Village.exe'
PROJECT = ROOT / 'Village.uproject'


def editor():
    locations = [Path(os.environ['UE_59'])] if 'UE_59' in os.environ else []
    locations += [Path.home() / 'Epic Games/UE_5.9', Path('C:/Program Files/Epic Games/UE_5.9')]
    for loc in locations:
        exe = loc / 'Engine/Binaries/Win64/UnrealEditor.exe'
        if exe.is_file():
            return exe
    raise SystemExit('Set UE_59 to your Unreal Engine 5.9 installation folder.')


def launch_prefix():
    if not PROJECT.exists() or 'CAMP_PACKAGE' in os.environ:
        if not BINARY.is_file():
            raise SystemExit('Missing Binaries/Win64/Village.exe')
        return [str(BINARY)]
    return [str(editor()), str(PROJECT)]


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


def session_folder(logs, test=None, join=None):
    if join is not None:
        # A manual rejoin belongs with the host, even if a newer test ran.
        for folder in sorted(logs.glob('[0-9]*'), key=lambda p: int(p.name) if p.name.isdecimal() else -1, reverse=True):
            tag = folder / 'world.txt'
            if (folder.name.isdecimal() and (folder/'instance-1.log').is_file()
                    and tag.is_file() and tag.read_bytes()==b'campfire'):
                return folder
        raise SystemExit('Start Play-2-Local or Play-4-Local before joining a camp.')
    folder = logs / str(time.time_ns())
    folder.mkdir(parents=True)
    (folder/'world.txt').write_text(str(test or 'campfire'), encoding='ascii')
    return folder


def run(count, test, reload=False, join=None, outfits=False, rejoin=None, capture=False, impaired=False):
    if impaired and not test:
        raise ValueError('Network simulation requires an isolated test world')
    command = launch_prefix()
    links = {}
    if impaired:
        from camp_link import CampLink
    folder = session_folder(ROOT/'Saved/Logs', test, join)
    children = []
    port = 17891 if test else 17791
    try:
        print('Session', folder.name, 'world', test or 'campfire', flush=True)
        for slot in ([join] if join else range(1, count + 1)):
            url = '/Engine/Maps/Entry?listen' if slot == 1 else f'127.0.0.1:{port}'
            if impaired and slot > 1:
                links[slot] = CampLink(slot)
                url = links[slot].address
            suffix = f'-rejoin-{time.time_ns()}' if join else ''
            log = folder / f'instance-{slot}{suffix}.log'
            args = [*command, url + f'?Slot={slot}', '-game', '-NoLiveCoding',
                    '-NoSplash', '-NoSteam', '-NoSound', '-MULTIHOME=127.0.0.1',
                    '-FORCELOGFLUSH', f'-abslog={log}']
            if outfits and not test:
                args.append('-CampOutfits')
            if slot == 1:
                args.append(f'-port={port}')
            if test:
                args += ['-nullrhi','-unattended','-NoZenAutoLaunch','-DDC=CampTest','-DDC-ForceMemoryCache',f'-CampTest={test}',f'-CampPeers={count}']
                if impaired:
                    args += ['-CampImpaired', '-ExecCmds=t.MaxFPS 60']
                    if not reload:
                        args.append('-CampBarrier')
                if capture and slot==1:
                    args.remove('-nullrhi')
                    args += ['-windowed','-ResX=1100','-ResY=620','-CampNoticeProof']
                    if not impaired:
                        args.append('-ExecCmds=t.MaxFPS 30')
                    if outfits:
                        args.append('-CampOutfits')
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
            if impaired and not reload:
                started = time.monotonic()
                for slot, log, proc in children:
                    wait_for(log,proc,rf'CAMP_READY owner={slot} peers={count}\b',90)
                (ROOT / 'Saved/Tests' / str(test) / 'route.start').touch(exist_ok=False)
                print(f'PASS all {count} players ready before sprint ({time.monotonic()-started:.1f}s after last launch)',flush=True)
            locations = []
            for slot,log,proc in children:
                line = f'CAMP_PASS owner={slot} peers={count} reload={int(reload)}'
                report = wait_for(log,proc,line)
                if impaired and not reload:
                    route = re.search(r'CAMP_ROUTE owner=(\d+) samples=(\d+) max_step_cm=([\d.]+) peak_radius_cm=([\d.]+)',report)
                    if not route or int(route[1]) != slot or int(route[2])<100 or float(route[4])<1300:
                        raise RuntimeError(f'Player {slot} did not see the sprint')
                    print(route[0], flush=True)
                match = re.search(line + r' second=X=([-\d.]+) Y=([-\d.]+) Z=([-\d.]+)',report)
                if not match:
                    raise RuntimeError(f'Missing coordinates for {slot}')
                position = tuple(map(float, match.groups()))
                if locations and any(abs(a-b)>5 for a,b in zip(position,locations[0])):
                    raise RuntimeError('Peer position disagreement exceeds 5 cm')
                locations.append(position)
                print(line, position, flush=True)
            if impaired and not reload:
                check_links(children, links)
                if count == 4:
                    check_duplicate(children, folder, test, port)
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
                survivors = [row for row in children if row[0] != rejoin]
                for owner,log,proc in children:
                    wait_for(log,proc,rf'CAMP_STATS owner={owner} role=\w+ peers=\d+ slots=0x[0-9a-f]+ fps=\d+\.\d ping_ms=\d+\.\d',30)
                print(f'PASS performance samples in all {count} logs',flush=True)
                _, _, guest = children[rejoin-1]
                guest.terminate()
                guest.wait(timeout=30)
                _, host_log, host = children[0]
                wait_for(host_log,host,f'Camp player_left slot={rejoin}')
                for owner,log,proc in survivors:
                    wait_for(log,proc,f'CAMP_NOTICE owner={owner} slot={rejoin} state=left peers={count-1}',30)
                print(f'PASS {count-1} peers noticed Player {rejoin} left',flush=True)
                again = folder / f'instance-{rejoin}-rejoin.log'
                args = [arg for arg in guest.args if not arg.startswith('-abslog=')]
                if impaired:
                    old = links[rejoin]
                    old.close()
                    links[rejoin] = CampLink(rejoin)
                    args = [a.replace(old.address, links[rejoin].address) for a in args]
                guest = subprocess.Popen([*args,'-CampReload',f'-abslog={again}'],cwd=ROOT)
                children.append((rejoin,again,guest))
                report = wait_for(again,guest,rf'CAMP_PASS owner={rejoin} peers={count} reload=1')
                pos = re.search(r'CAMP_PASS .*?second=X=([-\d.]+) Y=([-\d.]+) Z=([-\d.]+)',report)
                if not pos or any(abs(float(a)-b)>5 for a,b in zip(pos.groups(),locations[0])):
                    raise RuntimeError('Rejoining client disagrees with the host about Player 2')
                for owner,log,proc in survivors:
                    notes = wait_for(log,proc,f'CAMP_NOTICE owner={owner} slot={rejoin} state=returned peers={count}',30)
                    changes = re.findall(rf'CAMP_NOTICE owner={owner} slot={rejoin} state=(\w+)',notes)
                    if changes != ['left','returned']:
                        raise RuntimeError(f'Unexpected roster changes on {owner}: {changes}')
                print(f'PASS {count-1} peers noticed Player {rejoin} returned once',flush=True)
                history = [json.loads(line) for line in (world/'events.jsonl').read_bytes().splitlines()]
                moves = [e for e in history if e['actor']==f'local-{rejoin}' and e['verb'] in ('player_joined','player_left')]
                if [e['verb'] for e in moves]!=['player_joined','player_left','player_joined']:
                    raise RuntimeError('Unexpected join/leave history')
                if any(abs(a-b)>.05 for a,b in zip(moves[1]['pos'],moves[2]['pos'])):
                    raise RuntimeError('Reconnect moved the departing player')
                print(f'PASS Player {rejoin} reconnected at the saved position', flush=True)
            return [x,y,z]
    finally:
        if test:
            for _,_,proc in reversed(children):
                if proc.poll() is None:
                    proc.terminate()
                proc.wait(timeout=30)
        for link in links.values():
            link.close()


def check_duplicate(children, folder, test, port):
    # Try to occupy the moving player's seat while it is still connected.
    _, _, original = children[1]
    log = folder / 'duplicate.log'
    argv = [arg for arg in original.args if not arg.startswith(('-abslog=', '-CampPeers='))]
    argv = [f'127.0.0.1:{port}?Slot=2' if arg.endswith('?Slot=2') else arg for arg in argv]
    duplicate = subprocess.Popen([*argv, f'-abslog={log}'], cwd=ROOT)
    try:
        wait_for(log,duplicate,'Local slot unavailable',30)
        events = ROOT / 'Saved/Tests' / str(test) / 'events.jsonl'
        records = [json.loads(line) for line in events.read_bytes().splitlines()]
        changes = [e['verb'] for e in records if e['actor']=='local-2' and e['verb'] in
                   ('player_joined','player_left')]
        if changes != ['player_joined'] or original.poll() is not None:
            raise RuntimeError('Duplicate login disturbed the occupied seat')
        print('PASS duplicate seat rejected without a second join',flush=True)
    finally:
        if duplicate.poll() is None:
            duplicate.terminate()
        duplicate.wait(timeout=30)


def check_links(children, links):
    for owner, log, proc in children:
        for peer in (links if owner == 1 else [0]):
            pattern = rf'CAMP_LINK owner={owner} peer={peer} ping_ms=([\d.]+) [^\n]*corrections=(\d+)'
            lines = wait_for(log,proc,pattern,30)
            samples = list(re.finditer(pattern,lines))
            if max(float(match[1]) for match in samples) < 85:
                raise RuntimeError(f'No delayed ping recorded on {owner} for {peer}')
            print(samples[-1][0],flush=True)
    for slot, link in links.items():
        if not all(link.dropped) or not link.thread.is_alive():
            raise RuntimeError(f'No loss evidence for {slot}')
        print(f'LINK {slot} 50-100 ms each way sent={sum(link.seen)} dropped={sum(link.dropped)}',flush=True)


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('count', type=int, choices=(2,4,8), default=4, nargs='?')
    parser.add_argument('--test', action='store_true')
    parser.add_argument('--join', type=int, choices=range(2,9))
    parser.add_argument('--outfits', action='store_true')
    parser.add_argument('--rejoin', type=int, nargs='?', const=2, choices=range(2,9))
    parser.add_argument('--capture', action='store_true', help='Render the host for the reconnect test')
    parser.add_argument('--backup', action='store_true')
    parser.add_argument('--impaired',action='store_true',help='Local test only, 100-200 ms RTT with jitter and 2% loss')
    opts = parser.parse_args()
    if opts.impaired and not opts.test:
        parser.error('--impaired requires --test')
    if (opts.rejoin or opts.backup) and not opts.test:
        parser.error('--rejoin and --backup require --test')
    if opts.join and opts.test:
        parser.error('--join is only for a running play session')
    if opts.rejoin and opts.rejoin > opts.count:
        parser.error('The rejoining player must be in the session')
    if opts.capture and not opts.rejoin:
        parser.error('--capture requires --rejoin')
    if opts.test:
        key = int(time.time())
        tests = ROOT / 'Saved/Tests'
        (tests / str(key)).mkdir(parents=True, exist_ok=False)
        first = run(opts.count, key, rejoin=opts.rejoin, capture=opts.capture, outfits=opts.outfits, impaired=opts.impaired)
        second = run(opts.count, key, True, impaired=opts.impaired)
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
