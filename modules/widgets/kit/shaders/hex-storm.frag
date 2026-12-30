// SPDX-License-Identifier: GPL-3.0-or-later
// A sealed tube on two brackets, in which crystals grow: one thicket an hour, as high as rain is likely.
// Drawing: 620 x 200. Build: /usr/lib/qt6/bin/qsb --glsl "100 es,120,150" -o hex-storm.frag.qsb hex-storm.frag
#version 440
#extension GL_GOOGLE_include_directive : require

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float time;
    float drawing;
    float known; // 0: no forecast, the tube is only drawn
    vec4 rainA;  // the chance of rain of eight hours, 0 to 1
    vec4 rainB;
    vec4 warmA;  // how warm, 0 frost to 1 heat
    vec4 warmB;
    vec2 size;
};

#include "hex-lib.frag"

void lay(inout vec4 c, vec3 colour, float a) {
    c = vec4(colour * a + c.rgb * (1.0 - a), a + c.a * (1.0 - a));
}
#include "facet-lib.frag"

const vec2 MID = vec2(310.0, 92.0);
const float LONG = 246.0, TALL = 52.0; // half

float of(vec4 a, vec4 b, float i) {
    vec4 unit = vec4(equal(vec4(mod(i, 4.0)), vec4(0.0, 1.0, 2.0, 3.0)));
    return dot(i < 4.0 ? a : b, unit) * step(0.0, i) * step(i, 7.0);
}

float tube(vec2 p) { // below 0 inside
    vec2 q = abs(p - MID) - vec2(LONG - 30.0, 0.0);
    return length(vec2(max(q.x, 0.0) * 1.45, q.y)) - TALL;
}

vec2 shape(vec2 p) {
    vec2 q = p - MID, a = vec2(abs(q.x), q.y);
    vec2 s = vec2(0.0);
    // Brackets: a foot, two arms, a ring round the glass
    float ring = max(abs(a.x - 190.0) - 9.0, abs(a.y) - TALL - 6.0);
    float foot = cut(vec2(a.x - 190.0, a.y - 74.0), vec2(34.0, 9.0), 7.0), neck = max(abs(a.x - 190.0) - 13.0 - 0.02 * pow(max(0.0, a.y - 60.0), 2.0), abs(a.y - 62.0) - 8.0);
    float rail = max(abs(a.y - 78.0) - 3.0, a.x - 190.0);
    if (rail < 0.0)
        s = vec2(min(-rail, 2.0) + 1.0, GOLD);
    if (neck < 0.0)
        s = vec2(min(-neck, 3.0) + 2.0, GOLD);
    if (foot < 0.0)
        s = vec2(min(-foot, 4.0) * 1.2 + 2.0 - 1.5 * smoothstep(1.2, 0.4, abs(foot + 6.0)), GOLD);
    if (ring < 0.0)
        s = vec2(min(-ring, 2.6) * 1.2 + 4.0 + 9.0 * sqrt(max(0.0, 1.0 - pow(q.y / (TALL + 8.0), 2.0))) - 2.0 * smoothstep(1.2, 0.3, abs(abs(a.x - 190.0) - 4.6)), GOLD);
    // Caps at both ends
    float cap = max(max(-(a.x - 224.0), a.x - 252.0 + 0.004 * a.y * a.y), abs(a.y) - 40.0 + 0.5 * max(0.0, a.x - 236.0));
    if (cap < 0.0)
        s = vec2(min(-cap, 3.0) * 1.2 + 4.0 + 8.0 * sqrt(max(0.0, 1.0 - a.y * a.y / 1700.0)) - 1.8 * smoothstep(1.2, 0.3, abs(a.x - 233.0)), GOLD);
    float knob = length((a - vec2(256.0, 0.0)) * vec2(1.0, 0.8)) - 10.0;
    if (knob < 0.0)
        s = vec2(6.0 + 0.8 * sqrt(max(0.0, 100.0 - pow(knob + 10.0, 2.0))), GOLD);
    return s;
}

