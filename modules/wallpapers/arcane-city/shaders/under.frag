// Air between the things: dark corners, distance, mist on the river, light of the lamps on what is near them
uniform int second; // the water needs the picture without water first
uniform sampler2D dryT, colourT, formT, handT, glowT, bloomA, bloomB;
uniform vec2 size;
uniform float horizon, tall, focal, eyeY;
out vec4 colour;
void main() {
    vec2 uv = gl_FragCoord.xy / size;
    ivec2 at = ivec2(gl_FragCoord.xy);
    vec4 c = texelFetch(colourT, at, 0), form = texelFetch(formT, at, 0), hand = texelFetch(handT, at, 0);
    vec4 glow = texelFetch(glowT, at, 0);
    if (second == 1 && abs(hand.w - 4.0) > 0.5) { colour = texelFetch(dryT, at, 0); return; }
    if (hand.z < 0.5) { colour = vec4(0.0); return; }
    vec2 p = vec2((gl_FragCoord.x - size.x * 0.5) / size.y, uv.y - horizon);
    float dist = form.w, z = dist / length(vec3(p / focal, 1.0));
    float y = eyeY + p.y / focal * z;
    float dark = 0.0;
    float reach = focal * size.y / z;
    for (int i = 0; i < 20; i++) {
        float a = float(i) * 2.39996 + hash(gl_FragCoord.xy) * 6.28, r = sqrt((float(i) + 0.5) / 20.0);
        vec2 o = vec2(cos(a), sin(a)) * r * clamp(reach * 7.0, 6.0, 260.0);
        float d = texture(formT, (gl_FragCoord.xy + o) / size).w;
        float gap = dist - d;
        dark += d > 0.0 && gap > 0.6 ? 1.0 - smoothstep(6.0, 34.0, gap) : 0.0;
    }
    dark = max(dark / 20.0 - 0.18, 0.0);
    vec3 k = c.rgb * mix(vec3(1.0), vec3(0.42, 0.40, 0.55), smoothstep(0.0, 0.55, dark) * (1.0 - c.a * 0.55));
    // Lamps throw their colour on the walls beside them
    vec3 near = texture(bloomA, uv).rgb, wide = texture(bloomB, uv).rgb;
    float town = smoothstep(46.0, 18.0, y);
    k += k * near * mix(1.5, 11.0, town) + (near * mix(0.02, 0.34, town) + wide * mix(0.06, 0.95, town)) * hour(1.0, 0.9, 0.35);
    if (second == 1) { // water: the picture upside down, drawn in level strokes
        float wave = (fbm(vec2(p.x * 9.0 * z / 200.0, y + z * 0.32)) - 0.5) * 0.16;
        vec3 ray = normalize(vec3(p.x / focal + wave, -p.y / focal + abs(wave) * 0.7, 1.0)), pos = vec3(p.x / focal * z, 0.0, z);
        vec3 seen = air(max(ray.y, 0.0) * 0.8, p.x) * 0.72;
        for (int i = 1; i < 70; i++) {
            pos += ray * (1.2 + float(i) * 0.16);
            vec2 q = vec2(pos.x, pos.y - eyeY) / pos.z * focal;
            vec2 s = vec2(q.x * size.y / size.x + 0.5, q.y + horizon);
            float there = texture(formT, s).w, mine = length(vec3(pos.x, pos.y - eyeY, pos.z));
            if (there > 0.0 && mine > there && mine < there + 22.0) { seen = texture(dryT, s).rgb; break; }
        }
        float skin = smoothstep(0.50, 0.62, fbm(vec2(p.x * 14.0 * z / 200.0, z * 0.45)));
        k = seen * mix(0.66, 0.86, skin) + hour(vec3(0.008, 0.03, 0.05), vec3(0.01, 0.03, 0.05), vec3(0.02, 0.07, 0.08));
    }
    // Distance
    vec3 haze = mix(air(0.012, p.x), hour(vec3(0.13, 0.24, 0.40), vec3(0.74, 0.50, 0.52), vec3(0.70, 0.79, 0.82)), 0.5);
    haze = mix(haze, hour(vec3(0.085, 0.16, 0.30), vec3(0.33, 0.36, 0.50), vec3(0.50, 0.66, 0.74)), smoothstep(0.35, 0.95, abs(p.x)) * 0.55);
    float f = 1.0 - exp(-max(z - 300.0, 0.0) / 820.0);
    k = mix(k, haze, f * hour(0.94, 0.94, 0.88));
    // Mist low in the gorge, blue in front and warm behind the rock
    float low = smoothstep(46.0, 0.0, y) * smoothstep(120.0, 560.0, z);
    k = mix(k, mix(hour(vec3(0.06, 0.17, 0.21), vec3(0.17, 0.27, 0.35), vec3(0.32, 0.46, 0.52)), hour(vec3(0.13, 0.24, 0.40), vec3(0.60, 0.46, 0.52), vec3(0.75, 0.80, 0.80)), smoothstep(300.0, 700.0, z)), low * 0.55);
    // The town breathes its own colours
    vec3 fume = mix(vec3(0.10, 0.42, 0.24), vec3(0.34, 0.15, 0.52), smoothstep(0.40, 0.58, fbm(vec2(p.x * 3.2 + 2.0, z * 0.006))));
    k += fume * low * hour(0.34, 0.16, 0.03) * smoothstep(620.0, 380.0, z);
    // The frame in front stays dark and quiet
    float front = smoothstep(210.0, 70.0, z);
    k = mix(k, vec3(dot(k, vec3(0.3, 0.5, 0.2))) * vec3(0.62, 0.80, 1.12), front * 0.25) * mix(1.0, 0.84, front);
    // The lower corners carry widgets: low and even there
    float corner = smoothstep(tall > 0.5 ? 0.10 : 0.28, tall > 0.5 ? 0.34 : 0.72, abs(p.x)) * smoothstep(-0.18, -0.38, p.y);
    k = mix(k, hour(vec3(0.035, 0.060, 0.115), vec3(0.11, 0.105, 0.18), vec3(0.17, 0.215, 0.29)), corner * 0.20);
    k = mix(k, glow.rgb, step(0.01, max(glow.r, max(glow.g, glow.b))) * mix(0.92, 0.55, f) * mix(1.0, 0.75, front) * (1.0 - 0.35 * corner));
    colour = vec4(k, 1.0);
}
