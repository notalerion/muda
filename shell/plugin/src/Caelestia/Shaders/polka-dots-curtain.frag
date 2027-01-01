#version 440
#extension GL_GOOGLE_include_directive : enable

#include "transition.glsl"

const float dots = 20.0;

void transitionMain() {
    vec2 uv = qt_TexCoord0;
    bool nextImage = progress >= 1.0
        || distance(fract(uv * dots), vec2(0.5)) < progress / distance(uv, vec2(0.0));
    fragColor = nextImage ? texture(to, uv) : texture(from, uv);
}
