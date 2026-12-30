// From the canvas to the size of the film with a cubic filter, which keeps the strokes sharp, and a fine grain against bands
uniform sampler2D from;
uniform vec2 size;
uniform float grain;
out vec4 colour;
float cubic(float x) {
    x = abs(x);
    return x < 1.0 ? (1.5 * x - 2.5) * x * x + 1.0 : x < 2.0 ? ((-0.5 * x + 2.5) * x - 4.0) * x + 2.0 : 0.0;
}
void main() {
    vec2 full = vec2(textureSize(from, 0)), scale = full / size, mid = gl_FragCoord.xy * scale;
    vec3 sum = vec3(0.0);
    float all_ = 0.0;
    ivec2 a = ivec2(ceil(mid - 2.0 * scale - 0.5)), b = ivec2(floor(mid + 2.0 * scale - 0.5));
    for (int y = a.y; y <= b.y; y++) for (int x = a.x; x <= b.x; x++) {
        vec2 d = (vec2(x, y) + 0.5 - mid) / scale;
        float w = cubic(d.x) * cubic(d.y);
        sum += w * texelFetch(from, clamp(ivec2(x, y), ivec2(0), ivec2(full) - 1), 0).rgb;
        all_ += w;
    }
    vec2 g = gl_FragCoord.xy + grain * 61.0;
    colour = vec4(sum / all_ + (hash(g) + hash(g + 171.0) - 1.0) * 2.2 / 255.0, 1.0);
}
