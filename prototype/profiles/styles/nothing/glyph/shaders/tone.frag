#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 1) in vec4 span;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float paper;
    vec4 ink;
};
layout(binding = 1) uniform sampler2D source;

void main() {
    vec4 t = texture(source, qt_TexCoord0);
    if (t.a < 0.004) discard;
    float l = dot(t.rgb / t.a, vec3(0.299, 0.587, 0.114));
    l = mix(l, 1.0 - l, paper);
    float width = span.y - span.x;
    float tone = width < 0.05 ? 1.0 : mix(span.w, 1.0, pow(clamp((l - span.x) / width, 0.0, 1.0), span.z));
    fragColor = vec4(mix(vec3(paper), ink.rgb, tone), 1.0) * t.a * qt_Opacity;
}
