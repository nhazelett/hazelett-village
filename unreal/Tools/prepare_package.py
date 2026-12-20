"""Add the same one-click local helpers to an archived Windows build."""
import argparse
from pathlib import Path
import re
import shutil


def opening_cues(source):
    """Read both ends of each cue from the in-game dialogue table."""
    pattern = r'\{([\d.]+),([\d.]+),ESpeaker::(\w+),TEXT\("(.*?)"\)\}'
    lines = re.findall(pattern, source.read_text(encoding='utf-8-sig'))
    if len(lines)!=41:
        raise ValueError('Check the opening lines before packaging')
    return [(float(start), float(end), speaker, text) for start, end, speaker, text in lines]


def opening_lines(source):
    """Export an editable copy from the actual timed captions."""
    lines = opening_cues(source)
    rows = [
        '# HAZELETT VILLAGE     Homecoming',
        '#',
        '# Replace the words after the | on any numbered line. Keep the 41 numbers in order.',
        '# Leave each line on one row. Times and speakers are a guide for your edits.',
        '# Save, then press R as host when you are back at camp to see the new version.',
        '# Each caption has room for 112 characters. Short lines are easiest to read.',
        '# Type [pause] to leave a shot silent, as on line 29. Replace it when ready.',
        '# A missing or empty row makes the game use the original script.',
    ]
    headings = {1:'Arrival and the duet', 15:'Morning at the wagon',
                18:'The mayor meets the family', 31:'A place of your own'}
    for index, (start, _, speaker, text) in enumerate(lines,1):
        if index in headings:
            rows.extend(['', '# '+headings[index]])
        if not text or len(text)>112 or '|' in text or '\\' in text:
            raise ValueError(f'Check opening line {index}')
        minutes,seconds = divmod(int(start),60)
        name = {'Barnaby':'Mayor Hale','Music':'Musicians'}.get(speaker,speaker)
        rows.append(f'{index:02d}  {minutes}:{seconds:02d}  {name:11s} | {text}')
    return '\n'.join(rows)+'\n'


def prepare(folder, homecoming=None):
    village = folder / 'Village'
    development = (village/'Binaries/Win64/Village.exe').is_file()
    shipping = (village/'Binaries/Win64/Village-Win64-Shipping.exe').is_file()
    if not (folder/'Village.exe').is_file() or development == shipping:
        raise SystemExit('Select the archived Windows folder containing Village.exe')
    tools = Path(__file__).resolve().parent
    script = village/'Homecoming.txt'
    if not script.exists() and homecoming is not None:
        # Keep the exact bytes, including encoding, punctuation and line endings.
        draft = Path(homecoming).read_bytes()
        with script.open('xb') as out:
            out.write(draft)
    elif not script.exists():
        text = opening_lines(tools.parent/'Source/Village/CampDialogue.cpp')
        with script.open('x', encoding='utf-8-sig', newline='\r\n') as out:
            out.write(text)
    world = village/'World'
    world.mkdir(exist_ok=True)
    if not (world/'clearing.json').exists():
        shutil.copyfile(tools.parent/'World/clearing.json', world/'clearing.json')
    shutil.copyfile(tools.parent/'World/skills.json', world/'skills.json')
    shutil.copyfile(tools.parent/'World/village.json', world/'village.json')
    (world/'story').mkdir(exist_ok=True)
    for day in sorted((tools.parent/'World/story').glob('day-*.json')):
        shutil.copyfile(day, world/'story'/day.name)
    if development:
        (folder/'Try-Story.cmd').write_text(
            '@echo off\ncd /d "%~dp0"\nstart "" "Village\\Binaries\\Win64\\Village.exe" '
            '"/Engine/Maps/Entry?Slot=1" -game -NoSteam -NoMessaging -windowed -ResX=1280 -ResY=720 '
            '-CampTest=2026122090 -StoryDay=90\n', encoding='ascii')
        (folder/'Try-Building.cmd').write_text(
            '@echo off\ncd /d "%~dp0"\nset "chapter=-StoryDay=94"\n'
            'if exist "Village\\Saved\\Tests\\2026122094\\world.json" set "chapter="\n'
            'start "" "Village\\Binaries\\Win64\\Village.exe" "/Engine/Maps/Entry?Slot=1" -game '
            '-NoSteam -NoMessaging -windowed -ResX=1280 -ResY=720 -CampTest=2026122094 %chapter%\n', encoding='ascii')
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

if __name__=='__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('folder', type=Path)
    parser.add_argument('--homecoming', type=Path, help='Use a prior local draft for a new package')
    args = parser.parse_args()
    prepare(args.folder, args.homecoming)
