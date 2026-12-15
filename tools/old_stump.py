"""Hazelett Village. Original old hollow oak. Blender --background --python tools/old_stump.py."""
import bpy, random, sys
from math import cos,sin,tau,pi
from mathutils import Vector as V
from pathlib import Path
bpy.ops.wm.read_factory_settings(use_empty=True)
R=random.Random(714)
rand=R.uniform
palette=['251c21','39282a','51332a','744931','92603d','af7547','d89b59','524030','36472d','5a7236','95a450','cc7437','ffb24a','ffe276','1b1419','63764a']
mats=[]
for n,c in enumerate(palette):
    m=bpy.data.materials.new('Oak'+str(n))
    m.use_nodes=True
    bs=m.node_tree.nodes.get('Principled BSDF')
    col=[(x/255)**2.2 for x in bytes.fromhex(c)]+[1.]
    bs.inputs['Base Color'].default_value=col
    bs.inputs['Roughness'].default_value=.86
    if n in [12,13]:
        bs.inputs['Emission Color'].default_value=col
        bs.inputs['Emission Strength'].default_value=3.8
    mats.append(m)
def begin():
    global vs,faces,colors
    vs=[];faces=[];colors=[]
def close(name,origin=(0,0,0)):
    me=bpy.data.meshes.new(name)
    me.from_pydata([V(p)-V(origin) for p in vs],[],faces)
    used=sorted(set(colors))
    for i in used:me.materials.append(mats[i])
    for p,c in zip(me.polygons,colors):p.material_index=used.index(c)
    me.update()
    ob=bpy.data.objects.new(name,me)
    bpy.context.collection.objects.link(ob)
    ob.location=origin
    bpy.context.view_layer.objects.active=ob
    ob.select_set(True)
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode='OBJECT')
    ob.select_set(False)
def vert(p):
    vs.append(p)
    return len(vs)-1
def face(idx,col):
    faces.append(idx);colors.append(col)
def bridge(a,b,cols):
    for j in range(len(a)):
        face([a[j-1],a[j],b[j],b[j-1]],cols[j%len(cols)])
def limb(points,rs,cols,n=7):
    pts=list(map(V,points))
    ref=V((0,0,1)) if abs((pts[1]-pts[0]).normalized().z)<.84 else V((0,1,0))
    for i,(p,r) in enumerate(zip(pts,rs)):
        normal=(pts[min(len(pts)-1,i+1)]-pts[max(i-1,0)]).normalized()
        u=normal.cross(ref).normalized();ref=u.cross(normal).normalized()
        loop=[vert(p+(u*cos(tau*j/n)+ref*sin(tau*j/n))*r) for j in range(n)]
        if i:bridge(prev,loop,cols)
        else:face(loop[::-1],cols[0])
        prev=loop
    face(prev,cols[-1])
def mass(x,y,z,w,d,h,col,n=8):
    for i,(dz,sz) in enumerate([(-1,.18),(-.32,.95),(.34,1),(.86,.57),(1,.11)]):
        loop=[vert((x+w*sz*cos(tau*j/n+.16*i)*rand(.87,1.1),y+d*sz*sin(tau*j/n+.16*i),z+dz*h)) for j in range(n)]
        if i:bridge(prev,loop,[col+int(i>2)])
        else:face(loop[::-1],col)
        prev=loop
    face(loop,col+1)
def radial(a,r,z):return (r*cos(a),r*sin(a),z)
bark=[1,2,3,4,3,2,1]
begin()
for i in range(14):
    a=tau*i/14+rand(-.12,.12);bend=rand(-.32,.32);length=rand(1.45,2.42)
    pts=[radial(a,.52,rand(.62,1.31)),radial(a,.84,.51),radial(a+bend,length*.64,.25),radial(a+bend*.6,length,.11),radial(a+bend*1.3,length+.39,-.13)]
    limb(pts,[.32,.36,.245,.101,.01],bark)
    limb([pts[1],radial(a+bend+.02,length*.64,.48),radial(a+bend*.7,length,.18)],[.135,.065,.003],[3,4,5,3,2],5)
    limb([pts[2],radial(a-.34,length*.84,.19),radial(a-.47,length+.14,-.1)],[.13,.08,.01],bark)
    if i%2==0:mass(*radial(a,.9,.56),.36,.29,.21,8)
close("Buttress")
begin()
N=54
jag=[rand(-.13,.17)+.15*sin(i*.39)+(.54 if i in (7,8,21,32,49) else 0) for i in range(N)]
flute=[rand(-.09,.05)-.096*(j%3==0) for j in range(N)]
for k,(z,r,rough) in enumerate([(.03,1.15,0),(.62,1.04,0),(1.28,.88,0),(2.05,.93,0),(2.69,1,.3),(3.12,1.06,1),(3.10,.85,.77),(3.03,.69,.64),(2.98,.63,.60),(2.90,.51,.54),(2.19,.31,0)]):
    row=[vert(radial(tau*j/N+.06*sin(z*2+j*.26),r+flute[j]*(1 if k<6 else .32),z+rough*jag[j])) for j in range(N)]
    if k:bridge(old,row,([1,2,4,3,2,3,4,3,1] if k<=5 else [[5,6,5],[4],[6],[3],[0]][k-6]))
    else:face(row[::-1],1)
    old=row
