"""Run in UnrealEditor with -run=pythonscript and
-AllowCommandletRendering, after import_whisperwood.py.

Generates the two ground materials for the Deep Wood: the worn trail and the
wallow's mud. They tint by world position, so patches that overlap blend with
no seam. The game still runs without them and shows the plain forest floor.
"""
import unreal as ue

art = '/Game/Firelight/Land'
tools = ue.AssetToolsHelpers.get_asset_tools()
assets = ue.EditorAssetLibrary
mel = ue.MaterialEditingLibrary

NOISE = """
float2 q=P.xy-float2(327680,18000);
struct FBasis {
    float H(float2 a) { float3 v=frac(a.xyx*float3(.1031,.1030,.0973)); v+=dot(v,v.yzx+33.33); return frac((v.x+v.y)*v.z); }
    float N(float2 a) {
        float2 f=frac(a), c=floor(a); f=f*f*(3.-2.*f);
        return lerp(lerp(H(c),H(c+float2(1,0)),f.x),lerp(H(c+float2(0,1)),H(c+1.),f.x),f.y);
    }
} b;
float moss=b.N(q*.0047), tint=b.N(q*.018), fleck=b.N(q*.115), grain=b.N(q*.42);
"""
EDGE = NOISE + """
float r=length(UV*2.-1.);
return .82-r+.26*(tint-.5)+.17*(fleck-.5)+.10*(grain-.5);
"""


def ground(name, dark, light, rough):
    path = f'{art}/{name}'
    if assets.does_asset_exist(path):
        mat = assets.load_asset(path)
        mel.delete_all_material_expressions(mat)
    else:
        mat = tools.create_asset(name, art, ue.Material, ue.MaterialFactoryNew())
    mat.set_editor_property('blend_mode', ue.BlendMode.BLEND_MASKED)
    # A packaged game cannot add this later, and every patch is an instance.
    mat.set_editor_property('used_with_instanced_static_meshes', True)

    def node(kind, x, y):
        return mel.create_material_expression(mat, kind, x, y)

    def custom(code, output, y, inputs):
        shader = node(ue.MaterialExpressionCustom, -470, y)
        shader.set_editor_property('code', code)
        shader.set_editor_property('output_type', output)
        plugs = []
        for key, _ in inputs:
            plug = ue.CustomInput()
            plug.set_editor_property('input_name', key)
            plugs.append(plug)
        shader.set_editor_property('inputs', plugs)
        for index, (key, kind) in enumerate(inputs):
            assert mel.connect_material_expressions(node(kind, -780, y+index*160), '', shader, key)
        return shader

    where = ('P', ue.MaterialExpressionWorldPosition)
    color = custom(NOISE+f"""
float3 dirt=lerp(float3({dark}),float3({light}),moss*.57+tint*.43);
return dirt*(.60+.29*tint+.26*fleck+.21*grain)+smoothstep(.82,1.,fleck)*.03;
""", ue.CustomMaterialOutputType.CMOT_FLOAT3, 0, [where])
    mask = custom(EDGE+'', ue.CustomMaterialOutputType.CMOT_FLOAT1, 460,
                  [where, ('UV', ue.MaterialExpressionTextureCoordinate)])
    shine = node(ue.MaterialExpressionConstant, -240, 300)
    shine.set_editor_property('r', rough)
    # Wet mud with full shine mirrors the dusk sky and turns white from afar.
    gloss = node(ue.MaterialExpressionConstant, -240, 380)
    gloss.set_editor_property('r', .18)
    prop = ue.MaterialProperty
    assert mel.connect_material_property(gloss, '', prop.MP_SPECULAR)
    assert mel.connect_material_property(color, '', prop.MP_BASE_COLOR)
    assert mel.connect_material_property(mask, '', prop.MP_OPACITY_MASK)
    assert mel.connect_material_property(shine, '', prop.MP_ROUGHNESS)
    # The default clip is a third. This mask crosses zero at its edge.
    mat.set_editor_property('opacity_mask_clip_value', 0.)
    mel.recompile_material(mat)
    assert assets.save_loaded_asset(mat, only_if_is_dirty=False)
    ue.log('DEEP_MATERIAL ready ' + name)


ground('M_DeepPath', '.094,.053,.033', '.31,.195,.101', .95)
ground('M_DeepMud', '.030,.021,.015', '.085,.058,.036', .78)
