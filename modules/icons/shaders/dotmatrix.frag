// SPDX-License-Identifier: GPL-3.0-or-later
// Runtime dot-matrix / monochrome / halftone shader for muda panels.
// Used only for icons arriving at runtime without files (tray pixmaps,
// notification images, album art) and short reveal transitions.
#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float gridSize;     // number of cells per axis (e.g. 24.0 or 32.0)
    float dotRadius;    // normalized dot radius inside cell (default 0.40)
    float threshold;    // alpha coverage threshold for monochrome dot mode (default 0.28)
    float reveal;       // 0.0..1.0 dots-lighting-up reveal progress
    float halftone;     // 0.0 = uniform monochrome dots, 1.0 = luminance-sized halftone dots
    vec4 inkColor;      // #f2f2f2 (dark) or #0b0b0b (light)
};

layout(binding = 1) uniform sampler2D source;

float cellHash(vec2 p) {
    return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

void main() {
    float n = max(8.0, gridSize);
    vec2 cell = floor(qt_TexCoord0 * n);
    vec2 local = fract(qt_TexCoord0 * n) - vec2(0.5);
    vec2 center = (cell + vec2(0.5)) / n;
    vec2 q = vec2(0.25) / n;

    // 4-tap box average inside the cell (matches modules/icons/dots.py coverage sampling)
    vec4 s0 = texture(source, center + vec2(-q.x, -q.y));
    vec4 s1 = texture(source, center + vec2( q.x, -q.y));
    vec4 s2 = texture(source, center + vec2(-q.x,  q.y));
    vec4 s3 = texture(source, center + vec2( q.x,  q.y));
    vec4 tex = 0.25 * (s0 + s1 + s2 + s3);

    float lum = dot(tex.rgb, vec3(0.2126, 0.7152, 0.0722));
    float metric = halftone >= 0.5 ? (lum * tex.a) : tex.a;
    float minThresh = halftone >= 0.5 ? 0.08 : threshold;

    if (metric < minThresh) {
        fragColor = vec4(0.0);
        return;
    }

    // Short reveal sweep: dots light up from centre outward on panel open
    float delay = clamp(length(center - vec2(0.5)) * 1.15 + cellHash(cell) * 0.22, 0.0, 0.98);
    float lit = reveal >= 0.999 ? 1.0 : smoothstep(delay, min(1.0, delay + 0.14), reveal);

    float r = halftone >= 0.5
        ? (0.14 + 0.34 * pow(clamp(metric, 0.0, 1.0), 0.7))
        : dotRadius;
    r *= lit;

    float dist = length(local);
    float edge = 0.06;
    float mask = smoothstep(r + edge, r - edge, dist) * lit;

    float a = mask * inkColor.a * qt_Opacity;
    fragColor = vec4(inkColor.rgb * a, a);
}
