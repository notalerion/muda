// SPDX-License-Identifier: GPL-3.0-or-later
// A year as the drum of a music box: seven flats of enamel for the days of the week, 53 weeks along it, a ring of gold where a month
// begins. A day with work is a cut stone, the more the brighter. The great stone at its end is today; it lights with the tune.
// Below the drum the comb. Drawing: 700 x 232.
// Build: /usr/lib/qt6/bin/qsb --glsl "100 es,120,150" -o hex-drum.frag.qsb hex-drum.frag
#version 440
#extension GL_GOOGLE_include_directive : require

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float time;    // turns the light, in radians
    float drawing; // which of a few drawings
    float known;   // 0: no year yet, the drum is bare
    float play;    // the week that sounds, -1: none
    float burn;    // 0 to 1: how the great stone burns
    float pulse;   // 0 to 1: the light of today
    vec2 today;    // its week and its day
    vec2 point;    // the day under the pointer, -1: none
    vec2 size;
};
layout(binding = 1) uniform sampler2D source; // 53 x 7. Red: work, 0 to 1; green: a month begins; blue: the month is an odd one

#include "hex-lib.frag"

#define DRUM 5.0

const vec2 HERO = vec2(74.0, 104.0);
const float MIDX = 407.0, STEP = 10.0, MIDY = 105.0, R = 64.0, TURN = 0.30; // TURN: from flat to flat, in radians
const vec3 BLUE = vec3(0.16, 0.66, 1.0);

// The drum is round: what lies at its edges is farther away, and so nearer to the middle. a: from where it faces us, in radians
float swell(float a) {
    return 1.0 - 0.06 * (1.0 - cos(a));
}

float below(vec2 p) { // the plate with the words
    return cut(p - vec2(392.0, 209.0), vec2(236.0, 18.5), 12.0);
}

float plate(vec2 p) {
    float d = cut(p - vec2(382.0, 104.0), vec2(309.0, 84.0), 22.0);
    d = min(d, cut(p - vec2(392.0, 104.0), vec2(242.0, 92.0), 10.0));
    d = min(d, hexagon(p - HERO, 61.0));
    d = min(d, (abs(p.x - 682.0) + abs(p.y - 104.0) - 17.0) * 0.7071);
    return min(d, below(p));
}

vec2 shape(vec2 p) {
    float h = -hexagon(p - HERO, 61.0), low = -below(p), rim = low > 0.0 ? low : -plate(p);
    if (h > 0.0)
        return setting(p - HERO, h);
    if (rim < 0.0)
        return vec2(0.0);
    vec2 s = vec2(0.0, ENAMEL);
    if (low < 0.0 && p.y > MIDY - 55.8 && rim > 13.4)
        s = vec2(-4.0, p.y < MIDY + 55.8 ? DRUM : VOID);
    if (rim < 8.0)
        s = vec2(min(min(rim, 3.0), 8.0 - rim) * 1.2 + 2.0, GOLD);
    else if (rim > 11.0 && rim < 13.4 && low < 0.0)
        s = vec2(min(rim - 11.0, 13.4 - rim) + 1.0, GOLD);
    float line = 1.5 - abs(p.y - MIDY + 57.3); // over the drum, under the months
    if (line > 0.0 && rim > 11.0 && low < 0.0)
        s = vec2(line + 1.0, GOLD);
    // The point at the right end, with a small stone
    float gem = (abs(p.x - 689.0) + abs(p.y - 104.0) - 6.0) * 0.7071;
    if (gem < 2.6)
        s = gem > 0.0 ? vec2(4.0 - abs(gem - 1.3), GOLD) : vec2(4.0, STONE);
    return s;
}

// Sketched before the paint, and the shadow on the wall
vec4 wall(vec2 p, vec2 drawn) {
    float under = 0.0;
    for (int i = 0; i < 64; i++) {
        if (past(i, 6, p))
            break;
        vec4 k = i == 0 ? vec4(120.0, 7.0, 560.0, 5.0) : i == 1 ? vec4(6.0, 60.0, 4.0, 172.0) : i == 2 ? vec4(2.0, 66.0, 76.0, 20.0) : i == 3 ? vec4(630.0, 8.0, 700.0, 74.0) : i == 4 ? vec4(150.0, 229.5, 610.0, 229.0) : vec4(600.0, 226.0, 652.0, 186.0);
        under = max(under, pencil(p, k.xy, k.zw, 0.8, float(i) + 1.0));
    }
    float dark = smoothstep(9.0, 0.0, plate(drawn - vec2(0.0, 3.0)));
    return vec4(0.0, 0.0, 0.01, 0.62 * dark * dark) * (1.0 - under) + vec4(PENCIL, 1.0) * under;
}

