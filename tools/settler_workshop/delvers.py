"""Bake eight compact Delver fits from the completed Workshop human fits."""
from copy import copy, deepcopy
from pathlib import Path
import sys

import numpy as np
from scipy.spatial.transform import Rotation
from scipy.interpolate import PchipInterpolator

from build_fits import Glb, Tailor, encode, fade, make, require
from check_build_motion import poses, skin
from fit_swing import adjust

# Additional arm clearance in degrees for idle, walk and run.
OPENING = {"F_DelverLean": (0.,2.,0.), "M_DelverLean": (0.,1.,0.)}
FLOOR = .35


class Delver(Tailor):
    # Preserve a shared neck rim. Allocate a complete shin and thigh below
    # the pelvis and use a shorter rise from belt to ribs.
    vertical = PchipInterpolator([0,.105,.52,.97,1.27,1.45,1.55,1.85],
                                 [FLOOR,.43,.754,1.104,1.321,1.455,1.55,1.85])

    def __init__(self, key):
        self.key = key
        self.width,self.depth,self.arm = {
            "Lean": (.84,.834,.875), "Muscular": (.801,.813,.847),
            "Large": (.762,.786,.849), "Petite": (.756,.765,.785)
        }[key.split("Delver")[1]]

    def warp(self, pos):
        x,y,z = pos.T
        r = abs(x)
        neck = fade(1.458,1.55,y)*(1-fade(.104,.17,r))
        sleeve = fade(.172,.34,r)*fade(1.18,1.365,y)
        ankle = 1-fade(.18,.43,y)
        width = self.width+.038*fade(1.19,1.44,y)+.03*ankle
        cuff = self.arm+.04*fade(.4,.57,r)
        reach = .85+.02*fade(.61,.91,r)
        nx = x*((1-sleeve)*width+sleeve*reach)
        ny = self.vertical(y)*(1-sleeve)+(1.45+(y-1.445)*cuff)*sleeve
        nz = z*((self.depth*(1-ankle)+.746*ankle)*(1-sleeve)+cuff*sleeve)
        shaped = np.column_stack((nx,ny,nz))
        return shaped+(pos-shaped)*neck[:,None]


def gait(m, clip):
    # Scale excursions around each joint's own mean pose, retaining the
    # lead leg, counter-swing and phase of the hand-authored loops.
    running = clip["name"]=="Run-loop"
    if clip["name"]=="Idle-loop":
        return
    gains = {"pelvis":.56,"spine":.48 if running else .7,
             "thigh":.84 if running else .91,"calf":.86 if running else .93,
             "foot":.76,"clavicle":.62,"upperarm":.82 if running else .98,
             "lowerarm":.88,"neck":.62,"Head":.72}
    for ch in clip["channels"]:
        target = ch["target"]
        name = m.doc["nodes"][target["node"]]["name"].split("_")[0]
        if target["path"]!="rotation" or name not in gains:
            continue
        q = m.array(clip["samplers"][ch["sampler"]]["output"])
        rot = Rotation.from_quat(q)
        mean = rot[:-1].mean()
        out = (mean*Rotation.from_rotvec((mean.inv()*rot).as_rotvec()*gains[name])).as_quat()
        q[:] = np.where((out*q).sum(axis=1,keepdims=True)<0,-out,out)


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
        gait(m,clip)
        name = clip["name"]
        ch, = [c for c in clip["channels"] if c["target"]["path"]=="translation"]
        require(ch["target"]["node"]==63,"Expected pelvis")
        idx = clip["samplers"][ch["sampler"]]["output"]
        track = m.array(idx)
        rest = doc["nodes"][63]["translation"]
        track[:] = nodes[63]["translation"] + (track-rest)*[.52,.69,.68]

        def sole():
            return skin(m,boots,poses(m,name),slice(None))[:,:,1].min(axis=1)-FLOOR

        lift = np.maximum(0,skin(pattern,original,poses(pattern,name),slice(None))[:,:,1].min(axis=1))*.54
        # Keep the original run's airborne phase, scaled for the shorter legs.
        track[:] += (lift-sole())[:,None]*np.linalg.inv(basis)[:,1]
        require(abs(sole()-lift).max()<.0001,"Boot alignment failed")
        m.doc["accessors"][idx].update(min=track.min(0).tolist(),max=track.max(0).tolist())
        require(np.allclose(track[0],track[-1],atol=.0001),"Loop seam")
    m.doc["asset"]["extras"]["delver_height_cm"] = 149
    target.write_bytes(encode(m.doc,bytes(m.buffer)))
    adjust(target,target,key,OPENING.get(key,(0.,0.,0.)))


if __name__=="__main__":
    folder = Path(sys.argv[1])
    for sex in "MF":
        for build in ("Lean","Muscular","Large","Petite"):
            key = f"{sex}_Delver{build}"
            source = f"Workshop_{sex}" if build=="Lean" else f"Fit_{sex}_{build}"
            bake(folder/f"{source}.glb",key,folder/f"Fit_{key}.glb")
