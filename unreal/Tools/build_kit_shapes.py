"""Geometry for the player building kit. Plain Python and numpy.

Everything is original and drawn from numbers. A pattern is a list of convex
tiles on a flat face. Each tile is clipped to the piece, shrunk by its joint,
raised and bevelled. Patterns repeat every 200 cm across and 240 cm up, so
neighbouring pieces join without a visible seam.

Space here matches the game: X out of a wall, Y along it, Z up, centimetres.
"""
import math
import random
import struct
import json

import numpy as np

# How a tile takes the light. The number travels in the vertex alpha.
WOOD, END, STONE, PLASTER, TILE, STRAW, METAL, GLOW = range(8)
OPEN, JOIN, RIM = 0, 1, 2


def shade(color, amount):
    return tuple(min(1., max(0., c*amount)) for c in color)


def ink(text):
    return tuple(int(text[i:i+2], 16)/255 for i in (0, 2, 4))


def mix(a, b, t):
    return tuple(x+(y-x)*t for x, y in zip(a, b))


def clip(poly, flags, a, b, c, mark):
    """Keep a*u + b*v <= c. A new edge carries the given mark."""
    out, marks = [], []
    n = len(poly)
    for i in range(n):
        p, q = poly[i], poly[(i+1) % n]
        dp, dq = a*p[0]+b*p[1]-c, a*q[0]+b*q[1]-c
        if dp <= 1e-7:
            out.append(p)
            marks.append(flags[i] if dq <= 1e-7 or dp < -1e-7 else mark)
            if dq > 1e-7 and dp < -1e-7:
                t = dp/(dp-dq)
                out.append((p[0]+(q[0]-p[0])*t, p[1]+(q[1]-p[1])*t))
                marks.append(mark)
        elif dq < -1e-7:
            t = dp/(dp-dq)
            out.append((p[0]+(q[0]-p[0])*t, p[1]+(q[1]-p[1])*t))
            marks.append(flags[i])
    # Drop slivers that would leave a zero-length edge.
    keep = [i for i in range(len(out)) if math.dist(out[i], out[(i+1) % len(out)]) > 1e-4]
    return [out[i] for i in keep], [marks[i] for i in keep]


def edges(poly):
    """Outward half-planes of a counterclockwise convex polygon."""
    rows = []
    for i, p in enumerate(poly):
        q = poly[(i+1) % len(poly)]
        x, y = q[0]-p[0], q[1]-p[1]
        d = math.hypot(x, y) or 1.
        a, b = y/d, -x/d
        rows.append((a, b, a*p[0]+b*p[1]))
    return rows


def area(poly):
    return .5*sum(p[0]*q[1]-q[0]*p[1] for p, q in zip(poly, poly[1:]+poly[:1]))


def shrink(poly, flags, amount):
    """Move the open edges in and keep the joined ones where they are."""
    out, marks = poly, flags
    for (a, b, c), flag in zip(edges(poly), flags):
        if flag != JOIN:
            out, marks = clip(out, marks, a, b, c-(amount if flag == OPEN else 0.), flag)
            if len(out) < 3:
                return [], []
    return out, marks


def ring(poly, flags, amount):
    """The bevelled top outline with the same number of corners, or None."""
    rows = [(a, b, c-(amount if f == OPEN else 0.)) for (a, b, c), f in zip(edges(poly), flags)]
    top = []
    for i in range(len(rows)):
        a, b, c = rows[i-1]
        d, e, f = rows[i]
        det = a*e-b*d
        if abs(det) < 1e-6:
            return None
        top.append(((c*e-b*f)/det, (a*f-c*d)/det))
    for i, p in enumerate(poly):
        q = poly[(i+1) % len(poly)]
        s, t = top[i], top[(i+1) % len(top)]
        if (q[0]-p[0])*(t[0]-s[0])+(q[1]-p[1])*(t[1]-s[1]) <= 0:
            return None
    return top


