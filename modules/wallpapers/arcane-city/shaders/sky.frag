// Clouds as a painter builds them: a few large round masses with a flat foot, small heads only on top. Three values, no more:
// the large form decides them, the small one only bends their border. Hard edge to the light, soft edge in the shade
uniform vec2 size;
uniform float horizon, tall;
uniform vec2 moon;
out vec4 colour;

const int CLOUDS = 8;
// Middle of the foot, half width, height; x across from the tower, y over the horizon, in heights of the picture. Far ones first
const vec4 WIDE[CLOUDS] = vec4[](vec4(0.16, 0.030, 0.20, 0.035), vec4(-0.20, 0.045, 0.19, 0.055), vec4(0.40, 0.085, 0.20, 0.085), vec4(-0.44, 0.105, 0.20, 0.125),
    vec4(0.80, 0.150, 0.20, 0.13), vec4(0.66, 0.215, 0.23, 0.17), vec4(-0.90, 0.200, 0.22, 0.14), vec4(-0.70, 0.225, 0.21, 0.20));
const vec4 TALL[CLOUDS] = vec4[](vec4(0.05, 0.020, 0.20, 0.022), vec4(0.21, 0.055, 0.13, 0.040), vec4(-0.19, 0.050, 0.13, 0.042), vec4(0.33, 0.115, 0.14, 0.085),
    vec4(-0.33, 0.120, 0.13, 0.080), vec4(-0.24, 0.165, 0.13, 0.115), vec4(0.36, 0.215, 0.12, 0.09), vec4(-0.33, 0.295, 0.15, 0.085));

