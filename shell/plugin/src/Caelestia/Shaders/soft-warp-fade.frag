#version 440
#extension GL_GOOGLE_include_directive : enable

#include "transition.glsl"
#include "noise.glsl"

void transitionMain() {
    float p = progress;
    float strength = sin(p * 3.14159) * 0.025;
    vec2 warp = vec2(
        noise(qt_TexCoord0 * 3.0 + vec2(0.0, p * 0.5)),
        noise(qt_TexCoord0 * 3.0 + vec2(p * 0.5, 0.0))
    ) - 0.5;
    vec2 uvWarped = qt_TexCoord0 + warp * strength;
    vec4 a = texture(from, uvWarped);
    vec4 b = texture(to, uvWarped);
    float t = smoothstep(0.05, 0.95, p);
    t = t * t * (3.0 - 2.0 * t);
    fragColor = mix(a, b, t);
}
