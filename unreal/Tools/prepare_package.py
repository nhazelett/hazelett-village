"""Add the same one-click local helpers to an archived Windows build."""
import argparse
import json
from pathlib import Path
import re
import shutil


def opening_cues(source):
    """Read both ends of each cue from the in-game dialogue table."""
    pattern = r'\{([\d.]+),([\d.]+),ESpeaker::(\w+)\}'
    lines = re.findall(pattern, source.read_text(encoding='utf-8-sig'))
    if len(lines)!=41:
        raise ValueError('Check the opening cues before packaging')
    return [(float(start), float(end), speaker) for start, end, speaker in lines]


# Matches Homecoming.h. Identify only the complete retired export, even if
# resaved with different line endings or time labels. Never log the text.
RETIRED = 0x73db5bc3
WORKSHOP = '2026122200'


def captions(data):
    if len(data)>32768:
        raise ValueError('Homecoming is too large')
    encoding = 'utf-16' if data.startswith((b'\xff\xfe', b'\xfe\xff')) else 'utf-8-sig'
    rows = []
    for row in data.decode(encoding).splitlines():
        row = row.strip()
        if not row or row.startswith('#'):
            continue
        number = len(rows)+1
        words = row.partition('|')[2].strip()
        if not row.startswith(f'{number:02d} ') or not words or len(words.encode('utf-16-le'))>224 or \
                '|' in words or any(ord(c)<32 for c in words):
            raise ValueError(f'Check Homecoming line {number}')
        rows.append(words)
    if len(rows)!=41:
        raise ValueError('Homecoming needs exactly 41 rows')
    return rows


def fingerprint(data):
    value = 2166136261
    for char in ''.join(row+'\n' for row in captions(data)).encode('utf-8'):
        value = ((value ^ char)*16777619) & 0xffffffff
    return value


def install_script(village, project, homecoming=None):
    """Keep a host edit, replace the retired export and install a validated backup."""
    script = village/'Homecoming.txt'
    recovery = village/'World/Homecoming.recovery'
    source = Path(homecoming) if homecoming else project/'Homecoming.txt'
    def read(path):
        if not path.is_file():
            return None
        try:
            return fingerprint(path.read_bytes())
        except ValueError:
            return None

    existing = read(script)
    if homecoming and read(source) in (None, RETIRED):
        raise ValueError('Give --homecoming a complete, current 41-line script')
    # A draft edited directly in this build belongs to the host. A broken
    # working copy is also theirs; leave it alone and refresh recovery only.
    for path in (script, source, recovery, project/'Content/Firelight/Tracks/Homecoming.txt'):
        if read(path) not in (None, RETIRED):
            data = path.read_bytes()
            break
    else:
        raise ValueError('Missing current script. Restore Homecoming.txt or pass --homecoming <file>')
    recovery.parent.mkdir(exist_ok=True)
    for dest in (recovery, script):
        if dest==script and script.exists() and existing!=RETIRED:
            continue
        tmp = dest.with_suffix(dest.suffix+'.new')
        tmp.write_bytes(data)
        tmp.replace(dest)
    print('Prepared 41 Homecoming captions and recovery copy')


