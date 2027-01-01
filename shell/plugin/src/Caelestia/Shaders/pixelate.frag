#version 440
#extension GL_GOOGLE_include_directive : enable

#include "transition.glsl"

void transitionMain() {
    float bump = 1.0 - abs(progress - 0.5) * 2.0;
    float blocks = mix(800.0, 12.0, bump);
    vec2 q = floor(qt_TexCoord0 * blocks) / blocks + 0.5 / blocks;
    vec4 a = texture(from, q);
    vec4 b = texture(to, q);
    fragColor = mix(a, b, smoothstep(0.0, 1.0, progress));
}
