"""First clearing. Drive the actual input handlers on separate Unreal processes."""
import argparse
from collections import namedtuple
import json
import math
import time

from test_trail import Trail

Blade = namedtuple('Blade', 'seat request clock down health stamina action lock response helping x y yaw '
                            'a phase target red age ax ay b other victim spin duration bx by')


class Battle(Trail):
    def launch(self, seat, extras=()):
        super().launch(seat, [*extras, '-BladePeers'])

    def ready(self, sample):
        b = self.read(int(sample.seat))
        return sample.ground or (b and b.health == 0)

    def read(self, seat):
        process, log = self.children[seat]
        if process.poll() is not None:
            raise RuntimeError(f'{seat} exited, see {log}')
        if log.exists():
            with log.open('rb') as source:
                source.seek(max(0, log.stat().st_size-16384))
                for row in reversed(source.read().splitlines()):
                    if b'BLADE_SAMPLE ' not in row:
                        continue
                    values = row.split(b'BLADE_SAMPLE ', 1)[1].split()
                    if len(values) == len(Blade._fields):
                        return Blade(*map(float, values))
        return None

    def blade(self, seat, predicate=lambda b: True, seconds=14, op=None):
        if op:
            self.send(seat, op)
        until = time.monotonic()+seconds
        while time.monotonic() < until:
            b = self.read(seat)
            if b and b.request >= self.pending[seat] and predicate(b):
                return b
            time.sleep(.025)
        raise AssertionError(f'Seat {seat} failed {self.signal(seat).read_text()} with {b}')

    def consensus(self, mask, a=35, b=35):
        for i in self.children:
            self.blade(i, lambda s: (s.down, s.a, s.b) == (mask, a, b), op='sample')

    def checkpoint(self):
        self.do(1, 'save')
        return json.loads(self.save.read_bytes())

    def actors(self, verb):
        return [e for e in self.events() if e['verb'] == verb]


