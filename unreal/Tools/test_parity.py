"""Guard the C++ port against drift in the equivalent Godot settings."""
import json
import re
import sys
from pathlib import Path

PROJECT = Path(__file__).resolve().parents[1]


def check_sword(game):
    rules = (PROJECT/'Source/Village/BladeRules.h').read_text()
    data = game/'world/data'
    moves = json.loads((data/'moveset.json').read_text())
    critters = json.loads((data/'critters.json').read_text())
    feel = json.loads((data/'feel.json').read_text())
    combos = {c['name']: c for c in json.loads((data/'combos.json').read_text())['combos']}
    numbers = dict(re.findall(r'\b(\w+)=([.\d]+)(?=[,;])', rules))
    thorn = critters['species']['thornling']
    expected = dict(Health=feel['health']['max'], Strength=feel['stamina']['max'],
                    BlockCost=feel['stamina']['blocked_hit'], Refill=feel['stamina']['refill_per_second'],
                    RefillDelay=feel['stamina']['rest_seconds'], HelpTime=feel['health']['help_seconds'],
                    HelpReach=100*feel['health']['help_reach'], RespawnTime=feel['health']['respawn_seconds'],
                    Hold=moves['hold_seconds'], Buffer=moves['combat_flow']['buffer'], Parry=moves['parry_seconds'],
                    Counter=moves['counter_seconds'], Stagger=moves['parry_stagger'], ThornHealth=thorn['health'],
                    LightCancel=moves['combat_flow']['light_cancel'], HeavyCancel=moves['combat_flow']['heavy_cancel'],
                    LightStop=moves['hitstop']['light'], HeavyStop=moves['hitstop']['heavy'],
                    ParryStop=moves['hitstop']['parry'],
                    Notice=100*thorn['notice'], Reset=critters['whisperwood']['empty_reset_seconds'],
                    Regrow=critters['whisperwood']['respawn_seconds'][0])
    for name, value in expected.items():
        assert float(numbers[name]) == value, (name, value)
    cuts = dict(re.findall(r'\{"([a-z_0-9]+)",([.\d, -]+)\}', rules))
    names = moves['lights']+[moves['slots'][k] for k in
                              ('pause','heavy','dash','leap','riposte','dodge_counter')]
    ids = ['light_1','light_2','light_3','light_4','pause_thrust','heavy','dash_cut',
           'spinning_leap','riposte','dodge_counter']
    for key, name in zip(ids, names, strict=True):
        move = moves['moves'][name]
        beats = combos[name]['beats']
        values = [move['damage'], 100*move['reach'], move['arc'], feel['stamina'].get(move['stamina'], 0),
                  move.get('targets', 2), beats[-1]['at']+combos[name]['recover'], 100*beats[-1]['pose']['forward'],
                  *(b['at'] for b in beats if b['hit'])]
        actual = list(map(float, cuts[key].split(',')))
        assert all(abs(a-b)<1e-6 for a,b in zip(actual, values, strict=True)), (name, actual, values)
    for name in ('Lunge','Spin'):
        attack = critters['attacks']['thornling_'+name.lower()]
        values = [attack[k] for k in ('windup', 'active', 'impact', 'recovery')]
        values += [100*attack['reach'], 100*attack.get('lunge',0), attack['damage']]
        line = re.search(r'constexpr Strike '+name+r'\{(.*?)\}', rules)[1]
        actual = list(map(float, line.split(',')))
        assert all(abs(a-b)<1e-6 for a,b in zip(actual, values, strict=True)), (name, actual, values)
    assert 'constexpr Move OriginalCuts[]=' in rules
    assert [float(numbers[k]) for k in ('GroundBPM','AirBPM','OpeningContact')] == [146.,187.5,.066]
    print('PASS ten original sword moves and beats, vitals, parry, counters and both Thornling attacks')
    print('PASS Unreal sword rhythm targets 146 and 187.5 BPM, first contact at 66 ms')


def check(game):
    header = (PROJECT/'Source/Village/CampRules.h').read_text()
    movement = (game/'world/movement.gd').read_text()
    palette = json.loads((game/'network/player_colors.json').read_text())
    feel = json.loads((game/'world/data/feel.json').read_text())['move']
    radius = float(re.search(r'var x := ([\d.]+) \* sin\(angle\)', movement)[1])
    expected = {'Capacity': len(palette), 'RadiusCm':100*radius, 'WalkCm':100*feel['jog_speed'],
                'SprintCm':100*feel['sprint_speed']}
    for source, target in [('JUMP','JumpCm'),('GRAVITY','GravityCm')]:
        expected[target] = 100 * float(re.search(r'const '+source+r' := ([\d.]+)', movement)[1])
    for key,value in expected.items():
        actual = float(re.search(r'constexpr (?:double|int) '+key+r' = ([\d.]+)',header)[1])
        if abs(actual-value)>1.e-6:
            raise AssertionError(f'{key} changed')
    if re.findall(r'L"(#[0-9a-fA-F]{6})"',header) != palette:
        raise AssertionError('Local player colors changed')
    print('PASS palette, cap, spawn radius, movement, jump and gravity')
    check_sword(game)


if __name__ == '__main__':
    check(Path(sys.argv[1]) if len(sys.argv)>1 else PROJECT.parent/'game')
