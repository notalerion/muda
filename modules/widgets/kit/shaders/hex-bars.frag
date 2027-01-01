// SPDX-License-Identifier: GPL-3.0-or-later
// The sound that plays as splinters of crystal, 32 of them. Drawn alone, since it changes far more often than the plate.
// Build: /usr/lib/qt6/bin/qsb --glsl "100 es,120,150" -o hex-bars.frag.qsb hex-bars.frag
#version 440
#extension GL_GOOGLE_include_directive : require

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float time;    // turns the light, in radians
    vec2 size;
    mat4 low;      // the first sixteen, 0 to 1, row by row
    mat4 high;
};

#include "hex-lib.frag"

vec4 paint(vec2 p) {
    float wide = size.x / 32.0, i = clamp(floor(p.x / wide), 0.0, 31.0), n = mod(i, 16.0);
    vec4 row, unit = vec4(equal(vec4(mod(n, 4.0)), vec4(0.0, 1.0, 2.0, 3.0)));
    vec4 col = vec4(equal(vec4(floor(n / 4.0)), vec4(0.0, 1.0, 2.0, 3.0)));
    float v = i < 16.0 ? dot(col, low * unit) : dot(col, high * unit);
    float seed = hash(vec2(i, 2.0));
    float x = (p.x - (i + 0.5) * wide) / (wide * 0.5 - 0.7), up = size.y - p.y;
    float tall = 3.0 + v * (size.y - 4.0), tip = 5.0 + 3.0 * seed, lean = (seed - 0.5) * 0.9;
    // A point that is not in the middle, and two sides of which one lies in the shade
    float roof = tall - tip * (x < lean ? (lean - x) / (1.0 + lean) : (x - lean) / (1.0 - lean)) * min(1.0, tall / 8.0);
    float in_ = min((1.0 - abs(x)) * wide * 0.5, roof - up);
    float share = up / size.y;
    vec3 blue = vec3(0.10, 0.55, 1.0);
    vec4 back = vec4(blue, 0.0) * 0.30 * v * exp(-max(up - tall, 0.0) / 5.0);
    if (in_ < 0.0)
        return vec4(back.rgb, max(back.r, back.b) * 0.5);
    float t = 0.36 + 0.36 * share + 0.36 * v * smoothstep(tall - 14.0, tall, up);
    t += x < lean * (1.0 - share) ? 0.13 : -0.12;
    t += 0.10 * (hash(vec2(i, floor(up / (5.0 + 5.0 * seed) + x * 0.35))) - 0.5); // cracks across
    t = (floor(t * 6.0) + 0.5) / 6.0 + 0.10 * (noise(p * vec2(1.4, 0.25)) - 0.5); // few tones, brushed upwards
    float edge = ss(0.9, 0.3, in_) * step(0.40, noise(vec2(p.y * 0.2, i)));
    return vec4(mix(crystalTone(t, 0.0), x < lean ? vec3(0.90, 0.98, 1.0) : vec3(0.05, 0.05, 0.26), edge * 0.8), 1.0);
}

void main() {
    vec2 p = qt_TexCoord0 * size, one = vec2(length(dFdx(p)), length(dFdy(p)));
    fragColor = 0.25 * qt_Opacity * (paint(p + one * vec2(-0.375, -0.125)) + paint(p + one * vec2(0.125, -0.375)) + paint(p + one * vec2(0.375, 0.125)) + paint(p + one * vec2(-0.125, 0.375)));
}
