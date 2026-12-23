"""Make every player building piece from World/building.json.

    python Tools/make_build_kit.py [--only wall_brick,door_plank] [--out DIR]

Writes one GLB per piece to the ignored Local/BuildKit folder. Then
import_build_kit.py brings them into the project. Needs numpy, no Blender.
All shapes and colours are original to Hazelett Village.
"""
import argparse
import json
import math
import random
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

import numpy as np

import build_kit_patterns as art
import build_kit_projects as props
from build_kit_patterns import DARK, OAK, PINE, ink, pick, rect, shade
from build_kit_shapes import GLOW, METAL, PLASTER, STONE, STRAW, TILE, WOOD, Mesh, Region, Tile

ROOT = Path(__file__).resolve().parents[1]
X, Y, Z = (np.array(v, float) for v in ((1, 0, 0), (0, 1, 0), (0, 0, 1)))
W, H, RISE = 200., 240., 150.
CORE = 6.
IRON = ink('3b3f49')
AMBER = ink('ffc566')
HOLES = dict(window=[(50, 88), (150, 88), (150, 188), (50, 188)],
             doorway=[(40, -1), (160, -1), (160, 215), (40, 215)],
             arch=[(25, -1), (175, -1), (175, 130)] +
                  [(100+75*math.cos(math.pi*k/10), 130+75*math.sin(math.pi*k/10)) for k in range(1, 10)]+[(25, 130)])
LOG = 10.2
# The roof rides this far above the wall top, clear of the corner posts.
LIFT = 9.


def front(depth=0.):
    return X*depth-Y*100, Y, Z, X


def back(depth=0.):
    return X*-depth+Y*100, -Y, Z, -X


def outline(shape):
    if shape == 'low':
        return Region(rect(0, 0, W, 108))
    if shape == 'gable':
        return Region([(0, 0), (W, 0), (W, RISE+LIFT), (0, LIFT)])
    if shape == 'rise':
        return Region(rect(0, 0, W, RISE))
    return Region(rect(0, 0, W, H), [HOLES[shape]] if shape in HOLES else [])


def spans(region, low, high):
    """Stretches of a log course left standing by the outline and openings."""
    v = (low+high)/2
    a, b = 0., W
    if region.outline[2][1] > region.outline[3][1]:
        a = max(0., min(W, (high-LIFT)/RISE*W))
    rows = [(a, b)]
    for hole in region.holes:
        if min(p[1] for p in hole) < v+4 and v-4 < max(p[1] for p in hole):
            cross = []
            for p, q in zip(hole, hole[1:]+hole[:1]):
                t = min(v, max(p[1] for p in hole)-.5)
                if (p[1]-t)*(q[1]-t) < 0:
                    cross.append(p[0]+(q[0]-p[0])*(t-p[1])/(q[1]-p[1]))
            if len(cross) == 2:
                rows = [(a, min(cross)), (max(cross), b)]
    return [(p, q) for p, q in rows if q-p > 3]


def wall(shape, pattern, family):
    mesh, look = Mesh(), art.style(pattern, family)
    region = outline(shape)
    top = max(p[1] for p in region.outline)
    if pattern == 'log':
        rows = math.ceil((top-LIFT)/20)
        for j in range(rows):
            for a, b in spans(region, j*20, j*20+20):
                tone = pick(('log', j), OAK, .04)
                mesh.round((0, a-100, j*20+10), (0, b-100, j*20+10), LOG, tone, 10,
                           caps=(a > 0, b < W), seed=j)
                for s in (-1, 1):
                    if j:
                        mesh.beam((s*5.6, a-100, j*20), (s*5.6, b-100, j*20), 5, 4, ink('b39a78'), PLASTER, 0)
    else:
        sheet = art.tiles(pattern, W, H)
        sides = ((front, region), (back, region.mirror(W)))
        for face, cut in sides:
            for i, tile in enumerate(sheet):
                mesh.tile(tile, cut, face(), CORE if look['back'] else 0., i)
            if look['back']:
                mesh.flat(cut, face(), CORE, look['back'], look['kind'])
        if look['back']:
            # The top stays visible until something is built on it.
            lid = look['trim'][0]
            if shape != 'gable':
                mesh.box((0, 0, top-1.4), (2*CORE+5, W, 2.6), lid, bevel=.1)
    trims(mesh, shape, pattern, look, top)
    return mesh


