"""Run in UnrealEditor with -run=pythonscript after prepare_whisperwood.py.

Only writes the optional local Firelight pack. Reuse the existing numbered
takes, including the fades and level balance in the approved recordings.
"""
from pathlib import Path
import unreal as ue

local = Path(ue.Paths.convert_relative_path_to_full(ue.Paths.project_dir())) / 'Local/Whisperwood'
art = '/Game/Firelight/Land'
tools = ue.AssetToolsHelpers.get_asset_tools()
assets = ue.EditorAssetLibrary
mel = ue.MaterialEditingLibrary


def score():
    for take in 'ABCD':
        name = 'Whisper' + take
        path = f'{art}/{name}'
        if not assets.does_asset_exist(path):
            task = ue.AssetImportTask()
            task.filename = str(local / (name + '.wav'))
            task.destination_path = art
            task.automated = True
            task.save = True
            tools.import_asset_tasks([task])
        wave = assets.load_asset(path)
        assert isinstance(wave, ue.SoundWave) and wave.get_editor_property('duration') > 110, name
        ue.log('TRAIL_MUSIC ready ' + name)


def material(name, code, surface=True):
    path = f'{art}/{name}'
    if assets.does_asset_exist(path):
        mat = assets.load_asset(path)
        mel.delete_all_material_expressions(mat)
    else:
        mat = tools.create_asset(name, art, ue.Material, ue.MaterialFactoryNew())
    if not surface:
        mat.set_editor_property('blend_mode', ue.BlendMode.BLEND_TRANSLUCENT)
        mat.set_editor_property('two_sided', True)
        mat.set_editor_property('shading_model', ue.MaterialShadingModel.MSM_UNLIT)

    def node(kind, x, y):
        return mel.create_material_expression(mat, kind, x, y)

    shader = node(ue.MaterialExpressionCustom, -470, 50)
    shader.set_editor_property('code', code)
    shader.set_editor_property('output_type', ue.CustomMaterialOutputType.CMOT_FLOAT3 if surface
                               else ue.CustomMaterialOutputType.CMOT_FLOAT1)
    source = [('P', ue.MaterialExpressionWorldPosition)]
    if not surface:
        source.extend([('UV', ue.MaterialExpressionTextureCoordinate), ('T', ue.MaterialExpressionTime),
                       ('Eye', ue.MaterialExpressionCameraPositionWS)])
    names = []
    for key, kind in source:
        plug = ue.CustomInput()
        plug.set_editor_property('input_name', key)
        names.append(plug)
    shader.set_editor_property('inputs', names)
    for index, (key, kind) in enumerate(source):
        assert mel.connect_material_expressions(node(kind, -780, index * 180), '', shader, key)
    prop = ue.MaterialProperty
    assert mel.connect_material_property(shader, '', prop.MP_BASE_COLOR if surface else prop.MP_OPACITY)
    if surface:
        rough = node(ue.MaterialExpressionConstant, -240, 400)
        rough.set_editor_property('r', .95)
        assert mel.connect_material_property(rough, '', prop.MP_ROUGHNESS)
    else:
        color = node(ue.MaterialExpressionConstant3Vector, -240, -260)
        color.set_editor_property('constant', ue.LinearColor(.29, .49, .52, 1.))
        assert mel.connect_material_property(color, '', prop.MP_EMISSIVE_COLOR)
    # The cook compiles both materials, including on headless workstations.
    assert assets.save_loaded_asset(mat, only_if_is_dirty=False)
    ue.log('TRAIL_MATERIAL ready ' + name)


score()
# Match the winding trail and two glades in TrailRules.h, in engine centimetres.
material('M_WhisperFloor', r"""
float2 q=P.xy-float2(327680,0);
float d=q.x+5200;
float bend=smoothstep(1250,3000,d)*(-860)+smoothstep(3270,5740,d)*1820-smoothstep(6280,8940,d)*2150;
float side=abs(q.y-bend);
float edge=min(side-157., min(length(q-float2(-3110,-400))-592.,length(q-float2(370,960))-564.));
struct FBasis {
    float H(float2 a) { float3 v=frac(a.xyx*float3(.1031,.1030,.0973)); v+=dot(v,v.yzx+33.33); return frac((v.x+v.y)*v.z); }
    float N(float2 a) {
        float2 f=frac(a), c=floor(a); f=f*f*(3.-2.*f);
        return lerp(lerp(H(c),H(c+float2(1,0)),f.x),lerp(H(c+float2(0,1)),H(c+1.),f.x),f.y);
    }
} b;
float moss=b.N(q*.0047), tint=b.N(q*.018), fleck=b.N(q*.115), grain=b.N(q*.42);
float base=(.60+.29*tint+.26*fleck+.21*grain);
float3 dirt=lerp(float3(.094,.053,.033),float3(.31,.195,.101),moss*.57+tint*.43);
float3 fern=lerp(float3(.021,.048,.043),float3(.115,.185,.055),smoothstep(.18,.84,moss+.32*tint-.15));
float seam=smoothstep(-66,59,edge+118*(moss-.5)+78*(tint-.5)+28*(fleck-.5));
return lerp(dirt,fern,seam)*base + smoothstep(.82,1.,fleck)*.045;
""")
material('M_WhisperMist', r"""
float2 r=UV*2.-1.;
float soft=pow(saturate(1.-dot(r,r)),2.);
float a=P.x*.006+P.y*.002+T*.39;
float b=P.y*.005-P.z*.022+T*.23;
float band=.75+.12*sin(a+sin(b))+.1*sin(.62*a-b)+.06*sin(3.1*b+a);
return .21*soft*band*smoothstep(95.,410.,length(P-Eye));
""", False)
