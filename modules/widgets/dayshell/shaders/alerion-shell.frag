// SPDX-License-Identifier: GPL-3.0-or-later
// The scallop of a pendant: 24 ribs, one for each hour, from midnight on the left. Drawing: 300 x 260.
// Build: /usr/lib/qt6/bin/qsb --glsl "100 es,120,150" -o alerion-shell.frag.qsb alerion-shell.frag
#version 440
#extension GL_GOOGLE_include_directive : require

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float drawing;
    float now;    // the hour that runs; 24: the day is over
    float chain;  // 1: hangs on its chain
    mat4 early;   // hours 0 to 15, 0 to 1: nothing done to much done
    vec4 late;    // hours 16 to 19
    vec4 last;    // hours 20 to 23
    vec2 size;
};

#define boil drawing
const vec4 coat = vec4(0.07, 0.05, 0.12, 1.0), main_ = vec4(1.0);
#include "../../kit/shaders/paint-lib.frag"
#include "../../kit/shaders/facet-lib.frag"

const vec2 HINGE = vec2(150.0, 62.0);
const float OPEN = 1.12;

float done(float i) {
    vec4 unit = vec4(equal(vec4(mod(i, 4.0)), vec4(0.0, 1.0, 2.0, 3.0))), col = vec4(equal(vec4(floor(i / 4.0)), vec4(0.0, 1.0, 2.0, 3.0)));
    return i < 16.0 ? dot(early * col, unit) : dot(i < 20.0 ? late : last, unit);
}

