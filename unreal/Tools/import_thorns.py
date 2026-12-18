"""Unreal Python commandlet. Transform the prepared local assets into the Firelight pack."""
from pathlib import Path
import unreal as ue

root = Path(ue.Paths.convert_relative_path_to_full(ue.Paths.project_dir())) / 'Local/Whisperwood'
dest = '/Game/Firelight/Land'
tools = ue.AssetToolsHelpers.get_asset_tools()
assets = ue.EditorAssetLibrary
mel = ue.MaterialEditingLibrary
mp = ue.MaterialProperty


def take(name, ext, kind):
    path = f'{dest}/{name}'
    if not assets.does_asset_exist(path):
        task = ue.AssetImportTask()
        task.filename = str(root/(name+'.'+ext))
        task.destination_path = dest
        task.automated = True
        task.save = True
        if ext == 'fbx':
            options = ue.FbxImportUI()
            options.set_editor_property('import_mesh', True)
            options.set_editor_property('import_as_skeletal', False)
            options.set_editor_property('import_textures', False)
            options.set_editor_property('import_materials', False)
            settings = options.get_editor_property('static_mesh_import_data')
            settings.set_editor_property('generate_lightmap_u_vs', False)
            settings.set_editor_property('auto_generate_collision', False)
            settings.set_editor_property('vertex_color_import_option', ue.VertexColorImportOption.REPLACE)
            task.options = options
        tools.import_asset_tasks([task])
    data = assets.load_asset(path)
    assert isinstance(data, kind), name
    if ext == 'fbx':
        ue.log('TRAIL_MESH ' + name + ' ' + str(data.get_bounding_box()))
    else:
        ue.log('TRAIL_ASSET ' + name)
    return data


def paint(name, base, walking):
    if assets.does_asset_exist(dest+'/'+name):
        mat = assets.load_asset(dest+'/'+name)
        mel.delete_all_material_expressions(mat)
    else:
        mat = tools.create_asset(name, dest, ue.Material, ue.MaterialFactoryNew())
    mat.set_editor_property('two_sided', True)
    def node(kind, x, y, **values):
        part = mel.create_material_expression(mat, kind, x, y)
        for key, value in values.items():
            part.set_editor_property(key, value)
        return part

    def link(a, label, b, pin):
        assert mel.connect_material_expressions(a, label, b, pin), (label, pin)

    color = node(ue.MaterialExpressionTextureSampleParameter2D,-930,-300,parameter_name='Albedo',texture=base)
    assert mel.connect_material_property(color,'RGB',mp.MP_BASE_COLOR)
    rough = node(ue.MaterialExpressionConstant,-460,-60,r=.79 if walking else .41)
    assert mel.connect_material_property(rough,'',mp.MP_ROUGHNESS)
    metal = node(ue.MaterialExpressionConstant,-470,-180,r=.0 if walking else .37)
    assert mel.connect_material_property(metal,'',mp.MP_METALLIC)
    flare = node(ue.MaterialExpressionVectorParameter,-950,10,parameter_name='Edge',
                 default_value=ue.LinearColor(0.,0.,0.,1.))
    glow = node(ue.MaterialExpressionFresnel,-950,250,exponent=2.2,base_reflect_fraction=.095)
    rim = node(ue.MaterialExpressionMultiply,-440,210)
    link(flare,'',rim,'A')
    link(glow,'',rim,'B')
    assert mel.connect_material_property(rim,'',mp.MP_EMISSIVE_COLOR)
    if walking:
        colors = node(ue.MaterialExpressionVertexColor,-950,640)
        step = node(ue.MaterialExpressionAdd,-220,680)
        for pin, channel, y in [('A','R',520),('B','G',970)]:
            vector = node(ue.MaterialExpressionVectorParameter,-950,y,parameter_name='Step'+pin,
                          default_value=ue.LinearColor(0.,0.,0.,1.))
            leg = node(ue.MaterialExpressionMultiply,-490,y)
            link(colors,channel,leg,'A')
            link(vector,'',leg,'B')
            link(leg,'',step,pin)
        assert mel.connect_material_property(step,'',mp.MP_WORLD_POSITION_OFFSET)
    assert assets.save_loaded_asset(mat, only_if_is_dirty=False)
    ue.log('TRAIL_MAT ' + name)


textures = {}
for piece in ('ThornGreen','ThornDry','IronOne','RoundGuard'):
    textures[piece] = take('T_'+piece, 'jpg', ue.Texture2D)
    take(piece,'fbx',ue.StaticMesh)
for cue in ('BladeWind','BriarHit','BriarClaw','OakGuard','IronBell','LeafScatter','BriarWarn'):
    take(cue,'wav',ue.SoundWave)
paint('M_Thorn',textures['ThornGreen'],True)
paint('M_Forged',textures['IronOne'],False)
