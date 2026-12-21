"""UE Python commandlet. Build a local lane variant from the project's glen material.

Keep the original terrain and its normal and roughness expressions intact.
The dirt and cart ruts use the same world-space grain as the campfire and
northern trail. Re-run when moving lots or changing the street in village.json.
"""
import json
import math
from pathlib import Path


def point(x, y):
    return f'float2({x:.5f},{y:.5f})'


def lane(plan):
    area=plan['district']
    x,y,_=area['at_cm']
    west=(x-area['half_depth_cm'])/100
    width=area['road_width_cm']/200
    lines=[
        '// Village Lane, in metres. Ease the bends out inside the street.',
        f'float laneSide=p.y-({y/100:.4f})-(.40*sin(p.x*.19)+.18*sin(p.x*.43))*',
        f'    smoothstep({(x+area["half_depth_cm"])/100-5:.3f},{(x+area["half_depth_cm"])/100+9:.3f},p.x);',
        f'float laneAlong=max(({west:.4f})-p.x,p.x+3.1);',
        f'float lane=max(abs(laneSide)-{width:.4f}+.13*sin(p.x*.91),laneAlong);',
        'float yard=lane;',
    ]
    for lot in plan['lots']:
        if lot['id']=='old_shed':
            continue
        angle=math.radians(lot['facing'])
        depth=lot['footprint_cm'][0]/200
        def local(d):
            return lot['at_cm'][0]/100+d*math.cos(angle),lot['at_cm'][1]/100+d*math.sin(angle)
        door=local(depth+plan['door_clearance_cm']/100)
        end=(door[0],y/100)
        for a,b,radius in [(local(depth-.1),door,.91),(door,end,.7)]:
            dx,dy=b[0]-a[0],b[1]-a[1]
            length=dx*dx+dy*dy
            if length<.01:
                continue
            lines.extend(['{',f'    float2 q=p-{point(*a)},d={point(dx,dy)};',
                   f'    yard=min(yard,length(q-d*saturate(dot(q,d)/{length:.6f}))-{radius:.3f});','}'])
    lines.extend([
        'bush=min(bush,yard+edge*.66);',
        'float laneRut=(1-smoothstep(.025,.21,abs(abs(laneSide+.044*(b-.5))-.81)))*',
        '    (1-smoothstep(-2.,0.,laneAlong))*(.45+.55*a);',
    ])
    return '\n'.join(lines)


def extend(old, plan):
    path='float path='
    wheel='float3 meadow='
    if old.count(path)!=1 or old.count(wheel)!=1 or 'float bush=' not in old:
        raise ValueError('Unrecognised glen shader. No asset changed.')
    return old.replace(path,lane(plan)+'\n'+path).replace(wheel,'wheel=max(wheel,laneRut);\n'+wheel)


def build():
    import unreal
    directory='/Game/Firelight/Land/'
    src,dst=directory+'M_Glen',directory+'M_GlenLane'
    assets=unreal.EditorAssetLibrary
    editor=unreal.MaterialEditingLibrary
    def ground(material):
        nodes=[n for n in editor.get_material_expressions(material) if isinstance(n,unreal.MaterialExpressionCustom)
               and 'float bush=' in n.get_editor_property('code')]
        if len(nodes)!=1:
            raise ValueError('Expected exactly one glen colour expression.')
        return nodes[0]
    plan=json.loads((Path(unreal.Paths.project_dir())/'World/village.json').read_bytes())
    source=ground(assets.load_asset(src)).get_editor_property('code')
    code=extend(source,plan)
    if assets.does_asset_exist(dst):
        target=assets.load_asset(dst)
        if '// Village Lane, in metres.' not in ground(target).get_editor_property('code'):
            raise ValueError('Unrecognised destination. No asset changed.')
    else:
        target=assets.duplicate_asset(src,dst)
    ground(target).set_editor_property('code',code)
    # The cooker compiles this material for each target RHI. The asset
    # writer also runs under -nullrhi on a machine without a renderer.
    if not assets.save_loaded_asset(target,False) or ground(assets.load_asset(src)).get_editor_property('code')!=source:
        raise RuntimeError('Failed to verify lane material')
    unreal.log('LANE PASS glen original preserved and approaches prepared')


if __name__=='__main__':
    build()
