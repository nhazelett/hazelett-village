"""The wood, stone, plaster and brick patterns for player buildings.

Each function covers a W x H sheet that repeats in both directions. Tiles may
run past the edge. Give a tile that crosses it the same key on both sides.
"""
import functools
import math
import random

from build_kit_shapes import END, PLASTER, STONE, STRAW, TILE, WOOD, Tile, clip, ink, shade

OAK = [ink(t) for t in ('9a633d', '8a5533', 'a56e45', '7c4a2d')]
PINE = [ink(t) for t in ('c08a55', 'b17a48', 'cc9862', 'a56f42')]
DARK = [ink(t) for t in ('6a4129', '5d3823', '774a30', '523020')]
CEDAR = [ink(t) for t in ('8c5238', '7d4731', '9b6144', '6f3f2c')]
GREY = [ink(t) for t in ('8e8b8a', '7d7c7e', '9c9893', '6f7075')]
WARM = [ink(t) for t in ('a89a86', '988a78', 'b5a893', '877b6d')]
BLUE = [ink(t) for t in ('66707f', '596270', '747e8c', '4f5763')]
PALE = [ink(t) for t in ('c9bda5', 'bcae95', 'd6cbb5', 'ada087')]
BRICK = [ink(t) for t in ('a4553c', '934a35', 'b2624a', '83402f')]
SMOKE = [ink(t) for t in ('5c4a48', '524241', '6a5551')]
LIME = ink('e6d8b8')
SNOW = ink('ded8c9')
MORTAR = ink('6f675f')
SAND = ink('9a8d79')


def pick(key, colors, spread=.05):
    draw = random.Random(repr(key))
    return shade(draw.choice(colors), draw.uniform(1-spread, 1+spread))


def rect(u, v, w, h):
    return [(u, v), (u+w, v), (u+w, v+h), (u, v+h)]


def bar(p, q, width):
    d = math.dist(p, q)
    x, y = (q[1]-p[1])/d*width/2, -(q[0]-p[0])/d*width/2
    return [(p[0]+x, p[1]+y), (q[0]+x, q[1]+y), (q[0]-x, q[1]-y), (p[0]-x, p[1]-y)]


def lean(p, q):
    return math.atan2(q[1]-p[1], q[0]-p[0])


def boards(W, H, n, colors, high=3., name='', joints=True):
    """Upright planks with an occasional butt joint."""
    w = W/n
    for i in range(n):
        draw = random.Random(name+str(i))
        cut = draw.uniform(.25, .75)*H if joints and i % 3 == 1 else None
        spans = [(0, H)] if cut is None else [(0, cut), (cut, H)]
        for k, (a, b) in enumerate(spans):
            yield Tile(rect(i*w, a, w, b-a), pick((name, i, k), colors), WOOD, math.pi/2,
                       high+draw.uniform(-.3, .3), .3, .8, key=(name, i, k))


def plank(W, H, floor):
    yield from boards(W, H, 9 if not floor else 8, PINE if floor else OAK, name='plank')


def batten(W, H, floor):
    yield from boards(W, H, 5, OAK, 2.2, 'batten', False)
    for i in range(5):
        for k in (0, 1) if i == 0 else (0,):
            yield Tile(rect(i*W/5-4+k*W, 0, 8, H), pick(('strip', i), PINE), WOOD, math.pi/2, 5.6, 0, 1.2, key=('strip', i))


def clapboard(W, H, floor):
    n = 14
    h = H/n
    for j in range(n):
        cut = random.Random('clap%d' % j).uniform(.1, .9)*W
        for k in (-1, 0):
            yield Tile(rect(cut+k*W, j*h, W, h), pick(('clap', j), PALE, .035), WOOD, 0,
                       4.6, 0, .5, tilt=3.4/h, key=('clap', j))


def shingles(W, H, rows, colors, kind, name, low=12, wide=21, high=4.4, drop=3.):
    h = H/rows
    for j in range(rows):
        draw = random.Random(name+str(j))
        cuts, at = [], 0.
        while at < W-low:
            cuts.append(at)
            at += draw.uniform(low, wide)
        shift = draw.uniform(0, W)
        for i, a in enumerate(cuts):
            b = cuts[i+1] if i+1 < len(cuts) else W
            hang = draw.uniform(0, drop)
            for k in (-1, 0, 1):
                u = a+shift+k*W
                if u < W and u+b-a > 0:
                    yield Tile(rect(u, j*h-hang, b-a, h+drop), pick((name, j, i), colors, .07), kind, math.pi/2,
                               high+(i % 3)*.25, .35, .7, tilt=(high-.6)/(h+drop), key=(name, j, i))


def shake(W, H, floor):
    yield from shingles(W, H, 10, CEDAR, WOOD, 'shake')


def slate(W, H, floor):
    if floor:
        yield from mixed_blocks(W, H, BLUE, 'slate', 2.2, STONE)
    else:
        yield from shingles(W, H, 10, BLUE, STONE, 'slate', 17, 27, 4., 1.2)


def scales(W, H, colors, kind, name, across=10, rows=10, checked=None):
    w, h = W/across, H/rows
    r = w/2
    for j in range(rows):
        for i in range(-1, across+1):
            u = (i+.5+(j % 2)*.5)*w
            v = j*h
            foot = [(u+r*math.cos(t), v+r*.92*(1+math.sin(t))-h*.35) for t in (math.pi+math.pi*k/7 for k in range(8))]
            poly = foot+[(u+r, v+h*1.35), (u-r, v+h*1.35)]
            key = (name, i % across, j)
            tone = pick(key, colors, .06) if checked is None else checked(i % across, j)
            yield Tile(poly, tone, kind, math.pi/2, 5.2, .25, .8, tilt=4./(h*1.7), key=key)


def scallop(W, H, floor):
    yield from scales(W, H, PINE, WOOD, 'scallop')


def scaletile(W, H, floor):
    yield from scales(W, H, [ink(t) for t in ('3f7d72', '356b66', '4c8d7c', '5a9a80', '2f5f62')], TILE, 'scaletile')


