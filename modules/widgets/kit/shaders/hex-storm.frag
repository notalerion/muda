// SPDX-License-Identifier: GPL-3.0-or-later
// A storm glass: a vessel between two caps of brass, in which crystals grow, one thicket an hour, as high as rain is likely. Where
// a storm comes they are violet, and lightning strikes them. Dry it holds seeds, motes and slow swirls. The hours stand on the
// plate below. Drawing: 660 x 228.
// Build: /usr/lib/qt6/bin/qsb --glsl "100 es,120,150" -o hex-storm.frag.qsb hex-storm.frag
#version 440
#extension GL_GOOGLE_include_directive : require

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float time;    // turns the light and the liquid, in radians, two turns; all that moves comes back to where it began
    float drawing; // which of a few drawings
    float known;   // 0: no forecast, the glass is only drawn
    float flash;   // 0 to 1: lightning
    float bolt;    // the hour it strikes, -1: none
    float count;   // hours to show, 1 to 8, or days
    vec4 rainA;    // the chance of rain, hour by hour, 0 to 1
    vec4 rainB;
    vec4 warmA;    // how warm, 0 frost to 1 heat
    vec4 warmB;
    vec4 stormA;   // 1: a storm
    vec4 stormB;
    vec2 size;
};

#include "hex-lib.frag"

const vec2 MID = vec2(330.0, 84.0);
const vec3 BLUE = vec3(0.16, 0.66, 1.0);

float of(vec4 a, vec4 b, float i) {
    vec4 unit = vec4(equal(vec4(mod(i, 4.0)), vec4(0.0, 1.0, 2.0, 3.0)));
    return dot(i < 4.0 ? a : b, unit) * step(0.0, i) * step(i, 7.0);
}

// Half the height of the glass: blown, so a little wider in the middle
float tall(float x) {
    x = (x - MID.x) / 208.0;
    return 61.0 - 8.0 * x * x;
}

// How far from the middle along the glass. What goes round it is seen as a bow: at the edges it is farther away
float bow(vec2 a) {
    float y = min(1.0, abs(a.y) / 72.0);
    return a.x / (1.0 - 0.07 * (1.0 - sqrt(1.0 - y * y)));
}

// Half the height of the caps, turned in steps from the glass to the setting; 0: a groove
float step_(float x) {
    return x < 206.0 ? 0.0 : x < 221.0 ? 68.0 : x < 223.5 ? 57.0 : x < 235.0 ? 60.0 : x < 237.5 ? 48.0 : x < 252.0 ? 51.0 : 0.0;
}

float base(vec2 p) { // the plate below
    return min(cut(p - vec2(330.0, 184.0), vec2(236.0, 31.0), 15.0), cut(p - vec2(330.0, 184.0), vec2(182.0, 37.0), 8.0));
}

// Everything, for the shadow on the wall
float whole(vec2 p) {
    vec2 a = vec2(abs(p.x - MID.x), p.y - MID.y);
    float d = min(base(p), hexagon(a - vec2(268.0, 0.0), 44.0));
    float x = bow(a);
    d = min(d, max(abs(x - 229.0) - 23.0, abs(a.y) - (x < 221.0 ? 68.0 : x < 235.0 ? 60.0 : 51.0)));
    return min(d, max(x - 210.0, abs(a.y) - tall(p.x)));
}

