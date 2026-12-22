"""Houses for the building test and its films, as lists the game can follow.

Each row is "shape pattern x y z turn" on the lattice in BuildRules.h, with
z=0 at the first floor. X and Y count half metres, Z counts five centimetres.
"""
STOREY, RISE = 48, 30
NORTH, EAST, SOUTH, WEST = range(4)
STEP = ((1, 0), (0, 1), (-1, 0), (0, -1))


class House:
    def __init__(self):
        self.rows = []

    def add(self, shape, pattern, x, y, z=0, turn=0):
        self.rows.append((shape, pattern, x, y, z, turn))

    def cell(self, shape, pattern, i, j, z=0, turn=0):
        self.add(shape, pattern, 4*i, 4*j, z, turn)

    def side(self, shape, pattern, i, j, way, z=0):
        dx, dy = STEP[way]
        self.add(shape, pattern, 4*i+2*dx, 4*j+2*dy, z, way)

    def post(self, pattern, i, j, z=0):
        """The corner north-east of a square."""
        self.add('pillar', pattern, 4*i+2, 4*j+2, z)

    def text(self):
        return ''.join(' '.join(map(str, row))+'\n' for row in self.rows)


def ring(rows, cols):
    for j in range(cols):
        yield 0, j, SOUTH
    for i in range(rows):
        yield i, cols-1, EAST
    for j in reversed(range(cols)):
        yield rows-1, j, NORTH
    for i in reversed(range(rows)):
        yield i, 0, WEST


def cottage():
    """Two storeys, stone below and timber above, with stairs and a porch."""
    h = House()
    rows, cols = 2, 4
    for i in range(rows):
        for j in range(cols):
            h.cell('floor', 'herringbone', i, j)
    for j in range(1, 3):
        h.cell('floor', 'flagstone', -1, j)
    below = {(0, 1, SOUTH): ('doorway', 'fieldstone'), (0, 0, SOUTH): ('window', 'fieldstone'),
             (0, 3, SOUTH): ('window', 'fieldstone'), (0, 0, WEST): ('window', 'fieldstone'),
             (0, 3, EAST): ('window', 'fieldstone')}
    for place in ring(rows, cols):
        shape, pattern = below.get(place, ('wall', 'fieldstone'))
        h.side(shape, pattern, *place)
    h.side('door', 'sunrise', 0, 1, SOUTH)
    # Stairs along the back wall, climbing east.
    h.add('stairs', 'plank', 4, 6, 0, EAST)
    for i, j in ((0, 0), (0, 1), (0, 2), (0, 3), (1, 3)):
        h.cell('floor', 'chevron', i, j, STOREY)
    for j in (0, 2):
        h.post('log', -2, j)
    for j in (1, 2):
        h.cell('roof', 'scallop', -1, j, STOREY, NORTH)
    above = {(0, 0, SOUTH): 'window', (0, 3, SOUTH): 'window', (0, 0, WEST): 'window', (0, 3, EAST): 'window',
             (1, 1, NORTH): 'window', (1, 3, NORTH): 'window'}
    for place in ring(rows, cols):
        h.side(above.get(place, 'wall'), 'crossed', *place, STOREY)
    for j in range(cols):
        h.cell('roof', 'scallop', 0, j, 2*STOREY, NORTH)
    for j in range(cols):
        h.cell('roof', 'scallop', 1, j, 2*STOREY, SOUTH)
    h.side('low', 'plank', -1, 1, WEST)
    h.side('low', 'plank', -1, 2, EAST)
    h.add('lantern', 'post', -5, 9, 0, SOUTH)
    return h


def tower():
    """Three storeys of patterned stone under a pointed roof."""
    h = House()
    for i in range(2):
        for j in range(2):
            h.cell('floor', 'compass', i, j)
    walls = 'castle', 'checker', 'inlay'
    for level, pattern in enumerate(walls):
        z = level*STOREY
        for i, j, way in ring(2, 2):
            front = (i, j, way) == (0, 0, SOUTH)
            shape = 'doorway' if front and not level else 'window' if level and way in (SOUTH, EAST) else 'wall'
            h.side(shape, pattern, i, j, way, z)
        if not level:
            h.side('door', 'chalet', 0, 0, SOUTH)
        if level < 2:
            for i in range(2):
                for j in range(2):
                    h.cell('floor', 'diamond', i, j, z+STOREY)
    for turn, (i, j) in enumerate(((0, 0), (1, 0), (1, 1), (0, 1))):
        h.cell('hip', 'scaletile', i, j, 3*STOREY, turn)
    h.cell('floor', 'cobble', -1, 0)
    for j in (-2, 2, 3):
        h.add('fence', 'brick', -10, 4*j, -4, SOUTH)
    for y in (-3, 3):
        h.add('lantern', 'beacon', -9, y, -4, SOUTH)
    return h


PLANS = dict(cottage=cottage, tower=tower)

if __name__ == '__main__':
    import sys
    print(PLANS[sys.argv[1] if len(sys.argv) > 1 else 'cottage']().text(), end='')
