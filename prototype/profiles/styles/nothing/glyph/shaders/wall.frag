#version 440
// From: upstream/glyph-rice/config/quickshell/glyph/components/shaders/wall.frag

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 size;
    vec2 origin;
    vec2 cropA;
    vec2 cropB;
    vec4 lo;
    vec4 hi;
    vec4 bg;
    float pitch;
    float dots;
    float mono;
    float bright;
    float wave;
    float hasA;
    float hasB;
};
layout(binding = 1) uniform sampler2D srcA;
layout(binding = 2) uniform sampler2D srcB;

void main() {
    if (wave <= 0.0001) {
        if (hasA <= 0.5) discard;
        if (dots <= 0.001) {
            vec4 t = texture(srcA, (qt_TexCoord0 - 0.5) * cropA + 0.5);
            vec3 rgb = t.rgb + bg.rgb * (1.0 - t.a);
            float l = dot(rgb, vec3(0.299, 0.587, 0.114));
            vec3 col = mix(bg.rgb, mix(rgb, mix(lo.rgb, hi.rgb, l), mono), bright);
            float dotA = max(bg.a, t.a);
            fragColor = vec4(col * dotA, dotA) * qt_Opacity;
            return;
        }
        vec2 p = qt_TexCoord0 * size;
        vec2 c = (floor(p / pitch) + 0.5) * pitch;
        float r = pitch * mix(0.75, 0.3, dots);
        float m = 1.0 - smoothstep(r - 0.6, r + 0.6, distance(p, c));
        if (m <= 0.001) {
            if (bg.a <= 0.001) discard;
            fragColor = vec4(bg.rgb * bg.a, bg.a) * qt_Opacity;
            return;
        }
        vec2 uv = mix(p, c, dots) / size - 0.5;
        vec4 t = texture(srcA, uv * cropA + 0.5);
        vec3 rgb = t.rgb + bg.rgb * (1.0 - t.a);
        float l = dot(rgb, vec3(0.299, 0.587, 0.114));
        vec3 col = mix(bg.rgb, mix(rgb, mix(lo.rgb, hi.rgb, l), mono), bright);
        float dotA = max(bg.a, t.a);
        float a = mix(bg.a, dotA, m);
        vec3 outRgb = mix(bg.rgb * bg.a, col * dotA, m);
        fragColor = vec4(outRgb, a) * qt_Opacity;
        return;
    }

    vec2 p = qt_TexCoord0 * size;
    vec2 c = (floor(p / pitch) + 0.5) * pitch;

    float band = pitch * 14.0;
    float far = length(max(origin, size - origin)) + band;
    float k = clamp((wave * far - distance(c, origin)) / band, 0.0, 1.0);
    float crest = 1.0 - abs(2.0 * k - 1.0);
    bool isB = k > 0.5;
    float has = isB ? hasB : hasA;

    float d = max(dots, crest);
    float r = pitch * mix(0.75, 0.3, d) * (1.0 + 0.55 * crest);
    float m = 1.0 - smoothstep(r - 0.6, r + 0.6, distance(p, c));
    if (m <= 0.001) {
        if (has <= 0.5 || bg.a <= 0.001) discard;
        fragColor = vec4(bg.rgb * bg.a, bg.a) * qt_Opacity;
        return;
    }

    vec2 uv = mix(p, c, d) / size - 0.5;
    vec4 t = has > 0.5 ? (isB ? texture(srcB, uv * cropB + 0.5) : texture(srcA, uv * cropA + 0.5)) : vec4(0.0);
    vec3 rgb = t.rgb + bg.rgb * (1.0 - t.a);
    float l = dot(rgb, vec3(0.299, 0.587, 0.114));
    vec3 col = has > 0.5 ? mix(bg.rgb, mix(rgb, mix(lo.rgb, hi.rgb, l), mono), bright) : bg.rgb;
    col = mix(col, hi.rgb, 0.4 * crest);

    float dotA = max(bg.a, t.a);
    float a = has > 0.5 ? mix(bg.a, dotA, m) : m * crest;
    vec3 outRgb = has > 0.5 ? mix(bg.rgb * bg.a, col * dotA, m) : col * a;
    fragColor = vec4(outRgb, a) * qt_Opacity;
}
