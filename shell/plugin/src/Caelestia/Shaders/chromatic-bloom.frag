#version 440
#extension GL_GOOGLE_include_directive : enable

#include "transition.glsl"

void transitionMain() {
    float p = progress;
    float intensity = sin(p * 3.14159);
    vec2 c = qt_TexCoord0 - vec2(0.5);
    vec2 dir = c * intensity * 0.15;
    vec3 oldc = vec3(
        texture(from, qt_TexCoord0 + dir).r,
        texture(from, qt_TexCoord0).g,
        texture(from, qt_TexCoord0 - dir).b
    );
    vec3 newc = vec3(
        texture(to, qt_TexCoord0 + dir).r,
        texture(to, qt_TexCoord0).g,
        texture(to, qt_TexCoord0 - dir).b
    );
    vec3 mixed = mix(oldc, newc, smoothstep(0.4, 0.6, p));
    vec3 bloom = vec3(0.0);
    for (int i = 1; i <= 4; i++) {
        float r = float(i) * 0.01 * intensity;
        bloom += texture(to, qt_TexCoord0 + vec2(r, 0.0)).rgb;
        bloom += texture(to, qt_TexCoord0 - vec2(r, 0.0)).rgb;
        bloom += texture(to, qt_TexCoord0 + vec2(0.0, r)).rgb;
        bloom += texture(to, qt_TexCoord0 - vec2(0.0, r)).rgb;
    }
    bloom /= 16.0;
    mixed = mix(mixed, mixed + bloom * 0.5, intensity);
    fragColor = vec4(mixed, 1.0);
}
