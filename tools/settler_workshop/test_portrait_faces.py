"""Run with python -m unittest test_portrait_faces. No art assets needed."""
import unittest

import numpy as np

from portrait_faces import build


class PortraitTests(unittest.TestCase):
    def test_identity_is_not_an_expression(self):
        for sex in "MF":
            for slot in range(3):
                keys=build(sex,slot,np.zeros((2,3)))
                self.assertEqual(set(keys), {'Blink','Smile','Tuck'} if sex=='F' else {'Blink','Smile'})

    def test_seams_and_unaffected_body(self):
        points=np.array([[35,1634,75],[35,1634,75],[35,1548,75],
                         [2,1770,80],[25,1650,-50],[125,1650,60]])/1000.
        for sex in 'MF':
            for slot in range(3):
                for name,d in build(sex,slot,points).items():
                    self.assertEqual(d.dtype,np.float32)
                    self.assertTrue(np.all(np.isfinite(d)))
                    np.testing.assert_array_equal(d[0],d[1])
                    if name=='Tuck':
                        np.testing.assert_array_equal(d[points[:,1]<1.719],0.)
                    else:
                        np.testing.assert_array_equal(d[2:],0.)

    def test_crease_and_mouth_corners(self):
        from heads import LANDMARKS
        for sex in 'MF':
            for slot,(lx,ly,rx,ry,xlip,ylip,_) in enumerate(LANDMARKS[sex]):
                for x,y in [(-lx,ly),(rx,ry)]:
                    p=np.array([[x,y+4,73],[x,y-4,73],
                                [np.sign(x)*xlip,ylip,78],[0,ylip,94]])/1000.
                    keys=build(sex,slot,p)
                    for smile in [0.,keys['Smile']]:
                        q=p+smile+keys['Blink']
                        self.assertGreater(q[0,1]-q[1,1],.00005)
                        self.assertLess(q[0,1]-q[1,1],.002)
                        np.testing.assert_array_equal(q[2:],(p+smile)[2:])
                    lift=keys['Smile'][2,1]-keys['Smile'][3,1]
                    self.assertGreater(lift,.0025)
                    self.assertLess(lift,.0045)
