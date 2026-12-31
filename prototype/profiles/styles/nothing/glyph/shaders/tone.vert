#version 440

layout(location = 0) in vec4 qt_Vertex;
layout(location = 1) in vec2 qt_MultiTexCoord0;
layout(location = 0) out vec2 qt_TexCoord0;
layout(location = 1) out vec4 span;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float paper;
    vec4 ink;
};
layout(binding = 1) uniform sampler2D source;

const int SIDE = 16;
const float MIDDLE = 0.6;
const float FLOOR = 0.3;
const float FLOOR_DARK = 0.56;

void main() {
    float weight = 0.0, sum = 0.0, squares = 0.0, low = 1.0, high = 0.0;
    for (int i = 0; i < SIDE * SIDE; i++) {
        vec4 t = texture(source, (vec2(i - SIDE * (i / SIDE), i / SIDE) + 0.5) / float(SIDE));
        if (t.a < 0.2) continue;
        float l = dot(t.rgb / t.a, vec3(0.299, 0.587, 0.114));
        l = mix(l, 1.0 - l, paper);
        weight += t.a;
        sum += l * t.a;
        squares += l * l * t.a;
        low = min(low, l);
        high = max(high, l);
    }
    float mean = sum / max(weight, 0.001);
    float spread = sqrt(max(squares / max(weight, 0.001) - mean * mean, 0.0));
    float from = max(low, mean - 1.6 * spread);
    float to = min(high, mean + 1.2 * spread);
    float middle = clamp((mean - from) / max(to - from, 0.001), 0.05, 0.95);
    span = vec4(from, to, min(1.0, log(MIDDLE) / log(middle)), mix(FLOOR_DARK, FLOOR, smoothstep(0.0, 0.35, middle)));
    qt_TexCoord0 = qt_MultiTexCoord0;
    gl_Position = qt_Matrix * qt_Vertex;
}
