// SPDX-License-Identifier: GPL-3.0-or-later
// Writing as put down with a worn brush: uneven edges, streaks, places the paint did not reach.
// Build: /usr/lib/qt6/bin/qsb --glsl "100 es,120,150" -o paint-ink.frag.qsb paint-ink.frag
#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float boil;
    vec2 size;
};

layout(binding = 1) uniform sampler2D source;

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

void main() {
    vec2 p = qt_TexCoord0 * size;
    vec2 off = vec2(noise(p * 0.45 + boil * 7.0), noise(p * 0.45 + 30.0 + boil * 7.0)) - 0.5 + 0.8 * (vec2(noise(p * 0.12 + boil * 3.0), noise(p * 0.12 + 60.0)) - 0.5);
    vec4 c = texture(source, (p + off * vec2(1.0, 1.3)) / size);
    vec2 along = vec2(p.x * 0.10 - p.y * 0.02, p.y * 0.9 + p.x * 0.12);
    float hair = noise(along) * 0.6 + noise(along * 2.3 + 5.0) * 0.4;
    float gap = smoothstep(0.10, 0.26, hair + 0.22 * noise(p * 0.03 + 11.0));
    fragColor = vec4(min(c.rgb * (0.82 + 0.34 * hair), vec3(c.a)), c.a) * gap * qt_Opacity;
}
