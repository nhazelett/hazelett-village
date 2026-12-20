"""Travel, independent skip, bookmark, completion and replay in actual local Unreal games."""
import argparse
import json
import re
import statistics
import subprocess
import time
from contextlib import contextmanager

from play import ROOT, launch_prefix, wait_for

PORT = 17899


@contextmanager
def session(path, count, attempt, render=False):
    children = []
    try:
        for slot in range(1, count+1):
            log = path / f'opening-{attempt}-{slot}.log'
            url = '/Engine/Maps/Entry?listen' if slot == 1 else f'127.0.0.1:{PORT}'
            args = [*launch_prefix(), url+f'?Slot={slot}', '-game', '-NoSteam', '-unattended',
                    '-MULTIHOME=127.0.0.1', '-FORCELOGFLUSH', f'-abslog={log}', '-NoMessaging',
                    f'-CampTest={path.name}', f'-CampPeers={count}', '-IntroPeers',
                    '-ExecCmds=t.MaxFPS 60']
            if render:
                args += ['-RenderOffscreen', '-windowed', '-ResX=640', '-ResY=360']
            else:
                args += ['-nullrhi', '-NoSound']
            if slot == 1:
                args.append(f'-port={PORT}')
            if slot == count and attempt == 1:
                time.sleep(2.1)  # The late guest must pick up the host's current scene.
            proc = subprocess.Popen(args, cwd=ROOT)
            children.append((slot, proc, log))
            if slot == 1:
                wait_for(log, proc, f'listening on port {PORT}', 65)
            elif count == 8:
                time.sleep(.28)
        yield children
    finally:
        for _, proc, _ in reversed(children):
            if proc.poll() is None:
                proc.terminate()
            proc.wait(timeout=30)


def expect(children, text):
    for slot, proc, log in children:
        wait_for(log, proc, f'INTRO_{text} slot={slot}', 55)


def clocks(children):
    # Compare each client to the nearest host sample on the same machine clock.
    def samples(log):
        s = log.read_text(errors='replace')
        values = re.findall(r'INTRO_CLOCK slot=\d+ take=1 t=([.\d]+) timestamp=([.\d]+)', s)
        return [(float(t), float(stamp)) for t, stamp in values]

    for slot, proc, log in children:
        wait_for(log, proc, f'INTRO_CLOCK slot={slot} ', 35)
    time.sleep(2.5)
    host = samples(children[0][2])
    assert host[-1][0] > 2.
    offsets = []
    for slot, proc, log in children[1:]:
        deltas = []
        for t, stamp in samples(log)[-4:]:
            ht, hstamp = min(host, key=lambda pair: abs(pair[1]-stamp))
            deltas.append(abs((ht-hstamp)-(t-stamp)))
        assert len(deltas) >= 2, (slot, deltas)
        offsets.append(statistics.median(deltas))
    worst = max(offsets)
    assert worst < .15, offsets
    print(f'PASS {len(children)} shared clock, worst median {worst*1000:.1f} ms', flush=True)


