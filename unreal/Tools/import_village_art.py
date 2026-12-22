"""Unreal Python commandlet. Bring the prepared village models into the Firelight pack."""
from pathlib import Path
import unreal as ue

root=Path(ue.Paths.convert_relative_path_to_full(ue.Paths.project_dir()))/'Local/Village'
dest='/Game/Firelight/Land'
work='/Game/Firelight/Incoming'
tools=ue.AssetToolsHelpers.get_asset_tools()
assets=ue.EditorAssetLibrary


def bring(file,name,kind,folder):
    task=ue.AssetImportTask()
    task.filename=str(file)
    task.destination_path=folder
    task.destination_name=name
    task.automated=True
    task.replace_existing=True
    task.save=False
    task.async_=False
    tools.import_asset_tasks([task])
    return [a for a in task.get_objects() if isinstance(a,kind)]


names=sorted(p.stem for p in root.glob('*.glb'))
assert names,'run prepare_village_art.py first'
for name in names:
    path=f'{dest}/{name}'
    if not assets.does_asset_exist(path):
        found=bring(root/(name+'.glb'),name,ue.StaticMesh,f'{work}/{name}')
        assert len(found)==1,(name,found)
        assert assets.rename_loaded_asset(found[0],path),name
        texture,=bring(root/f'T_{name}.jpg','T_'+name,ue.Texture2D,dest)
        assert texture.get_name()=='T_'+name
        assert assets.save_asset(path,only_if_is_dirty=False)
        assert assets.save_loaded_asset(texture,only_if_is_dirty=False)
    ue.log('VILLAGE_MESH '+name+' '+str(assets.load_asset(path).get_bounding_box()))
if assets.does_directory_exist(work):assets.delete_directory(work)
for name in ('HarvestStall','garden_bed'):
    if assets.does_asset_exist(f'{dest}/{name}'):
        ue.log('VILLAGE_MESH '+name+' '+str(assets.load_asset(f'{dest}/{name}').get_bounding_box()))