vec4 paint(vec2 at_) {
    vec2 p = at_ + 1.5 * vec2(noise(at_ * 0.08 + 3.0 * drawing) - 0.5, noise(at_ * 0.08 + 40.0 + 3.0 * drawing) - 0.5);
    vec4 c = vec4(0.0);
    const vec3 PEARL = vec3(0.985, 0.945, 0.900), MAUVE = vec3(0.560, 0.470, 0.680), DEEP = vec3(0.215, 0.140, 0.320), INK = vec3(0.075, 0.045, 0.110);
    const vec3 ROSE = vec3(0.930, 0.200, 0.560), SEA = vec3(0.200, 0.780, 0.840);

    if (chain + never(p) > 0.5)
        for (int i = 0; i < 9; i++) {
            float t = float(i) / 8.0, side = 1.0;
            for (int s = 0; s < 2; s++) {
                vec2 a = vec2(150.0 + side * (4.0 + 66.0 * t), 40.0 - 40.0 * pow(t, 0.8)), w = vec2(150.0 + side * (4.0 + 66.0 * (t + 0.09)), 40.0 - 40.0 * pow(t + 0.09, 0.8));
                float m = mod(float(i), 2.0);
                facet(c, p, a + vec2(-1.7, 0.0), w + vec2(-1.7, 0.0), w + vec2(1.9, 1.4), a + vec2(1.9, 1.4), PEARL, DEEP, 0.30 + 0.55 * m - 0.2 * side, w - a, 60.0 + float(i));
                side = -side;
            }
        }

    // Each rib is a long plane in the light and one in the shade; the edge of the shell is their ends
    vec2 q = p - HINGE;
    float a = atan(q.x, q.y), l = length(q), pos = (a / OPEN * 0.5 + 0.5) * 24.0, i = clamp(floor(pos), 0.0, 23.0), f = pos - i;
    float reach = 84.0 * cos(a) + sqrt(8464.0 - 7056.0 * sin(a) * sin(a)); // a circle that goes past the hinge
    float shadow = smoothstep(5.0, -3.0, max(length(q - vec2(2.0, 4.0)) - reach, (abs(a) - OPEN - 0.03) * l));
    lay(c, INK, 0.66 * shadow * step(6.0, l));
    if (abs(a) < OPEN + 0.02 && l > 5.0) {
        float v = done(i), past = step(i, now - 0.5), here = 1.0 - step(0.5, abs(i - now));
        float round_ = 1.0 - pow(abs(f - 0.5) * 2.0, 2.2);
        float end_ = reach * (0.965 + 0.035 * round_) + 2.6 * (noise(vec2(p.x * 0.35, 9.0)) - 0.5);
        vec2 way = normalize(q), h = bristle(p, way, 3.6, 5.0 + i);
        // From the left above: on the left half the left flank of a rib is lit, over all lies the bulge of the shell
        float flank = 0.5 - f, bulge = dot(normalize(vec3(q.x / 150.0, (l - 90.0) / 120.0, 0.9)), normalize(vec3(-0.62, -0.52, 0.58)));
        float t = 0.36 + 0.80 * flank * (0.8 + 0.3 * bulge) + 0.62 * bulge + 0.20 * (h.x - 0.5) + 0.12 * (h.y - 0.5) - 0.10 * smoothstep(0.55, 0.60, noise(vec2(l * 0.075 + 0.4 * f, 3.0)));
        // An hour that did something is dyed, from the edge towards the hinge; the more, the further
        float dye = smoothstep(0.10, -0.02, 1.0 - l / end_ - (0.10 + 0.78 * v) - 0.13 * (h.y - 0.5)) * step(0.01, v);
        vec3 low = mix(DEEP, vec3(0.300, 0.030, 0.270), dye), mid = mix(MAUVE, ROSE * 0.86, dye), top_ = mix(PEARL, mix(ROSE, vec3(1.0, 0.86, 0.80), 0.62), dye);
        vec3 col = mix(low, mid, smoothstep(0.24, 0.30, t));
        col = mix(col, top_, smoothstep(0.56, 0.62, t));
        // Hours to come are only drawn
        vec3 plan = mix(vec3(0.105, 0.085, 0.185), vec3(0.420, 0.620, 0.950), max(0.85 * smoothstep(0.10, 0.03, min(f, 1.0 - f)) * step(0.35, noise(p * 0.12)), 0.45 * step(0.60, h.y) * step(f, 0.45)));
        plan = mix(plan, vec3(0.420, 0.620, 0.950), 0.9 * smoothstep(3.0, 1.6, abs(l - end_ + 2.0)));
        col = mix(plan, col, max(past, here * smoothstep(0.5, 0.4, f)));
        col = mix(col, INK, 0.70 * smoothstep(0.10, 0.03, min(f, 1.0 - f)) * smoothstep(20.0, 60.0, l) * smoothstep(0.55, 0.30, t) * past);
        // Turquoise from behind on the right
        col = mix(col, SEA, 0.80 * past * smoothstep(0.55, 0.75, f) * smoothstep(0.50, 0.95, a / OPEN + 0.35 * (h.x - 0.5)));
        lay(c, col, smoothstep(0.7, -0.7, l - end_) * smoothstep(-0.6, 0.6, (OPEN - abs(a)) * l + 1.5 * (h.y - 0.5)));
        if (here + never(p) > 0.5)
            lay(c, vec3(0.80, 1.0, 1.0), smoothstep(0.7, -0.7, abs((f - 0.5) * OPEN / 12.0 * l) - 1.0 - 1.3 * l / 168.0) * step(l, end_ - 3.0) * step(26.0, l) * step(0.25, h.y));
    }
    // The ears of the hinge, and the ring
    facet(c, p, vec2(118.0, 50.0), vec2(150.0, 47.0), vec2(152.0, 78.0), vec2(131.0, 74.0), PEARL, MAUVE, 0.85, vec2(0.6, 1.0), 40.0);
    facet(c, p, vec2(148.0, 47.0), vec2(182.0, 51.0), vec2(169.0, 74.0), vec2(148.0, 78.0), PEARL, DEEP, 0.36, vec2(-0.6, 1.0), 41.0);
    facet(c, p, vec2(136.0, 58.0), vec2(150.0, 54.0), vec2(150.0, 88.0), vec2(142.0, 84.0), PEARL, MAUVE, 0.62, vec2(0.1, 1.0), 42.0);
    facet(c, p, vec2(149.0, 54.0), vec2(164.0, 58.0), vec2(158.0, 84.0), vec2(149.0, 88.0), PEARL, DEEP, 0.18, vec2(-0.1, 1.0), 43.0);
    if (chain + never(p) > 0.5)
        lay(c, PEARL * mix(0.55, 1.0, step(p.x, 151.0)), loop_(p, vec2(150.0, 41.0), 7.5, 1.9, 4.0));
    lay(c, INK, 0.8 * max(crayon(p, vec2(116.0, 50.0), vec2(150.0, 46.0), 0.9, 1.0, 1.0), crayon(p, vec2(170.0, 74.0), vec2(184.0, 50.0), 1.1, 2.0, 1.0)));
    return c;
}

void main() {
    vec2 p = qt_TexCoord0 * size, one = vec2(length(dFdx(p)), length(dFdy(p)));
    fragColor = 0.25 * qt_Opacity * (paint(p + one * vec2(-0.375, -0.125)) + paint(p + one * vec2(0.125, -0.375)) + paint(p + one * vec2(0.375, 0.125)) + paint(p + one * vec2(-0.125, 0.375)));
}
