"""Repeat FAM1's Bramble interaction and check the name cannot obscure the words."""
from pathlib import Path
from shutil import copyfile
from PIL import Image
from fam1_run import game, four, send, expect, out, record, stills
import time


def readable(path):
    with Image.open(path) as shot:
        assert shot.size == (960, 540)
        # Fixed player-one camera. Check the card, both rows of text and the
        # salmon-coloured letters where Juniper's label intersects the first row.
        def count(box, test):
            return sum(test(*pixel) for pixel in shot.crop(box).getdata())

        assert count((268, 203, 514, 211), lambda r, g, b: max(r, g, b) < 95) > 1500
        for top in [213, 236]:
            assert count((255, top, 419, top+13), lambda r, g, b: min(r, g, b) > 150) > 120
        name = count((302, 214, 396, 236), lambda r, g, b: r > 150 and r-g > 40 and g-b < 40)
        print(path, "name pixels over text", name, flush=True)
        return name < 12


before = out / "before.jpg"
copyfile("screens/fam1/02-bramble.jpg", before)
assert not readable(before), "original overlap no longer detected"
print("Before FAIL as expected")
try:
    for seat in four:
        game.launch(seat)
    expect(day=1, peers=4, gates=False)
    send("site")
    expect([1], near="bramble", name="Juniper")
    send("help")
    expect(index=0)
    record.write_text("bramble")
    time.sleep(1.5)
    record.write_text("")
    game.stop()
finally:
    for child in game.children.values():
        if child.poll() is None:
            child.terminate()
after = out / "after.jpg"
copyfile(stills("bramble")[-1], after)
assert readable(after), "player label obscures Bramble"
for log in out.glob("player-*.log"):
    assert "ERROR:" not in log.read_text(errors="replace"), log
print("After PASS")