def checkroof(W, H, floor):
    one, two = [ink('b0543d'), ink('a24a37')], [ink('4a5668'), ink('566377')]

    def tone(i, j):
        return pick(('cr', i, j), one if ((i+(j+1)//2)//2+j//2) % 2 else two, .04)
    yield from scales(W, H, one, TILE, 'checkroof', 12, 12, tone)


def clay(W, H, floor):
    colors = [ink(t) for t in ('b9623f', 'a95636', 'c77350', '9c4c31')]
    n, rows = 10, 6
    w, h = W/n, H/rows
    for j in range(rows):
        for i in range(n):
            key = ('clay', i, j)
            yield Tile(rect(i*w, j*h, w*.5, h*1.12), shade(pick(key, colors), .72), TILE, math.pi/2, 1.6, 0, .4, key=key)
            yield Tile(rect(i*w+w*.36, j*h-2, w*.78, h*1.12), pick(key, colors), TILE, math.pi/2, 7.4, .1, 4.4, tilt=2.2/h, key=key)
            if i == n-1:
                yield Tile(rect(i*w+w*.36-W, j*h-2, w*.78, h*1.12), pick(key, colors), TILE, math.pi/2, 7.4, .1, 4.4, tilt=2.2/h, key=key)


def thatch(W, H, floor):
    colors = [ink(t) for t in ('c79f58', 'b88f4b', 'd4ae69', 'a98142')]
    yield from shingles(W, H, 5, colors, STRAW, 'thatch', 6, 11, 9.5, 5.)


def moss(W, H, floor):
    greens = [ink(t) for t in ('5f7d3a', '52702f', '6f8d45', '4a6631')]
    for t in cells(W, H, 46, 'moss', 7):
        yield Tile(t[1], pick(('moss', t[0]), greens, .08), STRAW, 0, 6.5, 0, 2.6, 2.2, key=('moss', t[0]))
    draw = random.Random('bloom')
    petals = [ink(t) for t in ('f0e7cf', 'e8b84f', 'd98aa0', 'a99bd8')]
    for i in range(38):
        u, v, r = draw.uniform(4, W-4), draw.uniform(4, H-4), draw.uniform(1.5, 2.7)
        yield Tile([(u+r*math.cos(k*math.pi/3), v+r*math.sin(k*math.pi/3)) for k in range(6)],
                   draw.choice(petals), PLASTER, 0, 10.4, 0, .6, 1., key=('bloom', i))


def diagonal(W, H, floor):
    n = 8 if floor else 9
    s = W/n
    slope = W/H
    a = math.atan2(H, W)
    for i in range(-n-1, n+1):
        key = ('diag', i % n)
        u = i*s
        yield Tile([(u, 0), (u+s, 0), (u+s+slope*H, H), (u+slope*H, H)], pick(key, OAK if not floor else PINE), WOOD, a,
                   3., .35, .8, key=key)


def weave(W, H, across, rows, colors, kind, name, high, gap, bevel, jitter=0.):
    """Herringbone at 45 degrees: `across` zigzags and `rows` courses per sheet."""
    su, sv = W/across, H/rows
    # The lattice steps are (w, w) and (L, -L). Turned by 45 degrees they
    # become one course up and one zigzag across, so the sheet repeats.
    w = sv/math.sqrt(2)
    L = su/math.sqrt(2)
    c = math.sqrt(.5)
    for k in range(-across*3-2, rows+across*3+2):
        for m in range(-1, across+1):
            x, y = k*w+m*L, k*w-m*L
            for part, (px, py, lx, ly) in enumerate(((x, y, L, w), (x+L, y+w-L, w, L))):
                poly = [((p-q)*c, (p+q)*c) for p, q in ((px, py), (px+lx, py), (px+lx, py+ly), (px, py+ly))]
                if max(p[1] for p in poly) < 0 or min(p[1] for p in poly) > H or \
                        max(p[0] for p in poly) < 0 or min(p[0] for p in poly) > W:
                    continue
                key = (name, k % rows, m % across, part)
                yield Tile(poly, pick(key, colors), kind, math.pi/4 if part == 0 else -math.pi/4,
                           high+random.Random(repr(key)).uniform(-jitter, jitter), gap, bevel, key=key)


def herringbone(W, H, floor):
    yield from weave(W, H, 2, 9 if floor else 11,  PINE if floor else OAK, WOOD, 'herringbone', 3., .3, .7)


def herringstone(W, H, floor):
    yield from weave(W, H, 3, 8 if floor else 10,  GREY, STONE, 'herringstone', 3.2, .6, 1.1, .4)


def herringbrick(W, H, floor):
    yield from weave(W, H, 5, 14 if floor else 17,  BRICK, STONE, 'herringbrick', 2.4, .45, .6, .2)


def chevron(W, H, floor):
    n = 4
    c = W/n
    rows = 10 if floor else 12
    h = H/rows
    for i in range(n):
        up = 1 if i % 2 else -1
        for j in range(-5, rows+5):
            v = j*h
            rise = c*.62*up
            key = ('chevron', i, j % rows)
            yield Tile([(i*c, v), ((i+1)*c, v+rise), ((i+1)*c, v+rise+h), (i*c, v+h)], pick(key, OAK if not floor else PINE),
                       WOOD, math.atan2(rise, c), 3., .3, .7, key=key)


def basket(W, H, floor):
    yield from baskets(W, H, 4, 4 if floor else 5, 4, OAK if not floor else PINE, WOOD, 'basket', 3., .3, .7)


def basketbrick(W, H, floor):
    yield from baskets(W, H, 8, 8 if floor else 10, 2, BRICK, STONE, 'basketbrick', 2.4, .45, .6)


def baskets(W, H, a, b, n, colors, kind, name, high, gap, bevel):
    w, h = W/a, H/b
    for i in range(a):
        for j in range(b):
            for k in range(n):
                key = (name, i, j, k)
                if (i+j) % 2:
                    yield Tile(rect(i*w, (j+k/n)*h, w, h/n), pick(key, colors), kind, 0, high, gap, bevel, key=key)
                else:
                    yield Tile(rect((i+k/n)*w, j*h, w/n, h), pick(key, colors), kind, math.pi/2, high, gap, bevel, key=key)


@functools.lru_cache(None)
def cells(W, H, n, name, calm=8, squash=1.):
    """A repeating Voronoi sheet with evenly spread seeds."""
    draw = random.Random(name)
    seeds = [(draw.uniform(0, W), draw.uniform(0, H)) for _ in range(n)]
    for step in range(calm+1):
        cells_ = []
        for i, (x, y) in enumerate(seeds):
            r = max(W, H)*.45
            poly = [(x-r, y-r), (x+r, y-r), (x+r, y+r), (x-r, y+r)]
            flags = [0]*4
            near = sorted((((x-a-du)**2+((y-b-dv)*squash)**2), a+du, b+dv) for a, b in seeds
                          for du in (-W, 0, W) for dv in (-H, 0, H))[1:26]
            for _, a, b in near:
                s = squash*squash
                poly, flags = clip(poly, flags, a-x, (b-y)*s, ((a*a-x*x)+(b*b-y*y)*s)/2, 0)
            cells_.append((i, poly))
        if step < calm:
            moved = []
            for i, poly in cells_:
                cx = sum(p[0] for p in poly)/len(poly)
                cy = sum(p[1] for p in poly)/len(poly)
                moved.append((cx % W, cy % H))
            seeds = moved
    rows = []
    for i, poly in cells_:
        for du in (-W, 0, W):
            for dv in (-H, 0, H):
                p = [(u+du, v+dv) for u, v in poly]
                if max(q[0] for q in p) > 0 and min(q[0] for q in p) < W and max(q[1] for q in p) > 0 and min(q[1] for q in p) < H:
                    rows.append((i, p))
    return rows


def soften(poly, amount):
    """Cut each corner so a stone reads as weathered."""
    out = []
    for i, p in enumerate(poly):
        a, b = poly[i-1], poly[(i+1) % len(poly)]
        for q in (a, b):
            d = math.dist(p, q)
            t = min(.36, amount/d) if d else 0
            out.append((p[0]+(q[0]-p[0])*t, p[1]+(q[1]-p[1])*t))
    return out


def stones(W, H, n, name, colors, calm, squash, high, gap, bevel, dome, spread, corner):
    for i, poly in cells(W, H, n, name, calm, squash):
        key = (name, i)
        yield Tile(soften(poly, corner) if corner else poly, pick(key, colors, .08), STONE, 0,
                   high+random.Random(repr(key)).uniform(-spread, spread), gap, bevel, dome, key=key)


def fieldstone(W, H, floor):
    yield from stones(W, H, 46, 'fieldstone', GREY+WARM[:2], 2, 1.5, 4., 1., 2., .9, 1., 4.5)


def cobble(W, H, floor):
    yield from stones(W, H, 105 if floor else 120, 'cobble', GREY+WARM+BLUE[:1], 5, 1.12, 3.6, .9, 2.1, 1.1, .6, 4.5)


def flagstone(W, H, floor):
    yield from stones(W, H, 17, 'flagstone', WARM+GREY[:2], 3, 1., 2.8, 1.1, 1.1, 0, .3, 5)


def boulder(W, H, floor):
    yield from stones(W, H, 19, 'boulder', GREY, 5, 1.25, 4.6, .3, 2.6, .8, .9, 0)


def ledge(W, H, floor):
    draw = random.Random('ledge')
    v, j = 0., 0
    heights = []
    while v < H-5:
        h = draw.uniform(5., 11.)
        heights.append(h)
        v += h
    k = H/sum(heights)
    v = 0.
    for j, h in enumerate(heights):
        h *= k
        cuts, at = [], 0.
        while at < W-14:
            cuts.append(at)
            at += draw.uniform(16, 46)
        shift = draw.uniform(0, W)
        for i, a in enumerate(cuts):
            b = cuts[i+1] if i+1 < len(cuts) else W
            key = ('ledge', j, i)
            high = 3.+draw.uniform(-1.4, 1.8)
            for m in (-1, 0):
                yield Tile(rect(a+shift+m*W, v, b-a, h), pick(key, GREY+WARM, .07), STONE, 0, high, .3, .9, key=key)
        v += h


def courses(W, H, rows, n, colors, name, high, gap, bevel, offset=.5, dome=0., tone=None, kind=STONE, jitter=.3):
    h, w = H/rows, W/n
    for j in range(rows):
        for i in range(-1, n):
            u = (i+(j % 2)*offset)*w
            if u+w <= 0:
                continue
            key = (name, i % n, j)
            yield Tile(rect(u, j*h, w, h), tone(i % n, j) if tone else pick(key, colors), kind, 0,
                       high+random.Random(repr(key)).uniform(-jitter, jitter), gap, bevel, dome, key=key)


def cut(W, H, floor):
    if floor:
        yield from courses(W, H, 4, 4, PALE, 'cut', 2.6, .5, .9, .5)
    else:
        yield from courses(W, H, 8, 4, WARM, 'cut', 3.2, .5, 1.1)


def castle(W, H, floor):
    yield from courses(W, H, 6, 3, GREY, 'castle', 4.6, .5, 2.4, .5, .5, jitter=.6)


def mixed_blocks(W, H, colors, name, high, kind=STONE):
    """Squares, slabs and uprights on a 10 by 12 grid."""
    a, b = 10, 12
    full = [[False]*b for _ in range(a)]
    draw = random.Random(name+'grid7')
    sizes = [(3, 2), (2, 2), (4, 2), (2, 3), (3, 3), (2, 1), (1, 2), (3, 1), (1, 1)]
    for j in range(b):
        for i in range(a):
            if full[i][j]:
                continue
            for p, q in draw.sample(sizes[:7], 7)+sizes[7:]:
                if all(not full[(i+x) % a][(j+y) % b] for x in range(p) for y in range(q)):
                    break
            for x in range(p):
                for y in range(q):
                    full[(i+x) % a][(j+y) % b] = True
            key = (name, i, j)
            for du in (-W, 0):
                for dv in (-H, 0):
                    poly = rect(i*W/a+du, j*H/b+dv, p*W/a, q*H/b)
                    if poly[2][0] > 0 and poly[2][1] > 0:
                        yield Tile(poly, pick(key, colors, .06), kind, 0,
                                   high+random.Random(repr(key)).uniform(-.5, .5), .5, 1.1, key=key)


def mixed(W, H, floor):
    yield from mixed_blocks(W, H, WARM+GREY[:2], 'mixed', 3.2)


def checker(W, H, floor):
    a, b = 6, 6 if floor else 8
    for i in range(a):
        for j in range(b):
            key = ('checker', i, j)
            yield Tile(rect(i*W/a, j*H/b, W/a, H/b), pick(key, PALE if (i+j) % 2 else BLUE, .04), STONE, 0, 3., .4, 1., key=key)


def banded(W, H, floor):
    yield from courses(W, H, 10, 5, GREY, 'banded', 3.2, .45, 1.,
                       tone=lambda i, j: pick(('banded', i, j), PALE if j % 5 in (1, 2) else BRICK if j % 5 == 4 else GREY, .04))


def hexes(W, H, a, b, name, tone, kind, high, gap, bevel, dome=0., jitter=0.):
    w, h = W/a, H/b
    for j in range(-1, b+1):
        for i in range(-1, a+1):
            u, v = (i+.5+(j % 2)*.5)*w, (j+.5)*h
            key = (name, i % a, j % b)
            yield Tile([(u+w/2, v-h/3), (u+w/2, v+h/3), (u, v+2*h/3), (u-w/2, v+h/3), (u-w/2, v-h/3), (u, v-2*h/3)],
                       tone(i % a, j % b, key), kind, random.Random(repr(key)).choice((0, 1.05, -1.05)),
                       high+random.Random(repr(key)).uniform(-jitter, jitter), gap, bevel, dome, key=key)


def honeycomb(W, H, floor):
    colors = PINE+[ink('d8a862'), ink('8a5533')]
    yield from hexes(W, H, 7, 8 if floor else 10, 'honeycomb', lambda i, j, k: pick(k, colors), WOOD, 3., .35, .9, 0, .5)


def hexstone(W, H, floor):
    yield from hexes(W, H, 5, 6 if floor else 8, 'hexstone', lambda i, j, k: pick(k, GREY+BLUE[:2], .06), STONE, 3.6, .5, 1.6, .3, .7)


def cordwood(W, H, floor):
    rounds = pack(W, H, 'cordwood', 3.6, 11.5)
    for i, (u, v, r) in enumerate(rounds):
        key = ('cord', i)
        n = 9 if r > 6 else 7
        for du in (-W, 0, W):
            for dv in (-H, 0, H):
                if -r < u+du < W+r and -r < v+dv < H+r:
                    yield Tile([(u+du+r*math.cos(2*math.pi*(k+.3)/n), v+dv+r*math.sin(2*math.pi*(k+.3)/n)) for k in range(n)],
                               pick(key, [ink('c99b62'), ink('b98a53'), ink('d7ad75')], .06), END, 0,
                               3.6+random.Random(repr(key)).uniform(-.8, .8), 0, .8, key=key)


@functools.lru_cache(None)
def pack(W, H, name, small, large):
    draw = random.Random(name)
    found = []
    for size in (large, large*.8, large*.62, large*.46, small):
        for _ in range(900):
            u, v = draw.uniform(0, W), draw.uniform(0, H)
            gap = min((math.hypot(min(abs(u-a), W-abs(u-a)), min(abs(v-b), H-abs(v-b)))-r for a, b, r in found), default=99)
            if gap >= size+.5:
                found.append((u, v, min(gap-.5, size*1.16)))
    return found


def willow(W, H, floor):
    colors = [ink(t) for t in ('8d6a45', '7d5b3a', '9f7b52', '6d4d31')]
    n, rows = 5, 26
    w, h = W/n, H/rows
    for i in range(n+1):
        yield Tile(rect(i*w-2.4, 0, 4.8, H), DARK[0], WOOD, math.pi/2, 3.6, 0, 1.4, key=('stake', i % n))
    for j in range(rows):
        for i in range(-1, n+1):
            if (i+j) % 2 and n % 2 == 0:
                continue
            front = (i+j) % 2 == 0
            key = ('withy', i % n, j)
            u = i*w
            if front:
                yield Tile([(u-w*.62, j*h+.5), (u+w*.62, j*h+.5), (u+w*.62, j*h+h-.5), (u-w*.62, j*h+h-.5)],
                           pick(key, colors, .08), WOOD, 0, 5.6, .1, 2.2, key=key)
            else:
                yield Tile(rect(u-w*.5, j*h+.5, w, h-1), shade(pick(key, colors, .08), .78), WOOD, 0, 2., .1, .9, key=key)


def panel(W, H, floor):
    a, b = 2, 3
    w, h = W/a, H/b
    for i in range(a+1):
        yield Tile(rect(i*w-6, 0, 12, H), pick(('stile', i % a), DARK), WOOD, math.pi/2, 4.2, 0, .8, key=('stile', i % a))
    for j in range(b+1):
        for i in range(a):
            yield Tile(rect(i*w+6, j*h-6, w-12, 12), pick(('railp', i, j % b), DARK), WOOD, 0, 4.1, 0, .8, key=('railp', i, j % b))
    for i in range(a):
        for j in range(b):
            yield Tile(rect(i*w+7, j*h+7, w-14, h-14), pick(('panel', i, j), OAK), WOOD, math.pi/2, 3.8, 0, 7., key=('panel', i, j))


def sunrise(W, H, floor):
    centre = (W/2, H/2 if floor else H*.12)
    n = 40 if floor else 34
    colors = [ink('d9a45c'), ink('a9683d'), ink('c98a4a'), ink('8a5233')]
    for i in range(n):
        a, b = 2*math.pi*i/n, 2*math.pi*(i+1)/n
        r0, r1 = 24, 420
        m = (a+b)/2
        yield Tile([(centre[0]+r*math.cos(t), centre[1]+r*math.sin(t)) for r, t in ((r0, a), (r1, a), (r1, b), (r0, b))],
                   shade(colors[i % 4], 1+.05*math.sin(i*2.3)), WOOD, m, 3., .3, .8, key=('ray', i))
    yield Tile([(centre[0]+24*math.cos(math.pi*k/9), centre[1]+24*math.sin(math.pi*k/9)) for k in range(18)],
               ink('e8b765'), WOOD, 0, 4.4, 0, 1.6, .6, key='sun')


def star(W, H, floor):
    yield from boards(W, H, 8, [ink(t) for t in ('8f3b30', '84352b', '9a4437')], 2.4, 'barn', False)
    u, v, big = W/2, H/2, 74
    small = big*.4
    for i in range(5):
        a = math.pi/2+i*2*math.pi/5
        tip = (u+big*math.cos(a), v+big*math.sin(a))
        for s in (-1, 1):
            side = (u+small*math.cos(a+s*math.pi/5), v+small*math.sin(a+s*math.pi/5))
            yield Tile([(u, v), tip, side] if s < 0 else [(u, v), side, tip], ink('f0e4c8') if s < 0 else ink('cdb88f'),
                       WOOD, a, 5.4, 0, .5, key=('star', i, s))


def lattice(W, H, floor):
    n, m = 5, 6
    s, t = W/n, H/m
    a = math.atan2(t, s)
    for i in range(-n-6, n+7):
        for up in (0, 1):
            k = W/n*m
            p, q = ((i*s, 0), (i*s+k, H)) if up else ((i*s, H), (i*s+k, 0))
            yield Tile(bar(p, q, 5.2), pick(('lath', up, i % n), PINE), WOOD, a if up else -a, 5.6 if up else 3.2, 0, .8,
                       key=('lath', up, i % n))


def diamond(W, H, floor):
    a, b = 4, 4 if floor else 5
    w, h = W/a, H/b
    for j in range(-1, 2*b+1):
        for i in range(-1, a+1):
            u, v = (i+(j % 2)*.5)*w, j*h/2
            key = ('diamond', i % a, j % (2*b))
            yield Tile([(u, v-h/2), (u+w/2, v), (u, v+h/2), (u-w/2, v)], pick(key, PALE+WARM[:2] if j % 2 else GREY), STONE, 0,
                       2.6, .5, 1., 0 if floor else 3.4, key=key)


def inlay(W, H, floor):
    blues = [ink(t) for t in ('2f6f9f', '3a80ae', '285f8c', '4a93bb')]
    gold = [ink('d9a94e'), ink('caa045')]
    if floor:
        n = 4
        s = W/n
        for i in range(n):
            for j in range(n):
                key = ('inlay', i, j)
                k = 7
                u, v = i*s, j*s
                yield Tile([(u+k, v), (u+s-k, v), (u+s, v+k), (u+s, v+s-k), (u+s-k, v+s), (u+k, v+s), (u, v+s-k), (u, v+k)],
                           pick(key, PALE, .04), STONE, 0, 2.4, .4, .9, key=key)
        for i in range(n+1):
            for j in range(n+1):
                key = ('drop', i % n, j % n)
                yield Tile([(i*s, j*s-7), (i*s+7, j*s), (i*s, j*s+7), (i*s-7, j*s)], pick(key, blues), TILE, 0, 2.7, .3, .8, key=key)
        return
    rows = [(0, 34), (34, 34), (96, 34), (130, 34), (164, 34), (198, 42)]
    for j, (v, h) in enumerate(rows):
        for i in range(-1, 4):
            key = ('inlayb', i % 4, j)
            yield Tile(rect((i+(j % 2)*.5)*50, v, 50, h), pick(key, PALE, .05), STONE, 0, 3., .45, 1.1, key=key)
    for v in (68, 90):
        for i in range(5):
            yield Tile(rect(i*40, v, 40, 6), pick(('trimb', v, i), gold), TILE, 0, 3.8, .2, .8, key=('trimb', v, i))
    for i in range(11):
        u = i*20
        key = ('gem', i % 10)
        yield Tile([(u, 74), (u+8, 82), (u, 90), (u-8, 82)], pick(key, blues), TILE, 0, 3., .3, .6, 1., key=key)
        for s, w in ((74, 1), (90, -1)):
            if i < 10:
                yield Tile([(u+1, s), (u+19, s), (u+10, s+w*7.4)], pick(('chip', i, s), PALE), STONE, 0, 2.6, .3, .5, key=('chip', i, s))


def compass(W, H, floor):
    base = WARM
    u, v = W/2, H/2
    for i, poly in cells(W, H, 30, 'compass', 6):
        yield Tile(poly, pick(('comp', i), base), STONE, 0, 1.8, .7, 1., key=('comp', i))
    n = 32
    for i in range(n):
        a, b = 2*math.pi*i/n, 2*math.pi*(i+1)/n
        for k, (r0, r1, colors) in enumerate(((72, 84, BLUE), (0, 72, PALE))):
            pts = [(u+r*math.cos(t), v+r*math.sin(t)) for r, t in (((r0, a), (r1, a), (r1, b), (r0, b)) if r0 else ((r1, a), (r1, b)))]
            yield Tile(pts if r0 else [(u, v)]+pts, pick(('ring', i, k), colors, .03), STONE, a, 2.8 if k else 3.2, .15 if k else .4, .3 if k else .9, key=('ring', i, k))
    for i in range(8):
        a = math.pi/2+i*math.pi/4
        big = 70 if i % 2 == 0 else 46
        for s in (-1, 1):
            tip = (u+big*math.cos(a), v+big*math.sin(a))
            side = (u+15*math.cos(a+s*math.pi/8), v+15*math.sin(a+s*math.pi/8))
            dark = ink('8f3b30') if i % 2 == 0 else ink('4a5668')
            yield Tile([(u, v), tip, side] if s < 0 else [(u, v), side, tip], dark if s < 0 else shade(dark, 1.5), STONE, a,
                       (4.6 if i % 2 == 0 else 3.8), 0, .4, key=('point', i, s))


def running(W, H, rows, n, colors, name, floor=False):
    yield from courses(W, H, rows, n, colors, name, 2.4, .45, .6, jitter=.25)


def brick(W, H, floor):
    yield from running(W, H, 16 if floor else 22, 8, BRICK, 'brick')


def flemish(W, H, floor):
    rows, n = 22, 5
    h, pair = H/rows, W/n
    for j in range(rows):
        for i in range(-1, n+1):
            u = (i+(j % 2)*.5)*pair
            for k, (a, b) in enumerate(((0, .667), (.667, 1.))):
                key = ('flem', i % n, j, k)
                yield Tile(rect(u+a*pair, j*h, (b-a)*pair, h), pick(key, SMOKE if k else BRICK), STONE, 0,
                           2.5, .45, .6, key=key)


def diaper(W, H, floor):
    rows, n = 24, 10

    def tone(i, j):
        u = (i+.5+(j % 2)*.5) % n
        k = j % 12
        want = abs(k-6)*5/12
        on = min(abs((u % 5)-want), abs((u % 5)-(5-want))) < .5
        return pick(('dia', i, j), PALE if on else BRICK, .05)
    yield from courses(W, H, rows, n, BRICK, 'diaper', 2.4, .45, .6, tone=tone, jitter=.2)


def mosaic(W, H, floor):
    """Eight-pointed stars and crosses."""
    a, b = 5, 5 if floor else 6
    w, h = W/a, H/b
    teal = [ink('2f7f86'), ink('3a929a')]
    red = [ink('b3523c'), ink('c2624a')]
    cream = [ink('e7d8b4'), ink('dccaa2')]
    navy = [ink('2c4468'), ink('355079')]
    for i in range(a):
        for j in range(b):
            u, v = (i+.5)*w, (j+.5)*h
            for k in range(8):
                t = k*math.pi/4
                tip = (u+w*.5*math.cos(t), v+h*.5*math.sin(t))
                p = (u+w*.29*math.cos(t-math.pi/8), v+h*.29*math.sin(t-math.pi/8))
                q = (u+w*.29*math.cos(t+math.pi/8), v+h*.29*math.sin(t+math.pi/8))
                key = ('mosaic', i, j, k)
                yield Tile([p, tip, q], pick(key, teal if (i+j) % 2 else red, .05), TILE, 0, 2.6, .25, .5, key=key)
            yield Tile([(u+w*.27*math.cos(math.pi/8+k*math.pi/4), v+h*.27*math.sin(math.pi/8+k*math.pi/4)) for k in range(8)],
                       pick(('eye', i, j), cream), TILE, 0, 2.8, .2, .7, key=('eye', i, j))
    for i in range(a+1):
        for j in range(b+1):
            u, v = i*w, j*h
            key = ('cross', i % a, j % b)
            yield Tile([(u, v-h*.2), (u+w*.2, v), (u, v+h*.2), (u-w*.2, v)], pick(key, navy), TILE, 0, 2.6, .25, .6, key=key)


# Half-timbered walls. The plaster sits behind and the timbers stand proud.
class Frame:
    def __init__(self, W, H, colors):
        self.W, self.H, self.colors, self.n, self.tiles = W, H, colors, 0, []

    def bar(self, p, q, width=13., high=4.):
        self.n += 1
        self.tiles.append(Tile(bar(p, q, width), pick(('timber', self.n), self.colors), WOOD, lean(p, q),
                               high+(self.n % 5)*.12, 0, .9, key=('timber', self.n)))
        return self

    def curve(self, centre, radius, start, end, width=12., n=7, high=4.4):
        self.n += 1
        tone = pick(('timber', self.n), self.colors)
        for i in range(n):
            a, b = start+(end-start)*i/n, start+(end-start)*(i+1)/n
            r, s = radius-width/2, radius+width/2
            self.tiles.append(Tile([(centre[0]+x*math.cos(t), centre[1]+x*math.sin(t)) for x, t in ((r, a), (s, a), (s, b), (r, b))],
                                   tone, WOOD, (a+b)/2+math.pi/2, high, 0, 0, key=('arc', self.n)))
        return self

    def square(self, rail=None):
        W, H = self.W, self.H
        self.bar((0, 7), (W, 7), 14, 4.6).bar((0, H-7), (W, H-7), 14, 4.6)
        if rail:
            self.bar((0, rail), (W, rail), 12, 4.3)
        for u in (0, W):
            self.bar((u, 0), (u, H), 16, 4.9)
        return self


def limewash(W, H, floor):
    return []


def studs(W, H, floor):
    f = Frame(W, H, DARK).square()
    for i in range(1, 5):
        f.bar((i*W/5, 10), (i*W/5, H-10), 13)
    return f.tiles


def crossed(W, H, floor):
    f = Frame(W, H, DARK).square(100)
    f.bar((0, 106), (W, H-14)).bar((W, 106), (0, H-14)).bar((W/2, 10), (W/2, 96))
    return f.tiles


def braced(W, H, floor):
    f = Frame(W, H, DARK).square(H*.5).bar((W/2, 8), (W/2, H-8))
    for u, v, a in ((W/2, 8, 0), (W/2, 8, math.pi/2), (W/2, H-8, math.pi), (W/2, H-8, 1.5*math.pi)):
        f.curve((u, v), 92, a, a+math.pi/2)
    return f.tiles


def latticed(W, H, floor):
    f = Frame(W, H, DARK).square()
    a, b = 2, 2
    for i in range(-b, a+1):
        w, h = W/a, H/b
        f.bar((i*w, 0), ((i+b)*w, H), 11, 3.8).bar((i*w, H), ((i+b)*w, 0), 11, 4.05)
    return f.tiles


def nogged(W, H, floor):
    tiles = list(herringbrick(W, H, floor))
    for t in tiles:
        t.high = 1.6
    f = Frame(W, H, DARK).square(H/2)
    for i in (1, 2):
        f.bar((i*W/3, 8), (i*W/3, H-8))
    return tiles+f.tiles


def chalet(W, H, floor):
    colors = [ink(t) for t in ('2f6a6a', '2a6062', '367677')]
    red = [ink('b3523c'), ink('a34733')]
    f = Frame(W, H, colors).square(H*.5)
    f.bar((W/2, 8), (W/2, H-8), 12)
    tiles = f.tiles
    for i, u in enumerate((W*.25, W*.75)):
        for j, v in enumerate((H*.25, H*.75)):
            for k in range(6):
                a = k*math.pi/3+math.pi/6
                r, m = 24, 8
                c = (u+m*math.cos(a)*1.9, v+m*math.sin(a)*1.9)
                petal = [(c[0]+x*math.cos(a)-y*math.sin(a), c[1]+x*math.sin(a)+y*math.cos(a))
                         for x, y in ((-11, 0), (-4, -5.4), (5, -5.4), (12, 0), (5, 5.4), (-4, 5.4))]
                tiles.append(Tile(petal, pick(('petal', i, j, k), red), WOOD, a, 1.5, 0, .5, .4, key=('petal', i, j, k)))
            tiles.append(Tile([(u+5*math.cos(k*math.pi/4), v+5*math.sin(k*math.pi/4)) for k in range(8)],
                              ink('e3b04e'), WOOD, 0, 2.2, 0, .8, .4, key=('heart', i, j)))
            for s in (-1, 1):
                leaf = [(u+s*30, v-26), (u+s*36, v-14), (u+s*32, v+2), (u+s*26, v-12)]
                tiles.append(Tile(leaf, ink('4f7a45'), WOOD, 1.2, 1.4, 0, .4, key=('leaf', i, j, s)))
    return tiles


def ring_of(centre, r, n, turn=0.):
    return [(centre[0]+r*math.cos(turn+2*math.pi*k/n), centre[1]+r*math.sin(turn+2*math.pi*k/n)) for k in range(n)]


def briar(W, H, floor):
    """Bent canes that cross like a hedge, with leaves and a few berries."""
    canes = [ink(t) for t in ('5a3b3a', '6b4640', '4c3335', '74503f')]
    greens = [ink(t) for t in ('587a3c', '6d8c46', '476a35')]
    n, steps = 5, 24
    for up in (0, 1):
        for i in range(-n, 2*n+1):
            def spot(k):
                t = k/steps
                drift = t if up else 1-t
                # Every cane sways by the same amount at both edges, so the sheet repeats.
                return i*W/n+drift*W+9*math.sin(2*math.pi*(t*2+(i % n)/n)), t*H
            for k in range(steps):
                p, q = spot(k), spot(k+1)
                if max(p[0], q[0]) < -4 or min(p[0], q[0]) > W+4:
                    continue
                q = (q[0]+(q[0]-p[0])*.08, q[1]+(q[1]-p[1])*.08)
                yield Tile(bar(p, q, 6.4 if up else 5.2), pick(('cane', up, i % n), canes), WOOD, lean(p, q),
                           6.2 if up else 3.6, 0, 1.7, key=('cane', up, i % n))
                if k % 4 == 1:
                    # A thorn, then a leaf on the other side.
                    a = lean(p, q)
                    side = 1 if (k//4+i) % 2 else -1
                    base = (p[0]-math.sin(a)*side*2, p[1]+math.cos(a)*side*2)
                    tip = (base[0]-math.sin(a)*side*8+math.cos(a)*3, base[1]+math.cos(a)*side*8+math.sin(a)*3)
                    yield Tile([base, (base[0]+math.cos(a)*5, base[1]+math.sin(a)*5), tip] if side > 0 else
                               [base, tip, (base[0]+math.cos(a)*5, base[1]+math.sin(a)*5)],
                               ink('d6b58a'), WOOD, a, 5. if up else 3., 0, .3, key=('thorn', up, i % n, k))
                    b = a-side*1.1
                    c = (p[0]+math.cos(b)*9, p[1]+math.sin(b)*9)
                    blade = [(c[0]+x*math.cos(b)-y*math.sin(b), c[1]+x*math.sin(b)+y*math.cos(b))
                             for x, y in ((-9, 0), (-3, -4.6), (4, -3.8), (10, 0), (4, 3.8), (-3, 4.6))]
                    yield Tile(blade, pick(('leaf', up, i % n, k), greens, .1), STRAW, b, 7.4 if up else 5.2, 0, .8, .9,
                               key=('leaf', up, i % n, k))
                if k % 12 == 7 and (i+up) % 2:
                    yield Tile(ring_of((p[0]+4, p[1]), 3.6, 9), ink('b23a48'), TILE, 0, 8.6, 0, 1.6, 1.2, key=('berry', up, i % n, k))


def leaves(W, H, floor):
    """Broad leaves laid like shingles, green turning to gold."""
    colors = [ink(t) for t in ('6f8a3f', '8a9a45', 'b99a3e', 'c98a35', 'c06f32', '7c9445')]
    across, rows = 8, 9
    w, h = W/across, H/rows
    for j in range(rows):
        for i in range(-1, across+1):
            u, v = (i+.5+(j % 2)*.5)*w, j*h
            key = ('leafy', i % across, j)
            tone = pick(key, colors, .07)
            half = [(0, -h*.42), (w*.2, -h*.12), (w*.5, h*.18), (w*.56, h*.62), (w*.5, h*1.3)]
            # Two halves folded on the rib.
            for s in (-1, 1):
                poly = [(u+s*x, v+y) for x, y in half]+[(u, v+h*1.3)]
                yield Tile(poly if s > 0 else poly[::-1], shade(tone, 1.04 if s > 0 else .9), STRAW, math.pi/2, 5.4, .1, .9,
                           tilt=4./(h*1.7), key=(*key, s))
            yield Tile(bar((u, v-h*.36), (u, v+h*.6), 1.6), shade(tone, 1.35), WOOD, math.pi/2, 6.6, 0, .4, tilt=4./(h*1.7), key=(*key, 'rib'))


def toadstool(W, H, floor):
    """Round red caps with cream spots."""
    across, rows = 5, 6
    w, h = W/across, H/rows
    caps = [ink(t) for t in ('b8402f', 'c44c38', 'a83628')]
    for j in range(rows):
        for i in range(-1, across+1):
            u, v = (i+.5+(j % 2)*.5)*w, j*h
            key = ('cap', i % across, j)
            r = w/2
            foot = [(u+r*math.cos(t), v+r*.86*(1+math.sin(t))-h*.3) for t in (math.pi+math.pi*k/9 for k in range(10))]
            slope = 4.6/(h*1.7)
            yield Tile(foot+[(u+r, v+h*1.3), (u-r, v+h*1.3)], pick(key, caps, .05), TILE, math.pi/2, 6.4, .2, 3.2, tilt=slope, key=key)
            draw = random.Random(repr(key))
            for k, (x, y, size) in enumerate(((-.24, .1, 4.6), (.2, .32, 5.6), (-.12, .56, 3.8), (.3, -.02, 3.1), (-.36, .42, 2.8))):
                c = (u+(x+draw.uniform(-.05, .05))*w, v+(y+draw.uniform(-.05, .05))*h)
                yield Tile(ring_of(c, size*draw.uniform(.85, 1.15), 9, .3), ink('f1e6cd'), PLASTER, 0, 8., 0, 1.1, .7, tilt=slope, key=(*key, k))


def heartwood(W, H, floor):
    """Slices of the Old Stump. A rim of bark and rings that go light and dark by turns."""
    rings = [ink(t) for t in ('5c3a27', 'c48f55', 'a8713c', 'd3a263')]
    for i, (u, v, r) in enumerate(pack(W, H, 'heartwood', 5., 27.)):
        key = ('slice', i)
        n = 14 if r > 12 else 9
        draw = random.Random(repr(key))
        turn, lift = draw.uniform(0, 1), 3.2+draw.uniform(-.5, .5)
        for du in (-W, 0, W):
            for dv in (-H, 0, H):
                c = (u+du, v+dv)
                if not (-r < c[0] < W+r and -r < c[1] < H+r):
                    continue
                yield Tile(ring_of(c, r, n, turn), shade(rings[0], draw.uniform(.93, 1.12)), WOOD, 0, lift, 0, 1., key=key)
                if r < 8:
                    yield Tile(ring_of(c, r*.7, n, turn), rings[2], END, 0, lift+.5, 0, .5, key=(*key, 0))
                    continue
                for k, part in enumerate((.86, .66, .46)):
                    yield Tile(ring_of(c, r*part, n, turn+k*.2), pick((*key, k), [rings[1+k % 3]], .06), END, 0, lift+.45*(k+1), 0, .5, key=(*key, k))
                yield Tile(ring_of(c, r*.24, n, turn), ink('8f5a31'), END, 0, lift+2., 0, .7, .5, key=(*key, 'heart'))


def mossstone(W, H, floor):
    """Fieldstone the wood has started to take back."""
    greens = [ink(t) for t in ('5f7d3a', '52702f', '6f8d45', '4a6631')]
    draw = random.Random('mossy')
    for i, poly in cells(W, H, 38, 'mossstone', 2, 1.45):
        key = ('mossy', i)
        yield Tile(soften(poly, 4.5), pick(key, GREY+WARM[:1], .08), STONE, 0, 4.+random.Random(repr(key)).uniform(-.9, .9), 1., 2., 1., key=key)
    for i in range(34 if floor else 46):
        # Most of it grows near the ground, where the damp is.
        u, v = draw.uniform(0, W), draw.uniform(0, H) if floor else H*draw.random()**2.2
        r = draw.uniform(4, 13)
        turn, tone = draw.uniform(0, 3), draw.choice(greens)
        n = 9
        wobble = [draw.uniform(.72, 1.1) for _ in range(n)]
        for du in (-W, 0, W):
            c = (u+du, v)
            if -r < c[0] < W+r:
                yield Tile([(c[0]+r*wobble[k]*math.cos(turn+2*math.pi*k/n), c[1]+r*.72*wobble[k]*math.sin(turn+2*math.pi*k/n)) for k in range(n)],
                           tone, STRAW, 0, 7., 0, 2.2, 1.6, key=('patch', i))


# Colour behind the joints, the trim around openings and the corner post.
STYLE = dict(
    wood=dict(back=ink('4a2f20'), kind=WOOD, trim=DARK, post='timber'),
    stone=dict(back=MORTAR, kind=PLASTER, trim=PALE, post='stone'),
    timber=dict(back=LIME, kind=PLASTER, trim=DARK, post='timber'),
    brick=dict(back=ink('b3a48e'), kind=PLASTER, trim=PALE, post='brick'))
SPECIAL = dict(
    log=dict(post='log'), cordwood=dict(back=ink('c0b296'), kind=PLASTER),
    clapboard=dict(back=ink('9d9078'), trim=[ink('f0e7d2'), ink('e6dcc4')], post='painted'),
    star=dict(back=ink('5a231c'), trim=[ink('f0e7d2'), ink('e6dcc4')], post='painted'),
    chalet=dict(back=ink('efe3c6'), trim=[ink('2f6a6a'), ink('2a6062')], post='chalet'),
    nogged=dict(back=ink('b3a48e')), scaletile=dict(back=ink('24484a'), post='stone'), mosaic=dict(post='stone'),
    boulder=dict(back=ink('4c4a49')), ledge=dict(back=ink('4c4a49')), limewash=dict(back=ink('eadfc6')),
    lattice=dict(back=None), briar=dict(back=None),
    heartwood=dict(back=ink('7d5233')), mossstone=dict(back=ink('4a5136')), toadstool=dict(back=ink('5a231c')),
    leaves=dict(back=ink('4c5a2c')))


def style(pattern, family):
    return {**STYLE[family], **SPECIAL.get(pattern, {})}


def tiles(pattern, W, H, floor=False):
    return list(globals()[pattern](W, H, floor))
