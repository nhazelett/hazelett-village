"""Check all story pages before opening a camp. No engine or private art needed."""
import argparse
from copy import deepcopy
import json
from pathlib import Path
import re

STORY = Path(__file__).resolve().parents[1]/'World/story'
KINDS = set('go talk gather deliver use do make together study defeat choose place'.split())


def require(condition, why):
    if not condition:
        raise ValueError(why)


def identifier(value):
    return isinstance(value, str) and re.fullmatch('[a-z][a-z_0-9]*', value)


def validate(data, filename, keys):
    day = data['day']
    require(data['format'] == 1 and type(day) is int and 1 <= day <= 99 and filename==f'day-{day:02}.json', 'day number')
    require(0 < data['fade_seconds'] <= 30, 'fade length')
    for key in ('hint', 'entrance', 'night'):
        require(isinstance(data[key],str) and data[key].strip(), key)
    places = data['targets']
    for key, place in places.items():
        require(identifier(key), key)
        require(len(place['at_cm'])==3 and all(isinstance(x,(int,float)) and abs(x)<100000 for x in place['at_cm']), key)
        require(0 < place['radius_cm'] <= 3000, key)
    require(data['bed'] in places, 'no bed')
    missions = data['missions']
    require(missions and [i for i,m in enumerate(missions) if m.get('last')] == [len(missions)-1],
            'mark the last mission once, at the end')
    kinds = set()
    each = False
    for mission in missions:
        mid = mission['id']
        require(identifier(mid) and mid not in keys, f'duplicate or invalid mission {mid}')
        keys.add(mid)
        require(mission['name'] and mission['giver'] and mission['opens'] and mission['steps'], mid)
        for step in mission['steps']:
            key, kind = step['id'],step['type']
            require(identifier(key) and key not in keys, f'duplicate or invalid step {key}')
            keys.add(key)
            require(kind in KINDS, f'unknown step {kind}')
            kinds.add(kind)
            require(step.get('target') in places, f'missing target for {key}')
            require(step['scope'] in ('each','shared') and step['text'], key)
            each |= step['scope']=='each'
            for field,minimum in (('amount',1), ('per_player',0)):
                amount = step.get(field,minimum)
                require(type(amount) is int and minimum <= amount <= 10, f'{key} {field}')
            if kind in ('gather','deliver'):
                require(identifier(step['material']), key)
            if kind == 'together':
                require(step['scope']=='shared' and 0 < step['seconds'] <= 60, key)
            if kind == 'study':
                require(step['seconds']>0 and step['quiet_cm_s']>0, key)
            if kind == 'choose':
                require(2 <= len(set(step['options']))==len(step['options']) <= 4 and all(step['options']), key)
            else:
                require('options' not in step, key)
    require(each, 'one personal step per day')
    return kinds


def negative(data):
    for problem in ('type','target','last'):
        bad = deepcopy(data)
        if problem == 'last':
            del bad['missions'][-1]['last']
        else:
            bad['missions'][0]['steps'][0][problem]='unknown'
        try:
            validate(bad,'day-90.json',set())
        except ValueError as exc:
            require(problem in str(exc) or problem=='type' and 'unknown step' in str(exc), str(exc))
        else:
            raise AssertionError(problem)
    print('PASS rejects unknown step types, missing targets and a missing final mission')


def check(folder=STORY):
    files = sorted(folder.glob('day-*.json'))
    require(files, 'no day files')
    keys = set()
    for path in files:
        try:
            data = json.loads(path.read_bytes())
            kinds = validate(data,path.name,keys)
            if data['day']==90:
                require(data.get('test_only') and kinds==KINDS and len(data['missions'])==3, 'practice coverage')
                negative(data)
        except (KeyError, AttributeError, ValueError, TypeError) as exc:
            raise SystemExit(f'{path.name} - {exc}') from exc
        print(f"PASS {path.name} - {len(data['missions'])} missions, {len(kinds)} step types")


if __name__=='__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('folder',nargs='?',type=Path,default=STORY)
    check(parser.parse_args().folder)
