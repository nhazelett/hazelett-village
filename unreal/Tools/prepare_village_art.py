"""Fit the approved Meshy models for the later tutorial days. Python only, no Blender.

Reads the original GLBs and writes one plain mesh and one colour texture for each
into the project's ignored Local folder. import_village_art.py takes it from there.
"""
import argparse
import json
import math
import re
from pathlib import Path
import struct

WIDTH={5121:('B',1),5123:('H',2),5125:('I',4),5126:('f',4)}
PARTS=dict(SCALAR=1,VEC2=2,VEC3=3,VEC4=4,MAT4=16)


def multiply(a,b):
    """Column-major 4x4, the way glTF stores them."""
    return [sum(a[r+4*k]*b[k+4*c] for k in range(4)) for c in range(4) for r in range(4)]


def move(m,v,w=1.):
    return tuple(m[r]*v[0]+m[r+4]*v[1]+m[r+8]*v[2]+m[r+12]*w for r in range(3))


def turn(axis,degrees,pivot):
    """Rotate about a line through the pivot."""
    a=math.radians(degrees)
    c,s=math.cos(a),math.sin(a)
    x,y,z=axis
    m=[c+x*x*(1-c),y*x*(1-c)+z*s,z*x*(1-c)-y*s,0,
       x*y*(1-c)-z*s,c+y*y*(1-c),z*y*(1-c)+x*s,0,
       x*z*(1-c)+y*s,y*z*(1-c)-x*s,c+z*z*(1-c),0,0,0,0,1]
    p=move(m,pivot,0.)
    m[12:15]=[pivot[i]-p[i] for i in range(3)]
    return m


class Model:
    def __init__(self,path):
        data=path.read_bytes()
        assert data[:4]==b'glTF',path
        size=struct.unpack_from('<I',data,12)[0]
        self.info=json.loads(data[20:20+size])
        self.data=data[28+size:]

    def view(self,index):
        v=self.info['bufferViews'][index]
        start=v.get('byteOffset',0)
        return self.data[start:start+v['byteLength']],v.get('byteStride')

    def read(self,index):
        a=self.info['accessors'][index]
        kind,width=WIDTH[a['componentType']]
        count=PARTS[a['type']]
        data,stride=self.view(a['bufferView'])
        at=a.get('byteOffset',0)
        step=stride or width*count
        rows=[struct.unpack_from(f'<{count}{kind}',data,at+i*step) for i in range(a['count'])]
        if a.get('normalized'):
            top=2**(8*width)-1
            rows=[tuple(v/top for v in row) for row in rows]
        return rows

    def matrices(self):
        nodes=self.info['nodes']
        found={}
        def visit(i,parent):
            n=nodes[i]
            m=n.get('matrix')
            if not m:
                x,y,z,w=n.get('rotation',(0,0,0,1))
                sx,sy,sz=n.get('scale',(1,1,1))
                m=[(1-2*(y*y+z*z))*sx,2*(x*y+z*w)*sx,2*(x*z-y*w)*sx,0,
                   2*(x*y-z*w)*sy,(1-2*(x*x+z*z))*sy,2*(y*z+x*w)*sy,0,
                   2*(x*z+y*w)*sz,2*(y*z-x*w)*sz,(1-2*(x*x+y*y))*sz,0,*n.get('translation',(0,0,0)),1]
            found[i]=multiply(parent,m)
            for child in n.get('children',()):visit(child,found[i])
        identity=[float(i%5==0) for i in range(16)]
        for root in self.info['scenes'][self.info.get('scene',0)]['nodes']:visit(root,identity)
        return found

    def albedo(self):
        material=self.info['materials'][0]['pbrMetallicRoughness']
        image=self.info['images'][self.info['textures'][material['baseColorTexture']['index']]['source']]
        assert image['mimeType']=='image/jpeg'
        return self.view(image['bufferView'])[0]


