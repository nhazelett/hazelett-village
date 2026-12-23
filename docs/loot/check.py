"""Check docs/loot/loot.json against the rules in docs/loot.md. Exits 1 on a problem."""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).parent
KINDS = {'plain_goods': 'village_stock', 'foe_goods': 'pouch', 'animal_special': 'satchel', 'plushie': 'decor',
         'living': 'satchel', 'weapon': 'satchel', 'pattern': 'journal', 'rune': 'satchel', 'charm': 'satchel',
         'red_box': 'satchel'}
USES = ('strength', 'home', 'village')


def problems(data):
    seen = {}
    for item in data['items']:
        name = item['id']
        if name in seen:
            yield f'{name}: id used twice'
        seen[name] = item
        if not re.fullmatch(r'[a-z][a-z0-9_]{2,47}', name):
            yield f'{name}: not a stable id'
        if item['goes_to'] != KINDS.get(item['kind']):
            yield f"{name}: {item['kind']} does not go to {item['goes_to']}"
        if item['status'] not in ('in_game', 'designed', 'proposed'):
            yield f'{name}: unknown status'
        uses = sum(bool(item.get(u)) for u in USES)
        if item['kind'] == 'foe_goods' and uses < 3:
            yield f'{name}: creature goods need a use for strength, home and village'
        if item['kind'] == 'animal_special' and not item['home']:
            yield f'{name}: animal specials need a home use'
        if not uses and not item.get('does'):
            yield f'{name}: has no use, so it is junk'
    for table in data['drops']:
        who = table['creature']
        if not any(seen.get(i, {}).get('kind') == 'foe_goods' for i, _ in table['always']):
            yield f'{who}: no signature drop every time'
        for item, _ in table['always']:
            if item not in seen:
                yield f'{who}: unknown item {item}'
        for roll in table['sometimes'] + table['rare']:
            if roll['item'] not in seen:
                yield f"{who}: unknown item {roll['item']}"
            if not 0 < roll['chance'] < 1 or not roll['sure_by'] * roll['chance'] >= 1:
                yield f"{who}: {roll['item']} needs a chance and a sensible sure_by"
    deck = [card['id'] for card in data['red_box']['deck']]
    if len(set(deck)) != len(deck):
        yield 'red box deck: the same item twice'


if __name__ == '__main__':
    found = list(problems(json.loads((ROOT / 'loot.json').read_text(encoding='utf-8'))))
    print('\n'.join(found) or 'loot.json follows the rules')
    sys.exit(bool(found))
