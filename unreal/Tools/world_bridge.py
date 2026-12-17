"""Read Godot saves without changing them. Never auto-load legacy data into Campfire."""
from pathlib import Path
import argparse
import copy
import hashlib
import io
import json
import math
import zipfile


def require(condition, message):
    if not condition:
        raise ValueError(message)


def unique(pairs):
    doc = dict(pairs)
    require(len(pairs) == len(doc), 'Duplicate JSON key')
    return doc


def decode(raw):
    def invalid(n):
        raise ValueError('Nonfinite number')
    return json.loads(raw, object_pairs_hook=unique, parse_constant=invalid)


def coord(position):
    require(isinstance(position, list) and len(position) == 3, 'Expected three coordinates')
    require(all(type(v) in (float, int) and math.isfinite(v) for v in position), 'Bad coordinate')
    x, y, z = position
    return [-100*z, 100*x, 100*y]


def convert(raw):
    data = decode(raw)
    require(isinstance(data, dict) and data.get('world') == 'hazelett', 'Wrong world')
    version = data.get('schema_version')
    require(version in (18, 19), 'Unsupported schema, leave the original intact')
    for layer in ('players', 'missions', 'gathering', 'combat', 'object_changes', 'terrain_pins', 'critters'):
        require(isinstance(data.get(layer), dict), 'Missing or invalid layer ' + layer)
    upgraded = copy.deepcopy(data)
    town = upgraded['missions'].get('town')
    if version == 18 and isinstance(town, dict):
        town.setdefault('story_gates', False)
    upgraded['schema_version'] = 19
    poses = {}
    for key, p in data['players'].items():
        require(isinstance(p, dict) and type(p.get('slot')) in (int, float)
                and p['slot'] in range(1, 9), 'Bad player slot')
        require(isinstance(p.get('name'), str) and isinstance(p.get('color'), str)
                and isinstance(p.get('gear'), dict), 'Bad player data')
        yaw = p.get('yaw')
        require(type(yaw) in (float, int) and math.isfinite(yaw), 'Bad yaw')
        poses[key] = dict(location_cm=coord(p.get('position')), yaw_deg=-math.degrees(yaw))
    return dict(source_schema=version, world_v19=upgraded, unreal_poses=poses)


def preview(world, events):
    output = convert(world)
    keys = {'v','ts','game_day','actor','verb','target','pos','details'}
    count = 0
    for line in events.splitlines():
        event = decode(line)
        require(isinstance(event, dict) and keys <= event.keys() and event['v'] == 1,
                'Invalid or unsupported event at line ' + str(count + 1))
        count += 1
    entries = {'original/world.json': world, 'original/events.jsonl': events,
               'bridge.json': json.dumps(output, ensure_ascii=False, allow_nan=False).encode()}
    metadata = {name: hashlib.sha256(raw).hexdigest() for name, raw in entries.items()}
    buffer = io.BytesIO()
    with zipfile.ZipFile(buffer, 'w', zipfile.ZIP_DEFLATED) as archive:
        for name, raw in entries.items():
            archive.writestr(name, raw)
        archive.writestr('hashes.json', json.dumps(metadata))
    with zipfile.ZipFile(buffer) as saved:
        require(saved.testzip() is None, 'Archive checksum failed')
        for name, raw in entries.items():
            require(saved.read(name) == raw, 'Round trip failed')
        require(decode(saved.read('bridge.json')) == output, 'Data changed in transit')
    return buffer.getvalue(), output, count


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('world_folder', type=Path)
    parser.add_argument('--archive', type=Path, help='Create a new, private archive outside the source folder')
    args = parser.parse_args()
    base = args.world_folder.resolve(strict=True)
    world = base / 'world.json'
    events = base / 'events.jsonl'
    a, b = world.read_bytes(), events.read_bytes()
    raw, result, count = preview(a, b)
    require(a == world.read_bytes() and b == events.read_bytes(), 'World changed, retry with game closed')
    if args.archive:
        dest = args.archive.resolve()
        require(dest.suffix == '.zip' and not dest.is_relative_to(base), 'Use a new ZIP outside the original world')
        with dest.open('xb') as handle:
            handle.write(raw)
    print('Verified in memory: schema', result['source_schema'], 'players', len(result['unreal_poses']),
          'events', count, 'byte-identical original save and history')


if __name__ == '__main__':
    main()