def trims(mesh, shape, pattern, look, top):
    tone = look['trim'][0]
    second = look['trim'][-1]
    stone = look['trim'] is art.PALE
    kind = STONE if stone else WOOD
    deep = 25. if pattern != 'log' else 27.
    if shape == 'low':
        if pattern == 'log':
            mesh.box((0, 0, 104), (26, W, 8), second)
        elif stone:
            for i in range(4):
                mesh.box((0, -75+50*i, 112), (28, 49.4, 9), pick(('cap', i), look['trim'], .04), STONE, bevel=1.4)
        else:
            mesh.box((0, 0, 112), (26, W, 8), tone, bevel=1.2)
    if shape == 'window':
        if stone:
            for i in range(5):
                # A flat arch: wedge stones with a taller keystone.
                u = -48+24*i
                mesh.box((0, u, 197+(2 if i == 2 else 0)), (deep, 23.4, 20+(5 if i == 2 else 0)), pick(('lintel', i), look['trim'], .05), STONE, bevel=1.3)
            for s in (-1, 1):
                for j in range(4):
                    mesh.box((0, s*(54 if j % 2 else 56.5), 101+25*j), (deep-1, 9 if j % 2 else 14, 24.4), pick(('jamb', s, j), look['trim'], .05), STONE, bevel=1.2)
            mesh.box((0, 0, 84), (deep+7, 126, 9), tone, STONE, bevel=1.4)
        else:
            mesh.box((0, 0, 193), (deep+1, 126, 12), tone, bevel=1.1)
            mesh.box((0, 0, 84), (deep+7, 126, 9), tone, bevel=1.1)
            for s in (-1, 1):
                mesh.box((0, s*54, 138.5), (deep, 11, 100), second, along=2, bevel=1.1)
        wood = PINE[1] if stone else second
        for u in (-49, 0, 49):
            mesh.box((0, u, 138.5), (6, 5 if u else 4.4, 99), wood, along=2, bevel=.6)
        for v in (91, 138.5, 186):
            mesh.box((0, 0, v), (5.4, 98, 4.4), wood, bevel=.6)
        if not stone and pattern not in ('limewash', 'scaletile'):
            # Shutters outside.
            paint = {'clapboard': '3f6b74', 'chalet': 'b3523c', 'crossed': '4e6b4a', 'studs': '7d3b30'}.get(pattern)
            color = ink(paint) if paint else OAK[0]
            for s in (-1, 1):
                for k in range(3):
                    mesh.box((11.8+CORE*.4, s*(69.5+13.2*k), 138.5), (3.4, 12.8, 96), shade(color, 1+.05*(k % 2)), along=2, bevel=.6)
                for v in (108, 169):
                    mesh.box((14.8+CORE*.4, s*82.6, v), (2.6, 37, 6), shade(color, .8), bevel=.5)
    if shape == 'doorway':
        if stone:
            for s in (-1, 1):
                for j in range(7):
                    mesh.box((0, s*(66 if j % 2 else 69), 15.4+30.7*j), (deep, 13 if j % 2 else 20, 30.2), pick(('post', s, j), look['trim'], .05), STONE, along=2, bevel=1.4)
            for i in range(5):
                u = -60+30*i
                mesh.box((0, u, 226+(2 if i == 2 else 0)), (deep, 29.4, 22+(5 if i == 2 else 0)), pick(('lint', i), look['trim'], .05), STONE, bevel=1.4)
        else:
            for s in (-1, 1):
                mesh.box((0, s*65, 108), (deep, 11, 216), second, along=2, bevel=1.1)
            mesh.box((0, 0, 221), (deep+1, 146, 13), tone, bevel=1.1)
    if shape == 'arch':
        n = 11
        for i in range(n):
            a, b = math.pi*i/n, math.pi*(i+1)/n
            ring = [(100+r*math.cos(t), 130+r*math.sin(t)) for r, t in ((74, a), (89, a), (89, b), (74, b))]
            color = pick(('vou', i), look['trim'], .06) if stone else second
            for face, mirror in ((front, False), (back, True)):
                tile = Tile([(W-u, v) for u, v in ring[::-1]] if mirror else ring, color, kind, (a+b)/2+math.pi/2, 7., .25 if stone else 0, 1. if stone else 0., key=('vou', i if stone else 0))
                mesh.tile(tile, Region(rect(-20, -20, W+40, H+40)), face(), CORE)
            p, q = [(0, 74*math.cos(t), 130+74*math.sin(t)) for t in (a, b)]
            mid = np.array((0, math.cos((a+b)/2), math.sin((a+b)/2)))
            d = CORE+6
            mesh.outward([np.array(p)+X*d, np.array(q)+X*d, np.array(q)-X*d, np.array(p)-X*d], [(0, 0), (.2, 0), (.2, .2), (0, .2)], shade(color, .85), kind, -mid)
        for s in (-1, 1):
            if stone:
                for j in range(5):
                    mesh.box((0, s*(81.5 if j % 2 else 83.5), 13+26*j), (deep+.8, 15 if j % 2 else 19, 25.5), pick(('imp', s, j), look['trim'], .05), STONE, along=2, bevel=1.3)
            else:
                mesh.box((0, s*81.5, 65), (deep+.8, 15, 130), second, along=2, bevel=1.1)


def under(mesh, size=196.):
    """The ceiling side of a floor: joists below plain boards."""
    for i in range(8):
        mesh.box((0, -87.5+25*i, -11), (size+2, 24.6, 4), pick(('deck', i), OAK, .05), WOOD, 0, bevel=.4)
    for x in (-88, -30, 30, 88):
        mesh.box((x, 0, -15.5), (11, size+2, 6), DARK[0], bevel=.7)


