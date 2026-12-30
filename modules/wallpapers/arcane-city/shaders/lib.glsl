// SPDX-License-Identifier: GPL-3.0-or-later
uniform float day; // the hour: 0 night, .5 dusk or dawn, 1 day
uniform vec3 sun;  // the way to what gives light, the sun or the moon

uniform float special; // 1: the violet hour. Light falls as at dusk, the colours are its own

// Value decides, violet in the shade over magenta to rose in the light
vec3 violet(vec3 c) {
    float l = dot(c, vec3(0.3, 0.5, 0.2));
    vec3 v = mix(vec3(0.018, 0.012, 0.070), vec3(0.150, 0.085, 0.360), smoothstep(0.0, 0.28, l));
    v = mix(v, vec3(0.540, 0.150, 0.500), smoothstep(0.26, 0.52, l));
    v = mix(v, vec3(0.980, 0.330, 0.480), smoothstep(0.50, 0.78, l));
    return mix(mix(v, vec3(1.0, 0.72, 0.78), smoothstep(0.78, 1.0, l)), c, 0.10);
}
// A colour of the palette at this hour
vec3 hour(vec3 night, vec3 dusk, vec3 noon) {
    if (special > 0.5) return violet(mix(night, dusk, 0.80));
    return day < 0.5 ? mix(night, dusk, smoothstep(0.0, 1.0, day * 2.0)) : mix(dusk, noon, smoothstep(0.0, 1.0, day * 2.0 - 1.0));
}
float hour(float night, float dusk, float noon) {
    return day < 0.5 ? mix(night, dusk, smoothstep(0.0, 1.0, day * 2.0)) : mix(dusk, noon, smoothstep(0.0, 1.0, day * 2.0 - 1.0));
}

float hash(vec2 p) {
    vec3 q = fract(vec3(p.xyx) * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}
vec3 hash3(vec2 p) {
    vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
    q += dot(q, q.yxz + 33.33);
    return fract((q.xxy + q.yzz) * q.zyx);
}
float noise(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1)), f.x), f.y);
}
float fbm(vec2 p) {
    return noise(p) * 0.5 + noise(p * 2.03 + 7.1) * 0.3 + noise(p * 4.1 + 3.7) * 0.2;
}
// The sky without clouds; e: height over the horizon in heights of the picture, x: across from the tower
vec3 air(float e, float x) {
    vec3 c = hour(vec3(0.24, 0.39, 0.52), vec3(0.99, 0.74, 0.52), vec3(0.99, 0.91, 0.74));
    c = mix(c, hour(vec3(0.145, 0.27, 0.43), vec3(0.88, 0.53, 0.47), vec3(0.80, 0.86, 0.82)), smoothstep(0.0, 0.10, e));
    c = mix(c, hour(vec3(0.085, 0.175, 0.335), vec3(0.50, 0.40, 0.52), vec3(0.50, 0.71, 0.78)), smoothstep(0.07, 0.22, e));
    c = mix(c, hour(vec3(0.048, 0.105, 0.235), vec3(0.19, 0.29, 0.40), vec3(0.25, 0.50, 0.67)), smoothstep(0.17, 0.36, e));
    c = mix(c, hour(vec3(0.026, 0.056, 0.145), vec3(0.075, 0.165, 0.25), vec3(0.115, 0.315, 0.50)), smoothstep(0.30, 0.58, e));
    return mix(c, c * vec3(0.72, 0.76, 0.92), smoothstep(0.15, 0.9, abs(x + 0.10)));
}