vec2 shape(vec2 p) {
    vec2 a = vec2(abs(p.x - MID.x), p.y - MID.y), g = a - vec2(268.0, 0.0);
    float h = -hexagon(g, 44.0);
    if (h > 0.0) {
        vec2 s = setting(g * 1.39, h * 1.39);
        return vec2(s.x * 0.72 + 44.0, s.y);
    }
    vec2 s = vec2(0.0);
    float rim = -base(p);
    if (rim > 0.0) {
        s = vec2(0.0, ENAMEL);
        if (rim < 7.0)
            s = vec2(min(min(rim, 2.8), 7.0 - rim) * 1.2 + 44.0, GOLD); // before the caps
        else if (rim > 9.6 && rim < 11.6)
            s = vec2(min(rim - 9.6, 11.6 - rim) + 1.0, GOLD);
    }
    // The caps, turned, and a thin ring round the glass
    float x = bow(a), r = step_(x), band = max(abs(x - 200.0) - 2.6, abs(a.y) - tall(p.x) - 2.0);
    if (rim > 0.0)
        r = 0.0;
    if (abs(a.y) < r) {
        float side = r > 65.0 ? min(x - 206.0, 221.0 - x) : r > 59.0 ? min(x - 223.5, 235.0 - x) : r > 50.0 && r < 52.0 ? min(x - 237.5, 252.0 - x) : 0.0;
        s = vec2(min(min(side, r - abs(a.y)), 2.6) * 1.4 + 0.60 * sqrt(r * r - a.y * a.y) + 2.0, GOLD);
        if (r > 65.0)
            s.x -= 2.4 * smoothstep(1.2, 0.3, abs(x - 217.0)) + 1.6 * smoothstep(1.0, 0.3, abs(x - 210.5));
        else if (r > 59.0) // fluted
            s.x -= 2.6 * smoothstep(0.20, 0.06, abs(fract(asin(a.y / r) * 3.4 + 0.5) - 0.5)) * step(1.5, side);
    } else if (band < 0.0 && rim < 0.0)
        s = vec2(min(-band, 1.6) * 1.4 + 0.60 * sqrt(max(0.0, 4200.0 - a.y * a.y)), GOLD);
    // The clasp under the glass, with a small stone
    float clasp = cut(p - vec2(330.0, 148.0), vec2(30.0, 10.0), 7.0), gem = (abs(p.x - 330.0) * 0.8 + abs(p.y - 148.0) - 6.0) * 0.78;
    if (clasp < 0.0)
        s = vec2(min(-clasp, 3.0) * 1.3 + 4.0, GOLD);
    if (gem < 2.4)
        s = gem > 0.0 ? vec2(7.0 - abs(gem - 1.2), GOLD) : vec2(6.0, STONE);
    return s;
}

vec4 wall(vec2 p, vec2 drawn) {
    float under = 0.0;
    for (int i = 0; i < 64; i++) {
        if (past(i, 6, p))
            break;
        vec4 k = i == 0 ? vec4(70.0, 17.0, 610.0, 14.0) : i == 1 ? vec4(8.0, 40.0, 6.0, 132.0) : i == 2 ? vec4(4.0, 78.0, 66.0, 14.0) : i == 3 ? vec4(596.0, 12.0, 658.0, 84.0) : i == 4 ? vec4(110.0, 224.0, 560.0, 223.0) : vec4(548.0, 226.0, 600.0, 172.0);
        under = max(under, pencil(p, k.xy, k.zw, 0.8, float(i) + 11.0));
    }
    float dark = smoothstep(9.0, 0.0, whole(drawn - vec2(0.0, 3.0)));
    return vec4(0.0, 0.0, 0.01, 0.62 * dark * dark) * (1.0 - under) + vec4(PENCIL, 1.0) * under;
}

// A crystal with six sides, three of them seen, and its point. b: its foot, t: its tip, wide: half
void prism(inout vec3 c, vec2 p, vec2 b, vec2 t, float wide, float seed, float glow, float bad) {
    vec2 d = t - b;
    float len = length(d);
    d /= len;
    float u = dot(p - b, d), s = dot(p - b, vec2(-d.y, d.x)), crown = min(0.42 * len, 1.7 * wide), left = len - u;
    float half_ = wide * (left < crown ? left / crown : 0.84 + 0.16 * u / max(1.0, len - crown));
    float in_ = min(half_ - abs(s), min(u + 3.0, left));
    if (in_ < -2.0)
        return;
    float k = s / max(0.1, half_), top = left - crown + (abs(k - 0.06) - 0.45) * 0.55 * wide; // below 0: on the crown
    float hair = noise(vec2(s * 0.9 + seed * 7.0, u * 0.05)) - 0.5;
    float tone = (k < -0.30 ? 0.60 : k < 0.44 ? 0.40 : 0.14) + (top < 0.0 ? 0.24 : 0.0) + 0.16 * (hash(vec2(seed, k < -0.30 ? 1.0 : k < 0.44 ? 2.0 : 3.0)) - 0.5) + 0.22 * hair + glow;
    vec3 col = crystalTone(tone, bad);
    // Edges: white where the light takes them
    col = mix(col, vec3(0.90, 0.98, 1.0), 0.85 * ss(0.9, 0.3, abs(k + 0.30) * half_) * step(-0.12, hair));
    col = mix(col, vec3(0.75, 0.93, 1.0), 0.7 * ss(0.9, 0.3, abs(top)) * step(k, 0.5));
    col = mix(col, crystalTone(0.04, bad), 0.7 * ss(0.8, 0.3, abs(k - 0.44) * half_));
    c = mix(c, vec3(0.010, 0.020, 0.090), 0.8 * ss(-1.6, -0.4, in_));
    c = mix(c, col, ss(-0.3, 0.4, in_));
}