def floor(pattern, family):
    mesh, look = Mesh(), art.style(pattern, family)
    region = Region(rect(0, 0, W, W))
    frame = (np.array((100., -100., -8.)), Y, -X, Z)
    for i, tile in enumerate(art.tiles(pattern, W, W, True)):
        tile.high *= .8
        tile.dome = 0. if tile.kind != TILE else tile.dome
        # Boots stay level across every pattern.
        mesh.tile(tile, region, frame, 5.2, i)
    mesh.flat(region, frame, 5.2, shade(look['back'], .9), look['kind'])
    stone = family in ('stone', 'brick')
    color = look['trim'] if stone else DARK
    for s in (-1, 1):
        if stone:
            for i in range(4):
                mesh.box((s*97.5, -75+50*i, -10.5), (4.6, 49.4, 14), pick(('rim', i), color), STONE, bevel=.7)
                mesh.box((-75+50*i, s*97.5, -10.5), (49.4, 4.6, 14), pick(('rim', i), color), STONE, bevel=.7)
        else:
            mesh.box((s*97.6, 0, -11), (4.6, W, 13), color[0], bevel=.7)
            mesh.box((0, s*97.6, -11), (W, 4.6, 13), color[1], along=0, bevel=.7)
    under(mesh)
    return mesh


# Roof. The low edge is at -X and the ridge at +X, over a 3-4-5 slope.
SLOPE = 250.
DECK = 5.


def pitch(flip=False):
    """The slope's frame. Flipped, it rises toward +Y for hips and valleys."""
    if flip:
        return np.array((-100., -100., LIFT)), X, np.array((0., .8, .6)), np.array((0., -.6, .8))
    return np.array((-100., 100., LIFT)), -Y, np.array((.8, 0., .6)), np.array((-.6, 0., .8))


def cover(mesh, pattern, region, flip=False, lining=True):
    frame = pitch(flip)
    look = art.style(pattern, 'wood')
    thick = pattern in ('thatch', 'moss')
    leafy = pattern == 'leaves'
    sheet = art.tiles(pattern, W, SLOPE)
    lo, hi = min(p[1] for p in region.outline), max(p[1] for p in region.outline)
    left, right = min(p[0] for p in region.outline), max(p[0] for p in region.outline)
    for du in (-W, 0, W):
        for dv in (-SLOPE, 0):
            if du+W <= left or du >= right or dv+SLOPE*1.12 <= lo or dv >= hi:
                continue
            for i, tile in enumerate(sheet):
                poly = [(u+du, v+dv) for u, v in tile.poly]
                if max(p[1] for p in poly) < lo or min(p[1] for p in poly) > hi or \
                        max(p[0] for p in poly) < left or min(p[0] for p in poly) > right:
                    continue
                mesh.tile(Tile(poly, tile.tone, tile.kind, tile.grain, tile.high+(2 if thick else 0), tile.gap, tile.bevel, tile.dome, tile.tilt, tile.key),
                          region, frame, DECK, i)
    base = {'moss': '4a3b26', 'thatch': '8a6a38', 'slate': '39424f', 'clay': '6e3a26'}.get(pattern)
    mesh.flat(region, frame, DECK, ink(base) if base else shade(look['back'], .9), STRAW if thick or leafy else WOOD)
    if lining:
        O, U, V, N = frame
        for poly, _ in region.cut(region.outline):
            points = [O+U*p[0]+V*p[1] for p in poly][::-1]
            mesh.face(points, [(p[0]*.01, p[1]*.01) for p in poly][::-1], OAK[1], WOOD)
        # The open edge of the boards.
        n = len(region.outline)
        for i, p in enumerate(region.outline):
            q = region.outline[(i+1) % n]
            a, b = (O+U*k[0]+V*k[1] for k in (p, q))
            mesh.outward([a, b, b+N*DECK, a+N*DECK], [(0, 0), (1, 0), (1, .1), (0, .1)], DARK[0], WOOD,
                         U*(q[1]-p[1])-V*(q[0]-p[0]))


def rafters(mesh):
    O, U, V, N = pitch()
    for u in (20, 100, 180):
        mesh.beam(O+U*u+V*8-N*5, O+U*u+V*246-N*5, 11, 10, DARK[u % 3], up=N)
    mesh.beam(O+U*0+V*128-N*3.4, O+U*W+V*128-N*3.4, 9, 7, DARK[1], up=N)


EAVE, VERGE = 42., 24.


