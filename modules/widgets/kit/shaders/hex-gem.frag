// SPDX-License-Identifier: GPL-3.0-or-later
// A stone in a setting of brass that fills with light as far as `value`, and a plate under it. Drawing: 130 x 196.
// Build: /usr/lib/qt6/bin/qsb --glsl "100 es,120,150" -o hex-gem.frag.qsb hex-gem.frag
#version 440
#extension GL_GOOGLE_include_directive : require

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float time;    // turns the light, in radians
    float value;   // 0 to 1
    float drawing; // which of a few drawings
    float bad;     // 0: blue, 1: the violet of shimmer
    float kindOf;  // so that no two stones are alike
    vec2 size;
    vec2 joined;   // 1: a bar goes on to the left, to the right
    vec3 digits;   // of the number on the plate; below 0: none
};

#include "hex-lib.frag"

const vec2 MID = vec2(65.0, 64.0);

float number(vec2 p) {
    vec3 digits = digits + never(p);
    float many = 1.0 + step(0.0, digits.y) + step(0.0, digits.x), d = 1e3;
    vec2 q = (p - vec2(65.0, 142.0)) / 28.0;
    q.x += (many - 1.0) * 0.42;
    for (int i = 0; i < 3; i++) {
        float n = i == 0 ? digits.x : i == 1 ? digits.y : digits.z;
        if (n >= 0.0) {
            d = min(d, digit(q, n, 0.075));
            q.x -= 0.84;
        }
    }
    return d * 28.0;
}

float plate(vec2 p) {
    vec2 q = p - MID;
    float d = hexagon(q, 52.0);
    d = min(d, cut(p - vec2(65.0, 151.0), vec2(56.0, 36.0), 13.0));
    d = min(d, cut(p - vec2(65.0, 120.0), vec2(38.0, 20.0), 6.0));
    float side = (q.x < 0.0 ? joined.x : joined.y) + never(p);
    return side > 0.5 ? min(d, abs(q.y) - 13.0) : d;
}

vec2 shape(vec2 p) {
    float rim = -plate(p);
    if (rim < 0.0)
        return vec2(0.0);
    vec2 q = p - MID, s = vec2(0.0, ENAMEL);
    float h = -hexagon(q, 52.0);
    if (rim < 5.5)
        s = vec2(min(min(rim, 2.4), 5.5 - rim) * 1.25 + 2.0, GOLD);
    else if (rim > 7.6 && rim < 9.4)
        s = vec2(min(rim - 7.6, 9.4 - rim) + 1.0, GOLD);

    float n = -number(p);
    if (n > 0.0)
        s = vec2(min(n, 2.1) * 1.4 + 1.6, GOLD);

    // The bar between two stones: rods and a clasp
    if (h < 0.0 && abs(q.y) < 13.0) {
        float rod = min(abs(q.y), abs(abs(q.y) - 7.0)) - 2.0;
        s = rod < 0.0 ? vec2(sqrt(max(4.0 - (rod + 2.0) * (rod + 2.0), 0.0)) * 1.2 + 1.0, GOLD) : vec2(0.0, VOID);
        if (abs(q.y) > 10.5)
            s = vec2(min(13.0 - abs(q.y), 1.2) + 1.0, GOLD);
    }
    // The setting: a heavy six-sided ring with claws on its corners
    if (h > 0.0) {
        float a = atan(q.x, -q.y), claw = abs(mod(a + 0.5235988, 1.0471976) - 0.5235988) * length(q);
        s = vec2(0.0, VOID);
        if (h < 11.0) {
            s = vec2(min(min(h, 3.5), (11.0 - h) * 1.2) * 1.4 + 3.0, GOLD);
            s.x -= 1.6 * smoothstep(1.3, 0.3, abs(h - 5.6)) * step(8.0, claw);
            if (abs(claw - 8.5) < 0.9)
                s.x -= 2.0;
        } else if (h > 17.5 && h < 19.8)
            s = vec2(min(h - 17.5, 19.8 - h) * 1.4, GOLD);
        if (h > 9.0 && h < 21.0 && claw < 3.2 + max(0.0, 14.0 - h) * 0.6)
            s = vec2(min(min(3.2 + max(0.0, 14.0 - h) * 0.6 - claw, 21.0 - h), 2.0) * 1.7 + 3.0, GOLD);
    }
    return s;
}

