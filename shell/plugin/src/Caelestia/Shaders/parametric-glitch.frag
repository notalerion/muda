#version 440
#extension GL_GOOGLE_include_directive : enable

#include "transition.glsl"

const float ampx = 1.0;
const float ampy = 1.0;

vec4 transition (vec2 uv) {
  vec4 fromColor = texture(from, uv);
  vec4 toColor = texture(to, uv);
  float r = fromColor.r;
  float g = fromColor.g;
  float b = fromColor.b;
  float sphere = r*r + g*g + b*b - 1.0; //3 to 1
  float spiralX = cos(sphere - uv.x/(progress + .01));
  float spiralY = sin(sphere - uv.y/(progress+.01));
  vec2 st = uv;
  st.x = fract(ampx*st.x*spiralX); //1 to 2
  st.y = fract(ampy*st.y*spiralY);
  vec2 diff = uv - st;
  fromColor = texture(from, uv + progress*diff);
  return mix(fromColor, toColor, progress);
}

void transitionMain() {
    fragColor = transition(qt_TexCoord0);
}
