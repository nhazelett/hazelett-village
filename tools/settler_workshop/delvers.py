"""Bake eight compact Delver fits from the completed Workshop human fits."""
from copy import copy, deepcopy
from pathlib import Path
import sys

import numpy as np
from scipy.interpolate import PchipInterpolator

from build_fits import Glb, Tailor, encode, fade, make, require
from check_build_motion import poses, skin
from fit_swing import adjust

# Extra shoulder opening in degrees over the human clips. The shorter
# forearms pass higher over the belt. Order is stand, walk, run.
OPENING = {
    "F_DelverLarge": (3.5, 4.5, 6.5),
    "F_DelverLean": (1.5, 2.5, 3.0),
    "F_DelverMuscular": (0.0, 1.0, 4.0),
    "F_DelverPetite": (1.5, 3.5, 3.5),
    "M_DelverLarge": (6.0, 8.0, 4.5),
    "M_DelverLean": (0.0, 2.5, 8.5),
    "M_DelverMuscular": (0.0, 6.0, 9.0),
    "M_DelverPetite": (2.5, 4.5, 7.0),
}


class Delver(Tailor):
    # Keep the common neck and crown coordinates. Floor is now +55 cm.
    vertical = PchipInterpolator([0,.105,.52,.97,1.27,1.45,1.55,1.85],
                                 [.55,.64,.842,1.085,1.276,1.45,1.55,1.85])
    reach = PchipInterpolator([0,.21,.47,.75,1.05],[0,.229,.445,.691,.988])

    def __init__(self, key):
        self.key = key

    def warp(self, pos):
        x,y,z = pos.T
        r = abs(x)
        arm = fade(.235,.39,r)*fade(1.13,1.34,y)
        body = 1-fade(1.455,1.55,y)
        width = 1+.072*body+.09*fade(1.40,1.49,y)*fade(.115,.20,r)
        thick = 1.05+.105*fade(.36,.55,r)-.16*fade(.64,.82,r)
        ny = np.where(y>=1.45,y,self.vertical(y))
        return np.column_stack((x*width*(1-arm)+np.sign(x)*self.reach(r)*arm,
                                ny*(1-arm)+(1.445+(y-1.445)*thick)*arm,
                                z*((1+.105*body)*(1-arm)+thick*arm)))


def bake(src, key, target):
    pattern = Glb(src)
    metadata = pattern.doc["asset"]["extras"]
    require(metadata.get("swing_clearance")==1, "Run fit_swing.py on the human fits first")
    require(metadata.get("workshop_fit",key[0]+"_Lean")==key.replace("Delver",""),"Wrong fit")
    donor = copy(pattern)
    donor.doc = deepcopy(pattern.doc)
    doc = donor.doc
    require(doc["nodes"][66]["name"]=="Rig" and doc["nodes"][65]["mesh"]==0,"Unexpected rig")
    doc["nodes"] = doc["nodes"][:67]
    doc["scenes"] = [{"nodes":[66]}]
    doc["meshes"] = doc["meshes"][:1]
    tailor = Delver(key)
    make(pattern, donor, key, target, tailor)
    m = Glb(target)
    m.buffer = memoryview(bytearray(m.buffer))
    nodes = m.doc["nodes"]
    skeleton, = m.doc["skins"]
    bones = skeleton["joints"]
    inverse = m.array(skeleton["inverseBindMatrices"]).reshape(-1,4,4).transpose(0,2,1)
    world = np.linalg.inv(inverse.astype(float))
    delta = tailor.warp(world[:,:3,3])-world[:,:3,3]
    delta[bones.index(64)] = 0  # scene root stays fixed
    parents = {child: i for i in bones for child in nodes[i].get("children",[])}
    for j,i in enumerate(bones):
        if i not in parents:
            continue
        p = bones.index(parents[i])
        change = np.linalg.solve(world[p,:3,:3],delta[j]-delta[p])
        nodes[i]["translation"] = (nodes[i].get("translation",[0,0,0])+change).tolist()
    world[:,:3,3] += delta
    inverse[:] = np.linalg.inv(world)
    boots = next(mesh for mesh in m.doc["meshes"] if mesh["name"]=="Boots")["primitives"][0]
    original = next(mesh for mesh in pattern.doc["meshes"] if mesh["name"]=="Boots")["primitives"][0]
    basis = world[bones.index(64),:3,:3]
    for clip in m.doc["animations"]:
        name = clip["name"]
        ch, = [c for c in clip["channels"] if c["target"]["path"]=="translation"]
        require(ch["target"]["node"]==63,"Expected pelvis")
        idx = clip["samplers"][ch["sampler"]]["output"]
        track = m.array(idx)
        rest = doc["nodes"][63]["translation"]
        track[:] = nodes[63]["translation"] + (track-rest)*[.85,.58,.61]

        def sole():
            return skin(m,boots,poses(m,name),slice(None))[:,:,1].min(axis=1)-.55

        lift = np.maximum(0,skin(pattern,original,poses(pattern,name),slice(None))[:,:,1].min(axis=1))*.56
        # Keep the original run's airborne phase, scaled for the shorter legs.
        track[:] += (lift-sole())[:,None]*np.linalg.inv(basis)[:,1]
        require(abs(sole()-lift).max()<.0001,"Boot alignment failed")
        m.doc["accessors"][idx].update(min=track.min(0).tolist(),max=track.max(0).tolist())
        require(np.allclose(track[0],track[-1],atol=.0001),"Loop seam")
    target.write_bytes(encode(m.doc,bytes(m.buffer)))
    adjust(target,target,key,OPENING[key])


if __name__=="__main__":
    folder = Path(sys.argv[1])
    for sex in "MF":
        for build in ("Lean","Muscular","Large","Petite"):
            key = f"{sex}_Delver{build}"
            source = f"Workshop_{sex}" if build=="Lean" else f"Fit_{sex}_{build}"
            bake(folder/f"{source}.glb",key,folder/f"Fit_{key}.glb")
