"""The things the whole village pays for together, and the wisp lamp they share
with the building kit. Same shapes and colours as the player buildings.
"""
import math
import random

from build_kit_patterns import DARK, GREY, OAK, PINE, ink, pick, shade
from build_kit_shapes import GLOW, METAL, PLASTER, STONE, STRAW, TILE, WOOD, Mesh

IRON = ink('3b3f49')
BRASS = ink('b98a3e')
WISP = ink('4fd0a6')
LEAF = [ink(t) for t in ('5b7d3d', '6d8f48', '4a6a34')]


def limb(mesh, points, thick, thin, tone, sides=8):
    """A bent branch through a list of points."""
    n = len(points)-1
    for i, (p, q) in enumerate(zip(points, points[1:])):
        a, b = thick+(thin-thick)*i/n, thick+(thin-thick)*(i+1)/n
        mesh.round(p, q, a, tone, sides, WOOD, (i == 0, i == n-1), b/a, seed=i)


def ball(mesh, at, r, tone, kind, sides=8, squash=1.):
    """A small faceted ball."""
    rings = 5
    def spot(i, j):
        a, b = math.pi*i/rings, 2*math.pi*j/sides
        return (at[0]+r*math.sin(a)*math.cos(b), at[1]+r*math.sin(a)*math.sin(b), at[2]+r*squash*math.cos(a))
    for i in range(rings):
        for j in range(sides):
            quad = [spot(i, j), spot(i+1, j), spot(i+1, j+1), spot(i, j+1)]
            if i == 0:
                quad = quad[:3]
            elif i == rings-1:
                quad = [quad[0], quad[1], quad[3]]
            way = [sum(p[k] for p in quad)/len(quad)-at[k] for k in range(3)]
            mesh.outward(quad, [(0, 0), (.05, 0), (.05, .05), (0, .05)][:len(quad)], tone, kind, way)


def jar(mesh, x, y, z, size=1.):
    """Wisp glow behind an iron cage."""
    ball(mesh, (x, y, z), 11*size, WISP, GLOW, 8, 1.15)
    for k in range(6):
        a = math.pi*k/3
        old = None
        for j in range(5):
            t = -1.1+2.2*j/4
            r = 13.6*size*math.cos(t*.72)
            new = (x+r*math.cos(a), y+r*math.sin(a), z+15*size*math.sin(t))
            if old:
                mesh.beam(old, new, 1.8*size, 1.8*size, IRON, METAL, .3, up=(math.cos(a), math.sin(a), .01))
            old = new
    for dz, r, h in ((-15.5, 9, 3.4), (15, 10.5, 3.4), (18.6, 6.5, 4)):
        mesh.round((x, y, z+(dz-h/2)*size), (x, y, z+(dz+h/2)*size), r*size, IRON, 10, METAL)


def wisp_lamp(size=1.):
    """A crooked branch planted in stones, with a jar of wisp glow hanging from it.
    The jar hangs at (0, 34, 160), like the plain post lantern."""
    mesh = Mesh()
    draw = random.Random('wisp lamp')
    for i in range(5):
        a = 2*math.pi*i/5+.3
        mesh.box((15*math.cos(a), 15*math.sin(a), 7), (17, 15, 17+draw.uniform(-3, 4)), pick(('foot', i), GREY), STONE, bevel=3.4)
    limb(mesh, [(0, 0, 0), (2, -5, 52), (-1, -9, 104), (1, -6, 152), (0, 4, 189), (0, 17, 206), (0, 31, 208), (0, 38, 201)],
         8.6, 3., DARK[2])
    limb(mesh, [(1, -7, 128), (3, 2, 148), (2, 13, 161)], 4.4, 1.6, DARK[1], 7)
    limb(mesh, [(0, -8, 88), (-4, -17, 101), (-4, -26, 106)], 3.8, 1.2, DARK[1], 7)
    for i, (p, way) in enumerate((((-4, -28, 107), (-.4, -.8, .4)), ((-5, -22, 107), (-.7, .1, .7)), ((2, 14, 164), (.5, .5, .7)),
                                  ((3, 9, 158), (.8, -.2, .5)), ((0, 38, 205), (.1, .8, .6)), ((0, 22, 211), (-.3, 0, .95)))):
        for k in range(3):
            leaf(mesh, (p[0]+k, p[1]-k, p[2]), way, 7.5+k, pick(('leaf', i, k), LEAF, .08))
    mesh.round((0, 34, 178), (0, 34, 203), 1.2, IRON, 6, METAL)
    jar(mesh, 0, 34, 160, 1.05)
    return mesh


