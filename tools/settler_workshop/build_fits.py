"""Fit the v2 private workshop wardrobe to six additional calibrated motion rigs.

Usage: python build_fits.py <rigs/Characters> <workshop/Characters>
Only reads original files. The outputs are compact overlays without any maps or heads.
"""
import argparse
from copy import deepcopy
from pathlib import Path
import sys
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "animation_studio" / "pipeline"))
from glb import Glb, encode, require

# Tailoring landmarks in millimetres, measured on HV_{M,F} reference bodies
# in the bind pose. Smooth the measurements across anatomical folds to keep
# the garment drape. A single warp is used for cloth, skin and every trim.
# Each entry has half-width ratio, front and rear depth deltas (mm).
HEIGHT = [710, 870, 945, 990, 1040, 1100, 1170, 1235, 1290, 1340, 1400, 1460, 1510, 1565]
PROFILES = {
    "M_Muscular": [
        (1.065,32,8),(1.065,45,-4),(1.055,47,-8),(1.06,48,-10),
        (1.075,48,-11),(1.075,46,-12),(1.105,43,-4),(1.156,46,2),
        (1.19,45,7),(1.215,43,9),(1.196,43,13),(1.16,36,15),(1.14,23,18),(1.12,9,18)],
    "M_Large": [
        (1.25,23,60),(1.26,37,63),(1.295,55,59),(1.33,88,58),
        (1.385,119,60),(1.47,126,64),(1.44,111,59),(1.34,90,52),
        (1.307,63,54),(1.295,42,61),(1.29,38,64),(1.283,34,62),(1.26,19,54),(1.24,8,45)],
    "M_Petite": [
        (.92,2,1),(.91,5,-6),(.90,6,-12),(.89,4,-16),(.875,4,-16),
        (.88,1,-13),(.90,-3,-9),(.92,-6,-10),(.92,-8,-13),(.92,-9,-16),
        (.91,-10,-18),(.90,-15,-20),(.91,-14,-20),(.93,-8,-14)],
    "F_Muscular": [
        (1.12,14,5),(1.115,15,14),(1.11,15,17),(1.11,17,20),
        (1.11,18,23),(1.09,15,21),(1.085,7,10),(1.085,5,12),(1.11,8,19),
        (1.12,13,21),(1.14,21,25),(1.135,24,27),(1.125,18,26),(1.11,8,20)],
    "F_Large": [
        (1.52,60,65),(1.52,77,84),(1.50,97,82),(1.52,118,83),
        (1.55,124,82),(1.56,111,77),(1.57,98,65),(1.48,88,58),
        (1.45,94,63),(1.425,91,64),(1.39,76,60),(1.355,57,56),(1.31,35,50),(1.27,16,40)],
    "F_Petite": [
        (.91,-8,-5),(.91,-9,-7),(.91,-9,-7),(.91,-9,-7),(.91,-9,-6),
        (.91,-9,-5),(.92,-9,-4),(.93,-10,-3),(.93,-12,-4),(.93,-16,-5),
        (.935,-21,-6),(.934,-20,-7),(.95,-16,-7),(.96,-9,-5)],
}
# Radial scaling at deltoid, biceps, forearm, wrist, palm, then at boot,
# calf, knee and thigh. The joints themselves follow the actual donor.
LIMBS = {
    "M_Muscular": (1.39,1.43,1.26,1.13,1.05, 1.08,1.18,1.08,1.09),
    "M_Large":    (1.55,1.53,1.39,1.21,1.09, 1.19,1.43,1.32,1.24),
    "M_Petite":   (.90,.87,.84,.92,.93, .94,.93,.92,.92),
    "F_Muscular": (1.25,1.28,1.19,1.11,1.04, 1.07,1.20,1.14,1.14),
    "F_Large":    (1.62,1.68,1.52,1.32,1.12, 1.30,1.56,1.62,1.57),
    "F_Petite":   (.89,.86,.84,.89,.93, .92,.91,.91,.91),
}


def fade(lo, hi, x):
    u = np.clip((x - lo) / (hi - lo), 0., 1.)
    return u*u*(3.-2.*u)


def curve(x, knots, values):
    """Local Hermite interpolation. Avoid oscillation outside the end knots."""
    k = np.array(knots, dtype=float)
    v = np.array(values, dtype=float)
    d = np.gradient(v, k)
    d[[0,-1]] = 0
    i = np.clip(np.searchsorted(k, x)-1, 0, len(k)-2)
    span = k[i+1]-k[i]
    u = np.clip((x-k[i])/span, 0, 1)
    return (v[i] + (v[i+1]-v[i])*u*u*(3-2*u)
            + u*(1-u)*span*((1-u)*d[i] - u*d[i+1]))


