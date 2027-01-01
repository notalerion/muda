#version 440
#extension GL_GOOGLE_include_directive : enable

#include "transition.glsl"

void transitionMain() {
    vec4 a = texture(from, qt_TexCoord0);
    vec4 b = texture(to, qt_TexCoord0);
    fragColor = mix(a, b, progress);
}
