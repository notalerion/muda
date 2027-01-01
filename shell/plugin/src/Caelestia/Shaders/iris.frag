#version 440
#extension GL_GOOGLE_include_directive : enable

#include "transition.glsl"

void transitionMain() {
    vec2 c = qt_TexCoord0 - vec2(0.5);
    c.x *= 1.7777;
    float d = length(c);
    float r = progress * 1.2;
    float feather = 0.05;
    float t = smoothstep(r + feather, r - feather, d);
    float edge = exp(-abs(d - r) * 100.0);
    vec3 chrom = vec3(
        texture(to, qt_TexCoord0 + vec2(0.012, 0.0) * edge).r,
        texture(to, qt_TexCoord0).g,
        texture(to, qt_TexCoord0 - vec2(0.012, 0.0) * edge).b
    );
    vec4 a = texture(from, qt_TexCoord0);
    fragColor = mix(a, vec4(chrom, 1.0), t);
}
