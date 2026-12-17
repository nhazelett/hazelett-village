"""Collect only the latest Campfire session logs. Never share automatically."""
import os
from datetime import datetime
from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED

ROOT = Path(__file__).resolve().parents[1] / 'Saved'


def collect():
    logs = ROOT / 'Logs'
    sessions = [p for p in logs.iterdir() if p.is_dir() and p.name.isdecimal()
                and any(p.glob('instance-*.log'))]
    if not sessions:
        raise SystemExit('No local Campfire session recorded yet.')
    session = max(sessions, key=lambda p: max(log.stat().st_mtime_ns for log in p.glob('instance-*.log')))
    files = list(session.glob('instance-*.log'))
    tag = session / 'world.txt'
    world = tag.read_text(encoding='ascii') if tag.exists() else ''
    if world == 'campfire' or world.isdecimal():
        folder = ROOT/'Worlds/campfire' if world=='campfire' else ROOT/'Tests'/world
        events = folder/'events.jsonl'
        if events.exists():
            files.append(events)
    path = session / (datetime.now().strftime('Campfire-%Y%m%d-%H%M%S-%f') + '.zip')
    with ZipFile(path,'x',ZIP_DEFLATED) as target:
        for file in files:
            target.write(file,file.name)
    with ZipFile(path,'r') as target:
        if target.testzip() is not None:
            raise RuntimeError('Could not verify log archive')
    print(path)
    os.startfile(session)


if __name__ == '__main__':
    collect()
