"""Unreal Python commandlet. Import only the two prepared local files."""
from pathlib import Path
import unreal as ue


def configure(item,**options):
    for k,v in options.items():
        item.set_editor_property(k,v)
    return item


def bring(name,suffix,kind,**settings):
    source=Path(ue.Paths.convert_relative_path_to_full(ue.Paths.project_dir()))/'Local/Smith'
    target='/Game/Firelight/Land'
    key=target+'/'+name
    lib=ue.EditorAssetLibrary
    if not lib.does_asset_exist(key):
        path=source/(name+suffix)
        if not path.is_file():
            raise FileNotFoundError(path)
        if (source.parents[1]/'Content/Firelight/Land'/(name+'.uasset')).exists():
            raise FileExistsError(key)
        task=configure(ue.AssetImportTask(),filename=str(path),destination_path=target,
                       automated=True,replace_existing=False,save=False,**settings)
        ue.AssetToolsHelpers.get_asset_tools().import_asset_tasks([task])
        item,=task.get_objects()
        assert isinstance(item,kind) and item.get_path_name()==key+'.'+name
        assert lib.save_loaded_asset(item,only_if_is_dirty=False)
    asset=lib.load_asset(key)
    assert isinstance(asset,kind)
    return asset


def prepare():
    kind=ue.FBXImportType.FBXIT_STATIC_MESH
    options=configure(ue.FbxImportUI(),automated_import_should_detect_type=False,mesh_type_to_import=kind,
                      original_import_type=kind,import_as_skeletal=False,import_mesh=True,import_animations=False,
                      create_physics_asset=False,import_materials=False,import_textures=False)
    configure(options.get_editor_property('static_mesh_import_data'),generate_lightmap_u_vs=False,
              auto_generate_collision=False,convert_scene=True,force_front_x_axis=False,import_uniform_scale=1.0)
    hammer=bring('SmithHammer','.fbx',ue.StaticMesh,options=options,factory=ue.FbxFactory())
    box=hammer.get_bounds()
    size=box.box_extent
    ue.log(f'SMITH bounds {size} center {box.origin}')
    assert abs(size.x-8.97)<.1 and abs(size.z-28.55)<.1 and abs(box.origin.z-28.55)<.1
    bring('T_SmithHammer','.jpg',ue.Texture2D)
    ue.log('SMITH ready')


prepare()