class Region:
    """The outline of a piece: one convex shape with convex openings cut out."""

    def __init__(self, outline, holes=()):
        self.outline, self.holes = outline, list(holes)

    def cut(self, poly, flags=None):
        flags = flags or [OPEN]*len(poly)
        for a, b, c in edges(self.outline):
            poly, flags = clip(poly, flags, a, b, c, JOIN)
            if len(poly) < 3:
                return []
        parts = [(poly, flags)]
        for hole in self.holes:
            sides = edges(hole)
            rest = []
            for part in parts:
                left = part
                for a, b, c in sides:
                    away = clip(*left, -a, -b, -c, RIM)
                    if len(away[0]) > 2 and area(away[0]) > .05:
                        rest.append(away)
                    left = clip(*left, a, b, c, JOIN)
                    if len(left[0]) < 3:
                        break
            parts = rest
        return parts

    def mirror(self, width):
        flip = lambda poly: [(width-u, v) for u, v in reversed(poly)]
        return Region(flip(self.outline), [flip(h) for h in self.holes])


class Tile:
    """One board, stone or brick lying on a face."""
    __slots__ = ('poly', 'tone', 'kind', 'grain', 'high', 'gap', 'bevel', 'dome', 'tilt', 'key')

    def __init__(self, poly, tone, kind=WOOD, grain=0., high=3., gap=.35, bevel=.9, dome=0., tilt=0., key=None):
        if area(poly) < 0:
            poly = poly[::-1]
        self.poly, self.tone, self.kind, self.grain = poly, tone, kind, grain
        self.high, self.gap, self.bevel, self.dome, self.tilt, self.key = high, gap, bevel, dome, tilt, key


