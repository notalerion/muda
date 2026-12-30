// SPDX-License-Identifier: GPL-3.0-or-later
// What a widget may wear: light around it or a shadow, lines of an old screen, a light that passes, a picture that slips.
// Build: /usr/lib/qt6/bin/qsb --glsl "100 es,120,150" -o widget.frag.qsb widget.frag
#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float glow;
    float lines;
    float shine;  // 0 to 1: where the light is; outside: nowhere
    float slip;   // how far the picture slips
    float seed;
    float shadow;
    vec2 size;    // in pixels of the screen
    vec4 shade;
};

layout(binding = 1) uniform sampler2D source;

// Nothing lies outside the picture: without this its edge would be drawn out into a line
vec4 at(vec2 p) {
    vec2 in01 = step(vec2(0.0), p) * step(p, vec2(1.0));
    return texture(source, p) * in01.x * in01.y;
}

float noise(float n) {
    return fract(sin(n * 127.1 + seed * 311.7) * 43758.5453);
}

void main() {
    vec2 uv = qt_TexCoord0, one = 1.0 / size;
    vec4 c;
    if (slip > 0.0) {
        float band = floor(uv.y * 14.0);
        float push = noise(band) > 0.55 ? (noise(band + 40.0) - 0.5) * 34.0 * slip : 0.0;
        uv.x += push * one.x;
        float part = 5.0 * slip * one.x;
        vec4 l = at(uv - vec2(part, 0.0)), r = at(uv + vec2(part, 0.0));
        c = at(uv);
        c = vec4(l.r, c.g, r.b, max(c.a, max(l.a, r.a)));
    } else if (lines > 0.0) {
        vec4 l = at(uv - vec2(1.2 * one.x, 0.0)), r = at(uv + vec2(1.2 * one.x, 0.0));
        c = at(uv);
        c = vec4(l.r, c.g, r.b, max(c.a, max(l.a, r.a)));
    } else {
        c = at(uv);
    }

    vec4 near = vec4(0.0);
    float all = 0.0;
    for (int ring = 1; ring <= 3; ring++) {
        for (int i = 0; i < 8; i++) {
            float a = 0.7854 * float(i) + 0.4 * float(ring), w = 1.0 / float(ring);
            near += at(uv + vec2(cos(a), sin(a)) * float(ring) * (glow > 0.0 ? 4.0 : 1.6) * one) * w;
            all += w;
        }
    }
    near /= all;
    c.rgb += near.rgb * glow * (1.0 - 0.88 * c.a);
    c.a = max(c.a, min(1.0, near.a * glow));
    c += vec4(shade.rgb, 1.0) * near.a * shadow * (1.0 - c.a);

    if (lines > 0.0)
        c.rgb *= 1.12 - 0.34 * lines * step(0.5, fract(uv.y * size.y / 4.0));
    if (shine > 0.0 && shine < 1.0) {
        float place = uv.x + uv.y * size.y / size.x * 0.5;
        float far = abs(place - (shine * 1.9 - 0.2));
        c.rgb += c.a * 0.55 * smoothstep(0.12, 0.0, far);
    }
    fragColor = min(c, vec4(max(c.a, 0.0))) * qt_Opacity;
}