// What is in the glass. p: the place on it, half_: half its height there
vec3 inside_(vec2 p, float half_) {
    float known = known + never(p), y = (p.y - MID.y) / half_, edge = half_ * (1.0 - abs(y));
    // Through round glass things look bigger in the middle; its wall shows them once more, the other way round
    vec2 q = vec2(p.x, MID.y + half_ * y * (0.88 + 0.12 * y * y));
    if (edge < 6.5)
        q.y = MID.y + sign(y) * (half_ - 13.0 - 1.5 * (6.5 - edge));
    float last = count - 1.0, column = 396.0 / count, from = MID.x - 198.0, x = (q.x - from) / column, id = floor(x), f = clamp(x - 0.5, 0.0, last), i0 = floor(f), i1 = min(last, i0 + 1.0), t = smoothstep(0.0, 1.0, f - i0);
    float wet = mix(of(rainA, rainB, i0), of(rainA, rainB, i1), t), warm = mix(of(warmA, warmB, i0), of(warmA, warmB, i1), t);

    float burst = flash * (0.25 + 0.75 * exp(-(x - bolt - 0.5) * (x - bolt - 0.5) / 3.0)); // light of the lightning, less far from it

    // The liquid turns slowly: broad tones, thin bright threads between them
    vec2 way = vec2(cos(time), sin(time)), bent = vec2(noise(q * vec2(0.012, 0.020) + 2.2 * way), noise(q * vec2(0.012, 0.020) + 31.0 - 1.9 * way)) - 0.5;
    vec2 flow = q * vec2(0.013, 0.030) + 2.6 * bent + vec2(0.9 * way.x, 9.0);
    float n = noise(flow) * 0.65 + noise(flow * 2.3 + 5.0) * 0.35, thread = noise(flow * 1.5 + 20.0);
    float dab = dabs(q, 30.0) - 0.5, v = 0.50 + 0.95 * (n - 0.5) - 0.20 * y + 0.18 * dab - 0.14 * wet + 0.45 * burst;
    vec3 c = mix(vec3(0.014, 0.026, 0.090), vec3(0.022, 0.080, 0.230), ss(0.26, 0.31, v));
    c = mix(c, vec3(0.032, 0.175, 0.420), ss(0.47, 0.52, v));
    c = mix(c, vec3(0.070, 0.350, 0.660), ss(0.66, 0.71, v));
    c = mix(c, vec3(0.200, 0.620, 0.900), 0.8 * ss(0.030, 0.012, abs(thread - 0.5)) * ss(0.40, 0.60, v));
    // Where it will rain clouds hang under the surface
    float cloud = ss(0.52, 0.58, noise(q * vec2(0.022, 0.060) + 0.8 * way + 3.0) + 0.45 * (wet - 0.5) - 0.012 * (q.y - MID.y + 18.0) + 0.12 * dab);
    c = mix(c, mix(vec3(0.200, 0.270, 0.440), vec3(0.480, 0.570, 0.740), ss(0.50, 0.60, n + 0.5 * burst)), 0.85 * cloud * ss(0.10, 0.45, wet));
    // Light from the ground, cold or warm
    c += mix(vec3(0.05, 0.26, 0.42), vec3(0.42, 0.20, 0.05), ss(0.45, 0.85, warm)) * 0.75 * exp((q.y - MID.y - half_) / 15.0);

    c += mix(BLUE, vec3(0.75, 0.25, 0.95), mix(of(stormA, stormB, i0), of(stormA, stormB, i1), t)) * 0.30 * wet * exp(-pow((q.y - MID.y - 22.0) / 34.0, 2.0));

    // Motes, some nearer than others, that rise and glint
    for (int i = 0; i < 64; i++) {
        if (past(i, 2, p))
            break;
        float far = float(i), rows = 14.0 + 16.0 * far; // so many pass in the two turns
        vec2 m = q / (23.0 - 7.0 * far) + vec2(0.0, rows * time / 12.5663706), in_ = fract(m), cell = vec2(floor(m.x), mod(floor(m.y), rows)), at = vec2(hash(cell + 3.0 + 40.0 * far), hash(cell + 57.0)) * 0.7 + 0.15;
        float glint = hash(cell + 11.0) * (0.55 + 0.45 * sin(9.0 * time + 40.0 * hash(cell + 5.0)));
        vec2 star = abs(in_ - at) * (23.0 - 7.0 * far);
        c += vec3(0.55, 0.85, 1.0) * ss(0.25, 0.7, glint) * ss(2.1 - 0.6 * far, 0.5, star.x + star.y);
    }
    if (known < 0.5)
        return sketch(p, 0.0, 0.35, drawing);

    // The ground is a crust of seeds; on it the thickets: two behind, the great one, two small before it
    float crust = q.y - (MID.y + half_ - 15.0 - 4.0 * noise(vec2(q.x * 0.10, 4.0)) - 3.0 * noise(vec2(q.x * 0.33, 7.0)));
    c = mix(c, crystalTone(0.16 + 0.34 * dabs(q * vec2(1.0, 1.6), 9.0) + 0.02 * (6.0 - crust), 0.0), ss(-0.4, 0.4, crust));
    for (int i = 0; i < 64; i++) {
        if (past(i, 15, p))
            break;
        float hour = id + floor(float(i) / 5.0) - 1.0, k = mod(float(i), 5.0), rain = of(rainA, rainB, hour), h1 = hash(vec2(hour, k + 2.0)), h2 = hash(vec2(hour, k + 9.0));
        if (hour < 0.0 || hour > last)
            continue;
        float m = k < 0.5 ? -1.0 : k < 1.5 ? 1.0 : k < 2.5 ? 0.12 * (h1 - 0.5) : k < 3.5 ? -1.5 : 1.4, big = k < 2.0 ? 0.64 : k < 3.0 ? 1.0 : 0.36;
        float high = (13.0 + 62.0 * pow(rain, 0.85)) * big * (0.85 + 0.3 * h1), wide = (3.2 + 7.6 * sqrt(rain)) * (0.45 + 0.55 * big) * (0.9 + 0.2 * h2);
        vec2 b = vec2(from + column * (hour + 0.5) + m * (5.0 + 7.0 * rain), MID.y + tall(q.x) - 14.0 + 1.5 * step(2.5, k));
        prism(c, q, b, b + vec2(m * high * 0.26 + 4.0 * (h2 - 0.5), -high), wide, hour * 5.0 + k, 0.10 * rain + 0.40 * flash * step(abs(hour - bolt), 0.5), 0.75 * of(stormA, stormB, hour));
    }

    // Lightning strikes into them; between two strokes its trace is still there
    if (of(stormA, stormB, id) > 0.5) {
        float seg = q.y / 10.0 + 0.37 * id, low = floor(seg), dx = q.x - from - column * (id + 0.5), now = flash * step(abs(id - bolt), 0.5);
        float zig = mix(hash(vec2(low, id)), hash(vec2(low + 1.0, id)), seg - low) - 0.5, zag = mix(hash(vec2(low, id + 20.0)), hash(vec2(low + 1.0, id + 20.0)), seg - low) - 0.5;
        float off = min(abs(dx + 4.0 - 26.0 * zig), abs(dx - 20.0 * zag - 0.45 * (q.y - MID.y + 10.0)) + (q.y > MID.y - 10.0 ? 0.6 : 20.0)), on = ss(MID.y - 33.0, MID.y - 30.0, q.y) * ss(MID.y + 40.0, MID.y + 20.0, q.y);
        c += vec3(0.45, 0.35, 1.0) * (0.10 + now) * exp(-off * off / 36.0) * ss(MID.y - 44.0, MID.y - 14.0, q.y) * ss(MID.y + 46.0, MID.y + 16.0, q.y);
        c = mix(c, vec3(0.93, 0.95, 1.0), ss(1.0 + 0.8 * now, 0.4, off) * (0.55 + 0.45 * now) * on);
    }
    return c;
}

