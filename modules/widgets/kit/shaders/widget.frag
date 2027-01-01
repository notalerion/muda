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

    // Precomputed ring directions (0.7854 * i + 0.4 * ring), avoiding 48 trig calls per pixel.
    // When glow == 0 and the pixel is already opaque (c.a >= 0.999) or shadow == 0, near contributes 0.
    if (glow > 0.0 || (shadow > 0.0 && c.a < 0.999)) {
        const vec2 RING1[8] = vec2[8](
            vec2(0.9210610, 0.3894183), vec2(0.3759965, 0.9266211), vec2(-0.3894185, 0.9210609), vec2(-0.9266212, 0.3759963),
            vec2(-0.9210609, -0.3894187), vec2(-0.3759961, -0.9266212), vec2(0.3894188, -0.9210608), vec2(0.9266213, -0.3759959)
        );
        const vec2 RING2[8] = vec2[8](
            vec2(0.6967067, 0.7173561), vec2(-0.0146038, 0.9998934), vec2(-0.7173562, 0.6967066), vec2(-0.9998934, -0.0146040),
            vec2(-0.6967065, -0.7173564), vec2(0.0146041, -0.9998933), vec2(0.7173565, -0.6967063), vec2(0.9998933, 0.0146043)
        );
        const vec2 RING3[8] = vec2[8](
            vec2(0.3623578, 0.9320391), vec2(-0.4027591, 0.9153059), vec2(-0.9320391, 0.3623576), vec2(-0.9153059, -0.4027593),
            vec2(-0.3623574, -0.9320392), vec2(0.4027595, -0.9153058), vec2(0.9320393, -0.3623572), vec2(0.9153057, 0.4027596)
        );
        vec2 step1 = (glow > 0.0 ? 4.0 : 1.6) * one, step2 = 2.0 * step1, step3 = 3.0 * step1;
        vec4 near1 = vec4(0.0), near2 = vec4(0.0), near3 = vec4(0.0);
        for (int i = 0; i < 8; i++) {
            near1 += at(uv + RING1[i] * step1);
            near2 += at(uv + RING2[i] * step2);
            near3 += at(uv + RING3[i] * step3);
        }
        vec4 near = (near1 + near2 * 0.5 + near3 * (1.0 / 3.0)) / (8.0 * (1.0 + 0.5 + 1.0 / 3.0));
        c.rgb += near.rgb * glow * (1.0 - 0.88 * c.a);
        c.a = max(c.a, min(1.0, near.a * glow));
        float edge = glow > 0.0 ? near.a : 1.0 - pow(1.0 - near.a, 3.0);
        c += vec4(shade.rgb, 1.0) * edge * shadow * (1.0 - c.a);
    }

    if (lines > 0.0)
        c.rgb *= 1.12 - 0.34 * lines * step(0.5, fract(uv.y * size.y / 4.0));
    if (shine > 0.0 && shine < 1.0) {
        float place = uv.x + uv.y * size.y / size.x * 0.5;
        float far = abs(place - (shine * 1.9 - 0.2));
        c.rgb += c.a * 0.55 * smoothstep(0.12, 0.0, far);
    }
    fragColor = min(c, vec4(max(c.a, 0.0))) * qt_Opacity;
}
