"""Check two competing pets, a distant caller and persistence using real local Unreal processes."""
import argparse
import json
import math
import re
import subprocess
import time

from play import ROOT, launch_prefix, wait_for

PORT = 17898


def run(path, count, reload, sitting):
    children = []
    start = path / 'dog.start'
    start.unlink(missing_ok=True)
    try:
        for i in range(1, count+1):
            log = path / f'dog-{int(reload)}-{i}.log'
            url = '/Engine/Maps/Entry?listen' if i == 1 else f'127.0.0.1:{PORT}'
            cmd = [*launch_prefix(), url+f'?Slot={i}', '-game', '-NoSteam', '-unattended',
                   '-NoSound', '-nullrhi', '-MULTIHOME=127.0.0.1', '-FORCELOGFLUSH',
                   f'-abslog={log}', f'-CampTest={path.name}', f'-CampPeers={count}',
                   '-DogPeers', '-ExecCmds=t.MaxFPS 60']
            if i == 1:
                cmd.append(f'-port={PORT}')
            if sitting:
                cmd.append('-SitTest')
            if reload:
                cmd.append('-CampReload')
            proc = subprocess.Popen(cmd, cwd=ROOT)
            children.append((i, proc, log))
            if i == 1:
                wait_for(log, proc, f'listening on port {PORT}', 60)
            elif count == 8:
                time.sleep(.8)
        for i, proc, log in children:
            wait_for(log, proc, f'DOG_READY slot={i}', 45)
        start.touch(exist_ok=False)
        samples = []
        for i, proc, log in children:
            text = wait_for(log, proc, f'DOG_MATCH slot={i}', 30)
            found = re.search(r'DOG_MATCH slot=\d+ petter=(\d+) pose=(\d+) point=([.\d-]+) ([.\d-]+)', text)
            actor, pose, x, y = found.groups()
            assert actor == '2' and int(pose) == (6 if sitting else 5), found.group(0)
            samples.append((float(x), float(y)))
        assert all(math.dist(x, samples[0]) < .1 for x in samples), samples
        return samples[0]
    finally:
        for _, proc, _ in reversed(children):
            if proc.poll() is None:
                proc.terminate()
            proc.wait(timeout=25)


def check(count, sitting):
    path = ROOT / 'Saved/Tests' / str(time.time_ns()//1_000_000)
    path.mkdir(parents=True, exist_ok=False)
    print('Isolated world', path.name, flush=True)
    x, y = (-343, -94) if sitting else (-245, 133)
    places = [(-600, 135), (x-87, y), (x, y+115), (-900, -410),
              (-425, -560), (610, 80), (425, 366), (113, 513)]
    players = {}
    for i, (px, py) in enumerate(places[:count], 1):
        players[f'local-{i}'] = dict(slot=i, name=f'Camper{i}', position=[py/100, .93, -px/100], yaw=0)
    save = path / 'world.json'
    save.write_text(json.dumps(dict(schema_version=2, world='campfire', players=players)))
    point = run(path, count, False, sitting)
    dog = json.loads(save.read_bytes())['baxter']
    assert dog['petter'] == 2 and 0 <= dog['pet_seconds'] < 6.6
    assert math.dist(point, (x-4, y)) < 1, point
    print(f'PASS {count} saw the same greeting, distant and busy pets rejected', flush=True)
    assert math.dist(point, run(path, count, True, sitting)) < .1
    rows = [json.loads(line) for line in (path/'events.jsonl').read_bytes().splitlines()]
    acts = [e for e in rows if e['verb'] == 'dog_petted']
    assert len(acts) == 1 and acts[0]['v'] == 1
    assert acts[0]['actor'] == 'local-2' and acts[0]['target'] == 'baxter'
    assert acts[0]['details']['pose'] == ('PettedSitting' if sitting else 'PettedStanding')
    print(f'PASS {count} restored the same spot and pose with exactly one pet event')


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('count', choices=(4, 8), type=int)
    parser.add_argument('--sitting', action='store_true')
    opts = parser.parse_args()
    check(opts.count, opts.sitting)