def roof(shape, pattern):
    mesh = Mesh()
    if shape == 'roof':
        cover(mesh, pattern, Region(rect(0, 0, W, SLOPE)))
        rafters(mesh)
    elif shape == 'eave':
        cover(mesh, pattern, Region(rect(0, -EAVE, W, EAVE)))
        fascia(mesh, pattern, 0, W, -EAVE)
    elif shape in ('hip', 'dip'):
        # Two triangles that meet on the diagonal through (-100,-100).
        if shape == 'hip':
            one, two = [(0, 0), (W, 0), (0, SLOPE)], [(0, 0), (W, 0), (W, SLOPE)]
        else:
            one, two = [(W, 0), (W, SLOPE), (0, SLOPE)], [(0, 0), (W, SLOPE), (0, SLOPE)]
        cover(mesh, pattern, Region(one))
        cover(mesh, pattern, Region(two), True)
        a, b = np.array((-100., -100., LIFT)), np.array((100., 100., RISE+LIFT))
        up = np.array((-.6, -.6, 1.6))
        if shape == 'hip':
            caps(mesh, pattern, a, b, up, 9)
        else:
            mesh.beam(a+up*2.4, b+up*2.4, 13, 3, ink('6b7078') if pattern in ('slate', 'checkroof') else DARK[1], up=up)
        mesh.beam(a-up*6, b-up*6, 11, 9, DARK[0], up=up)
    elif shape == 'eavehip':
        # Turns the corner under a hip, mitred on the diagonal.
        e = EAVE
        x = e*.8
        cover(mesh, pattern, Region([(0, -e), (W+x, -e), (W, 0), (0, 0)]))
        cover(mesh, pattern, Region([(-x, -e), (W, -e), (W, 0), (0, 0)]), True)
        fascia(mesh, pattern, 0, W+x, -e)
        fascia(mesh, pattern, -x, W, -e, True)
        a, b = np.array((-100.-x, -100.-x, LIFT-e*.6)), np.array((-100., -100., LIFT))
        caps(mesh, pattern, a, b, np.array((-.6, -.6, 1.6)), 2)
    elif shape.startswith('verge'):
        # verge_l and verge_r close a gable end. The _e versions also turn the eave.
        low = -EAVE if shape.endswith('e') else 0.
        a, b = (-VERGE, 0.) if shape[6] == 'l' else (W, W+VERGE)
        cover(mesh, pattern, Region([(a, low), (b, low), (b, SLOPE), (a, SLOPE)]))
        O, U, V, N = pitch()
        edge = a if shape[6] == 'l' else b
        paint = shade(ink('f0e7d2'), .95) if pattern in ('checkroof', 'clay') else DARK[2]
        mesh.beam(O+U*edge+V*low-N*2, O+U*edge+V*SLOPE-N*2, 6, 24, paint, up=N, bevel=1.2)
        for v in (30., 120., 210.):
            mesh.beam(O+U*(0 if edge < 0 else W)+V*v-N*5, O+U*edge+V*v-N*5, 9, 8, DARK[0], up=N)
        if low:
            fascia(mesh, pattern, a, b, low)
    elif shape == 'ridge':
        caps(mesh, pattern, np.array((0., -100., LIFT+3)), np.array((0., 100., LIFT+3)), Z, 7)
        mesh.box((0, 0, LIFT-9), (10, W, 16), DARK[0])
    elif shape in ('ridge_l', 'ridge_r'):
        s = 1 if shape == 'ridge_l' else -1
        caps(mesh, pattern, np.array((0., s*100., LIFT+3)), np.array((0., s*(VERGE+103), LIFT+3)), Z, 1)
        mesh.box((0, s*(VERGE/2+102), LIFT-9), (10, VERGE+4, 16), DARK[0])
        # A small carved finial.
        mesh.box((0, s*(VERGE+104), LIFT+6), (11, 8, 40), DARK[1], along=2, bevel=1.6)
        mesh.box((0, s*(VERGE+104), LIFT+31), (14, 10, 12), DARK[2], along=2, bevel=4)
    return mesh


def fascia(mesh, pattern, a, b, v, flip=False):
    O, U, V, N = pitch(flip)
    mesh.beam(O+U*a+V*v+N*0, O+U*b+V*v+N*0, 5, 13, DARK[2], up=N, bevel=.9)


def caps(mesh, pattern, a, b, up, n):
    """Ridge tiles in the roof's own material, folded over the crest."""
    colors = dict(shake=art.CEDAR, scallop=PINE, slate=art.BLUE, clay=[ink('b9623f'), ink('a95636')], thatch=[ink('b88f4b'), ink('a98142')],
                  moss=[ink('6b4a2f'), ink('5d3f28')], scaletile=[ink('2f5f62'), ink('356b66')], checkroof=[ink('4a5668'), ink('566377')],
                  leaves=[ink('7a5a34'), ink('6b4a2f')], toadstool=[ink('efe0c2'), ink('e0cfae')])[pattern]
    kind = STRAW if pattern == 'thatch' else TILE if pattern in ('clay', 'scaletile', 'checkroof', 'toadstool') else STONE if pattern == 'slate' else WOOD
    way = (b-a)/n
    up = up/math.sqrt(up @ up)
    side = np.cross(way, up)
    side /= math.sqrt(side @ side)
    flat = way/math.sqrt(way @ way)
    fall = .75 if abs(way[2]) < 1 else .53
    if pattern == 'thatch':
        mesh.round(a+up*4, b+up*4, 15, colors[0], 10, STRAW, seed=1)
        for i in range(n+1):
            p = a+way*(i if n > 1 else .5)
            mesh.round(p-flat*1.6+up*4, p+flat*1.6+up*4, 16.4, colors[1], 10, WOOD)
        return
    for i in range(n):
        p, q = a+way*i, a+way*(i+1)+flat*(2 if i < n-1 else 0)
        lift = .5*(i % 2)
        for s in (-1, 1):
            out = side*s*18-up*18*fall
            normal = up*18+side*s*18*fall
            normal /= math.sqrt(normal @ normal)
            mid = out*.5+up*(9+lift)
            mesh.beam(p+mid, q+mid, 23, 4.4, pick(('cap', i, s), colors), kind, 1., up=normal, seed=i)


