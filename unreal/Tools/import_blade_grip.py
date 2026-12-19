"""Import optional sword-hand copies from Local/Whisperwood/SwordHands with Unreal Python.

Use the original Stride names. Each FBX retains the original body, rig and
CraftGrip and adds a BladeGrip shape. OakBar is a RoundGuard with a round
handhold, using the same atlas. No original package gets saved or replaced.
"""
from pathlib import Path

import unreal as ue

source = Path(ue.Paths.convert_relative_path_to_full(ue.Paths.project_dir())) / 'Local/Whisperwood/SwordHands'
base = '/Game/Firelight'
assets = ue.EditorAssetLibrary
tools = ue.AssetToolsHelpers.get_asset_tools()


def set_options(obj, **values):
    for key, value in values.items():
        obj.set_editor_property(key, value)
    return obj


def take(name, folder, skeleton=None):
    path = folder + '/' + name
    if assets.does_asset_exist(path):
        return assets.load_asset(path), False
    file = source / (name + '.fbx')
    assert file.is_file(), name
    body = skeleton is not None
    kind = ue.FBXImportType.FBXIT_SKELETAL_MESH if body else ue.FBXImportType.FBXIT_STATIC_MESH
    ui = set_options(ue.FbxImportUI(), automated_import_should_detect_type=False, mesh_type_to_import=kind,
                     original_import_type=kind, import_as_skeletal=body, import_mesh=True, import_animations=False,
                     create_physics_asset=False, import_materials=False, import_textures=False)
    if body:
        ui.set_editor_property('skeleton', skeleton)
        mesh = ui.get_editor_property('skeletal_mesh_import_data')
        set_options(mesh, normal_import_method=ue.FBXNormalImportMethod.FBXNIM_IMPORT_NORMALS,
                    import_morph_targets=True)
    else:
        mesh = ui.get_editor_property('static_mesh_import_data')
        set_options(mesh, generate_lightmap_u_vs=False, auto_generate_collision=False)
    set_options(mesh, vertex_color_import_option=ue.VertexColorImportOption.REPLACE,
                convert_scene=True, force_front_x_axis=False, import_uniform_scale=1.0)
    job = set_options(ue.AssetImportTask(), filename=str(file), destination_path=folder, options=ui,
                      automated=True, save=False, replace_existing=False, factory=ue.FbxFactory())
    tools.import_asset_tasks([job])
    item, = job.get_objects()
    assert item.get_path_name() == path + '.' + name
    return item, True


def outfit(name):
    path = f'{base}/Stride/{name}/{name}'
    original = assets.load_asset(path)
    assert isinstance(original, ue.SkeletalMesh)
    skeleton = original.get_editor_property('skeleton')
    assert assets.load_asset(path + '_Anim').get_editor_property('skeleton') == skeleton
    item, fresh = take(name, f'{base}/SwordHands/{name}', skeleton)
    assert isinstance(item, ue.SkeletalMesh) and item.get_editor_property('skeleton') == skeleton

    def slots(mesh):
        return [slot.get_editor_property('material_slot_name') for slot in mesh.get_editor_property('materials')]

    def poses(mesh):
        return {pose.get_name() for pose in mesh.get_editor_property('morph_targets')}

    assert slots(original) == slots(item), name
    assert 'CraftGrip' in poses(original) and poses(item) == poses(original) | {'BladeGrip'}, name
    if fresh:
        assert assets.save_loaded_asset(item, False)
    ue.log(f'BLADE_FIT {name} original skeleton, {len(slots(item))} material slots, CraftGrip and BladeGrip')


def shield():
    old = assets.load_asset(base + '/Land/RoundGuard')
    item, fresh = take('OakBar', base + '/Land')
    assert isinstance(item, ue.StaticMesh) and isinstance(old, ue.StaticMesh)
    assert item.get_num_sections(0) == old.get_num_sections(0) == 1
    a, b = old.get_bounding_box(), item.get_bounding_box()
    # Only the grasp behind the shield extends farther back.
    for corner in ['min', 'max']:
        for axis in ['x', 'z']:
            assert abs(getattr(getattr(a, corner), axis) - getattr(getattr(b, corner), axis)) < .01
    assert abs(a.max.y - b.max.y) < .01 and 0 < a.min.y - b.min.y < 1.5
    if fresh:
        assert assets.save_loaded_asset(item, False)
    ue.log('BLADE_FIT OakBar original face and rim bounds, single material')


for series in ['river', 'travel', 'wagon']:
    for suffix in ['1', '0']:
        outfit(series + suffix)
if (source / 'OakBar.fbx').is_file():
    shield()
ue.log('BLADE_FIT complete')
