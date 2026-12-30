// One stroke of the brush: takes the colour under its middle and lies along the form
uniform sampler2D under, flowT, handT, formT;
uniform vec2 size;
uniform float wide, long_, seed, calm, spread;
uniform int across, first, order, free_;
out vec2 at;
flat out vec4 paint;
flat out vec3 self; // group, distance, own number
void main() {
    int k = first + gl_InstanceID;
    k = int((uint(k) * 2654435u + 77u) % uint(order)); // no rows: one here, one there
    vec2 cell = vec2(k % across, k / across);
    vec3 r = hash3(cell + seed * 17.0), s = hash3(cell * 1.7 + seed * 31.0 + 9.0);
    vec2 p = (cell + r.xy) * spread;
    gl_Position = vec4(9.0);
    paint = vec4(0.0); self = vec3(0.0); at = vec2(0.0);
    if (any(greaterThanEqual(p, size))) return;
    vec4 c = textureLod(under, p / size, 0.0), flow = texelFetch(flowT, ivec2(p), 0);
    if (c.a < 0.5 || flow.z > calm * (0.7 + 0.6 * s.z)) return; // broad strokes only where little happens
    vec4 hand = free_ == 1 ? vec4(0.0) : texelFetch(handT, ivec2(p), 0);
    vec2 way = flow.xy;
    float a = (s.x - 0.5) * (free_ == 1 ? 0.5 : 0.22);
    if (free_ == 0 && s.y < 0.22) way = vec2(-way.y, way.x);
    way = mat2(cos(a), sin(a), -sin(a), cos(a)) * way;
    vec2 u = vec2(gl_VertexID & 1, gl_VertexID >> 1) * 2.0 - 1.0;
    float w = wide * mix(0.6, 1.25, r.z), l = long_ * mix(0.55, 1.35, s.y) / (1.0 + flow.z * 9.0);
    l = max(l, w * 1.1);
    at = u * vec2(l / w, 1.0);
    vec2 q = p + way * u.x * l * 0.5 + vec2(-way.y, way.x) * u.y * w * 0.5;
    gl_Position = vec4(q / size * 2.0 - 1.0, 0.0, 1.0);
    // Paint is never mixed twice the same
    float v = (r.x - 0.5) * (free_ == 1 ? 0.10 : 0.17), h = s.z - 0.5;
    if (free_ == 0) { float k = mix(0.40, 1.0, smoothstep(0.12, 0.45, dot(c.rgb, vec3(0.3, 0.5, 0.2)))); v *= k; h *= k; } // shade stays clean
    paint = vec4(c.rgb * (1.0 + v) + vec3(h, -h * 0.25, -h) * (free_ == 1 ? 0.022 : 0.045), l / w);
    self = vec3(hand.z, free_ == 1 ? 0.0 : texelFetch(formT, ivec2(p), 0).w, r.x * 91.0 + s.x);
}
