"""Guard the C++ port against drift in the equivalent Godot settings."""
import json
import re
import sys
from pathlib import Path

PROJECT = Path(__file__).resolve().parents[1]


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


if __name__ == '__main__':
    check(Path(sys.argv[1]) if len(sys.argv)>1 else PROJECT.parent/'game')