vec3 water(float warm, float v) {
    vec3 cold = mix(vec3(0.018, 0.045, 0.150), mix(vec3(0.030, 0.150, 0.380), vec3(0.090, 0.400, 0.700), smoothstep(0.50, 0.90, v)), smoothstep(0.15, 0.50, v));
    vec3 hot = mix(vec3(0.130, 0.040, 0.075), mix(vec3(0.480, 0.180, 0.070), vec3(0.900, 0.520, 0.160), smoothstep(0.50, 0.90, v)), smoothstep(0.15, 0.50, v));
    vec3 mild = mix(vec3(0.030, 0.070, 0.110), mix(vec3(0.060, 0.260, 0.300), vec3(0.330, 0.600, 0.500), smoothstep(0.50, 0.90, v)), smoothstep(0.15, 0.50, v));
    return warm < 0.5 ? mix(cold, mild, smoothstep(0.15, 0.5, warm)) : mix(mild, hot, smoothstep(0.5, 0.85, warm));
}

// A stroke of light on glass: hairs that end where they like
float stroke_(vec2 p, vec2 a, vec2 b, float wide, float seed) {
    vec2 d = normalize(b - a), q = vec2(dot(p - a, d), dot(p - a, vec2(-d.y, d.x)));
    float hair = noise(vec2(q.y * 1.3 + seed, q.x * 0.02)), len = length(b - a);
    return smoothstep(0.7, -0.5, abs(q.y) - wide * (0.55 + 0.6 * noise(vec2(q.x * 0.02, seed)))) * smoothstep(0.0, 14.0, min(q.x - 26.0 * hair, len - q.x - 40.0 * hair));
}

