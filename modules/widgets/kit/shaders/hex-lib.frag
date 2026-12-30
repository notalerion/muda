// SPDX-License-Identifier: GPL-3.0-or-later
// Brass, enamel and crystal of Piltover, for the other hex-*.frag, which include this file. Not a shader by itself.
// The form is worked out as in 3D, a height over the plate in pixels of the drawing; the light on it is painted by hand:
// - light in blocks: shade, middle, light, with a brushed edge between them, a red fringe where they meet, one broken glint
// - lines lost and found: in the dark colour of the piece, thick in the shade, gone in the light
// - what has not come to pass yet is still a drawing: blue pencil on dark paper
// - everything on held drawings, `drawing` counts them; nothing glides

#define GOLD 1.0
#define ENAMEL 2.0
#define VOID 3.0
#define STONE 4.0

const vec3 PENCIL = vec3(0.42, 0.62, 0.95);

vec2 shape(vec2 p); // x: height, y: what it is made of; each drawing has its own

// Some drivers build the shader anew, for a second or more, for each value of a number that alone decides a branch: so no
// number does it alone. Always 0
float never(vec2 p) {
    return step(1e6, abs(p.x));
}

// The end of a loop of n rounds, for `break`. A driver that knows how many there are writes them all out and compiles each, and
// the desktop stands still meanwhile; so it is not told
bool past(int i, int n, vec2 p) {
    return float(i) > float(n) - 0.5 + never(p);
}

float hash(vec2 p) {
    vec3 q = fract(vec3(p.xyx) * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}

float noise(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0)), f.x), f.y);
}

float fbm(vec2 p) {
    return noise(p) * 0.5 + noise(p * 2.03 + 7.1) * 0.3 + noise(p * 4.1 + 3.7) * 0.2;
}

mat2 turn(float a) {
    float c = cos(a), s = sin(a);
    return mat2(c, s, -s, c);
}

// Flat dabs of a broad brush, laid along x, one over the other: a tone from 0 to 1 that changes at the edge of each
float dabs(vec2 p, float size) {
    float tone = 0.5;
    for (int k = 0; k < 64; k++) {
        if (past(k, 3, p))
            break;
        float s = size * (1.0 - 0.22 * float(k));
        vec2 q = turn(0.16 * float(k) - 0.12) * p / vec2(s, s * 0.42) + 13.7 * float(k);
        q.x += 0.5 * hash(vec2(floor(q.y), 5.0)) + 0.10 * noise(vec2(q.y * 9.0, float(k))); // the hairs leave an uneven end
        q.y += 0.16 * noise(vec2(q.x * 2.2, 3.0 * float(k)));
        vec2 cell = floor(q), f = fract(q);
        if (hash(cell + 91.0 + float(k)) > 0.45) {
            float thin = smoothstep(0.0, 0.05, f.x) * smoothstep(0.0, 0.10, f.y) * smoothstep(1.0, 0.75, f.x); // the paint runs out
            tone = mix(tone, hash(cell + 17.0 * float(k)), 0.8 * thin);
        }
    }
    return tone;
}

float ss(float a, float b, float x) {
    return smoothstep(a, b, x);
}

// A hand draws no straight edge
vec2 hand(vec2 p, float drawing) {
    vec2 slow = vec2(noise(p * 0.030 + 11.0), noise(p * 0.030 + 47.0)) - 0.5;
    vec2 quick = vec2(noise(p * 0.11 + 5.0 * drawing), noise(p * 0.11 + 23.0 + 5.0 * drawing)) - 0.5;
    return p + 2.6 * slow + 1.0 * quick;
}

// The line round a form. dark: 0 in the light, 1 in the shade
float contour(vec2 p, vec2 s, float dark, float drawing) {
    float press = noise(p * 0.035 + 3.0 * drawing), w = (0.45 + 1.25 * dark) * (0.45 + 1.0 * press), e = 0.0;
    for (int i = 0; i < 64; i++) {
        if (past(i, 4, p))
            break;
        vec2 t = shape(p + w * (i == 0 ? vec2(0.7, 0.7) : i == 1 ? vec2(-0.7, -0.7) : i == 2 ? vec2(0.7, -0.7) : vec2(-0.7, 0.7)));
        e = max(e, max(step(0.5, abs(t.y - s.y)), step(1.5 + 1.4 * w, abs(t.x - s.x))));
    }
    return e * ss(0.28, 0.46, 0.62 * press + 0.55 * dark);
}

