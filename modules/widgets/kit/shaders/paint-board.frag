// SPDX-License-Identifier: GPL-3.0-or-later
// A piece of brick wall with a dark coat rolled over it, for things painted on it; with a shelf: a plank for things that stand
// there. The light comes from above on the left. Build: /usr/lib/qt6/bin/qsb --glsl "100 es,120,150" -o paint-board.frag.qsb paint-board.frag
// New: paint-wall.frag is the same hand, but its places are those of the clock
#version 440
#extension GL_GOOGLE_include_directive : require

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float boil;
    float shelf; // where the plank lies, in pixels from above; 0: none
    float count; // how many things stand on it
    float wide;  // room of each of them
    vec4 coat;
    vec4 main_;
    vec4 scribble;
    vec4 chalk;
    vec2 size;
};

#include "paint-lib.frag"
#include "facet-lib.frag"

vec3 brick(vec2 p) {
    vec2 q = p + 2.2 * vec2(noise(p * 0.06) - 0.5, noise(p * 0.06 + 31.0) - 0.5);
    float row = floor(q.y / 25.0);
    vec2 cell = vec2(q.x / 57.0 + 0.5 * mod(row, 2.0) + 0.12 * hash(vec2(row, 4.0)), q.y / 25.0), id = vec2(floor(cell.x), row), f = (cell - id) * vec2(57.0, 25.0);
    float in_ = min(min(f.x, 57.0 - f.x), min(f.y, 25.0 - f.y)) + 1.6 * (noise(p * 0.25) - 0.5), one = hash(id + 3.0);
    vec2 h = bristle(p, vec2(1.0, 0.06), 6.0, 2.0 + one);
    float sun = 1.0 - 0.55 * p.x / size.x - 0.45 * p.y / size.y;
    float v = 0.20 + 0.42 * sun + 0.30 * (one - 0.5) + 0.26 * (h.x - 0.5) + 0.12 * (h.y - 0.5);
    vec3 c = mix(coat.rgb, vec3(0.150, 0.085, 0.215), smoothstep(0.26, 0.32, v));
    c = mix(c, vec3(0.235, 0.125, 0.300), smoothstep(0.52, 0.58, v));
    c = mix(c, vec3(0.350, 0.190, 0.390), smoothstep(0.74, 0.80, v));
    c = mix(c, c * 0.35, smoothstep(2.2, 1.0, in_));
    float worn = step(0.40, noise(p * 0.09 + 8.0));
    c = mix(c, vec3(0.470, 0.290, 0.520), 0.8 * worn * sun * smoothstep(1.4, 0.5, abs(min(f.x, f.y) - 3.0)) * step(2.0, in_));
    return mix(c, vec3(0.070, 0.190, 0.360), 0.6 * worn * smoothstep(1.4, 0.4, abs(min(57.0 - f.x, 25.0 - f.y) - 3.0)) * step(2.0, in_) * (1.0 - sun));
}