def check(count, render, script):
    from test_hunt import EDGE
    from test_welcome import go
    group = Battle(count, render, script, story=False)
    group.seed([(-84, 1699, 90), (-4530, -92, 0), (-4409, 45, 0), (570, 620, 90),
                (-587, 317, 0), (-532, -330, 0), (700, 365, 0), (-70, -735, 0)])
    seed = json.loads(group.save.read_bytes())
    for n in (2, 3):
        seed['players'][f'local-{n}']['area'] = 'whisperwood'
    group.save.write_text(json.dumps(seed))
    blade = group.blade
    try:
        group.start()
        group.agree(6, True)
        group.consensus(0)
        group.do(4, 'invalid')
        group.do(4, 'invalidend')
        blade(2, lambda s: s.lock == 1, op='focus')
        blade(2, lambda s: s.lock == 2, op='next')
        blade(2, lambda s: s.lock == 0, op='focus')
        assert not group.actors('sword_attack')
        assert not group.actors('foe_attack')
        print(f'PASS {count} seats, two in the woods, safe approach, target switch and camp attack rejection', flush=True)

        # A standing guest just inside the first clearing and a friend on the
        # protected side of the boundary. Both the host and slot 4 stay home.
        blade(2, lambda s: s.action == 11, op='guard')
        group.do(2, 'walk 0.60 0')
        held = blade(2, lambda s: s.stamina < 99 and s.health == 100)
        assert -4370 < held.x < -4210, held
        group.shot(2)
        hit = blade(2, lambda s: s.health == 81)
        assert hit.action == 11, hit
        assert group.actors('sword_blocked')
        assert any(e['details']['kind'] == 'heavy' and e['details']['result'] == 'hit'
                   for e in group.actors('foe_attack'))
        blade(2, lambda s: s.action == 0, op='lower')
        group.shot(1)
        print('PASS remote shield spent stamina on gold, red broke through for 19, village quiet', flush=True)
        blade(2, lambda s: s.health == 0, 25)
        group.consensus(2)
        group.shot(2)
        fallen = blade(2, op='sample')
        group.do(2, 'invalid')
        group.do(2, 'invalidend')
        group.do(2, 'walk .36 0')
        blade(2, lambda s: s.helping == 2, op='rise')
        blade(2, lambda s: not s.helping, op='cancelrise')
        assert not group.actors('sword_attack')
        data = group.checkpoint()
        assert data['players']['local-2']['vitals']['health'] == 0
        group.close(2)
        group.wait(1, lambda s: s.woods == 4)
        group.launch(2)
        back = blade(2, lambda s: s.health == 0 and s.down == 2, 70)
        assert math.dist([fallen.x, fallen.y], [back.x, back.y]) < 5, (fallen, back)
        group.consensus(2)
        group.stop()
        group.start()
        group.consensus(2)
        assert blade(2).health == 0
        print('PASS downed guest could not walk or strike and stayed down after rejoin and host restart', flush=True)

        blade(3, lambda s: s.helping == 2, op='use')
        group.shot(2)
        blade(3, lambda s: s.helping == 0, op='stophelp')
        assert blade(2).health == 0
        blade(3, lambda s: s.helping == 2, op='use')
        helped = blade(2, lambda s: s.health == 50)
        group.consensus(0)
        group.do(3, 'stophelp')
        assert helped.stamina <= 100
        action, = group.actors('player_helped_up')
        assert (action['actor'], action['target']) == ('local-3', 'local-2')
        print('PASS cancelled help, then a two-second E hold by another guest restored half health', flush=True)

        blade(2, lambda s: s.health == 0, 25)
        blade(2, lambda s: s.helping == 2, op='rise')
        group.wait(2, lambda s: not s.view and not s.loading and s.ground)
        group.agree(4)
        returned = blade(2, op='cancelrise')
        assert returned.health == returned.stamina == 100
        assert len(group.actors('player_respawned')) == 1
        assert group.actors('area_left')[-1]['details']['via'] == 'respawn'
        assert group.seen[2].cards == 1 and all(group.seen[i].cards == 0 for i in group.children if i!=2)
        print('PASS holding R brought only the downed guest back to the fire with full health and stamina', flush=True)

        # Engage from the host. The other forest player sees the same damage.
        # The host waits by the lane, eleven metres short of the gate, so walk up to it.
        go(group, 1, EDGE['at_cm'][:2], 221)
        group.do(1, 'use', lambda s: s.loading)
        group.agree(5)
        blade(1, lambda s: s.lock != 0, op='focus')
        group.do(1, 'walk 2.87 -9')
        blade(1, lambda s: s.phase == 2 or s.other == 2)
        group.shot(1)
        blade(1, lambda s: s.action == 6, op='press')
        group.do(1, 'release')
        wounded = blade(1, lambda s: min(s.a, s.b) < 35)
        group.consensus(0, wounded.a, wounded.b)
        group.shot(1)
        for n in range(28):
            if not wounded.a and not wounded.b:
                break
            if wounded.health == 0:
                raise AssertionError(f'Host fell before clearing the glade {wounded}')
            if not wounded.lock:
                blade(1, op='focus')
            wounded = blade(1, op='tap')
            time.sleep(.15)
        group.consensus(0, 0, 0)
        group.shot(1)
        assert len(group.actors('thornling_defeated')) == 2
        assert any(e['details']['action'] == 'heavy' for e in group.actors('sword_hit'))
        assert all(e['actor']=='local-1' for e in group.actors('sword_hit'))
        data = group.checkpoint()
        health = data['players']['local-1']['vitals']['health']
        for foe in ('thornling_01', 'thornling_02'):
            assert data['whisperwood'][foe]['health'] == 0
            assert data['whisperwood'][foe]['regrow_seconds'] > 160
        print('PASS held strike and light chain cleared both Thornlings, every player agreed', flush=True)
        group.stop()
        group.start()
        group.agree(5, True)
        group.consensus(0, 0, 0)
        assert blade(1).health == health
        assert len(group.actors('thornling_defeated')) == 2
        assert all(s['v']==1 for s in group.events())
        for row in group.actors('foe_attack'):
            assert row['actor'] in {'thornling_01','thornling_02'}
            assert row['target'] in {'local-1','local-2'}
            assert row['details']['area']=='whisperwood'
            assert max(map(abs,row['pos'])) < 60
        print(f'PASS host restart kept both defeats, host health {health}, split areas and v1 events',flush=True)
    finally:
        group.stop()
    group.check_logs()


if __name__ == '__main__':
    p = argparse.ArgumentParser()
    p.add_argument('count', type=int, choices=(4, 8))
    p.add_argument('--render', type=int, default=0)
    p.add_argument('--script')
    args = p.parse_args()
    check(args.count, args.render, args.script)