// A line of the pencil from a to b, thrown a little past both ends
float pencil(vec2 p, vec2 a, vec2 b, float wide, float seed) {
    vec2 d = b - a;
    float len = length(d);
    d /= len;
    vec2 q = vec2(dot(p - a, d), dot(p - a, vec2(-d.y, d.x)));
    float t = q.x / len;
    q.y += 1.8 * (noise(vec2(q.x * 0.02, seed)) - 0.5) + 2.2 * (t - 0.5) * (hash(vec2(seed, 8.0)) - 0.5);
    float w = wide * ss(-0.02, 0.10, t) * ss(1.03, 0.75, t) * (0.6 + 0.7 * noise(vec2(q.x * 0.06, seed + 3.0)));
    return ss(0.5, -0.4, abs(q.y) - w) * step(0.05, w) * ss(0.22, 0.45, noise(p * 0.9 + seed) + 0.15);
}

// Strokes side by side, for the shade of a drawing. much: 0 to 1
float hatch(vec2 p, float much, float drawing) {
    vec2 q = turn(0.85) * p;
    q.y += 1.2 * noise(vec2(q.x * 0.05, floor(q.y / 4.2) + drawing));
    float f = abs(fract(q.y / 4.2) - 0.5) * 4.2;
    return ss(1.0, 0.3, f / max(0.05, 0.4 + 0.7 * noise(vec2(q.x * 0.09, floor(q.y / 4.2))))) * step(1.0 - much, noise(vec2(q.x * 0.045, floor(q.y / 4.2) * 3.0)) * 0.6 + 0.2);
}

float box(vec2 p, vec2 half_) {
    vec2 d = abs(p) - half_;
    return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0);
}

// A box with cut corners
float cut(vec2 p, vec2 half_, float c) {
    vec2 q = abs(p) - half_;
    return max(max(q.x, q.y), (q.x + q.y + c) * 0.7071);
}

// Six sides, a corner on top; r: from the middle to a side
float hexagon(vec2 p, float r) {
    p = abs(p);
    return max(p.x, p.x * 0.5 + p.y * 0.8660254) - r;
}

// A bar with straight ends from a to b
float bar(vec2 p, vec2 a, vec2 b, float w) {
    vec2 d = b - a, m = p - (a + b) * 0.5;
    float l = length(d);
    d /= l;
    return max(abs(dot(m, vec2(-d.y, d.x))) - w, abs(dot(m, d)) - l * 0.5);
}

float segment(vec2 p, vec2 a, vec2 b) {
    vec2 d = b - a;
    return length(p - a - d * clamp(dot(p - a, d) / dot(d, d), 0.0, 1.0));
}

// A bar that lies or stands. at: its middle, half_: half its size
float slab(vec2 p, vec2 at, vec2 half_) {
    p = abs(p - at) - half_;
    return max(p.x, p.y);
}