def post(kind):
    """Closes a corner or a free wall end. Drawn by the game, never placed."""
    mesh = Mesh()
    if kind == 'log':
        for j in range(12):
            tone = pick(('log', j), OAK, .04)
            z = j*20+10
            mesh.round((0, -27, z), (0, 27, z), LOG+.25, tone, 10, seed=j)
            mesh.round((-27, 0, z), (27, 0, z), LOG+.2, shade(tone, .96), 10, seed=j+20)
    elif kind in ('stone', 'brick'):
        for j in range(8):
            long, short = 32, 26
            a, b = (long, short) if j % 2 else (short, long)
            colors = art.PALE if kind == 'stone' else art.PALE if j % 4 == 0 else art.BRICK
            mesh.box((0, 0, j*30+15), (a, b, 29.4), pick((kind, j), colors, .05), STONE, along=2, bevel=1.6)
    else:
        color = dict(timber=DARK[1], painted=ink('efe5cf'), chalet=ink('2f6a6a'))[kind]
        mesh.box((0, 0, H/2), (26, 26, H), color, along=2, bevel=1.8)
        if kind != 'painted':
            for z in (9, H-9):
                mesh.box((0, 0, z), (28.4, 28.4, 13), shade(color, .86), along=2, bevel=1.6)
    return mesh


def pillar(pattern, family):
    mesh = Mesh()
    look = art.style(pattern, family)
    if pattern == 'log':
        mesh.round((0, 0, 0), (0, 0, H), 14, OAK[0], 12, taper=.93)
        for z in (14, H-14):
            mesh.round((0, 0, z-4), (0, 0, z+4), 15.4, IRON, 12, METAL)
        return mesh
    if pattern in ('plank', 'panel', 'braced'):
        mesh.box((0, 0, H/2-1), (22, 22, H-2), DARK[0], along=2, bevel=2.4 if pattern != 'panel' else 1.)
        mesh.box((0, 0, 10), (31, 31, 20), DARK[1], along=2, bevel=2)
        mesh.box((0, 0, H-8), (31, 31, 16), DARK[1], along=2, bevel=2)
        if pattern == 'panel':
            for s in (-1, 1):
                mesh.box((s*11, 0, 124), (3, 13, 180), OAK[0], along=2, bevel=1.2)
                mesh.box((0, s*11, 124), (13, 3, 180), OAK[0], along=2, bevel=1.2)
        if pattern == 'braced':
            for x, y in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                old = np.array((x*8., y*8., 158.))
                for k in range(1, 6):
                    t = k/5*math.pi/2
                    new = np.array((x*(8+62*(1-math.cos(t))), y*(8+62*(1-math.cos(t))), 158+72*math.sin(t)))
                    mesh.beam(old, new, 11, 11, DARK[2], up=(y, x, .01), bevel=.4, seed=1)
                    old = new
        return mesh
    colors = dict(fieldstone=art.GREY+art.WARM[:2], ledge=art.GREY+art.WARM, cut=art.WARM, castle=art.GREY, banded=art.GREY, brick=art.BRICK, flemish=art.BRICK)[pattern]
    draw = random.Random(pattern)
    z, j = 0., 0
    step = dict(ledge=9, brick=10, flemish=10, fieldstone=24, castle=38, cut=29).get(pattern, 24)
    while z < H-2:
        h = min(H-z, step*(draw.uniform(.8, 1.2) if pattern in ('ledge', 'fieldstone') else 1))
        if H-z-h < step*.4:
            h = H-z
        size = 34+(draw.uniform(-2.5, 2.5) if pattern in ('ledge', 'fieldstone') else 0)
        tone = colors if pattern != 'banded' else (art.PALE if j % 3 == 1 else art.GREY)
        if pattern == 'flemish' and j % 2:
            tone = art.SMOKE
        cut = (.38 if j % 2 else .62)*size
        for part, (y, w) in enumerate(((-size/2+cut/2, cut), (cut/2, size-cut))):
            box = ((0, y, z+h/2), (size, w-.5, h-.5)) if j % 2 else ((y, 0, z+h/2), (w-.5, size, h-.5))
            mesh.box(*box, pick((pattern, j, part), tone, .06), STONE, along=2, bevel=min(2.4, h*.12))
        z += h
        j += 1
    mesh.box((0, 0, H-6), (43, 43, 12), look['trim'][0], STONE, along=2, bevel=2)
    mesh.box((0, 0, 8), (43, 43, 16), look['trim'][1], STONE, along=2, bevel=2)
    return mesh


