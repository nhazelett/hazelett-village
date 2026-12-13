"""Add reversible Delver facial shapes to the two finished human Workshop files."""
from pathlib import Path
import sys

import numpy as np
from build_fits import Glb, Tailor, encode, fade, require


class Face(Tailor):
    def __init__(self, sex):
        self.key = sex
        self.seam = 1.57335 if sex == "F" else 1.56235

    def warp(self, pos):
        x, y, z = pos.T
        r = abs(x)
        front = fade(.004,.06,z)*(1-fade(.065,.108,r))*fade(self.seam+.001,1.604,y)
        jaw = 1-fade(1.626,1.682,y)
        cheek = np.exp(-((y-1.668)/.024)**2)*fade(.016,.05,r)
        nose = (1-fade(.01,.031,r))*np.exp(-((y-1.668)/.025)**2)
        brow = np.exp(-((y-1.721)/.014)**2)*(1-fade(.048,.072,r))
        dx = x*(.19*jaw+.10*cheek+.39*nose+.037*brow)
        dz = .007*jaw+.006*cheek+.009*nose+.009*brow
        dy = -.004*jaw-.003*brow+.002*nose
        return pos+front[:,None]*np.column_stack((dx,dy,dz))


def protect_edges(model, surface, xyz, delta):
    # Keep thin eyelid triangles facing outward. Project the offset onto
    # the safe side of each signed-area constraint across all UV splits.
    tri = model.array(surface["indices"]).reshape(-1,3)
    motions = [model.array(t["POSITION"]) for t in surface["targets"][:2]]
    _, group = np.unique(xyz,axis=0,return_inverse=True)
    group = group.reshape(-1)

    def normal(p):
        a,b,c = p[tri].transpose(1,0,2)
        return np.cross(b-a,c-a)

    ref = normal(xyz.astype(float))
    ref /= np.maximum(1.e-16,np.linalg.norm(ref,axis=1,keepdims=True))
    for _ in range(40):
        count = 0
        for blink in (0.,.5,1.):
            for smile in (0.,.5,1.):
                base = xyz.astype(float)+motions[0]*blink+motions[1]*smile
                area = (normal(base+delta)*ref).sum(axis=1)
                for idx in np.flatnonzero(area<=0):
                    face = tri[idx]
                    pts = (base[face]+delta[face])
                    grad = np.cross(np.roll(pts,-1,axis=0)-np.roll(pts,1,axis=0),ref[idx])
                    change = -1.3*area[idx]*grad/(grad*grad).sum()
                    for k,d in zip(face,change):
                        delta[group==group[k]] += d
                    count += 1
        if not count:
            return
    raise ValueError("Review facial expression winding")


def bake(src, dest, sex):
    model = Glb(src)
    doc = model.doc
    data = bytearray(model.buffer)
    sculpt = Face(sex)

    def append(values):
        a = np.asarray(values,dtype="<f4")
        data.extend(bytes(-len(data)%4))
        doc["bufferViews"].append(dict(buffer=0,byteOffset=len(data),byteLength=a.nbytes))
        doc["accessors"].append(dict(bufferView=len(doc["bufferViews"])-1,componentType=5126,
                                     type="VEC3",count=len(a),min=a.min(0).tolist(),max=a.max(0).tolist()))
        data.extend(a.tobytes())
        return len(doc["accessors"])-1

    for mesh in doc["meshes"]:
        if not mesh["name"].startswith(("Head","Beard")):
            continue
        names = mesh.setdefault("extras",{}).setdefault("targetNames",[])
        require("Delver" not in names,"Use fresh human Workshop files")
        names.append("Delver")
        mesh.setdefault("weights",[]).append(0.)
        for surface in mesh["primitives"]:
            xyz, normal = [model.array(surface["attributes"][k]) for k in ("POSITION","NORMAL")]
            q,n = sculpt.transform(xyz,normal)
            require(np.array_equal(q[xyz[:,1]<=sculpt.seam],xyz[xyz[:,1]<=sculpt.seam]),"Neck moved")
            delta = q-xyz
            if mesh["name"].startswith("Head"):
                protect_edges(model,surface,xyz,delta)
            surface.setdefault("targets",[]).append(dict(POSITION=append(delta),NORMAL=append(n-normal)))
    doc["buffers"][0]["byteLength"] = len(data)
    dest.write_bytes(encode(doc,bytes(data)))


if __name__=="__main__":
    source, target = map(Path,sys.argv[1:])
    require(source.resolve()!=target.resolve(),"Use separate output")
    target.mkdir(exist_ok=True,parents=True)
    for sex in "MF":
        name = f"Workshop_{sex}.glb"
        bake(source/name,target/name,sex)