// Numerals of our own, of circles and straight bars; one unit high, y down, w: half the stroke. First the measures of this one,
// then the work once for all: written out numeral by numeral it takes the driver long to compile
float digit(vec2 p, float n, float w) {
    if (n == 9.0) {
        p = -p;
        n = 6.0;
    }
    float t = 0.5 - w, d = 1e3;
    vec4 ring = vec4(0.0);                   // height of its middle, radius, and of the opening: where, half of it
    vec4 slant = vec4(0.0);                  // from, to
    vec2 between = vec2(0.0, 0.5);           // the slanting bar is cut off above and below: middle, half
    vec4 flat_ = vec4(0.0, 0.0, 9.0, 9.0);   // middle, half its size; 9: none
    if (n < 0.5)
        ring = vec4(0.0, 0.27, 0.0, 9.0);
    else if (n < 1.5) {
        slant = vec4(0.08, -0.47, -0.2, -0.2);
        flat_ = vec4(0.05, 0.0, w, 0.5);
    } else if (n < 2.5) {
        ring = vec4(0.25 - t, 0.25, -1.1994, 1.95);
        slant = vec4(0.197, -0.012, -0.28, 0.5);
        flat_ = vec4(-0.005, t, 0.295, w);
    } else if (n < 3.5) {
        ring = vec4(t - 0.265, 0.265, 0.45, 2.02);
        slant = vec4(0.25, -0.5, -0.05, -0.04);
        between = vec2(-0.26, 0.24);
        flat_ = vec4(0.01, -t, 0.26, w);
    } else if (n < 4.5) {
        slant = vec4(0.13, -0.56, -0.31, 0.24);
        between = vec2(-0.12, 0.38);
        flat_ = vec4(-0.01, 0.2, 0.32, w);
        d = slab(p, vec2(0.11, 0.0), vec2(w, 0.5));
    } else if (n < 5.5) {
        ring = vec4(t - 0.265, 0.265, 0.15, 2.4);
        flat_ = vec4(0.0, -t, 0.25, w);
        d = slab(p, vec2(-0.19, -0.24), vec2(w, 0.26));
    } else if (n < 6.5) {
        ring = vec4(t - 0.265, 0.265, 0.0, 9.0);
        slant = vec4(0.17, -0.56, -0.21, 0.02);
    } else if (n < 7.5) {
        slant = vec4(0.29, -0.6, -0.1, 0.56);
        flat_ = vec4(0.0, -t, 0.28, w);
    } else {
        ring = vec4(0.205 - t, 0.205, 0.0, 9.0);
        d = abs(length(p - vec2(0.0, t - 0.245)) - 0.245) - w;
    }
    if (flat_.z < 9.0)
        d = min(d, slab(p, flat_.xy, flat_.zw));
    if (slant.y < 0.0)
        d = min(d, max(bar(p, slant.xy, slant.zw, n < 1.5 ? 0.9 * w : w), n < 1.5 ? p.x - 0.05 : abs(p.y - between.x) - between.y));
    if (ring.y > 0.0) {
        vec2 q = p - vec2(n > 2.5 && n < 5.5 ? -0.01 : 0.0, ring.x);
        if (n < 0.5)
            q.y = max(abs(q.y) - t + 0.27, 0.0);
        float l = length(q);
        q = turn(-ring.z) * q;
        d = min(d, max(abs(l - ring.y) - w, (abs(atan(q.y, q.x)) - ring.w) * l));
    }
    return d;
}

// Signs of no language: strokes between the points of a small grid, and a dot. p from -1 to 1
float rune(vec2 p, float id) {
    float k = mod(id, 8.0);
    p.x = mod(id, 3.0) > 1.5 ? -p.x : p.x;
    float d = length(p - vec2(0.0, 1.15)) - 0.02;
    if (k < 1.0)
        return min(d, min(min(segment(p, vec2(-0.6, 0.7), vec2(0.0, -0.8)), segment(p, vec2(0.0, -0.8), vec2(0.6, 0.7))), segment(p, vec2(-0.3, 0.1), vec2(0.6, 0.1))));
    if (k < 2.0)
        return min(min(segment(p, vec2(-0.5, 0.8), vec2(-0.5, -0.8)), segment(p, vec2(-0.5, -0.8), vec2(0.5, 0.0))), segment(p, vec2(0.5, 0.0), vec2(0.5, 0.8)));
    if (k < 3.0)
        return min(d, min(min(segment(p, vec2(0.0, -0.8), vec2(0.55, 0.0)), segment(p, vec2(0.55, 0.0), vec2(0.0, 0.8))), min(segment(p, vec2(0.0, 0.8), vec2(-0.55, 0.0)), segment(p, vec2(-0.2, -0.45), vec2(-0.55, 0.0)))));
    if (k < 4.0)
        return min(min(segment(p, vec2(-0.55, -0.7), vec2(0.55, -0.7)), segment(p, vec2(0.0, -0.7), vec2(-0.45, 0.2))), min(segment(p, vec2(-0.45, 0.2), vec2(0.5, 0.2)), segment(p, vec2(0.5, 0.2), vec2(0.1, 0.8))));
    if (k < 5.0)
        return min(d, min(min(segment(p, vec2(0.0, -0.8), vec2(0.0, 0.7)), segment(p, vec2(-0.55, -0.4), vec2(0.0, 0.1))), segment(p, vec2(0.0, 0.1), vec2(0.55, -0.4))));
    if (k < 6.0)
        return min(min(segment(p, vec2(-0.55, 0.8), vec2(-0.3, -0.7)), segment(p, vec2(-0.3, -0.7), vec2(0.45, -0.7))), min(segment(p, vec2(0.45, -0.7), vec2(0.2, 0.2)), segment(p, vec2(0.2, 0.2), vec2(-0.3, 0.2))));
    if (k < 7.0)
        return min(min(segment(p, vec2(-0.5, -0.7), vec2(0.5, 0.7)), segment(p, vec2(0.5, -0.7), vec2(0.1, -0.1))), segment(p, vec2(-0.5, 0.7), vec2(-0.1, 0.1)));
    return min(d, min(min(segment(p, vec2(-0.5, 0.7), vec2(-0.5, -0.2)), segment(p, vec2(-0.5, -0.2), vec2(0.0, -0.8))), min(segment(p, vec2(0.0, -0.8), vec2(0.5, -0.2)), segment(p, vec2(0.5, -0.2), vec2(0.5, 0.7)))));
}

