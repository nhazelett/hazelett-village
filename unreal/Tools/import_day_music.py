"""Import the village daytime songs and the title theme into the local Firelight pack.

Run as an Unreal Python commandlet with ffmpeg on PATH. It reads the approved
recordings in game/audio/music (see its README) and creates each missing
/Game/Firelight/Land/Day* sound once. Existing assets are only checked.
Songs not in the checkout are skipped; the game plays whatever is present.
"""
from pathlib import Path
import subprocess
import tempfile

import unreal as ue

# Asset name, recording, the set it plays in (DayMusic.cpp).
SONGS=(
    ('DayMorningA','morning_over_hazelett.ogg'),
    ('DayMorningB','morning_over_hazelett_b.ogg'),
    ('DayAfternoonA','long_afternoon.ogg'),
    ('DayAfternoonB','long_afternoon_b.ogg'),
    ('DayBarleyA','barley_wind.ogg'),
    ('DayBarleyB','barley_wind_b.ogg'),
    ('DayOpenCountry','open_country.ogg'),
    ('DayTimberA','timber_and_stone.ogg'),
    ('DayTimberB','timber_and_stone_b.ogg'),
    # Title screen theme, both takes (TitleMusic.cpp).
    ('TitleHearthA','hearth_of_hazelett.ogg'),
    ('TitleHearthB','hearth_of_hazelett_b.ogg'),
    # Ordinary Whisperwood fights (Whisperwood.cpp).
    ('FightThorns','thorns_in_the_dark.ogg'),
    ('FightBramble','bramble_and_blade.ogg'),
    # The lit campfire on a Deep Wood trip (Whisperwood.cpp).
    ('RestFire','one_more_log.ogg'),
    # Story nights away from the band (DayMusic.cpp).
    ('NightMoon','under_the_ringed_moon.ogg'),
    # The way back from a won Deep Wood trip (Whisperwood.cpp).
    ('RoadHome','the_long_way_home.ogg'),
)


def prepare():
    root=Path(ue.Paths.convert_relative_path_to_full(ue.Paths.project_dir())).resolve()
    music=root.parent/'game/audio/music'
    land='/Game/Firelight/Land'
    assets=ue.EditorAssetLibrary
    local=root/'Local/DayMusic'
    local.mkdir(parents=True,exist_ok=True)
    ready=0
    for name,file in SONGS:
        dest=f'{land}/{name}'
        if not assets.does_asset_exist(dest):
            source=music/file
            if not source.is_file():
                ue.log_warning(f'DAY_MUSIC skip {name}: {file} not in the checkout')
                continue
            if (root/f'Content/Firelight/Land/{name}.uasset').exists():
                raise FileExistsError(f'Check the existing {name} asset before importing')
            with tempfile.TemporaryDirectory(dir=local) as scratch:
                # The recordings are already levelled (about -20 LUFS) with
                # their fades; keep them as they are.
                path=Path(scratch)/f'{name}.wav'
                subprocess.run(['ffmpeg','-v','error','-nostdin','-n','-i',str(source),
                                '-ar','44100','-ac','2','-c:a','pcm_s16le',str(path)],
                               check=True,timeout=300,creationflags=getattr(subprocess,'CREATE_NO_WINDOW',0))
                task=ue.AssetImportTask()
                task.filename=str(path)
                task.destination_path=land
                task.automated=True
                task.replace_existing=False
                task.save=True
                ue.AssetToolsHelpers.get_asset_tools().import_asset_tasks([task])
        clip=assets.load_asset(dest)
        if not isinstance(clip,ue.SoundWave):
            raise RuntimeError(f'Missing day song {name}')
        seconds=clip.get_editor_property('duration')
        if not 60<seconds<240:
            raise ValueError(f'Unexpected length for {name}: {seconds}')
        ready+=1
        ue.log(f'DAY_MUSIC {name} {seconds:.1f}s')
    ue.log(f'DAY_MUSIC ready {ready}')


prepare()