def relax(model,world,arms):
    """Lower a T-pose to a natural stand. Each entry is one joint, an axis and an angle."""
    nodes=model.info['nodes']
    names={n.get('name'):i for i,n in enumerate(nodes)}
    for name,axis,angle in arms:
        top=names['mixamorig:'+name]
        change=turn(axis,angle,world[top][12:15])
        todo=[top]
        while todo:
            i=todo.pop()
            world[i]=multiply(change,world[i])
            todo+=nodes[i].get('children',())


def strides(model,skin):
    """How far each joint swings: front left with back right, then the other pair."""
    rows=[]
    for j in skin['joints']:
        name=model.info['nodes'][j].get('name','')
        limb=re.match(r'(front|rear)(Toe|Foot|Horselink|Leg|Lwr)\.([LR])',name)
        weight=0. if not limb else 1. if limb[2] in ('Toe','Foot') else .8 if limb[2]=='Horselink' else .4
        rows.append((weight,0.) if limb and (limb[1]=='front')==(limb[3]=='L') else (0.,weight))
    return rows


def fit(source,name,height,destination,arms=(),walks=False):
    model=Model(source)
    world=model.matrices()
    if arms:relax(model,world,arms)
    points,normals,uvs,faces,steps=[],[],[],[],[]
    for index,node in enumerate(model.info['nodes']):
        if 'mesh' not in node:continue
        skin=model.info['skins'][node['skin']] if 'skin' in node else None
        if skin:
            inverse=model.read(skin['inverseBindMatrices'])
            bones=[multiply(world[j],inverse[k]) for k,j in enumerate(skin['joints'])]
        for part in model.info['meshes'][node['mesh']]['primitives']:
            at=part['attributes']
            first=len(points)
            rows=model.read(at['POSITION'])
            blend=list(zip(model.read(at['JOINTS_0']),model.read(at['WEIGHTS_0']))) if skin else None
            for i,(p,n) in enumerate(zip(rows,model.read(at['NORMAL']))):
                m=world[index]
                if blend:
                    joints,weights=blend[i]
                    total=sum(weights)
                    m=[sum(bones[j][k]*w for j,w in zip(joints,weights) if w)/total for k in range(16)]
                points.append(move(m,p))
                n=move(m,n,0.)
                length=math.hypot(*n) or 1.
                normals.append(tuple(v/length for v in n))
            if walks:
                swing=strides(model,skin)
                for joints,weights in blend:
                    total=sum(weights)
                    steps.append(tuple(sum(swing[j][k]*w for j,w in zip(joints,weights))/total for k in (0,1))+(0.,1.))
            uvs+=model.read(at['TEXCOORD_0'])
            faces+=[first+i for i, in model.read(part['indices'])]
    low=[min(p[k] for p in points) for k in range(3)]
    high=[max(p[k] for p in points) for k in range(3)]
    scale=height/(high[1]-low[1])
    centre=(low[0]+high[0])*.5,low[1],(low[2]+high[2])*.5
    if arms:
        # Stand a person on their hips, not on the middle of the outline.
        hips=world[next(i for i,n in enumerate(model.info['nodes']) if n.get('name')=='mixamorig:Hips')]
        centre=hips[12],low[1],hips[14]
    points=[tuple((p[k]-centre[k])*scale for k in range(3)) for p in points]
    write(destination/(name+'.glb'),name,points,normals,uvs,faces,steps)
    (destination/('T_'+name+'.jpg')).write_bytes(model.albedo())
    size=[(high[k]-low[k])*scale*100 for k in (0,2,1)]
    print(name,len(points),'vertices','%.0f x %.0f x %.0f cm'%tuple(size))


