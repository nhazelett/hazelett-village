"""Build the optional two-sided wheat material in a private Unreal checkout."""
import unreal as ue

dest = '/Game/Firelight/Land'
name = 'M_Wheat'
assets = ue.EditorAssetLibrary
edit = ue.MaterialEditingLibrary
if not assets.does_asset_exist(dest + '/' + name):
    mat = ue.AssetToolsHelpers.get_asset_tools().create_asset(
        name, dest, ue.Material, ue.MaterialFactoryNew())
    mat.set_editor_property('two_sided', True)

    def node(kind, x, y):
        return edit.create_material_expression(mat, kind, x, y)

    # Linear vertex colours shade each spike and the darker, folded leaves.
    colour = node(ue.MaterialExpressionVertexColor, -670, -270)
    assert edit.connect_material_property(colour, '', ue.MaterialProperty.MP_BASE_COLOR)
    rough = node(ue.MaterialExpressionConstant, -370, -75)
    rough.set_editor_property('r', .87)
    assert edit.connect_material_property(rough, '', ue.MaterialProperty.MP_ROUGHNESS)
    bounce = node(ue.MaterialExpressionMultiply, -345, -260)
    bounce.set_editor_property('const_b', .075)
    assert edit.connect_material_expressions(colour, '', bounce, 'A')
    assert edit.connect_material_property(bounce, '', ue.MaterialProperty.MP_EMISSIVE_COLOR)

    # UV0 stores height above the root and a phase shared by all vertices
    # of the stalk. Both are zero on the soil. No per-frame mesh updates.
    sway = node(ue.MaterialExpressionCustom, -290, 220)
    sway.set_editor_property('output_type', ue.CustomMaterialOutputType.CMOT_FLOAT3)
    sway.set_editor_property('code', """
float h = Stem.x * Stem.x;
float gust = sin(Stem.y * .36 - Clock * 1.47);
float ripple = sin(Stem.y - Clock * 2.67);
return h * float3(3.6 * gust + 1.7 * ripple, 2.1 * gust - 1.35 * ripple, -.31 * gust * gust);
""")
    pins = []
    for key in ('Stem', 'Clock'):
        pin = ue.CustomInput()
        pin.set_editor_property('input_name', key)
        pins.append(pin)
    sway.set_editor_property('inputs', pins)
    uv = node(ue.MaterialExpressionTextureCoordinate, -680, 185)
    clock = node(ue.MaterialExpressionTime, -680, 365)
    assert edit.connect_material_expressions(uv, '', sway, 'Stem')
    assert edit.connect_material_expressions(clock, '', sway, 'Clock')
    assert edit.connect_material_property(sway, '', ue.MaterialProperty.MP_WORLD_POSITION_OFFSET)
    assert assets.save_loaded_asset(mat, only_if_is_dirty=False)
assert isinstance(assets.load_asset(dest + '/' + name), ue.Material)
ue.log('WHEAT_MATERIAL ' + name)
