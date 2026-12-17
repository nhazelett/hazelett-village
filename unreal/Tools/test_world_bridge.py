import json
import math
import unittest
from world_bridge import convert, preview


class WorldTests(unittest.TestCase):
    def setUp(self):
        self.data = dict(world='hazelett', schema_version=18, missions={'town': {'day': 4}},
                         terrain_pins={'4,2': 0.76}, object_changes={'tree-12': {'cut': True}},
                         combat={'vitals': {}}, gathering={'wood': 28}, critters={'rabbit-1': {}},
                         players={}, unknown_layer={'keep': True})
        for slot in range(1, 9):
            self.data['players'][f'local-{slot}'] = dict(slot=slot, position=[slot, .9, -3],
                name=f'Player {slot}', color='#80ae71', gear={'kind':'hammer','pick':{},'hits':{}},
                yaw=math.pi / 2, look={'hair':'orchard'})

    def encode(self):
        return json.dumps(self.data).encode()

    def test_all_eight(self):
        raw = self.encode()
        _, result, count = preview(raw, b'')
        self.assertEqual(count, 0)
        self.assertEqual(raw, self.encode())
        for i in range(1, 9):
            self.assertEqual(result['unreal_poses'][f'local-{i}'],
                             dict(location_cm=[300,100*i,90], yaw_deg=-90))
        self.data['schema_version'] = 19
        self.data['missions']['town']['story_gates'] = False
        self.assertEqual(result['world_v19'], self.data)

    def test_no_second_upgrade(self):
        self.data['schema_version'] = 19
        self.data['missions']['town']['story_gates'] = True
        self.assertEqual(convert(self.encode())['world_v19'], self.data)

    def test_future_world(self):
        self.data['schema_version'] = 20
        with self.assertRaises(ValueError):
            convert(self.encode())

    def test_corruption(self):
        for data in [b'{', b'{"world":1,"world":2}', b'null', b'{"v":NaN}']:
            with self.assertRaises(ValueError):
                convert(data)
        with self.assertRaises(ValueError):
            preview(self.encode(), b'{"v":2}\n')

    def test_bad_pose(self):
        for bad in [[0,1], [True,0,2], [0,None,2], [1,float('inf'),2]]:
            self.data['players']['local-1']['position'] = bad
            with self.assertRaises(ValueError):
                convert(self.encode())


if __name__ == '__main__':
    unittest.main()