vec3 vessel(vec2 p, float brush) {
    vec2 a = vec2(abs(p.x - MID.x), p.y - MID.y);
    float half_ = tall(p.x), y = a.y / half_, edge = half_ * (1.0 - abs(y)), end = 206.0 - bow(a), x = bow(a) * sign(p.x - MID.x); // x: along the glass, unbent
    vec3 c = inside_(p, half_);
    // The surface, seen a little from above, and air over it
    float level = MID.y - 31.0 + 1.0 * sin(p.x * 0.02 + 6.0 * time), back = level - 6.0 * sqrt(max(0.0, 1.0 - x * x / 44000.0)), wave = noise(vec2(p.x * 0.03 + 3.0 * sin(time), p.y * 0.5));
    c = mix(c, c * 0.28 + mix(vec3(0.016, 0.026, 0.075), vec3(0.040, 0.090, 0.200), ss(0.45, 0.52, wave)), ss(0.4, -0.4, p.y - back));
    c = mix(c, mix(vec3(0.060, 0.260, 0.500), vec3(0.34, 0.72, 0.95), step(0.58, wave)), 0.75 * ss(-0.4, 0.4, p.y - back) * ss(0.4, -0.4, p.y - level));
    c = mix(c, vec3(0.74, 0.95, 1.0), ss(1.0, 0.4, abs(p.y - level)) * step(0.30, noise(vec2(p.x * 0.05, 5.0))));

    // The glass is thick: dark wall, a line of light on its outer and one on its inner side. What stands behind the ends is gold
    float broken = noise(vec2(p.x * 0.028, 7.0 * sign(y)));
    c = mix(c, c * vec3(0.20, 0.27, 0.50) + vec3(0.0, 0.010, 0.040), 0.90 * ss(10.5, 9.4, edge + 1.5 * brush));
    c = mix(c, mix(c, y < 0.0 ? vec3(0.30, 0.62, 0.90) : vec3(0.16, 0.42, 0.86), 0.75), ss(0.9, 0.3, abs(edge - 9.6)) * step(0.42, broken));
    c = mix(c, y < 0.0 ? vec3(0.80, 0.95, 1.0) : vec3(0.28, 0.62, 1.0), ss(1.7, 0.9, abs(edge - 2.8)) * step(0.30, broken));
    c = mix(c, c * vec3(0.25, 0.26, 0.42), 0.85 * ss(20.0, 5.0, end + 8.0 * brush));
    c += vec3(0.62, 0.34, 0.09) * ss(5.0, 2.0, end + 2.0 * brush) * (1.0 - 0.7 * abs(y)) + vec3(0.12, 0.40, 0.62) * ss(1.6, 0.6, abs(end - 9.5)) * (0.9 - abs(y));
    // A window in it, bent as the glass is, and a long thin light below
    float hairs = noise(vec2(p.y * 1.2, p.x * 0.02)), pane = min(x + 178.0 - 10.0 * hairs, 96.0 - x - 80.0 * hairs), bars = min(abs(x + 104.0), abs(x + 18.0));
    float window_ = ss(0.0, 4.0, pane) * ss(1.8, 2.8, bars) * ss(0.6, -0.4, abs(y + 0.70) * half_ - 5.0 - 1.2 * noise(vec2(p.x * 0.02, 1.0)));
    c = mix(c, x > -104.0 && x < -18.0 ? vec3(0.78, 0.95, 1.0) : vec3(0.42, 0.74, 0.98), window_ * (x < -18.0 ? 0.80 : 0.50));
    c = mix(c, vec3(0.55, 0.86, 1.0), 0.65 * ss(1.6, 0.4, abs(y - 0.70) * half_ - 0.6 * hairs) * ss(0.0, 40.0, min(x + 40.0, 186.0 - x)) * step(0.32, noise(p * vec2(0.03, 0.8))));
    return c;
}

