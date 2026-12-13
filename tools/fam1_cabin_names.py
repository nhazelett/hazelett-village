"""Measure Juniper's black name outline in FAM1's one-floor cabin."""
import os
from pathlib import Path
from shutil import copyfile

from PIL import Image

proof = Path(os.environ["PROOF"])


def label_width(still):
    with Image.open(still) as image:
        assert image.size == (960, 540)
        # The local player is centred when the cabin wall pulls the camera in.
        # Count columns with at least two pixels of black type outline.
        box = image.crop((294, 60, 660, 182)).convert("L")
        ink = [x for x in range(box.width)
               if sum(box.getpixel((x, y)) < 26 for y in range(box.height)) >= 2]
        width = max(ink) - min(ink) + 1
        print(still, "label width", width, flush=True)
        return width


def fits(still):
    return 50 <= label_width(still) <= 115


for name in ["23-day-three.jpg", "24-restart.jpg"]:
    old = copyfile(Path("screens/fam1") / name, proof / ("before-" + name))
    new = copyfile(proof / name, proof / ("after-" + name))
    assert not fits(old), "missed the original oversized name"
    print("Before FAIL as expected")
    assert fits(new), "missing or oversized name in cabin"
    print("After PASS")
