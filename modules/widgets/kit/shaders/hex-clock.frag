// SPDX-License-Identifier: GPL-3.0-or-later
// The time in brass on a plate of enamel, round a gate with a stone in it. Drawing: 620 x 250.
// The golden ring is a clock by itself: it is painted as far as the minute; a spark runs round it with the seconds, its light lies
// on the gold, and the runes it passes catch fire and cool; the rune that burns on, in blue, stands at the hour, and with every hour
// the whole ring turns by one notch. The stone is the sky: whole by day, red from below at sunrise and sunset, lit as the moon by night.
// Build: /usr/lib/qt6/bin/qsb --glsl "100 es,120,150" -o hex-clock.frag.qsb hex-clock.frag
#version 440
#extension GL_GOOGLE_include_directive : require

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float time;    // turns the light, in radians
    float hour;    // 0 to 12: how far the ring has turned
    float second;  // 0 to 60: where the spark is; below 0: no spark, only its light, there
    float drawing; // which of a few drawings
    float grow;    // 0 to 1: how much of the new numerals is painted
    vec2 size;
    vec2 gold;     // from where to where the ring is painted, in turns from the top
    float flare;   // 0 to 1: all runes burn as the one of the hour
    float night;   // 0 to 1
    float red;     // 0 to 1: how near sunrise or sunset is
    float moon;    // its age: 0 new, 0.5 full
    vec4 digits;   // below 0: none
    vec4 fresh;    // 1: this one is new
};

#include "hex-lib.frag"

const vec2 MID = vec2(310.0, 112.0);
const float TURN = 6.2831853;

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

// Only the nearest numeral: its place and which it is
float numerals(vec2 p) {
    vec2 a = abs(p - MID);
    if (a.x < 118.0 || a.x > 262.0 || a.y > 46.0)
        return 1e3;
    vec4 digits = digits + never(p);
    vec2 one = p.x > 499.5 ? vec2(534.0, digits.w) : p.x > MID.x ? vec2(465.0, digits.z) : digits.x < 0.0 ? vec2(120.0, digits.y) : p.x > 120.5 ? vec2(155.0, digits.y) : vec2(86.0, digits.x);
    return digit((p - vec2(one.x, MID.y)) / 88.0, one.y, 0.082) * 88.0;
}

// A place on the ring itself, which turns: in notches from the rune of the hour
float notch(vec2 q) {
    return atan(q.x, -q.y) / TURN * 12.0 - hour;
}

// How far inside the painted part of the ring, in pixels. t: turns from the top; way: once round, here; begin, end: what the hairs
// of the brush leave out where it was put down, and run on where it was lifted
float laid(float t, float way, float begin, float end) {
    vec2 a = (vec2(t, t - 1.0) - gold.x) * way - begin, b = (gold.y - vec2(t, t - 1.0)) * way + end;
    return max(min(a.x, b.x), min(a.y, b.y));
}

// The gate. l: from its middle
vec2 gate(vec2 q, float l) {
    if (l > 92.0)
        return vec2(min(min(99.0 - l, l - 92.0), 2.4) * 1.3 + 4.0, GOLD);
    if (l > 88.5)
        return vec2(1.0, VOID);
    if (l > 60.0) {
        float e = min(88.5 - l, l - 60.0);
        float clamp_ = 10.0 - abs(mod(notch(q) + 1.0, 4.0) - 2.0) * TURN / 12.0 * l; // three pieces that hold the ring together
        if (clamp_ > 0.0)
            return vec2(e < 3.0 ? 1.0 : min(min(e - 3.0, clamp_), 2.0) * 1.4 + 2.0 - 3.0 * smoothstep(1.2, 0.3, abs(clamp_ - 6.0)), GOLD);
        return vec2(clamp_ > -2.0 ? 0.0 : min(e, 4.5) * 1.35 + 3.0, GOLD);
    }
    if (l > 53.0)
        return vec2(-3.0, VOID);
    if (l > 47.5)
        return vec2(min(min(53.0 - l, l - 47.5), 1.8) * 1.4, GOLD);
    return vec2(0.0, VOID);
}

float within; // how far inside a numeral shape() was