def joints(obj):
    skin = obj.doc["skins"][0]
    matrices = np.linalg.inv(obj.array(skin["inverseBindMatrices"]).reshape(-1,4,4).transpose(0,2,1))
    return {obj.doc["nodes"][n]["name"]: matrix[:3,3].astype(float)*1000
            for n, matrix in zip(skin["joints"], matrices)}


class Tailor:
    def __init__(self, pattern, donor, key):
        self.src = joints(pattern)
        self.dst = joints(donor)
        require(list(self.src) == list(self.dst), "Joint index mismatch")
        for bone in ["Head","neck_01"]:
            require(np.allclose(self.src[bone], self.dst[bone], atol=.001), "Check shared neck")
        self.key = key

    def warp(self, pos):
        x,y,z = pos.T*1000
        ax = np.abs(x)
        s,d = self.src,self.dst
        radii = LIMBS[self.key]
        wide, front, back = [curve(y, HEIGHT, col) for col in zip(*PROFILES[self.key])]
        # Leave the throat and shared neck boundary exactly in place.
        neck = 1.-fade(1465,1558,y)*(1.-fade(106,219,ax))
        tx = ax*(1.+(wide-1.)*neck)
        # Saturate outside the pattern block. Buttons, belt and pack do
        # not inflate to the same degree as the soft tissue underneath.
        f = fade(-115,105,z)
        tz = z+neck*(front*f-back*(1.-f))
        ty = y.copy()
        if self.key.endswith("Large"):
            # Let the belly and centre of the belt sit lower in front.
            drop = 36 if self.key.startswith("M") else 29
            ty -= drop*fade(820,1020,y)*(1.-fade(1080,1290,y))*fade(0,109,z)*(1.-fade(35,202,ax))

        # Map the arm axis between matching elbow, shoulder and wrist
        # anchors. Blend into the chest over the whole shoulder cap.
        names = ["upperarm_l","lowerarm_l","hand_l"]
        u,v = [np.array([rig[n] for n in names]) for rig in (s,d)]
        sx,ex,wx = u[:,0]
        arm = fade(sx-62, sx+103, ax)*fade(1180,1350,y)
        radius = curve(ax,[sx+30,(sx+ex)/2,ex+54,wx-43,wx+47],radii[:5])
        rx = ax+np.interp(ax,u[:,0],v[:,0]-u[:,0])
        rx += (ax-wx).clip(0)*(radii[4]-1.)
        def limb_coord(coord, idx):
            return (coord-np.interp(ax,u[:,0],u[:,idx]))*radius+np.interp(ax,u[:,0],v[:,idx])
        tx += arm*(rx-tx)
        ty += arm*(limb_coord(y,1)-ty)
        tz += arm*(limb_coord(z,2)-tz)

        # Legibility at short heights depends on keeping real ankle
        # spacing and a flat sole. Scale the lower leg around its own axis.
        names = ["foot_l","calf_l","thigh_l"]
        u,v = [np.array([rig[n] for n in names]) for rig in (s,d)]
        leg = 1.-fade(605,844,y)
        radius = curve(y,[100,216,375,u[1,1],710],[1.+.63*(radii[5]-1.),*radii[5:]])
        shift = np.interp(y,u[:,1],v[:,1]-u[:,1])
        ry = y + shift*fade(12,100,y)
        cx,cz = [np.interp(y,u[:,1],u[:,idx]) for idx in [0,2]]
        dx,dz = [np.interp(y,u[:,1],v[:,idx]) for idx in [0,2]]
        lx = dx+(ax-cx)*radius
        # Width and ankle girth change more than foot length. Keep the
        # original rollover radius at the toe through the stance phase.
        length = radius-np.maximum(0.,radius-1.)*(1.-fade(95,191,y))
        lz = dz+(z-cz)*length
        tx += leg*(np.maximum(lx,ax*.85)-tx)
        ty += leg*(ry-ty)
        tz += leg*(lz-tz)
        return np.column_stack((np.sign(x)*tx,ty,tz))*.001

    def transform(self, pos, normals):
        # Inverse transpose of the local deformation gradient. This preserves
        # hard edges and the artist's smooth normals across duplicated UVs.
        p = pos.astype(float)
        q = self.warp(p)
        jac = np.stack([(self.warp(p+step)-q)*1.e6 for step in np.eye(3)*1.e-6],axis=1)
        det = np.linalg.det(jac)
        require(np.min(det) > .025, f"{self.key} folded warp at {pos[det.argmin()]}, {det.min()}")
        n = np.linalg.solve(jac,normals[...,None])[...,0]
        n /= np.maximum(1.e-9, np.linalg.norm(n,axis=1,keepdims=True))
        return q,n


