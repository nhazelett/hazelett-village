"""Drive local Unreal clients across Wren's marker, with no world or map travel."""
import argparse
from array import array
from collections import namedtuple
import json
import math
from pathlib import Path
import subprocess
import time
import wave

from play import ROOT, SHIPPING, launch_prefix, wait_for

PORT = 17902
EDGE = json.loads((Path(__file__).resolve().parents[1]/'World/village.json').read_bytes())['forest_edge']


def road(dx, dy):
    x,y,_ = EDGE['at_cm']
    return x+dx, y+dy, 90

Sample = namedtuple('Sample', 'seat request peers woods view loading cards x y z gate story duet take ground lines song')


class Trail:
    frame_limit = 45
    realtime_guests = False

    def __init__(self, count, render=0, script=None, story=True):
        self.count = count
        self.render = render
        self.story = story
        self.path = ROOT / 'Saved/Tests' / str(time.time_ns()//1_000_000)
        self.path.mkdir(parents=True, exist_ok=False)
        self.save = self.path/'world.json'
        if script:
            (self.path/'Homecoming.txt').write_bytes(Path(script).read_bytes())
        self.sequence = 0
        self.children = {}
        self.logs = []
        self.seen = {}
        self.pending = {}
        print('Isolated world', self.path.name, flush=True)

    def seed(self, places):
        rows = {}
        for slot, (x, y, yaw) in enumerate(places[:self.count], 1):
            rows[f'local-{slot}'] = dict(slot=slot, name=f'Travel{slot}', position=[y/100, .93, -x/100],
                                        yaw=-math.radians(yaw))
        self.save.write_text(json.dumps(dict(schema_version=2, world='campfire', players=rows)))

    def events(self):
        # Windows can deny a read while the host appends the frame's events.
        deadline=time.monotonic()+2
        while True:
            try:
                rows=(self.save.parent/'events.jsonl').read_bytes().splitlines()
                break
            except PermissionError:
                if time.monotonic()>=deadline:
                    raise
                time.sleep(.03)
        return [json.loads(line) for line in rows]

    def signal(self, seat):
        return self.path/f'trail-{seat}.txt'

    def destination(self, seat):
        url = '/Engine/Maps/Entry?listen' if seat == 1 else f'127.0.0.1:{PORT}'
        return [url+f'?Slot={seat}'],seat==1

    def launch(self, seat, extras=()):
        cmd = launch_prefix()
        if Path(cmd[0]) == SHIPPING:
            raise ValueError('These scripted inputs need a Development build')
        self.signal(seat).unlink(missing_ok=True)
        self.pending[seat] = 0
        self.seen.pop(seat, None)
        log = self.path / f'trail-{len(self.logs)+1}-{seat}.log'
        self.logs.append(log)
        travel,listen = self.destination(seat)
        cmd += [*travel, '-game', '-NoLiveCoding', '-NoSteam', '-NoSplash',
                '-NoMessaging', '-unattended', '-MULTIHOME=127.0.0.1', f'-CampTest={self.path.name}',
                '-FORCELOGFLUSH', f'-abslog={log}', '-TrailPeers', f'-ExecCmds=t.MaxFPS {self.frame_limit}',
                *extras]
        if self.story:
            cmd.append('-IntroPeers')
        if seat == 1:
            cmd.append(f'-port={PORT}')
        if seat <= self.render:
            cmd.extend(['-windowed', '-ResX=1280', '-ResY=720', '-RenderOffscreen', '-AudioMixer'])
            if seat == 1 or not self.realtime_guests:
                cmd.extend(['-NonRealtimeAudio', '-ini:Engine:[Audio]:UnfocusedVolumeMultiplier=1.0'])
        else:
            cmd.extend(['-nullrhi', '-nosound', '-NoZenAutoLaunch', '-DDC=CampTest', '-DDC-ForceMemoryCache'])
        proc = subprocess.Popen(cmd, cwd=ROOT, creationflags=getattr(subprocess, 'CREATE_NO_WINDOW', 0))
        self.children[seat] = proc, log
        if listen:
            wait_for(log, proc, f'listening on port {PORT}', 120)
        if seat <= self.render or self.count > 4 or (seat==1 and not listen):
            self.wait(seat, self.ready, 100)

    def ready(self, sample):
        return sample.ground

    def start(self, extras=()):
        for i in range(1, self.count+1):
            self.launch(i, extras)

    def close(self, seat):
        proc, _ = self.children.pop(seat)
        if proc.poll() is None:
            self.send(seat, 'quit')
            try:
                proc.wait(timeout=38)
            except subprocess.TimeoutExpired:
                proc.terminate()
                proc.wait(timeout=20)
                raise RuntimeError(f'Seat {seat} failed to quit gracefully')
        if proc.returncode != 0:
            raise RuntimeError(f'Seat {seat} exited with code {proc.returncode}')

    def stop(self):
        errors = []
        for i in sorted(self.children, reverse=True):
            try:
                self.close(i)
            except RuntimeError as err:
                errors.append(str(err))
        if errors:
            raise RuntimeError(errors)

    def send(self, seat, op):
        self.sequence += 1
        self.pending[seat] = self.sequence
        path = self.signal(seat)
        tmp = path.with_suffix('.new')
        tmp.write_text(f'{self.sequence} {op}', encoding='ascii')
        # Windows can briefly deny a rename while the game reads the last
        # instruction. Retain the same sequence number until the atomic swap.
        deadline = time.monotonic()+1
        while True:
            try:
                tmp.replace(path)
                break
            except PermissionError:
                if time.monotonic() >= deadline:
                    raise
                time.sleep(.01)
        return self.sequence

    def wait(self, seat, predicate=lambda s: True, timeout=40):
        proc, log = self.children[seat]
        until = time.monotonic()+timeout
        while time.monotonic() < until:
            if proc.poll() is not None:
                raise RuntimeError(f'Seat {seat} exited, see {log}')
            if log.exists():
                with log.open('rb') as source:
                    source.seek(max(0, log.stat().st_size-16384))
                    lines = source.read().decode('utf-8', errors='replace').splitlines()
                for row in reversed(lines):
                    if 'TRAIL_SAMPLE ' not in row:
                        continue
                    values = row.split('TRAIL_SAMPLE ', 1)[-1].split()
                    if len(values) != len(Sample._fields):
                        continue
                    s = Sample(*map(float, values))
                    self.seen[seat] = s
                    if s.request >= self.pending[seat] and predicate(s):
                        return s
                    break
            time.sleep(.07)
        raise RuntimeError(f'Seat {seat} timed out on {self.signal(seat).read_text() if self.signal(seat).exists() else "launch"} '
                           f'with {self.seen.get(seat)}, see {log}')

    def do(self, seat, op, predicate=lambda s: True, timeout=40):
        self.send(seat, op)
        return self.wait(seat, predicate, timeout)

    def agree(self, woods, fresh=False):
        present = sum(1 << (seat-1) for seat in self.children)
        for seat in self.children:
            self.send(seat, 'sample')
        for seat in self.children:
            wood = bool(woods & (1 << (seat-1)))
            s = self.wait(seat, lambda x: (x.peers, x.woods, x.view, x.loading, x.ground) ==
                          (present, woods, int(wood), 0, 1) and bool(x.x > 163840) == wood)
            if fresh:
                assert s.cards == 0, s

    def shot(self, seat):
        if seat > self.render:
            return
        n = self.send(seat, 'shot')
        self.wait(seat)
        end = time.monotonic()+8
        file = self.path/f'view-{seat}-{n}.png'
        while not file.exists() and time.monotonic() < end:
            time.sleep(.08)
        assert file.is_file(), file

    def approach(self, seat):
        self.do(seat, 'approach', lambda s: s.gate)
        time.sleep(.55)
        s = self.do(seat, 'sample')
        assert s.gate and s.ground, s

    def audio(self, seat):
        self.do(seat, 'record')
        time.sleep(4)
        n = self.send(seat, 'listen')
        self.wait(seat)
        sound = self.path / f'view-{seat}-{n}.wav'
        end = time.monotonic()+8
        while time.monotonic() < end and not sound.exists():
            time.sleep(.1)
        with wave.open(str(sound), 'rb') as wav:
            assert wav.getsampwidth() == 2
            samples = array('h', wav.readframes(wav.getnframes()))
            assert len(samples) > wav.getframerate() * wav.getnchannels(), sound
            rms = math.sqrt(sum(i*i for i in samples)/len(samples))
            assert rms>8, ('silent mixer',sound)
            print(f'PASS mixer output {20*math.log10(rms/32768):.1f} dBFS',flush=True)

    def check_logs(self):
        for path in self.logs:
            log = path.read_text(errors='replace')
            for bad in ('CAMP_FAIL', 'Fatal error:', 'Ensure condition failed', 'Error: Camp save failed',
                        'LogNet: Error:', 'Error: Failed to load'):
                assert bad not in log, (path, bad)


def same_place(a, b):
    assert math.dist(a[7:10], b[7:10]) < 5, (a,b)


def equipment(group, woods, guards=None):
    # Read a fresh sample after agreement. A previous visit to the same area
    # cannot stand in for releasing the grip on this crossing or reconnect.
    for view, (_, log) in group.children.items():
        if view > group.render:
            continue
        wanted = {slot: int(bool(woods & (1 << (slot-1)))) for slot in group.children}
        seen = {}
        end = time.monotonic()+10
        with log.open('rb') as stream:
            stream.seek(0, 2)
            while seen != wanted and time.monotonic() < end:
                time.sleep(.04)
                for line in stream:
                    if b'BLADE_CARRY ' not in line:
                        continue
                    fields = line.split(b'BLADE_CARRY ')[1].split()
                    if len(fields) != 8:
                        continue
                    viewer, slot, wood, action, parts, _, _, curl = map(float, fields)
                    assert viewer == view
                    if slot in wanted:
                        valid = parts == 2*wood and curl == wood
                        if guards is not None:
                            valid &= (action == 11) == bool(guards & (1 << (int(slot)-1)))
                        seen[slot] = wood if valid else -1
            assert seen == wanted, (view, seen, wanted)
    if group.render:
        print(f'PASS {group.render} views agree on weapons and closed hands for area mask {woods}', flush=True)


def check(count, render, script):
    group = Trail(count, render, script)
    flags = ['-BladePeers', '-BladePosture'] if render else []
    # Real v2 fixture without area metadata, entered through the normal loader.
    group.seed([road(93, -218), road(-39, -210), (-114, 1920, 90), (620, -320, 0),
                (-587, 317, 0), (-532, -330, 0), (700, 365, 0), (-70, -735, 0)])
    try:
        group.start(flags)
        group.agree(0, True)
        for i in group.children:
            s = group.wait(i, lambda x: x.story and x.take == 1)
            if script:
                assert s.lines == 41
        group.do(1, 'far')
        for i in group.children:
            group.send(i, 'skip')
        for i in group.children:
            group.wait(i, lambda s: not s.story)
        assert not group.seen[3].gate and EDGE['at_cm'][1]-EDGE['radius_cm'] > 2450
        group.do(3, 'far')
        group.do(3, 'use')
        group.do(4, 'far')
        group.do(1, 'bad')
        group.agree(0, True)
        group.shot(1)
        print(f'PASS {count} seats, old save, old camp marker inert, personal skips, blocked during opening, stale and distant requests', flush=True)
        group.do(1, 'use', lambda s: s.loading)
        group.do(1, 'use', lambda s: s.loading)
        if render:
            time.sleep(.18)
        group.shot(1)
        group.agree(1)
        assert group.seen[1].cards == 1
        equipment(group, 1)
        village = group.seen[4]
        group.do(4, 'walk .52 0')
        group.wait(4, lambda s: s.x > village.x+85)
        if render:
            time.sleep(1.25)
            group.shot(1)
            if render >= 2:
                group.shot(2)
            group.audio(1)
        group.agree(1)
        if render:
            assert not group.seen[1].duet
            host_log = group.children[1][1].read_text(errors='replace')
            assert 'TRAIL_MUSIC track=Whisper' in host_log
            assert host_log.count('TRAIL_CUES prepared=14') == 1
            assert host_log.index('TRAIL_CUES prepared=14') < host_log.index('TRAIL_READY owner=1 wood=1')
            if render >= 2:
                assert group.seen[2].duet
                assert 'TRAIL_CUES ' not in group.children[2][1].read_text(errors='replace')
            print('PASS combat audio requested under the travel card in the forest view only', flush=True)
        assert all(group.seen[i].cards == 0 for i in group.children if i != 1)
        print('PASS host crossed once, all guests stayed in camp, village movement continued', flush=True)
        group.do(2, 'use', lambda s: s.loading)
        group.agree(3)
        guest = group.seen[2]
        assert math.dist(guest[7:9], group.seen[1][7:9]) > 83
        group.do(2, 'walk .91 0')
        guest = group.wait(2, lambda s: s.x > guest.x+245)
        time.sleep(.5)
        group.agree(3)
        guest = group.seen[2]
        group.do(2, 'far')
        group.agree(3)
        group.close(2)
        group.agree(1)
        group.launch(2, flags)
        group.agree(3)
        equipment(group, 3)
        same_place(guest, group.seen[2])
        assert group.seen[2].cards == 0
        if render >= 2:
            assert group.children[2][1].read_text(errors='replace').count('TRAIL_CUES prepared=14') == 1
            print('PASS rejoining explorer prepared the combat sounds without a travel card', flush=True)
        print('PASS guest moved inside, rejoined same host in the woods within 5 cm, no extra crossing', flush=True)
        group.approach(1)
        group.shot(1)
        group.do(1, 'use', lambda s: s.loading)
        group.agree(2)
        equipment(group, 2)
        group.shot(1)
        if render:
            group.wait(1, lambda s: s.duet)
        group.do(1, 'replay')
        group.wait(1, lambda s: s.take == 2 and s.story)
        assert not group.wait(2, lambda s: s.take == 2).story
        for seat in group.children:
            if seat != 2:
                group.send(seat, 'skip')
        for i in group.children:
            group.wait(i, lambda s: not s.story)
        group.approach(1)
        group.do(1, 'use', lambda s: s.loading)
        group.agree(3)
        group.do(1, 'save')
        places = group.seen.copy()
        data = json.loads(group.save.read_bytes())
        assert data['opening']['run']==2 and data['opening']['seconds']==129
        assert all(data['players'][f'local-{i}']['area']==('whisperwood' if i <= 2 else 'village')
                   for i in group.children)
        print('PASS host returned, village replay spared explorer, saved 2 in woods and remaining seats in village', flush=True)
        group.stop()
        group.start(flags)
        group.agree(3, True)
        equipment(group, 3)
        for i, s in group.seen.items():
            same_place(s, places[i])
            assert not s.story and s.take == 2
        group.approach(2)
        group.do(2, 'use', lambda s: s.loading)
        group.agree(1)
        equipment(group, 1)
        group.approach(1)
        group.do(1, 'use', lambda s: s.loading)
        group.agree(0)
        equipment(group, 0)
        print(f'PASS {count} fresh processes restored both areas and positions within 5 cm, each explorer returned separately', flush=True)
        group.stop()
        rows = group.events()
        trips = [row for row in rows if row['verb'] in ('area_entered','area_left')]
        assert [(r['verb'],r['actor']) for r in trips] == [
            ('area_entered','local-1'),('area_entered','local-2'),('area_left','local-1'),
            ('area_entered','local-1'),('area_left','local-2'),('area_left','local-1')],trips
        assert all(r['v']==1 and r['target']=='whisperwood' and r['details']['via']=='wren_trail'
                   and r['details']['from']!=r['details']['to'] and max(map(abs,r['pos'])) < 60 for r in trips)
        assert all(p['area']=='village' for p in json.loads(group.save.read_bytes())['players'].values())
        group.check_logs()
        print('PASS exactly six v1 crossing events, no other travelers, no stale areas in the final save', flush=True)
    finally:
        group.stop()


if __name__ == '__main__':
    p=argparse.ArgumentParser()
    p.add_argument('count', type=int, choices=(4,8))
    p.add_argument('--render', type=int, default=0, choices=(0,1,2,4))
    p.add_argument('--script', type=Path)
    args=p.parse_args()
    check(args.count, args.render, args.script)