def rose(mesh, at, way, r, tone):
    """Five petals around a heart. Way is the direction it faces."""
    x = (-way[1], way[0], 0.) if abs(way[2]) < .95 else (1., 0., 0.)
    s = math.sqrt(sum(k*k for k in x))
    x = [k/s for k in x]
    y = (way[1]*x[2]-way[2]*x[1], way[2]*x[0]-way[0]*x[2], way[0]*x[1]-way[1]*x[0])
    at = [at[k]+way[k]*r*.3 for k in range(3)]
    put = lambda u, v, w: tuple(at[k]+x[k]*u+y[k]*v+way[k]*w for k in range(3))
    for ring_, (n, far, lift, hue) in enumerate(((5, 1., .12, .92), (5, .66, .38, 1.04))):
        for i in range(n):
            a = 2*math.pi*(i+ring_*.5)/n
            half = .74
            points = [put(0, 0, r*lift*.4), put(r*far*.72*math.cos(a-half), r*far*.72*math.sin(a-half), r*lift),
                      put(r*far*1.06*math.cos(a), r*far*1.06*math.sin(a), r*(lift+.16)),
                      put(r*far*.72*math.cos(a+half), r*far*.72*math.sin(a+half), r*lift)]
            hue_ = shade(tone, hue*(1.04 if i % 2 else .96))
            uv = [(0, 0), (.05, 0), (.05, .05), (0, .05)]
            for tri in ((0, 1, 2), (0, 2, 3)):
                mesh.outward([points[k] for k in tri], [uv[k] for k in tri], hue_, PLASTER, way)
                mesh.outward([points[k] for k in tri], [uv[k] for k in tri], shade(hue_, .8), PLASTER, [-k for k in way])
    ball(mesh, put(0, 0, r*.45), r*.3, shade(tone, .82), PLASTER, 6)


def leaf(mesh, at, way, size, tone):
    """One folded leaf, seen from both sides."""
    draw = random.Random(repr(at))
    a = draw.uniform(0, 2*math.pi)
    x = (-way[1], way[0], 0.) if abs(way[2]) < .95 else (1., 0., 0.)
    s = math.sqrt(sum(k*k for k in x))
    x = [k/s for k in x]
    y = (way[1]*x[2]-way[2]*x[1], way[2]*x[0]-way[0]*x[2], way[0]*x[1]-way[1]*x[0])
    u = [x[k]*math.cos(a)+y[k]*math.sin(a)+way[k]*.45 for k in range(3)]
    v = [-x[k]*math.sin(a)+y[k]*math.cos(a) for k in range(3)]
    put = lambda p, q, w: tuple(at[k]+u[k]*p*size+v[k]*q*size+way[k]*w*size for k in range(3))
    root, tip = put(0, 0, 0), put(1.7, 0, .1)
    for side in (-1, 1):
        wing = put(.8, side*.55, .28)
        hue = shade(tone, 1.06 if side > 0 else .9)
        mesh.outward([root, wing, tip], [(0, 0), (.05, .05), (.1, 0)], hue, STRAW, way)
        mesh.outward([root, wing, tip], [(0, 0), (.05, .05), (.1, 0)], shade(hue, .8), STRAW, [-k for k in way])


