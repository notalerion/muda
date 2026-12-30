# SPDX-License-Identifier: GPL-3.0-or-later
"""The set that is painted over: a city of our own in a river gorge. Metres; x right, y up, z away from the eye.

Everything is an instance of a few unit shapes. An instance is 12 numbers:
place x y z, turn; size x y z, stuff; seed, group, unused, plain (a wall without windows).
"""
import numpy as np

STONE, ROOF, COPPER, ROCK, WATER, WOOD, LAMP, GLASS, METAL, SHACK, CLOTH, COAT, _, HULL = range(14)
TOWER = (8.0, 352.0)  # x, z


def river(z):
    return 26 * np.sin(z / 150 + 0.4) * np.clip(z / 260, 0, 1) - 6


def _noise(x, z, seed=0):
    i, j = np.floor(x), np.floor(z)
    f, g = x - i, z - j
    f, g = f * f * (3 - 2 * f), g * g * (3 - 2 * g)
    h = lambda a, b: np.modf(np.abs(np.sin(a * 127.1 + b * 311.7 + seed * 17.3) * 43758.545))[0]
    return (h(i, j) * (1 - f) + h(i + 1, j) * f) * (1 - g) + (h(i, j + 1) * (1 - f) + h(i + 1, j + 1) * f) * g


def ground(x, z):
    """Water, the low shelf of the lantern town, the cliff, and the terraces of the upper city."""
    x, z = np.asarray(x, float), np.asarray(z, float)
    rough = _noise(x / 23, z / 23) - 0.5 + (_noise(x / 9, z / 9, 3) - 0.5) * 0.5
    side = np.abs(x - river(z)) + rough * 16
    wide = 45 + 9 * np.sin(z / 90)
    shelf = np.clip((side - wide) / 5, 0, 1) * 9 + np.clip((side - wide - 20) / 5, 0, 1) * 11
    cliff = np.clip((side - wide - 42) / 17, 0, 1) ** 0.8 * (48 + 10 * _noise(x / 60, z / 60, 5))
    far = np.clip((side - wide - 60) / 260, 0, 1.6)
    hill = far * (26 + 95 * np.clip((z - 330) / 700, 0, 1.3)) * (0.75 + 0.5 * _noise(x / 130, z / 130, 8))
    # Behind the tower the gorge closes and the city climbs a hill
    close = np.clip((z - 640) / 420, 0, 1)
    back = close * (96 + 46 * _noise(x / 170, z / 170, 11)) * np.exp(-((x + 40) / 520) ** 2)
    hill = np.floor(hill / 9) * 9 + np.clip((hill / 9 % 1 - 0.8) * 5, 0, 1) * 9
    back = np.floor(back / 9) * 9 + np.clip((back / 9 % 1 - 0.8) * 5, 0, 1) * 9
    out = np.maximum(shelf + cliff + hill, back) - 3
    # The rock the tower stands on
    d = np.hypot(x - TOWER[0], (z - TOWER[1])) + rough * 14
    return np.maximum(out, 34 * np.clip((43 - d) / 12, 0, 1) ** 0.6 - 3)


# ---- unit shapes: arrays of triangles (n, 3, 3), y from 0 to 1, x and z from -.5 to .5

def quad(a, b, c, d):
    return [[a, b, c], [a, c, d]]


def box():
    p = lambda x, y, z: (x - 0.5, y, z - 0.5)
    t = []
    t += quad(p(0, 0, 0), p(1, 0, 0), p(1, 1, 0), p(0, 1, 0)) + quad(p(1, 0, 1), p(0, 0, 1), p(0, 1, 1), p(1, 1, 1))
    t += quad(p(0, 0, 1), p(0, 0, 0), p(0, 1, 0), p(0, 1, 1)) + quad(p(1, 0, 0), p(1, 0, 1), p(1, 1, 1), p(1, 1, 0))
    return np.array(t + quad(p(0, 1, 0), p(1, 1, 0), p(1, 1, 1), p(0, 1, 1)))