def write(path,name,points,normals,uvs,faces,steps=()):
    blobs=[struct.pack(f'<{len(points)*3}f',*(v for p in points for v in p)),
           struct.pack(f'<{len(points)*3}f',*(v for n in normals for v in n)),
           struct.pack(f'<{len(points)*2}f',*(v for t in uvs for v in t)),
           struct.pack(f'<{len(faces)}I',*faces)]
    if steps:blobs.append(struct.pack(f'<{len(steps)*4}f',*(v for s in steps for v in s)))
    views,start=[],0
    for blob,target in zip(blobs,(34962,34962,34962,34963,34962)):
        views.append(dict(buffer=0,byteOffset=start,byteLength=len(blob),target=target))
        start+=len(blob)
    n=len(points)
    info=dict(asset=dict(version='2.0',generator='Hazelett Village'),scene=0,scenes=[dict(nodes=[0])],
        nodes=[dict(mesh=0,name=name)],
        meshes=[dict(name=name,primitives=[dict(attributes=dict(POSITION=0,NORMAL=1,TEXCOORD_0=2),indices=3)])],
        accessors=[dict(bufferView=0,componentType=5126,count=n,type='VEC3',
                        min=[min(p[k] for p in points) for k in range(3)],max=[max(p[k] for p in points) for k in range(3)]),
                   dict(bufferView=1,componentType=5126,count=n,type='VEC3'),
                   dict(bufferView=2,componentType=5126,count=n,type='VEC2'),
                   dict(bufferView=3,componentType=5125,count=len(faces),type='SCALAR')],
        bufferViews=views,buffers=[dict(byteLength=start)])
    if steps:
        # Read by the walking material, like the Thornlings' painted feet.
        info['accessors'].append(dict(bufferView=4,componentType=5126,count=n,type='VEC4'))
        info['meshes'][0]['primitives'][0]['attributes']['COLOR_0']=4
    text=json.dumps(info,separators=(',',':')).encode()
    text+=b' '*(-len(text)%4)
    body=b''.join(blobs)
    path.write_bytes(b'glTF'+struct.pack('<II',2,28+len(text)+len(body))+struct.pack('<I',len(text))+b'JSON'+text+
        struct.pack('<I',len(body))+b'BIN\0'+body)


# Name in Unreal, original, height in metres. The Old Stump is scaled up again in the fight.
PROPS=(
    ('ThornElder','creatures/old_stump',.8),
    ('ThornWisp','creatures/wisp_lantern',.78),
    ('NamingPavilion','buildings/naming_pavilion',4.2),
    ('TortoiseTower','characters/tortoise_tower',4.3),
    ('CrackedMatch','magic/test_match',.05),
    ('LonelyWhistle','magic/test_whistle',.072),
    ('StubbornSeed','magic/test_seed',.14),
    ('SlowCandle','magic/test_candle',.19),
)
WALKERS=(
    ('ThornMossback','creatures/mossback',1.45),
    ('ThornMossbare','creatures/mossback_bare',1.45),
)
# The models face +Z. A person's left hand is on +X.
DOWN=(('LeftArm',(0,0,1),-67),('RightArm',(0,0,1),67),('LeftForeArm',(1,0,0),-14),('RightForeArm',(1,0,0),-14))
PEOPLE=(
    ('GuestEzgi','characters/ezgi',1.72,DOWN),
    ('GuestAmbrose','characters/ambrose',1.81,(('LeftForeArm',(1,0,0),-24),('RightForeArm',(1,0,0),-24))),
)

if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('meshy',type=Path,help='the original game/art/meshy folder')
    parser.add_argument('destination',type=Path,help='<project>/Local/Village')
    args=parser.parse_args()
    args.destination.mkdir(parents=True,exist_ok=True)
    for name,source,height in PROPS:fit(args.meshy/(source+'.glb'),name,height,args.destination)
    for name,source,height in WALKERS:fit(args.meshy/(source+'.glb'),name,height,args.destination,walks=True)
    for name,source,height,arms in PEOPLE:fit(args.meshy/(source+'.glb'),name,height,args.destination,arms)
