// SPDX-License-Identifier: GPL-3.0-or-later
// Turns written letters into a sprayed tag: a dark coat, light in blocks, paint that runs down, an outline of neon.
// Build: /usr/lib/qt6/bin/qsb --glsl "100 es,120,150" -o paint-tag.frag.qsb paint-tag.frag
#version 440
#extension GL_GOOGLE_include_directive : require

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float boil;
    float fat;   // how much is added to the letters, in pixels
    float run;   // how far the paint has run, in pixels
    float neon;  // 1: not pushed yet
    float seed;
    vec4 coat;
    vec4 main_;
    vec2 size;
};
layout(binding = 1) uniform sampler2D source;

#include "../../kit/shaders/paint-lib.frag"

float ink(vec2 p) {
    return texture(source, clamp(p / size, 0.0, 1.0)).a;
}

// The letters, fatter by r
float fatter(vec2 p, float r) {
    float a = ink(p);
    for (int i = 0; i < 12; i++) {
        float t = 6.2831853 * float(i) / 12.0;
        a = max(a, ink(p + r * vec2(cos(t), sin(t))));
        a = max(a, ink(p + 0.55 * r * vec2(cos(t), sin(t))));
    }
    return a;
}

vec4 paint(vec2 at_) {
    vec2 p = at_ + 1.7 * vec2(noise(at_ * 0.07 + 3.0 * boil + seed) - 0.5, noise(at_ * 0.07 + 40.0 + 3.0 * boil) - 0.5);
    vec4 c = vec4(0.0);
    float rough = noise(p * 0.35 + seed) - 0.5, body = fatter(p, fat);

    // Runs: some columns begin where a letter ends above them
    float col = floor(p.x / 13.0), drop = 0.0;
    for (int n = -1; n < 2; n++) {
        float id = col + float(n), x = (id + 0.5 + 0.7 * (hash(vec2(id, seed)) - 0.5)) * 13.0, len = run * pow(hash(vec2(id, seed + 7.0)), 1.6);
        if (hash(vec2(id, seed + 3.0)) < 0.42 || len < 4.0)
            continue;
        float off = p.x - x - 2.0 * (noise(vec2(p.y * 0.05, id)) - 0.5);
        for (int k = 0; k < 14; k++) {
            float up = len * float(k) / 13.0;
            if (ink(vec2(x, p.y - up - fat)) > 0.5) {
                float t = up / len, w = mix(3.4, 1.5, smoothstep(0.0, 0.4, t)) + 1.6 * smoothstep(0.82, 0.95, t);
                drop = max(drop, smoothstep(0.6, -0.5, abs(off) - w * sqrt(max(0.0, 1.0 - pow(max(0.0, t - 0.9) * 10.0, 2.0)))));
                break;
            }
        }
    }
    float all_ = max(body, drop);
    // Mist of the can, then the dark coat, thrown down to the right
    float mist = fatter(p, fat + 9.0) * step(0.62, hash(floor(at_ / 1.6) + seed)) * noise(p * 0.12 + 5.0);
    lay(c, main_.rgb * 0.75, 0.55 * mist);
    if (neon + never(p) > 0.5) {
        lay(c, vec3(0.10, 0.75, 1.0) * 0.6, 0.45 * fatter(p, fat + 8.0));
        lay(c, vec3(0.42, 0.93, 1.0), smoothstep(0.35, 0.65, fatter(p + 1.5 * rough, fat + 5.6)));
    }
    float under = max(fatter(p - vec2(2.2, 2.6) + 1.6 * rough, fat + 2.6), fatter(p + 1.6 * rough, fat + 2.4));
    lay(c, coat.rgb, 0.95 * smoothstep(0.35, 0.65, under));

    float hair = noise(vec2((p.x * 0.96 + p.y * 0.28) * 0.03 + seed, (p.y - p.x * 0.28) * 0.75)) * 0.6 + noise(vec2(p.x * 0.05, p.y * 1.9 + seed)) * 0.4;
    float high = 1.0 - p.y / size.y * 1.35 - 0.10 * p.x / size.x + 0.30 * (hair - 0.5) + 0.22 * rough + 0.10 + 0.42 * smoothstep(0.25, 0.0, fat); // small writing stays light
    vec3 tone = mix(main_.rgb * vec3(0.50, 0.26, 0.72), main_.rgb, smoothstep(0.30, 0.34, high));
    tone = mix(tone, mix(main_.rgb, vec3(1.0, 0.92, 0.82), 0.60), smoothstep(0.66, 0.70, high));
    tone = mix(tone, main_.rgb * vec3(0.80, 0.62, 0.90), drop * (1.0 - body));
    lay(c, tone * (0.92 + 0.14 * hair), smoothstep(0.35, 0.65, all_) * smoothstep(0.02, 0.14, hair + 0.25 * noise(p * 1.1)));
    // Light on the wet edge
    float wet = smoothstep(0.35, 0.65, all_) * (1.0 - fatter(p + vec2(-1.8, -2.0), max(0.0, fat - 0.8)));
    lay(c, vec3(1.0, 0.97, 0.93), 0.85 * wet * step(0.52, noise(p * 0.06 + seed)) * (1.0 - drop));
    return c;
}

void main() {
    vec2 p = qt_TexCoord0 * size, one = vec2(length(dFdx(p)), length(dFdy(p)));
    fragColor = 0.5 * qt_Opacity * (paint(p + one * vec2(-0.25, -0.25)) + paint(p + one * vec2(0.25, 0.25)));
}