def make(pattern, donor, key, dest, tailor=None):
    src = pattern.doc
    require(tailor is not None or src["asset"]["extras"]["workshop"]["gear_version"] == 2, "Use the v2 Workshop models")
    tailor = tailor or Tailor(pattern, donor, key)
    doc = deepcopy(donor.doc)
    doc["asset"]["extras"] = {"workshop_fit":key}
    doc["buffers"],doc["bufferViews"],doc["accessors"] = [{}],[],[]
    for k in ("images","textures","samplers"):
        doc.pop(k,None)
    doc["materials"] = [{"name":m["name"]} for m in src["materials"]]
    data = bytearray()

    def write(obj,i,values=None):
        acc = deepcopy(obj.doc["accessors"][i])
        orig = obj.array(i)
        a = orig if values is None else np.asarray(values,dtype=orig.dtype)
        require(a.shape == orig.shape and np.isfinite(a).all(),"Invalid geometry")
        acc["bufferView"] = len(doc["bufferViews"])
        acc.pop("byteOffset",None)
        if values is not None:
            for field,fn in [("min",np.min),("max",np.max)]:
                if field in acc:
                    acc[field] = fn(a,axis=0).tolist()
        data.extend(b"\0"*(-len(data)%4))
        doc["bufferViews"].append(dict(buffer=0,byteOffset=len(data),byteLength=a.nbytes))
        data.extend(a.tobytes())
        doc["accessors"].append(acc)
        return len(doc["accessors"])-1

    require(len(doc["skins"])==1 and len(doc["meshes"])==1,"Expected one donor rig")
    for node in doc["nodes"]:
        if node["name"]=="Rig":
            node["scale"] = [1.,1.,1.]  # Height belongs to the player, including Petite.
        if "mesh" in node:
            node["name"] = src["nodes"][next(i for i,n in enumerate(src["nodes"]) if n.get("mesh")==0)]["name"]
    skin = doc["skins"][0]
    skin["inverseBindMatrices"] = write(donor,skin["inverseBindMatrices"])
    doc["animations"] = [a for a in doc["animations"] if a["name"] in ("Idle-loop","Walk-loop","Run-loop")]
    for action in doc["animations"]:
        for sampler in action["samplers"]:
            for field in ("input","output"):
                sampler[field] = write(donor,sampler[field])

    doc["meshes"] = []
    for mesh in src["meshes"]:
        name = mesh["name"]
        if name.startswith(("Hair","Head","Beard","Hat")):
            continue
        if name != "Torso":
            doc["scenes"][doc.get("scene",0)]["nodes"].append(len(doc["nodes"]))
            doc["nodes"].append(dict(name=name,mesh=len(doc["meshes"]),skin=0))
        out = deepcopy(mesh)
        # Transform whole patterns together. Identical seam points must have
        # identical deltas even when two separate materials touch them.
        attrs = [pr["attributes"] for pr in mesh["primitives"]]
        pos,normals = [np.vstack([pattern.array(a[field]) for a in attrs]) for field in ("POSITION","NORMAL")]
        q,n = tailor.transform(pos,normals)
        if name == "Torso":
            ring = pos[:,1] > pos[:,1].max()-.00001
            require(np.array_equal(pos[ring],q[ring].astype(np.float32)), "Neck seam moved")
        start = 0
        for pr in out["primitives"]:
            pr["indices"] = write(pattern,pr["indices"])
            count = len(pattern.array(pr["attributes"]["POSITION"]))
            coords = {"POSITION":q[start:start+count], "NORMAL":n[start:start+count]}
            for tag,accessor in pr["attributes"].items():
                # UV2 on skin carries the original garment cut coordinates.
                pr["attributes"][tag] = write(pattern,accessor,coords.get(tag))
            start += count
        doc["meshes"].append(out)
    data.extend(b"\0"*(-len(data)%4))
    doc["buffers"][0]["byteLength"]=len(data)
    dest.write_bytes(encode(doc,bytes(data)))
    check = Glb(dest)
    print(key, len(check.doc["meshes"]), "meshes", len(check.doc["animations"]), "clips", len(data), "bytes")


if __name__ == "__main__":
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("rigs",type=Path)
    ap.add_argument("characters",type=Path)
    args = ap.parse_args()
    for sex in "MF":
        pattern = Glb(args.characters / f"Workshop_{sex}.glb")
        for build in ("Muscular","Large","Petite"):
            key = f"{sex}_{build}"
            make(pattern,Glb(args.rigs/f"HV_{key}.glb"),key,args.characters/f"Fit_{key}.glb")