// x: height, y: what it is made of
vec2 shape(vec2 p) {
    vec2 q = p - MID, s = vec2(0.0, ENAMEL);
    float l = length(q);
    within = -1.0;
    if (l < 99.0)
        return gate(q, l);
    float rim = -plate(p);
    if (rim < 0.0)
        return vec2(0.0);

    // Edge: a broad band, a groove, a thin one
    if (rim < 8.0)
        s = vec2(min(min(rim, 3.0), 8.0 - rim) * 1.2 + 2.0, GOLD);
    else if (rim > 11.0 && rim < 13.4)
        s = vec2(min(rim - 11.0, 13.4 - rim) + 1.0, GOLD);

    // Steps over and under the numerals, running out from the gate
    vec2 a = abs(q);
    for (int i = 1; i < 3; i++) {
        float y = 50.0 + 7.0 * float(i), end = 246.0 - 38.0 * float(i);
        float d = max(abs(a.y - y) - 1.9, max(a.x - end - (y - a.y), 60.0 - a.x));
        if (d < 0.0 && rim > 12.0)
            s = vec2(min(-d, 1.6) * 1.3 + 1.5, GOLD);
    }

    within = -numerals(p);
    if (within > 0.0) // a wide slope, a ridge, and a furrow along the middle
        s = vec2(min(within, 2.8) * 1.5 + 2.0 - 1.5 * clamp(within - 0.082 * 88.0 + 2.5, 0.0, 2.5), GOLD);

    // A small stone in the keystone and at both ends
    float gem = min((abs(q.x) + abs(q.y + 100.0) - 6.0) * 0.7071, (abs(abs(q.x) - 287.0) + abs(q.y) - 6.0) * 0.7071);
    if (gem < 2.6)
        s = gem > 0.0 ? vec2(4.0 - abs(gem - 1.3), GOLD) : vec2(4.0, STONE);
    return s;
}

// Beside the plate: lines that were there before the paint and run on past the corners, and its shadow on the wall, that keeps it
// apart from a bright picture
vec4 wall(vec2 p, vec2 drawn) {
    float under = 0.0;
    for (int i = 0; i < 64; i++) {
        if (past(i, 7, p))
            break;
        vec4 k = i == 0 ? vec4(108.0, 33.0, 512.0, 35.0) : i == 1 ? vec4(6.0, 60.0, 6.0, 166.0) : i == 2 ? vec4(0.0, 176.0, 48.0, 173.0) : i == 3 ? vec4(574.0, 48.0, 620.0, 88.0) : i == 4 ? vec4(130.0, 248.5, 500.0, 248.0) : i == 5 ? vec4(470.0, 243.0, 502.0, 202.0) : vec4(28.0, 42.0, 110.0, 46.0);
        under = max(under, pencil(p, k.xy, k.zw, i == 4 ? 0.9 : i == 5 ? 0.7 : 0.8, float(i + 1)));
    }
    float a = atan(drawn.y - MID.y, drawn.x - MID.x);
    under = max(under, 0.8 * ss(1.1, 0.4, abs(length(p - MID - vec2(1.0, -1.0)) - 104.0 - 2.0 * noise(vec2(a * 1.5 + 9.0, 1.0)))) * step(0.52, noise(vec2(a * 1.3 + 20.0, 4.0))));
    float dark = smoothstep(9.0, 0.0, plate(drawn - vec2(0.0, 3.0)));
    return vec4(0.0, 0.0, 0.01, 0.62 * dark * dark) * (1.0 - under) + vec4(PENCIL, 1.0) * under;
}

