"""Add room for the hem and belt in each Workshop movement loop.

Use a fresh directory for the adjusted GLBs, never the input directory.
"""
from argparse import ArgumentParser
from pathlib import Path
import numpy as np
from scipy.spatial.transform import Rotation

from check_build_motion import Glb, poses, require

# Idle and walk shoulder opening, then the peak as a hand passes the belt on a run.
# Degrees of abduction in the character's frontal plane.
CLEARANCE = {
    "M_Lean":     (0.,1.6,11.),
    "M_Muscular": (0.,0.,22.),
    "M_Large":    (4.5,8.,19.),
    "M_Petite":   (0.,.5,10.),
    "F_Lean":     (0.,1.8,7.),
    "F_Muscular": (0.,0.,10.),
    "F_Large":    (4.25,5.5,18.),
    "F_Petite":   (0.,.85,5.),
}


def adjust(source, destination, key, extra=None):
    m = Glb(source)
    require("swing_clearance" not in m.doc["asset"]["extras"], "Start with unmodified animations")
    m.buffer = memoryview(bytearray(m.buffer))
    skin, = m.doc["skins"]
    joints = skin["joints"]
    nodes = m.doc["nodes"]
    inv = m.array(skin["inverseBindMatrices"]).reshape(-1,4,4).transpose(0,2,1)
    for name, amount in zip(["Idle-loop","Walk-loop","Run-loop"],extra if extra is not None else CLEARANCE[key]):
        if not amount:
            continue
        clip, = [a for a in m.doc["animations"] if a["name"] == name]
        posed = poses(m, name)
        for side, sign in [("l",1),("r",-1)]:
            parent = next(i for i,n in enumerate(joints) if nodes[n]["name"]=="clavicle_"+side)
            child = next(n for n in joints if nodes[n]["name"]=="upperarm_"+side)
            require(child in nodes[joints[parent]]["children"],"Check shoulder parenting")
            chan, = [ch for ch in clip["channels"] if ch["target"]==dict(node=child,path="rotation")]
            q = m.array(clip["samplers"][chan["sampler"]]["output"])
            phase = np.linspace(0.,1.,len(q))
            # The returning hand passes the vest at .72 and .22 of the cycle.
            # A periodic falloff preserves the forward reach and the loop seam.
            weight = np.ones_like(phase)
            if name=="Run-loop" and extra is None:
                pulse = .5+.5*np.cos(2*np.pi*(phase-(.72 if side=="l" else .22)))
                weight = .18+.82*pulse**3
            world = posed[:,parent] @ np.linalg.inv(inv[parent].astype(float))
            axis = world[:,2,:3]
            correction = Rotation.from_rotvec(axis * np.deg2rad(sign*amount*weight[:,None]))
            q[:] = (correction*Rotation.from_quat(q)).as_quat()
            require(np.allclose(q[0],q[-1],atol=1.e-5) or np.allclose(q[0],-q[-1],atol=1.e-5),"Loop seam")
    from glb import encode
    m.doc["asset"]["extras"]["swing_clearance"] = 1
    destination.write_bytes(encode(m.doc,bytes(m.buffer)))


if __name__=="__main__":
    parser = ArgumentParser(description=__doc__)
    parser.add_argument("input",type=Path)
    parser.add_argument("output",type=Path)
    args = parser.parse_args()
    require(args.input.resolve()!=args.output.resolve(),"Use separate input and output folders")
    args.output.mkdir(exist_ok=True,parents=True)
    for key in CLEARANCE:
        file = f"Workshop_{key[0]}.glb" if key.endswith("Lean") else f"Fit_{key}.glb"
        adjust(args.input/file,args.output/file,key)
