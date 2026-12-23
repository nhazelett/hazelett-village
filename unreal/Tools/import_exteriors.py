"""UnrealEditor-Cmd -ExecutePythonScript=... in the private project only."""
import json
from pathlib import Path
import unreal as ue
project=Path(ue.Paths.convert_relative_path_to_full(ue.Paths.project_dir()))
root=project/'Local/Exteriors'
dest='/Game/Firelight/Land'
assets=ue.EditorAssetLibrary
tools=ue.AssetToolsHelpers.get_asset_tools()
helper=ue.get_editor_subsystem(ue.StaticMeshEditorSubsystem)
surface=assets.load_asset(dest+'/M_Build')
assert helper and surface
# Detail meshes may use Nanite even though the small construction pieces don't.
# Persist the usage flag before cooking so the build material is available at runtime.
if not surface.get_editor_property('used_with_nanite'):
    surface.set_editor_property('used_with_nanite',True)
    ue.MaterialEditingLibrary.recompile_material(surface)
    assert assets.save_loaded_asset(surface,only_if_is_dirty=False)
assert surface.get_editor_property('used_with_nanite')
plan=json.loads((project/'World/village.json').read_bytes())
names=['VillageLot_'+d['id'] for lot in plan['lots'] for d in lot.get('looks',[])]
# The branch with Tobin at his forge has no private house lot, but the same
# pack can still be installed on the nine-lot tutorial.
names=sorted(set(names)|{f'VillageLot_{x}' for x in ('low_stone','anvil_house','cat_loft')})
assert len(names)==27
for name in names:
    path=dest+'/'+name
    src=root/(name+'.glb')
    assert src.is_file(),src
    if not assets.does_asset_exist(path):
        task=ue.AssetImportTask()
        task.filename=str(src)
        task.destination_path='/Game/Firelight/ExteriorImport/'+name
        task.destination_name=name
        task.automated=True
        task.replace_existing=False
        task.save=False
        task.async_=False
        tools.import_asset_tasks([task])
        mesh,=[o for o in task.get_objects() if isinstance(o,ue.StaticMesh)]
        build=helper.get_lod_build_settings(mesh,0)
        build.set_editor_property('generate_lightmap_u_vs',False)
        helper.set_lod_build_settings(mesh,0,build)
        mesh.set_material(0,surface)
        helper.remove_collisions(mesh)
        assert assets.rename_loaded_asset(mesh,path),name
        assert assets.save_asset(path,only_if_is_dirty=False)
    mesh=assets.load_asset(path)
    assert helper.get_num_uv_channels(mesh,0)>=4 and mesh.get_material(0)==surface
    box=mesh.get_bounding_box()
    ue.log('EXTERIOR verified '+name+' '+str(box))
ue.log('EXTERIOR ready '+str(len(names)))
