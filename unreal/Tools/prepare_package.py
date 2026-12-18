"""Add the same one-click local helpers to an archived Windows build."""
from pathlib import Path
import shutil
import sys

def prepare(folder):
    village = folder / 'Village'
    development = (village/'Binaries/Win64/Village.exe').is_file()
    shipping = (village/'Binaries/Win64/Village-Win64-Shipping.exe').is_file()
    if not (folder/'Village.exe').is_file() or development == shipping:
        raise SystemExit('Select the archived Windows folder containing Village.exe')
    tools = Path(__file__).resolve().parent
    world = village/'World'
    world.mkdir(exist_ok=True)
    if not (world/'clearing.json').exists():
        shutil.copyfile(tools.parent/'World/clearing.json', world/'clearing.json')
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
    prepare(Path(sys.argv[1]))
