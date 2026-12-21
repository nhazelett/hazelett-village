"""Create the soft, unlit smoke material for the Firelight forge in UE Python."""
import unreal


def build():
    folder='/Game/Firelight/Land'
    name='M_HearthWisp'
    path=folder+'/'+name
    assets=unreal.EditorAssetLibrary
    editor=unreal.MaterialEditingLibrary
    if assets.does_asset_exist(path):
        raise ValueError('The chimney material already exists. No changes made.')
    mat=unreal.AssetToolsHelpers.get_asset_tools().create_asset(name,folder,unreal.Material,unreal.MaterialFactoryNew())
    mat.set_editor_property('blend_mode',unreal.BlendMode.BLEND_TRANSLUCENT)
    mat.set_editor_property('shading_model',unreal.MaterialShadingModel.MSM_UNLIT)

    def node(kind,x,y,**properties):
        result=editor.create_material_expression(mat,kind,x,y)
        for key,value in properties.items():
            result.set_editor_property(key,value)
        return result

    tint=node(unreal.MaterialExpressionVectorParameter,-410,-150,
              parameter_name='Tint',default_value=unreal.LinearColor(.35,.29,.235,1.))
    rim=node(unreal.MaterialExpressionFresnel,-890,50,exponent=.22,base_reflect_fraction=0.)
    middle=node(unreal.MaterialExpressionOneMinus,-625,50)
    density=node(unreal.MaterialExpressionScalarParameter,-625,260,
                 parameter_name='Density',default_value=.17)
    fade=node(unreal.MaterialExpressionMultiply,-325,105)
    link=editor.connect_material_expressions
    output=editor.connect_material_property
    if not (link(rim,'',middle,'') and link(middle,'',fade,'A') and link(density,'',fade,'B') and
            output(tint,'',unreal.MaterialProperty.MP_EMISSIVE_COLOR) and
            output(fade,'',unreal.MaterialProperty.MP_OPACITY)):
        raise RuntimeError('A smoke material pin was not connected')
    if not assets.save_loaded_asset(mat,False):
        raise RuntimeError('Material was not saved')
    unreal.log('CHIMNEY PASS created soft smoke material')


if __name__=='__main__':
    build()
