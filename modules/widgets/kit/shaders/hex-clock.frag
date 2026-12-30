// SPDX-License-Identifier: GPL-3.0-or-later
// The time in brass on a plate of enamel, round a gate: the hours in signs, the minutes as light, the day and the night with the
// sun on them, and in the middle a stone by day, the moon of tonight by night. Drawing: 620 x 250.
// Build: /usr/lib/qt6/bin/qsb --glsl "100 es,120,150" -o hex-clock.frag.qsb hex-clock.frag
#version 440
#extension GL_GOOGLE_include_directive : require

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float time;    // turns the light, in radians
    float hour;    // 0 to 12
    float minute;  // 0 to 1
    float drawing; // which of a few drawings
    float grow;    // 0 to 1: how much of the new numerals is painted
    vec2 size;
    vec4 digits;   // below 0: none
    vec4 fresh;    // 1: this one is new
    vec4 sky;      // of the day, 0 to 1 from midnight: now, sunrise, sunset; then the age of the moon, 0 new, 0.5 full
};

#include "hex-lib.frag"

const vec2 MID = vec2(310.0, 112.0);

// The rim of everything
float plate(vec2 p) {
    vec2 q = p - MID;
    float d = cut(q, vec2(297.0, 60.0), 26.0);
    d = min(d, cut(q, vec2(214.0, 74.0), 15.0));
    d = min(d, length(q) - 100.0);
    d = min(d, max(cut(q - vec2(0.0, -92.0), vec2(26.0, 17.0), 9.0), abs(q.x) * 0.45 + q.y + 50.0 - 200.0)); // keystone
    d = min(d, (abs(abs(q.x) - 288.0) + abs(q.y) - 17.0) * 0.7071);                                            // points at the ends
    return min(d, cut(p - vec2(310.0, 226.0), vec2(168.0, 21.0), 14.0));
}

float numerals(vec2 p) {
    vec4 digits = digits + never(p);
    float d = 1e3;
    float two = digits.x < 0.0 ? 0.0 : 1.0;
    if (p.x < MID.x) {
        d = two > 0.5 ? digit((p - vec2(86.0, MID.y)) / 88.0, digits.x, 0.082) : 1e3;
        d = min(d, digit((p - vec2(two > 0.5 ? 155.0 : 120.0, MID.y)) / 88.0, digits.y, 0.082));
    } else {
        d = min(digit((p - vec2(465.0, MID.y)) / 88.0, digits.z, 0.082), digit((p - vec2(534.0, MID.y)) / 88.0, digits.w, 0.082));
    }
    return d * 88.0;
}

// Where the sun stands on the dial of the day: noon on top, midnight below, the hours going round to the right
vec2 sun(vec2 p) {
    float a = (sky.x + never(p) - 0.5) * 6.2831853;
    return vec2(sin(a), -cos(a)) * 32.0;
}

