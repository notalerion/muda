#version 440
// From: upstream/glyph-rice/config/quickshell/glyph/components/shaders/dots.frag

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 size;
    float pitch;
    float circ;
    float paper;
};
layout(binding = 1) uniform sampler2D source;

void main() {
    vec2 p = qt_TexCoord0 * size;
    vec2 c = (floor(p / pitch) + 0.5) * pitch;
    if (circ > 0.5) {
        vec2 dc = c - size * 0.5;
        float rad = min(size.x, size.y) * 0.5;
        if (dot(dc, dc) > rad * rad) discard;
    }
    float r = pitch * 0.3;
    float m = 1.0 - smoothstep(r - 0.6, r + 0.6, distance(p, c));
    if (m <= 0.001) discard;
    vec4 t = texture(source, c / size);
    float l = dot(t.rgb, vec3(0.299, 0.587, 0.114));
    if (paper > 0.5) l = min(pow(l, 2.4), 0.72);
    fragColor = vec4(vec3(l), t.a) * m * qt_Opacity;
}
