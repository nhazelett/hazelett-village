"""Run with python -m unittest test_portrait_faces. No art assets needed."""
import unittest

import numpy as np

from portrait_faces import build


class PortraitTests(unittest.TestCase):
    def _shape(self, sex, mm):
        p = np.asarray(mm, dtype=np.float32) / 1000.0
        return build(sex, p, np.zeros((len(p), 2)), np.zeros_like(p))

    def test_jaw_width_and_length(self):
        for sex in 'MF':
            rest = [[-50, 1612, 60], [50, 1612, 60], [0, 1596, 84]]
            keys = self._shape(sex, rest)
            for name, direction in [('Broad', 1), ('Fine', -1)]:
                jaw = keys[name]
                self.assertGreater(direction * (jaw[1, 0] - jaw[0, 0]), .012)
                self.assertGreater(direction * jaw[2, 1], .004)

    def test_seams_and_unaffected_body(self):
        points = [[35, 1634, 75], [35, 1634, 75], [35, 1548, 75],
                  [2, 1770, 80], [25, 1650, -50], [125, 1650, 60]]
        for sex in 'MF':
            for d in self._shape(sex, points).values():
                self.assertEqual(d.dtype, np.float32)
                self.assertTrue(np.all(np.isfinite(d)))
                np.testing.assert_array_equal(d[0], d[1])
                np.testing.assert_array_equal(d[2:], 0.0)

    def test_crease_and_mouth_corners(self):
        for sex, eye, lip in [('F', 1701, 1633), ('M', 1698, 1635)]:
            for x in [-33, 33]:
                rest = np.array([[x, eye + 4, 73], [x, eye - 4, 73],
                                 [x, lip, 78], [0, lip, 94]])
                keys = self._shape(sex, rest)
                for face in [0.0, keys['Broad'], keys['Fine']]:
                    for smile in [0.0, keys['Smile']]:
                        p = rest * .001 + face + smile
                        q = p + keys['Blink']
                        self.assertGreater(q[0, 1] - q[1, 1], .00005)
                        self.assertLess(q[0, 1] - q[1, 1], .002)
                        np.testing.assert_array_equal(q[2:], p[2:])
                self.assertGreater(keys['Smile'][2, 1] - keys['Smile'][3, 1], .003)
