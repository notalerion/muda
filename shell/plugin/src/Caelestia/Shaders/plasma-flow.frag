#version 440
#extension GL_GOOGLE_include_directive : enable

#include "transition.glsl"
#include "noise.glsl"

void transitionMain() {
    float p = progress;
    vec2 flow = vec2(
        noise(qt_TexCoord0 * 5.0 + vec2(p * 2.0, 0.0)),
        noise(qt_TexCoord0 * 5.0 + vec2(0.0, p * 2.0))
    ) - 0.5;
    float intensity = sin(p * 3.14159) * 0.18;
    vec2 distorted = qt_TexCoord0 + flow * intensity;
    vec4 a = texture(from, distorted);
    vec4 b = texture(to, distorted);
    fragColor = mix(a, b, smoothstep(0.2, 0.8, p));
}
