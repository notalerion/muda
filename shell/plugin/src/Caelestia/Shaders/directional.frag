#version 440
#extension GL_GOOGLE_include_directive : enable

#include "transition.glsl"

const vec2 direction = vec2(0.0, 1.0);

vec4 transition (vec2 uv) {
  vec2 p = uv + progress * sign(direction);
  vec2 f = fract(p);
  return mix(
    texture(to, f),
    texture(from, f),
    step(0.0, p.y) * step(p.y, 1.0) * step(0.0, p.x) * step(p.x, 1.0)
  );
}

void transitionMain() {
    fragColor = transition(qt_TexCoord0);
}
