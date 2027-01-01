#version 440
#extension GL_GOOGLE_include_directive : enable

#include "transition.glsl"

void transitionMain() {
    float p = progress;
    float waveX = (qt_TexCoord0.x + qt_TexCoord0.y) * 0.5;
    float waveP = smoothstep(0.0, 1.0, p * 1.6 - waveX * 0.6);
    float bump = sin(waveP * 3.14159);
    float blocks = mix(800.0, 8.0, bump);
    vec2 q = floor(qt_TexCoord0 * blocks) / blocks + 0.5 / blocks;
    vec4 a = texture(from, q);
    vec4 b = texture(to, q);
    fragColor = mix(a, b, smoothstep(0.0, 1.0, waveP));
}