def rose_arch():
    """Over the road where it enters the village. Clear for a wagon: 4.6 m wide
    and more than 3 m high. The road runs along X."""
    mesh = Mesh()
    draw = random.Random('rose arch')
    half, rise, flat = 246., 214., 150.
    def curve(t, r=0.):
        """t runs from one foot to the other. r is how far outside the frame."""
        up = 1.4
        total = 2*rise*up+math.pi*(half+flat)*.5
        d = t*total
        if d < rise*up:
            return (-half-r, d/up), (-1., 0.)
        if d > total-rise*up:
            return (half+r, (total-d)/up), (1., 0.)
        a = math.pi*(1-(d-rise*up)/(total-2*rise*up))
        n = (math.cos(a)*flat, math.sin(a)*half)
        s = math.hypot(*n)
        n = n[0]/s, n[1]/s
        return (half*math.cos(a)+n[0]*r, rise+flat*math.sin(a)+n[1]*r), n
    steps = 34
    for x in (-34, 34):
        limbs = [curve(i/steps)[0] for i in range(steps+1)]
        for i, (p, q) in enumerate(zip(limbs, limbs[1:])):
            upright = i < 11 or i >= steps-11
            mesh.beam((x, *p), (x, *q), 11 if upright else 9, 11 if upright else 9, OAK[(i//4) % 4], up=(1, 0, 0), bevel=1.4, seed=1)
        for s in (-1, 1):
            mesh.box((x, s*half, 13), (27, 27, 27), pick(('foot', x, s), GREY), STONE, along=2, bevel=3)
            mesh.box((x, s*half, 30), (19, 19, 8), pick(('collar', x, s), GREY), STONE, along=2, bevel=2)
    for i in range(1, 27):
        (y, z), n = curve(i/27)
        if z > 44:
            mesh.beam((-36, y, z), (36, y, z), 5, 5, PINE[i % 4], up=(0, *n), bevel=.7)
    # Two climbing stems on each side, crossing between the frames.
    for k in range(4):
        side = k % 2
        points = []
        for i in range(30):
            t = i/29*.54
            t = 1-t if side else t
            (y, z), n = curve(t, 5+3*math.sin(i*.9+k))
            points.append((34*math.sin(i*.42+k*1.7), y, z))
        limb(mesh, points, 4.4, 1.7, ink('5f4a34'), 6)
    tones = [ink(t) for t in ('e39aa9', 'd9788e', 'f1d9c4', 'eab8a6', 'c95f78')]
    for i in range(520):
        t = draw.uniform(.03, .97)
        (y, z), n = curve(t, draw.uniform(1, 13))
        if z < 26 or draw.random() > .4+z/420:
            continue
        x = draw.uniform(-48, 48)
        out = (x/60+draw.uniform(-.3, .3), n[0]+draw.uniform(-.35, .35), n[1]+draw.uniform(-.35, .35))
        s = math.sqrt(sum(k*k for k in out))
        out = tuple(k/s for k in out)
        spot = (x, y, z)
        if i % 5:
            for k in range(2):
                leaf(mesh, tuple(c+draw.uniform(-5, 5) for c in spot), out, draw.uniform(8, 13), pick(('leaf', i, k), LEAF, .12))
        else:
            rose(mesh, spot, out, draw.uniform(8.5, 14), draw.choice(tones))
    # Two wisp jars light the way through after dark.
    for x in (-34, 34):
        mesh.round((x, 0, 325), (x, 0, 365), 1.2, IRON, 6, METAL)
        jar(mesh, x, 0, 311, .95)
    return mesh


def long_table():
    """Room for everyone. Long along Y, with benches, places set and lanterns
    overhead. 6.2 m by 2.6 m."""
    mesh = Mesh()
    draw = random.Random('long table')
    # The top is three heartwood planks with a wavy edge.
    warm = [ink(t) for t in ('a8602f', '9b572c', 'b46b35')]
    n = 7
    for i, x in enumerate((-31, 0, 31)):
        for k in range(n):
            y = -285+570*(k+.5)/n
            edge = 0 if i == 1 else 3.2*math.sin(k*1.9+i)
            mesh.box((x+(edge if i else -edge)*.5, y, 76), (30.6+abs(edge), 570/n+.4, 7), shade(warm[i], 1+.02*(k % 2)), bevel=.5 if 0 < k < n-1 else 1.4, seed=i)
    for y in (-215, 0, 215):
        for s in (-1, 1):
            limb(mesh, [(s*36, y, 0), (s*25, y+4*s, 34), (s*31, y, 73)], 8.4, 6.6, DARK[2], 9)
        mesh.beam((-30, y, 38), (30, y, 38), 9, 9, DARK[1], up=(0, 0, 1), bevel=1.4)
    mesh.beam((0, -215, 40), (0, 215, 40), 8, 10, DARK[0], bevel=1.2)
    for s in (-1, 1):
        # Benches, each a split log on short legs.
        for k in range(2):
            y = -145+290*k
            mesh.box((s*88, y, 43), (33, 270, 7), OAK[(k+s) % 4], bevel=1.8)
            for v in (-100, 100):
                for q in (-1, 1):
                    mesh.round((s*88+q*11, y+v, 0), (s*88+q*8, y+v, 41), 4.6, DARK[1], 8)
    # A runner, plates and mugs, then the middle of the table.
    for k in range(18):
        mesh.box((0, -255+30*k, 80.2), (27, 30.2, 1.1), ink('2f6a6a') if k % 2 else ink('e9d8b4'), PLASTER, bevel=.2)
    for i in range(6):
        y = -242+97*i
        for s in (-1, 1):
            mesh.round((s*34, y, 79.6), (s*34, y, 82), 11.5, ink('efe5cf'), 14, TILE)
            mesh.round((s*34, y, 81.6), (s*34, y, 82.6), 8.2, ink('d9c8a4'), 14, TILE)
            mesh.round((s*29, y+20, 79.6), (s*29, y+20, 91), 4.6, [ink('a4553c'), ink('40707a'), ink('c79f58')][(i+s) % 3], 10, TILE)
            mesh.beam((s*29+5, y+20, 82), (s*29+5, y+20, 89), 2, 5, DARK[1], bevel=.5, up=(1, 0, 0))
    for k, y in enumerate((-190, -65, 65, 190)):
        if k % 2:
            # A bowl of apples.
            mesh.round((0, y, 80.6), (0, y, 88), 10, DARK[2], 12, taper=1.55)
            for j in range(6):
                a = j*math.pi/3
                ball(mesh, (8*math.cos(a), y+8*math.sin(a), 92), 5.4, [ink('b9583a'), ink('8a9a45'), ink('c98a35')][j % 3], TILE, 7)
            ball(mesh, (0, y, 96), 5.4, ink('b9583a'), TILE, 7)
        else:
            # Wildflowers in a jug.
            mesh.round((0, y, 80.6), (0, y, 98), 7, ink('e6d8b8'), 10, TILE, taper=.78)
            for j in range(9):
                a, r = j*2.4, 3+j*1.1
                tip = (r*math.cos(a), y+r*math.sin(a), 112+draw.uniform(-4, 9))
                mesh.round((r*.3*math.cos(a), y+r*.3*math.sin(a), 96), tip, .8, LEAF[j % 3], 5, STRAW)
                rose(mesh, tip, (.35*math.cos(a), .35*math.sin(a), .87), 4.2, [ink('e39aa9'), ink('e8b84f'), ink('efe5cf'), ink('a99bd8')][j % 4])
    # A post at each end and a line of lanterns between them.
    for s in (-1, 1):
        limb(mesh, [(0, s*318, 0), (4, s*322, 90), (0, s*318, 178), (0, s*310, 252)], 9.5, 6.4, DARK[2], 9)
        for i in range(4):
            a = math.pi*(i+.5)/2
            mesh.box((15*math.cos(a), s*318+15*math.sin(a), 7), (18, 17, 18), pick(('post', s, i), GREY), STONE, bevel=3.2)
    sag = lambda y: 200+48*(y/310)**2
    line = [(0, -310+31*i, sag(-310+31*i)) for i in range(21)]
    for p, q in zip(line, line[1:]):
        mesh.beam(p, q, 1.8, 1.8, ink('8a7350'), STRAW, .3, up=(1, 0, 0))
    for i, y in enumerate((-217, -124, -31, 62, 155, 248)):
        z = sag(y)
        mesh.round((0, y, z-9), (0, y, z), .9, IRON, 5, METAL)
        glow = [ink('ffc566'), WISP][i % 2]
        ball(mesh, (0, y, z-19), 8.4, glow, GLOW, 8, 1.1)
        for dz in (-28.6, -9.6):
            mesh.round((0, y, z+dz-1.4), (0, y, z+dz+1.4), 6.4, BRASS, 9, METAL)
    return mesh


VILLAGE = dict(wisp_lamp=wisp_lamp, rose_arch=rose_arch, long_table=long_table)
