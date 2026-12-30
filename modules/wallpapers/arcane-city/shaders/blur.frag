uniform sampler2D from;
uniform vec2 size, way;
uniform int bright;
out vec4 colour;
void main() {
    vec2 uv = gl_FragCoord.xy / size;
    vec4 s = vec4(0.0);
    float w = 0.0;
    for (int i = -12; i <= 12; i++) {
        float g = exp(-float(i * i) / 60.0);
        vec4 t = texture(from, uv + way * float(i) / size);
        if (bright == 1) t.a = 1.0;
        s += t * g;
        w += g;
    }
    colour = s / w;
}