// x: height, y: what it is made of
vec2 shape(vec2 p) {
    float rim = -plate(p);
    if (rim < 0.0)
        return vec2(0.0);
    vec2 q = p - MID, s = vec2(0.0, ENAMEL);
    float l = length(q);

    // Edge: a broad band, a groove, a thin one
    if (rim < 8.0)
        s = vec2(min(min(rim, 3.0), 8.0 - rim) * 1.2 + 2.0, GOLD);
    else if (rim > 11.0 && rim < 13.4)
        s = vec2(min(rim - 11.0, 13.4 - rim) + 1.0, GOLD);

    // Steps over and under the numerals, running out from the gate
    vec2 a = abs(q);
    for (int i = 0; i < 3; i++) {
        float y = 50.0 + 7.0 * float(i), end = 246.0 - 38.0 * float(i);
        float d = max(abs(a.y - y) - 1.9, max(a.x - end - (y - a.y), 60.0 - a.x));
        if (i > 0 && d < 0.0 && rim > 12.0)
            s = vec2(min(-d, 1.6) * 1.3 + 1.5, GOLD);
    }

    float n = -numerals(p);
    if (n > 0.0) {
        float w = 0.082 * 88.0;
        // A wide slope, a ridge, and a furrow along the middle
        s = vec2(min(n, 2.8) * 1.5 + 2.0 - 1.5 * clamp(n - w + 2.5, 0.0, 2.5), GOLD);
    }

    // A small stone in the keystone and at both ends
    float gem = min((abs(q.x) + abs(q.y + 100.0) - 6.0) * 0.7071, (abs(abs(q.x) - 287.0) + abs(q.y) - 6.0) * 0.7071);
    if (gem < 2.6 && l > 99.0)
        s = gem > 0.0 ? vec2(4.0 - abs(gem - 1.3), GOLD) : vec2(4.0, STONE);

    // The gate
    if (l < 99.0) {
        float around = atan(q.x, -q.y);
        float part = abs(mod(around + 0.5236, 2.0943951) - 1.0471976) * l; // three joints
        s = vec2(0.0, VOID);
        if (l > 92.0)
            s = vec2(min(min(99.0 - l, l - 92.0), 2.4) * 1.3 + 4.0, GOLD);
        else if (l > 88.5)
            s = vec2(1.0, VOID);
        else if (l > 60.0) {
            float e = min(88.5 - l, l - 60.0);
            s = vec2(min(e, 4.5) * 1.35 + 3.0, GOLD);
            float clamp_ = part - l * 1.0471976 + 10.0; // the pieces that hold the ring together
            if (clamp_ > 0.0)
                s.x = e < 3.0 ? 1.0 : min(min(e - 3.0, clamp_), 2.0) * 1.4 + 2.0 - 3.0 * smoothstep(1.2, 0.3, abs(clamp_ - 6.0));
            else if (clamp_ > -2.0)
                s.x = 0.0;
        } else if (l > 53.0)
            s = vec2(-3.0, VOID);
        else if (l > 47.5)
            s = vec2(min(min(53.0 - l, l - 47.5), 1.8) * 1.4, GOLD);
        else if (l > 36.6 && l < 38.4)
            s = vec2(2.0, GOLD);
        else if (l > 24.0 && l < 27.4)
            s = vec2(min(min(27.4 - l, l - 24.0), 1.3) * 1.5 + 1.0, GOLD);
        float bead = 4.6 - length(q - sun(p));
        if (bead > 0.0)
            s = vec2(min(bead, 2.6) * 1.6 + 3.0, GOLD);
    }
    return s;
}

