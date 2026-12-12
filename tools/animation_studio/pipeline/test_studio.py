"""Small local tests. No proprietary assets or Blender session required."""
import io
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import numpy as np
from PIL import Image

from glb import Glb, clean_image, encode
from rig import smooth
from studio import PROFILES, check_profile, in_file, select_profiles
from validate import check_rig


class StudioTests(unittest.TestCase):
    def setUp(self):
        self.profiles = select_profiles(PROFILES, "all")
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.directory = Path(temp.name).resolve()

    def test_roster(self):
        self.assertEqual(set(self.profiles), {f"{sex}_{body}" for sex in ("M", "F")
                         for body in ("Lean", "Muscular", "Large", "Petite")})
        self.assertEqual(self.profiles["F_Petite"]["source"], self.profiles["F_Lean"]["source"])
        self.assertEqual(self.profiles["F_Petite"]["shape"], "compact")
        self.assertEqual(len(select_profiles(PROFILES, "M_Large")), 1)

    def test_reject_bad_calibration(self):
        for field, value in [("leg_x", [0]), ("arm_depth", [float("nan")] * 6),
                             ("scale", 0), ("elbow_x", 0), ("stance_fade", [.5, .2])]:
            with self.subTest(field=field), self.assertRaises(ValueError):
                check_profile("Test", {**self.profiles["M_Lean"], field: value})

    def test_reject_path_injection(self):
        for name in ("../name.glb", "tmp/name.glb", r"C:\test.glb", "file.txt", "bad:ads.glb"):
            with self.subTest(name=name), self.assertRaises(ValueError):
                in_file(self.directory, name)
        with self.assertRaises(ValueError):
            check_profile("../Bad", self.profiles["M_Lean"])
        with self.assertRaises(ValueError):
            select_profiles(PROFILES, "nonexistent")
        with patch.object(Path, "resolve", return_value=self.directory.parent / "other.glb"):
            with self.assertRaises(ValueError):
                in_file(self.directory, "approved.glb")

    def test_interleaved_data_and_bounds(self):
        doc = {"buffers": [{"byteLength": 16}], "bufferViews": [
            {"buffer": 0, "byteLength": 16, "byteStride": 8}],
            "accessors": [{"componentType": 5126, "type": "SCALAR", "count": 2, "bufferView": 0}]}
        path = self.directory / "test.glb"
        data = np.array([1, 25, 2, 17], dtype="<f").tobytes()
        path.write_bytes(encode(doc, data))
        np.testing.assert_array_equal(Glb(path).array(0).ravel(), [1, 2])
        doc["accessors"][0]["count"] = 3
        path.write_bytes(encode(doc, data))
        with self.assertRaises(ValueError):
            Glb(path).array(0)
        doc["buffers"][0]["uri"] = "../something.bin"
        path.write_bytes(encode(doc, data))
        with self.assertRaises(ValueError):
            Glb(path)

    def test_malformed_glb(self):
        path = self.directory / "broken.glb"
        path.write_bytes(b"glTF")
        with self.assertRaises(ValueError):
            Glb(path)

    def test_reject_different_skeleton(self):
        model = type("Mock", (), {"doc": {"skins": [{"joints": []}], "nodes": []}})
        with self.assertRaisesRegex(ValueError, "65 joints"):
            check_rig(model)

    def test_jpeg_cleanup_lossless(self):
        buf = io.BytesIO()
        Image.new("RGB", (8, 8), color="#8c412a").save(buf, format="JPEG")
        original = buf.getvalue()
        app1 = b"\xff\xe1\x00\x06abcd"
        app2 = b"\xff\xe2\x00\x05abc"
        self.assertEqual(clean_image(original[:20] + app1 + app2 + original[20:]), original)
        self.assertEqual(clean_image(original), original)
        with self.assertRaises(ValueError):
            clean_image(original[:20] + b"\xff\xe1\xff\xff")

    def test_smooth_weight_limits(self):
        np.testing.assert_allclose(smooth(0, 1, np.array([-1, 0, .5, 1, 2])), [0, 0, .5, 1, 1])


if __name__ == "__main__":
    unittest.main()