vec4 paint(vec2 at_) {
    vec2 p = hand(at_ + 60.0, drawing) - 60.0, a = vec2(abs(p.x - MID.x), p.y - MID.y), g = a - vec2(268.0, 0.0);
    if (whole(p) > 0.0)
        return wall(at_, p);
    float h = -hexagon(g, 44.0), l = length(g), rim = -base(p), light = 0.5, side_ = p.x < MID.x ? -1.0 : 1.0, brush = dabs(p, 16.0) - 0.5;
    vec2 lamp = h > 0.0 || (a.x > 190.0 && rim < 0.0) ? vec2(MID.x + side_ * 268.0 + 60.0 * sin(time), 24.0) : vec2(330.0 + 200.0 * sin(time), 100.0);

    vec2 s = vec2(0.0);
    vec3 high = vec3(0.0), c = vec3(0.0);
    for (int i = 0; i < 64; i++) { // in a loop, so that shape() is compiled once
        if (past(i, 4, p))
            break;
        vec2 t = shape(p + (i == 0 ? vec2(0.0) : i == 1 ? vec2(0.6, 0.0) : i == 2 ? vec2(0.0, 0.6) : normalize(vec2(lamp.x - p.x, -120.0)) * 4.5));
        if (i == 0)
            s = t;
        high = i == 1 ? vec3(t.x, high.yz) : i == 2 ? vec3(high.x, t.x, high.z) : vec3(high.xy, t.x);
    }
    vec2 slope = clamp((high.xy - s.x) / 0.6, -1.6, 1.6);
    bool turned = h < 0.0 && rim < 0.0 && s.y == GOLD && a.x > 180.0; // the caps

    if (s.y == GOLD) {
        float turn_ = atan(g.x, -g.y), fall = asin(clamp(a.y / max(1.0, max(tall(p.x) + 2.0, step_(bow(a)))), -1.0, 1.0));
        fall += 0.22 * brush;
        if (turned) // round: one narrow light above, dark below, a last light from the city under it
            slope.y = 1.35 * exp(-pow((fall + 0.72) / 0.12, 2.0)) - 0.5 * ss(-0.95, -1.15, fall) - 0.45 * ss(-0.36, -0.28, fall) - 0.3 * ss(0.12, 0.2, fall) - 0.2 * ss(0.62, 0.7, fall) - 0.4 * ss(1.02, 1.1, fall);
        vec4 m = metal(p, slope, lamp, h > 0.0 ? vec2(mod(turn_, 1.0471976) * 40.0 + floor(turn_ / 1.0471976) * 90.0, h * 1.6) : turned ? vec2(p.y * 0.6 + 40.0, bow(a) * 1.3) : p, turned ? 0.55 : 0.0);
        c = m.rgb;
        light = m.a;
    } else if (s.y == STONE) {
        vec2 k = vec2((p.x - 330.0) * 0.8, p.y - 148.0) / 5.0;
        c = crystalTone(0.45 - 0.28 * sign(k.x) - 0.22 * sign(k.y) + 0.3 * step(length(k), 0.35) + 0.3 * flash, 0.0);
    } else if (s.y == ENAMEL) {
        vec2 q = p - vec2(330.0, 148.0);
        float ray = atan(abs(q.y), abs(q.x)) * 13.0 + 0.5, side = abs(fract(ray) - 0.5);
        c = enamel(p, lamp, mod(floor(ray), 2.0) < 1.0 ? 0.75 : 0.0);
        c = mix(c, vec3(0.200, 0.350, 0.560), 0.7 * ss(0.5 - 13.0 * (0.2 + 0.9 * noise(p * 0.05)) / length(q), 0.5, side) * step(0.42, noise(p * 0.03 + 9.0)) * ss(30.0, 80.0, length(q)));
        c = mix(c, vec3(0.022, 0.024, 0.070), 0.8 * ss(13.5, 12.6, rim + 4.0 * brush));
    } else if (s.y == VOID) {
        c = mix(vec3(0.018, 0.024, 0.075), vec3(0.030, 0.080, 0.190), ss(0.50, 0.56, noise(p * vec2(0.03, 0.10))));
    } else
        c = vessel(p, brush);
    float shadow = ss(1.3, 1.9, high.z - s.x + 1.6 * brush) * (s.y == 0.0 ? 0.0 : 0.9);
    c = mix(c, c * vec3(0.42, 0.34, 0.56), shadow);
    c = mix(c, s.y == GOLD ? vec3(0.105, 0.045, 0.090) : vec3(0.012, 0.012, 0.050), contour(p, s, clamp(1.12 - 1.5 * light + 0.4 * shadow, 0.0, 1.0), drawing) * 0.94);

    // The stones at both ends, and the light round them
    if (h > 0.0) {
        float track = abs(h * 1.39 - 15.2);
        if (s.y != GOLD)
            c = mix(c, mix(BLUE, vec3(0.92, 0.98, 1.0), smoothstep(1.4, 0.3, track)) * (0.55 + 0.45 * flash), smoothstep(2.4, 0.8, track));
        c += BLUE * (0.18 + 0.4 * flash) * exp(-track * track / 30.0) + BLUE * 0.16 * exp(-l / 24.0);
        if (h * 1.39 > 21.0) {
            vec4 stone = crystal(g, 30.5, 3.0, known + never(p) > 0.5 ? 1.0 : 0.0, 0.0, time, drawing);
            c = mix(c + BLUE * 0.15, stone.rgb, stone.a) + vec3(0.40, 0.50, 0.52) * flash * exp(-l * l / 500.0);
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