vec4 paint(vec2 at_) {
    vec2 p = hand(at_ + 37.0 * kindOf, drawing) - 37.0 * kindOf;
    float rim = -plate(p);
    float o = kindOf * 9.0; // lines that were there before the paint
    float under = max(pencil(at_, vec2(6.0, 40.0), vec2(74.0, 0.0), 0.8, 1.0 + o), pencil(at_, vec2(54.0, 1.0), vec2(126.0, 41.0), 0.8, 2.0 + o));
    under = max(under, max(pencil(at_, vec2(0.0, 191.0), vec2(130.0, 189.0), 0.8, 3.0 + o), pencil(at_, vec2(6.0 + 116.0 * mod(kindOf, 2.0), 112.0), vec2(7.0 + 116.0 * mod(kindOf, 2.0), 196.0), 0.8, 4.0 + o)));
    if (rim < 0.0) {
        float dark = smoothstep(8.0, 0.0, plate(p - vec2(0.0, 2.5)));
        vec4 out_ = vec4(0.0, 0.0, 0.01, 0.6 * dark * dark);
        return out_ * (1.0 - under) + vec4(PENCIL, 1.0) * under;
    }
    vec2 q = p - MID, lamp = vec2(65.0 + 75.0 * sin(time), 10.0 + 14.0 * cos(time * 2.0));
    vec2 s = shape(p);
    vec2 slope = clamp(vec2(shape(p + vec2(0.5, 0.0)).x - s.x, shape(p + vec2(0.0, 0.5)).x - s.x) / 0.5, -1.6, 1.6);
    float over = shape(p + normalize(vec2(lamp.x - p.x, -90.0)) * 3.6).x - s.x;
    float h = -hexagon(q, 52.0), a = atan(q.x, -q.y);
    vec3 blue = mix(vec3(0.16, 0.66, 1.0), vec3(1.0, 0.20, 0.72), bad), c;

    float light = 0.5, n = -number(p);
    if (s.y == GOLD) {
        bool read = h < 0.0 && n > 0.0;
        vec4 m = metal(p, slope, lamp, h > 0.0 ? vec2(mod(a, 1.0471976) * 45.0 + floor(a / 1.0471976) * 90.0, h * 1.4) : p + 200.0 + 50.0 * kindOf, read ? 1.0 : 0.0);
        c = read ? mix(m.rgb, vec3(1.0, 0.91, 0.66), 0.55) : m.rgb;
        light = m.a;
    } else if (s.y == ENAMEL) {
        float ray = atan(abs(q.x), q.y) * 9.0 + 0.5, side = abs(fract(ray) - 0.5), l = length(q);
        c = enamel(p + 80.0 * kindOf, lamp + 80.0 * kindOf, mod(floor(ray), 2.0) < 1.0 ? 0.8 : 0.0);
        c = mix(c, vec3(0.200, 0.350, 0.560), 0.6 * ss(0.5 - 9.0 * (0.3 + 0.9 * noise(p * 0.06)) / l, 0.5, side) * step(0.45, noise(p * 0.04 + 9.0)));
        c = mix(c, vec3(0.022, 0.024, 0.070), 0.8 * ss(12.5, 11.8, rim + 4.0 * (dabs(p, 18.0) - 0.5)));
    } else {
        c = mix(vec3(0.018, 0.024, 0.075), vec3(0.030, 0.080, 0.190), ss(0.50, 0.56, noise(p * vec2(0.03, 0.10))));
    }
    float shadow = ss(1.2, 1.7, over + 1.4 * (dabs(p, 14.0) - 0.5));
    c = mix(c, c * vec3(0.42, 0.34, 0.56), shadow * 0.9);
    c = mix(c, s.y == GOLD ? vec3(0.105, 0.045, 0.090) : vec3(0.012, 0.012, 0.050), contour(p, s, clamp(1.05 - 1.5 * light + 0.4 * shadow, 0.0, 1.0), drawing) * 0.94);

    // How much, once more, as light that runs round the stone
    if (h > 0.0) {
        float turns = fract(a / 6.2831853), on = smoothstep(0.004, -0.004, turns - value), track = abs(h - 14.4);
        if (s.y != GOLD) {
            c = mix(c, mix(vec3(0.03, 0.10, 0.22), mix(blue, vec3(0.92, 0.98, 1.0), smoothstep(1.3, 0.3, track)), on), smoothstep(2.1, 0.8, track));
        }
        c += blue * on * 0.42 * exp(-track * track / 26.0);
        c += blue * 0.16 * exp(-length(q) / 26.0);
        if (h > 19.8) {
            c += blue * 0.25 * value;
            vec4 stone = crystal(vec2(kindOf > 0.5 && kindOf < 1.5 ? -q.x : q.x, q.y), 35.5, kindOf * 5.0, value, bad, time, drawing);
            c = mix(c, stone.rgb, stone.a);
        }
    }
    return vec4(min(c, vec3(1.0)), 1.0);
}

void main() {
    vec2 p = qt_TexCoord0 * size, one = vec2(length(dFdx(p)), length(dFdy(p)));
    fragColor = vec4(0.0);
    // A loop, not four calls: the driver compiles the painting once instead of four times, and the desktop waits for that
    for (int i = 0; i < 4; i++) {
        vec2 at = i == 0 ? vec2(-0.375, -0.125) : i == 1 ? vec2(0.125, -0.375) : i == 2 ? vec2(0.375, 0.125) : vec2(-0.125, 0.375);
        fragColor += 0.25 * qt_Opacity * paint(p + one * at);
    }
}
