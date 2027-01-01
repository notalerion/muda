#version 440
#extension GL_GOOGLE_include_directive : enable

#include "transition.glsl"

void transitionMain() {
    float x = progress;
    x = smoothstep(0.0, 1.0, (x * 2.0 + qt_TexCoord0.x - 1.0));
    fragColor = mix(
        texture(from, (qt_TexCoord0 - 0.5) * (1.0 - x) + 0.5),
        texture(to, (qt_TexCoord0 - 0.5) * x + 0.5),
        x
    );
}
