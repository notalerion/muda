// SPDX-License-Identifier: GPL-3.0-or-later
// The drum of a music box. 53 weeks lie along it, the seven days of a week run round it; a day with work is a pin with a
// crystal point, the more the higher. Below, the comb. Drawing: 640 x 230.
// Build: /usr/lib/qt6/bin/qsb --glsl "100 es,120,150" -o hex-drum.frag.qsb hex-drum.frag
#version 440
#extension GL_GOOGLE_include_directive : require

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float time;
    float drawing;
    float known; // 0: no year, the pins are missing
    float play;  // the week that sounds, -1: none
    float week;  // the week and
    float day;   // the day of today
    vec2 size;
};
layout(binding = 1) uniform sampler2D source; // 53 x 7, red: 0 to 1

#include "hex-lib.frag"

void lay(inout vec4 c, vec3 colour, float a) {
    c = vec4(colour * a + c.rgb * (1.0 - a), a + c.a * (1.0 - a));
}
#include "facet-lib.frag"

const float LEFT = 54.0, STEP = 10.0, MIDY = 92.0, R = 74.0;

float work(vec2 id) {
    return texture(source, (id + 0.5) / vec2(53.0, 7.0)).r;
}

// Where a day stands on the bulge
float down(float d) {
    return MIDY + R * sin((d - 3.0) * 0.375);
}

vec2 shape(vec2 p) {
    vec2 s = vec2(0.0), q = p - vec2(320.0, MIDY);
    float side = abs(q.x);
    // The drum
    if (side < 270.0 && abs(q.y) < R)
        s = vec2(26.0 * sqrt(1.0 - q.y * q.y / (R * R)), GOLD);
    // Wheels at its ends, one with teeth
    float rim = q.x > 0.0 ? R + 9.0 + 3.0 * step(0.0, sin(asin(clamp(q.y / 84.0, -1.0, 1.0)) * 26.0 + 0.6)) : R + 8.0;
    if (abs(side - 278.0) < 9.0 && abs(q.y) < rim)
        s = vec2(min(9.0 - abs(side - 278.0), 2.6) * 1.3 + 6.0 + 24.0 * sqrt(1.0 - q.y * q.y / (92.0 * 92.0)) - 2.2 * smoothstep(1.2, 0.3, abs(side - 278.0)), GOLD);
    // Axle and bearings
    float knob = cut(vec2(side - 295.0, q.y), vec2(9.0, 17.0), 6.0);
    if (knob < 0.0)
        s = vec2(min(-knob, 4.0) * 1.3 + 8.0, GOLD);
    // The bed with the comb
    float bed = cut(p - vec2(320.0, 201.0), vec2(300.0, 17.0), 13.0);
    if (bed < 0.0) {
        s = vec2(min(-bed, 3.0) * 1.3 + 2.0, GOLD);
        if (bed < -6.0)
            s = vec2(0.5, ENAMEL);
    }
    float post = max(abs(side - 296.0) - 6.0 - 0.0015 * pow(max(0.0, q.y - 20.0), 2.0), abs(q.y - 54.0) - 42.0);
    if (post < 0.0)
        s = vec2(min(-post, 3.0) * 1.3 + 3.0, GOLD);
    return s;
}

