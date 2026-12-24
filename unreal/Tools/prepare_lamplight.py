"""UE 5.9 scratch import. Derive an optional close-up material from M_Weave.

Run with -AllowCommandletRendering in a separate project containing
M_Weave and its textures. The dress rig stores bind X/Z (metres) in
the first UV pair. Use those coordinates for smooth falloff independent of camera distance and speech.
Keep the original material and all mesh geometry.
"""
import unreal as ue


def make():
    lib=ue.EditorAssetLibrary
    edit=ue.MaterialEditingLibrary
    base=lib.load_asset('/Game/Settlers/M_Weave')
    name='M_Lamplight'
    path='/Game/Settlers'
    if lib.does_asset_exist(path+'/'+name):
        raise FileExistsError(name)
    assert base
    item=ue.AssetToolsHelpers.get_asset_tools().duplicate_asset(name,path,base)
    assert item and item!=base

    # Leave the eyes, hems, hair, jewelry and other materials alone.
    mask="""
    float2 cm=abs(Pattern.xy)*100.;
    float edge=(1.-smoothstep(5.7,7.6,cm.x))*smoothstep(143.,148.,cm.y)*(1.-smoothstep(159.,162.,cm.y));
    float3 dye=saturate(ColorIn.rgb);
    float skinTone=smoothstep(.38,.77,dye.r)*smoothstep(.05,.18,dye.r-dye.b);
    float portrait=edge*skinTone*(1.-step(.04,Surface.y));
    float lips=(1.-smoothstep(.58,1.04,length(float2(cm.x*.389,(cm.y-150.54)*1.19))))*portrait;
    """
    def refine(pin,kind,extra):
        prop=getattr(ue.MaterialProperty,'MP_'+pin)
        src=edit.get_material_property_input_node(item,prop)
        assert src and src.get_outer()==item
        ins={str(x.get_editor_property('input_name')) for x in src.get_editor_property('inputs')}
        assert {'Pattern','ColorIn','Surface'}<=ins,ins
        code=src.get_editor_property('code').strip()
        assert code.count('return ')==1 and code.endswith(';')
        before,value=code[:-1].split('return ')
        src.set_editor_property('code',before+mask+kind+' original='+value+';\n'+extra)
    # Keep the warm colour in the cheeks when the frontal key moves in.
    # The lip edge follows the bind mesh through every vowel.
    refine('BASE_COLOR','float3',"""
        float3 sun=original*lerp(float3(1,1,1),float3(.83,.85,.88),portrait);
        float rose=lips*smoothstep(.20,.31,dye.r-dye.g);
        return sun*lerp(float3(1,1,1),float3(1.,.57,.66),rose);
    """)
    refine('ROUGHNESS','float','return lerp(original,max(original,.72),portrait);')
    refine('SPECULAR','float','return original*(1.-.41*portrait);')
    edit.layout_material_expressions(item)
    edit.recompile_material(item)
    assert lib.save_loaded_asset(item,only_if_is_dirty=False)
    ue.log('PORTRAIT ready')


make()
