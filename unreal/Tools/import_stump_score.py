"""Import an existing performance into the local Firelight pack.

Run as an Unreal Python commandlet with ffmpeg on PATH. Repeated calls
only check the imported sound. No edits to the source or the forest set.
"""
from pathlib import Path
import subprocess
import tempfile

import unreal as ue


def prepare():
    root=Path(ue.Paths.convert_relative_path_to_full(ue.Paths.project_dir())).resolve()
    land='/Game/Firelight/Land'
    name='StumpScore'
    dest=f'{land}/{name}'
    assets=ue.EditorAssetLibrary
    if not assets.does_asset_exist(dest):
        source=root.parent/'game/audio/music/over_the_next_hill.ogg'
        if not source.is_file():
            raise FileNotFoundError(source)
        if (root/'Content/Firelight/Land/StumpScore.uasset').exists():
            raise FileExistsError('Check the existing asset before importing')
        local=root/'Local/Whisperwood'
        local.mkdir(parents=True,exist_ok=True)
        with tempfile.TemporaryDirectory(dir=local) as scratch:
            # Start just before the strings. The first drum lands as the
            # ground stirs. Preserve the existing balance and ending.
            path=Path(scratch)/f'{name}.wav'
            subprocess.run(['ffmpeg','-v','error','-nostdin','-n','-i',str(source),
                            '-ss','97.04','-ar','44100','-ac','2','-c:a','pcm_s16le',str(path)],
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
        raise RuntimeError('Missing Old Stump music')
    seconds=clip.get_editor_property('duration')
    if not 80.25<seconds<80.45:
        raise ValueError(f'Unexpected Old Stump music length {seconds}')
    ue.log(f'STUMP_SCORE ready {seconds:.3f}')


prepare()
