"""Local expressions on intact head meshes. All neutral deltas are zero."""
import numpy as np
from heads import LANDMARKS, ease as _step


def build(sex, slot, positions):
    if sex not in LANDMARKS or slot not in range(3):
        raise ValueError('Unknown head')
    p=np.asarray(positions,dtype=np.float64)
    if p.ndim!=2 or p.shape[1]!=3:
        raise ValueError('Expected (N, 3) glTF rest POSITION values')
    x,y,z=p.T*1000.
    a=np.abs(x)
    female=sex=='F'
    lx,ly,rx,ry,corner_x,lip,brow=LANDMARKS[sex][slot]
    side=_step(-10,10,x)
    pupil=lx*(1-side)+rx*side
    eye=ly*(1-side)+ry*side
    sign=np.tanh(x/23.)
    face=(_step(4,51,z)*_step(1590,1615,y)*_step(1746,1723,y)*_step(85,61,a))

    def bell(cx,cy,sx,sy):
        return np.exp(-((a-cx)/sx)**2-((y-cy)/sy)**2)

    def delta(dx,dy,dz):
        return (np.column_stack((dx,dy,dz))*(face*.001)[:,None]).astype(np.float32)

    # Close toward a shallow arc below the pupil. Translation dominates
    # above the eye, while the lower lid moves less. Leave a narrow crease.
    lid = _step(6, 19, a) * _step(62, 43.5, a)
    dy = y - eye
    crease = (-2.6 if female else -2.0) + 0.001 * (a - pupil) ** 2
    distance = dy - crease
    high = 9.2 if female else 7.5
    near = np.clip(distance, -9.5, high)
    fade = _step(13.6 if female else 11.8, high, distance) * _step(-19.0, -9.5, distance)
    press = lid * fade
    blink = delta(0.0 * a, -0.915 * near * press,
                  0.14 * bell(pupil, eye + 2.0, 21, 8) * lid)

    # Soften the expression with most motion at the lip corners. The
    # jaw, bridge of the nose, and upper skull do not change identity.
    corner=bell(corner_x,lip,16.,14.5)
    cheek=bell(42,lip+20,26,24)
    relax=(.80 if female else 1.55)*bell(14,brow+2.,19.,11.)*_step(eye+6.,brow,y)
    smile=delta(sign*(1.25*corner+.54*cheek),
                (1.+.08*sign)*(3.48*corner+1.25*cheek)+relax,
                -1.21*corner+.94*cheek+.28*bell(0,lip,39,17))
    forms={'Blink':blink,'Smile':smile}
    if female:
        # Ease the forelock under the scarf, above the forehead.
        tuck=_step(1719,1749,y)*_step(15,60,z)
        forms['Tuck']=(np.column_stack((-x*.052,-4.+0*x,-15.+0*z))*
                       (.001*tuck)[:,None]).astype(np.float32)
    return forms
