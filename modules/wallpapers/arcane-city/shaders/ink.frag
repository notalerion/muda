// The drawing over the paint: lines where forms end, heavy in the shade, broken, gone or golden in the light
uniform sampler2D paintT, under, formT, handT, colourT;
uniform vec2 size;
uniform float unit, horizon;
out vec4 colour;
void main() {
    vec2 p = gl_FragCoord.xy;
    ivec2 at = ivec2(p);
    vec4 paint = texelFetch(paintT, at, 0);
    vec2 w = (vec2(fbm(p / (26.0 * unit)), fbm(p / (26.0 * unit) + 40.0)) - 0.5) * 3.4 * unit;
    vec2 q = p + w;
    float here = texture(formT, q / size).w;
    vec3 n = texture(formT, q / size).xyz;
    float press = fbm(p / (60.0 * unit) + 11.0), thick = (0.7 + 3.4 * press * press) * unit * (1.0 + 1.4 * exp(-here / 260.0));
    float rim = 0.0, fold = 0.0;
    for (int i = 0; i < 8; i++) {
        float a = float(i) * 0.785398;
        vec4 o = texture(formT, (q + vec2(cos(a), sin(a)) * thick) / size);
        float d = o.w < 1.0 ? 9000.0 : o.w;
        rim = max(rim, smoothstep(0.012, 0.03, (d - here) / max(here, 1.0)));
        fold = max(fold, smoothstep(0.35, 0.7, 1.0 - dot(o.xyz, n)) * step(1.0, o.w));
    }
    // Where it is small and full of things the brush was pointed and followed the drawing
    vec3 fine = texelFetch(under, at, 0).rgb;
    paint.rgb = mix(paint.rgb, fine, 0.68 * smoothstep(0.03, 0.13, length(fine - textureLod(under, p / size, 3.0).rgb)));
    float lit = texture(colourT, q / size).a, mask = texelFetch(handT, at, 0).z > 0.5 ? 1.0 : 0.0;
    float broken = smoothstep(0.34, 0.46, noise(p / (19.0 * unit) + 5.0));
    float far = exp(-max(here - 250.0, 0.0) / 620.0);
    vec3 c = paint.rgb;
    float line = max(rim, fold * 0.7) * broken * mix(1.0, 0.30, lit) * far * mask;
    vec3 ink = mix(vec3(0.035, 0.050, 0.150), vec3(0.200, 0.030, 0.130), smoothstep(0.52, 0.60, noise(p / (120.0 * unit) + 21.0)));
    c = mix(c, c * 0.16 + ink, line * 0.90);
    // Coloured light on the borders that look away from the sun: blue from the tower, magenta from the town below
    vec3 back = mix(vec3(0.20, 0.72, 0.95), vec3(0.92, 0.26, 0.62), smoothstep(0.45, 0.60, noise(p / (240.0 * unit) + 3.0)));
    float turned = rim * (1.0 - lit) * smoothstep(0.46, 0.58, noise(p / (36.0 * unit) + 90.0)) * smoothstep(-0.1, 0.5, dot(n, normalize(vec3(-sun.x, 0.5, -0.4))));
    c = mix(c, back * hour(0.55, 0.62, 0.45), turned * 0.62 * far * mask);
    // Edges that look to the sun catch it
    float gold = smoothstep(0.1, 0.45, dot(n, sun)) * lit * max(rim, fold) * smoothstep(0.45, 0.58, noise(p / (31.0 * unit))) * mask * far;
    c = mix(c, hour(vec3(0.62, 0.82, 1.0), vec3(1.0, 0.92, 0.74), vec3(1.0, 0.98, 0.88)) * 0.35 + c * 0.80, gold * 0.75 * mix(0.35, 1.0, far));
    // Pencil of the first sketch, still to be seen here and there in the dark
    float sketch = max(rim, fold) * smoothstep(0.62, 0.72, noise(p / (44.0 * unit) + 70.0)) * (1.0 - lit) * mask;
    c = mix(c, c + vec3(0.10, 0.17, 0.25), sketch * 0.95 * far);
    colour = vec4(c, mask);
}
