"""Exercise the private pack checker using synthetic HVP1 frames only."""
import struct
import unittest
import zlib

import check_newcomers as pack

IDLE = (0., 0., 0., 1., 0., 0., 0.)
BONES = ("FootL", "ToeL", "FootR", "ToeR") + tuple(f"test{i}" for i in range(29))
REST = [IDLE] * 33


def fixture(last=IDLE, names=BONES):
    header = pack.HEADER.pack(b"HVP1", 61, 33, 60)
    joints = b"".join(struct.pack("<32s", name.encode()) for name in names)
    return header + joints + pack.JOINT.pack(*IDLE) * (61 * 33 - 1) + pack.JOINT.pack(*last)


class ArrivalTest(unittest.TestCase):
    def test_catalog(self):
        items = list(pack.catalog())
        self.assertEqual(len(items), 36)
        self.assertEqual(len({row[0] for row in items}), 36)
        self.assertIn(("SceneShrugMags", "Mags", "Shrug", 1.5), items)
        self.assertIn(("SceneClimbBalloonist", "1", "ClimbBalloonist", 4), items)

    def test_layout(self):
        self.assertEqual(pack.decode(fixture(), 1), (BONES, [REST] * 61))
        for data in [b"HVP", fixture()[:-1], fixture() + b"x", b"FAIL" + fixture()[4:],
                     fixture(names=("footr",) + BONES[1:]), fixture(names=("a" * 32,) + BONES[1:])]:
            with self.assertRaises(ValueError):
                pack.decode(data)
        with self.assertRaisesRegex(ValueError, "endpoints"):
            pack.decode(fixture(), 2)

    def test_bad_samples(self):
        for last in [(0.,) * 7, IDLE[:-1] + (float("nan"),), IDLE[:-1] + (1001.,)]:
            with self.assertRaisesRegex(ValueError, "invalid transform"):
                pack.decode(fixture(last))

    def test_support_and_seams(self):
        poses = [REST.copy() for _ in range(3)]
        with self.assertRaisesRegex(ValueError, "stationary"):
            pack.check("Talk", BONES, poses, (BONES, REST))
        poses[1][4] = IDLE[:-1] + (6.,)
        poses[2][4] = (0., 0., 0., -1., 0., 0., 0.)
        pack.check("Talk", BONES, poses, (BONES, REST))
        poses[1][2] = IDLE[:-1] + (5.,)
        pack.check("Greet", BONES, poses, (BONES, REST))
        with self.assertRaisesRegex(ValueError, "FootR"):
            pack.check("Talk", BONES, poses, (BONES, REST))
        with self.assertRaisesRegex(ValueError, "seam"):
            pack.check("Talk", BONES, poses[:2], (BONES, REST))
        poses[1][2] = (1., 0., 0., 0., 0., 0., 0.)
        with self.assertRaisesRegex(ValueError, "jump"):
            pack.check("Greet", BONES, poses, (BONES, REST))

    def test_whole_body_arrival(self):
        landing = [IDLE[:4] + (0., 67.5, -38.)] * 33
        pack.check("StepDownEzgi", BONES, [REST, landing], (BONES, REST))
        landing[-1] = IDLE
        with self.assertRaisesRegex(ValueError, "end pose"):
            pack.check("StepDownEzgi", BONES, [REST, landing], (BONES, REST))

    def test_personal_walk(self):
        header = pack.HEADER.pack(b"HVP1", 210, len(BONES), 60)
        names = b"".join(struct.pack("<32s", name.encode()) for name in BONES)
        shared = header + names + pack.JOINT.pack(*IDLE) * (210 * len(BONES))
        data = bytearray(shared)

        def set_sample(frame, joint, transform):
            offset = len(header) + len(names) + (frame * len(BONES) + joint) * pack.JOINT.size
            pack.JOINT.pack_into(data, offset, *transform)

        for joint, first in ((2, 149), (0, 178)):
            for i in range(14):
                set_sample(first + i, joint, IDLE[:5] + (-118 * i / 60, 0.))
        pack.check_walk(data, shared)
        for frame, message in ((0, "another activity"), (200, "another activity"),
                               (199, "seam"), (180, "sliding")):
            with self.subTest(frame=frame), self.assertRaisesRegex(ValueError, message):
                original = data.copy()
                set_sample(frame, 0, IDLE[:-1] + (5.,))
                pack.check_walk(data, shared)
            data = original

    def test_garment(self):
        def interval(first, samples):
            return struct.pack("<III", 7, first, len(samples)) + b"".join(
                struct.pack("<2f", *sample) for sample in samples)

        def file(payload, runs=1, width=2):
            return pack.HEADER.pack(b"HVD1", zlib.crc32(payload), width, runs) + payload

        samples = [(1, 0), (-1, .4), (1, 0)]
        a = interval(0, samples)
        b = interval(140, samples)
        self.assertEqual(pack.check_drape(file(a + b, 2)), {(7, 0, 3), (7, 140, 3)})
        for bad in (b"x", file(a)[:-1], file(a[:-1]), file(a, 2), file(a)[:16] + b, file(a, width=97),
                    file(a + b), file(a + a, 2), file(interval(2**32 - 1, samples)),
                    file(interval(0, samples[:1])), file(interval(0, samples[:2])),
                    file(interval(0, [(0, 0), (2, 0), (0, 0)])),
                    file(interval(0, [(0, 0), (0, float("nan")), (0, 0)]))):
            with self.subTest(size=len(bad)), self.assertRaises(ValueError):
                pack.check_drape(bad)

    def test_tower(self):
        names = tuple(f"joint_{i:02}" for i in range(1, 34))
        poses = [REST.copy() for _ in range(1081)]
        for second in (2, 6, 11, 16):
            poses[second * 60][6] = IDLE[:-1] + (3.,)
        pack.check(pack.TORTOISE, names, poses, None)
        poses[320][2] = IDLE[:-1] + (1.,)
        with self.assertRaisesRegex(ValueError, "tower"):
            pack.check(pack.TORTOISE, names, poses, None)


if __name__ == "__main__":
    unittest.main()
