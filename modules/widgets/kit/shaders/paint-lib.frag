// SPDX-License-Identifier: GPL-3.0-or-later
// Paint, chalk and spray of the undercity, for the paint-*.frag that include this file. Not a shader by itself.
// The one that includes it has the numbers `boil`, `coat` and `main_`. Colours are laid over what is there with lay()

// Some drivers build the shader anew, for a second or more, for each value of a number that alone decides a branch: so no
// number does it alone. Always 0
float never(vec2 p) {
    return step(1e6, abs(p.x));
}

float hash(vec2 p) {
    vec3 q = fract(vec3(p.xyx) * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}

float noise(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0)), f.x), f.y);
}

void lay(inout vec4 c, vec3 colour, float a) {
    c = vec4(colour * a + c.rgb * (1.0 - a), a + c.a * (1.0 - a));
}

// One stroke from a to b, bent aside by `bend`. x: how much it covers, y: tone of the hairs, 0 to 1. dry: how soon the paint runs out, 0 to 1
vec2 stroke(vec2 p, vec2 a, vec2 b, float wide, float dry, float seed, float bend) {
    vec2 d = b - a;
    float len = length(d);
    d /= len;
    vec2 q = vec2(dot(p - a, d), dot(p - a, vec2(-d.y, d.x)));
    if (q.x < -wide * 1.5 || q.x > len + wide * 1.5 || abs(q.y) > wide * 1.7 + abs(bend))
        return vec2(0.0);
    float t = q.x / len;
    q.y -= bend * 4.0 * t * (1.0 - t);
    q.y += (noise(vec2(q.x * 0.018, seed)) - 0.5) * wide * 0.7;                       // the arm is not a ruler
    float w = wide * (0.84 + 0.30 * noise(vec2(q.x * 0.03 + 9.0, seed)) - 0.16 * t);  // nor does it press evenly
    float s = q.y / w;
    float hair = noise(vec2(s * 7.0 + seed * 3.0, q.x * 0.012 + seed)) * 0.6 + noise(vec2(s * 19.0, q.x * 0.03 + seed)) * 0.4;
    // Ends: each hair starts and stops where it likes
    float ends = min(q.x + wide * (0.15 + 0.55 * hair), len + wide * (0.75 * hair - 0.1) - q.x);
    float side = (1.0 - abs(s)) * w - 1.6 * noise(vec2(q.x * 0.22, seed + sign(s))) - 0.9 * noise(vec2(q.x * 0.9, seed + 4.0));
    float full = smoothstep(-0.5, 0.7, min(ends, side));
    float load = 1.0 - dry * smoothstep(0.35, 1.05, t) - 0.35 * dry * smoothstep(0.6, 1.0, abs(s));
    float wall = noise(p * 0.55) * 0.6 + noise(p * 1.3) * 0.4;                         // the wall shows through at its pits
    full *= smoothstep(0.0, 0.10, load - 0.72 * hair - 0.28 * wall + 0.12);
    return vec2(full, 0.25 + 0.75 * hair);
}

// Chalk and wax: thin, and full of holes
float crayon(vec2 p, vec2 a, vec2 b, float wide, float seed, float bend) {
    vec2 d = b - a;
    float t = clamp(dot(p - a, d) / dot(d, d), 0.0, 1.0);
    vec2 n = normalize(vec2(-d.y, d.x));
    vec2 off = p - a - d * t - n * (bend * 4.0 * t * (1.0 - t) + 3.0 * (noise(vec2(t * length(d) * 0.045, seed + 2.0)) - 0.5));
    float w = wide * (0.65 + 0.7 * noise(vec2(t * length(d) * 0.05, seed)));
    float grain = noise(p * 1.1 + seed) * 0.55 + noise(p * 0.5) * 0.45;
    return smoothstep(0.6, -0.6, length(off) - w) * smoothstep(0.24, 0.40, grain + 0.18 * (1.0 - length(off) / w));
}

float loop_(vec2 p, vec2 c, float r, float wide, float seed) {
    vec2 q = p - c;
    float a = atan(q.y, q.x);
    float w = wide * (0.65 + 0.7 * noise(vec2(a * 2.0 + 7.0, seed)));
    float grain = noise(p * 1.1 + seed) * 0.55 + noise(p * 0.5) * 0.45;
    return smoothstep(0.6, -0.6, abs(length(q) - r * (0.94 + 0.12 * noise(vec2(a + 8.0, seed)))) - w) * smoothstep(0.24, 0.42, grain + 0.12);
}