vec3 drum(vec2 p, vec2 lamp) {
    float play = play + never(p), known = known + never(p);
    float turned = asin(clamp((p.y - MIDY) / R, -0.88, 0.88)), row = turned / TURN + 3.0, d = floor(clamp(row, -0.49, 6.49) + 0.5), a = (d - 3.0) * TURN;
    float x = (p.x - MIDX) / STEP / swell(turned) + 26.5, w = floor(x);
    vec4 cell = w < 0.0 || w > 52.0 ? vec4(0.0) : texture(source, (vec2(w, d) + 0.5) / vec2(53.0, 7.0)) * step(0.5, known);
    float up = p.y - MIDY - R * sin(a - 0.5 * TURN), down = MIDY + R * sin(a + 0.5 * TURN) - p.y, wear = noise(p * vec2(0.05, 0.4));

    // Each flat has its light: the second looks at the lamp, the last but one at the floor
    float lit = d < 0.5 ? 0.70 : d < 1.5 ? 1.0 : d < 2.5 ? 0.72 : d < 3.5 ? 0.46 : d < 4.5 ? 0.24 : d < 5.5 ? 0.06 : 0.14;
    vec3 c = enamel(p + vec2(0.0, 60.0 * d), lamp + vec2(0.0, 60.0 * d), 1.7 * lit + 0.22 - 0.35 * cell.b);
    c = mix(c, c * vec3(0.46, 0.50, 0.66), cell.b); // months in turn, light and dark
    float gloss = ss(0.56, 0.62, noise(vec2(p.x * 0.012 + 1.6 * sin(0.5 * time) + 40.0 * d, d)) * 0.75 + 0.35 * noise(vec2(p.x * 0.03, p.y * 0.9)));
    c = mix(c, vec3(0.36, 0.60, 0.92), 0.55 * gloss * ss(0.6, 1.0, lit) * ss(1.5, 3.0, up) * ss(1.5, 3.0, down));
    c = mix(c, vec3(0.34, 0.56, 0.86), (0.15 + 0.75 * lit) * ss(1.5, 0.6, up) * step(0.30, wear));
    c = mix(c, vec3(0.010, 0.010, 0.045), 0.80 * ss(1.4, 0.5, down));
    // The light of the stones under the glaze
    float near = known < 0.5 ? 0.0 : texture(source, vec2(x, row + 0.5) / vec2(53.0, 7.0)).r;
    c += BLUE * 0.42 * near * (0.25 + 0.75 * near);

    // Rings of gold: one where a month begins, broad ones at both ends
    float ring = cell.g > 0.5 ? (x - w) * STEP : 9.0, end = max(-x, x - 53.0) * STEP;
    if (ring < 3.0 || end > 0.0) {
        float shine = lit + 0.30 * (wear - 0.5);
        vec3 gold = mix(vec3(0.26, 0.14, 0.13), mix(vec3(0.74, 0.48, 0.18), vec3(1.0, 0.90, 0.62), ss(0.62, 0.70, shine)), ss(0.08, 0.30, shine));
        c = mix(c, vec3(0.012, 0.010, 0.040), 0.85 * ss(2.8, 1.8, ring));
        c = mix(c, gold, max(ss(1.5, 1.0, ring), ss(0.4, 0.9, end) * ss(5.0, 4.4, end)));
        c = mix(c, vec3(0.105, 0.045, 0.090), max(ss(0.6, 0.3, abs(end - 0.4)), end > 0.0 ? ss(1.0, 0.4, down) : 0.0));
    }
    if (w < 0.0 || w > 52.0)
        return c;

    // The day: an empty socket, or a stone
    vec2 here = p - vec2(MIDX + STEP * (w - 26.0) * swell(a) + 0.3, MIDY + R * sin(a));
    float v = cell.r, bend = 0.35 + 0.65 * cos(a), now = ss(0.6, 0.4, abs(w - play));
    bool come = w * 7.0 + d > today.x * 7.0 + today.y + 0.5; // it has not come yet
    vec2 half_ = vec2(2.8 + 1.6 * v, 4.5 + 3.5 * v) * vec2(1.0, bend), k = here / half_;
    float is = step(abs(w - today.x) + abs(d - today.y), 0.5) * step(0.5, known), pointed = step(abs(w - point.x) + abs(d - point.y), 0.5);
    c += BLUE * 0.40 * now * (0.3 + 0.7 * lit);
    if (v < 0.01) {
        float hole = length(here / vec2(1.0, bend));
        if (!come && known > 0.5) {
            c = mix(c, vec3(0.30, 0.48, 0.76) * (0.5 + 0.7 * lit), 0.8 * ss(2.0, 1.5, length((here - vec2(0.2, 0.7)) / vec2(1.0, bend))));
            c = mix(c, vec3(0.010, 0.012, 0.045), ss(1.9, 1.3, hole));
        }
    } else {
        // Its shadow on the flat, a setting of gold, then the stone: flats left, before us and right, a crown and a foot
        vec2 u = (here - vec2(1.4, 2.6)) / (half_ + 0.6);
        c = mix(c, vec3(0.008, 0.008, 0.040), 0.75 * ss(1.15, 0.75, max(abs(u.x), abs(u.y) + 0.42 * abs(u.x))));
        float edge = max(abs(k.x) - 1.0, (abs(k.y) + 0.45 * abs(k.x) - 1.0) * 1.3), tone = 0.17 + 0.52 * v + 0.35 * now + 0.20 * is * pulse;
        c = mix(c, k.x + 0.6 * k.y < -0.1 ? vec3(0.98, 0.80, 0.42) : vec3(0.46, 0.25, 0.14), ss(0.42, 0.22, edge));
        c = mix(c, vec3(0.012, 0.016, 0.080), ss(0.16, 0.02, edge));
        float side = k.x < -0.32 ? 0.20 : k.x < 0.36 ? 0.04 : -0.18;
        side += k.y < -0.42 + 0.30 * abs(k.x) ? 0.20 : k.y > 0.52 - 0.25 * abs(k.x) ? -0.12 : 0.0;
        c = mix(c, crystalTone(tone + side, 0.0), ss(0.06, -0.08, edge));
        c = mix(c, vec3(1.0), ss(0.45, 0.15, length((k - vec2(-0.36, -0.40)) * vec2(1.0, 0.8))) * (0.15 + 0.85 * v));
    }
    float frame = max(abs(here.x) - 4.4, abs(here.y) - 8.2 * bend);
    return mix(c, vec3(0.75, 0.95, 1.0), max(is * (0.45 + 0.55 * pulse), pointed) * ss(0.9, 0.4, abs(frame)));
}

