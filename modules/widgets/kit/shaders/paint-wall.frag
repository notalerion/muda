// SPDX-License-Identifier: GPL-3.0-or-later
// The time slapped on a wall: a dark coat with a roller, a scribble, numerals in broad strokes, spray, drips and chalk.
// Every stroke knows how far along it a point lies and how far aside: so the hairs run with it and it dries out at its end.
// Drawing: 560 x 300. Build: /usr/lib/qt6/bin/qsb --glsl "100 es,120,150" -o paint-wall.frag.qsb paint-wall.frag
#version 440
#extension GL_GOOGLE_include_directive : require

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float boil;    // which drawing of a few: the lines shiver as when each frame is drawn anew
    float grow;    // 0 to 1: how much of the new numerals is painted
    vec2 size;
    vec4 digits;   // below 0: none
    vec4 fresh;    // 1: this one is new
    vec4 coat;     // colours: under all, scribble, numerals, chalk
    vec4 scribble;
    vec4 main_;
    vec4 chalk;
};

#include "paint-lib.frag"

vec4 paint(vec2 p) {
    vec4 digits = digits + never(p), fresh = fresh + never(p);
    float grow = grow + never(p);
    vec4 c = vec4(0.0);
    vec2 v;

    // Spray first, wider than all that follows
    lay(c, scribble.rgb * 0.75, 0.75 * spray(p, vec2(500.0, 96.0), 66.0, 1.0));
    lay(c, main_.rgb, 0.8 * spray(p, vec2(66.0, 214.0), 58.0, 2.0));

    // The coat: a roller, up and down
    for (int i = 0; i < 5; i++) {
        float f = float(i), y = 73.0 + 38.0 * f;
        vec4 s = vec4(22.0 + 18.0 * hash(vec2(f, 1.0)), y + 5.0, 534.0 - 26.0 * hash(vec2(f, 2.0)), y - 7.0);
        if (mod(f, 2.0) > 0.5)
            s = s.zwxy;
        v = stroke(p, s.xy, s.zw, 25.0, 0.36, 20.0 + f, 0.0);
        lay(c, coat.rgb * (0.85 + 0.45 * v.y), v.x);
    }
    v = stroke(p, vec2(14.0, 38.0), vec2(276.0, 22.0), 21.0, 0.34, 31.0, 0.0); // under the day
    lay(c, coat.rgb * (0.85 + 0.45 * v.y), v.x);
    v = stroke(p, vec2(548.0, 256.0), vec2(262.0, 270.0), 21.0, 0.34, 33.0, 0.0); // under the date
    lay(c, coat.rgb * (0.85 + 0.45 * v.y), v.x);

    v = stroke(p, vec2(12.0, 262.0), vec2(292.0, 270.0), 18.0, 0.34, 36.0, 0.0); // under the weather
    lay(c, coat.rgb * (0.85 + 0.45 * v.y), v.x);
    lay(c, coat.rgb, max(drip(p, vec2(318.0, 272.0), 24.0, 3.0), drip(p, vec2(498.0, 262.0), 32.0, 3.4)));

    // To and fro without lifting the brush
    vec2 last = vec2(24.0, 176.0);
    for (int i = 0; i < 13; i++) {
        float f = float(i), up = mod(f, 2.0);
        vec2 next = vec2(58.0 + 37.5 * f + 16.0 * (hash(vec2(f, 7.0)) - 0.5), up < 0.5 ? 82.0 + 24.0 * hash(vec2(f, 8.0)) : 198.0 + 24.0 * hash(vec2(f, 9.0)));
        v = stroke(p, last, next, 10.5, 0.45, 40.0 + f + 0.1 * boil, up < 0.5 ? 7.0 : -7.0);
        lay(c, mix(coat.rgb, scribble.rgb * vec3(0.55, 0.62, 0.95), 0.40 + 0.36 * v.y), v.x);
        last = next;
    }

    // Numerals
    vec2 at[4];
    at[0] = vec2(92.0, 146.0);
    at[1] = vec2(196.0, 142.0);
    at[2] = vec2(364.0, 147.0);
    at[3] = vec2(470.0, 141.0);
    if (digits.x < 0.0)
        at[1].x = 176.0;
    for (int pass = 0; pass < 2; pass++) {
        for (int i = 0; i < 4; i++) {
            float n = i == 0 ? digits.x : i == 1 ? digits.y : i == 2 ? digits.z : digits.w;
            float new_ = i == 0 ? fresh.x : i == 1 ? fresh.y : i == 2 ? fresh.z : fresh.w;
            vec2 off = pass == 0 ? vec2(6.0, 6.5) : vec2(0.0);
            // Drips hang from the feet
            if (pass == 1 && n >= 0.0) {
                float len = (16.0 + 44.0 * hash(vec2(n, float(i) + 1.0))) * mix(1.0, smoothstep(0.6, 1.0, grow), new_);
                float foot = n > 6.5 && n < 7.5 ? -0.09 : n > 3.5 && n < 4.5 ? 0.11 : n > 8.5 ? 0.09 : n > 0.5 && n < 1.5 ? 0.03 : -0.17;
                lay(c, main_.rgb * 0.90, drip(p, at[i] + vec2(foot * TALL, 0.43 * TALL), len, 3.6));
                lay(c, main_.rgb * 0.90, drip(p, at[i] + vec2((foot + 0.07) * TALL, 0.43 * TALL), len * 0.45, 2.6));
            }
            numeral(c, p - off, at[i], n, mix(1.0, grow, new_), n * 3.0 + float(i), pass == 0 ? 1.0 : 0.0);
        }
        for (int i = 0; i < 2; i++) {
            vec2 a = vec2(272.0, i == 0 ? 116.0 : 174.0);
            v = stroke(p - (pass == 0 ? vec2(5.0, 6.0) : vec2(0.0)), a, a + vec2(15.0, i == 0 ? -4.0 : -6.0), pass == 0 ? 16.0 : 12.5, 0.2, 60.0 + float(i), 0.0);
            lay(c, pass == 0 ? coat.rgb : main_.rgb * (0.82 + 0.24 * v.y), v.x);
        }
    }

    // Then somebody came by with chalk: lines round the numerals that miss them
    for (int i = 0; i < 4; i++) {
        float n = i == 0 ? digits.x : i == 1 ? digits.y : i == 2 ? digits.z : digits.w;
        float new_ = i == 0 ? fresh.x : i == 1 ? fresh.y : i == 2 ? fresh.z : fresh.w;
        if (n < 0.0 || abs(p.x - at[i].x) > 75.0 || (new_ > 0.5 && grow < 1.0))
            continue;
        for (int k = 0; k < 7; k++) {
            vec4 s = part(n, k) * TALL;
            if (s.x > TALL * 5.0)
                break;
            vec2 d = normalize(s.zw - s.xy), across = vec2(-d.y, d.x) * (hash(vec2(n, float(k) + 0.5)) > 0.5 ? 9.5 : -9.5);
            float r = float(k) + n + boil * 5.0;
            vec4 j = (vec4(hash(vec2(r, 1.0)), hash(vec2(r, 2.0)), hash(vec2(r, 3.0)), hash(vec2(r, 4.0))) - 0.5) * 5.0;
            lay(c, vec3(1.0, 0.97, 0.99), crayon(p - at[i], s.xy + across - d * 7.0 + j.xy, s.zw + across + d * 5.0 + j.zw, 1.3, r, bow(n, s)));
            if (hash(vec2(n, float(k) + 0.7)) > 0.4) // and once more, carelessly
                lay(c, vec3(1.0, 0.97, 0.99), 0.9 * crayon(p - at[i], s.zw + across * 1.25 + j.yx * 1.5, s.xy + across * 0.8 + j.wz * 1.5, 0.9, r + 7.0, -bow(n, s) * 0.8));
        }
    }

    // Marks: a cross, a star, a flash; and a bomb that is pleased with itself
    float j = boil * 3.0, a = 0.0;
    vec2 w = p + 1.4 * vec2(noise(p * 0.06 + j), noise(p * 0.06 + j + 9.0));
    a = max(crayon(w, vec2(318.0, 14.0), vec2(352.0, 46.0), 3.0, 1.0 + j, 0.0), crayon(w, vec2(354.0, 12.0), vec2(316.0, 50.0), 3.0, 2.0 + j, 0.0));
    lay(c, main_.rgb, a);
    a = 0.0;
    for (int i = 0; i < 5; i++) {
        float t = -1.45 + 2.5132741 * float(i), u = t + 2.5132741;
        a = max(a, crayon(w, vec2(404.0, 31.0) + 20.0 * vec2(cos(t), sin(t)), vec2(404.0, 31.0) + 21.0 * vec2(cos(u), sin(u)), 1.9, 5.0 + float(i) + j, 0.0));
    }
    lay(c, chalk.rgb, a);

    vec2 b = vec2(503.0, 44.0);
    float ball = smoothstep(25.0, 22.5, length(w - b) + 2.0 * noise(w * 0.3)), turned = dot(w - b, vec2(-0.55, -0.83)) / 24.0 + 0.30 * (noise(vec2(w.x + w.y, (w.y - w.x) * 5.0) * 0.08) - 0.5);
    lay(c, mix(coat.rgb, vec3(0.13, 0.10, 0.36), smoothstep(-0.06, 0.02, turned)), ball);
    lay(c, vec3(0.20, 0.30, 0.66), ball * smoothstep(0.52, 0.58, turned));
    lay(c, main_.rgb * 0.8, ball * smoothstep(0.62, 0.68, -turned));
    a = max(loop_(w, b, 23.0, 1.9, 3.0 + j), loop_(w, b + vec2(0.7, -0.8), 25.0, 1.0, 4.0 + j) * 0.8);
    a = max(a, max(crayon(w, b + vec2(14.0, -20.0), b + vec2(20.0, -28.0), 3.4, 6.0, 0.0), crayon(w, b + vec2(20.0, -28.0), b + vec2(32.0, -31.0), 1.4, 7.0 + j, 0.0)));
    for (int i = 0; i < 2; i++) { // eyes: a cross and a ring
        vec2 e = b + vec2(i == 0 ? -9.0 : 8.0, -6.0);
        a = max(a, i == 0 ? max(crayon(w, e + vec2(-4.5), e + vec2(4.5), 1.6, 8.0 + j, 0.0), crayon(w, e + vec2(4.5, -4.5), e + vec2(-4.5, 4.5), 1.6, 9.0 + j, 0.0)) : loop_(w, e, 5.0, 1.4, 10.0 + j));
    }
    vec2 from = b + vec2(-14.0, 5.0); // teeth
    for (int i = 0; i < 6; i++) {
        vec2 to = b + vec2(-14.0 + 4.8 * float(i + 1), mod(float(i), 2.0) < 0.5 ? 13.0 : 5.5);
        a = max(a, crayon(w, from, to, 1.3, 11.0 + float(i) + j, 0.0));
        from = to;
    }
    lay(c, scribble.rgb * 1.05, a);
    a = 0.0;
    for (int i = 0; i < 6; i++) { // the spark
        float t = 1.0471976 * float(i) + 0.4 + 0.5 * boil;
        vec2 dir = vec2(cos(t), sin(t));
        a = max(a, crayon(p, b + vec2(38.0, -31.0) + dir * 3.5, b + vec2(38.0, -31.0) + dir * (7.0 + 4.0 * hash(vec2(float(i), boil))), 1.4, float(i), 0.0));
    }
    lay(c, chalk.rgb, a);

    // Three quick lines under the date
    a = max(crayon(w, vec2(300.0, 291.0), vec2(520.0, 281.0), 1.8, 21.0 + j, 0.0), crayon(w, vec2(518.0, 283.0), vec2(382.0, 295.0), 1.6, 22.0 + j, 0.0));
    lay(c, chalk.rgb, a);

    // What flew off the brush
    vec2 cell = floor(p / 15.0), f = fract(p / 15.0) - 0.5;
    float h = hash(cell + 50.0), near = smoothstep(190.0, 60.0, abs(p.y - 150.0) * 1.6);
    if (h > 0.90)
        lay(c, h > 0.965 ? chalk.rgb : h > 0.93 ? main_.rgb : scribble.rgb, near * smoothstep(0.03, -0.03, length(f - (vec2(hash(cell + 1.0), hash(cell + 2.0)) - 0.5) * 0.6) - 0.04 - 0.13 * hash(cell + 3.0)));
    return c;
}

void main() {
    vec2 p = qt_TexCoord0 * size, one = vec2(length(dFdx(p)), length(dFdy(p)));
    vec4 c = vec4(0.0);
    for (int i = 0; i < 2; i++) // a loop, not two calls: compiled once
        c += 0.5 * paint(p + one * (float(i) - 0.5) * 0.5);
    fragColor = vec4(min(c.rgb, vec3(c.a)), c.a) * qt_Opacity;
}
