"""Check guest pace, jump and persistence using real local Unreal processes."""
import argparse
import json
import math
import re
import subprocess
import time

from play import ROOT, launch_prefix, wait_for

PORT = 17897


def run(path, count, reload):
    children = []
    start = path / 'stride.start'
    start.unlink(missing_ok=True)
    try:
        for i in range(1, count+1):
            log = path / f'stride-{int(reload)}-{i}.log'
            url = '/Engine/Maps/Entry?listen' if i == 1 else f'127.0.0.1:{PORT}'
            cmd = [*launch_prefix(), url+f'?Slot={i}', '-game', '-NoSteam', '-unattended',
                   '-NoSound', '-nullrhi', '-MULTIHOME=127.0.0.1', '-FORCELOGFLUSH',
                   f'-abslog={log}', f'-CampTest={path.name}', f'-CampPeers={count}',
                   '-StrideProof', '-ExecCmds=t.MaxFPS 60']
            if i == 1:
                cmd.append(f'-port={PORT}')
            if reload:
                cmd.append('-CampReload')
            proc = subprocess.Popen(cmd, cwd=ROOT)
            children.append((i, proc, log))
            if i == 1:
                wait_for(log, proc, f'listening on port {PORT}', 60)
            elif count == 8:
                time.sleep(.8)
        for i, proc, log in children:
            wait_for(log, proc, f'STRIDE_READY slot={i}', 45)
        start.touch(exist_ok=False)
        locations = []
        for i, proc, log in children:
            text = wait_for(log, proc, f'STRIDE_DONE slot={i}', 30)
            stage = re.findall(r'STRIDE_STAGE slot=\d+ stage=(\d)', text)
            assert stage == ([] if reload else list('0123')), stage
            xyz = re.search(r'STRIDE_DONE slot=\d+ xyz=([^\r\n]+)', text)
            locations.append([float(v) for v in xyz.group(1).split()])
        assert all(math.dist(p, locations[0]) < 5 for p in locations), locations
        return locations[0]
    finally:
        for _, proc, _ in reversed(children):
            if proc.poll() is None:
                proc.terminate()
            proc.wait(timeout=25)


def check(count):
    path = ROOT / 'Saved/Tests' / str(time.time_ns()//1_000_000)
    path.mkdir(parents=True, exist_ok=False)
    print('Isolated world', path.name, flush=True)
    players = {}
    for i in range(1, count+1):
        x, y = (-1050, 345) if i == 2 else (-1100+i*245, -385)
        players[f'local-{i}'] = dict(slot=i, name=f'Camper{i}', position=[y/100, .93, -x/100], yaw=0)
    save = path / 'world.json'
    save.write_text(json.dumps(dict(schema_version=2, world='campfire', players=players)))
    landed = run(path, count, False)
    print(f'PASS {count} players observed walk, jog, run, jump and stop', flush=True)
    assert 100 < landed[0] < 700 and abs(landed[1]-345) < 8, landed
    row = json.loads(save.read_bytes())['players']['local-2']
    y, z, x = row['position']
    assert math.dist(landed, [-100*x, 100*y, 100*z]) < 5
    assert math.dist(landed, run(path, count, True)) < 5
    events = [json.loads(x) for x in (path/'events.jsonl').read_bytes().splitlines()]
    acts = [e for e in events if e['verb'].startswith('pace_') or e['verb']=='player_jumped']
    assert all(e['actor']=='local-2' and e['v']==1 for e in acts)
    assert [e['verb'] for e in acts] == ['pace_walk', 'pace_jog', 'pace_run', 'player_jumped', 'pace_jog']
    print(f'PASS {count} players agreed within 5 cm on reload, idle at normal pace, no repeated actions')


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('count', choices=(4, 8), type=int)
    check(parser.parse_args().count)
