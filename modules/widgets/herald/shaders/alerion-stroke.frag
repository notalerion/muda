// SPDX-License-Identifier: GPL-3.0-or-later
// Two strokes of a broad brush to write on, with a lit edge. Drawing: 300 x 74.
// Build: /usr/lib/qt6/bin/qsb --glsl "100 es,120,150" -o alerion-stroke.frag.qsb alerion-stroke.frag
#version 440
#extension GL_GOOGLE_include_directive : require

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float drawing;
    vec4 signal;
    vec2 size;
};

#define boil drawing
const vec4 coat = vec4(0.07, 0.05, 0.12, 1.0), main_ = vec4(1.0);
#include "../../kit/shaders/paint-lib.frag"

void main() {
    vec2 p = qt_TexCoord0 * size;
    vec4 c = vec4(0.0);
    vec2 low = stroke(p, vec2(24.0, 50.0), vec2(280.0, 52.0), 21.0, 0.25, 4.0, -2.0), rim = stroke(p, vec2(16.0, 13.0), vec2(262.0, 9.0), 8.0, 0.75, 9.0, 2.0), top_ = stroke(p, vec2(14.0, 27.0), vec2(286.0, 25.0), 21.0, 0.25, 2.0, 2.0);
    lay(c, mix(signal.rgb * 0.75, mix(signal.rgb, vec3(1.0), 0.35), step(0.62, rim.y)), rim.x);
    lay(c, mix(vec3(0.105, 0.060, 0.150), vec3(0.190, 0.105, 0.235), step(0.60, low.y)), 0.96 * low.x);
    lay(c, mix(vec3(0.120, 0.065, 0.165), vec3(0.215, 0.115, 0.260), step(0.60, top_.y)), 0.96 * top_.x);
    fragColor = c * qt_Opacity;
}
