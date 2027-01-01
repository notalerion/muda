#version 440
#extension GL_GOOGLE_include_directive : enable

#include "transition.glsl"

void transitionMain() {
    vec2 p = qt_TexCoord0;
    vec2 block = floor(p.xy / vec2(16.0));
    vec2 uvNoise = block / vec2(64.0);
    uvNoise += floor(vec2(progress) * vec2(1200.0, 3500.0)) / vec2(64.0);
    vec2 dist = progress > 0.0 ? (fract(uvNoise) - 0.5) * 0.3 * (1.0 - progress) : vec2(0.0);
    vec2 red = p + dist * 0.2;
    vec2 green = p + dist * 0.3;
    vec2 blue = p + dist * 0.5;
    fragColor = vec4(
        mix(texture(from, red), texture(to, red), progress).r,
        mix(texture(from, green), texture(to, green), progress).g,
        mix(texture(from, blue), texture(to, blue), progress).b,
        1.0
    );
}
