// SPDX-License-Identifier: GPL-3.0-or-later
// A plate of brass and enamel with a window for a picture and a trough for the bars. Drawing: 480 x 156.
// Build: /usr/lib/qt6/bin/qsb --glsl "100 es,120,150" -o hex-music.frag.qsb hex-music.frag
#version 440
#extension GL_GOOGLE_include_directive : require

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float time;    // turns the light, in radians
    float filled;  // 1: there is a picture in the window, 0: a stone
    float awake;   // 1: it plays
    float drawing; // which of a few drawings
    vec2 size;
};

#include "hex-lib.frag"

const vec2 PIC = vec2(80.0, 78.0), KEY = vec2(158.0, 78.0);

float plate(vec2 p) {
    float d = cut(p - vec2(270.0, 78.0), vec2(202.0, 56.0), 20.0);
    d = min(d, cut(p - vec2(280.0, 78.0), vec2(150.0, 66.0), 10.0));
    return min(d, cut(p - PIC, vec2(70.0), 24.0));
}

vec2 shape(vec2 p) {
    float rim = -plate(p);
    if (rim < 0.0)
        return vec2(0.0);
    vec2 s = vec2(0.0, ENAMEL);
    if (rim < 6.5)
        s = vec2(min(min(rim, 2.6), 6.5 - rim) * 1.25 + 2.0, GOLD);
    else if (rim > 9.0 && rim < 11.0)
        s = vec2(min(rim - 9.0, 11.0 - rim) + 1.0, GOLD);

    // The trough of the bars
    float t = -cut(p - vec2(315.0, 105.0), vec2(133.0, 22.0), 8.0);
    if (t > 0.0)
        s = t < 3.0 ? vec2(min(t, 3.0 - t) * 1.5 + 1.0, GOLD) : vec2(-3.0, VOID);

    // The frame of the picture: broad steps, a notch in the middle of each side
    float f = -cut(p - PIC, vec2(70.0), 24.0);
    if (f > 0.0) {
        vec2 q = abs(p - PIC);
        float side = min(q.x, q.y);
        if (f < 13.0) {
            s = vec2(min(f, 3.5) * 1.3 + 4.0, GOLD);
            if (f > 8.0)
                s.x = min(13.0 - f, 2.4) * 1.3 + 3.0;
            s.x -= 1.8 * smoothstep(1.0, 0.3, abs(f - 7.6));
            if (side < 17.0)
                s.x = min(min(f, 3.5) * 1.3 + 4.0, 5.0 + 1.6 * (17.0 - side)) - 2.4 * smoothstep(1.1, 0.4, abs(side - 9.0)) - 2.4 * smoothstep(1.1, 0.4, side);
            if (abs(side - 17.8) < 0.8)
                s.x = 2.0;
        } else if (f < 15.0)
            s = vec2(0.0, VOID);
        else
            s = vec2(-3.0, VOID);
    }
    // The stone that tells whether it plays
    vec2 k = p - KEY;
    float g = (abs(k.x) + abs(k.y) * 0.62 - 9.0) * 0.85;
    if (g < 5.0)
        s = g > 0.0 ? vec2(min(5.0 - g, min(g, 2.0)) * 1.5 + 4.0, GOLD) : vec2(4.0, STONE);
    return s;
}