face(old,14)
for i in range(32):
    a=tau*i/32
    z=rand(2.35,3.14)
    limb([radial(a,1.1,.24),radial(a+.1,1,.85),radial(a-.02,.89,1.55),radial(a+.07,.95,2.25),radial(a,1.02,z)],[.08,.105,.079,.083,.01],[1,2,3,4,4,3,1])
    if i%3==1:
        mass(*radial(a,.96,z-.16),.27,.25,.24,8)
        for j in range(4):
            mass(*radial(a+.09*j,1.03,z-.24+rand(-.11,.14)),.14,.17,.13,9)
        limb([radial(a,1.13,z-.12),radial(a+.1,1.14,z-.55),radial(a+.09,1.11,z-.78)],[.068,.03,.003],[8,9,8],5)
# Recessed split in the heartwood and heavy brows.
for s in [-1,1]:
    limb([(s*.10,-1.03,1.91),(s*.33,-1.04,2.02),(s*.64,-.85,2.17),(s*.82,-.59,2.36)],[.11,.23,.16,.01],[14,0,14,14])
    limb([(s*.11,-1.15,1.98),(s*.33,-1.25,2.035),(s*.56,-1.13,2.15)],[.009,.073,.009],[12,13,12],6)
    limb([(s*.04,-1.08,2.01),(s*.34,-1.11,2.28),(s*.73,-.91,2.49),(s*.93,-.72,2.84)],[.09,.19,.16,.008],bark)
    limb([(s*.07,-1.04,1.08),(s*.42,-1.05,1.67),(s*.69,-.85,1.97),(s*.97,-.51,2.06)],[.04,.19,.15,.012],bark)
    for j in range(4):
        x=.27+.14*j
        limb([(s*x,-1.07+.053*j,1.78+.07*j),(s*(x-.06),-1.1+.054*j,1.34-.09*j),(s*(x+.08),-1.03+.03*j,.5+.13*j)],[.11,.13,.006],[2,3,4,3,1])
    a=.36 if s>0 else 2.84
    limb([radial(a,.75,2.18),radial(a,1.35,2.79),radial(a,1.48,3.4),radial(a,1.9,3.67),radial(a,2.1,4.18 if s<0 else 3.77)],[.34,.24,.17,.096,.019],bark)
    limb([radial(a,1.45,3.14),radial(a-.24,1.3,3.74),radial(a-.41,1.45,4.1)],[.13,.088,.005],bark)
    for j in range(5):
        mass(*radial(a-.11*j,1.34+.073*j,2.75+.12*j),.19,.21,.078,5)
limb([(0,-1.14,2.34),(.02,-1.13,1.87),(-.09,-1.15,1.52),(.02,-1.15,1.12),(-.09,-1.16,.97)],[.006,.028,.077,.031,.003],[11,12,11],5)
for i in range(14):
    a=rand(.1,3.05)
    mass(*radial(a,.84,3.03+.13*sin(a*6)),.32,.28,.23,8)
close('Heartwood',(0,0,.38))
for s in (-1,1):
    begin()
    elbow=(s*1.73,-.24,1.76)
    wrist=(s*1.99,-.79,1.12)
    limb([(s*.74,0,2.21),(s*1.25,-.11,2.18),elbow,wrist],[.32,.46,.36,.29],bark,10)
    for i in range(7):
        d=sin(i*.89);y=cos(i*.89)
        limb([(s*.82,-.15,2.3),(s*1.29,-.11+.38*y,2.2+.39*d),(s*(1.71+.23*d),-.25+.34*y,1.78+.17*d),(s*(1.99+.23*d),-.79+.18*y,1.09+.11*d)],[.07,.115,.098,.036],[2,3,4,2,1],5)
    for j in range(4):
        x=1.68+j*.19
        limb([wrist,(s*x,-1.03,1),(s*(x+.13),-1.27,.61+.07*j),(s*x,-1.48,.41+.06*j)],[.15,.15,.093,.009],bark)
    for i in range(8):mass(s*rand(1.18,1.57),rand(-.49,.12),rand(2.21,2.46),.25,.23,.135,8)
    close("ReachLeft" if s<0 else "ReachRight",(s*.8,0,2.12))
path=Path(sys.argv[sys.argv.index('--')+1]) if '--' in sys.argv else Path('game/art/ashgrove/old_stump.glb')
bpy.ops.export_scene.gltf(filepath=str(path.resolve()),export_format='GLB',export_yup=True,export_normals=True,export_apply=True)
