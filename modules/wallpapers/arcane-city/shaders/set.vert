// A unit shape, put at the place of its instance
layout(std430, binding = 0) buffer Shape { float corner[]; };
layout(std430, binding = 1) buffer Parts { float part[]; };
uniform mat4 view;
uniform int instanced, first;
out vec3 world, local;
flat out vec3 sized;
flat out vec4 what; // stuff, seed, group
flat out vec3 facing;
out vec3 round_;

void main() {
    int i = gl_VertexID * 6;
    vec3 p = vec3(corner[i], corner[i + 1], corner[i + 2]), n = vec3(corner[i + 3], corner[i + 4], corner[i + 5]);
    if (instanced == 1) {
        int k = (first + gl_InstanceID) * 12;
        vec3 at = vec3(part[k], part[k + 1], part[k + 2]), size = vec3(part[k + 4], part[k + 5], part[k + 6]);
        float c = cos(part[k + 3]), s = sin(part[k + 3]);
        what = vec4(part[k + 7], part[k + 8], part[k + 9], part[k + 11]);
        local = p * size;
        sized = size;
        facing = n;
        n = normalize(n / size);
        p = local;
        p = vec3(p.x * c + p.z * s, p.y, -p.x * s + p.z * c) + at;
        n = vec3(n.x * c + n.z * s, n.y, -n.x * s + n.z * c);
    } else {
        local = p;
        sized = vec3(1.0);
        facing = n;
        what = vec4(3.0, 0.5, 0.0, 0.0);
    }
    round_ = n;
    world = p;
    gl_Position = view * vec4(p, 1.0);
}