class Mesh:
    def __init__(self):
        self.points, self.normals, self.uvs, self.colors, self.faces = [], [], [], [], []

    def face(self, points, uvs, color, kind, normal=None):
        """A flat convex face. Corners run counterclockwise seen from outside."""
        a, b, c = np.subtract(points[1], points[0]), np.subtract(points[2], points[0]), None
        if normal is None:
            for i in range(2, len(points)):
                c = np.cross(a, np.subtract(points[i], points[0]))
                size = math.sqrt(c @ c)
                if size > 1e-6:
                    normal = c/size
                    break
            else:
                return
        first = len(self.points)
        self.points += [tuple(p) for p in points]
        self.normals += [tuple(normal)]*len(points)
        self.uvs += uvs
        self.colors += [(*color, (kind*32+16)/255)]*len(points)
        self.faces += [(first, first+i, first+i+1) for i in range(1, len(points)-1)]

    def tile(self, tile, region, frame, base=0., seed=0):
        """Clip a tile to the region and raise it on the frame."""
        O, U, V, N = frame
        for poly, flags in region.cut(tile.poly):
            poly, flags = shrink(poly, flags, tile.gap)
            if len(poly) < 3 or area(poly) < .8:
                continue
            bevel, top = tile.bevel, None
            while bevel > .08 and top is None:
                top = ring(poly, flags, bevel)
                if top is None:
                    bevel *= .55
            if top is None:
                top, bevel = poly, 0.
            draw = random.Random(repr(tile.key) if tile.key is not None else seed)
            shift = (draw.uniform(0, 60), draw.uniform(0, 60))
            cu = sum(p[0] for p in tile.poly)/len(tile.poly)
            cv = sum(p[1] for p in tile.poly)/len(tile.poly)
            low = min(p[1] for p in tile.poly)
            cs, sn = math.cos(tile.grain), math.sin(tile.grain)

            def coat(p):
                u, v = p[0]-cu, p[1]-cv
                if tile.kind == END:
                    return (u*.01, v*.01)
                return ((u*cs+v*sn)*.01+shift[0], (v*cs-u*sn)*.01+shift[1])

            def rise(p, extra):
                return base+max(.2, tile.high+extra-tile.tilt*(p[1]-low))

            def at(p, h):
                return O+U*p[0]+V*p[1]+N*h

            n = len(poly)
            under = [at(p, rise(p, -bevel)) for p in poly]
            over = [at(p, rise(p, 0.)) for p in top]
            uvs = [coat(p) for p in top]
            if tile.dome:
                mu = sum(p[0] for p in top)/n
                mv = sum(p[1] for p in top)/n
                peak = at((mu, mv), rise((mu, mv), tile.dome))
                for i in range(n):
                    j = (i+1) % n
                    self.face([over[i], over[j], peak], [uvs[i], uvs[j], coat((mu, mv))], tile.tone, tile.kind)
            else:
                self.face(over, uvs, tile.tone, tile.kind)
            foot = [at(p, min(0., base)) for p in poly]
            edge = shade(tile.tone, 1.13)
            side = shade(tile.tone, .74)
            sheer = [coat(p) for p in poly]
            for i in range(n):
                if flags[i] == JOIN:
                    continue
                j = (i+1) % n
                if bevel and flags[i] == OPEN:
                    self.face([under[i], under[j], over[j], over[i]],
                              [sheer[i], sheer[j], uvs[j], uvs[i]], edge, tile.kind)
                if rise(poly[i], -bevel) > base+.25 or base:
                    self.face([foot[i], foot[j], under[j], under[i]],
                              [sheer[i], sheer[j], sheer[j], sheer[i]], side, tile.kind)

    def flat(self, region, frame, height, color, kind=PLASTER, grain=0.):
        O, U, V, N = frame
        for poly, _ in region.cut(region.outline):
            self.face([O+U*p[0]+V*p[1]+N*height for p in poly],
                      [((p[0]*math.cos(grain)+p[1]*math.sin(grain))*.01,
                        (p[1]*math.cos(grain)-p[0]*math.sin(grain))*.01) for p in poly], color, kind)

    def box(self, center, size, color, kind=WOOD, along=1, turn=None, bevel=.8, seed=0):
        """A bevelled block. The grain follows the given axis."""
        c, h = np.array(center, float), np.array(size, float)*.5
        bevel = min(bevel, *(h*.45))
        draw = random.Random(repr((center, size, seed)))
        shift = (draw.uniform(0, 60), draw.uniform(0, 60))
        turn = np.eye(3) if turn is None else turn
        tone = shade(color, draw.uniform(.95, 1.05))
        spot = lambda p: c+turn @ np.array(p)

        def corner(axis, sx, sy, sz, inset):
            p = [sx*h[0], sy*h[1], sz*h[2]]
            for k in range(3):
                if k != axis:
                    p[k] -= math.copysign(inset, p[k])
            return p

        for axis in range(3):
            u, v = (axis+1) % 3, (axis+2) % 3
            for s in (-1, 1):
                square = []
                for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                    sign = [0, 0, 0]
                    sign[axis], sign[u], sign[v] = s, a, b
                    square.append(corner(axis, *sign, bevel))
                if s < 0:
                    square.reverse()
                end = kind == WOOD and axis == along
                run = along if along != axis else u
                other = 3-axis-run
                uvs = [(p[run]*.01+(0 if end else shift[0]), p[other]*.01+(0 if end else shift[1])) for p in square]
                self.face([spot(p) for p in square], uvs, shade(tone, 1.12) if end else tone, END if end else kind)
        lit = shade(tone, 1.14)
        for axis in range(3):
            u, v = (axis+1) % 3, (axis+2) % 3
            for a in (-1, 1):
                for b in (-1, 1):
                    rows = []
                    for s in (-1, 1):
                        sign = [0, 0, 0]
                        sign[axis], sign[u], sign[v] = s, a, b
                        # The two faces that meet on this edge.
                        first, second = corner(u, *sign, bevel), corner(v, *sign, bevel)
                        rows.append((first, second))
                    quad = [rows[0][0], rows[1][0], rows[1][1], rows[0][1]]
                    way = np.cross(np.subtract(quad[1], quad[0]), np.subtract(quad[2], quad[0]))
                    out = [0, 0, 0]
                    out[u], out[v] = a, b
                    if way @ np.array(out) < 0:
                        quad.reverse()
                    self.face([spot(p) for p in quad], [(p[along]*.01+shift[0], shift[1]) for p in quad], lit, kind)
        for sx in (-1, 1):
            for sy in (-1, 1):
                for sz in (-1, 1):
                    tri = [corner(k, sx, sy, sz, bevel) for k in range(3)]
                    if sx*sy*sz < 0:
                        tri.reverse()
                    self.face([spot(p) for p in tri], [shift]*3, lit, kind)

    def beam(self, start, end, width, depth, color, kind=WOOD, bevel=.8, up=(0, 0, 1), seed=0):
        """A timber between two points. Its depth follows the up direction."""
        a, b = np.array(start, float), np.array(end, float)
        y = b-a
        length = math.sqrt(y @ y)
        y /= length
        z = np.array(up, float)
        z -= y*(y @ z)
        z /= math.sqrt(z @ z)
        turn = np.column_stack((np.cross(y, z), y, z))
        self.box((a+b)*.5, (width, length, depth), color, kind, 1, turn, bevel, seed)

    def round(self, start, end, radius, color, sides=10, kind=WOOD, caps=(True, True), taper=1., seed=0, bark=None):
        """A turned or natural round piece, with end grain on its caps."""
        a, b = np.array(start, float), np.array(end, float)
        y = b-a
        length = math.sqrt(y @ y)
        y /= length
        side = np.array((0., 0., 1.)) if abs(y[2]) < .8 else np.array((1., 0., 0.))
        z = side-y*(y @ side)
        z /= math.sqrt(z @ z)
        x = np.cross(y, z)
        draw = random.Random(repr((start, end, seed)))
        shift = (draw.uniform(0, 60), draw.uniform(0, 60))
        tone = shade(color, draw.uniform(.93, 1.07))
        chip = min(1.2, radius*.18)
        spokes = [x*math.cos(t)+z*math.sin(t) for t in (2*math.pi*(i+.5)/sides for i in range(sides))]
        far = radius*taper
        for i in range(sides):
            p, q = spokes[i], spokes[(i+1) % sides]
            v, w = i*2*math.pi/sides*radius*.01, (i+1)*2*math.pi/sides*radius*.01
            hue = shade(tone, 1.+.05*math.sin(i*2.4))
            # Counterclockwise from outside, with x cross z pointing back along y.
            ends = [a+q*radius+y*(chip if caps[0] else 0), b+q*far-y*(chip if caps[1] else 0),
                    b+p*far-y*(chip if caps[1] else 0), a+p*radius+y*(chip if caps[0] else 0)]
            rows = [(shift[0], w+shift[1]), (length*.01+shift[0], w+shift[1]),
                    (length*.01+shift[0], v+shift[1]), (shift[0], v+shift[1])]
            self.outward(ends, rows, hue, kind, p+q)
            for cap, spot, size, way in ((caps[0], a, radius, -y), (caps[1], b, far, y)):
                if cap:
                    inner, outer = size-chip, size
                    quad = [spot+p*inner, spot+q*inner, spot+q*outer-way*chip, spot+p*outer-way*chip]
                    self.outward(quad, [shift]*4, shade(tone, 1.1), kind, way+(p+q)*.5)
        for cap, spot, size, way in ((caps[0], a, radius, -y), (caps[1], b, far, y)):
            if cap:
                rim = [spot+s*(size-chip) for s in spokes]
                uvs = [(s @ x*size*.01, s @ z*size*.01) for s in spokes]
                self.outward(rim, uvs, bark or mix(shade(color, 1.35), (.93, .74, .47), .55),
                             END if kind == WOOD else kind, way)

    def outward(self, points, uvs, color, kind, way):
        n = np.cross(np.subtract(points[1], points[0]), np.subtract(points[2], points[0]))
        if n @ np.asarray(way) < 0:
            points, uvs = points[::-1], uvs[::-1]
        self.face(points, uvs, color, kind)

    def add(self, other, move=(0, 0, 0), turn=0):
        c, s = math.cos(turn), math.sin(turn)
        first = len(self.points)
        self.points += [(p[0]*c-p[1]*s+move[0], p[0]*s+p[1]*c+move[1], p[2]+move[2]) for p in other.points]
        self.normals += [(p[0]*c-p[1]*s, p[0]*s+p[1]*c, p[2]) for p in other.normals]
        self.uvs += other.uvs
        self.colors += other.colors
        self.faces += [tuple(i+first for i in f) for f in other.faces]

    def glb(self, path):
        """glTF is right-handed with Y up. Swapping two axes mirrors the
        winding, and the engine's importer swaps them back."""
        P = np.array(self.points, np.float32)[:, (0, 2, 1)]*.01
        N = np.array(self.normals, np.float32)[:, (0, 2, 1)]
        T = np.array(self.uvs, np.float32)
        C = (np.clip(np.array(self.colors), 0, 1)*255+.5).astype(np.uint8)
        F = np.array(self.faces, np.uint32)[:, (0, 2, 1)]
        # Importers disagree about vertex colour spaces and about which way V
        # runs. The game reads these plain numbers instead: red and green, blue
        # and the surface, and a zero that shows whether V was turned over.
        near = np.clip(np.array(self.colors, np.float32), 0, 1)
        more = [near[:, :2], np.c_[near[:, 2], near[:, 3]].astype(np.float32), np.zeros((len(P), 2), np.float32)]
        blobs = [P.tobytes(), N.tobytes(), T.tobytes(), C.tobytes(), F.tobytes()]+[np.ascontiguousarray(m).tobytes() for m in more]
        views, at = [], 0
        for i, blob in enumerate(blobs):
            views.append(dict(buffer=0, byteOffset=at, byteLength=len(blob), target=34963 if i == 4 else 34962))
            at += len(blob)
        count = len(P)
        rows = [dict(bufferView=0, componentType=5126, count=count, type='VEC3',
                     min=P.min(0).tolist(), max=P.max(0).tolist()),
                dict(bufferView=1, componentType=5126, count=count, type='VEC3'),
                dict(bufferView=2, componentType=5126, count=count, type='VEC2'),
                dict(bufferView=3, componentType=5121, normalized=True, count=count, type='VEC4'),
                dict(bufferView=4, componentType=5125, count=F.size, type='SCALAR')]
        rows += [dict(bufferView=5+i, componentType=5126, count=count, type='VEC2') for i in range(3)]
        doc = dict(asset=dict(version='2.0', generator='Hazelett Village building kit'), scene=0,
                   scenes=[dict(nodes=[0])], nodes=[dict(mesh=0, name=path.stem)],
                   materials=[dict(name='Kit', pbrMetallicRoughness=dict(metallicFactor=0, roughnessFactor=.85))],
                   meshes=[dict(name=path.stem, primitives=[dict(attributes=dict(
                       POSITION=0, NORMAL=1, TEXCOORD_0=2, COLOR_0=3,
                       TEXCOORD_1=5, TEXCOORD_2=6, TEXCOORD_3=7), indices=4, material=0)])],
                   accessors=rows, bufferViews=views, buffers=[dict(byteLength=at)])
        text = json.dumps(doc, separators=(',', ':')).encode()
        text += b' '*(-len(text) % 4)
        data = b''.join(blobs)
        path.write_bytes(struct.pack('<4sII', b'glTF', 2, 28+len(text)+len(data)) +
                         struct.pack('<I4s', len(text), b'JSON')+text +
                         struct.pack('<I4s', len(data), b'BIN\0')+data)
