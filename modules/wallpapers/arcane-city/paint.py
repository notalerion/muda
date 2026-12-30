# SPDX-License-Identifier: GPL-3.0-or-later
"""Paints the city, a place of our own: set -> light -> under-painting -> strokes, broad to fine -> ink."""
import numpy as np
from gl import *

import city

FORMS = {
    # size of the canvas, twice the film; horizon, focal length and place of the eye
    "wide": dict(size=(3840, 2160), horizon=0.475, focal=1.32, eye=(2.0, 96.0, 0.0), moon=(0.335, 0.335), tall=0.0),
    "tall": dict(size=(2400, 3840), horizon=0.50, focal=0.98, eye=(5.0, 98.0, 60.0), moon=(0.135, 0.355), tall=1.0),
}
HOURS = {"night": 0.0, "dusk": 0.5, "day": 1.0, "special": 0.5}


def unit(v):
    return np.array(v, float) / np.linalg.norm(v)


def light(day):
    """Where the light comes from: the moon over the right side, the sun from the left, low at dusk."""
    if day < 0.25:
        return unit((0.62, 0.52, -0.38))
    return unit((-0.80, 0.24 + 0.26 * day, -0.42))


def camera(form):
    (w, h), f = form["size"], form["focal"]
    n, far = 8.0, 4000.0
    shift = 2 * form["horizon"] - 1  # the picture moves, not the eye: upright lines stay upright
    p = np.array([[2 * f * h / w, 0, 0, 0], [0, 2 * f, shift, 0],
                  [0, 0, (far + n) / (far - n), -2 * far * n / (far - n)], [0, 0, 1, 0]])
    t = np.eye(4)
    t[:3, 3] = [-v for v in form["eye"]]
    return p @ t


def from_sun(sun):
    side = unit(np.cross((0, 1, 0), sun))
    up = np.cross(sun, side)
    mid, r = np.array([0.0, 60.0, 560.0]), 760.0
    m = np.eye(4)
    m[0, :3], m[1, :3], m[2, :3] = side / r, up / r, -np.array(sun) / 1400
    m[:3, 3] = [-m[i, :3] @ mid for i in range(3)]
    return m