vec4 paint(vec2 at_) {
    vec2 p = hand(at_ + 90.0, drawing) - 90.0;
    vec4 c = vec4(0.0);
    vec2 lamp = vec2(190.0 + 120.0 * sin(time * 0.5), -30.0);
    vec2 near = abs(p - vec2(320.0, 110.0)) - vec2(292.0, 100.0);
    float dark = smoothstep(9.0, -3.0, min(cut(p - vec2(322.0, 205.0), vec2(300.0, 17.0), 13.0), cut(p - vec2(322.0, MIDY + 5.0), vec2(289.0, 86.0), 12.0)));
    lay(c, vec3(0.0, 0.0, 0.02), 0.62 * dark);
    lay(c, PENCIL, max(max(pencil(at_, vec2(26.0, 8.0), vec2(612.0, 5.0), 0.8, 1.0), pencil(at_, vec2(4.0, 60.0), vec2(8.0, 212.0), 0.8, 2.0)), pencil(at_, vec2(560.0, 224.0), vec2(636.0, 150.0), 0.8, 3.0)));
    vec2 s = shape(p);
    float play_ = play + never(p);
    if (s.y > 0.0) {
        vec2 slope = clamp(vec2(shape(p + vec2(0.5, 0.0)).x - s.x, shape(p + vec2(0.0, 0.5)).x - s.x) / 0.5, -1.6, 1.6);
        vec3 col;
        float light = 0.5, body = step(abs(p.x - 320.0), 270.0) * step(abs(p.y - MIDY), R);
        if (s.y == GOLD) {
            vec4 m = metal(p, slope, lamp, body > 0.5 ? p * vec2(1.0, 1.0) : p.yx, 0.0);
            col = m.rgb;
            light = m.a;
            if (body > 0.5) {
                // Worn darker than its frame, with scored rings between the months
                col = mix(col, col * vec3(0.46, 0.38, 0.52), 0.80 * smoothstep(0.86, 0.60, light));
                float w = (p.x - LEFT) / STEP, line = abs(fract(w) - 0.5);
                col *= 1.0 - 0.30 * smoothstep(0.42, 0.49, line) * step(0.40, noise(p * 0.06));
                if (play_ >= 0.0)
                    col += vec3(0.10, 0.42, 0.62) * exp(-abs(w - play_ - 0.5) * 1.1);
            }
        } else
            col = enamel(p, lamp, step(0.5, dabs(p, 60.0)));
        col = mix(col, s.y == GOLD ? vec3(0.105, 0.045, 0.090) : vec3(0.012, 0.012, 0.050), 0.94 * contour(p, s, clamp(1.1 - 1.5 * light, 0.0, 1.0), drawing));
        lay(c, col, 1.0);
    }

    // The comb: a tooth of steel for every week, long in the bass
    float w = floor((p.x - LEFT) / STEP);
    if (w >= 0.0 && w < 53.0 && p.y > 150.0 && p.y < 196.0) {
        float x = LEFT + STEP * (w + 0.5), up = 171.0 + 0.10 * w - (abs(w - play_) < 0.5 ? 3.0 : 0.0);
        lay(c, vec3(0.03, 0.02, 0.08), 0.8 * smoothstep(1.0, -1.0, max(abs(p.x - x - 1.0) - 4.2, max(up - 1.0 - p.y, p.y - 195.0))));
        facet(c, p, vec2(x - 3.3, up), vec2(x + 0.6, up), vec2(x + 0.6, 193.0), vec2(x - 3.3, 193.0), vec3(0.86, 0.92, 1.0), vec3(0.24, 0.28, 0.46), 0.74 - 0.008 * (p.y - up), vec2(0.0, 1.0), w);
        facet(c, p, vec2(x + 0.6, up), vec2(x + 3.3, up), vec2(x + 3.3, 193.0), vec2(x + 0.6, 193.0), vec3(0.50, 0.56, 0.76), vec3(0.09, 0.08, 0.20), 0.25, vec2(0.0, 1.0), w + 0.5);
    }

    // Pins, from the back to the front
    for (int d = 0; d < 7; d++) {
        float y = down(float(d)), id = clamp(w, 0.0, 52.0);
        if (known + never(p) < 0.5 || abs(p.x - LEFT - 265.0) > 266.0)
            break;
        float v = work(vec2(id, float(d))), here = step(abs(id - week) + abs(float(d) - day), 0.5);
        vec2 at = vec2(LEFT + STEP * (id + 0.5), y);
        // A hole for each day, so that a quiet week can be seen
        float hole = length((p - at) * vec2(1.0, 1.0 / max(0.35, cos((float(d) - 3.0) * 0.375))));
        if (id < week + 0.5 && (id < week - 0.5 || float(d) < day + 0.5))
            lay(c, vec3(0.060, 0.030, 0.080), 0.75 * smoothstep(2.1, 1.2, hole));
        if (here > 0.5)
            lay(c, vec3(0.62, 0.93, 1.0), 0.95 * smoothstep(1.2, 0.5, abs(hole - 4.2)));
        if (v < 0.01)
            continue;
        // It stands away from the axle: up at the top, towards us in the middle
        float a = (float(d) - 3.0) * 0.375, high = 6.0 + 11.0 * v, big = 3.0 + 2.2 * v, now = smoothstep(0.6, 0.4, abs(id - play_));
        vec2 dir = vec2(-0.10, sin(a) - 0.38), tip = at + dir * high;
        lay(c, vec3(0.030, 0.015, 0.060), 0.60 * smoothstep(0.8, -0.8, segment(p, at, at + vec2(2.0, 5.0 + 4.0 * v)) - big * 0.7));
        lay(c, mix(vec3(0.38, 0.20, 0.16), vec3(0.98, 0.82, 0.48), smoothstep(0.4, -0.4, p.x - at.x + 0.4)), smoothstep(0.6, -0.4, segment(p, at, tip) - 1.3));
        vec2 k = (p - tip) / big;
        float stone = abs(k.x) * 0.95 + abs(k.y) * 0.72 - 1.0;
        lay(c, vec3(0.015, 0.020, 0.110), smoothstep(0.55, 0.15, stone));
        float tone = 0.34 + 0.36 * v + 0.40 * now + (k.x < 0.1 * k.y ? 0.16 : -0.10) + (k.y < 0.0 ? 0.12 : -0.12);
        lay(c, crystalTone(tone, 0.0), smoothstep(0.15, -0.10, stone));
        c.rgb += vec3(0.05, 0.38, 0.70) * (0.16 * v + 0.5 * now) * exp(-dot(k, k) * 0.45) * c.a;
    }
    return min(c, vec4(1.0));
}

void main() {
    vec2 p = qt_TexCoord0 * size, one = vec2(length(dFdx(p)), length(dFdy(p)));
    fragColor = 0.25 * qt_Opacity * (paint(p + one * vec2(-0.375, -0.125)) + paint(p + one * vec2(0.125, -0.375)) + paint(p + one * vec2(0.375, 0.125)) + paint(p + one * vec2(-0.125, 0.375)));
}
