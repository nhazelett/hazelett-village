"""Exercise every fitted look from every seat in a private Development package."""
import argparse
import json
import re
import subprocess
import time

import play


CHOICES = 6 + 2 * len(play.FITTINGS)


def sequence(slot):
    return [1 + (2 * slot + step) % CHOICES for step in range(CHOICES)]


def record(look):
    data = dict(model='portrait_07' if look % 2 else 'village_09',
                outfit='homespun_04' if 3 <= look <= 6 else 'homespun_01',
                handkerchief=look in (3, 4))
    if look > 6:
        code = play.FITTINGS[(look - 7) // 2]
        data.update(boots=code, bottom=code)
    return data


def read_log(slot, path, child):
    log = path.read_text(encoding='utf-8-sig', errors='replace') if path.exists() else ''
    if child.poll() is not None or any(error in log for error in
            ('CAMP_FAIL', 'Fatal error:', 'Ensure condition failed', 'Assertion failed:', 'GPU Crashed', 'Error:')):
        raise RuntimeError(f'Seat {slot} exited or logged an error. See {path}')
    return log


def histories(log, drawn):
    token = 'CAMP_DRESSED' if drawn else 'CAMP_LOOK'
    histories_by_owner = {}
    for slot, look in re.findall(token + r' slot=(\d+) look=(\d+)', log):
        seen = histories_by_owner.setdefault(int(slot), [])
        if not seen or seen[-1] != int(look):
            seen.append(int(look))
    return histories_by_owner


def verify_world(world, count):
    events = [json.loads(line) for line in (world/'events.jsonl').read_bytes().splitlines()]
    edits = [e for e in events if e['verb'] == 'player_card_changed']
    if len(edits) != count * CHOICES:
        raise RuntimeError(f'Found {len(edits)} wardrobe edits, expected {count * CHOICES}')
    save = json.loads((world/'world.json').read_bytes())
    for owner in range(1, count + 1):
        name = f'local-{owner}'
        actual = [e['details']['look'] for e in edits if e['actor'] == name]
        if actual != [record(look) for look in sequence(owner)]:
            raise RuntimeError(f'Wrong event sequence for {name}')
        if save['players'][name]['look'] != actual[-1]:
            raise RuntimeError(f'Wrong saved outfit for {name}')


def run(key, world, count, rendered, restart):
    logs = play.session_folder(play.ROOT/'Saved/Logs', key)
    print(f'World {key}, log folder {logs.name}, restart={restart}', flush=True)
    seats = range(1, count + 1)
    expected = {s: sequence(s)[-1] for s in seats}
    children = []
    try:
        for slot in seats:
            path = logs/f'instance-{slot}.log'
            url = '/Engine/Maps/Entry?listen' if slot == 1 else '127.0.0.1:17891'
            args = [str(play.BINARY), url + f'?Slot={slot}', '-game', '-NoSteam', '-NoMessaging',
                    '-NoSound', '-NoTrace', '-NoSplash', '-unattended', '-NoZenAutoLaunch',
                    '-DDC=CampTest', '-DDC-ForceMemoryCache', '-MULTIHOME=127.0.0.1',
                    '-FORCELOGFLUSH', f'-CampTest={key}', f'-abslog={path}']
            if slot == 1:
                args.append('-port=17891')
            if not restart:
                args += ['-FitRelay', '-FitRelayLens', f'-CampPeers={count}']
            if slot <= rendered:
                args += ['-RenderOffscreen', '-windowed', '-ResX=816', '-ResY=440', '-ExecCmds=t.MaxFPS 60']
            else:
                args += ['-nullrhi', '-ExecCmds=t.MaxFPS 40']
            if count > 4 and slot > 2:
                time.sleep(1)
            child = subprocess.Popen(args, cwd=play.ROOT)
            children.append((slot, path, child))
            if slot == 1:
                play.wait_for(path, child, r'IpNetDriver listening on port 17891\b')

        deadline = time.monotonic() + 120
        while True:
            ready = 0
            for slot, path, child in children:
                log = read_log(slot, path, child)
                done = f'FIT_RELAY owner={slot} changes={CHOICES} final={expected[slot]}'
                history = histories(log, slot <= rendered)
                if (restart or done in log) and {s: v[-1] for s, v in history.items()} == expected:
                    ready += 1
            if ready == count:
                break
            if time.monotonic() >= deadline:
                raise RuntimeError(f'Only {ready}/{count} ready. See {logs}')
            time.sleep(.3)

        time.sleep(.9)
        for slot, path, child in children:
            log = read_log(slot, path, child)
            if slot <= rendered and not restart and f'FIT_LENS owner={slot} restored' not in log:
                raise RuntimeError(f'Missing inspection light check for {slot}')
            history = histories(log, slot <= rendered)
            for owner in seats:
                required = [expected[owner]] if restart else sequence(owner)
                if history.get(owner, [])[-len(required):] != required:
                    raise RuntimeError(f'Seat {slot} missed a change from {owner}. See {path}')
        verify_world(world, count)
        state = 'after restart, no extra edits' if restart else 'in order on every peer'
        print(f'PASS {count} peers, {rendered} renderers, {count * CHOICES} owner edits {state}', flush=True)
    finally:
        for _, _, child in reversed(children):
            if child.poll() is None:
                child.terminate()
        for _, _, child in reversed(children):
            child.wait(timeout=20)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('count', type=int, choices=(4, 8))
    parser.add_argument('--rendered', type=int, default=2, help='Number of seats with a real renderer')
    options = parser.parse_args()
    if not 1 <= options.rendered <= options.count:
        parser.error('Choose at least one renderer and at most one per seat.')
    if play.launch_prefix() != [str(play.BINARY)] or not play.ROOT.is_absolute():
        parser.error('Set CAMP_PACKAGE to the absolute Windows/Village path of a private Development package.')
    key = time.time_ns() // 1000
    world = play.ROOT/'Saved/Tests'/str(key)
    world.mkdir(parents=True)
    run(key, world, options.count, options.rendered, False)
    run(key, world, options.count, options.rendered, True)


if __name__ == '__main__':
    main()
