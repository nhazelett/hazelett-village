"""Check the two fence gates, actual costs, records and persistence in Unreal."""
import argparse
import json
import time

from play import wait_for
from test_trail import Trail
from test_skills import BASE, agree, harvest, saved


def observed(group, seat):
    serial = group.send(seat, 'trades')
    group.wait(seat)
    marker = f'TRADES {seat} {serial} '
    for line in reversed(group.children[seat][1].read_text(errors='replace').splitlines()):
        if marker in line:
            words = line.split(marker)[1].split()
            return (*map(int, words[:7]), *sorted(words[7:]))
    raise AssertionError(marker)


def inventory(group, wood, pending, pieces, trees=2, rocks=0):
    deadline = time.monotonic()+12
    for seat in group.children:
        expected = (wood, 5+6*rocks, trees, rocks, int(seat <= trees), int(seat == 1 and rocks),
                    int(seat in pending), *sorted(pieces))
        while (actual := observed(group, seat)) != expected:
            if time.monotonic() >= deadline:
                raise AssertionError((seat, actual, expected, group.seen[seat]))
            time.sleep(.1)


def note(group, seat, line):
    proc, log = group.children[seat]
    wait_for(log, proc, f'TRADE_NOTE {seat} {line}', 6)


def check(count, render):
    group = Trail(count, render, story=False)
    group.seed([(730,-380,90), (-685,680,180), (2560,-2667,0), (1860,-700,0),
                (-587,317,0), (-532,-330,0), (700,365,0), (-70,-735,0)])
    old = saved(group)
    old.update(schema_version=4, gathering=dict(play_seconds=12, stockpile=dict(wood=4, stone=5), sites={}))
    expected = {}
    for player in old['players'].values():
        skills = dict(BASE, building=dict(level=4, xp=120))
        if player['slot'] == 1:
            skills['mining'] = dict(level=40, xp=0)
        player['skills'] = expected[player['slot']] = skills
    group.save.write_text(json.dumps(old))
    pieces = ['fence_4_-1,0,1', 'fence_-4_3,1,2']
    try:
        group.start()
        agree(group, expected)
        for seat in (1,2):
            group.do(seat, 'fence')
            note(group, seat, 'Needs Building level 5')
            group.do(seat, 'place')  # bypass preview, force a server decision
        group.do(3, 'gather pine-036')
        group.do(4, 'gather stone-16')
        note(group, 3, 'Needs Building level 10')
        note(group, 4, 'Needs Mining level 5')
        inventory(group, 4, [], [], trees=0)
        assert not saved(group)['gathering']['sites']
        print(f'PASS {count} peers, both level 4 fence requests refused, tree and rock requirements explained')
        for seat, target, yaw in ((1, 'clearing-pine-east', 90), (2, 'clearing-pine-west', 180)):
            harvest(group, seat, target, 'tree_felled')
            expected[seat]['building'] = dict(level=5, xp=0)
            agree(group, expected)
            group.do(seat, f'look -16 {yaw}')
            group.do(seat, 'visit')  # across the clearing
            group.do(seat, 'journal')
            group.do(seat, 'fence')
            group.shot(seat)
            group.do(seat, 'fence')
            inventory(group, 7 if seat==1 else 9, range(1,seat+1), pieces[:seat], trees=seat)
            group.do(seat, 'place')  # no second charge
            note(group, seat, 'No room for a fence here.')
            group.shot(seat)
        inventory(group, 9, [1,2], pieces)
        if render:
            group.do(2, 'journal')
            group.shot(2)
            group.do(2, 'page')
            group.shot(2)
            group.do(2, 'journal')
        print(f'PASS host and guest earned Building 5, each paid one wood, all {count} peers saw both fences')
        group.close(2)
        group.agree(0)
        group.launch(2)
        agree(group, expected)
        inventory(group, 9, [1,2], pieces)
        group.stop()
        world = saved(group)
        assert world['trade']['trees_felled'] == dict(total=2, best=1, leader=1)
        assert len(world['trade']['fences']) == 2
        for i in (1,2):
            worker = world['players'][f'local-{i}']
            assert worker['pending_unlocks'] == ['fence']
            assert 0 < worker['records']['wood_carry'] < 1
        group.start()
        agree(group, expected)
        inventory(group, 9, [1,2], pieces)
        print(f'PASS rejoin then full {count}-peer restart, owners, ranks, wood, records and queued lines preserved')
        group.do(2, 'look -16 180')
        group.do(2, 'remove')
        inventory(group, 10, [1,2], pieces[:1])
        group.do(2, 'remove')
        note(group, 2, 'Pick up your own fence.')
        group.do(1, 'walk .86 -160', lambda s: s.x < 495 and s.ground)
        harvest(group, 1, 'stone-02', 'rock_mined')
        inventory(group, 10, [1,2], pieces[:1], rocks=1)
        group.do(1, 'walk 1.29 95', lambda s: (s.x-264)**2+(s.y-48)**2 < 220**2 and s.ground)
        group.do(1, 'visit')
        note(group, 1, 'Bramble')
        group.do(1, 'visit')
        inventory(group, 10, [2], pieces[:1], rocks=1)
        group.stop()
        world = saved(group)
        assert world['trade']['rocks_mined'] == dict(total=1, best=1, leader=1)
        assert world['players']['local-1']['pending_unlocks'] == []
        assert world['players']['local-2']['pending_unlocks'] == ['fence']
        events = group.events()
        for key, n in dict(piece_placed=2, piece_removed=1, unlock_earned=2,
                           unlock_mentioned=1, record_set=3).items():
            rows = [e for e in events if e['verb'] == key]
            assert len(rows) == n and all(e['v']==1 for e in rows), (key, rows)
            if key == 'unlock_earned':
                assert {e['actor'] for e in rows} == {'local-1', 'local-2'}
                assert all(e['target']=='fence' and e['details']['level']==5 for e in rows)
        for e in events:
            if e['verb'] in ('tree_felled', 'rock_mined'):
                hits = 1+sum(row['verb']=='gather_hit' and row['target']==e['target'] for row in events)
                assert 3 <= hits == e['details']['strength'] <= 5
                assert e['details']['amount'] == (6 if e['verb']=='rock_mined' else hits)
        print('PASS one refund, one nearby line, no replay, 3-4 swings and 6 stone at Mining 40, v1 events')
    finally:
        group.stop()
    group.check_logs()


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('count', type=int, choices=(4,8))
    parser.add_argument('--render', type=int, choices=(0,2), default=0)
    args = parser.parse_args()
    check(args.count, args.render)
