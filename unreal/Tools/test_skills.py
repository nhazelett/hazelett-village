"""Real peer progression, old camp migration, authority and rejoin checks."""
import argparse
import json
from pathlib import Path
import time

from play import wait_for
from test_trail import Trail

BOOK = json.loads((Path(__file__).resolve().parents[1] / 'World/skills.json').read_bytes())
BASE = {s['id']: {'level': 1, 'xp': 0} for s in BOOK['skills']}


def saved(group):
    return json.loads(group.save.read_bytes())


def ranks(group):
    """Capture replicated state in each process, including remote characters."""
    observed = {}
    for seat in group.children:
        serial = group.send(seat, 'skills')
        group.wait(seat)
        mark = f'SKILLS {seat} {serial} '
        observed[seat] = players = {}
        for row in group.children[seat][1].read_text(errors='replace').splitlines():
            if mark not in row:
                continue
            player, total, *fields = row.split(mark)[1].split()
            book = {}
            for field in fields:
                key, values = field.split('=')
                level, xp = values.split(',')
                book[key] = dict(level=int(level), xp=float(xp))
            assert int(total) == sum(x['level'] for x in book.values())
            players[int(player)] = book
    return observed


def agree(group, expected):
    group.agree(0)
    deadline = time.monotonic()+10
    while True:
        actual = ranks(group)
        if all(book == expected for book in actual.values()):
            return
        if time.monotonic() >= deadline:
            raise AssertionError([(s, p, book.get(p)) for s, book in actual.items()
                                  for p in expected if book.get(p) != expected[p]][:2])


def harvest(group, seat, target, verb):
    # A long game can fell the same tree twice. Wait for a new event.
    count = lambda: sum(e['target'] == target and e['verb'] == verb for e in group.events())
    before = count()
    for _ in range(6):
        group.do(seat, 'gather '+target)
        time.sleep(.71)
        if count() > before:
            return
    raise AssertionError((target, group.seen[seat]))


def check(count, render):
    group = Trail(count, render, story=False)
    group.seed([(510,-520,0), (-1562,1606,90), (-900,780,0), (90,855,90),
                (-587,317,0), (-532,-330,0), (700,365,0), (-70,-735,0)])
    old = saved(group)
    old.update(schema_version=3, gathering=dict(play_seconds=12, stockpile=dict(wood=7, stone=5), sites={}))
    old['players']['local-2']['keepsake'] = 'old scarf'
    group.save.write_text(json.dumps(old))
    expected = {s: dict(BASE) for s in range(1, count+1)}
    try:
        group.start()
        agree(group, expected)
        after = saved(group)
        assert after['schema_version'] == 4 and after['players']['local-2']['keepsake'] == 'old scarf'
        assert after['gathering']['stockpile'] == dict(wood=7, stone=5)
        for p in after['players'].values():
            assert p['skills'] == BASE and p['specialty'] == ''
        print(f'PASS v3 to v4, 12 defaults on each of {count} seats, keepsake and stockpile preserved')
        group.do(2, 'gather building:999999')
        group.do(2, 'gather clearing-pine-east')
        time.sleep(.65)
        agree(group, expected)
        assert saved(group)['gathering']['sites'] == {}
        print('PASS guest invented award and distant tree refused, no XP or damage')
        harvest(group, 1, 'stone-02', 'rock_mined')
        expected[1]['mining'] = dict(level=1, xp=40)
        for n, tree in enumerate(['pine-003','pine-004','pine-075'], 1):
            harvest(group, 2, tree, 'tree_felled')
            expected[2]['building'] = dict(level=1+n//3, xp=(40*n) % 100)
            agree(group, expected)
        if render:
            group.shot(2)
            group.do(2, 'journal')
            group.shot(2)
        for seat, (proc, log) in group.children.items():
            wait_for(log, proc, f'SKILL_FEED view={seat} actor=2 own={int(seat==2)} Building 2', 8)
        print(f'PASS {count} peers saw guest Building 2 + 20 XP, host Mining +40 XP and the right feed')
        group.do(2, 'gather pine-003')
        group.close(2)
        group.agree(0)
        group.launch(2)
        agree(group, expected)
        print('PASS guest quit and rejoined the running host without a second award')
        group.stop()
        before = saved(group)
        assert before['players']['local-2']['skills'] == expected[2]
        group.start()
        agree(group, expected)
        events = [e for e in group.events() if e['verb'] == 'skill_level_up']
        assert len(events) == 1 and events[0]['v'] == 1 and events[0]['actor'] == 'local-2'
        assert events[0]['target'] == 'building' and events[0]['details']['level'] == 2
        assert len([e for e in group.events() if e['verb'] == 'tree_felled']) == 3
        assert not any('SKILL_FEED' in log.read_text(errors='replace') for _, log in group.children.values())
        print(f'PASS full {count}-peer restart, same 12 skills per player and one v1 skill_level_up')
    finally:
        group.stop()
    group.check_logs()


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('count', type=int, choices=(4,8))
    parser.add_argument('--render', type=int, default=0, choices=(0,2))
    args = parser.parse_args()
    check(args.count, args.render)