def hip(ridge, top=0.0):
    """A roof: ridge is how long the top stays along x, top how wide it stays along z."""
    a, b = ridge / 2, top / 2
    low = [(-0.5, 0, -0.5), (0.5, 0, -0.5), (0.5, 0, 0.5), (-0.5, 0, 0.5)]
    up = [(-a, 1, -b), (a, 1, -b), (a, 1, b), (-a, 1, b)]
    t = []
    for i in range(4):
        j = (i + 1) % 4
        t += quad(low[i], low[j], up[j], up[i])
    return np.array(t + quad(*up))


def lathe(profile, n=20):
    turn = np.linspace(0, 2 * np.pi, n + 1)
    c, s = np.cos(turn) * 0.5, np.sin(turn) * 0.5
    t = []
    for (r0, y0), (r1, y1) in zip(profile, profile[1:]):
        for i in range(n):
            t += quad((c[i] * r0, y0, s[i] * r0), (c[i + 1] * r0, y0, s[i + 1] * r0),
                      (c[i + 1] * r1, y1, s[i + 1] * r1), (c[i] * r1, y1, s[i] * r1))
    return np.array(t)


def arch(open_=0.74, n=14):
    """One span of a bridge: a wall with a round hole."""
    x = np.concatenate([[-0.5], np.linspace(-open_ / 2, open_ / 2, n + 1), [0.5]])
    y = 0.80 * np.sqrt(np.clip(1 - (x / (open_ / 2)) ** 2, 0, 1)) + 0.0
    t = []
    for i in range(len(x) - 1):
        a, b, u, v = x[i], x[i + 1], y[i], y[i + 1]
        if i == 0 or i == len(x) - 2:
            u = v = 0
        t += quad((a, u, -0.5), (b, v, -0.5), (b, 1, -0.5), (a, 1, -0.5))
        t += quad((b, v, 0.5), (a, u, 0.5), (a, 1, 0.5), (b, 1, 0.5))
        t += quad((a, u, 0.5), (b, v, 0.5), (b, v, -0.5), (a, u, -0.5))
        t += quad((a, 1, -0.5), (b, 1, -0.5), (b, 1, 0.5), (a, 1, 0.5))
    return np.array(t)


def smooth(grid):
    """Triangles of a grid of points (h, w, 3)."""
    a, b, c, d = grid[:-1, :-1], grid[:-1, 1:], grid[1:, 1:], grid[1:, :-1]
    return np.concatenate([np.stack([a, b, c], 2).reshape(-1, 3, 3), np.stack([a, c, d], 2).reshape(-1, 3, 3)])


def shaft():
    """The tower, in metres: three strands wound round each other, with a waist and an open throat."""
    y = np.linspace(0, 1, 90)[:, None]
    turn = np.linspace(0, 2 * np.pi, 97)[None, :]
    r = 13.5 * (1 - y) ** 1.6 + 7.2 - 1.6 * np.sin(y * np.pi) + 6.0 * np.clip((y - 0.86) / 0.14, 0, 1) ** 2
    lobe = np.abs(np.cos(1.5 * (turn - y * 3.4)))
    r = r * (0.70 + 0.36 * lobe ** 0.7)
    return smooth(np.stack([r * np.cos(turn), np.broadcast_to(y * 92, r.shape), r * np.sin(turn)], 2))


def ribs():
    """A copper cord in each groove between the strands."""
    out = []
    y = np.linspace(0, 1, 80)
    for k in range(3):
        a = y * 3.4 + np.pi / 3 + k * 2 * np.pi / 3
        r = (13.5 * (1 - y) ** 1.6 + 7.2 - 1.6 * np.sin(y * np.pi) + 6 * np.clip((y - 0.86) / 0.14, 0, 1) ** 2) * 0.84
        w = np.linspace(0, 2 * np.pi, 9)[None, :]
        t = 1.25 * (1.25 - 0.5 * y)[:, None]
        rr = r[:, None] + t * np.cos(w)
        out.append(smooth(np.stack([rr * np.cos(a)[:, None] - t * np.sin(w) * np.sin(a)[:, None],
                                    np.broadcast_to(y[:, None] * 92, rr.shape),
                                    rr * np.sin(a)[:, None] + t * np.sin(w) * np.cos(a)[:, None]], 2)))
    return np.concatenate(out)


