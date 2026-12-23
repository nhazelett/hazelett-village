"""Cut public wheat and grow the saved seed on a real visiting camper.

Use independent, completed test_solo --visits worlds. Each run makes new
copies under Saved/Tests. The originals are checked again on exit.
"""
import argparse
import csv
import json
import math
from pathlib import Path
import time

from test_farm import DATA, PULL, SOW, WATER, farm, request, sync
from test_valley import Visits, key, place, position, start, survey

REAP = 15
WHEAT = next(i for i, crop in enumerate(DATA['crops'], 1) if crop['id'] == 'wheat')


def fields(g):
    sites = survey(g)
    with (g.path/'wheat.csv').open() as source:
        plots = {int(i): tuple(map(float, rest)) for i, *rest in csv.reader(source)}
    assert set(i//100 for i in plots) == set(range(1, 8))
    for i, (x, y, _, w, h, a, b) in plots.items():
        for s in sites:
            dx, dy = s.x-x, s.y-y
            if abs(dx) > 600 or abs(dy) > 600:
                continue
            u, v = abs(a*dx+b*dy)-w, abs(a*dy-b*dx)-h
            assert math.hypot(max(0, u), max(0, v)) > max(20, s.width), (i, s)
    print('PASS tutorial and six valley fields clear of existing resources and berry bushes')
    return plots


def inventory(doc, seat, item):
    bag = doc['story']['hunt']['players'][seat-1]['bag']['goods']
    return sum(row['count'] for row in bag if row['item'] == item)


def check(worlds, render):
    g = Visits(worlds, render)
    try:
        start(g)
        plots = fields(g)
        initial = g.checkpoint()['story']['farm']
        original = g.seeds[g.names[0]]['story']['farm']
        assert initial['format'] == 2 and not initial['reaped']
        for keyname in ('rotation', 'trophy', 'winner', 'beds'):
            assert initial[keyname] == original[keyname], keyname
        for p, q in zip(initial['people'], original['people'], strict=True):
            assert p['best'][:8] == q['best'][:8] and len(p['best']) == 9
        print('PASS original rotation, trophy, winner, occupied beds and eight records preserved')
        g.stop()
        # A saved visitor may be seconds from midnight. Start this race
        # at the beginning of a farm day on the closed test copy only.
        assert not g.children and g.path in g.save.parents and g.save not in g.originals
        copy = json.loads(g.save.read_bytes())
        clock = copy['story']['farm']
        clock['day'] = math.ceil(clock['day'])
        clock['freeStart'] = int(time.time())
        g.save.write_text(json.dumps(copy))
        x, y, z = plots[200][:3]
        position(g, {1: (x, y-96, z+150, 90), 2: (x+96, y, z+150, 180),
                     3: (x-96, y, z+150, 0), 4: (x, y+96, z+150, -90)})
        start(g)
        sync(g, lambda f: (f.action, f.id) == (REAP, 200))
        before = g.checkpoint()
        g.shot(1)
        for i in (-1, 100, 400, 999999):
            request(g, 2, REAP, i)
        request(g, 3, REAP, 200, 1)
        assert not g.actors('wheat_harvested')
        # Race the same section, even if another client sees the cut first.
        for seat in g.children:
            g.send(seat, f'requestbed {REAP} 200 0')
        for seat in g.children:
            g.wait(seat)
        sync(g, lambda f: f.id != 200)
        request(g, 2, REAP, 200)
        log = g.actors('wheat_harvested')
        assert len(log) == 1 and log[0]['target'] == 'wheat_200', log
        after = g.checkpoint()
        for item, count in [('Wheat', 1), ('Wheat seeds', DATA['seedsPerFind'])]:
            assert sum(inventory(after, i, item)-inventory(before, i, item) for i in g.children) == count
        assert after['story']['farm']['reaped'] == [200]
        g.shot(1)
        g.close(4)
        g.launch(4)
        g.agree(0)
        sync(g, lambda f: f.id != 200)
        g.stop()
        start(g)
        sync(g, lambda f: f.id != 200)
        assert g.checkpoint()['story']['farm']['reaped'] == [200]
        print('PASS four requests, one payout, no remote cut, duplicate, late-join or restart payout')
        assert (farm(g, 2).action, farm(g, 2).id) == (REAP, 201)
        key(g, 2, 'E')
        sync(g, lambda f: f.id != 201)
        cuts = g.actors('wheat_harvested')
        assert len(cuts) == 2 and cuts[-1]['actor'] == 'local-2'
        g.stop()

        # Stand just off the wagon road. Use the normal placement, seed,
        # water and harvest keys, including the host's one-day growing time.
        position(g, {2: (-780, 3548, 153, 0)})
        start(g)
        bed = place(g, 2)
        for _ in DATA['crops']:
            action = farm(g, 2)
            assert action.action == SOW
            if action.option == WHEAT:
                break
            key(g, 2, 'T')
        assert farm(g, 2).option == WHEAT
        time.sleep(.22)
        key(g, 2, 'E')
        sync(g, lambda f: f.plots[bed].crop == WHEAT and f.plots[bed].plants == 4)
        assert farm(g, 2).action == WATER
        time.sleep(.22)
        key(g, 2, 'E')
        sync(g, lambda f: f.plots[bed].wet)
        prior = g.checkpoint()
        assert sorted(prior['story']['farm']['reaped']) == [200, 201]
        g.stop()
        position(g, {}, days=1)
        start(g)
        ripe = sync(g, lambda f: f.plots[bed].amount > 0)
        assert farm(g, 1).id == 200 and farm(g, 2).action == PULL
        assert not g.checkpoint()['story']['farm']['reaped']
        g.shot(2)
        key(g, 2, 'E')
        sync(g, lambda f: f.plots[bed].plants == 0)
        final = g.checkpoint()
        assert inventory(final, 2, 'Wheat') == inventory(prior, 2, 'Wheat') + ripe.plots[bed].amount
        assert final['story']['farm']['people'][1]['best'][WHEAT-1] == ripe.plots[bed].grams
        g.stop()
        start(g)
        sync(g, lambda f: f.plots[bed].plants == 0)
        assert inventory(g.checkpoint(), 2, 'Wheat') == inventory(final, 2, 'Wheat')
        print('PASS guest cut wheat, sowed four seeds, watered, reaped, set a record and rejoined')
        print('PASS public cuts regrew on the next farm day for all four players')
    finally:
        g.stop()
    g.inspect()


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--world', action='append', type=Path, required=True)
    parser.add_argument('--render', type=int, choices=(0, 1, 2), default=0)
    args = parser.parse_args()
    if len(args.world) != 4:
        parser.error('supply four independent test_solo --visits worlds')
    check(args.world, args.render)
