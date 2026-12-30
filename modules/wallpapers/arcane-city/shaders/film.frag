// One picture of the film. The painting stands still; what lives is laid over it, on held drawings, and ends where it began
uniform sampler2D skyT, cityT, glowT, formT, handT, bloomA, bloomB;
uniform vec2 size, lamp, moon;
uniform vec3 eye;
uniform float focal;
uniform float horizon, tall, turn; // turn: 0..1 through the loop
uniform int drawings;              // held drawings in the loop
out vec4 colour;

const float TAU = 6.2831853;
float wave(float cycles, float at) { return 0.5 + 0.5 * sin(TAU * (turn * cycles + at)); }

// Clouds move on for half a loop and are painted anew, each stroke at its own time
vec3 sky(vec2 uv, vec2 p) {
    float still = smoothstep(0.05, 0.12, length(p - moon) + step(0.42, day));
    vec2 go = vec2(0.030, 0.0025) * mix(0.35, 1.0, smoothstep(0.04, 0.34, p.y)) * vec2(size.y / size.x, 1.0) * still;
    float own = fbm(p * 5.0) + 0.35 * noise(p * vec2(34.0, 60.0));
    float a = fract(turn + own), b = fract(a + 0.5);
    float w = 1.0 - abs(a * 2.0 - 1.0);
    float m = smoothstep(0.30, 0.70, w + (noise(p * vec2(60.0, 130.0) + 9.0) - 0.5) * 0.34);
    return mix(texture(skyT, uv - go * (b - 0.5)).rgb, texture(skyT, uv - go * (a - 0.5)).rgb, m);
}
float bird(vec2 q, float flap, float s) {
    q /= s;
    q.x = abs(q.x);
    float y = q.y - (q.x * flap - q.x * q.x * (0.45 + 0.5 * flap));
    return smoothstep(0.17, 0.09, abs(y) + 0.10 * q.x) * step(q.x, 1.0) + smoothstep(0.24, 0.15, length(q * vec2(1.0, 1.5)));
}
// Smoke of a chimney: foot in metres and size. A torn body in two tones that leans with the wind and thins out
const vec4 FIRES[10] = vec4[](vec4(-150.0, 100.0, 330.0, 1.0), vec4(-104.0, 72.0, 228.0, 0.6), vec4(118.0, 86.0, 262.0, 0.65), vec4(182.0, 112.0, 390.0, 1.1), vec4(-60.0, 36.0, 222.0, 0.6),
    vec4(66.0, 38.0, 236.0, 0.7), vec4(-250.0, 140.0, 560.0, 1.5), vec4(262.0, 150.0, 600.0, 1.5), vec4(84.0, 34.0, 176.0, 0.42), vec4(-86.0, 34.0, 168.0, 0.42));