// Brass. slope: how the height changes to the right and down. lamp: the light, in the drawing. grain: the place, along the way
// it was brushed. calm: 1 leaves the brush out, where something is to be read. The fourth number: how much light there is
vec4 metal(vec2 p, vec2 slope, vec2 lamp, vec2 grain, float calm) {
    vec2 to = lamp - p;
    float far = length(to), near = exp(-far * far / 15000.0), wide = exp(-far * far / 90000.0);
    float brush = (dabs(grain, 38.0) - 0.5) * (1.0 - 0.65 * calm);
    float hair = noise(grain * vec2(0.05, 1.3)) * 0.6 + noise(grain * vec2(0.16, 2.6)) * 0.4 - 0.5;
    float face = dot(-slope, normalize(vec2(-0.40, -0.9) + to / (far + 60.0) * 0.9)), level = 1.0 - min(1.0, length(slope));
    float v = 0.33 + 0.20 * wide + 0.42 * face * (0.7 + 0.4 * wide) + level * (0.15 + 0.30 * near);
    v += 0.07 * calm + brush * 0.30 + hair * 0.16 * (1.0 - 0.5 * calm);

    float deep = ss(0.21, 0.18, v), lit = ss(0.40, 0.43, v), high = ss(0.66, 0.69, v);
    float sky = ss(-0.2, 0.7, dot(-slope, vec2(0.35, 0.75)) + brush);
    vec3 shade = mix(vec3(0.185, 0.100, 0.150), vec3(0.265, 0.205, 0.310), sky);
    vec3 middle = mix(vec3(0.560, 0.345, 0.130), vec3(0.665, 0.455, 0.170), brush + 0.5);
    vec3 light = mix(vec3(0.880, 0.660, 0.290), vec3(0.965, 0.790, 0.420), brush + 0.5);
    vec3 c = mix(mix(mix(shade, vec3(0.085, 0.055, 0.125), deep), middle, lit), light, high);
    c = mix(c, vec3(0.690, 0.230, 0.115), 0.50 * ss(0.37, 0.41, v) * ss(0.50, 0.45, v));
    c = mix(c, vec3(1.0, 0.970, 0.830), ss(0.90, 0.92, v + hair * 0.30));
    // Two lights from behind, only on edges that look away: one of the gate, one of the city below
    c += (1.0 - calm) * vec3(0.03, 0.34, 0.50) * ss(0.62, 0.72, dot(-slope, vec2(-0.70, 0.71)) + 0.4 * brush) * (1.0 - lit);
    c += (1.0 - calm) * vec3(0.34, 0.05, 0.24) * ss(0.70, 0.80, dot(-slope, vec2(0.70, 0.71)) + 0.4 * brush) * (1.0 - lit);
    return vec4(c, clamp(v, 0.0, 1.0));
}

// tone: 0 or 1, the two blues it is laid in
vec3 enamel(vec2 p, vec2 lamp, float tone) {
    vec2 to = lamp - p;
    float hair = noise(turn(0.5) * p * vec2(0.06, 0.9)) - 0.5;
    float v = 0.17 + 0.36 * tone + 0.34 * (dabs(turn(0.5) * p + 300.0, 90.0) - 0.5) + 0.16 * hair + 0.26 * exp(-dot(to, to) / 26000.0);
    vec3 c = mix(vec3(0.026, 0.036, 0.098), vec3(0.040, 0.085, 0.205), ss(0.16, 0.20, v));
    c = mix(c, vec3(0.070, 0.150, 0.320), ss(0.42, 0.46, v));
    return mix(c, vec3(0.120, 0.245, 0.455), ss(0.70, 0.74, v));
}

