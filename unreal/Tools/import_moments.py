"""Import the short music moments into the local Firelight pack.

Run as an Unreal Python commandlet. Set HV_MOMENTS to the private folder of
levelled moment recordings (kept out of source control; the audio thread's
README lists them). Creates each missing /Game/Firelight/Land/Moment* sound
once and checks its length. Missing files are skipped.
"""
import os
from pathlib import Path

import unreal as ue

# Asset name, levelled recording, expected seconds (MomentMusic.cpp).
MOMENTS=(
    ('MomentArrive','villager_arrives_welcome_to_the_hearth.wav',10),
    ('MomentDayDone','day_done_evening_warmth.wav',15),
    ('MomentGrow','hearth_grows_rise_of_the_meadow_shimmer.wav',12),
    ('MomentRunWon','run_complete_hearthside_triumph.wav',10),
    ('MomentBossDown','boss_defeated_victory_of_the_green_glen.wav',20),
    ('MomentJobs','naming_ceremony_gathered_at_the_hearth.wav',40),
    ('MomentMagic','magic_awakens_celesta_and_the_curious_fiddle.wav',25),
)


def prepare():
    folder=os.environ.get('HV_MOMENTS')
    if not folder:
        raise RuntimeError('Set HV_MOMENTS to the folder of moment recordings')
    source=Path(folder)
    root=Path(ue.Paths.convert_relative_path_to_full(ue.Paths.project_dir())).resolve()
    land='/Game/Firelight/Land'
    assets=ue.EditorAssetLibrary
    ready=0
    for name,file,expect in MOMENTS:
        dest=f'{land}/{name}'
        if not assets.does_asset_exist(dest):
            path=source/file
            if not path.is_file():
                ue.log_warning(f'MOMENT_MUSIC skip {name}: {file} missing')
                continue
            if (root/f'Content/Firelight/Land/{name}.uasset').exists():
                raise FileExistsError(f'Check the existing {name} asset before importing')
            # Unreal names the asset after the file: stage a copy under the asset name.
            stage=root/'Local/Moments'
            stage.mkdir(parents=True,exist_ok=True)
            copy=stage/f'{name}.wav'
            copy.write_bytes(path.read_bytes())
            task=ue.AssetImportTask()
            task.filename=str(copy)
            task.destination_path=land
            task.automated=True
            task.replace_existing=False
            task.save=True
            ue.AssetToolsHelpers.get_asset_tools().import_asset_tasks([task])
            copy.unlink()
        clip=assets.load_asset(dest)
        if not isinstance(clip,ue.SoundWave):
            raise RuntimeError(f'Missing moment {name}')
        seconds=clip.get_editor_property('duration')
        if abs(seconds-expect)>3:
            raise ValueError(f'Unexpected length for {name}: {seconds}')
        ready+=1
        ue.log(f'MOMENT_MUSIC {name} {seconds:.1f}s')
    ue.log(f'MOMENT_MUSIC ready {ready}')


prepare()