def check(count, render):
    path = ROOT/'Saved/Tests'/str(time.time_ns()//1_000_000)
    path.mkdir(parents=True, exist_ok=False)
    print('Isolated world', path.name, flush=True)
    save = path/'world.json'
    script = path/'Homecoming.txt'

    def change(first):
        rows = [f'{i:02d} | {first if i == 1 else "Other words."}' for i in range(1,42)]
        script.write_text('# Test dialogue\n'+'\n'.join(rows), encoding='utf-8-sig')

    def lines(peers, first, tag='WORDS'):
        for slot, proc, log in peers:
            label = f'INTRO_{tag} seat={slot} lines=41'
            if tag=='WORDS':
                label += ' invalid=0'
            wait_for(log, proc, f'{label} first={len(first)}', 30)

    first = 'The wagon wheels.'
    second = 'Over here!'
    change(first)

    def events():
        return [json.loads(line) for line in (path/'events.jsonl').read_bytes().splitlines()]

    with session(path, count, 1, render) as children:
        expect(children, 'READY')
        lines(children, first)
        if render:
            for slot, proc, log in children:
                wait_for(log, proc, 'OPENING ready duration=129.0 sound=1', 30)
        clocks(children)
        (path/'skip').touch()
        for slot, proc, log in children:
            wait_for(log, proc, f'INTRO_SKIP slot={slot} watching={int(slot != 2)}', 30)
        expect(children, 'COSTUME')
        time.sleep(.25)
        assert [r['actor'] for r in events() if r['verb']=='player_card_changed'] == ['local-2']
        mark = json.loads(save.read_bytes())['opening']
        assert mark['run'] == 1 and mark['left'] == 2 and 2 < mark['seconds'] < 120, mark
        skipped = [r for r in events() if r['verb'] == 'opening_skipped']
        assert len(skipped) == 1 and skipped[0]['actor'] == 'local-2', skipped
        print(f'PASS {count} late join and one private skip, rejected duplicate and stale requests', flush=True)

    # Guest teardown can itself cause a newer save before the host exits.
    last = json.loads(save.read_bytes())['opening']
    assert last['seconds'] >= mark['seconds'] and last['left'] == 2 and last['run'] == 1, last
    with session(path, count, 2, render) as children:
        expect(children, 'SKIP')
        lines(children, first)
        expect(children, 'COSTUME')
        print(f'PASS {count} observers saw only the player who skipped change clothes, including after reload', flush=True)
        host = children[0][2].read_text(errors='replace')
        t = float(re.search(r'OPENING start run=1 at=([.\d]+) left=2 finished=0', host).group(1))
        assert abs(t-last['seconds']) < .01, (t, last)
        clocks(children)
        (path/'finish').touch()
        expect(children, 'RETURN')
        time.sleep(.38)
        assert json.loads(save.read_bytes())['opening']['seconds'] == 129
        assert not any(r['verb'] == 'opening_replayed' for r in events())
        change(second)
        (path/'again').touch()
        expect(children, 'AGAIN')
        lines(children, second, 'REWRITE')
        print(f'PASS {count} seats used host wording after join, reload and a live rewrite on replay', flush=True)
        (path/'all').touch()
        expect(children, 'LAST')
        time.sleep(.31)
        full = json.loads(save.read_bytes())['opening']
        assert full == {'v': 1, 'run': 2, 'left': (1 << count)-1, 'seconds': 129}, full
        print(f'PASS {count} restored the bookmark and skip, returned to camp and replayed from host', flush=True)

    script.write_text('01 | Only the first line.\n', encoding='utf-8')
    with session(path, count, 3, render) as children:
        proc,log = children[0][1:]
        wait_for(log, proc, f'INTRO_WORDS seat=1 lines=41 invalid=2 first={len(second)}', 30)
        for slot, guest, path_log in children[1:]:
            wait_for(path_log, guest, f'INTRO_WORDS seat={slot} lines=41 invalid=0 first={len(second)}', 30)
        print('PASS incomplete working copy preserved the last complete rewrite across all seats', flush=True)
        for slot, proc, log in children:
            wait_for(log, proc, f'INTRO_READY slot={slot} take=2 t=129.000 mask={(1<<count)-1} done=1', 45)
        assert [r['actor'] for r in events() if r['verb']=='player_card_changed'] == ['local-2']
        rows = [row for row in events() if row['verb'].startswith('opening_')]
        assert all(row['v'] == 1 for row in rows)
        assert [row['actor'] for row in rows if row['verb']=='opening_replayed'] == ['local-1']
        assert sum(row['verb']=='opening_skipped' for row in rows) == count+1
        assert sum(row['verb']=='opening_finished' for row in rows) == 2
        assert sum(row['verb']=='opening_resumed' for row in rows) == 1
        assert sum(row['verb']=='opening_started' for row in rows) == 1
        print(f'PASS {count} finished once per take and stayed in camp after restart', flush=True)

    # A syntactically valid JSON document with an invalid seat mask must follow
    # the same recovery path as any other damaged world. Preserve the evidence.
    recovery = path.parent / str(time.time_ns()//1_000_000)
    recovery.mkdir(exist_ok=False)
    valid = save.read_bytes()
    (recovery/'world.json.bak').write_bytes(valid)
    bad = json.loads(valid)
    bad['opening']['left'] = .5
    damaged = json.dumps(bad).encode('utf8')
    (recovery/'world.json').write_bytes(damaged)
    with session(recovery, 1, 4) as children:
        _, proc, log = children[0]
        wait_for(log, proc, f'INTRO_READY slot=1 take=2 t=129.000 mask={(1<<count)-1} done=1', 45)
        archived, = recovery.glob('world.json.corrupt-*')
        assert archived.read_bytes() == damaged
        history = [json.loads(line) for line in (recovery/'events.jsonl').read_bytes().splitlines()]
        assert any(row['verb'] == 'world_loaded' and row['details']['source'] == 'backup' for row in history)
        assert not any(row['verb'].startswith('opening_') for row in history)
        print('PASS damaged bookmark preserved, backup restored without replay', flush=True)


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('count', choices=(4, 8), type=int)
    parser.add_argument('--render', action='store_true')
    args = parser.parse_args()
    check(args.count, args.render)
