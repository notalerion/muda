#version 440
#extension GL_GOOGLE_include_directive : enable

#include "transition.glsl"

const float power = 5.0;

vec4 transition(vec2 p) {
  vec4 fTex = texture(from, p);
  vec4 tTex = texture(to, p);
  float m = step(distance(fTex, tTex), progress);
  return mix(
    mix(fTex, tTex, m),
    tTex,
    pow(progress, power)
  );
}

void transitionMain() {
    fragColor = transition(qt_TexCoord0);
}
