"""Four renderers. Check host score, a late join, restart and live audio sources."""
import json
import re
import subprocess
import time
from play import ROOT, launch_prefix, wait_for

LENGTH = 7488776/44100
SYNC = re.compile(r'DUET_SYNC epoch=([\d.-]+) sample=([\d.]+) timestamp=([\d.]+)')


def run(folder, previous=None):
    children = []
    port = 17984
    try:
        for slot in range(1, 5):
            url = '/Engine/Maps/Entry?listen' if slot == 1 else f'127.0.0.1:{port}'
            log = folder / f'band-{int(previous is not None)}-{slot}.log'
            # Editor clients need the normal shared derived data. Otherwise
            # each join can spend the connection timeout rebuilding animation.
            prefix = launch_prefix()
            cache = [] if len(prefix) == 2 else ['-NoZenAutoLaunch', '-DDC=CampTest', '-DDC-ForceMemoryCache']
            cmd = [*prefix, url+f'?Slot={slot}', '-game', '-NoSplash', '-NoSteam',
                   '-NoMessaging', '-NoTrace', '-NoLiveCoding', *cache,
                   '-unattended', '-RenderOffscreen', '-windowed',
                   '-ResX=640', '-ResY=360', '-MULTIHOME=127.0.0.1', '-ExecCmds=t.MaxFPS 30',
                   '-DuetPeers', f'-CampTest={folder.name}', '-FORCELOGFLUSH', f'-abslog={log}']
            if slot == 1:
                cmd.append(f'-port={port}')
            if slot == 4:
                wait_for(*children[0], 'DUET_SYNC .*sample=')
                time.sleep(2)
            process = subprocess.Popen(cmd, cwd=ROOT)
            children.append((log, process))
            if slot == 1:
                report = wait_for(log, process, f'IpNetDriver listening on port {port}')
                report = wait_for(log, process, 'DUET start=')
                at = float(re.search(r'DUET start=([\d.]+)', report)[1])
                assert abs(at-(19.94 if previous is None else previous)) < .005, at
                print(f'PASS start {at:.3f} s, reload={previous is not None}', flush=True)
        for log, process in children:
            wait_for(log, process, r'DUET_SYNC .*timestamp=')
        wait_for(*children[0], r'CAMP_STATS owner=1 role=host peers=4 slots=0x0f', 30)
        time.sleep(5)
        phases = []
        for log, process in children:
            report = log.read_text(encoding='utf-8-sig', errors='replace')
            assert process.poll() is None and 'Fatal error' not in report
            assert 'NetworkFailure:' not in report and 'LogNet: Error:' not in report
            assert re.search(r'BAND sample=[\d.]+ set=6 voices=110', report)
            assert report.count('BAND start day=0 set=6 ') == 1, log
            for musician in ['Clem', 'Bramble']:
                assert re.search(f'FIRELIGHT cast={musician} .*voice=1', report), musician
            rows = [tuple(map(float, m)) for m in SYNC.findall(report)]
            assert len(rows) >= 4
            epoch, sample, wall = rows[-1]
            phases.append((epoch, (sample-wall) % LENGTH))
        errors = [abs((x-phases[0][1]+LENGTH/2) % LENGTH-LENGTH/2) for _, x in phases]
        assert all(abs(ep-phases[0][0]) < .001 for ep, _ in phases), phases
        assert max(errors) < .20, errors
        print(f'PASS 4 players, two loaded voices each, late join, max clock difference {max(errors):.3f} s', flush=True)
        for _, child in children[1:]:
            child.terminate()
            child.wait(timeout=15)
        wait_for(*children[0], r'Camp world_saved slot=0 leave')
        time.sleep(.5)
        return json.loads((folder/'world.json').read_bytes())['duet_seconds']
    finally:
        for _, proc in reversed(children):
            if proc.poll() is None:
                proc.terminate()
                proc.wait(timeout=20)


if __name__ == '__main__':
    folder = ROOT/'Saved/Tests'/str(int(time.time()*1000))
    folder.mkdir(parents=True)
    saved = run(folder)
    assert abs(saved-19.94) > 2
    run(folder, saved)