vec4 paint(vec2 at_) {
    vec2 p = hand(at_, drawing);
    vec2 q = p - MID, lamp = vec2(310.0 + 250.0 * sin(time), 34.0 + 14.0 * cos(time * 2.0));
    float l = length(q), rim = -plate(p);
    // Lines that were there before the paint, and run on past the corners
    float under = max(pencil(at_, vec2(108.0, 33.0), vec2(512.0, 35.0), 0.8, 1.0), pencil(at_, vec2(6.0, 60.0), vec2(6.0, 166.0), 0.8, 2.0));
    under = max(under, max(pencil(at_, vec2(0.0, 176.0), vec2(48.0, 173.0), 0.8, 3.0), pencil(at_, vec2(574.0, 48.0), vec2(620.0, 88.0), 0.8, 4.0)));
    under = max(under, max(pencil(at_, vec2(130.0, 248.5), vec2(500.0, 248.0), 0.9, 5.0), pencil(at_, vec2(470.0, 243.0), vec2(502.0, 202.0), 0.7, 6.0)));
    under = max(under, pencil(at_, vec2(28.0, 42.0), vec2(110.0, 46.0), 0.8, 7.0));
    under = max(under, 0.8 * ss(1.1, 0.4, abs(length(at_ - MID - vec2(1.0, -1.0)) - 104.0 - 2.0 * noise(vec2(atan(q.y, q.x) * 1.5 + 9.0, 1.0)))) * step(0.52, noise(vec2(atan(q.y, q.x) * 1.3 + 20.0, 4.0))));
    if (rim < 0.0) {
        // Its shadow on the wall, that keeps it apart from a bright picture
        float dark = smoothstep(9.0, 0.0, plate(p - vec2(0.0, 3.0)));
        vec4 out_ = vec4(0.0, 0.0, 0.01, 0.62 * dark * dark);
        return out_ * (1.0 - under) + vec4(PENCIL, 1.0) * under;
    }
    vec2 s = shape(p);
    vec2 slope = vec2(shape(p + vec2(0.6, 0.0)).x - s.x, shape(p + vec2(0.0, 0.6)).x - s.x) / 0.6;
    slope = clamp(slope, -1.6, 1.6);
    float over = shape(p + normalize(vec2(lamp.x - p.x, -120.0)) * 4.5).x - s.x; // what stands between here and the light
    vec3 c;

    // The hour in signs on the ring, the minutes as light along its inner edge
    float around = atan(q.x, -q.y);
    float turns = fract(around / 6.2831853);
    float cell = floor(turns * 12.0 + 0.5);
    float b = around - cell * 0.5235988;
    vec2 at = vec2(sin(b) * l, 74.6 - cos(b) * l) / 7.2;
    float sign_ = l > 60.0 && l < 88.5 && mod(cell, 4.0) != 3.0 ? rune(at, cell + 3.0) * 7.2 : 1e3;
    float now = mod(cell, 12.0) == floor(hour) ? 1.0 : 0.0;

    float ragged = 0.05 * (noise(vec2(l * 0.5, 3.0)) - 0.5) + 0.03 * (noise(vec2(l * 1.7, 8.0)) - 0.5);
    // Not painted yet: the ring beyond this minute, and a numeral that has just come
    float raw = l > 60.0 && l < 88.5 ? step(minute, turns + (minute > 0.03 && minute < 0.97 ? ragged : 0.0)) : 0.0;
    float n = -numerals(p), light = 0.5;
    if (n > 0.0 && l > 99.0) {
        float new_ = p.x < 120.0 ? fresh.x : p.x < MID.x ? fresh.y : p.x < 499.0 ? fresh.z : fresh.w;
        if (digits.x + never(p) < 0.0 && p.x < MID.x)
            new_ = fresh.y;
        raw = new_ * step(grow * 1.3 - 0.1, (p.y - 62.0) / 100.0 + 0.16 * (noise(vec2(p.x * 0.5, 2.0)) - 0.5));
    }

    float cutIn = ss(1.35, 0.75, sign_);
    if (raw > 0.5) {
        float line = max(contour(p, s, 0.45, drawing), ss(0.95, 0.5, abs(sign_)));
        c = sketch(p, line, ss(-0.2, 1.0, slope.y + 0.7 * slope.x) * 0.6 + 0.22, drawing);
    } else if (s.y == GOLD) {
        // Each piece of the ring was cast by itself: another tone, brushed another way round
        float piece = floor((around + 0.5236) / 2.0943951);
        vec4 m = metal(p, slope, lamp, l < 99.0 ? vec2((abs(around) < 2.6 ? around : mod(around, 6.2831853) + 9.0) * 75.0, l * 1.3) : n > 0.0 ? p * 0.45 + 70.0 : p, n > 0.0 && l > 99.0 ? 1.0 : 0.0);
        c = m.rgb;
        light = m.a;
        if (l < 88.5 && l > 60.0) {
            c *= 0.90 + 0.18 * hash(vec2(mod(piece, 3.0), 4.0));
            float sun = length((q - vec2(50.0 + 8.0 * sin(time), -54.0)) * vec2(1.0, 1.25)) + 22.0 * (dabs(p, 22.0) - 0.5); // where the sun lies
            c = mix(c, vec3(1.0, 0.86, 0.52), 0.80 * ss(31.0, 28.0, sun));
            c = mix(c, vec3(1.0, 0.98, 0.86), ss(17.0, 15.0, sun));
        }
        if (n > 0.0 && l > 99.0) {
            c = c * 1.10 + vec3(0.05, 0.035, 0.01);
            c = mix(c, vec3(0.36, 0.13, 0.07), 0.85 * ss(5.2, 5.9, n + 0.8 * (noise(p * 0.12) - 0.5)));
        }
        c = mix(c, vec3(0.13, 0.055, 0.09), cutIn * 0.92);
        c = mix(c, vec3(1.0, 0.86, 0.52), 0.8 * ss(1.0, 0.6, rune(at + vec2(0.0, -0.22), cell + 3.0) * 7.2) * (1.0 - cutIn) * step(sign_, 100.0) * step(0.42, noise(p * 0.12)));
        c = mix(c, vec3(0.80, 0.97, 1.0), now * cutIn);
    } else if (s.y == STONE) {
        vec2 g = vec2(abs(q.x) > 100.0 ? abs(q.x) - 287.0 : q.x, abs(q.x) > 100.0 ? q.y : q.y + 100.0) / 5.0;
        c = crystalTone(0.45 + 0.28 * sign(g.x) * sign(q.x) * -1.0 - 0.22 * sign(g.y) + 0.3 * step(length(g), 0.35), 0.0);
    } else if (s.y == ENAMEL) {
        // Rays from the gate, laid in two blues
        float ray = atan(abs(q.y), abs(q.x)) * 13.0 + 0.5, side = abs(fract(ray) - 0.5);
        c = enamel(p, lamp, mod(floor(ray), 2.0) < 1.0 ? 1.0 : 0.0);
        c = mix(c, vec3(0.200, 0.350, 0.560), 0.75 * ss(0.5 - 13.0 * (0.3 + 1.0 * noise(p * 0.05)) / l, 0.5, side) * step(0.40, noise(p * 0.03 + 9.0)));
        c += vec3(0.02, 0.07, 0.15) * exp(-(l - 99.0) / 60.0);
        c = mix(c, vec3(0.022, 0.024, 0.070), 0.8 * ss(15.5, 14.5, rim + 5.0 * (dabs(p, 20.0) - 0.5)));
    } else {
        c = mix(vec3(0.018, 0.024, 0.075), vec3(0.030, 0.080, 0.190), ss(0.50, 0.56, noise(p * vec2(0.03, 0.10))));
    }
    // A thing keeps the light from what lies under it: a violet shade with a brushed edge
    float shadow = ss(1.3, 1.9, over + 1.6 * (dabs(p, 14.0) - 0.5)) * (1.0 - raw);
    c = mix(c, c * vec3(0.42, 0.34, 0.56), shadow * 0.9);
    float dark = clamp(1.15 - 1.5 * light + 0.4 * shadow, 0.0, 1.0);
    c = mix(c, s.y == GOLD ? vec3(0.105, 0.045, 0.090) : vec3(0.012, 0.012, 0.050), contour(p, s, dark, drawing) * (1.0 - raw) * 0.94);

    // Light of the gate
    vec3 blue = vec3(0.16, 0.66, 1.0);
    float hand = fbm(vec2(around * 7.0, 2.0));
    float on = smoothstep(0.004, -0.004, turns - minute);
    float track = abs(l - 56.6);
    float line = smoothstep(2.6 + hand, 0.9, track);
    c = mix(c, mix(vec3(0.05, 0.10, 0.24), mix(blue, vec3(0.86, 0.98, 1.0), smoothstep(1.7, 0.4, track)), on), line);
    c += blue * on * 0.55 * exp(-track * track / 42.0);
    c += blue * now * 0.65 * exp(-sign_ * sign_ / 16.0) * step(sign_, 100.0);

    if (l < 47.5) {
        vec4 sky = sky + never(p);
        float night = step(sky.x, sky.y) + step(sky.z, sky.x);
        float bead = length(q - sun(p));
        if (s.y != GOLD) {
            c += vec3(0.03, 0.20, 0.46) * exp(-l * l / 1500.0);
            if (l > 38.4) {
                // Signs that go round, a small step at a time, against the light
                float a = around + time, k = floor(a / 0.3926991 + 0.5), f = a - k * 0.3926991;
                float d = rune(vec2(sin(f) * l, 42.9 - cos(f) * l) / 2.9, mod(k, 16.0) * 5.0 + 1.0) * 2.9;
                float lit = 0.45 + 0.55 * ss(0.35, 0.75, noise(vec2(mod(k, 16.0) * 1.7, floor(time * 2.0))));
                c = mix(c, mix(blue, vec3(0.80, 0.97, 1.0), lit), ss(0.95, 0.35, d) * lit);
                c += blue * 0.35 * lit * exp(-d * d / 5.0);
            } else if (l > 27.4) {
                // The day: gold while there is sun, deep blue with stars while there is none; a mark every three hours
                float at_day = fract(around / 6.2831853 + 0.5 + 0.004 * (noise(vec2(l, 6.0)) - 0.5));
                float light_ = step(sky.y, at_day) * step(at_day, sky.z);
                float edge = min(abs(at_day - sky.y), abs(at_day - sky.z)) * 6.2831853 * l;
                vec3 noon = mix(vec3(0.86, 0.42, 0.20), vec3(1.0, 0.80, 0.36), ss(3.0, 16.0, edge + 5.0 * (dabs(p, 12.0) - 0.5)));
                vec3 dark_ = mix(vec3(0.050, 0.060, 0.220), vec3(0.090, 0.150, 0.420), step(0.55, dabs(p + 30.0, 12.0)));
                float star = step(0.90, hash(floor(p / 2.6))) * ss(1.2, 0.5, length(fract(p / 2.6) - 0.5) * 2.6);
                c = mix(mix(dark_, vec3(0.85, 0.93, 1.0), star), noon, light_);
                float third = abs(fract(at_day * 8.0 + 0.5) - 0.5) / 8.0 * 6.2831853 * l;
                c = mix(c, light_ > 0.5 ? vec3(0.30, 0.10, 0.06) : vec3(0.55, 0.72, 1.0), 0.85 * ss(0.95, 0.45, third) * step(l, 31.0));
                c *= 1.0 - 0.45 * ss(3.4, 1.0, min(l - 27.4, 36.6 - l));
            } else if (night > 0.5) {
                // The moon as it is tonight, painted in three tones
                vec2 m = q / 21.0;
                float r2 = dot(m, m), age = cos(sky.w * 6.2831853);
                if (r2 < 1.0) {
                    float limb = sqrt(1.0 - m.y * m.y), rag = 0.10 * (noise(p * 0.7) - 0.5);
                    float lit = sky.w < 0.5 ? m.x - age * limb : -m.x - age * limb;
                    float seas = fbm(m * 1.9 + 4.0) + 0.16 * (dabs(p, 9.0) - 0.5);
                    vec3 face_ = mix(vec3(0.62, 0.74, 0.92), vec3(0.95, 0.97, 1.0), ss(0.42, 0.47, seas));
                    face_ = mix(face_, vec3(1.0, 0.98, 0.90), 0.6 * ss(0.62, 0.66, seas));
                    vec3 back = mix(vec3(0.060, 0.080, 0.210), vec3(0.090, 0.130, 0.300), ss(0.44, 0.50, seas));
                    c = mix(back, mix(vec3(0.34, 0.42, 0.68), face_, ss(0.10, 0.16, lit + rag)), ss(-0.02, 0.03, lit + rag));
                    c = mix(c, vec3(0.55, 0.75, 1.0), 0.5 * ss(0.86, 0.95, r2) * step(0.4, noise(vec2(around * 3.0, drawing))));
                } else
                    c = vec3(0.020, 0.030, 0.100);
            } else {
                vec4 stone = crystal(q, 22.5, 0.0, 1.0, 0.0, time, drawing);
                c = mix(c, stone.rgb, stone.a);
            }
        } else if (bead < 4.6)
            c = mix(vec3(1.0, 0.82, 0.40), vec3(1.0, 0.99, 0.90), ss(3.0, 1.6, bead));
        c += mix(vec3(1.0, 0.60, 0.20), vec3(0.35, 0.55, 1.0), night) * 0.55 * exp(-max(bead - 4.0, 0.0) * 0.42);
    }
    c += blue * 0.20 * exp(-pow(max(l - 40.0, 0.0), 2.0) / 700.0) * (s.y == GOLD ? 0.7 : 1.0);
    return vec4(min(c, vec3(1.0)), 1.0);
}

void main() {
    vec2 p = qt_TexCoord0 * size, one = vec2(length(dFdx(p)), length(dFdy(p)));
    fragColor = 0.25 * qt_Opacity * (paint(p + one * vec2(-0.375, -0.125)) + paint(p + one * vec2(0.125, -0.375)) + paint(p + one * vec2(0.375, 0.125)) + paint(p + one * vec2(-0.125, 0.375)));
}