vec4 paint(vec2 at_) {
    vec2 p = hand(at_ + 90.0, drawing) - 90.0;
    vec4 c = vec4(0.0);
    float g = tube(p);
    vec2 lamp = vec2(200.0 + 150.0 * sin(time * 0.5), -20.0);
    float under = max(pencil(at_, vec2(30.0, 36.0), vec2(600.0, 33.0), 0.8, 1.0), max(pencil(at_, vec2(40.0, 178.0), vec2(590.0, 181.0), 0.8, 2.0), pencil(at_, vec2(8.0, 120.0), vec2(80.0, 26.0), 0.8, 3.0)));
    float dark = smoothstep(9.0, -2.0, min(min(tube(p - vec2(2.0, 5.0)), cut(p - vec2(120.0, 170.0), vec2(35.0, 10.0), 7.0)), cut(p - vec2(500.0, 170.0), vec2(35.0, 10.0), 7.0)));
    lay(c, vec3(0.0, 0.0, 0.02), 0.62 * dark);
    lay(c, PENCIL, under);

    if (g < 0.0) {
        float x = clamp((p.x - 128.0) / 46.0 - 0.5, 0.0, 7.0), i0 = floor(x), t = smoothstep(0.0, 1.0, fract(x) + 0.6 * (dabs(p, 40.0) - 0.5));
        float warm = mix(of(warmA, warmB, i0), of(warmA, warmB, min(7.0, i0 + 1.0)), t), wet = mix(of(rainA, rainB, i0), of(rainA, rainB, min(7.0, i0 + 1.0)), t);
        // The liquid: broad strokes along the tube, lit from below where it is warm, dull where it will rain
        float v = 0.44 + 0.0062 * (p.y - MID.y) + 0.52 * (dabs(p * vec2(0.7, 1.0), 46.0) - 0.5) + 0.10 * (noise(p * vec2(0.03, 0.8)) - 0.5) - 0.20 * wet;
        vec3 w = water(warm, v);
        float cloud = smoothstep(0.50, 0.56, noise(p * vec2(0.020, 0.055) + vec2(0.4 * time, 3.0)) + 0.32 * (wet - 0.5) + 0.12 * (dabs(p + 50.0, 22.0) - 0.5)) * smoothstep(MID.y + 10.0, MID.y - 26.0, p.y);
        w = mix(w, mix(vec3(0.300, 0.360, 0.500), vec3(0.620, 0.660, 0.760), step(0.55, dabs(p, 18.0))), 0.75 * cloud * smoothstep(0.05, 0.4, wet));
        vec3 plan = sketch(p, 0.0, 0.35, drawing);
        lay(c, known + never(p) > 0.5 ? w : plan, smoothstep(0.0, -1.0, g));

        // Thickets: five blades an hour, each of two planes, leaning away from the middle
        for (int n = -1; n < 2; n++) {
            float id = floor((p.x - 128.0) / 46.0) + float(n);
            if (id < 0.0 || id > 7.0 || known + never(p) < 0.5)
                continue;
            float rain = of(rainA, rainB, id), foot = MID.y + TALL - 5.0;
            for (int k = 0; k < 5; k++) {
                float m = k == 0 ? -1.6 : k == 1 ? 1.5 : k == 2 ? -0.8 : k == 3 ? 0.85 : 0.0, h1 = hash(vec2(id, float(k) + 2.0));
                float high = (5.0 + 74.0 * rain) * (1.0 - 0.26 * abs(m)) * (0.86 + 0.22 * h1), wide = 2.8 + 4.6 * sqrt(rain) - 0.9 * abs(m);
                if (rain < 0.05 && k < 3)
                    continue;
                vec2 b = vec2(128.0 + 46.0 * (id + 0.5) + m * (3.5 + 6.0 * rain), foot - 1.5 * m * m), tip = b + vec2(m * (3.0 + 8.0 * rain) + 3.0 * (h1 - 0.5), -high), sh = vec2(wide, 0.0);
                vec2 neck_ = mix(b, tip, 0.76), keel = vec2(-0.15 * wide, 0.0);
                vec3 lit = vec3(0.800, 0.980, 1.0), mid = vec3(0.110, 0.560, 0.930), low = vec3(0.030, 0.090, 0.360);
                lay(c, vec3(0.010, 0.020, 0.090), 0.6 * smoothstep(-2.4, 0.4, max(quad(p, b - sh, neck_ - sh, neck_ + sh, b + sh), quad(p, neck_ - sh, tip, neck_ + sh, neck_ + sh))));
                facet(c, p, b - sh, neck_ - sh, neck_ + keel, b + keel, lit, mid, 0.48 + 0.3 * h1, tip - b, id * 7.0 + float(k));
                facet(c, p, b + keel, neck_ + keel, neck_ + sh, b + sh, mid, low, 0.30 + 0.3 * h1, tip - b, id * 7.0 + float(k) + 0.3);
                facet(c, p, neck_ - sh, tip, neck_ + keel, neck_ + keel, vec3(1.0), mid, 0.88, tip - b, id * 7.0 + float(k) + 0.5);
                facet(c, p, neck_ + keel, tip, neck_ + sh, neck_ + sh, lit, low, 0.52, tip - b, id * 7.0 + float(k) + 0.7);
            }
        }
        // Glass: a dark edge, one long broken light on top, one thin below
        c.rgb = mix(c.rgb, c.rgb * vec3(0.20, 0.24, 0.42), 0.85 * smoothstep(-11.0, -2.0, g + 5.0 * (dabs(p, 20.0) - 0.5)));
        float shine = stroke_(p, vec2(108.0, 58.0), vec2(470.0, 54.0), 4.2, 3.0) * step(0.30, noise(vec2(p.x * 0.016, 2.0)));
        lay(c, vec3(0.86, 0.95, 1.0), 0.80 * shine);
        lay(c, vec3(0.45, 0.74, 0.95), 0.60 * stroke_(p, vec2(330.0, 139.0), vec2(520.0, 134.0), 1.6, 8.0));
        lay(c, vec3(0.75, 0.88, 1.0), 0.75 * smoothstep(-2.2, -1.2, g) * step(0.48, noise(p * 0.035 + 7.0)));
    }

    vec2 s = shape(p);
    if (s.y == GOLD) {
        vec2 slope = clamp(vec2(shape(p + vec2(0.5, 0.0)).x - s.x, shape(p + vec2(0.0, 0.5)).x - s.x) / 0.5, -1.6, 1.6);
        vec4 m = metal(p, slope, lamp, abs(p.y - MID.y) < TALL + 7.0 ? p.yx + 40.0 : p, 0.0);
        lay(c, mix(m.rgb, vec3(0.105, 0.045, 0.090), 0.94 * contour(p, s, clamp(1.1 - 1.5 * m.a, 0.0, 1.0), drawing)), 1.0);
    }
    return min(c, vec4(1.0));
}

void main() {
    vec2 p = qt_TexCoord0 * size, one = vec2(length(dFdx(p)), length(dFdy(p)));
    fragColor = 0.25 * qt_Opacity * (paint(p + one * vec2(-0.375, -0.125)) + paint(p + one * vec2(0.125, -0.375)) + paint(p + one * vec2(0.375, 0.125)) + paint(p + one * vec2(-0.125, 0.375)));
}
