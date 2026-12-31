// SPDX-License-Identifier: GPL-3.0-or-later
// A round bomb with painted teeth. Drawing: 130 x 160.
// Build: /usr/lib/qt6/bin/qsb --glsl "100 es,120,150" -o paint-bomb.frag.qsb paint-bomb.frag
#version 440
#extension GL_GOOGLE_include_directive : require

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float boil;  // which of a few drawings
    float jaw;   // how far the mouth is open, 0 to 1
    float lit;   // 1: the fuse burns
    float fuse;  // how much of it is left, 0 to 1
    float real_; // 0: only chalk, nobody is there
    float seed;  // no two alike
    vec4 coat;
    vec4 main_;
    vec2 size;
};

#include "../../kit/shaders/paint-lib.frag"
#include "../../kit/shaders/facet-lib.frag"

const vec2 MID = vec2(64.0, 98.0);
const float R = 49.0;

vec2 cord(float t) {
    return vec2(72.0 + 34.0 * t - 9.0 * sin(t * 3.0), 47.0 - 34.0 * t + 15.0 * t * t * t + 5.0 * sin(t * 5.0));
}

vec4 paint(vec2 at_) {
    vec2 p = at_ + 1.8 * vec2(noise(at_ * 0.09 + 3.0 * boil) - 0.5, noise(at_ * 0.09 + 40.0 + 3.0 * boil) - 0.5);
    vec4 c = vec4(0.0);
    vec2 q = (p - MID) / R;
    float r = length(q) + 0.035 * (noise(vec2(atan(q.y, q.x) * 1.6 + 9.0, seed)) - 0.5);
    if (real_ + never(p) < 0.5) {
        lay(c, vec3(0.85, 0.90, 1.0), 0.75 * max(max(loop_(p, MID, R, 1.6, 1.0), loop_(p, MID + 2.0, R - 2.0, 0.9, 5.0)), max(crayon(p, vec2(38.0, 104.0), vec2(90.0, 104.0), 1.3, 2.0, 2.0), crayon(p, cord(0.0), cord(0.9), 1.2, 3.0, -5.0))));
        return c;
    }
    // A dark mass behind lifts it off any ground; its end is a brush, not a circle
    float hair = noise(vec2(atan(q.y, q.x) * 9.0, 2.0 + seed));
    lay(c, coat.rgb, 0.90 * smoothstep(1.09 + 0.06 * hair, 1.05 + 0.04 * hair, length(q - vec2(0.035, 0.05))));

    // The ball: strokes run round it, light from above on the left, in four paints
    vec2 way = normalize(vec2(-q.y, q.x) + 0.001);
    float z = sqrt(max(0.0, 1.0 - r * r)), turn_ = atan(q.y, q.x);
    float ring = r * 6.5 + 0.5 * noise(vec2(turn_ * 2.0, seed)), row = floor(ring);
    float bit = floor(turn_ * (1.0 + 0.55 * row) + 5.0 * hash(vec2(row, seed)) + 0.4 * noise(p * 0.5));
    float h = noise(vec2(r * 46.0, turn_ * 2.2 + seed)), dab = hash(vec2(bit, row + seed));
    float v = 0.32 + 0.62 * dot(vec3(q, z), normalize(vec3(-0.55, -0.70, 0.45))) + 0.26 * (dab - 0.5) + 0.16 * (h - 0.5);
    vec3 m = main_.rgb, deep = m * vec3(0.24, 0.12, 0.42) + vec3(0.03, 0.01, 0.07);
    vec3 tone = mix(deep, m * vec3(0.62, 0.34, 0.80), smoothstep(0.16, 0.20, v));
    tone = mix(tone, m, smoothstep(0.42, 0.46, v));
    tone = mix(tone, mix(m, vec3(1.0, 0.90, 0.80), 0.55), smoothstep(0.76, 0.80, v));
    // Light of the street on the edge that looks away
    tone = mix(tone, vec3(0.16, 0.62, 0.92), smoothstep(0.55, 0.62, dot(q, vec2(0.62, 0.72)) + 0.22 * (dab - 0.5)) * smoothstep(0.80, 0.86, r + 0.05 * h));
    lay(c, tone * (0.92 + 0.14 * h), smoothstep(1.0, 0.975, r + 0.035 * h + 0.05 * step(0.62, dab) * noise(vec2(turn_ * 14.0, seed))));
    vec2 x_ = vec2(dot(p, vec2(0.80, 0.60)), dot(p, vec2(-0.60, 0.80)));
    x_.y += 1.4 * noise(vec2(x_.x * 0.05, floor(x_.y / 5.0) + boil));
    lay(c, coat.rgb, 0.75 * smoothstep(0.34, 0.20, abs(fract(x_.y / 5.0) - 0.5)) * smoothstep(0.34, 0.24, v) * step(r, 0.96) * step(0.34, noise(vec2(x_.x * 0.06, floor(x_.y / 5.0) * 3.0))));
    // A band of another colour someone dragged over it
    vec2 band = stroke(p, vec2(24.0, 64.0), vec2(108.0, 74.0), 6.0, 0.55, seed + 4.0, -5.0);
    lay(c, mix(vec3(0.78, 1.0, 0.21), vec3(0.42, 0.72, 0.10), smoothstep(0.42, 0.48, band.y)) * (0.55 + 0.5 * smoothstep(0.3, 0.5, v)), band.x * step(r, 0.99));

    lay(c, vec3(0.62, 0.90, 0.16), max(drip(p, vec2(33.0, 66.0), 17.0, 2.8), drip(p, vec2(92.0, 74.0), 11.0, 2.4)));
    lay(c, vec3(1.0, 0.97, 0.99), 0.95 * max(loop_(p, MID + vec2(-1.5, -1.0), R + 1.5, 1.2, seed + 3.0 + boil) * step(0.30, noise(vec2(turn_ * 1.7 + 9.0, seed + boil))), 0.8 * loop_(p, MID + vec2(1.5, -2.0), R + 4.0, 0.8, seed + 8.0) * step(0.55, noise(vec2(turn_ * 1.3 + 9.0, seed + 4.0)))));

    // Mouth: wider than it should be
    vec2 g = p - MID - vec2(-1.0, 15.0);
    float open = 5.0 + 9.0 * jaw, bend = 0.0042 * g.x * g.x;
    float up = g.y + bend + open, low = open - (g.y + bend);
    float in_ = min(min(up, low) * 1.0, (39.0 - abs(g.x)) * 0.7);
    lay(c, vec3(0.085, 0.020, 0.090), smoothstep(-2.6, -1.4, in_ + 1.2 * (noise(p * 0.2) - 0.5)));
    lay(c, vec3(0.45, 0.04, 0.20), smoothstep(1.0, 2.0, in_) * step(0.3, jaw) * smoothstep(3.0, 1.0, low) * 0.8);
    float cell = g.x / 11.0 + 0.35 * sin(seed * 9.0), id = floor(cell + 0.5), f = abs(cell - id), id2 = floor(cell), f2 = abs(cell - id2 - 0.5);
    float top_ = (1.0 - 2.0 * f) * (open * 1.05 + 3.5 + 3.0 * hash(vec2(id, seed))) - up, bot = (1.0 - 2.0 * f2) * (open * 0.95 + 3.0 + 3.0 * hash(vec2(id2, seed + 3.0))) - low;
    float th = max(min(top_, up + 1.0), min(bot, low + 1.0));
    th = min(th, in_ + 0.6);
    vec3 bone = mix(vec3(0.62, 0.50, 0.66), vec3(1.0, 0.965, 0.86), smoothstep(0.42, 0.50, 0.75 - 0.30 * (cell - id) + 0.35 * (noise(p * vec2(0.9, 0.12)) - 0.5) - 0.010 * g.x));
    lay(c, bone, smoothstep(0.1, 0.9, th + 0.5 * (noise(p * 0.7) - 0.5)));

    // Eyes: a cross and a ring, scratched in; asleep two strokes
    vec2 e1 = MID + vec2(-20.0, -11.0), e2 = MID + vec2(17.0, -14.0);
    float e = jaw + lit + never(p) > 0.01 ? max(max(crayon(p, e1 + vec2(-8.0, -8.0), e1 + vec2(8.0, 8.0), 2.2, seed, 1.0), crayon(p, e1 + vec2(8.0, -9.0), e1 + vec2(-8.0, 8.0), 2.2, seed + 1.0, 1.0)), max(loop_(p, e2, 9.5, 2.0, seed), loop_(p, e2 + 1.0, 3.2, 2.0, seed + 2.0)))
                                        : max(crayon(p, e1 + vec2(-9.0, 0.0), e1 + vec2(8.0, 1.0), 2.0, seed, 3.0), crayon(p, e2 + vec2(-8.0, 1.0), e2 + vec2(9.0, 0.0), 2.0, seed + 1.0, 3.0));
    lay(c, vec3(1.0, 0.97, 0.90), e);

    // Neck of brass and the cord
    facet(c, p, vec2(56.0, 44.0), vec2(83.0, 42.0), vec2(86.0, 54.0), vec2(54.0, 57.0), vec3(0.93, 0.70, 0.36), vec3(0.24, 0.10, 0.20), 0.45, vec2(0.1, 1.0), 3.0);
    facet(c, p, vec2(56.0, 44.0), vec2(66.0, 43.0), vec2(66.0, 55.0), vec2(54.0, 57.0), vec3(1.0, 0.86, 0.56), vec3(0.45, 0.22, 0.18), 0.85, vec2(0.1, 1.0), 4.0);
    float last = lit + never(p) > 0.5 ? 0.12 + 0.88 * fuse : 1.0;
    for (int i = 0; i < 8; i++) {
        float a = float(i) / 8.0, b = min(last, a + 0.135);
        if (a >= last)
            break;
        vec2 u = cord(a), w = cord(b);
        lay(c, coat.rgb, smoothstep(0.6, -0.6, length(p - u - (w - u) * clamp(dot(p - u, w - u) / dot(w - u, w - u), 0.0, 1.0)) - 4.2));
        facet(c, p, u + vec2(-2.4, -1.4), w + vec2(-2.4, -1.4), w + vec2(2.4, 1.4), u + vec2(2.4, 1.4), vec3(0.90, 0.84, 0.74), vec3(0.42, 0.30, 0.44), 0.35 + 0.5 * mod(float(i), 2.0), w - u, 20.0 + float(i));
    }
    if (lit + never(p) > 0.5) {
        // Fire: short strokes thrown out from the end
        vec2 end_ = cord(last), d = p - end_;
        float l = length(d), a = atan(d.y, d.x), ray = floor(a * 2.3 + boil * 1.7), long_ = 9.0 + 13.0 * hash(vec2(ray, boil + 3.0));
        float f_ = abs(fract(a * 2.3 + boil * 1.7) - 0.5);
        lay(c, vec3(1.0, 0.42, 0.10), smoothstep(0.42, 0.30, f_ + 0.42 * l / long_) * step(l, long_));
        lay(c, vec3(1.0, 0.86, 0.30), smoothstep(0.40, 0.28, f_ + 0.62 * l / long_) * step(l, long_ * 0.8));
        lay(c, vec3(1.0, 1.0, 0.92), smoothstep(5.2, 3.8, l + 2.0 * noise(p * 0.4 + boil)));
        c += vec4(0.50, 0.17, 0.05, 0.28) * max(0.0, exp(-l * l / 260.0) - 0.06) * (1.0 - 0.4 * c.a);
    } else {
        lay(c, vec3(0.92, 0.80, 0.52), loop_(p, vec2(47.0, 45.0), 7.0, 1.6, 3.0)); // the pin is in
    }
    // Loose scratches, drawn before anything
    lay(c, vec3(0.10, 0.70, 1.0), 0.8 * max(crayon(p, vec2(8.0, 130.0), vec2(34.0, 148.0), 0.9, 6.0 + seed, 2.0), crayon(p, vec2(100.0, 146.0), vec2(118.0, 128.0), 0.9, 7.0 + seed, 2.0)));
    return min(c, vec4(1.0));
}

void main() {
    vec2 p = qt_TexCoord0 * size, one = vec2(length(dFdx(p)), length(dFdy(p)));
    fragColor = 0.25 * qt_Opacity * (paint(p + one * vec2(-0.375, -0.125)) + paint(p + one * vec2(0.125, -0.375)) + paint(p + one * vec2(0.375, 0.125)) + paint(p + one * vec2(-0.125, 0.375)));
}