def petals(count, r0, reach, high, wide, phase=0.0, curl=0.55):
    """Leaves of a bud that stand round the lamp."""
    out = []
    u, v = np.meshgrid(np.linspace(-1, 1, 9), np.linspace(0, 1, 26))
    for k in range(count):
        a = phase + k * 2 * np.pi / count
        w = wide * np.sin(np.pi * np.clip(v * 0.88 + 0.12, 0, 1)) ** 0.75 * (1 - v ** 6)
        r = r0 + reach * np.sin(v * np.pi * curl) + 1.6 * (1 - u * u)
        side = u * w
        out.append(smooth(np.stack([r * np.cos(a) - side * np.sin(a), v * high, r * np.sin(a) + side * np.cos(a)], 2)))
    return np.concatenate(out)


def hull(n=28):
    """The body of an airship, lying along x."""
    t = np.linspace(0, 1, 22)
    body = lathe([(np.sin(np.pi * v ** 0.82) ** 0.62 if 0 < v < 1 else 0.0, v) for v in t], n)
    return np.stack([body[..., 1] - 0.5, body[..., 0] + 0.5, body[..., 2]], -1)


SHAPES = {
    "hull": hull(), "coat": lathe([(0.75, 0), (1, 0.05), (0.62, 0.5), (0.78, 0.78), (0.3, 0.86), (0, 0.87)], 9),
    "box": box(), "gable": hip(1.0), "hip": hip(0.45), "mansard": hip(0.78, 0.7), "pyramid": hip(0.0),
    "tube": lathe([(1, 0), (1, 1), (0, 1)]), "cone": lathe([(1, 0), (0.55, 0.3), (0.2, 0.7), (0, 1)]),
    "dome": lathe([(1, 0), (1.02, 0.16), (0.93, 0.4), (0.72, 0.64), (0.4, 0.8), (0.12, 0.88), (0.07, 1.0), (0, 1.1)]),
    "onion": lathe([(0.8, 0), (1.05, 0.2), (0.98, 0.38), (0.6, 0.6), (0.2, 0.78), (0.06, 1.0), (0, 1.3)]),
    "ball": lathe([(0, 0), (0.6, 0.1), (0.92, 0.3), (1, 0.5), (0.92, 0.7), (0.6, 0.9), (0, 1)], 12),
    "arch": arch(), "bud": lathe([(np.sin(np.pi * t ** 0.85) ** 0.8, t) for t in np.linspace(0, 1, 25)], 36), "shaft": shaft(), "ribs": ribs(),
    "petals": petals(6, 10.5, 6.5, 24, 4.6, 0.0, 0.62), "sepals": petals(6, 11, 12.0, 15, 4.2, np.pi / 6, 0.5),
}