def stairs(pattern, family):
    """Twelve treads up to the next storey, over two tiles."""
    mesh = Mesh()
    look = art.style(pattern, family)
    for i in range(12):
        x, z = -200+400*(i+.5)/12, 20*(i+1)
        if family == 'wood':
            for k in (-1, 1):
                mesh.box((x+k*8.6, 0, z-3), (17, 178, 6), pick(('tread', i, k), PINE), bevel=.9)
            mesh.box((x-15, 0, z-13), (3, 172, 15), DARK[1], bevel=.4)
        else:
            tones = art.BRICK if pattern == 'brick' else art.GREY+art.WARM if pattern == 'fieldstone' else art.PALE
            n = {'brick': 8, 'fieldstone': 5}.get(pattern, 4)
            for k in range(n):
                w = 184/n
                mesh.box((x, -92+w*(k+.5), z-10), (34, w-.5, 19.6), pick((pattern, i, k), tones, .06), STONE, bevel=1.3)
            if i:
                mesh.box((x, 0, z-20-min(20*i, 34)/2), (33.4, 180, min(20*i, 34)), shade(look['back'], .9), STONE, bevel=.2)
    slope = np.array((400., 0., 240.))
    for s in (-1, 1):
        if family == 'wood':
            mesh.beam((-196, s*91, -2), (200, s*91, 236), 8, 28, DARK[0], up=(-.51, 0, .86), bevel=1.2)
    return mesh


def grip(mesh, x, y, z, ring=True):
    """An iron ring on both faces."""
    for s in (-1, 1):
        mesh.box((x+s*5.8, y, z+6), (2.6, 7, 11), IRON, METAL, bevel=.6)
        for k in range(8):
            a, b = 2*math.pi*k/8, 2*math.pi*(k+1)/8
            mesh.beam((x+s*8, y+6*math.sin(a), z+6*math.cos(a)), (x+s*8, y+6*math.sin(b), z+6*math.cos(b)), 2, 2, IRON, METAL, .2, up=(1, 0, 0))


def leaf(pattern, family, wide, high, hinge):
    """A door or gate, hung from its -Y edge at the origin."""
    mesh = Mesh()
    region = Region(rect(0, 0, wide, high))
    look = art.style(pattern, family)
    sheet = art.tiles(pattern, wide, high)
    faces = (((np.array((0., 0., 2.))), Y, Z, X), (np.array((0., wide, 2.)), -Y, Z, -X))
    for side, face in enumerate(faces):
        for i, tile in enumerate(sheet):
            # Thinner than on a wall, but crossing bars must keep their order.
            tile.high = min(tile.high*.6, 3.) if tile.high > 3 else tile.high
            mesh.tile(tile, region, face, 2.6 if look['back'] else .6, i)
        if look['back']:
            mesh.flat(region, face, 2.6, look['back'], look['kind'])
    frame = look['trim'][0]
    if pattern not in ('plank', 'batten'):
        for y in (4.5, wide-4.5):
            mesh.box((0, y, high/2+2), (12, 9, high), frame, along=2, bevel=1)
        for z in (7, high-3):
            mesh.box((0, wide/2, z), (11.4, wide-2, 11), frame, bevel=1)
    if hinge:
        # Long iron straps, but short ones where they would cross a picture.
        reach, studs = (.12, (.03, .08)) if pattern in ('star', 'sunrise', 'chalet') else (.58, (.1, .3, .52))
        for z in (high*.2, high*.8):
            for s in (-1, 1):
                mesh.box((s*6.8, wide*(.02+reach/2), z), (1.8, wide*reach, 7), IRON, METAL, bevel=.5)
                for y in studs:
                    mesh.box((s*8, wide*y+4, z), (1.6, 3, 3), shade(IRON, 1.4), METAL, bevel=.7)
        grip(mesh, 0, wide-13, high*.47)
    return mesh


def gate(pattern, family):
    if pattern in ('willow', 'lattice', 'sunrise', 'briar'):
        return leaf(pattern, family, 180, 112, True)
    mesh = Mesh()
    n = 9
    for i in range(n):
        tall = 104+(10*math.sin(math.pi*(i+.5)/n) if pattern == 'picket' else 0)
        white = pattern == 'picket'
        color = pick(('pale', i), [ink('efe5cf'), ink('e4d8bd')] if white else OAK)
        mesh.box((2, 10+20*i, 6+tall/2), (4, 13 if white else 18.6, tall), color, along=2, bevel=1.4)
        if white:
            mesh.beam((2, 10+20*i, 3+tall), (2, 10+20*i, 13+tall), 4, 9.2, color, up=(0, 1, 0), bevel=3)
    dark = ink('e4d8bd') if pattern == 'picket' else DARK[0]
    for z in (24, 92):
        mesh.box((-3, 90, z), (6, 178, 11), dark, bevel=1)
    mesh.beam((-3, 6, 28), (-3, 174, 88), 5.6, 10, dark, up=(0, 0, 1), bevel=1)
    for z in (24, 92):
        mesh.box((-6.6, 40, z), (1.8, 76, 6), IRON, METAL, bevel=.5)
    grip(mesh, 0, 168, 62)
    return mesh


