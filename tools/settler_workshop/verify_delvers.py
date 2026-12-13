"""Check the private Delver fits for contact, loop seams and excess rocking."""
import sys
from pathlib import Path

import numpy as np
from scipy.spatial import cKDTree

from check_build_motion import Glb, poses, require, skin
from delvers import FLOOR


def check(path, human):
    model = Glb(path)
    height = model.doc["asset"]["extras"]["delver_height_cm"]
    require(height == 149, "Rebuild with delvers.py")
    parts = {mesh["name"]: mesh["primitives"] for mesh in model.doc["meshes"]}
    body, = parts["Torso"]
    attrs = body["attributes"]
    xyz = model.array(attrs["POSITION"])
    ring = np.flatnonzero(xyz[:, 1] > xyz[:, 1].max() - .00001)
    for slot in range(3):
        mesh, = [m for m in human.doc["meshes"] if m["name"] == f"Head{slot}"]
        face = mesh["primitives"][0]["attributes"]
        dist, nearest = cKDTree(human.array(face["POSITION"])).query(xyz[ring])
        require(dist.max() < .00001, "Neck seam gap")
        for field in ("JOINTS_0", "WEIGHTS_0"):
            require(np.allclose(model.array(attrs[field])[ring], human.array(face[field])[nearest]),
                    "Neck bindings disagree")

    rig, = model.doc["skins"]
    joints = {model.doc["nodes"][node]["name"]: i for i, node in enumerate(rig["joints"])}
    rest = np.linalg.inv(model.array(rig["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1))
    for name in ("Idle-loop", "Walk-loop", "Run-loop"):
        transforms = poses(model, name)
        require(np.allclose(transforms[0], transforms[-1], atol=.0001), "Loop seam")
        soles = skin(model, parts["Boots"][0], transforms, slice(None))[:, :, 1].min(axis=1) - FLOOR
        sole = soles.min()
        require(abs(sole) < .0003, f"Check boot contact {sole}")
        if name == "Walk-loop":
            require(soles.max() < .001, "Walk lost floor contact")
        if name == "Run-loop":
            pos = (transforms @ rest)[:, :, :3, 3]
            shoulders = pos[:, joints["upperarm_l"]] - pos[:, joints["upperarm_r"]]
            roll = np.ptp(np.degrees(np.arctan2(shoulders[:, 1], shoulders[:, 0])))
            bounce = np.ptp(pos[:, joints["Head"], 1]) * 13200 / height
            print(f"{path.stem} at 132 cm: head travel {bounce:.2f} cm, shoulder roll {roll:.2f} deg")
            # Regression limits for this studio clip, before the bearing overlay.
            require(bounce < 6 and roll < 25, "Review run in the side-by-side preview")


if __name__ == "__main__":
    folder = Path(sys.argv[1])
    for sex in "MF":
        human = Glb(folder / f"Workshop_{sex}.glb")
        for build in ("Lean", "Muscular", "Large", "Petite"):
            check(folder / f"Fit_{sex}_Delver{build}.glb", human)
