in vec2 at;
flat in vec4 paint;
flat in vec3 self;
uniform sampler2D handT, formT;
uniform int free_;
uniform float strong;
out vec4 colour;
void main() {
    float len = paint.w, x = at.x / len; // -1..1 along
    float hair = noise(vec2(at.y * 7.0 + self.z * 40.0, at.x * 0.35 + self.z));
    float edge = 1.0 - smoothstep(0.66, 1.0, abs(at.y) + (hair - 0.5) * 0.45);
    float end = 1.0 - smoothstep(0.62, 0.98, abs(x) + (hair - 0.5) * 0.55); // it runs dry in single hairs
    float a = edge * end;
    if (free_ == 0) { // the paint stays on its own thing, now and then a hair over it
        vec4 hand = texelFetch(handT, ivec2(gl_FragCoord.xy), 0);
        float far = texelFetch(formT, ivec2(gl_FragCoord.xy), 0).w;
        if (hand.z < 0.5) discard;
        if (abs(hand.z - self.x) > 0.5 && abs(far - self.y) > 1.5) discard;
        if (abs(far - self.y) > 26.0) discard;
    }
    a *= strong * (0.82 + 0.18 * hair);
    if (a < 0.02) discard;
    colour = vec4(paint.rgb * (0.965 + 0.07 * hair), a);
}