def prepare(folder, homecoming=None):
    village = folder / 'Village'
    development = (village/'Binaries/Win64/Village.exe').is_file()
    shipping = (village/'Binaries/Win64/Village-Win64-Shipping.exe').is_file()
    if not (folder/'Village.exe').is_file() or development == shipping:
        raise SystemExit('Select the archived Windows folder containing Village.exe')
    tools = Path(__file__).resolve().parent
    install_script(village, tools.parent, homecoming)
    (folder/'Open-Reports.cmd').write_text(
        '@echo off\nset "reports=%LOCALAPPDATA%\\Hazelett Village\\Reports"\n'
        'if not exist "%reports%" mkdir "%reports%"\n'
        'if exist "%reports%" start "" explorer.exe "%reports%"\n', encoding='ascii')
    world = village/'World'
    world.mkdir(exist_ok=True)
    if not (world/'clearing.json').exists():
        shutil.copyfile(tools.parent/'World/clearing.json', world/'clearing.json')
    shutil.copyfile(tools.parent/'World/skills.json', world/'skills.json')
    shutil.copyfile(tools.parent/'World/village.json', world/'village.json')
    shutil.copyfile(tools.parent/'World/forge.json', world/'forge.json')
    shutil.copyfile(tools.parent/'World/cooking.json', world/'cooking.json')
    shutil.copyfile(tools.parent/'World/farm.json', world/'farm.json')
    shutil.copyfile(tools.parent/'World/hunt.json', world/'hunt.json')
    shutil.copyfile(tools.parent/'World/building.json', world/'building.json')
    shutil.copyfile(tools.parent/'World/items.json', world/'items.json')
    shutil.copyfile(tools.parent/'World/drops.json', world/'drops.json')
    shutil.copyfile(tools.parent/'World/projects.json', world/'projects.json')
    (world/'story').mkdir(exist_ok=True)
    for day in sorted((tools.parent/'World/story').glob('day-*.json')):
        shutil.copyfile(day, world/'story'/day.name)
    if development:
        (folder/'Try-My-Valley.cmd').write_text(
            '@echo off\ncd /d "%~dp0"\n'
            'start "" "Village\\Binaries\\Win64\\Village.exe" -game -windowed -ResX=1280 -ResY=720 '
            '-NoSteam -NoMessaging -MULTIHOME=127.0.0.1 -port=17968 '
            '-CampTest=2026122198 -ProfileProof -JoinProof -ValleyFrom=Story\n', encoding='ascii')
        (folder/'Try-Valley.cmd').write_text(
            '@echo off\ncd /d "%~dp0"\n'
            'set "village="\n'
            'if exist "Village\\Saved\\Tests\\2026122196\\Worlds\\camper-willow\\world.json" '
            'set "village=/Engine/Maps/Entry?Slot=1?Camper=Willow"\n'
            'start "" "Village\\Binaries\\Win64\\Village.exe" %village% -game '
            '-NoSteam -NoMessaging -windowed -ResX=1280 -ResY=720 -MULTIHOME=127.0.0.1 '
            '-CampTest=2026122196 -ProfileProof -JoinProof\n', encoding='ascii')
        (folder/'Try-Visits.cmd').write_text(
            '@echo off\ncd /d "%~dp0"\npython -B "%~dp0Village\\Tools\\play.py" 2 --visit-preview\n'
            'if errorlevel 1 pause\n', encoding='ascii')
        (folder/'Try-Story.cmd').write_text(
            '@echo off\ncd /d "%~dp0"\nstart "" "Village\\Binaries\\Win64\\Village.exe" '
            '"/Engine/Maps/Entry?Slot=1" -game -NoSteam -NoMessaging -windowed -ResX=1280 -ResY=720 '
            '-CampTest=2026122090 -StoryDay=90\n', encoding='ascii')
        (folder/'Try-Building.cmd').write_text(
            '@echo off\ncd /d "%~dp0"\nset "chapter=-StoryDay=94"\n'
            'if exist "Village\\Saved\\Tests\\2026122094\\world.json" set "chapter="\n'
            'start "" "Village\\Binaries\\Win64\\Village.exe" "/Engine/Maps/Entry?Slot=1" -game '
            '-NoSteam -NoMessaging -windowed -ResX=1280 -ResY=720 -CampTest=2026122094 %chapter%\n', encoding='ascii')
        (folder/'Review-Homecoming.cmd').write_text(
            '@echo off\ncd /d "%~dp0"\nstart "" "Village\\Binaries\\Win64\\Village.exe" '
            '"/Engine/Maps/Entry?Slot=1" -game -NoSteam -NoMessaging -windowed -ResX=1280 -ResY=720 '
            '-CampTest=2026122099 -MenuOpening\n', encoding='ascii')
        for day, name in ((1, 'Village'), (3, 'Forge'), (4, 'Whisperwood'), (5, 'Farming'), (6, 'Cooking')):
            run = f'20261220{day:02d}'
            (folder/f'Try-{name}.cmd').write_text(
                f'@echo off\ncd /d "%~dp0"\nset "chapter=-StoryDay={day}"\n'
                f'if exist "Village\\Saved\\Tests\\{run}\\world.json" set "chapter="\n'
                'start "" "Village\\Binaries\\Win64\\Village.exe" "/Engine/Maps/Entry?Slot=1" -game '
                f'-NoSteam -NoMessaging -windowed -ResX=1280 -ResY=720 -CampTest={run} %chapter%\n', encoding='ascii')
    (village/'Tools').mkdir(exist_ok=True)
    for name in ('play.py', 'session_logs.py'):
        shutil.copyfile(tools/name, village/'Tools'/name)
    for name in ('Play-2-Local', 'Play-4-Local', 'Join-Local', 'Open-Logs'):
        source = (tools.parent/(name+'.cmd')).read_text()
        (folder/(name+'.cmd')).write_text(source.replace('%~dp0', '%~dp0Village'), encoding='ascii')
    flags = ' -NoSteam -NoMessaging -UserDir="%~dp0Village"' if shipping else ''
    (folder/'Play-Campfire.cmd').write_text(
        '@echo off\ncd /d "%~dp0"\nstart "" "Village.exe" -windowed -ResX=1280 -ResY=720 -MULTIHOME=127.0.0.1' + flags + '\n',
        encoding='ascii')
    print('Prepared menu and local multiplayer launchers')

def workshop(folder, source):
    """Add a launcher that opens straight into building, on a copy of a finished village."""
    kit = json.loads((folder/'Village/World/building.json').read_bytes())
    world = json.loads(source.read_bytes())
    player = world['players']['local-1']
    player.update(area='village', position=[-84, .93, -12], yaw=0)
    player.setdefault('skills', {})['building'] = dict(level=max(p['level'] for p in kit['patterns']), xp=0)
    world['gathering']['stockpile'].update(wood=20000, stone=20000)
    world.pop('building', None)
    save = folder/'Village/Saved/Tests'/WORKSHOP/'world.json'
    save.parent.mkdir(parents=True, exist_ok=True)
    try:
        # Whatever has been built in this copy since stays there.
        with save.open('x') as file:
            json.dump(world, file)
    except FileExistsError:
        print('Kept the building world already in this package')
    (folder/'Build-Outside.cmd').write_text(
        '@echo off\ncd /d "%~dp0"\nstart "" "Village\\Binaries\\Win64\\Village.exe" "/Engine/Maps/Entry?Slot=1" -game '
        f'-NoSteam -NoMessaging -windowed -ResX=1280 -ResY=720 -CampTest={WORKSHOP}\n', encoding='ascii')
    print('Prepared Build-Outside.cmd')

if __name__=='__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('folder', type=Path)
    parser.add_argument('--homecoming', type=Path, help='Use a prior local draft for a new package')
    parser.add_argument('--workshop', type=Path, help="A finished village's world.json, copied for Build-Outside.cmd")
    args = parser.parse_args()
    prepare(args.folder, args.homecoming)
    if args.workshop:
        workshop(args.folder, args.workshop)
