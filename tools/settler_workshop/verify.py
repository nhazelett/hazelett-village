"""Offline checks on generated, private Workshop GLBs. No renderer required."""
from itertools import product
from pathlib import Path
from argparse import ArgumentParser
import numpy as np
from prepare import Glb, unit


def normals(positions, faces):
    a, b, c = positions[faces].transpose(1, 0, 2)
    return unit(np.cross(b - a, c - a))


def check(path, sex):
    obj = Glb(path)
    doc = obj.doc
    assert len(doc["skins"]) == 1 and len(doc["skins"][0]["joints"]) == 65
    assert {a["name"] for a in doc["animations"]} >= {"Idle-loop", "Walk-loop", "Run-loop"}
    names = {m["name"] for m in doc["meshes"]}
    assert names >= {"Hair1", "Hair2", "Outfit1", "Outfit2", "Trousers", "Boots"}
    assert ("Beard" in names) == (sex == "M")
    count = 0
    for mesh in doc["meshes"]:
        for surface in mesh["primitives"]:
            attrs = {k: obj.array(a) for k, a in surface["attributes"].items()}
            faces = obj.array(surface["indices"]).reshape(-1, 3)
            assert faces.max() < len(attrs["POSITION"])
            assert len(set(map(len, attrs.values()))) == 1
            assert all(np.isfinite(a).all() for a in attrs.values())
            assert attrs["JOINTS_0"].max() < 65 and attrs["WEIGHTS_0"].min() >= 0
            assert np.allclose(attrs["WEIGHTS_0"].sum(1), 1, atol=.002)
            count += len(faces)
    body = doc["meshes"][0]
    primitive = body["primitives"][0]
    p = obj.array(primitive["attributes"]["POSITION"]).astype(float)
    tri = obj.array(primitive["indices"]).reshape(-1, 3)
    delta = {name: obj.array(item["POSITION"]) for name, item in
             zip(body["extras"]["targetNames"], primitive["targets"], strict=True)}
    _, first, remap = np.unique(p, axis=0, return_index=True, return_inverse=True)
    for d in delta.values():
        assert d.shape == p.shape and np.isfinite(d).all()
        assert np.array_equal(d, d[first][remap.reshape(-1)])
        assert not d[p[:, 1] < 1.549].any()
    # Only triangles touched by a facial target need to be rechecked.
    touched = np.max(np.abs(list(delta.values())), axis=(0, 2)) > 1.e-11
    tri = tri[touched[tri].any(1)]
    rest = normals(p, tri)
    weights = np.linspace(0., 1., 9)
    checked = 0
    hats = [0, 1] if "Tuck" in delta else [0]
    for face, blink, smile, hat in product(("Reference", "Broad", "Fine"), weights, weights, hats):
        pos = p + delta.get(face, 0) + blink * delta["Blink"] + smile * delta["Smile"]
        if hat:
            pos += delta["Tuck"]
        alignment = (normals(pos, tri) * rest).sum(1)
        assert alignment.min() > 0, (sex, face, blink, smile, hat, alignment.min())
        checked += 1
    print(sex, count, "available triangles,", checked, "expression combinations passed")


if __name__ == "__main__":
    parser = ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path)
    for sex in "MF":
        check(parser.parse_args().directory / f"Workshop_{sex}.glb", sex)