vec4 paint(vec2 at_) {
    vec2 p = hand(at_ + 90.0, drawing) - 90.0;
    float rim = -plate(p), low = -below(p);
    if (rim < 0.0)
        return wall(at_, p);
    vec2 q = p - HERO;
    float h = -hexagon(q, 61.0), l = length(q), light = 0.5, brush = dabs(p, 16.0) - 0.5;
    vec2 lamp = h > 0.0 ? HERO + vec2(80.0 * sin(time), -62.0) : vec2(330.0 + 240.0 * sin(time), 6.0 + 14.0 * cos(time * 2.0));

    // The height here, a little to the right, a little down, and towards the lamp. In a loop, so that shape() is compiled once
    vec2 s = vec2(0.0);
    vec3 high = vec3(0.0), c;
    for (int i = 0; i < 64; i++) {
        if (past(i, 4, p))
            break;
        vec2 t = shape(p + (i == 0 ? vec2(0.0) : i == 1 ? vec2(0.6, 0.0) : i == 2 ? vec2(0.0, 0.6) : normalize(vec2(lamp.x - p.x, -120.0)) * 4.5));
        if (i == 0)
            s = t;
        high = i == 1 ? vec3(t.x, high.yz) : i == 2 ? vec3(high.x, t.x, high.z) : vec3(high.xy, t.x);
    }
    vec2 slope = clamp((high.xy - s.x) / 0.6, -1.6, 1.6);

    if (s.y == GOLD) {
        float a = atan(q.x, -q.y);
        vec4 m = metal(p, slope, lamp, h > 0.0 ? vec2(mod(a, 1.0471976) * 52.0 + floor(a / 1.0471976) * 90.0, h * 1.4) : abs(slope.x) > abs(slope.y) ? p.yx + 90.0 : p, 0.0);
        c = m.rgb;
        light = m.a;
    } else if (s.y == STONE) {
        vec2 g = (p - vec2(689.0, 104.0)) / 5.0;
        c = crystalTone(0.45 - 0.28 * sign(g.x) - 0.22 * sign(g.y) + 0.3 * step(length(g), 0.35), 0.0);
    } else if (s.y == DRUM) {
        c = drum(p, lamp);
    } else if (s.y == ENAMEL) {
        // Rays from the great stone, laid in two blues
        float ray = atan(abs(q.y), abs(q.x)) * 13.0 + 0.5, side = abs(fract(ray) - 0.5);
        c = enamel(p, lamp, mod(floor(ray), 2.0) < 1.0 ? 0.62 : 0.0);
        c = mix(c, vec3(0.200, 0.350, 0.560), 0.6 * ss(0.5 - 13.0 * (0.2 + 0.9 * noise(p * 0.05)) / l, 0.5, side) * step(0.45, noise(p * 0.03 + 9.0)));
        c = mix(c, vec3(0.022, 0.024, 0.070), 0.8 * ss(15.5, 14.5, (low > 0.0 ? low + 3.5 : rim) + 5.0 * brush));
    } else {
        c = mix(vec3(0.018, 0.024, 0.075), vec3(0.030, 0.080, 0.190), ss(0.50, 0.56, noise(p * vec2(0.03, 0.10))));
    }
    // The comb: steel in a bar of gold, a tooth for every week, the low notes long; the one that sounds is lifted and burns
    float along = (p.x - MIDX) / STEP / swell(1.05) + 26.5, week = floor(along);
    if (s.y == VOID && h < 0.0 && week >= -0.5 && week < 53.5) {
        float x = (along - week - 0.5) * STEP * swell(1.05), now = ss(0.6, 0.4, abs(week - play)), top = MIDY + 58.6 - 1.5 * now, foot = MIDY + 76.0 - 0.18 * along, tooth = max(abs(x) - 3.1, top - p.y);
        float shine = noise(vec2(week * 0.23, 2.0 + 2.0 * sin(0.5 * time))) + 0.12 * noise(vec2(p.x * 1.5, p.y * 0.2)); // some teeth take the light
        vec3 steel = mix(vec3(0.050, 0.060, 0.150), mix(vec3(0.130, 0.190, 0.350), vec3(0.330, 0.470, 0.680), ss(0.62, 0.68, shine)), ss(1.0, 0.5, x));
        steel = mix(steel, vec3(0.80, 0.92, 1.0), max(ss(-1.7, -2.2, x) * ss(0.36, 0.42, shine), ss(top + 1.9, top + 1.2, p.y)));
        if (week >= 0.0 && week < 53.0)
            c = mix(mix(c, vec3(0.008, 0.008, 0.035), ss(1.2, 0.3, tooth)), mix(steel, vec3(0.80, 0.98, 1.0), now), ss(0.3, -0.3, tooth)) + BLUE * 0.35 * now;
        float bar_ = p.y - foot;
        if (bar_ > -1.4) // its light edge, and a screw every seven teeth
            c = bar_ < 0.0 ? vec3(0.030, 0.014, 0.045) : bar_ < 1.5 ? vec3(0.96, 0.79, 0.42) : mix(mix(vec3(0.33, 0.19, 0.14), vec3(0.60, 0.38, 0.15), ss(0.45, 0.52, noise(vec2(p.x * 0.05, p.y * 0.7)))), vec3(0.05, 0.02, 0.06), step(length(vec2((along - 7.0 * floor(along / 7.0) - 3.5) * STEP, bar_ - 4.2)), 1.5));
    }
    float shadow = ss(1.3, 1.9, high.z - s.x + 1.6 * brush) * (s.y == DRUM ? 0.75 : 1.0);
    c = mix(c, c * vec3(0.42, 0.34, 0.56), shadow * 0.9);
    c = mix(c, s.y == GOLD ? vec3(0.105, 0.045, 0.090) : vec3(0.012, 0.012, 0.050), contour(p, s, clamp(1.12 - 1.5 * light + 0.4 * shadow, 0.0, 1.0), drawing) * 0.94);

    // The great stone, and light round it as far as the year has played
    if (h > 0.0) {
        float track = abs(h - 15.2), on = play + never(p) < 0.0 ? 1.0 : ss(0.004, -0.004, fract(atan(q.x, -q.y) / 6.2831853) - (play + 1.0) / 53.0);
        if (s.y != GOLD)
            c = mix(c, mix(vec3(0.03, 0.10, 0.22), mix(BLUE, vec3(0.92, 0.98, 1.0), smoothstep(1.4, 0.3, track)), on * (0.45 + 0.55 * burn)), smoothstep(2.2, 0.8, track));
        c += BLUE * on * 0.40 * exp(-track * track / 26.0) * (0.4 + 0.6 * burn) + BLUE * 0.16 * exp(-l / 30.0);
        if (h > 21.0) {
            c += BLUE * (0.10 + 0.30 * burn);
            vec4 stone = crystal(q, 43.0, 0.0, known + never(p) > 0.5 ? 1.0 : 0.0, 0.0, time, drawing);
            c = mix(c, stone.rgb, stone.a) + vec3(0.30, 0.42, 0.45) * burn * exp(-l * l / 900.0) * step(0.5, known);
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
