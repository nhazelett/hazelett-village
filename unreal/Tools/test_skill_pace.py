"""Estimate solo at-tier work, including travel, from the same tables as the host."""
import json
import math
from pathlib import Path

TABLE = Path(__file__).resolve().parents[1] / 'World' / 'skills.json'


def check():
    data = json.loads(TABLE.read_bytes())
    xp, pace = data['xp'], data['pace']
    ids = {s['id'] for s in data['skills']}
    assert len(ids) == len(data['skills']) == 12 and data['format'] == 1
    gates = set()
    jobs = 0
    for skill in data['skills']:
        rows = skill['unlocks']
        levels = [r['level'] for r in rows]
        assert sorted(set(levels)) == levels
        if skill['group'] == 'job':
            assert levels == [1, 5, 10, 15, 20, 25, 30]
            jobs += 1
        for r in rows:
            assert r['id'] and r['id'] not in gates and r['name']
            gates.add(r['id'])
            for key in r.get('opens', ()):
                assert key and key not in gates
                gates.add(key)
            assert '{item}' in data['teachers'][skill['owner']]['line']
    sword = next(s for s in data['skills'] if s['id'] == 'sword')['unlocks'][0]
    # Nick, Dec 23: every sword move is there from the first swing.
    assert sword['level'] == 1 and {'fourth_cut', 'shield_counter', 'leap', 'finisher', 'flourish'} <= set(sword['opens'])
    assert data['sword_power']['per_level'] > 0
    clearing = json.loads(TABLE.with_name('clearing.json').read_bytes())
    assert all(o['requires'] in gates for o in clearing['objects'] if 'requires' in o)
    assert jobs == 7 and 'fence' in gates
    print(f'PASS {jobs} job tables through 30, {len(gates)} unique unlocks, teacher and resource links')
    starts = pace['tier_starts']
    assert starts[0] == 1 and sorted(set(starts)) == starts
    actions = dict(data['actions'], normal={'seconds': pace['normal_seconds'], 'units': 1})
    assert set(actions) >= {'tree_felled', 'rock_mined', 'sword_hit', 'sword_parried', 'perfect_dodge'}
    for name, row in actions.items():
        if name != 'normal':
            assert row['skill'] in ids
        times = []
        for level in range(1, 301):
            tier = sum(start <= level for start in starts)
            need = min(xp['first'] + xp['step'] * (level - 1), xp['maximum'])
            gain = row['units'] * xp['normal'] * (1 + xp['tier_gain'] * (tier - 1))
            duration = math.ceil(need / gain) * row['seconds']
            assert 60 <= duration <= 900, (name, level, tier, duration)
            times.append(duration)
        print(f'PASS {name} levels 1-300, {min(times)}-{max(times)} s at tier')
    assert math.ceil(xp['first'] / (xp['normal'] * actions['tree_felled']['units'])) == 3


if __name__ == '__main__':
    check()