vec4 paint(vec2 p) {
    vec4 c = vec4(0.0);
    vec2 v;
    float low = shelf + never(p) > 0.5 ? shelf : size.y - 18.0;
    lay(c, scribble.rgb * 0.8, 0.8 * spray(p, vec2(size.x - 48.0, 56.0), 60.0, 1.0));
    lay(c, main_.rgb, 0.8 * spray(p, vec2(48.0, low - 34.0), 56.0, 2.0));

    vec3 wall = brick(p);
    for (int i = 0; i < 12; i++) {
        float f = float(i), y = 30.0 + 36.0 * f;
        if (y > low - 6.0)
            break;
        vec4 s = vec4(26.0 + 22.0 * hash(vec2(f, 1.0)), y + 4.0, size.x - 28.0 - 24.0 * hash(vec2(f, 2.0)), y - 5.0);
        if (mod(f, 2.0) > 0.5)
            s = s.zwxy;
        v = stroke(p, s.xy, s.zw, 24.0, 0.32, 20.0 + f, 0.0);
        lay(c, wall * (0.80 + 0.40 * v.y), v.x);
    }
    vec2 last = vec2(40.0, low * 0.72);
    for (int i = 0; i < 9; i++) {
        float f = float(i), up = mod(f, 2.0);
        vec2 next = vec2(40.0 + (size.x - 90.0) * (f + 1.0) / 9.0, low * (up < 0.5 ? 0.24 + 0.10 * hash(vec2(f, 8.0)) : 0.74 + 0.10 * hash(vec2(f, 9.0))));
        v = stroke(p, last, next, 8.0, 0.85, 40.0 + f, up < 0.5 ? 6.0 : -6.0);
        c.rgb = mix(c.rgb, scribble.rgb * vec3(0.40, 0.42, 0.72) * c.a, 0.55 * v.x * step(0.45, v.y));
        last = next;
    }
    vec2 w = p + 1.4 * vec2(noise(p * 0.06 + boil * 3.0), noise(p * 0.06 + boil * 3.0 + 9.0)), m = shelf + never(p) > 0.5 ? vec2(40.0, 34.0) : vec2(size.x - 54.0, size.y - 46.0);
    float a = 0.0;
    for (int i = 0; i < 5; i++) {
        float t = -1.45 + 2.5132741 * float(i), u = t + 2.5132741;
        a = max(a, crayon(w, m + 16.0 * vec2(cos(t), sin(t)), m + 17.0 * vec2(cos(u), sin(u)), 1.7, 5.0 + float(i) + boil, 0.0));
    }
    lay(c, chalk.rgb, a);
    a = 0.0;
    m.x -= 62.0;
    for (int i = 0; i < 5; i++)
        a = shelf + never(p) > 0.5 ? 0.0 : max(a, i < 4 ? crayon(w, m + vec2(-12.0 + 8.0 * float(i), -12.0), m + vec2(-14.0 + 8.0 * float(i), 12.0), 1.5, 14.0 + float(i) + boil, 0.0) : crayon(w, m + vec2(-22.0, 8.0), m + vec2(20.0, -8.0), 1.5, 19.0 + boil, 0.0));
    lay(c, main_.rgb, a);

    if (shelf + never(p) > 0.5) {
        float y = shelf, end_ = size.y - 5.0;
        facet(c, p, vec2(12.0, y - 9.0), vec2(size.x - 14.0, y - 12.0), vec2(size.x - 5.0, y + 7.0), vec2(5.0, y + 8.0), vec3(0.930, 0.560, 0.360), vec3(0.330, 0.140, 0.300), 0.78 - 0.45 * p.x / size.x, vec2(1.0, -0.004), 3.0);
        facet(c, p, vec2(5.0, y + 6.0), vec2(size.x - 5.0, y + 5.0), vec2(size.x - 9.0, end_ - 3.0), vec2(9.0, end_), vec3(0.420, 0.180, 0.330), vec3(0.090, 0.045, 0.130), 0.42 - 0.30 * p.x / size.x, vec2(1.0, 0.01), 7.0);
        for (int i = 0; i < 6; i++) {
            if (float(i) > count - 0.5)
                break;
            vec2 q = (p - vec2(size.x * 0.5 + (float(i) - 0.5 * count + 0.5) * wide + 0.12 * wide, y - 1.0)) / vec2(0.40 * wide, 8.0);
            c.rgb = mix(c.rgb, vec3(0.070, 0.030, 0.110) * c.a, 0.85 * smoothstep(1.05, 0.85, length(q) + 0.25 * (noise(p * vec2(0.08, 0.5)) - 0.5)) * step(p.y, y + 7.0));
        }
        lay(c, vec3(1.0, 0.86, 0.66), 0.8 * crayon(p, vec2(8.0, y + 6.5), vec2(size.x * 0.62, y + 5.5), 1.1, 9.0, 0.0));
        lay(c, main_.rgb * 0.9, drip(p, vec2(size.x * 0.17, y + 1.0), 22.0, 3.2));
        lay(c, scribble.rgb * 0.8, drip(p, vec2(size.x * 0.71, y + 1.0), 30.0, 3.4));
        lay(c, chalk.rgb * 0.8, drip(p, vec2(size.x * 0.93, y + 1.0), 16.0, 2.8));
    } else
        lay(c, coat.rgb, max(drip(p, vec2(size.x * 0.30, low - 6.0), 20.0, 3.0), drip(p, vec2(size.x * 0.82, low - 8.0), 24.0, 3.4)));

    vec2 cell = floor(p / 15.0), f = fract(p / 15.0) - 0.5;
    float h = hash(cell + 50.0);
    if (h > 0.93)
        lay(c, h > 0.975 ? chalk.rgb : h > 0.95 ? main_.rgb : scribble.rgb, step(p.y, low) * smoothstep(0.03, -0.03, length(f - (vec2(hash(cell + 1.0), hash(cell + 2.0)) - 0.5) * 0.6) - 0.03 - 0.10 * hash(cell + 3.0)));
    return c;
}

void main() {
    vec2 p = qt_TexCoord0 * size, one = vec2(length(dFdx(p)), length(dFdy(p)));
    vec4 c = vec4(0.0);
    for (int i = 0; i < 2; i++)
        c += 0.5 * paint(p + one * (float(i) - 0.5) * 0.5);
    fragColor = vec4(min(c.rgb, vec3(c.a)), c.a) * qt_Opacity;
}