class Set:
    def __init__(self, seed=7):
        self.rng = np.random.default_rng(seed)
        self.parts = {name: [] for name in SHAPES}
        self.group = 1

    def put(self, shape, x, y, z, sx, sy, sz, stuff, turn=0.0, seed=None, plain=0):
        self.parts[shape].append((x, y, z, turn, sx, sy, sz, stuff,
                                  self.rng.random() if seed is None else seed, self.group, 0, plain))

    def tile(self, x, z):
        """Each quarter has its own roofs, with a few strangers among them."""
        if self.rng.random() < 0.10:
            return self.rng.random()
        return float(np.clip((_noise(x / 95, z / 80, 21) - 0.5) * 1.5 + 0.42 + self.rng.normal(0, 0.05), 0, 0.99))

    def house(self, x, y, z, w, h, d, turn, fine=True):
        r, self.group = self.rng, self.group + 1
        tone, tile = r.random(), self.tile(x, z)
        c, s = np.cos(turn), np.sin(turn)
        at = lambda a, b: (x + a * c + b * s, z - a * s + b * c)
        self.put("box", x, y - 9, z, w, h + 9, d, STONE, turn, tone)
        self.put("box", x, y + h - 0.5, z, w + 1.0, 0.9, d + 1.0, STONE, turn, tone * 0.3 + 0.7)
        kind = r.random()
        top = min(w, d) * r.uniform(0.55, 1.1)
        long = w >= d
        rw, rd, rt = (w, d, turn) if long else (d, w, turn + np.pi / 2)
        if kind < 0.5:
            self.put("gable", x, y + h, z, rw + 0.6, top, rd + 1.4, ROOF, rt, tile)
        elif kind < 0.72:
            self.put("hip", x, y + h, z, rw + 1.2, top, rd + 1.2, ROOF, rt, tile)
        elif kind < 0.93:
            self.put("mansard", x, y + h, z, w + 0.8, top * 0.7, d + 0.8, ROOF, turn, tile)
            self.put("box", x, y + h + top * 0.7, z, w * 0.7, 0.8, d * 0.6, COPPER, turn, tile)
        else:
            self.put("dome", x, y + h, z, w * 0.95, w * 0.62, w * 0.95, COPPER, turn, tile)
        if not fine:
            return
        for _ in range(r.integers(1, 4)):  # chimneys
            a, b = at(r.uniform(-0.38, 0.38) * w, r.uniform(-0.25, 0.25) * d)
            self.put("box", a, y + h, b, 1.3, top * r.uniform(0.9, 1.35), 1.5, STONE, turn, r.random() * 0.4, 1)
        if kind < 0.93 and w > 9:
            for a in np.arange(-w / 2 + 3, w / 2 - 2, 5.0):  # dormers towards the eye
                p, q = at(a, -d * 0.36)
                self.put("box", p, y + h, q, 1.9, top * 0.42, 2.2, STONE, turn, tone)
                self.put("gable", p, y + h + top * 0.42, q, 2.8, 1.5, 2.6, ROOF, turn + np.pi / 2, tile)
        if r.random() < 0.13:  # a stair turret on the corner
            a, b = at(-w / 2, -d / 2)
            self.put("tube", a, y - 9, b, 4.6, h + 13, 4.6, STONE, turn, tone)
            self.put("cone", a, y + h + 4, b, 5.8, 9, 5.8, COPPER, turn, tile)

    def shack(self, x, y, z, turn):
        r, self.group = self.rng, self.group + 1
        w, d, h = r.uniform(6, 12), r.uniform(5, 9), 0
        for floor in range(r.integers(1, 5)):
            t = turn + r.uniform(-0.12, 0.12)
            a, b, k = x + r.uniform(-1.6, 1.6), z + r.uniform(-1, 1), r.uniform(3.4, 5)
            self.put("box", a, y + h - (6 if floor == 0 else 0), b, w * r.uniform(0.8, 1.1),
                     k + (6 if floor == 0 else 0), d, SHACK, t)
            self.put("box", a, y + h + k - 0.3, b, w * 1.15, 0.5, d * 1.2, WOOD, t)
            h += k
        if r.random() < 0.7:
            self.put("gable", x, y + h, z, w * 1.15, r.uniform(2, 4.5), d * 1.2, WOOD, turn)
        for _ in range(r.integers(0, 3)):
            self.put("tube", x + r.uniform(-4, 4), y + h * 0.5, z + r.uniform(-3, 3), 0.8, h * 0.6 + r.uniform(4, 10), 0.8, METAL, 0)
        if r.random() < 0.5:
            self.put("ball", x + r.uniform(-w, w) / 2, y + r.uniform(2.5, 5), z - d * 0.75, 1.3, 1.6, 1.3, LAMP, 0)

    def spire(self, x, z, h, w, style):
        """One of the halls that give the skyline its beat."""
        self.group += 1
        y, tone, tile = float(ground(x, z)) - 4, 0.75 + self.rng.random() * 0.25, self.rng.random()
        if style == 0:  # stepped bell tower with an onion
            for k, (a, b) in enumerate([(1.5, 0.3), (1.0, 0.62), (0.74, 0.85), (0.52, 1.0)]):
                self.put("box", x, y, z, w * a, h * b, w * a, STONE, 0.35, tone)
                self.put("box", x, y + h * b, z, w * a * 1.12, 1.2, w * a * 1.12, COPPER, 0.35, tile)
            self.put("onion", x, y + h, z, w * 0.6, w * 0.8, w * 0.6, COPPER, 0, tile)
        elif style == 1:  # a drum with a great dome, and small ones
            self.put("tube", x, y, z, w * 1.8, h * 0.55, w * 1.8, STONE, 0, tone)
            self.put("tube", x, y + h * 0.55, z, w * 1.92, 1.6, w * 1.92, STONE, 0, 1)
            self.put("tube", x, y, z, w * 1.35, h * 0.75, w * 1.35, STONE, 0, tone)
            self.put("dome", x, y + h * 0.75, z, w * 1.45, h * 0.42, w * 1.45, COPPER, 0, tile)
            for a in np.arange(5) * 1.2566 + 0.5:
                p, q = x + np.cos(a) * w, z + np.sin(a) * w
                self.put("tube", p, y, q, w * 0.32, h * 0.62, w * 0.32, STONE, 0, tone)
                self.put("cone", p, y + h * 0.62, q, w * 0.42, h * 0.28, w * 0.42, COPPER, 0, tile)
        elif style == 2:  # a slab of three blades
            for a, b in ((-0.55, 0.72), (0, 1.0), (0.55, 0.84)):
                self.put("box", x + a * w, y, z, w * 0.5, h * b, w * 0.9, STONE, 0.12, tone)
                self.put("pyramid", x + a * w, y + h * b, z, w * 0.56, h * 0.16, w, COPPER, 0.12, tile)
        else:  # a hall with a steep roof and two needles
            self.put("box", x, y, z, w * 2.0, h * 0.5, w * 1.2, STONE, -0.2, tone)
            self.put("gable", x, y + h * 0.5, z, w * 2.05, h * 0.38, w * 1.3, ROOF, -0.2, tile)
            for a in (-1.05, 1.05):
                p, q = x + a * w * 0.98, z + a * w * 0.2 - w * 0.4
                self.put("box", p, y, q, w * 0.42, h * 0.72, w * 0.42, STONE, -0.2, tone)
                self.put("cone", p, y + h * 0.72, q, w * 0.56, h * 0.36, w * 0.56, COPPER, 0, tile)

    def tower(self):
        x, z = TOWER
        self.group += 1
        y = 30.0
        # A round terrace with an arcade under it, then the winding shaft
        self.put("tube", x, y - 14, z, 62, 16, 62, STONE, 0, 0.9)
        self.put("tube", x, y + 2, z, 65, 1.6, 65, COPPER, 0, 0.5)
        self.put("tube", x, y, z, 47, 11, 47, STONE, 0, 0.95)
        self.put("tube", x, y + 11, z, 49, 1.4, 49, COPPER, 0, 0.5)
        for a in np.arange(8) * np.pi / 4 + 0.2:
            p, q = x + np.cos(a) * 27, z + np.sin(a) * 27
            self.put("box", p, y, q, 4.2, 15, 4.2, STONE, -a, 0.9)
            self.put("pyramid", p, y + 15, q, 5, 9, 5, COPPER, -a, 0.5)
        self.put("shaft", x, y + 10, z, 1, 1, 1, STONE, 0.5, 1.0)
        self.put("ribs", x, y + 10, z, 1, 1, 1, COPPER, 0.5, 0.5)
        for k, r in ((26, 31), (52, 22.5), (74, 20.5)):
            self.put("tube", x, y + 10 + k, z, r, 1.5, r, COPPER, 0, 0.5)
        self.group += 1
        self.put("sepals", x, y + 101, z, 1, 1, 1, COPPER, 0.3, 0.9)
        self.put("petals", x, y + 100, z, 1, 1, 1, COPPER, 0.25, 0.5)
        self.put("bud", x, y + 104, z, 17.5, 29, 17.5, LAMP, 0, 2.0)
        self.put("tube", x, y + 131, z, 0.6, 9, 0.6, METAL, 0, 0.5)

    def viaduct(self):
        """High arches from rim to rim, behind the tower."""
        self.group += 1
        z0 = 545.0
        for i, x in enumerate(np.arange(-15, 16) * 25.0):
            z = z0 + 0.00025 * x * x
            top, foot = 92.0, float(ground(x + 12.5, z)) - 4
            self.put("arch", x, top - 30, z, 25, 30, 8, STONE, 0, 0.62, 1)
            if foot < top - 30:
                self.put("box", x + 12.5, foot, z, 6.6, top - 30 - foot, 9.4, STONE, 0, 0.6, 1)
                self.put("box", x + 12.5, top - 31, z, 8, 1.6, 11, STONE, 0, 1)
            self.put("box", x, top, z, 25, 1.7, 9.6, STONE, 0, 1)
            self.put("box", x + 12.5, top, z, 2.4, 6, 10, COPPER, 0, 0.4)
            self.put("ball", x + 12.5, top + 6, z - 3, 1.8, 2.2, 1.8, LAMP, 0, 0.1)

    def lanterns(self):
        """Lines of lamps from bank to bank."""
        r = self.rng
        for z, dip, high in ((168, 9, 34), (212, 7, 40), (262, 8, 44), (318, 6, 50)):
            mid = float(river(z))
            for u in np.linspace(-1, 1, 25) + r.uniform(-0.012, 0.012, 25):
                x, y = mid + u * 72, high - dip * (1 - u * u) + 3 * u
                self.put("tube", x, y + 0.2, z + 5 * u, 6.4, 0.16, 0.16, METAL, 0)
                self.put("ball", x, y - 1.1, z + 5 * u, 0.8, 1.1, 0.8, LAMP, 0, r.uniform(0, 0.33))

    def boats(self):
        for x, z, turn in ((-10, 205, 0.5), (14, 268, 1.1), (-4, 420, 1.6), (16, 455, 1.2), (-22, 190, 1.2), (9, 238, 1.5), (4, 300, 1.75), (-20, 330, 1.4), (20, 175, 1.9)):
            self.group += 1
            x += float(river(z))
            self.put("hip", x, 1.9, z, 13, -2.6, 3.6, WOOD, turn)
            self.put("box", x, 1.2, z, 5, 2.4, 2.4, SHACK, turn)
            self.put("ball", x + 3, 4.2, z, 1.1, 1.4, 1.1, LAMP, 0)

    def town(self):
        r = self.rng
        # Upper city: along the terraces, denser and smaller with distance
        for z in np.concatenate([np.arange(70, 420, 15), np.arange(420, 760, 17), np.arange(760, 1500, 21)]):
            reach = 160 + z * 0.92
            step = 15 if z < 700 else 19
            for x in np.arange(-reach, reach, step):
                a, b = x + r.uniform(-3, 3), z + r.uniform(-4, 4)
                y = float(ground(a, b))
                if y < 38 or np.hypot(a - TOWER[0], b - TOWER[1]) < 62 or r.random() < 0.07:
                    continue
                steep = abs(float(ground(a + 5, b)) - float(ground(a - 5, b)))
                if steep > 14:
                    continue
                turn = r.normal(0, 0.10) + (0.25 if a > river(b) else -0.25) * np.clip(1 - z / 900, 0, 1)
                near = z < 330
                h = r.uniform(8, 19) if not near else r.uniform(7, 13)
                h *= 1 + 0.7 * (r.random() < 0.09)
                self.house(a, y, b, r.uniform(9, 16), h, r.uniform(9, 14), turn, z < 900)
        # Lantern town: on the shelf under the cliff
        for z in np.arange(95, 520, 8.5):
            for side in (-1, 1):
                for off in np.arange(48, 91, 8.0):
                    x = float(river(z)) + side * (off + r.uniform(-3, 3)) + side * 9 * np.sin(z / 90)
                    b = z + r.uniform(-3, 3)
                    y = float(ground(x, b))
                    if 2 < y < 30 and np.hypot(x - TOWER[0], b - TOWER[1]) > 44 and r.random() < 0.8:
                        self.shack(x, y, b, r.normal(0, 0.25))

    def person(self, x, y, z, tall=1.8):
        r, seed = self.rng, self.rng.random()
        self.put("coat", x, y, z, tall * 0.44, tall, tall * 0.40, COAT, r.uniform(0, 3), seed)
        self.put("ball", x, y + tall * 0.80, z, tall * 0.17, tall * 0.21, tall * 0.17, COAT, 0, 2.0)
        if r.random() < 0.4:  # a hat
            self.put("tube", x, y + tall * 0.95, z, tall * 0.30, tall * 0.03, tall * 0.30, COAT, 0, seed)
            self.put("tube", x, y + tall * 0.96, z, tall * 0.17, tall * 0.13, tall * 0.17, COAT, 0, seed)

    def people(self):
        r = self.rng
        self.group += 1
        for x in np.concatenate([r.uniform(-170, 170, 46), r.normal(-40, 9, 12), r.normal(62, 7, 9)]):
            self.person(x, 93.7, 545 + 0.00025 * x * x - 3.6, r.uniform(2.4, 3.0))  # drawn larger than life, or nobody sees them
        for a in r.uniform(np.pi, 2 * np.pi, 26):
            self.person(TOWER[0] + np.cos(a) * 30.5, 33.6, TOWER[1] + np.sin(a) * 30.5, r.uniform(2.0, 2.5))
        for _ in range(900):
            z, side = r.uniform(70, 330), r.choice((-1, 1))
            x = float(river(z)) + side * r.uniform(98, 150)
            y = float(ground(x, z))
            if y > 40 and abs(float(ground(x + 2, z)) - y) < 1.2:
                self.person(x, y - 0.2, z, r.uniform(1.8, 2.2))

    def slopes(self):
        """The rock between the two cities is lived on: houses on stilts, stairs, pipes and washing."""
        r = self.rng
        for side in (-1, 1):
            lines = []
            for z in np.arange(64, 292, 10.5):
                for t in np.arange(0.02, 1.12, 0.17):
                    b = z + r.uniform(-3, 3)
                    x = float(river(b)) + side * (45 + 9 * np.sin(b / 90) + 42 + 27 * t + r.uniform(-2, 2))
                    y = float(ground(x, b))
                    if not 13 < y < 57 or r.random() < 0.20:
                        continue
                    self.group += 1
                    w, d, h, turn, tone = r.uniform(6, 10), r.uniform(6, 9), r.uniform(4.5, 9.5), -side * r.uniform(0.15, 0.6), r.random()
                    stone = r.random() < 0.45
                    self.put("box", x, y - 11, b, w, h + 11, d, STONE if stone else SHACK, turn, tone * 0.5)
                    self.put("box", x, y + h * 0.48, b, w + 1.6, 0.35, d + 1.8, WOOD, turn)
                    self.put(("gable", "hip", "gable")[r.integers(3)], x, y + h, b, w + 1.4, r.uniform(2.4, 4.6), d + 1.6, ROOF, turn, self.tile(x, b))
                    for k in (-1, 1):
                        self.put("tube", x + k * w * 0.42, y - 12, b - d * 0.62, 0.5, 12.2 + h * 0.48, 0.5, WOOD, 0)
                    if r.random() < 0.55:
                        self.put("tube", x + w * 0.3, y + h, b, 0.9, r.uniform(4, 7), 0.9, METAL, 0)
                    if r.random() < 0.5:
                        self.put("ball", x - side * w * 0.6, y + h * 0.42, b - d * 0.7, 0.9, 1.2, 0.9, LAMP, 0, r.uniform(0, 0.33))
                    if r.random() < 0.35:
                        self.person(x, y + h * 0.48 + 0.3, b - d * 0.66, 1.9)
                    lines.append((x, y + h * 0.8, b - d * 0.5))
            for (x, y, z), (u, v, s) in zip(lines, lines[3:]):  # washing from house to house
                if not 7 < np.hypot(x - u, z - s) < 30 or r.random() < 0.45:
                    continue
                turn = np.arctan2(-(s - z), u - x)
                long_ = np.hypot(u - x, s - z)
                for k in np.arange(1.2, long_ - 1, 1.7):
                    f = k / long_
                    a, c, e = x + (u - x) * f, y + (v - y) * f - 2.4 * f * (1 - f) * 2, z + (s - z) * f
                    self.put("box", a, c, e, 1.75, 0.10, 0.10, METAL, turn)
                    if r.random() < 0.7:
                        q = r.uniform(1.0, 2.1)
                        self.put("box", a, c - q, e, r.uniform(0.8, 1.35), q, 0.08, CLOTH, turn + r.uniform(-0.2, 0.2))
            for z0 in (92, 128, 172, 226):  # stairs up the rock
                self.group += 1
                for k in np.linspace(0, 1, 46):
                    b = z0 + 20 * k + 5 * np.sin(k * 9)
                    x = float(river(b)) + side * (45 + 9 * np.sin(b / 90) + 38 + 27 * k)
                    y = float(ground(x, b))
                    self.put("box", x, y - 2, b, 3.4, 2.7, 1.9, STONE, 0.2 * side, 0.8, 1)
                    if k * 45 % 5 < 0.5:
                        self.put("box", x - side * 1.7, y + 0.6, b, 0.22, 1.7, 0.22, COPPER, 0)
            for z0 in (80, 112, 150, 204, 250):  # pipes down to the lantern town
                self.group += 1
                x = float(river(z0)) + side * (45 + 9 * np.sin(z0 / 90) + 41)
                foot = float(ground(x, z0))
                top = foot + r.uniform(9, 16)
                for o in (0, 2.2):
                    self.put("tube", x + side * 2, foot - 3, z0 - 4 + o, 0.9, top - foot + 3 + o, 0.9, COPPER, 0, 0.3)
                    for y in np.arange(foot + 4, top, 8.0):
                        self.put("tube", x + side * 2, y, z0 - 4 + o, 1.4, 0.6, 1.4, COPPER, 0, 0.6)

    def airships(self, narrow=1.0):
        for x, y, z, s, turn, tile in ((-176, 214, 600, 58, 0.25, 0.5), (182, 196, 660, 46, -0.35, 0.2), (-92, 186, 980, 44, 0.1, 0.7)):
            self.group += 1
            x *= narrow
            c, q = np.cos(turn), np.sin(turn)
            self.put("hull", x, y, z, s, s * 0.34, s * 0.34, HULL, turn, tile)
            self.put("box", x, y - s * 0.075, z, s * 0.26, s * 0.065, s * 0.075, SHACK, turn, 0.4)
            self.put("box", x, y - s * 0.012, z, s * 0.34, s * 0.014, s * 0.09, COPPER, turn, 0.3)
            for up, across in ((0.42, 0.03), (0.03, 0.42)):  # fins
                self.put("box", x - c * s * 0.43, y + s * (0.17 - up / 2), z + q * s * 0.43, s * 0.15, s * up, s * across, COPPER, turn, 0.2)

    def build(self, narrow=1.0):
        self.put("box", 0, -1, 700, 900, 1, 1500, WATER)
        self.tower()
        self.viaduct()
        self.town()
        for x, z, h, w, style in ((-150, 610, 95, 22, 0), (-262, 700, 88, 27, 1), (150, 640, 78, 21, 3),
                                  (232, 720, 118, 20, 2), (-88, 900, 78, 22, 3), (96, 930, 92, 20, 0),
                                  (-420, 860, 120, 24, 2), (395, 840, 92, 28, 1), (-560, 900, 90, 22, 0),
                                  (560, 980, 128, 23, 0), (-190, 1080, 90, 26, 1), (250, 1120, 90, 22, 3)):
            self.spire(x, z, h, w, style)
        self.lanterns()
        self.boats()
        self.slopes()
        self.people()
        self.airships(narrow)
        return {k: np.array(v, np.float32) for k, v in self.parts.items() if v}


def land():
    """The ground as triangles, finer near the gorge."""
    x = np.concatenate([np.arange(-1500, -260, 22.0), np.arange(-260, 260, 2.6), np.arange(260, 1501, 22.0)])
    z = np.concatenate([np.arange(20, 760, 3.2), np.arange(760, 1900, 11.0)])
    xx, zz = np.meshgrid(x, z)
    return smooth(np.stack([xx, ground(xx, zz), zz], 2)).astype(np.float32)
