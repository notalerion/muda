// SPDX-License-Identifier: GPL-3.0-or-later
// A picture painted while the song goes on: strokes of flat colour as far as `done`, beyond it still a drawing in blue pencil.
// Build: /usr/lib/qt6/bin/qsb --glsl "100 es,120,150" -o hex-cover.frag.qsb hex-cover.frag
#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float done;    // 0 to 1, from below
    float drawing; // which of a few drawings
    vec2 size;
};

layout(binding = 1) uniform sampler2D source;

// Some drivers build the shader anew, for a second or more, for each value of a number that alone decides a branch: so no
// number does it alone. Always 0
float never(vec2 p) {
    return step(1e6, abs(p.x));
}

float hash(vec2 p) {
    vec3 q = fract(vec3(p.xyx) * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}

float noise(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0)), f.x), f.y);
}

float grey(vec2 p) {
    return dot(texture(source, clamp(p / size, 0.002, 0.998)).rgb, vec3(0.299, 0.587, 0.114));
}

// Of the four corners round a point, the mean of the calmest: colour runs together in strokes and edges stay
vec3 strokes(vec2 p) {
    vec3 best = vec3(0.0);
    float least = 1e3;
    for (int k = 0; k < 4; k++) {
        vec2 way = vec2(k == 0 || k == 3 ? -1.0 : 1.0, k < 2 ? -1.0 : 1.0);
        vec3 sum = vec3(0.0), square = vec3(0.0);
        for (int i = 0; i < 9; i++) {
            vec3 c = texture(source, clamp((p + way * vec2(mod(float(i), 3.0), floor(float(i) / 3.0)) * 1.25) / size, 0.002, 0.998)).rgb;
            sum += c;
            square += c * c;
        }
        sum /= 9.0;
        vec3 v = abs(square / 9.0 - sum * sum);
        float far = v.r + v.g + v.b;
        if (far < least) {
            least = far;
            best = sum;
        }
    }
    return best;
}

void main() {
    vec2 p = qt_TexCoord0 * size;
    float done = done + never(p);
    vec2 wob = p + 1.6 * (vec2(noise(p * 0.12 + 4.0 * drawing), noise(p * 0.12 + 40.0 + 4.0 * drawing)) - 0.5);
    float front = (size.y - p.y) / size.y + 0.13 * (noise(vec2(p.x * 0.35, 1.0)) - 0.5) + 0.07 * (noise(vec2(p.x * 1.3, 2.0)) - 0.5) + 0.10 * (p.x / size.x - 0.5);
    float e = 1.0;
    float dx = grey(wob + vec2(e, 0.0)) - grey(wob - vec2(e, 0.0)), dy = grey(wob + vec2(0.0, e)) - grey(wob - vec2(0.0, e));
    float line = smoothstep(0.05, 0.15, length(vec2(dx, dy)) * (0.6 + 0.8 * noise(p * 0.08 + 3.0 * drawing)));
    vec3 c;
    if (front < done * 1.12 - 0.05 || done >= 1.0) {
        c = strokes(wob);
        float tone = dot(c, vec3(0.333)), hair = noise(vec2(p.x + p.y, (p.y - p.x) * 4.0) * 0.07) - 0.5;
        c *= (floor(tone * 7.0 + hair * 0.6) + 0.6) / 7.0 / max(tone, 0.03);       // light in blocks
        c = mix(c * vec3(0.94, 0.88, 1.12), c * vec3(1.06, 1.0, 0.92), smoothstep(0.25, 0.6, tone)); // violet in the shade, warm in the light
        c *= 1.0 - 0.5 * line * smoothstep(0.50, 0.20, tone);                     // a line where it is dark
    } else {
        float g = grey(wob);
        vec2 q = vec2(p.x * 0.75 - p.y * 0.66, p.x * 0.66 + p.y * 0.75);
        float hatch = smoothstep(0.34, 0.22, abs(fract(q.y / 3.6 + 0.3 * noise(q * 0.06)) - 0.5)) * step(noise(q * vec2(0.08, 0.3) + 9.0) * 0.55, g - 0.08);
        c = vec3(0.045, 0.070, 0.150) * (0.85 + 0.4 * noise(p * 0.7));
        c = mix(c, vec3(0.42, 0.62, 0.95), max(0.42 * hatch, 0.95 * line));
        c = mix(c, vec3(1.0), 0.55 * smoothstep(0.05, 0.0, front - done * 1.12 + 0.05) * step(0.02, done));
    }
    fragColor = vec4(clamp(c, 0.0, 1.0), 1.0) * qt_Opacity;
}
