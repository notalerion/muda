// SPDX-License-Identifier: GPL-3.0-or-later
// Forms built of flat planes, each laid in with a broad brush that follows it. Include after a library with hash(), noise() and
// lay(). Not a shader by itself. No outline goes all the way round: edges are hard in the light and lost in the shade

// Above 0 inside a shape of four corners, given in turn; three corners: the last one twice
float quad(vec2 p, vec2 a, vec2 b, vec2 c, vec2 d) {
    vec2 m = (a + b + c + d) * 0.25, e;
    float far = 1e5;
    for (int i = 0; i < 4; i++) {
        vec2 u = i == 0 ? a : i == 1 ? b : i == 2 ? c : d, v = i == 0 ? b : i == 1 ? c : i == 2 ? d : a;
        e = v - u;
        float l = length(e);
        if (l < 0.01)
            continue;
        vec2 n = vec2(-e.y, e.x) / l;
        far = min(far, dot(p - u, n) * sign(dot(m - u, n)));
    }
    return far;
}

// The hairs of a brush drawn along `way`: x a tone from 0 to 1 in few steps, y the single hair
vec2 bristle(vec2 p, vec2 way, float wide, float seed) {
    vec2 q = vec2(dot(p, way), dot(p, vec2(-way.y, way.x)));
    q.y += 2.0 * (noise(vec2(q.x * 0.03, seed)) - 0.5);
    float row = floor(q.y / wide + seed * 3.1);
    float start = q.x / (wide * 5.5) + 7.0 * hash(vec2(row, seed));
    float hair = noise(vec2(q.y * 1.5, q.x * 0.035 + seed)) * 0.65 + noise(vec2(q.y * 3.4, q.x * 0.06 + seed)) * 0.35;
    float one = floor(start + 0.35 * hair);
    return vec2(floor(hash(vec2(one, row + seed)) * 4.0) / 3.0, hair);
}

// One plane. light and shade: the two paints it is mixed of; tone: how much light it gets, 0 to 1; way: along the form
void facet(inout vec4 c, vec2 p, vec2 a, vec2 b, vec2 d, vec2 e, vec3 light, vec3 shade, float tone, vec2 way, float seed) {
    float in_ = quad(p, a, b, d, e);
    if (in_ < -3.0)
        return;
    way = normalize(way);
    vec2 h = bristle(p, way, 7.0, seed);
    float cover = smoothstep(-0.45, 0.45, in_ + 1.9 * (h.y - 0.42) + 1.3 * (noise(p * 0.10 + seed) - 0.5));
    float t = clamp(tone + 0.24 * (h.x - 0.5) + 0.14 * (h.y - 0.5), 0.0, 1.0);
    vec3 col = mix(shade, light, smoothstep(0.0, 1.0, t));
    col = mix(col, col * vec3(0.72, 0.62, 0.82), 0.55 * smoothstep(2.6, 0.4, in_) * smoothstep(0.75, 0.25, tone) * step(0.42, noise(p * 0.07 + seed)));
    lay(c, col, cover);
}
