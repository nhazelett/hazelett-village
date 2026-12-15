"""Original frontier kit. Run from repo root in Blender 5.3 Python."""
import bpy, math, random
from pathlib import Path
from mathutils import Vector
b=bpy
b.ops.wm.read_factory_settings(use_empty=True)
rng=random.Random(321)
out=Path("game/art/ashgrove")
out.mkdir(exist_ok=True,parents=True)
mats={}
shapes={}
wood="78442c"; oak="ba7744"; trim="e0ae67"; iron="39404a"; black="28212a"; brass="da9537"
def part(loc,dims,color,rot=(0,0,0),kind=0):
    key=(color,kind)
    if key not in shapes:
        if kind:
            b.ops.mesh.primitive_cylinder_add(vertices=kind,radius=.5,depth=1)
        else:b.ops.mesh.primitive_cube_add(size=1)
        o=b.context.object
        m=mats.setdefault(color,b.data.materials.new(color))
        m.diffuse_color=tuple((v/255)**2.2 for v in bytes.fromhex(color))+(1,)
        m.node_tree.nodes.get("Principled BSDF").inputs["Base Color"].default_value=m.diffuse_color
        o.data.materials.append(m)
        shapes[key]=o.data
    else:
        o=b.data.objects.new(color,shapes[key])
        b.context.collection.objects.link(o)
    o.location=loc;o.scale=dims;o.rotation_euler=rot
    return o
def pole(a,z,d,c):
    v=Vector(z)-Vector(a)
    p=part((Vector(a)+Vector(z))/2,(d,d,v.length),c,kind=8)
    p.rotation_euler=v.to_track_quat("Z","Y").to_euler()
def save(name):
    b.ops.export_scene.gltf(filepath=str((out/(name+".glb")).resolve()),export_format="GLB",export_yup=True,export_animations=False,export_cameras=False,export_extras=False)
    for o in list(b.context.scene.objects):b.data.objects.remove(o,do_unlink=True)
def house(x,y,ruin=False,band=False,closed=False):
    for s in [-1,1]:
        for j in [-1,1]:
            h=2.75 if not ruin else (1 if j==-1 else 2.12)
            part((x*s,y*j,h/2),(.22,.22,h),wood)
            part((x*s,y*j,.21),(.34,.34,.46),"706562")
            if not ruin:
                pole((x*s,y*j,1.93),((x-.83)*s,y*j,2.71),.16,oak)
        if not ruin:
            part((x*s,0,2.7),(.27,2*y+.44,.28),oak)
            for j in [-1,1]:
                pole((0,j*y,3.98),(x*s,j*y,2.66),.17,trim)
            slope=math.atan(1.3/x)
            for i in range(7):
                t=(i+.5)/6
                part((x*s*t,0,4.06-t*1.3),(x/6/math.cos(slope)+.13,2*y+.91,.115),["814330","914631","a65234"][i%3],(0,s*slope,0))
            for j in [-1,1]:
                pole((0,j*(y+.46),4.12),(s*x*1.18,j*(y+.46),2.59),.15,wood)
    if not ruin:
        part((0,0,4.14),(.19,2*y+1,.19),wood)
        for j in [-1,1]:
            part((0,y*j,2.69),(2*x+.4,.25,.26),wood)
    if band:
        for i in range(12):
            h=.115+i*.22
            part((0,y,h),(2*x,.14,.211),oak)
            for s in [-1,1]:
                part((s*x,0,h),(.14,2*y,.211),oak)
                if closed:part((s*(x+.68)/2,-y,h),(x-.68,.14,.211),oak)
        if closed:
            for s in [-1,1]:
                part((1.65*s,-y-.105,1.53),(.98,.08,1.17),trim)
                for j in [-1,1]:
                    for k in [-1,1]:part((1.65*s+j*.21,-y-.16,1.53+.25*k),(.36,.06,.44),"f6bd5a")
                part((s*.68,-y-.11,1.2),(.15,.22,2.4),wood)
            part((0,-y,2.45),(1.6,.25,.21),wood)
            part((0,-y-.16,.07),(1.9,.8,.14),wood)
            for i in range(5):part((0,-y,2.95+.22*i),(x*(1.6-i*.32),.14,.212),oak)
            for x0,h in [(-.25,.32),(0,.55),(.25,.32)]:part((x0,-y-.14,3.3),(.13,.11,h),brass)
for broken in (True,False):
    house(2.6,1.7,broken)
    for i in range(8 if broken else 19):
        n=5 if i<6 else 3
        for k in range(n):
            if broken and i>3 and k<i-3:continue
            if 3<=i<=5 and k in (1,2,3):continue
            part(((k-(n-1)/2)*.465+.66,1,(i+.5)*.265),(.452,1.2,.254),rng.choice(["6b6360","958372","826e66","837672"]),(0,0,rng.uniform(-.04,.04)))
    if broken:
        for i in range(12):part((rng.uniform(-2,2),rng.uniform(-1.55,.3),.16),(.45,.24,.28),"73635a",(0,.14,rng.uniform(0,3)))
        pole((-2.6,-1.7,1.04),(1.75,-1,.1),.18,wood)
    else:
        part((.66,1,5.04),(1.64,1.46,.27),iron)
        part((.66,.5,1.18),(1.46,.51,.86),black)
        part((.66,.02,.82),(2.4,.86,.18),iron)
        part((-1.48,-1.05,.38),(.76,.76,.76),wood,kind=10)
        for z,w,d in [(.8,.69,.44),(.92,.42,.31),(1.09,.91,.39)]:part((-1.48,-1.05,z),(w,d,.18),iron)
        for z in [.14,.62]:part((-1.48,-1.05,z),(.8,.8,.07),iron,kind=10)
    save("ruin" if broken else "smithy")
for closed in [False,True]:
    house(2.8,2.2,band=True,closed=closed)
    save("band_home" if closed else "band_roof")
for i in range(7):
    part((0,0,.045*i),(.62+.05*(i%2),1+.04*(i%2),.05),oak if i in (0,6) else [wood,black][i%2],kind=10)
pole((0,.32,.15),(0,.88,.15),.14,brass)
for h in [0,.27]:pole((0,0,h),(0,-.92,h),.086,oak)
save("bellows")
pole((0,0,0),(0,0,1.88),.047,iron)
for z,w,h in [(.52,.73,.68),(.84,.45,.58),(1.09,.59,.54)]:
    for y,d,c in [(0,.25,"8d3822"),(-.13,.031,trim),(-.15,.022,"b95926")]:
        part((0,y,z),(w,h,d),c,(math.pi/2,0,0),16)
part((0,-.17,1.49),(.118,.084,1.06),black)
part((0,-.21,.56),(.32,.07,.06),trim)
for j in range(4):
    x=(j-1.5)*.024
    pole((x,-.261,.34),(x,-.227,1.98),.009,trim)
    part(((-1)**j*.106,-.17,1.78+j*.064),(.125,.07,.048),brass)
for s in [-1,1]:
    pole((s*.19,-.17,.58),(s*.135,-.17,.89),.03,black)
save("bass")
