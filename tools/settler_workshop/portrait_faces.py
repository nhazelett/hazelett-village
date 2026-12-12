"""Facial shape keys for the two calibrated HV Lean GLBs (Y up, +Z front).

Return relative POSITION offsets in metres. All masks are smooth functions of
rest position alone, so duplicated vertices at material or UV seams stay welded.
The eyes and lips on these sculpts are painted directly on the same surface as
the skin. Blink brings the painted upper and lower lid together, and Smile lifts
the actual lip corners, without an overlaid face or a new set of textures.
"""
import numpy as np


def _step(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def build(sex, positions, uv, colors):
    """The rest head is reference 0. Broad and Fine are alternative IDs.

    UV and sampled albedo are accepted for consistency with the other stages.
    Active expressions may be added to either full-strength identity.
    """
    if sex not in ('M', 'F'):
        raise ValueError('Expected M or F')
    p = np.asarray(positions, dtype=np.float64)
    if p.ndim != 2 or p.shape[1] != 3:
        raise ValueError('Expected (N, 3) glTF rest POSITION values')
    x, y, z = p.T * 1000.0
    a = np.abs(x)
    female = sex == 'F'
    eye = 1701.0 if female else 1697.7
    pupil = 34.5 if female else 32.5
    lip = 1633.5 if female else 1635.0
    chin = 1586.0 if female else 1579.0
    brow = 1720.0 if female else 1713.0

    def bell(cx, cy, sx, sy):
        return np.exp(-((a - cx) / sx) ** 2 - ((y - cy) / sy) ** 2)

    # Cut off behind the ear and ease the temple back into the hairline.
    face = (_step(-16, 48, z) * _step(1549, chin, y) *
            _step(1754, 1722, y) * _step(92, 66, a))
    sign = np.tanh(x / 23.0)
    jaw = bell(48, 1611, 44, 41)
    malar = bell(49, 1667, 37, 29)
    lower = bell(0, chin + 18, 71, 56)
    tip = bell(0, 1662, 18, 15)
    bridge = bell(0, 1682, 13, 31)
    browline = bell(33, brow, 31, 12)
    orbit = bell(pupil, eye, 23.0, 15.5)
    muzzle = bell(0, lip, 39, 17)
    wing = bell(13, 1659, 11, 11) * np.tanh(x / 9.0)

    def delta(dx, dy, dz):
        return (np.column_stack((dx, dy, dz)) * (face * 0.001)[:, None]).astype(np.float32)

    # Broad, slightly shorter lower face, powerful chin, wider nose,
    # level brows and a more pronounced outer cheek.
    broad = delta(
        sign * ((10.5 if female else 11.8) * jaw + 8.7 * malar +
                3.3 * orbit + 2.4 * browline + 0.90 * muzzle) + 2.15 * wing,
        6.8 * lower + 0.7 * muzzle + 1.6 * tip +
        (1.1 - 0.075 * (a - 23.0)) * browline - 1.3 * malar,
        3.0 * lower + 3.4 * malar - 3.4 * tip - 1.4 * bridge +
        (2.0 if female else 3.0) * browline - 1.0 * orbit)

    # Fine, longer and tapering to a smaller chin with a high cheekbone,
    # narrower nose and more arched brow. Lift the outer corner of the eyes.
    fine = delta(
        sign * (-8.2 * jaw - 2.4 * malar - 0.9 * muzzle - 1.1 * orbit) -
        1.58 * wing + 0.10 * np.sign(x) * (a - pupil) * orbit,
        -5.8 * lower - 0.85 * muzzle - 1.2 * tip + 2.9 * malar +
        (2.2 + 2.0 * np.exp(-((a - 41.0) / 14.0) ** 2)) * browline +
        (0.064 * (a - pupil) + 0.02 * (y - eye)) * orbit,
        -2.0 * lower + 1.1 * muzzle + 3.5 * tip + 2.8 * bridge +
        3.8 * malar - 1.5 * browline + 1.0 * orbit)

    # Close toward a shallow arc below the pupil. Translation dominates
    # above the eye, while the lower lid moves less. Leave a narrow crease.
    lid = _step(7, 21, a) * _step(62, 43.5, a)
    dy = y - eye
    crease = (-2.6 if female else -2.0) + 0.005 * (a - pupil) ** 2
    distance = dy - crease
    high = 10.8 if female else 8.1
    near = np.clip(distance, -7.0, high)
    fade = _step(21.0 if female else 17.0, high, distance) * _step(-23.0, -7.0, distance)
    press = lid * fade
    blink = delta(0.0 * a, -0.935 * near * press,
                  0.56 * bell(pupil, eye + 2.0, 21, 8) * lid)

    # Slight asymmetric lift of the existing mouth. Keep the centre of
    # the lips almost still and carry some of the motion into the cheeks.
    corner = bell(29.5, lip, 15.0, 13.8)
    cheek = bell(42, lip + 20, 25, 24)
    warm = 1.0 + 0.115 * sign
    # Ease the inside brow during a smile. The eyes stay on the same crease.
    relax = (1.3 if female else 2.8) * bell(14, brow + 2., 19., 11.) * _step(eye + 6., brow, y)
    smile = delta(sign * (2.35 * corner + 0.95 * cheek),
                  warm * (5.76 * corner + 2.10 * cheek) + relax +
                  0.32 * bell(pupil, eye - 9, 21, 8),
                  -2.15 * corner + 1.7 * cheek + 0.52 * muzzle)

    return {'Broad': broad, 'Fine': fine, 'Blink': blink, 'Smile': smile}