// What hangs in the gate, over the ground c. q: from its middle
vec3 heart(vec3 c, vec2 q, float l) {
    float night = night + never(q), red = red + never(q);
    c += mix(vec3(0.045, 0.306, 0.675), vec3(0.558, 0.180, 0.306), 0.8 * red) * exp(-l * l / 1500.0);
    // A thin ring
    float thin = abs(length(q * mat2(0.96, 0.28, -0.28, 0.96) * vec2(1.0, 1.0 + 0.55 * cos(time * 0.5))) - 45.0);
    c += vec3(0.128, 0.528, 0.8) * smoothstep(1.1, 0.2, thin) * (0.3 + 0.7 * noise(q / l * 3.0 + 9.0));

    vec4 stone = crystal(q, 41.0, 0.0, 1.0, 0.0, time, drawing);
    if (stone.a > 0.0 && night > 0.0) {
        // The shade of the moon, bent by each face; its light comes a little from above
        float side = moon < 0.5 ? 1.0 : -1.0;
        vec2 m = turn(0.45 * side) * q / 41.0;
        float lit = side * m.x - cos(moon * TURN) * sqrt(max(0.0, 1.0 - m.y * m.y)) + 0.55 * side * face(q / 41.0).z + 0.16 * (dabs(turn(1.2) * q + 200.0, 15.0) - 0.5);
        stone.rgb = mix(stone.rgb, stone.rgb * vec3(0.17, 0.31, 0.62) + vec3(0.010, 0.016, 0.075), night * ss(0.03, -0.03, lit));
    }
    if (stone.a > 0.0 && red > 0.0) {
        // Light of the horizon, in four tones
        float tone = dot(stone.rgb, vec3(0.25, 0.45, 0.30)), low = ss(-0.45, 0.35, q.y / 41.0 + 0.5 * (dabs(q + 90.0, 18.0) - 0.5));
        vec3 warm = mix(mix(vec3(0.30, 0.07, 0.36), vec3(0.98, 0.34, 0.36), ss(0.08, 0.40, tone)), mix(vec3(1.0, 0.68, 0.30), vec3(1.0, 0.97, 0.84), ss(0.66, 0.92, tone)), ss(0.36, 0.66, tone));
        stone.rgb = mix(stone.rgb, warm, red * low);
    }
    return mix(c, stone.rgb, stone.a) + vec3(0.11, 0.30, 0.50) * flare * exp(-l * l / 1100.0);
}