def fence(pattern, family):
    mesh = Mesh()
    look = art.style(pattern, family)
    def posts(size, high, color, kind=WOOD, cap=True):
        # Half posts, so two fences share a whole one.
        for s in (-1, 1):
            mesh.box((0, s*100, high/2-6), (size, size, high+12), color, kind, along=2, bevel=1.6)
            if cap:
                mesh.box((0, s*100, high+2), (size+3, size+3, 5), shade(color, 1.1), kind, along=2, bevel=1.8)
    if pattern == 'rail':
        posts(15, 104, DARK[2])
        for z, dip in ((40, 3), (82, -3)):
            mesh.round((0, -100, z+dip), (0, 100, z-dip), 7.4, OAK[0], 8, taper=.9, seed=z)
    elif pattern == 'picket':
        white = [ink('efe5cf'), ink('e4d8bd')]
        posts(12, 100, white[0])
        for z in (30, 76):
            mesh.box((-3, 0, z), (5, 196, 9), white[1], bevel=.8)
        for i in range(10):
            y = -90+20*i
            mesh.box((2, y, 50), (4, 11, 88), pick(('pk', i), white, .02), along=2, bevel=1)
            mesh.beam((2, y, 91), (2, y, 101), 4, 7.6, white[0], up=(0, 1, 0), bevel=3)
    elif pattern == 'palisade':
        for i in range(8):
            y = -87.5+25*i
            tall = 196+9*math.sin(i*2.3)
            tone = pick(('stake', i), OAK)
            mesh.round((0, y, -12), (0, y, tall), 12.2, tone, 9, caps=(False, False), seed=i)
            mesh.round((0, y, tall), (0, y, tall+30), 12.2, shade(tone, 1.25), 9, caps=(False, False), taper=.08, seed=i)
        for s in (-1, 1):
            mesh.box((s*12, 0, 134), (6, W, 12), DARK[0], bevel=1.2)
        for i in range(8):
            mesh.box((15.6, -87.5+25*i, 134), (3, 4, 4), IRON, METAL, bevel=1)
    elif pattern in ('willow', 'lattice', 'briar'):
        region = Region(rect(0, 0, W, 104))
        sheet = art.tiles(pattern, W, H)
        for face, cut in ((front(), region), (back(), region)):
            for i, tile in enumerate(sheet):
                mesh.tile(tile, cut, face, 0., i)
        posts(14, 112, DARK[2])
        mesh.box((0, 0, 106), (13, 192, 7), DARK[1], bevel=1.2)
    else:
        region = Region(rect(0, 0, W, 88))
        for face, cut in ((front(), region), (back(), region)):
            for i, tile in enumerate(art.tiles(pattern, W, H)):
                mesh.tile(tile, cut, face, 9., i)
            mesh.flat(cut, face, 9., look['back'], look['kind'])
        for i in range(5):
            tone = art.PALE if pattern == 'brick' else art.GREY
            mesh.box((0, -80+40*i, 92), (33, 39.4, 10), pick(('cope', i), tone, .06), STONE, bevel=2)
        for s in (-1, 1):
            for j in range(4):
                a, b = (34, 30) if j % 2 else (30, 34)
                mesh.box((0, s*100, 13+26*j), (a, b, 25.6), pick(('pier', j), art.PALE if pattern == 'brick' else art.WARM, .06), STONE, along=2, bevel=1.8)
            mesh.box((0, s*100, 109), (40, 40, 9), art.PALE[1], STONE, bevel=2.4)
    return mesh


def lamp(mesh, at, size=1.):
    x, y, z = at
    mesh.box((x, y, z), (15*size, 15*size, 22*size), AMBER, GLOW, bevel=1)
    for sx in (-1, 1):
        for sy in (-1, 1):
            mesh.box((x+sx*8*size, y+sy*8*size, z), (2.4*size, 2.4*size, 25*size), IRON, METAL, bevel=.4)
    for dz, w, h in ((-13.4, 21, 4), (13.4, 24, 4), (17.4, 16, 5), (21.4, 8, 5)):
        mesh.box((x, y, z+dz*size), (w*size, w*size, h*size), IRON, METAL, bevel=1)