// Paint from a can: dots, thick in the middle
float spray(vec2 p, vec2 c, float r, float seed) {
    float l = length(p - c) / r, d = exp(-l * l * 2.2), a = 0.0;
    for (int k = 0; k < 2; k++) {
        float s = k == 0 ? 2.6 : 5.0;
        vec2 cell = floor(p / s + seed), f = fract(p / s + seed) - 0.5;
        float h = hash(cell + seed * 7.0);
        vec2 at = (vec2(hash(cell + 3.0), hash(cell + 5.0)) - 0.5) * 0.6;
        a = max(a, step(h, d * (k == 0 ? 0.9 : 0.30)) * smoothstep(0.42, 0.18, length(f - at)));
    }
    return max(a, smoothstep(0.55, 1.0, d) * 0.85);
}

// The strokes a numeral is made of, as a hand would put them: from, to
vec4 part(float n, int k) {
    if (n < 0.5)
        return k == 0 ? vec4(0.06, -0.50, -0.29, -0.12) : k == 1 ? vec4(-0.29, -0.22, -0.20, 0.44) : k == 2 ? vec4(-0.26, 0.40, 0.20, 0.47) : k == 3 ? vec4(0.14, 0.52, 0.31, -0.14) : k == 4 ? vec4(0.33, -0.05, -0.08, -0.49) : vec4(9.0);
    if (n < 1.5)
        return k == 0 ? vec4(-0.24, -0.22, 0.10, -0.50) : k == 1 ? vec4(0.07, -0.54, 0.02, 0.50) : k == 2 ? vec4(-0.24, 0.47, 0.28, 0.43) : vec4(9.0);
    if (n < 2.5)
        return k == 0 ? vec4(-0.31, -0.27, -0.02, -0.50) : k == 1 ? vec4(-0.06, -0.49, 0.29, -0.22) : k == 2 ? vec4(0.29, -0.29, -0.28, 0.44) : k == 3 ? vec4(-0.33, 0.41, 0.35, 0.46) : vec4(9.0);
    if (n < 3.5)
        return k == 0 ? vec4(-0.29, -0.44, 0.28, -0.48) : k == 1 ? vec4(0.26, -0.50, -0.07, -0.09) : k == 2 ? vec4(-0.10, -0.12, 0.30, 0.16) : k == 3 ? vec4(0.30, 0.09, -0.31, 0.49) : vec4(9.0);
    if (n < 4.5)
        return k == 0 ? vec4(0.04, -0.52, -0.30, 0.14) : k == 1 ? vec4(-0.35, 0.13, 0.36, 0.09) : k == 2 ? vec4(0.15, -0.28, 0.10, 0.52) : vec4(9.0);
    if (n < 5.5)
        return k == 0 ? vec4(-0.22, -0.52, -0.26, -0.04) : k == 1 ? vec4(-0.26, -0.45, 0.31, -0.49) : k == 2 ? vec4(-0.29, -0.09, 0.30, 0.13) : k == 3 ? vec4(0.29, 0.05, -0.31, 0.49) : vec4(9.0);
    if (n < 6.5)
        return k == 0 ? vec4(0.17, -0.53, -0.28, 0.08) : k == 1 ? vec4(-0.29, -0.02, -0.17, 0.46) : k == 2 ? vec4(-0.22, 0.45, 0.27, 0.40) : k == 3 ? vec4(0.24, 0.45, 0.26, 0.00) : k == 4 ? vec4(0.32, 0.03, -0.24, -0.02) : vec4(9.0);
    if (n < 7.5)
        return k == 0 ? vec4(-0.32, -0.43, 0.32, -0.48) : k == 1 ? vec4(0.29, -0.52, -0.10, 0.52) : k == 2 ? vec4(-0.19, 0.05, 0.25, -0.01) : vec4(9.0);
    if (n < 8.5) // two boxes with a waist: crossed strokes read as an X
        return k == 0 ? vec4(0.24, -0.44, 0.17, -0.04) : k == 1 ? vec4(-0.20, -0.50, -0.17, -0.02) : k == 2 ? vec4(-0.24, -0.46, 0.27, -0.49) : k == 3 ? vec4(-0.27, 0.00, -0.25, 0.44) : k == 4 ? vec4(0.29, -0.02, 0.26, 0.48) : k == 5 ? vec4(-0.26, -0.02, 0.28, -0.05) : k == 6 ? vec4(-0.30, 0.45, 0.30, 0.42) : vec4(9.0);
    return k == 0 ? vec4(0.28, -0.42, -0.26, -0.45) : k == 1 ? vec4(-0.25, -0.50, -0.27, -0.02) : k == 2 ? vec4(-0.31, -0.06, 0.26, 0.00) : k == 3 ? vec4(0.27, -0.50, 0.08, 0.52) : vec4(9.0);
}

