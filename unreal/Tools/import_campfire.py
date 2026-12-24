"""Import the existing solo banjo performance into the local Firelight pack.

Run as an Unreal Python commandlet with ffmpeg on PATH. Repeated calls
only check the imported sound. No edits to the source or the other songs.
"""
from pathlib import Path
import subprocess
import tempfile

import unreal as ue


def prepare():
    root=Path(ue.Paths.convert_relative_path_to_full(ue.Paths.project_dir())).resolve()
    land='/Game/Firelight/Land'
    name='FirstEmbers'
    dest=f'{land}/{name}'
    assets=ue.EditorAssetLibrary
    if not assets.does_asset_exist(dest):
        source=root.parent/'game/audio/music/first_embers_banjo.ogg'
        if not source.is_file():
            raise FileNotFoundError(source)
        if (root/'Content/Firelight/Land/FirstEmbers.uasset').exists():
            raise FileExistsError('Check the existing asset before importing')
        local=root/'Local/Campfire'
        local.mkdir(parents=True,exist_ok=True)
        with tempfile.TemporaryDirectory(dir=local) as scratch:
            # Keep the whole performance and its quiet ending. The game
            # positions the mono voice at Bramble’s instrument.
            path=Path(scratch)/f'{name}.wav'
            subprocess.run(['ffmpeg','-v','error','-nostdin','-n','-i',str(source),
                            '-ar','44100','-ac','1','-c:a','pcm_s16le',str(path)],
                           check=True,timeout=120,creationflags=getattr(subprocess,'CREATE_NO_WINDOW',0))
            task=ue.AssetImportTask()
            task.filename=str(path)
            task.destination_path=land
            task.automated=True
            task.replace_existing=False
            task.save=True
            ue.AssetToolsHelpers.get_asset_tools().import_asset_tasks([task])
    clip=assets.load_asset(dest)
    if not isinstance(clip,ue.SoundWave):
        raise RuntimeError('Missing First Embers banjo')
    seconds=clip.get_editor_property('duration')
    if not abs(seconds-7813352/44100)<.005:
        raise ValueError(f'Unexpected First Embers banjo length {seconds}')
    ue.log(f'SOLO ready {seconds:.3f}')


prepare()