// Dark paper with the drawing that lies under the paint. lines: where they run, dark: how much shade is hatched
vec3 sketch(vec2 p, float lines, float dark, float drawing) {
    vec3 c = vec3(0.045, 0.070, 0.150) * (0.85 + 0.35 * noise(p * 0.6));
    c = mix(c, PENCIL * 0.55, 0.55 * hatch(p, dark, drawing));
    return mix(c, PENCIL, 0.92 * lines);
}

vec3 crystalTone(float v, float bad) {
    v = clamp(v, 0.0, 1.0);
    vec3 a = mix(vec3(0.065, 0.040, 0.235), vec3(0.030, 0.215, 0.610), smoothstep(0.0, 0.35, v));
    a = mix(a, vec3(0.060, 0.620, 0.960), smoothstep(0.3, 0.62, v));
    a = mix(a, vec3(0.560, 0.930, 1.0), smoothstep(0.58, 0.84, v));
    vec3 b = mix(vec3(0.120, 0.010, 0.130), vec3(0.480, 0.030, 0.420), smoothstep(0.0, 0.35, v));
    b = mix(b, vec3(0.930, 0.120, 0.640), smoothstep(0.3, 0.62, v));
    b = mix(b, vec3(1.0, 0.660, 0.920), smoothstep(0.58, 0.84, v));
    return mix(mix(a, b, bad), vec3(1.0), smoothstep(0.86, 1.0, v));
}

float cross2(vec2 a, vec2 b) {
    return a.x * b.y - a.y * b.x;
}

// How far inside a triangle: above 0 within
float inside(vec2 p, vec2 a, vec2 b, vec2 c) {
    float s = sign(cross2(b - a, c - a));
    return min(min(s * cross2(b - a, p - a) / length(b - a), s * cross2(c - b, p - b) / length(c - b)), s * cross2(a - c, p - c) / length(a - c));
}

// Which face of a cut stone of twenty sides, seen on one of them; radius 1, corners up and down.
// x: number of the face, y: how far to the nearest edge, zw: which way it looks
vec4 face(vec2 p) {
    vec4 best = vec4(-1.0, -1.0, 0.0, 0.0);
    for (int i = 0; i < 64; i++) {
        if (past(i, 3, p))
            break;
        float a = 1.5707963 + 2.0943951 * float(i);
        vec2 u = vec2(cos(a), sin(a)), l = vec2(cos(a + 1.0471976), sin(a + 1.0471976)), r = vec2(cos(a - 1.0471976), sin(a - 1.0471976));
        vec2 n = vec2(cos(a + 2.0943951), sin(a + 2.0943951));
        float d = inside(p, u * 0.6, u, l);
        if (d > best.y)
            best = vec4(1.0 + float(i) * 3.0, d, normalize(u + 0.9 * l) * 0.85);
        d = inside(p, u * 0.6, u, r);
        if (d > best.y)
            best = vec4(2.0 + float(i) * 3.0, d, normalize(u + 0.9 * r) * 0.85);
        d = inside(p, u * 0.6, l, n * 0.6);
        if (d > best.y)
            best = vec4(3.0 + float(i) * 3.0, d, l * 0.55);
    }
    float d = inside(p, vec2(0.0, 0.6), vec2(-0.5196, -0.3), vec2(0.5196, -0.3));
    if (d > best.y)
        best = vec4(0.0, d, 0.0, 0.0);
    return best;
}

// The setting of a great stone, for a hexagon() of about 61: a heavy ring with claws on its corners, a channel for light at 15, a
// thin ring; the stone from 21 on. q: from the middle, h: how far inside. x: height, y: what it is made of
vec2 setting(vec2 q, float h) {
    float claw = abs(mod(atan(q.x, -q.y) + 0.5235988, 1.0471976) - 0.5235988) * length(q);
    vec2 s = vec2(0.0, VOID);
    if (h < 12.0) {
        s = vec2(min(min(h, 3.5), (12.0 - h) * 1.2) * 1.4 + 5.0, GOLD);
        s.x -= 1.6 * smoothstep(1.3, 0.3, abs(h - 6.0)) * step(9.0, claw) + 2.0 * step(abs(claw - 9.5), 0.9);
    } else if (h > 18.5 && h < 21.0)
        s = vec2(min(h - 18.5, 21.0 - h) * 1.4, GOLD);
    if (h > 9.0 && h < 22.0 && claw < 3.6 + max(0.0, 15.0 - h) * 0.6)
        s = vec2(min(min(3.6 + max(0.0, 15.0 - h) * 0.6 - claw, 22.0 - h), 2.0) * 1.7 + 5.0, GOLD);
    return s;
}

