"""Run after make_build_kit.py, in a full editor start:

    UnrealEditor-Cmd <project> -ExecutePythonScript=<this file> -unattended -AllowCommandletRendering

The mesh tools it needs are missing under -run=pythonscript. Afterwards, search
the log for "error:" lines from Material.ush. A material that fails to compile
still saves, and every piece turns grey.

Brings every building piece from Local/BuildKit into the Firelight pack with
one shared material, plus the menu's pictures. Pieces that are already there
are left alone, so an interrupted run can carry on. Set BUILD_KIT_FRESH=1 to
bring them all in again, or to a comma list of piece names for just those.
"""
import json
import os
from pathlib import Path
import unreal as ue

project = Path(ue.Paths.convert_relative_path_to_full(ue.Paths.project_dir()))
root = project/'Local/BuildKit'
dest = '/Game/Firelight/Land'
work = '/Game/Firelight/Incoming'
tools = ue.AssetToolsHelpers.get_asset_tools()
assets = ue.EditorAssetLibrary
mel = ue.MaterialEditingLibrary
prop = ue.MaterialProperty
fresh = set(filter(None, os.environ.get('BUILD_KIT_FRESH', '').split(',')))

# Tint and surface kind travel in spare UV channels. See Piece.glb.
READ = """
float2 rg=abs(float2(0,Z.y)-B0);
float2 bk=abs(float2(0,Z.y)-B1);
float kind=floor(bk.y*255./32.);
float3 tint=pow(max(float3(rg,bk.x),0.),2.2);
struct FGrain {
    float H(float2 a) { float3 v=frac(a.xyx*float3(.1031,.1030,.0973)); v+=dot(v,v.yzx+33.33); return frac((v.x+v.y)*v.z); }
    float N(float2 a) {
        float2 f=frac(a), c=floor(a); f=f*f*(3.-2.*f);
        return lerp(lerp(H(c),H(c+float2(1,0)),f.x),lerp(H(c+float2(0,1)),H(c+1.),f.x),f.y);
    }
} g;
float far=saturate(length(fwidth(UV))*60.);
"""
COLOR = READ + """
float vein=g.N(UV*float2(4.5,64))*.55+g.N(UV*float2(9,170))*.45;
float speck=g.N(UV*14.)*.5+g.N(UV*47.)*.5;
float ring=sin(length(UV)*420.+speck*5.)*.5+.5;
float f=kind<.5?.72+.56*vein:kind<1.5?.90+.2*ring:kind<2.5?.76+.48*speck:kind<3.5?.92+.16*speck:
    kind<5.5?.84+.32*speck:.94+.12*speck;
// Broad trowel strokes, so plain plaster isn't one flat colour.
float hand=kind>2.5&&kind<3.5?.86+.17*g.N(UV*float2(2.1,3.4))+.11*g.N(UV*float2(7,11)):1.;
return tint*lerp(f,1.,far)*hand*(.95+.1*R);
"""
GLOW = READ + """
return kind>6.5?tint*7.:float3(0,0,0);
"""
ROUGH = READ + """
return kind<1.5?.78:kind<2.5?.88:kind<3.5?.94:kind<4.5?.62:kind<5.5?.95:kind<6.5?.42:.6;
"""


def blank(name):
    path = f'{dest}/{name}'
    if assets.does_asset_exist(path):
        mat = assets.load_asset(path)
        mel.delete_all_material_expressions(mat)
        return mat
    return tools.create_asset(name, dest, ue.Material, ue.MaterialFactoryNew())


def node(mat, kind, x, y, **values):
    part = mel.create_material_expression(mat, kind, x, y)
    for key, value in values.items():
        part.set_editor_property(key, value)
    return part


