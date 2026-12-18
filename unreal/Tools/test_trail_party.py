"""Overlapping trips and an interrupted crossing on a local Development host."""
from itertools import combinations
import json
import math
import time

from test_trail import Trail, same_place


def saved(group):
    group.do(1, 'save')
    return json.loads(group.save.read_bytes())['players']


def trips(group):
    return [row for row in group.events() if row['verb'] in ('area_entered', 'area_left')]


def interrupted():
    group = Trail(4, story=False)
    group.seed([(-75, 1710, 90), (-179, 1710, 90), (630, 410, 180), (-630, -410, 180)])
    try:
        group.start()
        group.agree(0, True)
        group.do(2, 'use', lambda s: s.loading)
        group.close(2)
        group.agree(0)
        time.sleep(1.4)  # Wait past the end of the interrupted travel card.
        area = saved(group)['local-2']['area']
        # The host may have finished the move before it received the disconnect.
        # The journal, the save and the reconnect must all agree on which side.
        expected = [('area_entered', 'local-2')] if area == 'whisperwood' else []
        group.launch(2)
        forest = 2 if expected else 0
        group.agree(forest, True)
        assert [(r['verb'], r['actor']) for r in trips(group)] == expected
        y = group.seen[2].y
        group.do(2, 'walk .45 -90', lambda s: s.y < y-55)
        group.do(1, 'use', lambda s: s.loading)
        group.agree(forest | 1)
        assert all(group.seen[i].cards == 0 for i in (2, 3, 4))
        print(f'PASS disconnect during crossing, guest returned in {area} and moved, host still traveled', flush=True)
    finally:
        group.stop()
    group.check_logs()


def together(forest, travelers):
    group = Trail(8, story=False)
    seats = range(1, 9)
    village_gate = iter((x, y, 90) for y in (1730, 1838) for x in (-267, -165, -63, 39))
    forest_gate = iter((x, y, 180) for x in (-5330, -5438) for y in (-271, -169, -67, 35))
    group.seed([next(forest_gate if i in forest else village_gate) for i in seats])
    world = json.loads(group.save.read_bytes())
    for i in forest:
        world['players'][f'local-{i}']['area'] = 'whisperwood'
    group.save.write_text(json.dumps(world))

    def mask(inside):
        return sum(1 << (i-1) for i in inside)

    after = forest ^ travelers
    expected = sorted(('area_entered' if i in after else 'area_left', f'local-{i}') for i in travelers)

    def verify():
        players = saved(group)
        for i in seats:
            assert players[f'local-{i}']['area'] == ('whisperwood' if i in after else 'village')
        rows = trips(group)
        assert sorted((r['verb'], r['actor']) for r in rows) == expected
        assert all(r['v'] == 1 and r['details']['via'] == 'wren_trail' for r in rows)

    try:
        group.start()
        group.agree(mask(forest), True)
        assert all(group.seen[i].gate for i in seats)
        # Queue everyone before waiting on the first crossing.
        for i in sorted(travelers):
            group.send(i, 'use')
        for i in travelers:
            group.wait(i, lambda s: s.cards >= 1, timeout=6)
        group.agree(mask(after))
        for i in seats:
            assert group.seen[i].cards == int(i in travelers)
        for i, j in combinations(seats, 2):
            assert math.dist(group.seen[i][7:9], group.seen[j][7:9]) > 83
        print(f'PASS 8 peers, {len(travelers)} concurrent crossings, {len(forest)} to {len(after)} in forest, '
              'separate landings and personal loading cards', flush=True)
        before_restart = group.seen.copy()
        verify()
        group.stop()
        group.start()
        group.agree(mask(after), True)
        for i in seats:
            same_place(before_restart[i], group.seen[i])
        verify()
        print('PASS all eight positions within 5 cm on restart, one event per crossing, no extra cards', flush=True)
    finally:
        group.stop()
    group.check_logs()


if __name__ == '__main__':
    interrupted()
    together({5, 6, 7, 8}, {1, 3, 5, 7})
    together(set(), set(range(1, 9)))