def lantern(pattern):
    mesh = Mesh()
    if pattern == 'post':
        for i, (x, y) in enumerate(((9, 8), (-9, 7), (0, -11))):
            mesh.box((x, y, 8), (19, 18, 20), pick(('foot', i), art.GREY), STONE, bevel=3)
        mesh.box((0, 0, 104), (13, 13, 208), DARK[2], along=2, bevel=1.8)
        mesh.box((0, 14, 199), (10, 58, 10), DARK[0], bevel=1.6)
        mesh.beam((0, 6, 172), (0, 30, 195), 7, 8, DARK[1], up=(0, -.7, .7))
        mesh.box((0, 34, 189), (2, 2, 13), IRON, METAL, bevel=.4)
        lamp(mesh, (0, 34, 160), 1.05)
    elif pattern == 'beacon':
        for j, (w, h) in enumerate(((52, 16), (40, 30), (34, 34), (34, 34), (44, 12))):
            z = sum(k for _, k in ((52, 16), (40, 30), (34, 34), (34, 34), (44, 12))[:j])
            mesh.box((0, 0, z+h/2), (w, w, h-.5), art.GREY[j % 4], STONE, along=2, bevel=2.6)
        mesh.box((0, 0, 140), (19, 19, 26), AMBER, GLOW, bevel=1)
        for sx in (-1, 1):
            for sy in (-1, 1):
                mesh.box((sx*14, sy*14, 140), (7.5, 7.5, 28), art.WARM[1], STONE, along=2, bevel=1.4)
        for w, z, h in ((56, 158, 9), (40, 167, 10), (22, 176, 9), (9, 184, 10)):
            mesh.box((0, 0, z), (w, w, h), art.BLUE[z % 4], STONE, bevel=2.6)
    elif pattern == 'wisplight':
        return props.wisp_lamp(1.)
    else:
        mesh.box((0, 0, 8), (30, 30, 16), art.WARM[0], STONE, bevel=2.6)
        mesh.round((0, 0, 14), (0, 0, 168), 5.4, IRON, 10, METAL, taper=.72)
        for z in (30, 92, 160):
            mesh.round((0, 0, z-3), (0, 0, z+3), 7.6, ink('b98a3e'), 10, METAL)
        lamp(mesh, (0, 0, 188), 1.3)
    return mesh


def footing():
    """One metre of rubble plinth. The game stacks it down to the ground."""
    mesh = Mesh()
    region = Region(rect(0, 0, W, 100))
    sheet = art.tiles('fieldstone', W, H)
    for k in range(4):
        a = k*math.pi/2
        n = np.array((math.cos(a), math.sin(a), 0))
        u = np.array((-math.sin(a), math.cos(a), 0))
        frame = (n*92-u*100-Z*100, u, Z, n)
        for i, tile in enumerate(sheet):
            mesh.tile(tile, region, frame, 1., i)
        mesh.flat(region, frame, 1., art.MORTAR, PLASTER)
    return mesh


def make(name, pattern, family):
    shape = name.split('-')[0]
    if shape in ('wall', 'low', 'window', 'doorway', 'arch', 'gable', 'rise'):
        return wall(shape, pattern, family)
    if shape == 'floor':
        return floor(pattern, family)
    if shape == 'pillar':
        return pillar(pattern, family)
    if shape == 'stairs':
        return stairs(pattern, family)
    if shape == 'door':
        return leaf(pattern, family, 118, 211, True)
    if shape == 'gate':
        return gate(pattern, family)
    if shape == 'fence':
        return fence(pattern, family)
    if shape == 'lantern':
        return lantern(pattern)
    if shape == 'post':
        return post(pattern)
    if shape == 'footing':
        return footing()
    if shape == 'village':
        return props.VILLAGE[pattern]()
    return roof(shape, pattern)


ROOFS = ('eave', 'eavehip', 'verge_l', 'verge_r', 'verge_le', 'verge_re', 'ridge', 'ridge_l', 'ridge_r')


def jobs():
    book = json.loads((ROOT/'World/building.json').read_text(encoding='utf-8'))
    rows = [('footing-stone', '', '')]
    rows += [('post-'+k, k, '') for k in ('log', 'timber', 'painted', 'chalet', 'stone', 'brick')]
    rows += [('village-'+k, k, '') for k in props.VILLAGE]
    for p in book['patterns']:
        shapes = list(p['shapes'])
        # The game closes gable ends and roof edges by itself.
        if 'wall' in shapes:
            shapes += ['gable', 'rise']
        if 'roof' in shapes:
            shapes += ROOFS
        rows += [(f"{s}-{p['id']}", p['id'], p['family']) for s in shapes]
    return rows


def run(job):
    name, pattern, family, folder = job
    mesh = make(name, pattern, family)
    mesh.glb(Path(folder)/('BK_'+name.replace('-', '_')+'.glb'))
    return name, len(mesh.faces)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--out', type=Path, default=ROOT/'Local/BuildKit')
    parser.add_argument('--only', default='')
    options = parser.parse_args()
    options.out.mkdir(parents=True, exist_ok=True)
    want = set(filter(None, options.only.split(',')))
    todo = [(*j, str(options.out)) for j in jobs() if not want or j[0].replace('-', '_') in want]
    total, most = 0, []
    with ProcessPoolExecutor() as pool:
        for name, count in pool.map(run, todo, chunksize=2):
            total += count
            most.append((count, name))
    most.sort(reverse=True)
    print(f'BUILD_KIT pieces={len(todo)} triangles={total} largest={most[:6]}')
