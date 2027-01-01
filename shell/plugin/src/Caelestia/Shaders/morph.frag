#version 440
#extension GL_GOOGLE_include_directive : enable

#include "transition.glsl"

const float strength = 0.15;

void transitionMain() {
    vec4 ca = texture(from, qt_TexCoord0);
    vec4 cb = texture(to, qt_TexCoord0);
    vec2 oa = (((ca.rg + ca.b) * 0.5) * 2.0 - 1.0);
    vec2 ob = (((cb.rg + cb.b) * 0.5) * 2.0 - 1.0);
    vec2 oc = mix(oa, ob, 0.5) * strength;
    float w0 = progress;
    float w1 = 1.0 - w0;
    fragColor = mix(texture(from, qt_TexCoord0 + oc * w0), texture(to, qt_TexCoord0 - oc * w1), progress);
}
