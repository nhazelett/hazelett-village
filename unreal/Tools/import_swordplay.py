"""Run with Unreal's Python commandlet to add local sword sound and light."""
from pathlib import Path

import unreal as ue

source = Path(ue.Paths.convert_relative_path_to_full(ue.Paths.project_dir()))/'Local/Whisperwood/Swordplay'
dest = '/Game/Firelight/Land'
tools = ue.AssetToolsHelpers.get_asset_tools()
assets = ue.EditorAssetLibrary

for name in ('SilkCut', 'CrossWind', 'FalconDive', 'SolePlant', 'BoughCrack', 'ShieldStars', 'SilverSlip'):
    path = dest+'/'+name
    if not assets.does_asset_exist(path):
        task = ue.AssetImportTask()
        task.filename = str(source/(name+'.wav'))
        task.destination_path = dest
        task.automated = True
        task.save = True
        tools.import_asset_tasks([task])
    assert isinstance(assets.load_asset(path), ue.SoundWave), path
    ue.log('SWORD_SOUND '+name)

# The dynamic strip and the individual streaks share one two-sided unlit shader.
# Color, opacity and taper are supplied by the game at each vertex.
mel = ue.MaterialEditingLibrary
key = 'M_SwordWake'
if not assets.does_asset_exist(dest+'/'+key):
    mat = tools.create_asset(key, dest, ue.Material, ue.MaterialFactoryNew())
    mat.set_editor_property('two_sided', True)
    mat.set_editor_property('blend_mode', ue.BlendMode.BLEND_ADDITIVE)
    mat.set_editor_property('shading_model', ue.MaterialShadingModel.MSM_UNLIT)
    vertex = mel.create_material_expression(mat, ue.MaterialExpressionVertexColor, -760, -170)
    gain = mel.create_material_expression(mat, ue.MaterialExpressionConstant, -760, -310)
    gain.set_editor_property('r', 5.3)
    light = mel.create_material_expression(mat, ue.MaterialExpressionMultiply, -320, -240)
    assert mel.connect_material_expressions(vertex, '', light, 'A')
    assert mel.connect_material_expressions(gain, '', light, 'B')
    assert mel.connect_material_property(light, '', ue.MaterialProperty.MP_EMISSIVE_COLOR)
    assert mel.connect_material_property(vertex, 'A', ue.MaterialProperty.MP_OPACITY)
    # Keep import headless. The Windows cook compiles this graph.
    assert assets.save_loaded_asset(mat, only_if_is_dirty=False)
assert isinstance(assets.load_asset(dest+'/'+key), ue.Material)
ue.log('SWORD_MATERIAL '+key)

# A skinned snapshot at an earlier point along the arc. Use grazing angles
# to keep the outside of the silhouette readable and the middle transparent.
key = 'M_SwordEcho'
if not assets.does_asset_exist(dest+'/'+key):
    mat = tools.create_asset(key, dest, ue.Material, ue.MaterialFactoryNew())
    mat.set_editor_property('blend_mode', ue.BlendMode.BLEND_ADDITIVE)
    mat.set_editor_property('shading_model', ue.MaterialShadingModel.MSM_UNLIT)
    mat.set_editor_property('used_with_skeletal_mesh', True)
    paint = mel.create_material_expression(mat, ue.MaterialExpressionVectorParameter, -780, -410)
    paint.set_editor_property('parameter_name', 'Afterglow')
    paint.set_editor_property('default_value', ue.LinearColor(.05, .25, .32, 1.))
    rim = mel.create_material_expression(mat, ue.MaterialExpressionFresnel, -780, -180)
    rim.set_editor_property('exponent', 2.25)
    rim.set_editor_property('base_reflect_fraction', .122)
    light = mel.create_material_expression(mat, ue.MaterialExpressionMultiply, -310, -350)
    assert mel.connect_material_expressions(paint, '', light, 'A')
    assert mel.connect_material_expressions(rim, '', light, 'B')
    assert mel.connect_material_property(light, '', ue.MaterialProperty.MP_EMISSIVE_COLOR)
    assert assets.save_loaded_asset(mat, only_if_is_dirty=False)
assert isinstance(assets.load_asset(dest+'/'+key), ue.Material)
ue.log('SWORD_MATERIAL '+key)

# The spring arm stops at trunks. Let a branch between the lens and the
# swordsman dissolve in just this view, preserving its shadow and collision.
key = 'M_TrailCanopy'
if not assets.does_asset_exist(dest+'/'+key):
    original = assets.load_asset(dest+'/M_Bark')
    assert isinstance(original, ue.Material)
    assert original.get_editor_property('blend_mode') == ue.BlendMode.BLEND_OPAQUE
    mat = tools.duplicate_asset(key, dest, original)
    mat.set_editor_property('used_with_instanced_static_meshes', True)
    mat.set_editor_property('blend_mode', ue.BlendMode.BLEND_MASKED)
    mat.set_editor_property('opacity_mask_clip_value', .5)
    mask = mel.create_material_expression(mat, ue.MaterialExpressionCustom, -610, 760)
    mask.set_editor_property('output_type', ue.CustomMaterialOutputType.CMOT_FLOAT1)
    mask.set_editor_property('code', """
float r = length((FrameUV.xy - 0.5) * float2(1.55, 1.0));
float nearEdge = lerp(352., 142., smoothstep(.26, .82, r));
float coverage = smoothstep(nearEdge, nearEdge + 126., CamDepth);
float2 pixel = floor(Parameters.SvPosition.xy);
float grain = frac(52.982 * frac(dot(pixel, float2(.06711056, .00583715))));
return step(grain + .00001, coverage * 1.001);
""")
    sources = [('FrameUV', ue.MaterialExpressionScreenPosition), ('CamDepth', ue.MaterialExpressionPixelDepth)]
    plugs = []
    for pin, kind in sources:
        item = ue.CustomInput()
        item.set_editor_property('input_name', pin)
        plugs.append(item)
    mask.set_editor_property('inputs', plugs)
    for i, (pin, kind) in enumerate(sources):
        node = mel.create_material_expression(mat, kind, -915, 720+i*180)
        assert mel.connect_material_expressions(node, '', mask, pin)
    solid = mel.create_material_expression(mat, ue.MaterialExpressionConstant, -490, 1040)
    solid.set_editor_property('r', 1.)
    shadow = mel.create_material_expression(mat, ue.MaterialExpressionShadowReplace, -230, 825)
    assert mel.connect_material_expressions(mask, '', shadow, 'Default')
    assert mel.connect_material_expressions(solid, '', shadow, 'Shadow')
    assert mel.connect_material_property(shadow, '', ue.MaterialProperty.MP_OPACITY_MASK)
    assert assets.save_loaded_asset(mat, only_if_is_dirty=False)
assert isinstance(assets.load_asset(dest+'/'+key), ue.Material)
ue.log('SWORD_MATERIAL '+key)
