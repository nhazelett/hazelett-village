"""Private inventory. Only fingerprints and resource paths go into the local report."""
import argparse
import collections
import hashlib
import json
from pathlib import Path
import struct


def inspect_model(path):
    with path.open('rb') as handle:
        magic, version, size, chunk, kind = struct.unpack('<4sIIII', handle.read(20))
        if magic != b'glTF' or version != 2 or size != path.stat().st_size or kind != 0x4E4F534A:
            raise ValueError('Invalid GLB header')
        meta = json.loads(handle.read(chunk))
    return {k: len(meta.get(k, [])) for k in ('meshes','animations','skins','materials')}


def inspect_game(game):
    records = []
    for p in sorted(game.rglob('*')):
        rel = p.relative_to(game)
        if not p.is_file() or set(rel.parts) & {'.godot','.git','addons','tests'}:
            continue
        if p.suffix in ('.uid','.import'):
            continue
        with p.open('rb') as stream:
            h = hashlib.file_digest(stream, 'sha256').hexdigest()
        record = dict(path=rel.as_posix(), sha256=h, size=p.stat().st_size)
        if p.suffix == '.glb':
            try:
                record.update(inspect_model(p))
            except (ValueError,struct.error) as exc:
                record['issue'] = str(exc)
        elif p.suffix == '.json':
            try:
                json.loads(p.read_bytes())
            except ValueError as exc:
                record['issue'] = str(exc)
        records.append(record)
    return records


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('game', type=Path)
    arg = parser.parse_args()
    if not (arg.game / 'project.godot').is_file():
        parser.error('Supply the game folder containing project.godot')
    items = inspect_game(arg.game)
    report = Path(__file__).resolve().parents[1] / 'Local/asset-inventory.json'
    report.parent.mkdir(parents=True, exist_ok=True)
    report.write_text(json.dumps(items,indent=2),encoding='utf-8')
    print('Source files',len(items),'bytes',sum(row['size'] for row in items))
    print(dict(collections.Counter(Path(row['path']).suffix for row in items)))
    print('Models with skins',sum(bool(row.get('skins')) for row in items),
          'animation tracks (glTF animations)',sum(row.get('animations',0) for row in items))
    print('JSON or model header issues',sum('issue' in row for row in items))