def paint():
    mat = blank('M_Build')
    # A packaged game cannot add this later, and every piece is an instance.
    mat.set_editor_property('used_with_instanced_static_meshes', True)
    kinds = ue.CustomMaterialOutputType
    wires = {name: node(mat, ue.MaterialExpressionTextureCoordinate, -900, i*140, coordinate_index=i)
             for i, name in enumerate(('UV', 'B0', 'B1', 'Z'))}
    wires['R'] = node(mat, ue.MaterialExpressionPerInstanceRandom, -900, 600)
    for y, code, kind, out in ((0, COLOR, kinds.CMOT_FLOAT3, prop.MP_BASE_COLOR),
                               (300, GLOW, kinds.CMOT_FLOAT3, prop.MP_EMISSIVE_COLOR),
                               (600, ROUGH, kinds.CMOT_FLOAT1, prop.MP_ROUGHNESS)):
        shader = node(mat, ue.MaterialExpressionCustom, -420, y, code=code, output_type=kind)
        plugs = []
        for name in wires:
            plug = ue.CustomInput()
            plug.set_editor_property('input_name', name)
            plugs.append(plug)
        shader.set_editor_property('inputs', plugs)
        for name, wire in wires.items():
            assert mel.connect_material_expressions(wire, '', shader, name), name
        assert mel.connect_material_property(shader, '', out)
    dull = node(mat, ue.MaterialExpressionConstant, -240, 860, r=.3)
    assert mel.connect_material_property(dull, '', prop.MP_SPECULAR)
    mel.recompile_material(mat)
    assert assets.save_loaded_asset(mat, only_if_is_dirty=False)

    red = blank('M_BuildNo')
    red.set_editor_property('blend_mode', ue.BlendMode.BLEND_TRANSLUCENT)
    red.set_editor_property('shading_model', ue.MaterialShadingModel.MSM_UNLIT)
    hue = node(red, ue.MaterialExpressionConstant3Vector, -400, 0, constant=ue.LinearColor(1., .10, .04, 1.))
    veil = node(red, ue.MaterialExpressionConstant, -400, 200, r=.42)
    assert mel.connect_material_property(hue, '', prop.MP_EMISSIVE_COLOR)
    assert mel.connect_material_property(veil, '', prop.MP_OPACITY)
    mel.recompile_material(red)
    assert assets.save_loaded_asset(red, only_if_is_dirty=False)
    ue.log('BUILD_KIT materials ready')
    return mat


def bring(file, name, folder):
    task = ue.AssetImportTask()
    task.filename = str(file)
    task.destination_path = folder
    task.destination_name = name
    task.automated = True
    task.replace_existing = True
    task.save = False
    task.async_ = False
    tools.import_asset_tasks([task])
    return task.get_objects()


def pictures():
    sheet, = [a for a in bring(project/'World/build_sheet.png', 'T_BuildSheet', dest) if isinstance(a, ue.Texture2D)]
    assert sheet.get_name() == 'T_BuildSheet'
    sheet.set_editor_property('compression_settings', ue.TextureCompressionSettings.TC_EDITOR_ICON)
    sheet.set_editor_property('mip_gen_settings', ue.TextureMipGenSettings.TMGS_NO_MIPMAPS)
    sheet.set_editor_property('lod_group', ue.TextureGroup.TEXTUREGROUP_UI)
    sheet.set_editor_property('never_stream', True)
    assert assets.save_loaded_asset(sheet, only_if_is_dirty=False)
    ue.log('BUILD_KIT pictures ready')


def expected():
    kit = json.loads((project/'World/building.json').read_bytes())
    return {f"BK_{shape}_{row['id']}" for row in kit['patterns'] for shape in row['shapes']}


names = sorted(p.stem for p in root.glob('BK_*.glb'))
missing = expected()-set(names)
assert names and not missing, ('run make_build_kit.py first', sorted(missing)[:5])
surface = paint()
pictures()
helper = ue.get_editor_subsystem(ue.StaticMeshEditorSubsystem)
assert helper, 'use -ExecutePythonScript, not -run=pythonscript'
done = 0
for name in names:
    path = f'{dest}/{name}'
    if assets.does_asset_exist(path):
        if not fresh & {'1', name}:
            continue
        assets.delete_asset(path)
    found = [a for a in bring(root/(name+'.glb'), name, f'{work}/{name}') if isinstance(a, ue.StaticMesh)]
    assert len(found) == 1, (name, found)
    mesh, = found
    # Lightmap coordinates would overwrite the tint in the second channel.
    build = helper.get_lod_build_settings(mesh, 0)
    if build.get_editor_property('generate_lightmap_u_vs'):
        build.set_editor_property('generate_lightmap_u_vs', False)
        helper.set_lod_build_settings(mesh, 0, build)
    detail = mesh.get_editor_property('nanite_settings')
    if detail.get_editor_property('enabled'):
        detail.set_editor_property('enabled', False)
        helper.set_nanite_settings(mesh, detail, apply_changes=True)
    for slot in range(len(mesh.get_editor_property('static_materials'))):
        mesh.set_material(slot, surface)
    assert helper.get_num_uv_channels(mesh, 0) >= 4, (name, helper.get_num_uv_channels(mesh, 0))
    assert assets.rename_loaded_asset(mesh, path), name
    assert assets.save_asset(path, only_if_is_dirty=False), name
    done += 1
    if done == 1 or done % 50 == 0:
        ue.log(f'BUILD_KIT {done} {name} {mesh.get_bounding_box()}')
if assets.does_directory_exist(work):
    assets.delete_directory(work)
ue.log(f'BUILD_KIT ready, {len(names)} pieces, {done} new')