class Painter:
    def __init__(self, name):
        self.form = FORMS[name]
        self.shapes = {}
        for shape, tri in list(city.SHAPES.items()) + [("land", city.land())]:
            self.shapes[shape] = self._corners(shape, np.asarray(tri, float))
        self.parts = {k: (storage(1, v), len(v)) for k, v in city.Set().build(0.66 if self.form["tall"] else 1.0).items()}
        P = Program
        self.set, self.cast = P("set.vert", "set.frag"), P("set.vert", "shade.frag")
        self.sky, self.under, self.blur = P("full.vert", "sky.frag"), P("full.vert", "under.frag"), P("full.vert", "blur.frag")
        self.flow, self.ink = P("full.vert", "flow.frag"), P("full.vert", "ink.frag")
        self.stroke = P("stroke.vert", "stroke.frag")

    @staticmethod
    def _corners(shape, tri):
        n = np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0])
        big = np.linalg.norm(n, axis=1, keepdims=True)
        tri, n = tri[big[:, 0] > 1e-9], n[big[:, 0] > 1e-9]
        if shape in ("land", "shaft", "ribs", "petals", "sepals", "tube", "cone", "dome", "onion", "ball", "bud", "hull", "coat"):
            # Round forms: one direction for all triangles that meet in a point, except over sharp edges
            key = np.round(tri.reshape(-1, 3), 4)
            face = n / np.linalg.norm(n, axis=1, keepdims=True)
            level = np.repeat((np.abs(face[:, 1]) > 0.999) & (shape != "land"), 3)
            _, where = np.unique(np.column_stack([key, level]), axis=0, return_inverse=True)
            total = np.zeros((where.max() + 1, 3))
            np.add.at(total, where.ravel(), np.repeat(n, 3, 0))
            n = total[where.ravel()]
            n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
        else:
            n = np.repeat(n / np.linalg.norm(n, axis=1, keepdims=True), 3, 0)
        # Outside is away from the axis or up; the winding of the shapes is not to be relied on
        p = tri.reshape(-1, 3)
        if shape in ("land",):
            n *= np.sign(n[:, 1:2] + 1e-9)
        elif shape in ("petals", "sepals"):
            pass
        elif shape != "ribs":
            out = p * (1, 0, 1) if shape == "shaft" else p - np.array([0, p[:, 1].mean(), 0])
            n *= np.where((n * out).sum(1, keepdims=True) < 0, -1, 1)
        return storage(0, np.hstack([p, n])), len(p)

    def _draw(self, program, **values):
        for name, (corners, count) in self.shapes.items():
            glBindBufferBase(GL_SHADER_STORAGE_BUFFER, 0, corners)
            if name == "land":
                program.use(instanced=0, first=0, **values)
                glDrawArrays(GL_TRIANGLES, 0, count)
                glFinish()
                continue
            parts, many = self.parts[name]
            glBindBufferBase(GL_SHADER_STORAGE_BUFFER, 1, parts)
            for first in range(0, many, 4000):
                program.use(instanced=1, first=first, **values)
                glDrawArraysInstanced(GL_TRIANGLES, 0, count, min(4000, many - first))
                glFinish()

    def paint(self, day, special=0.0):
        """Two canvases, sky and city, and what the film needs to know of the city."""
        form = self.form
        w, h = form["size"]
        sun, view = light(day), camera(form)
        every = dict(day=float(day), special=float(special), sun=tuple(sun))
        see = dict(horizon=form["horizon"], tall=form["tall"])
        # 1 shadows, 2 the set
        shadow = Texture(4096, 4096, GL_DEPTH_COMPONENT32F, smooth=False)
        target = Target([], shadow)
        target.bind()
        glEnable(GL_DEPTH_TEST)
        glDepthMask(True)
        glDepthFunc(GL_LESS)
        glClear(GL_DEPTH_BUFFER_BIT)
        self._draw(self.cast, view=from_sun(sun))
        maps = [Texture(w, h, GL_RGBA16F, smooth=k in (0, 1)) for k in range(4)]
        form_ = Texture(w, h, GL_RGBA32F, smooth=False)
        colour, _, hand, glow = maps
        target = Target([colour, form_, hand, glow], Texture(w, h, GL_DEPTH_COMPONENT32F, smooth=False))
        target.bind()
        glEnable(GL_DEPTH_TEST)
        glClearColor(0, 0, 0, 0)
        glClear(GL_COLOR_BUFFER_BIT | GL_DEPTH_BUFFER_BIT)
        self._draw(self.set, view=view, sunView=from_sun(sun), sunDepth=shadow, eye=form["eye"], size=(w, h), **every)
        # 3 under-painting: sky, and the city with its air
        sky = Texture(w // 2, h // 2, GL_RGBA16F, levels=6)
        fill(Target([sky]), self.sky, 14, moon=form["moon"], **see, **every)
        sky.mips()
        bloom = self.blooms(glow, every)
        dry, base = Texture(w, h, GL_RGBA16F), Texture(w, h, GL_RGBA16F, levels=6)
        for second, to in ((0, dry), (1, base)):
            fill(Target([to]), self.under, 6, dryT=base if second == 0 else dry, colourT=colour, formT=form_, handT=hand,
                 glowT=glow, bloomA=bloom[0], bloomB=bloom[1], focal=form["focal"], eyeY=form["eye"][1], second=second,
                 **see, **every)
        base.mips()
        # 4 strokes, 5 ink
        self.last = dict(base=base, sky=sky)
        sky_done = self.strokes(sky, hand, form_, 1, every)
        city_ = self.strokes(base, hand, form_, 0, every)
        inked = Texture(w, h, GL_RGBA16F)
        fill(Target([inked]), self.ink, 4, paintT=city_, under=base, formT=form_, handT=hand, colourT=colour,
             unit=w / 3840 if w > h else 1.0, horizon=form["horizon"], **every)
        return dict(sky=sky_done, city=inked, glow=glow, form=form_, hand=hand, bloomA=bloom[0], bloomB=bloom[1])

    def blooms(self, glow, every):
        out = []
        w, h = glow.w, glow.h
        src = glow
        for cut, wide in ((4, 1.0), (16, 1.6)):
            a, b = Texture(w // cut, h // cut), Texture(w // cut, h // cut)
            for way, to in (((wide, 0), a), ((0, wide), b)):
                fill(Target([to]), self.blur, **{"from": src}, way=way, bright=1, **every)
                src = to
            out.append(b)
        return out

    def strokes(self, under, hand, form_, free, every):
        w, h = hand.w, hand.h
        flow = Texture(w, h, GL_RGBA16F, smooth=False)
        fill(Target([flow]), self.flow, 4, **{"from": under}, handT=hand, free_=free, **every)
        out = Texture(w, h, GL_RGBA16F)
        target = Target([out])
        target.bind()
        glClearColor(0, 0, 0, 0)
        glClear(GL_COLOR_BUFFER_BIT)
        # A ground of the plain colours, then the brushes: width, length, how busy a place they still fit
        plain = self.blur
        fill(target, plain, **{"from": under}, way=(0.0, 0.0), bright=0, **every)
        brushes = ([(150, 620, .030), (84, 330, .055), (46, 190, .10), (24, 100, .22), (12, 50, 9.0)] if free else
                   [(58, 210, .05), (30, 110, .10), (16, 60, .22), (9, 32, .5), (5.5, 18, 9.0)])
        glEnable(GL_BLEND)
        glBlendFuncSeparate(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA, GL_ONE, GL_ONE_MINUS_SRC_ALPHA)
        for i, (wide, long_, calm) in enumerate(brushes):
            spread = wide * (0.80 if i < 4 else 1.0)
            across, down = int(w / spread) + 1, int(h / spread) + 1
            many = across * down
            order = next(n for n in range(many, many * 2) if np.gcd(n, 2654435) == 1)
            target.bind()
            for first in range(0, order, 30000):
                self.stroke.use(under=under, flowT=flow, handT=hand, formT=form_, size=(w, h), wide=float(wide),
                                long_=float(long_), seed=float(i + 1 + 10 * free), calm=float(calm), spread=float(spread),
                                across=across, first=first, order=order, free_=free, strong=0.86 if i < 4 else 0.6, **every)
                glDrawArraysInstanced(GL_TRIANGLE_STRIP, 0, 4, min(30000, order - first))
                glFinish()
        glDisable(GL_BLEND)
        return out

    def film(self, layers, day, size, special=0.0):
        """A function that gives picture n of many as an array."""
        form = self.form
        view = camera(form)
        x, z = city.TOWER
        q = view @ np.array([x, 30 + 119, z, 1.0])
        w, h = form["size"]
        lamp = (q[0] / q[3] * 0.5 * w / h, q[1] / q[3] * 0.5 + 0.5 - form["horizon"])
        program = Program("full.vert", "film.frag")
        smaller = Program("full.vert", "small.frag")
        big = Target([Texture(w, h, GL_RGBA16F)])
        small = Target([Texture(*size, GL_RGBA8)])

        def picture(n, many):
            fill(big, program, 2, skyT=layers["sky"], cityT=layers["city"], glowT=layers["glow"], formT=layers["form"],
                 handT=layers["hand"], bloomA=layers["bloomA"], bloomB=layers["bloomB"], lamp=lamp, moon=form["moon"], eye=form["eye"], focal=form["focal"],
                 horizon=form["horizon"], tall=form["tall"], turn=n / many, drawings=many // 2, day=float(day), special=float(special),
                 sun=tuple(light(day)))
            fill(small, smaller, 2, **{"from": big.textures[0]}, grain=float(n // 2 % 4))
            return small.read()
        return picture