// One cloud. x: how far inside, y: height towards the eye; n: way of the small form
vec2 mass(vec2 p, vec4 it, float id, out vec3 n) {
    vec2 q = p - it.xy;
    float hand = min(it.w * 7.0, 1.0); // a small cloud gets a smaller wobble
    q += ((vec2(noise(p * 34.0 + id), noise(p * 34.0 + id + 50.0)) - 0.5) * 0.013 + (vec2(noise(p * 90.0), noise(p * 90.0 + 9.0)) - 0.5) * 0.004) * hand;
    vec2 best = vec2(-1.0, 0.0);
    n = vec3(0.0, 0.0, -1.0);
    for (int j = 0; j < 22; j++) {
        vec3 r = hash3(vec2(float(j), id * 7.0 + 3.0));
        float x, y, R;
        if (j < 8) { // large bodies on the foot, the highest near the middle
            x = (float(j) + 0.5) / 4.0 - 1.0 + (r.x - 0.5) * 0.16;
            float crown = pow(max(1.0 - pow(abs(x - 0.25 * (hash(vec2(id, 1.0)) - 0.5)), 1.8), 0.0), 0.8) * (0.72 + 0.42 * r.y);
            R = it.w * mix(0.24, 0.50, crown);
            y = max(crown * it.w - R, R * 0.35);
        } else { // heads on the shoulders of the large ones
            x = (r.x * 2.0 - 1.0) * 0.80;
            float crown = pow(max(1.0 - pow(abs(x), 1.8), 0.0), 0.8);
            R = it.w * mix(0.10, 0.22, r.y * r.y);
            y = crown * it.w * (0.62 + 0.30 * r.z) - R * 0.2;
        }
        vec2 d = q - vec2(x * it.z, y);
        float in_ = R - length(d);
        if (in_ > 0.0) {
            float z = sqrt(R * R - dot(d, d)) + (j < 8 ? 0.0 : R * 0.6);
            if (z > best.y) { best.y = z; n = normalize(vec3(d, -sqrt(R * R - dot(d, d)))); }
        }
        best.x = max(best.x, in_);
    }
    // The body between them, and the flat foot
    vec2 e = q / vec2(it.z * 0.86, it.w * 0.52);
    best.x = max(best.x, (1.0 - length(e)) * it.w * 0.5);
    best.x = min(best.x, (q.y + it.w * 0.05 * (1.0 + noise(p * vec2(18.0, 3.0) + id))) * 0.9);
    return best;
}
void main() {
    vec2 p = vec2((gl_FragCoord.x - size.x * 0.5) / size.y, gl_FragCoord.y / size.y - horizon);
    float e = max(p.y, 0.0);
    vec3 c = air(e, p.x);
    // High thin veils, drawn long
    float veil = fbm(vec2(p.x * 1.6 + p.y * 1.2, p.y * 11.0 - p.x * 0.8) + 4.0);
    c = mix(c, mix(hour(vec3(0.20, 0.33, 0.47), vec3(0.95, 0.60, 0.50), vec3(1.0, 0.95, 0.84)), hour(vec3(0.07, 0.13, 0.26), vec3(0.22, 0.33, 0.43), vec3(0.40, 0.60, 0.72)), smoothstep(0.08, 0.36, e)), smoothstep(0.50, 0.70, veil) * 0.42);
    // The moon, before the clouds are laid over it
    float night = 1.0 - smoothstep(0.0, 0.42, day);
    vec2 m = p - moon;
    float disc = length(m), face = fbm(m * 70.0 + 2.0);
    c += night * vec3(0.18, 0.33, 0.50) * (exp(-disc * 11.0) * 0.75 + step(disc, 0.078 + 0.004 * face) * 0.13);
    c = mix(c, mix(vec3(0.70, 0.82, 0.92), vec3(0.96, 0.98, 0.95), smoothstep(0.42, 0.52, face + m.x * 4.0)), night * smoothstep(0.0375, 0.0360, disc));
    vec3 light = night > 0.5 ? vec3(0.0) : normalize(vec3(-0.74, 0.60, -0.38));
    vec4 it;
    for (int i = 0; i < CLOUDS; i++) {
        it = tall < 0.5 ? WIDE[i] : TALL[i];
        vec2 q = p - it.xy;
        if (abs(q.x) > it.z * 1.35 || q.y < -it.w * 0.3 || q.y > it.w * 1.5) continue;
        vec3 small;
        vec2 in_ = mass(p, it, float(i), small);
        if (in_.x <= 0.0) continue;
        if (night > 0.5) light = normalize(vec3(moon - p, 0.06)); // the moon stands behind them and only draws a border
        vec2 m2 = (q - vec2(0.0, it.w * 0.34)) / vec2(it.z, it.w * 0.72);
        vec3 large = normalize(vec3(m2, -sqrt(max(1.0 - dot(m2, m2), 0.06))));
        float w = fbm(p * 24.0 + float(i)) - 0.5, foot = smoothstep(0.42, 0.0, q.y / it.w);
        float s = dot(normalize(mix(small, large, mix(0.42, 0.88, foot))), light) * 0.5 + 0.5 - 0.30 * foot + w * 0.10;
        if (night > 0.5) s = s * smoothstep(0.080, 0.012, in_.x) * smoothstep(1.7, 0.1, length(moon - p));
        float a = smoothstep(0.43, 0.46, s), b = smoothstep(0.665, 0.69, s);
        float h = smoothstep(0.03, 0.30, e);
        vec3 dark = mix(hour(vec3(0.105, 0.195, 0.325), vec3(0.66, 0.42, 0.47), vec3(0.72, 0.77, 0.79)), hour(vec3(0.074, 0.142, 0.278), vec3(0.235, 0.235, 0.345), vec3(0.47, 0.60, 0.70)), h);
        vec3 mid = mix(hour(vec3(0.140, 0.250, 0.385), vec3(0.89, 0.55, 0.48), vec3(0.90, 0.87, 0.80)), hour(vec3(0.105, 0.190, 0.340), vec3(0.56, 0.41, 0.47), vec3(0.76, 0.79, 0.79)), h);
        vec3 lit = mix(hour(vec3(0.22, 0.36, 0.50), vec3(1.0, 0.80, 0.60), vec3(1.0, 0.95, 0.83)), hour(vec3(0.215, 0.345, 0.500), vec3(0.97, 0.69, 0.56), vec3(0.99, 0.95, 0.85)), h);
        vec3 k = mix(mix(dark, mid, a), lit, b);
        // The same planes as on the houses: flat dabs that turn with the mass, and a warm edge where light ends
        vec2 turned = mat2(0.82, 0.57, -0.57, 0.82) * (p + small.xy * 0.012);
        vec2 dab = turned * vec2(26.0, 58.0) + (vec2(noise(p * 40.0), noise(p * 40.0 + 20.0)) - 0.5) * 1.1;
        float tint = floor(hash(floor(dab) + float(i) * 13.0) * 4.0) / 3.0;
        k *= mix(vec3(0.90, 0.91, 0.99), vec3(1.07, 1.03, 0.97), tint);
        k = mix(k, mid * hour(vec3(1.0), vec3(1.22, 0.84, 0.78), vec3(1.08, 0.97, 0.90)), special > 0.5 ? 0.0 : a * (1.0 - a) * 2.4);
        k = mix(k, air(e, p.x), foot * 0.38); // the foot is lost in the air
        float soft = mix(0.016, 0.0022, clamp(a * 0.6 + b, 0.0, 1.0)) + 0.012 * foot;
        c = mix(c, k, smoothstep(0.0, soft, in_.x));
    }
    colour = vec4(c, 1.0);
}
