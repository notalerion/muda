// SPDX-License-Identifier: GPL-3.0-or-later
// Planes of violet, red and blue that burst out from behind a figure, laid in with a broad brush, light from above on the left.
// Build: /usr/lib/qt6/bin/qsb --glsl "100 es,120,150" -o alerion-ground.frag.qsb alerion-ground.frag
// New: the planes are those of facet-lib.frag; nothing drew a ground for the mask and the shell
#version 440
#extension GL_GOOGLE_include_directive : require

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float drawing;
    float awake; // 0: dusk
    float reach; // how far the planes go from the middle
    vec4 signal; // the colour of every third plane
    vec2 mid;
    vec2 size;
};

#define boil drawing
const vec4 coat = vec4(0.07, 0.05, 0.12, 1.0), main_ = vec4(1.0);
#include "paint-lib.frag"
#include "facet-lib.frag"

vec4 paint(vec2 at_) {
    vec2 p = at_ + 1.6 * vec2(noise(at_ * 0.08 + 3.0 * drawing) - 0.5, noise(at_ * 0.08 + 40.0 + 3.0 * drawing) - 0.5);
    vec4 c = vec4(0.0);
    const vec3 INK = vec3(0.075, 0.045, 0.110);
    for (int i = 0; i < 16; i++) {
        float k = float(i), near = step(6.5, k), n = near > 0.5 ? k - 7.0 : k, a = (n + 0.95 * (hash(vec2(k, 2.0)) - 0.5)) * (near > 0.5 ? 0.6981317 : 0.8975979) + 0.4 * near;
        vec2 d = vec2(cos(a), sin(a)), s = vec2(-d.y, d.x);
        float r = reach * (near > 0.5 ? 0.62 + 0.38 * hash(vec2(k, 3.0)) : 0.76 + 0.24 * hash(vec2(k, 4.0))), w = r * (0.20 + 0.26 * hash(vec2(k, 5.0)));
        float kind = mod(k, 3.0), sun = 0.5 + 0.5 * dot(d, vec2(-0.62, -0.78));
        vec3 light = kind < 0.5 ? vec3(0.700, 0.480, 1.0) : kind < 1.5 ? min(signal.rgb * 1.25 + 0.06, vec3(1.0)) : vec3(0.270, 0.600, 1.0);
        vec3 dark = kind < 0.5 ? vec3(0.150, 0.080, 0.290) : kind < 1.5 ? signal.rgb * vec3(0.32, 0.16, 0.30) + vec3(0.03, 0.01, 0.08) : vec3(0.055, 0.105, 0.300);
        facet(c, p, mid - s * w * 0.5, mid + s * w * 0.5, mid + d * r + s * w * (0.25 + 0.6 * hash(vec2(k, 6.0))), mid + d * r * 0.86 - s * w, light * (near > 0.5 ? 1.0 : 0.80), dark, 0.16 + 0.86 * sun + 0.30 * (hash(vec2(k, 7.0)) - 0.5), d, 20.0 + k);
        if (mod(k, 4.0) < 0.5)
            lay(c, mix(INK, vec3(0.780, 0.700, 1.0), step(0.55, sun)), 0.8 * crayon(p, mid + d * r * 0.55 + s * w * 0.5, mid + d * r * 1.03 + s * w * 0.6, 0.9, k, 2.0));
    }
    float l = length((p - mid) / vec2(1.0, 1.1)) / reach + 0.16 * (noise(vec2(atan(p.y - mid.y, p.x - mid.x) * 5.0, 3.0)) - 0.5);
    c.rgb = mix(c.rgb, INK * c.a, 0.62 * smoothstep(0.66, 0.40, l));
    c.rgb = mix(dot(c.rgb, vec3(0.3, 0.5, 0.2)) * vec3(0.44, 0.40, 0.72) + c.rgb * 0.14, c.rgb, awake);
    return c;
}

void main() {
    vec2 p = qt_TexCoord0 * size, one = vec2(length(dFdx(p)), length(dFdy(p)));
    fragColor = vec4(0.0);
    for (int i = 0; i < 2; i++)
        fragColor += 0.5 * qt_Opacity * paint(p + one * (float(i) - 0.5) * 0.5);
}