vec4 paint(vec2 at_) {
    vec2 p = hand(at_, drawing);
    vec2 q = p - MID, lamp = vec2(310.0 + 250.0 * sin(time), 34.0 + 14.0 * cos(time * 2.0));
    float l = length(q), rim = l < 99.0 ? 100.0 - l : -plate(p);
    if (rim < 0.0)
        return wall(at_, p);
    // The height here, a little to the right, a little down, and towards the lamp. In a loop, so that shape() is compiled once
    vec2 s = vec2(0.0);
    vec3 high = vec3(0.0);
    float n = -1.0, light = 0.5, raw = 0.0; // n: how far inside a numeral; raw, 1: not painted yet, still a drawing
    for (int i = 0; i < 64; i++) {
        if (past(i, 4, p))
            break;
        vec2 t = shape(p + (i == 0 ? vec2(0.0) : i == 1 ? vec2(0.6, 0.0) : i == 2 ? vec2(0.0, 0.6) : normalize(vec2(lamp.x - p.x, -120.0)) * 4.5));
        if (i == 0) {
            s = t;
            n = within;
        }
        high = i == 1 ? vec3(t.x, high.yz) : i == 2 ? vec3(high.x, t.x, high.z) : vec3(high.xy, t.x);
    }
    vec2 slope = clamp((high.xy - s.x) / 0.6, -1.6, 1.6);
    if (n > 0.0) {
        float new_ = p.x < 120.0 ? fresh.x : p.x < MID.x ? fresh.y : p.x < 499.0 ? fresh.z : fresh.w;
        if (digits.x + never(p) < 0.0 && p.x < MID.x)
            new_ = fresh.y;
        raw = new_ * step(grow * 1.3 - 0.1, (p.y - 62.0) / 100.0 + 0.16 * (noise(vec2(p.x * 0.5, 2.0)) - 0.5));
    }

    // The ring. id: which rune; sign_: how far from its lines; own, fire: how much it burns, in blue as the hour, in red after the
    // spark; edge: how far inside the gold; beam: the light of the spark, wide and narrow
    bool ring = l > 60.0 && l < 88.5;
    float around = atan(q.x, -q.y), turns = fract(around / TURN), id = 0.0, sign_ = 1e3, own = 0.0, fire = 0.0, edge = 1e3, tone = 1.0;
    vec2 at = vec2(0.0), beam = vec2(0.0), grain = n > 0.0 ? p * 0.45 + 70.0 : p;
    if (ring) {
        float place = notch(q), cell = floor(place + 0.5), b = (place - cell) * TURN / 12.0, way = TURN * l;
        bool held = mod(cell, 4.0) == 1.0;
        if (!held) {
            id = mod(cell + 6.0, 12.0) + 3.0;
            at = vec2(sin(b) * l, 74.6 - cos(b) * l) / 7.2;
            sign_ = rune(at, id) * 7.2;
            own = mod(cell, 12.0) == 0.0 ? 1.0 : flare;
            fire = step(0.0, second) * exp(-0.26 * mod(second - 5.0 * (cell + hour), 60.0));
        }
        if (held && abs(b) * l < 13.5) {
            edge = 1e3 * laid(fract((cell + hour) / 12.0), way, 0.0, 1.0); // a clamp is one piece
        } else {
            float broad = ss(0.25, 0.75, noise(vec2(l * 0.30, 3.0))) - 0.5, thin = noise(vec2(l * 1.1, 8.0)) - 0.5;
            float bare = ss(0.60, 0.80, noise(vec2(around * 3.5, l * 1.3))); // here and there the hairs miss the paper
            edge = laid(turns, way, 7.0 * broad + 5.0 * thin + 4.0 * bare, (18.0 * broad + 12.0 * thin - 9.0 * bare) * ss(-0.05, 0.12, gold.y));
        }
        raw = step(edge, 0.0);
        float far = length(vec2((fract(turns - abs(second) / 60.0 + 0.5) - 0.5) * way, (l - 70.0) * 1.15));
        if (far < 41.0)
            beam = vec2(far, 1.0);
        // Each piece was cast by itself: another tone, brushed another way round. They meet in the gap beside a clamp
        float part = (place - 1.0) / 4.0 - 5.2 / l, piece = mod(floor(part), 3.0);
        grain = vec2(fract(part) * 157.0 + 660.0 * piece, l * 1.3);
        tone = 0.90 + 0.18 * hash(vec2(piece, 4.0));
    } else if (l < 99.0)
        grain = vec2(abs(around) * 75.0, l * 1.3);
    // Laid in with the brush: the light of the spark on the ring, and the shade along the frame
    float laidOn = 0.0;
    if (beam.y > 0.5 || (l > 99.0 && rim < 18.0))
        laidOn = dabs(p, l < 99.0 ? 22.0 : 20.0) - 0.5;
    if (beam.y > 0.5)
        beam = vec2(ss(29.0, 26.0, beam.x + 22.0 * laidOn), ss(16.0, 14.0, beam.x + 22.0 * laidOn));
    vec3 shine = mix(vec3(1.0, 0.86, 0.52), vec3(1.0, 0.64, 0.38), red), c = vec3(0.0);
    float dark = 0.45;

    if (raw < 0.5) {
        if (s.y == GOLD) {
            vec4 m = metal(p, slope, lamp, grain, n > 0.0 ? 1.0 : 0.0);
            c = mix(mix(m.rgb * tone, shine, 0.80 * beam.x), mix(shine, vec3(1.0, 1.0, 0.94), 0.72), beam.y);
            light = m.a;
            if (n > 0.0) {
                c = c * 1.10 + vec3(0.05, 0.035, 0.01);
                c = mix(c, vec3(0.36, 0.13, 0.07), 0.85 * ss(5.2, 5.9, n + 0.8 * (noise(p * 0.12) - 0.5)));
            }
            if (sign_ < 3.0) {
                float cutIn = ss(1.35, 0.75, sign_);
                c = mix(c, vec3(0.13, 0.055, 0.09), cutIn * 0.92);
                c = mix(c, vec3(1.0, 0.86, 0.52), 0.8 * ss(1.0, 0.6, rune(at + vec2(0.0, -0.22), id) * 7.2) * (1.0 - cutIn) * step(0.42, noise(p * 0.12)));
            }
        } else if (s.y == STONE) {
            vec2 g = vec2(abs(q.x) > 100.0 ? abs(q.x) - 287.0 : q.x, abs(q.x) > 100.0 ? q.y : q.y + 100.0) / 5.0;
            c = crystalTone(0.45 + 0.28 * sign(g.x) * sign(q.x) * -1.0 - 0.22 * sign(g.y) + 0.3 * step(length(g), 0.35), 0.0);
        } else if (s.y == ENAMEL) {
            // Rays from the gate, laid in two blues
            float ray = atan(abs(q.y), abs(q.x)) * 13.0 + 0.5, side = abs(fract(ray) - 0.5);
            c = enamel(p, lamp, mod(floor(ray), 2.0) < 1.0 ? 1.0 : 0.0);
            c = mix(c, vec3(0.200, 0.350, 0.560), 0.75 * ss(0.5 - 13.0 * (0.3 + 1.0 * noise(p * 0.05)) / l, 0.5, side) * step(0.40, noise(p * 0.03 + 9.0)));
            c += vec3(0.02, 0.07, 0.15) * exp(-(l - 99.0) / 60.0);
            if (rim < 18.0)
                c = mix(c, vec3(0.022, 0.024, 0.070), 0.8 * ss(15.5, 14.5, rim + 5.0 * laidOn));
        } else {
            c = mix(vec3(0.018, 0.024, 0.075), vec3(0.030, 0.080, 0.190), ss(0.50, 0.56, noise(p * vec2(0.03, 0.10))));
        }
        // A thing keeps the light from what lies under it: a violet shade with a brushed edge. over: what stands before the lamp
        float over = high.z - s.x;
        float shadow = over < 0.5 ? 0.0 : ss(1.3, 1.9, over + 1.6 * (dabs(p, 14.0) - 0.5));
        c = mix(c, c * vec3(0.42, 0.34, 0.56), shadow * 0.9);
        dark = clamp(1.15 - 1.5 * light + 0.4 * shadow, 0.0, 1.0);
    }
    float line = contour(p, s, dark, drawing);
    if (raw > 0.5) {
        c = sketch(p, max(line, ss(0.95, 0.5, abs(sign_))), ss(-0.2, 1.0, slope.y + 0.7 * slope.x) * 0.6 + 0.22, drawing);
        c = mix(c, c * 1.4 + PENCIL * 0.30, 0.8 * beam.x);
    } else {
        c = mix(c, s.y == GOLD ? vec3(0.105, 0.045, 0.090) : vec3(0.012, 0.012, 0.050), line * 0.94);
        c = mix(c, vec3(0.42, 0.15, 0.08), 0.7 * ss(1.6, 0.6, edge)); // the paint is thick where it ends
    }
    if (l > 125.0)
        return vec4(min(c, vec3(1.0)), 1.0);

    vec3 blue = vec3(0.16, 0.66, 1.0);
    if (sign_ < 14.0) {
        // Runes that burn: their light on the metal, a dark groove, and the fire in it
        float halo = exp(-sign_ * sign_ / 26.0);
        c = mix(c, mix(vec3(0.95, 0.36, 0.08), vec3(0.10, 0.50, 0.95), own), halo * max(0.55 * own, 0.40 * fire));
        c += mix(vec3(0.35, 0.16, 0.035) * fire, blue * 0.60, own) * halo;
        c = mix(c, vec3(0.10, 0.03, 0.08), 0.75 * ss(2.4, 1.6, sign_) * max(own, ss(0.03, 0.30, fire)));
        c = mix(c, mix(vec3(0.62, 0.13, 0.05), mix(vec3(1.0, 0.50, 0.12), vec3(1.0, 0.88, 0.55), ss(0.6, 1.0, fire)), ss(0.08, 0.5, fire)), ss(1.45, 0.85, sign_) * ss(0.03, 0.25, fire));
        c = mix(c, mix(vec3(0.08, 0.34, 0.80), vec3(0.86, 0.985, 1.0), ss(0.35, 0.95, own)), ss(1.6, 1.0, sign_) * ss(0.0, 0.30, own));
    }
    float track = abs(l - 56.6);
    if (track < 20.0) {
        // The minutes as light along the inner edge, pointed at both ends, and the spark: a drop with a tail
        float e = laid(turns, 355.0, 0.0, 0.0), wide = ss(0.0, 16.0, e), wave = fbm(q / l * 7.0 + 20.0);
        c = mix(c, vec3(0.05, 0.10, 0.24), smoothstep(2.6 + wave, 0.9, track));
        c = mix(c, mix(blue, vec3(0.86, 0.98, 1.0), smoothstep(1.7 * wide, 0.4 * wide, track)), ss(0.0, 2.0, e) * smoothstep((2.6 + wave) * wide, 0.9 * wide, track));
        c += blue * wide * 0.55 * exp(-track * track / 42.0);
        float ahead = (fract(turns - second / 60.0 + 0.5) - 0.5) * 355.0;
        float drop = (ahead > 0.0 ? length(vec2(track, ahead)) : track - 0.12 * ahead) + 1.6 * (wave - 0.5);
        c += step(0.0, second) * shine * 0.80 * exp(-drop * drop / 34.0);
        c = mix(c, vec3(1.0, 1.0, 0.96), step(0.0, second) * ss(3.9, 2.7, drop));
    }
    if (l < 47.5)
        c = heart(c, q, l);
    c += blue * 0.20 * exp(-pow(max(l - 40.0, 0.0), 2.0) / 700.0) * (s.y == GOLD ? 0.7 : 1.0);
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