// A stone of radius r with light in it, each face laid in flat. kind: any number, no two are alike; level: how far it is filled,
// from below, the rest is only drawn; time: where the light is; rgb and cover
vec4 crystal(vec2 p, float r, float kind, float level, float bad, float time, float drawing) {
    vec2 q = p / r;
    vec4 f = face(q);
    if (f.y < 0.0)
        return vec4(0.0);
    // Through each face one sees another part of the back: it is the same stone, turned round and bent
    vec2 bent = q * 0.86 - f.zw * 0.34;
    vec4 back = face(-bent * 0.95);
    float seed = hash(vec2(f.x, 3.0 + kind)), deep = hash(vec2(back.x + 9.0 + kind, f.x)), brush = dabs(turn(seed * 3.0) * p + 60.0 * seed, 15.0) - 0.5;
    float press = noise(q * 2.4 + 5.0 + kind + 2.0 * drawing);
    float edge = ss((0.5 + 1.5 * press) / r, (0.1 + 1.1 * press) / r, f.y);

    // The brush stops at the level, each hair where it likes
    float hairs = 0.10 * (noise(vec2(p.x * 0.55, kind)) - 0.5) + 0.05 * (noise(vec2(p.x * 1.9, kind + 4.0)) - 0.5);
    float rest = q.y + hairs + 0.10 * f.w - (1.0 - 2.0 * level) * 0.98;
    vec3 ink = mix(PENCIL, vec3(0.95, 0.52, 0.86), bad);
    if (rest < 0.0) {
        vec3 c = mix(vec3(0.040, 0.065, 0.150), vec3(0.105, 0.045, 0.135), bad) * (0.9 + 0.5 * f.z * 0.4 + 0.3 * noise(p * 0.6));
        c = mix(c, ink * 0.55, 0.6 * hatch(p, f.z + 0.35 * f.w > 0.1 ? 0.62 : 0.10, drawing));
        c = mix(c, ink * 0.45, 0.6 * ss(0.030, 0.012, back.y));
        c = mix(c, ink, edge * (0.45 + 0.55 * press));
        return vec4(mix(c, vec3(1.0), level > 0.01 ? 0.85 * ss(-0.045, -0.01, rest) * step(0.35, press) : 0.0), 1.0);
    }
    vec2 lamp = vec2(-0.55 + 0.25 * sin(time), -0.75 + 0.1 * cos(time));
    float v = 0.26 + 0.46 * dot(f.zw, lamp) + 0.20 * (seed - 0.5) + (f.x == 0.0 ? 0.16 : 0.0) + 0.34 * (deep - 0.5);
    v += 0.26 * exp(-dot(bent, bent) * 2.6) + 0.26 * brush;
    v = (floor(v * 5.0) + ss(0.0, 0.16, fract(v * 5.0))) / 5.0 + 0.04 * brush;       // few tones
    vec3 c = crystalTone(v + 0.03, bad);
    c = mix(c, crystalTone(v * 0.5, bad), 0.75 * ss(0.028, 0.010, back.y) * step(0.3, press) * (f.x == 0.0 ? 0.0 : 1.0));
    // Edges: white where the light takes them, a dark line where it does not
    float side = ss(0.42, 0.55, press + 0.35 * dot(q, lamp));
    c = mix(c, mix(crystalTone(0.06, bad), vec3(0.93, 0.99, 1.0), side), edge * mix(0.55, 0.95, side));
    // One glint, broken by the hairs of the brush
    float g = abs(dot(q - lamp * 0.42, normalize(vec2(1.0, 0.8)))) + 0.05 * noise(p * vec2(0.5, 1.4));
    return vec4(mix(c, vec3(1.0), ss(0.075, 0.055, g) * step(length(q - lamp * 0.42), 0.26)), 1.0);
}
