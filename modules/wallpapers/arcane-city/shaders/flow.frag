// Which way the brush goes where no form says it: along the edges of tones. xy: way, z: how much happens here
uniform sampler2D from, handT;
uniform vec2 size;
uniform int free_;
out vec4 colour;
float tone(vec2 p) { return dot(textureLod(from, p / size, 3.0).rgb, vec3(0.35, 0.45, 0.2)); }
void main() {
    vec2 p = gl_FragCoord.xy;
    vec3 t = vec3(0.0);
    float busy = 0.0;
    for (int i = 0; i < 9; i++) {
        vec2 q = p + (vec2(i % 3, i / 3) - 1.0) * 9.0, e = vec2(5.0, 0.0);
        vec2 g = vec2(tone(q + e) - tone(q - e), tone(q + e.yx) - tone(q - e.yx));
        t += vec3(g.x * g.x, g.y * g.y, g.x * g.y);
        busy += length(g);
    }
    float a = 0.5 * atan(2.0 * t.z, t.x - t.y) + 1.5708;
    vec2 way = vec2(cos(a), sin(a));
    if (free_ == 0) way = texelFetch(handT, ivec2(p), 0).xy;
    else way = normalize(way * sign(way.x + 1e-5) + vec2(0.0012 / (0.0004 + t.x + t.y) * 0.02 + 0.02, 0.0));
    colour = vec4(way, busy / 9.0, 1.0);
}
