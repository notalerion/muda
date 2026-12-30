// Colour and light of the set, as flat blocks: what the brush will pick its colours from
in vec3 world, local;
flat in vec3 sized;
flat in vec4 what; // stuff, seed, group, plain
flat in vec3 facing;
in vec3 round_;
uniform mat4 view, sunView;
uniform sampler2D sunDepth;
uniform vec3 eye;
uniform vec2 size;
layout(location = 0) out vec4 oColour; // colour, how much sun
layout(location = 1) out vec4 oForm;   // normal, distance
layout(location = 2) out vec4 oHand;   // way of the brush on the picture, group, stuff
layout(location = 3) out vec4 oGlow;   // own light, its beat

float sunlit(vec3 p, vec3 n) {
    vec4 q = sunView * vec4(p + n * 0.8, 1.0);
    vec3 s = q.xyz * 0.5 + 0.5;
    float lit = 0.0;
    for (int i = 0; i < 16; i++)
        lit += step(s.z - 0.0009, texture(sunDepth, s.xy + (vec2(i & 3, i >> 2) - 1.5) * 0.00026).r);
    return smoothstep(0.25, 0.75, lit / 16.0);
}
vec3 lampColour(float k) {
    return k < 0.34 ? vec3(1.0, 0.62, 0.22) : k < 0.66 ? vec3(0.28, 0.95, 0.50) : k < 0.97 ? vec3(0.70, 0.32, 1.0) : vec3(1.0, 0.30, 0.45);
}
void main() {
    int stuff = int(what.x + 0.5);
    float seed = what.y;
    vec3 n = normalize(round_);
    float far = world.z;
    if (stuff == 2 && sized.y == 1.0) n *= sign(dot(n, eye - world)); // leaves are seen from both sides
    vec3 glow = vec3(0.0);
    float beat = hash(vec2(what.z, floor(local.y / 3.4)));

    // Light: sun, broken into blocks by the hand; the front of the gorge lies under a cloud
    float wob = (fbm(world.xz * 0.11 + world.y * 0.13) - 0.5);
    float ray = max(dot(n, sun), 0.0) * sunlit(world, n);
    float open_ = smoothstep(215.0, 330.0, far + 90.0 * (fbm(world.xz * 0.012) - 0.5) + world.y * 0.45);
    float cloud = smoothstep(0.40, 0.50, fbm(world.xz * 0.0052 + 3.3) + 0.10 * wob + 0.03);
    open_ *= mix(1.0, 0.06 + 0.94 * cloud, smoothstep(40.0, 90.0, length(world.xz - vec2(8.0, 352.0))));
    open_ *= smoothstep(14.0, 34.0, world.y + wob * 16.0);
    ray *= open_;
    float a = smoothstep(0.10, 0.16, ray + wob * 0.10), b = smoothstep(0.44, 0.50, ray + wob * 0.22);
    float up = max(n.y, 0.0);

    // Pale stone; what light, half light and shade make of any colour comes below
    vec3 own = mix(vec3(0.86, 0.76, 0.70), vec3(1.0, 0.92, 0.79), smoothstep(0.0, 0.8, seed));
    bool side = abs(n.y) < 0.35;
    float u = abs(facing.x) > 0.5 ? local.z : local.x, wide = abs(facing.x) > 0.5 ? sized.z : sized.x;
    vec3 along = vec3(0.0, 1.0, 0.0);

    if (stuff == 1) { // tiles
        own = seed < 0.38 ? vec3(0.41, 0.56, 0.57) : seed < 0.64 ? vec3(0.42, 0.45, 0.56) : vec3(0.77, 0.47, 0.37);
        own *= 0.9 + 0.25 * fract(seed * 17.0);
        own *= 1.0 - step(0.80, fract(local.y / 1.3 + wob * 0.5)) * 0.14;
        along = normalize(vec3(0.0, 1.0, 0.0) - n * n.y + 1e-4);
    } else if (stuff == 2) { // brass, green where the rain runs
        float old = smoothstep(0.50, 0.60, noise(vec2(atan(local.z, local.x) * 9.0 + seed * 9.0, local.y * 0.05)) * 0.6 + 0.25 * wob + 0.30 * fract(local.y / max(sized.y, 24.0)) + (seed - 0.5) * 0.25);
        own = mix(vec3(1.0, 0.70, 0.33), vec3(0.48, 0.70, 0.60), old * 0.75);
    } else if (stuff == 3) { // ground: rock on steep parts, streets and gardens on flat ones
        float flat_ = smoothstep(0.55, 0.8, n.y + wob * 0.4);
        float green = smoothstep(0.45, 0.6, fbm(world.xz * 0.045));
        own = mix(vec3(0.72, 0.56, 0.52), mix(vec3(0.80, 0.69, 0.60), vec3(0.44, 0.56, 0.32), green), flat_);
        // Rock breaks in beds and blocks, each with its own tone
        float bed = world.y / 6.0 + fbm(world.xz * 0.03) * 3.5, lay = floor(bed);
        float crack = (world.x * 0.7 + world.z) / (7.0 + 9.0 * hash(vec2(lay, 1.0))) + hash(vec2(lay, 5.0)) * 9.0;
        own *= mix(0.74 + 0.40 * hash(vec2(lay, floor(crack))), 1.0, flat_);
        own *= 1.0 - (1.0 - flat_) * 0.25 * max(step(0.93, fract(bed)), step(0.95, fract(crack))) * step(0.4, noise(world.xy * 0.13 + world.z * 0.1));
        // Near, in the dark, rock is four plain values: big slanting slabs, and a few ledges that carry moss
        float close = smoothstep(270.0, 190.0, far) * (1.0 - flat_), run = world.x * 0.55 + world.z;
        float step_ = world.y / 17.0 + run * 0.010 + noise(world.xz * 0.05) * 0.35, level = floor(step_), top = fract(step_);
        float slab = (run + world.y * 0.75) / (15.0 + 13.0 * hash(vec2(level, 2.0))) + hash(vec2(level, 7.0)) * 9.0 + wob * 0.12;
        float plane = 0.66 + 0.24 * floor(hash(vec2(level, floor(slab))) * 4.0);
        own = mix(own, vec3(0.70, 0.60, 0.60) * plane, close);
        float worn = step(0.40, hash(vec2(level * 3.0, floor(slab))));
        vec3 crown = mix(vec3(0.95, 0.80, 0.72), vec3(0.40, 0.62, 0.45), step(0.5, hash(vec2(level, floor(slab) + 40.0))));
        own = mix(own, crown * 1.15, close * worn * step(0.90, top + wob * 0.05));
        own *= 1.0 - 0.35 * close * (1.0 - step(0.07, top + wob * 0.05)) - 0.30 * close * step(0.955, fract(slab));
        along = normalize(mix(vec3(0.0, 1.0, 0.0), vec3(1.0, 0.0, 0.0), flat_) + 0.4 * vec3(wob, 0.0, 0.0));
    } else if (stuff == 5 || stuff == 9 || stuff == 8) { // boards, iron
        own = mix(vec3(0.42, 0.44, 0.56), vec3(0.66, 0.42, 0.44), hash(vec2(seed * 91.0, 3.0)));
        if (stuff == 8) own = vec3(0.28, 0.30, 0.42);
        own *= 1.0 - 0.25 * step(0.75, fract(u / 1.1));
    }
    else if (stuff == 10) { // washing
        own = seed < 0.45 ? vec3(0.95, 0.88, 0.80) : seed < 0.65 ? vec3(0.80, 0.36, 0.34) : seed < 0.85 ? vec3(0.36, 0.58, 0.66) : vec3(0.93, 0.68, 0.36);
        own *= 1.0 - 0.22 * step(0.55, fract(local.x * 2.3 + wob));
    } else if (stuff == 11) { // people
        own = seed > 1.5 ? vec3(0.80, 0.56, 0.46) : seed < 0.3 ? vec3(0.26, 0.24, 0.40) : seed < 0.55 ? vec3(0.62, 0.24, 0.28) : seed < 0.8 ? vec3(0.25, 0.44, 0.50) : vec3(0.72, 0.52, 0.32);
    } else if (stuff == 13) { // canvas in long gores with brass hoops
        float gore = atan(local.z, local.y - sized.y * 0.5) / 6.28318 * 14.0;
        own = mix(vec3(0.93, 0.80, 0.64), vec3(0.70, 0.30, 0.32), step(0.5, fract(gore * 0.5)) * step(0.3, seed));
        own *= 1.0 - 0.30 * step(0.90, fract(gore));
        own = mix(own, vec3(1.0, 0.68, 0.30), step(0.93, fract(local.x / sized.x * 6.0 + 0.5)));
    }
    // The brush leaves plain planes of slightly different value and hue on every surface, longer along the form
    vec2 face = abs(n.y) > 0.6 ? world.xz : vec2(u, local.y);
    if (stuff == 3) face = vec2(world.x + world.z, world.y);
    vec2 dab = face * (stuff == 3 ? vec2(0.055, 0.11) : vec2(0.20, 0.10));
    dab += (vec2(noise(face * 0.8 + what.z), noise(face * 0.8 + 30.0)) - 0.5) * 0.9;
    vec2 cell = floor(dab + what.z * 0.37);
    float tint = hash(cell + 3.0);
    if (stuff != 4 && stuff != 6 && stuff != 11) own *= mix(vec3(0.86, 0.88, 1.00), vec3(1.10, 1.04, 0.95), mix(0.5, floor(tint * 4.0) / 3.0, mix(0.45, 1.0, a)));
    vec3 lit = own * hour(vec3(0.46, 0.66, 0.93), vec3(1.05, 0.86, 0.68), vec3(1.08, 0.99, 0.82));
    vec3 mid = own * hour(vec3(0.20, 0.31, 0.55), vec3(0.83, 0.58, 0.56), vec3(0.80, 0.72, 0.69));
    vec3 dark = own * hour(vec3(0.085, 0.135, 0.285), vec3(0.28, 0.275, 0.43), vec3(0.33, 0.395, 0.56));
    vec3 c = mix(mix(dark, mid, a), lit, b);
    // Where light ends a warm red edge burns, and strokes of the pencil run across the half shade
    float brim = a * (1.0 - a) * 4.0 + b * (1.0 - b) * 1.6;
    c = mix(c, own * hour(vec3(0.16, 0.42, 0.72), vec3(0.98, 0.30, 0.22), vec3(0.92, 0.50, 0.36)), clamp(brim, 0.0, 1.0) * 0.6);
    float half_ = a * (1.0 - b), pencil = step(0.72, fract((face.x + face.y) * 1.15 + wob * 0.8)) * step(0.48, noise(face * 0.35 + what.z));
    c *= 1.0 - 0.26 * half_ * pencil * smoothstep(520.0, 260.0, far);
    // Cool light of the sky from above, warm light thrown back from the lit side of the gorge
    c += (1.0 - a) * own * (up * hour(vec3(0.02, 0.05, 0.11), vec3(0.05, 0.08, 0.13), vec3(0.09, 0.14, 0.19))
        + max(n.x, 0.0) * hour(vec3(0.02, 0.06, 0.13), vec3(0.01, 0.03, 0.08), vec3(0.02, 0.06, 0.11))
        + max(-n.x, 0.0) * hour(vec3(0.015, 0.02, 0.07), vec3(0.10, 0.045, 0.04), vec3(0.11, 0.07, 0.03)));

    if (stuff == 0 && side && what.w < 0.5 && sized.y < 80.0 && sized.x > 3.5 && sized.y > 5.0) { // windows
        float storey = 3.9, high = local.y;
        if (abs(facing.y) < 0.2) {
            bool round_wall = abs(facing.x) > 0.02 && abs(facing.z) > 0.02;
            if (round_wall) { u = atan(local.z, local.x) * sized.x * 0.5; wide = 3.14159 * sized.x; }
            float bay = wide / max(1.0, floor(wide / 3.1));
            vec2 id = vec2(floor(u / bay + 40.0), floor(high / storey)), f = vec2(fract(u / bay + 40.0) - 0.5, fract(high / storey) - 0.5);
            f *= vec2(bay, storey);
            // No two houses have the same windows, and within a house some are shut, bricked up or wide
            float kind = hash(vec2(what.z, 4.0)), odd = hash(id * 1.7 + what.z);
            float half_w = mix(0.42, 0.86, hash(vec2(what.z, 8.0))) * (odd > 0.86 ? 1.35 : 1.0), top_ = mix(0.55, 1.20, hash(vec2(what.z, 6.0)));
            f.x += (odd - 0.5) * 0.16; f.y += (hash(id + 2.0) - 0.5) * 0.16;
            float hole = step(abs(f.x), half_w) * step(-1.15, f.y) * step(f.y + (kind < 0.45 ? 1.2 * f.x * f.x : kind < 0.65 ? 0.9 * abs(f.x) : 0.0), top_);
            hole *= step(0.13, odd);
            float shutter = step(half_w, abs(f.x)) * step(abs(f.x), half_w * 1.75) * step(-1.15, f.y) * step(f.y, top_ - 0.1) * step(0.45, hash(vec2(what.z, 12.0))) * step(0.3, odd);
            float edge = step(abs(f.x), 0.95) * step(-1.5, f.y) * step(f.y, 1.4);
            float away = sized.y - high;
            hole *= step(1.2, away); edge *= step(1.2, away);
            c = mix(c, mix(c * 1.12 + 0.02, c, a), edge);
            vec3 paint = hash(vec2(what.z, 13.0)) < 0.5 ? vec3(0.30, 0.52, 0.54) : vec3(0.66, 0.28, 0.28);
            c = mix(c, paint * mix(0.42, 0.95, max(a * 0.6, b)), shutter * step(1.2, away));
            c = mix(c, mix(dark * 0.55, mid * 0.45, a), hole);
            float bars = step(abs(f.x), 0.055) + step(abs(f.y - 0.1), 0.055);
            if (bars > 0.0) hole *= 0.3;
            float r = hash(id + what.z * 7.3 + (abs(facing.x) > 0.5 ? 50.0 : 0.0));
            if (hole > 0.5 && r < hour(0.46, 0.34 - 0.2 * a, 0.03)) {
                glow = mix(vec3(1.0, 0.52, 0.22), vec3(1.0, 0.84, 0.52), hash(id + 5.0)) * (0.45 + 0.6 * hash(id + 6.0)) * (f.y > top_ - 0.55 * hash(id + 7.0) - 0.1 ? 0.45 : 1.0);
                beat = hash(id * 3.1 + what.z);
            }
            float band = step(0.90, fract(high / (storey * 2.0) + 0.02));
            c *= 1.0 - band * 0.16;
        }
    } else if (stuff == 0 && sized.y == 1.0) { // the winding shaft: courses and slits that follow the turn
        float turned = atan(local.z, local.x) - local.y / 92.0 * 3.4, lobe = abs(cos(1.5 * turned));
        float band = step(0.93, fract(local.y / 6.4));
        c *= 1.0 - 0.14 * band;
        c *= mix(0.62, 1.0, smoothstep(0.15, 0.45, lobe));
        float slit = step(0.990, lobe) * step(0.34, fract(local.y / 6.4)) * step(fract(local.y / 6.4), 0.76) * step(local.y, 80.0);
        c = mix(c, dark * 0.6, slit);
        if (slit > 0.5 && day < 0.8) { glow = vec3(1.0, 0.72, 0.38) * 0.9; beat = hash(vec2(floor(local.y / 6.4), floor(turned))); }
        along = normalize(vec3(-local.z, 13.0, local.x));
    } else if (stuff == 9 && side) { // shacks: crooked lit openings
        vec2 id = floor(vec2(u / 2.7 + 30.0, local.y / 3.0)), f = vec2(fract(u / 2.7 + 30.0), fract(local.y / 3.0));
        float r = hash(id + what.z * 3.7 + facing.x * 11.0);
        if (r < hour(0.44, 0.40, 0.16) && f.x > 0.22 && f.x < 0.74 && f.y > 0.24 && f.y < 0.78) {
            glow = lampColour(clamp(fbm(world.xz * 0.021 + 8.0) * 1.9 - 0.45 + 0.35 * (hash(vec2(what.z, 9.0)) - 0.5), 0.0, 0.99)) * (0.75 + 0.5 * hash(id));
            beat = hash(id + what.z);
        }
    } else if (stuff == 6) { // lamps
        if (seed > 1.5) {
            float core = pow(max(dot(n, normalize(eye - world)), 0.0), 1.5);
            glow = mix(vec3(0.10, 0.50, 0.98), vec3(0.88, 0.98, 1.0), core);
            beat = 9.0;
        } else {
            glow = lampColour(seed * 0.9) * 1.5;
            beat = seed;
        }
        c = glow;
    } else if (stuff == 2 && sized.y == 1.0) { // cords and leaves of the tower
        beat = 8.0 + clamp((world.y - 40.0) / 100.0, 0.0, 0.99); // where on the way up the pulse is
        if (world.y > 126.0 || (local.y < 40.0 && world.y > 125.0)) {
            vec3 in_ = normalize(vec3(world.x - 8.0, 0.0, world.z - 415.0));
            float inner = step(0.0, -dot(n, in_) * sign(dot(n, eye - world)));
            c = mix(c, c * 0.5 + vec3(0.10, 0.40, 0.78), inner * 0.75);
        }
    }

    vec4 p0 = view * vec4(world, 1.0), p1 = view * vec4(world + along, 1.0);
    vec2 way = (p1.xy / p1.w - p0.xy / p0.w) * size;
    oColour = vec4(c, max(a * 0.6, b));
    oForm = vec4(n, distance(world, eye));
    oHand = vec4(normalize(way + 1e-6), what.z + 1.0, what.x);
    if (special > 0.5 && !(stuff == 6 && seed > 1.5)) { // lamps burn electric blue, some magenta
        float l = max(glow.r, max(glow.g, glow.b));
        glow = l * mix(vec3(0.20, 0.62, 1.0), vec3(1.0, 0.20, 0.56), step(0.66, hash(vec2(what.z, 17.0))));
        if (stuff == 6) c = glow;
    }
    if (beat < 8.5 || stuff != 6) glow *= hour(1.0, 0.95, 0.62);
    oGlow = vec4(glow, beat);
}