vec4 paint(vec2 at_) {
    vec2 p = hand(at_ + 90.0, drawing) - 90.0;
    float rim = -plate(p);
    float under = max(pencil(at_, vec2(120.0, 8.0), vec2(462.0, 10.0), 0.8, 1.0), pencil(at_, vec2(476.0, 26.0), vec2(475.0, 132.0), 0.8, 2.0)); // there before the paint
    under = max(under, max(pencil(at_, vec2(0.0, 40.0), vec2(44.0, 2.0), 0.9, 3.0), pencil(at_, vec2(300.0, 149.0), vec2(476.0, 146.0), 0.8, 4.0)));
    under = max(under, pencil(at_, vec2(4.0, 96.0), vec2(58.0, 156.0), 0.8, 5.0));
    if (rim < 0.0) {
        float dark = smoothstep(8.0, 0.0, plate(p - vec2(0.0, 2.5)));
        vec4 out_ = vec4(0.0, 0.0, 0.01, 0.6 * dark * dark);
        return out_ * (1.0 - under) + vec4(PENCIL, 1.0) * under;
    }
    vec2 lamp = vec2(240.0 + 200.0 * sin(time), 6.0 + 14.0 * cos(time * 2.0));
    vec2 s = shape(p), q = p - PIC;
    vec2 slope = clamp(vec2(shape(p + vec2(0.5, 0.0)).x - s.x, shape(p + vec2(0.0, 0.5)).x - s.x) / 0.5, -1.6, 1.6);
    float over = shape(p + normalize(vec2(lamp.x - p.x, -120.0)) * 4.0).x - s.x;
    float f = -cut(q, vec2(70.0), 24.0);
    vec3 blue = vec3(0.16, 0.66, 1.0), c;

    float light = 0.5;
    if (s.y == GOLD) {
        vec4 m = metal(p, slope, lamp, f > 0.0 && abs(q.x) > abs(q.y) ? p.yx + 90.0 : p, 0.0);
        c = m.rgb;
        light = m.a;
    } else if (s.y == STONE) {
        vec2 k = (p - KEY) / vec2(9.0, 14.5);
        c = crystalTone((0.40 - 0.22 * sign(k.y) + 0.15 * sign(k.x) + 0.35 * step(length(k), 0.33)) * (0.45 + 0.55 * awake), 0.0);
    } else if (s.y == ENAMEL) {
        vec2 r = p - KEY;
        float ray = atan(abs(r.y), abs(r.x)) * 13.0 + 0.5, side = abs(fract(ray) - 0.5), l = length(r);
        c = enamel(p, lamp, mod(floor(ray), 2.0) < 1.0 ? 0.62 : 0.0);
        c = mix(c, vec3(0.160, 0.290, 0.480), 0.6 * ss(0.5 - 13.0 * (0.2 + 0.9 * noise(p * 0.05)) / l, 0.5, side) * step(0.45, noise(p * 0.03 + 9.0)));
        c = mix(c, vec3(0.022, 0.024, 0.070), 0.8 * ss(14.5, 13.7, rim + 5.0 * (dabs(p, 20.0) - 0.5)));
    } else {
        c = mix(vec3(0.018, 0.024, 0.075), vec3(0.026, 0.060, 0.150), ss(0.50, 0.56, noise(p * vec2(0.02, 0.10))));
    }
    float shadow = ss(1.3, 1.8, over + 1.5 * (dabs(p, 14.0) - 0.5));
    c = mix(c, c * vec3(0.42, 0.34, 0.56), shadow * 0.9);
    c = mix(c, s.y == GOLD ? vec3(0.105, 0.045, 0.090) : vec3(0.012, 0.012, 0.050), contour(p, s, clamp(1.1 - 1.5 * light + 0.4 * shadow, 0.0, 1.0), drawing) * 0.94);
    c += blue * awake * 0.30 * exp(-length((p - KEY) * vec2(1.2, 0.8)) / 9.0);

    if (f > 15.0) {
        // Shade of the frame on the picture under it, and glass over it
        float shade = 0.80 * ss(21.0, 19.5, min(f, (p.y - PIC.y + 70.0) * 0.85) + 4.0 * (dabs(p, 16.0) - 0.5));
        
        if (filled + never(p) > 0.5)
            return vec4(vec3(0.050, 0.025, 0.085) * shade, shade);
        c = mix(vec3(0.015, 0.05, 0.13), vec3(0.03, 0.16, 0.36), exp(-dot(q, q) / 900.0) * (0.5 + 0.5 * awake));
        c *= 1.0 - shade * 0.6;
        vec4 stone = crystal(q, 40.0, 0.0, awake + never(p) > 0.5 ? 1.0 : 0.30, 0.0, time, drawing);
        c = mix(c, stone.rgb, stone.a);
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