const float TALL = 132.0;

// Round numerals bulge, the others hardly
float bow(float n, vec4 s) {
    vec2 d = s.zw - s.xy, mid = (s.xy + s.zw) * 0.5 - vec2(0.0, n > 5.5 && n < 6.5 ? 0.22 : n > 8.5 ? -0.22 : 0.0) * TALL;
    float much = n < 0.5 ? 11.0 : n > 5.5 && n < 6.5 ? 8.0 : n > 8.5 ? 7.0 : n > 1.5 && n < 3.5 ? 6.0 : n > 4.5 && n < 5.5 ? 6.0 : 2.5;
    return much * sign(dot(mid, vec2(-d.y, d.x))) * min(1.0, length(d) / 80.0);
}

// All of one numeral over what is there. shade: the dark coat that lifts it off the scribble
void numeral(inout vec4 c, vec2 p, vec2 at, float n, float done, float seed, float shade) {
    if (n < 0.0 || abs(p.x - at.x) > 75.0)
        return;
    vec2 q = p - at;
    for (int k = 0; k < 7; k++) {
        vec4 s = part(n, k) * TALL;
        if (s.x > TALL * 5.0)
            break;
        float curve = bow(n, s);
        float now = clamp(done * 5.0 - float(k), 0.0, 1.0);
        if (now <= 0.0)
            break;
        s.zw = mix(s.xy, s.zw, now);
        s += (vec4(hash(vec2(seed, 1.0)), hash(vec2(seed, 2.0)), hash(vec2(seed + float(k), 3.0)), hash(vec2(seed + float(k), 4.0))) - 0.5) * 7.0;
        vec2 v = stroke(q, s.xy, s.zw, shade > 0.5 ? 14.5 : 11.5, shade > 0.5 ? 0.12 : 0.40, seed + float(k) * 1.7 + 0.13 * boil, curve);
        if (shade > 0.5) {
            lay(c, mix(vec3(0.20, 0.08, 0.42), coat.rgb, smoothstep(0.42, 0.50, v.y)), v.x);
        } else {
            // Each coat lies on the last: it is seen by a tone of its own and a darker seam
            float under = stroke(q + vec2(1.5, 2.0), s.xy, s.zw, 12.5, 0.4, seed + float(k) * 1.7 + 0.13 * boil, curve).x;
            if (k > 0)
                c.rgb = mix(c.rgb, main_.rgb * 0.55 * c.a, under * (1.0 - v.x) * 0.55);
            // Light in blocks, as on a thing that stands in the room: it comes from above on the left, the brush decides where it ends
            float high = 0.5 - q.y / TALL - 0.18 * q.x / TALL + 0.34 * (v.y - 0.5) + 0.10 * (noise(p * 0.05) - 0.5);
            vec3 tone = mix(main_.rgb * vec3(0.70, 0.35, 0.92), main_.rgb, smoothstep(0.28, 0.32, high));
            tone = mix(tone, mix(main_.rgb, vec3(1.0, 0.80, 0.86), 0.55), smoothstep(0.80, 0.84, high));
            tone *= 0.90 + 0.14 * v.y;
            lay(c, min(tone, vec3(1.0)), v.x);
        }
    }
}

float drip(vec2 p, vec2 from, float len, float wide) {
    vec2 q = p - from;
    q.x += (noise(vec2(q.y * 0.05, from.x)) - 0.5) * 2.5;
    float t = q.y / len, w = wide * (1.0 - 0.62 * smoothstep(0.0, 0.35, t));
    float d = max(abs(q.x) - w, max(-q.y, q.y - len));
    d = min(d, length((q - vec2(0.0, len)) * vec2(1.0, 0.72)) - wide * 0.72);
    return smoothstep(0.6, -0.5, d);
}