vec4 smoke(vec2 p, vec4 it, float id) {
    vec2 q = (p - (it.xy - eye.xy) / (it.z - eye.z) * focal) / (it.w * 62.0 / (it.z - eye.z) * focal);
    if (q.y < 0.0 || q.y > 1.0 || abs(q.x) > 1.3) return vec4(0.0);
    float h = q.y, wide = 0.022 + 0.17 * pow(h, 0.8), a = fract(turn + id * 0.37), b = fract(a + 0.5);
    float x = (q.x - 0.62 * pow(h, 1.5) - 0.035 * sin(h * 11.0 + id - TAU * turn)) / wide;
    vec2 n = vec2(q.x * 7.0 + id * 9.0, h * 6.5);
    float body = mix(fbm(n - vec2(0.0, b * 2.2)), fbm(n - vec2(0.0, a * 2.2)), 1.0 - abs(a * 2.0 - 1.0));
    float in_ = 1.0 - abs(x) + (body - 0.5) * 2.3 - 0.75 * smoothstep(0.45, 1.0, h);
    float light = smoothstep(0.0, 0.10, -x * 0.55 + (body - 0.5) * 2.0 - 0.10);
    vec3 dark = hour(vec3(0.10, 0.16, 0.29), vec3(0.34, 0.27, 0.42), vec3(0.56, 0.62, 0.72)), lit = hour(vec3(0.22, 0.34, 0.50), vec3(0.93, 0.60, 0.50), vec3(0.96, 0.93, 0.87));
    return vec4(mix(dark, lit, light * smoothstep(70.0, 115.0, it.y + h * it.w * 62.0)), smoothstep(0.0, 0.16, in_) * mix(0.80, 0.30, h));
}
void main() {
    vec2 uv = gl_FragCoord.xy / size, p = vec2((gl_FragCoord.x - size.x * 0.5) / size.y, uv.y - horizon);
    float held = floor(turn * float(drawings)), night = 1.0 - smoothstep(0.0, 0.45, day);
    vec4 hand = texture(handT, uv), glow = texture(glowT, uv);
    bool water = abs(hand.w - 4.0) < 0.5 && hand.z > 0.5;
    vec2 at = uv;
    if (water) { // level strokes that slide to and fro
        float row = floor(p.y * 330.0), r = hash(vec2(row, 3.0));
        at.x += (noise(vec2(p.x * 30.0 + r * 50.0, r * 9.0)) - 0.5) * 0.010 * sin(TAU * (floor(turn * float(drawings) * 0.5) / (float(drawings) * 0.5) * (2.0 + floor(r * 3.0)) + r));
        if (abs(texture(handT, at).w - 4.0) > 0.5) at = uv;
    }
    vec4 city = texture(cityT, at);
    vec3 s = sky(uv, p);
    // Stars, where the sky is bare
    vec2 cell = floor(p * 60.0);
    vec3 r = hash3(cell + 300.0);
    float bare = smoothstep(0.085, 0.045, dot(s - air(max(p.y, 0.0), p.x), vec3(0.4)));
    float star = step(0.86, r.x) * smoothstep(0.045 + 0.10 * r.y * r.y * r.y, 0.015, length(fract(p * 60.0) - 0.5 - (r.yz - 0.5) * 0.7));
    s += star * bare * night * smoothstep(0.08, 0.32, p.y) * smoothstep(0.05, 0.12, length(p - moon)) * vec3(0.62, 0.80, 1.0) * mix(0.35, 0.9, wave(2.0 + floor(r.z * 4.0), r.y));

    // Birds go round the tower once in a loop
    float birds = 0.0;
    for (int i = 0; i < 9; i++) {
        vec3 h = hash3(vec2(float(i), 4.0));
        float a = TAU * (held / float(drawings) + 0.055 * float(i) + 0.06 * h.x);
        vec2 b = lamp + vec2(cos(a) * (0.21 + 0.05 * h.y) * mix(1.0, 0.85, tall), 0.035 + sin(a) * 0.036 + 0.05 * h.z);
        float flap = sin(TAU * (held / float(drawings) * 32.0 + h.x)) * 0.55 + 0.25;
        birds = max(birds, bird(p - b, flap, 0.0072 + 0.0028 * -sin(a)) * step(float(i), 5.0 + 4.0 * day));
    }
    s = mix(s, hour(vec3(0.42, 0.58, 0.76), vec3(0.17, 0.12, 0.22), vec3(0.16, 0.22, 0.33)), clamp(birds, 0.0, 1.0) * 0.85);

    vec3 c = city.rgb;
    // Windows: a few go out and on again, lamps breathe
    float shine = max(glow.r, max(glow.g, glow.b));
    if (shine > 0.05 && glow.a < 1.5) {
        float k = fract(glow.a * 7.13), out_ = step(0.86, fract(glow.a * 13.7)) * smoothstep(0.46, 0.50, wave(1.0, k));
        c *= mix(1.0, 0.30, out_ * (1.0 - step(abs(hand.w - 6.0), 0.5)));
        c *= 1.0 + 0.10 * (hash(vec2(glow.a * 91.0, floor(held / 2.0))) - 0.5);
    }
    // The pulse: up the cords, then the bud answers
    float beat = fract(held / float(drawings) * 2.0), strong = hour(1.0, 0.85, 0.55);
    float answer = exp(-pow(max(beat - 0.62, 0.0) * 5.0, 2.0)) * smoothstep(0.56, 0.64, beat);
    vec3 blue = vec3(0.16, 0.58, 1.0);
    if (glow.a >= 7.5 && glow.a < 8.99) {
        float up = glow.a - 8.0, d = (beat * 1.55 - up) / 0.95;
        float run = exp(-d * d * (d > 0.0 ? 60.0 : 900.0)) * (0.7 + 0.5 * noise(vec2(up * 90.0, held))) * (up > 0.86 ? 0.22 : 1.0); // the leaves stay brass
        c += (blue * 0.85 + run * vec3(0.25, 0.30, 0.2)) * run * strong + blue * 0.16 * strong;
    }
    if (glow.a > 8.99) c *= 0.94 + 0.14 * answer + 0.03 * hash(vec2(held, 1.0));

    // Mist in the gorge, two veils that change places
    float low = smoothstep(-0.03, -0.17, p.y) * smoothstep(-0.52, -0.22, p.y) * (hand.z > 0.5 ? smoothstep(150.0, 420.0, texture(formT, uv).w) : 0.0);
    float t1 = turn, t2 = fract(turn + 0.5);
    float veil = mix(fbm(vec2(p.x * 4.0 - t2 * 0.5 + 5.0, p.y * 11.0)), fbm(vec2(p.x * 4.0 - t1 * 0.5, p.y * 11.0)), 1.0 - abs(t1 * 2.0 - 1.0));
    c = mix(c, hour(vec3(0.17, 0.31, 0.46), vec3(0.72, 0.52, 0.55), vec3(0.80, 0.86, 0.84)), low * smoothstep(0.44, 0.64, veil) * 0.20);
    c = mix(s, c, city.a);
    float behind = hand.z > 0.5 ? texture(formT, uv).w : 1e5;
    for (int i = 0; i < 10; i++) {
        vec4 k = smoke(p, FIRES[i], float(i));
        c = mix(c, k.rgb, k.a * step(FIRES[i].z - 3.0, behind));
    }

    // Glow of the lamps in the air, and the halo of the bud in brushed rings
    c += texture(bloomA, uv).rgb * hour(0.34, 0.20, 0.05) * (glow.a >= 8.0 && glow.a < 8.99 ? 0.3 : 1.0) + texture(bloomB, uv).rgb * hour(0.55, 0.28, 0.04);
    vec2 l = p - lamp;
    float far = length(l), ray = noise(vec2(atan(l.y, l.x) * 7.0, floor(held / 3.0) * 7.0)) * 0.5 + noise(vec2(atan(l.y, l.x) * 19.0, 3.0)) * 0.5;
    float ring = floor((far + 0.012 * ray + 0.006 * noise(l * 90.0)) * 26.0) / 26.0;
    float halo = exp(-far * 17.0) * 0.52 + exp(-ring * 7.0) * 0.26 * (0.75 + 0.5 * ray);
    c += blue * halo * strong * hour(1.0, 0.75, 0.40) * (0.80 + 0.55 * answer);

    // Sparks over the town
    for (int i = 0; i < 34; i++) {
        vec3 h = hash3(vec2(float(i), 21.0));
        float life = fract(turn * (1.0 + floor(h.x * 2.0)) + h.y);
        vec2 b = vec2((h.z - 0.5) * mix(0.75, 0.42, tall) + 0.014 * sin(TAU * (life * 2.0 + h.x)), -0.44 + 0.26 * h.x + life * 0.15);
        float d = length(p - b);
        c += (h.y < 0.55 ? vec3(1.0, 0.62, 0.25) : vec3(0.35, 1.0, 0.60)) * smoothstep(0.0021, 0.0006, d) * sin(life * 3.14159) * hour(0.95, 0.8, 0.10);
    }
    colour = vec4(clamp(c, 0.0, 1.0), 1.0);
}
