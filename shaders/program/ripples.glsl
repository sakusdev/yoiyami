// One step of the wave equation per frame for the water around the camera.
#include "/lib/settings.glsl"
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
const ivec3 workGroups = ivec3(32, 32, 1);

#if defined VOXEL_LIGHT && defined WATER_RIPPLES
#include "/lib/uniforms.glsl"
#include "/lib/common.glsl"
#include "/lib/voxel.glsl"
#include "/lib/ripples.glsl"
layout(rg16f) uniform image2D rippleImg;
// as images, not samplers: see shadowcomp.glsl
layout(r32ui) uniform readonly uimage2D rippleTouch;
layout(r32ui) uniform readonly uimage3D voxelMap;

int pageR = (1 - (frameCounter & 1)) * RIPPLE_SIZE, pageW = (frameCounter & 1) * RIPPLE_SIZE;
vec2 prevAt(ivec2 p) {
    if (any(greaterThanEqual(uvec2(p), uvec2(RIPPLE_SIZE)))) return vec2(0.0);
    vec2 v = imageLoad(rippleImg, ivec2(p.x, p.y + pageR)).rg;
    return v.x == v.x && v.y == v.y ? v : vec2(0.0);
}
float prevHeightAt(ivec2 p) {
    if (any(greaterThanEqual(uvec2(p), uvec2(RIPPLE_SIZE)))) return 0.0;
    float v = imageLoad(rippleImg, ivec2(p.x, p.y + pageR)).r;
    return v == v ? v : 0.0;
}
bool waterAt(vec3 scene) {
    vec3 v = sceneToVoxel(scene);
    return insideVoxel(v) && (imageLoad(voxelMap, ivec3(floor(v))).r & 255u) == 1u;
}

void main() {
    ivec2 c = ivec2(gl_GlobalInvocationID.xy);
    ivec2 org = rippleOrigin(cameraPosition);
    ivec2 p = c + org - rippleOrigin(previousCameraPosition);
    vec2 h = prevAt(p);
    float n = prevHeightAt(p + ivec2(1, 0)) + prevHeightAt(p - ivec2(1, 0)) + prevHeightAt(p + ivec2(0, 1)) + prevHeightAt(p - ivec2(0, 1));
    float dg = prevHeightAt(p + ivec2(1, 1)) + prevHeightAt(p - ivec2(1, 1)) + prevHeightAt(p + ivec2(1, -1)) + prevHeightAt(p + ivec2(-1, 1));
    float lap = n * 0.2 + dg * 0.05 - h.x;
    float dt = clamp(frameTime, 0.001, 0.05);
    float c2 = min(sq(2.6 * dt / RIPPLE_CELL) * 3.3, 1.7);
    float v = h.x + (h.x - h.y) * exp(-dt * 0.8) + c2 * lap;
    v *= exp(-dt * 0.35);

    // whatever stands in the surface pushes it down
    if (imageLoad(rippleTouch, c).r != 0u) v = mix(v, -0.20, 0.55);
    // the player, even where the shadow pass leaves the player out
    vec3 eye = -relativeEyePosition;
    vec2 cell = (vec2(c + org) + 0.5) * RIPPLE_CELL - cameraPosition.xz - eye.xz;
    if (dot(cell, cell) < 0.10) {
        float sp = length((cameraPosition - previousCameraPosition).xz) / dt;
        if (sp > 0.25 && sp < 30.0 && !waterAt(eye + vec3(0.0, 0.35, 0.0)) && (waterAt(eye - vec3(0.0, 1.45, 0.0)) || waterAt(eye - vec3(0.0, 0.6, 0.0))))
            v = mix(v, -0.15 * sat(sp * 0.35), 0.45);
    }
    // absorb at the rim
    ivec2 e = min(c, RIPPLE_SIZE - 1 - c);
    v *= 1.0 - 0.18 * sq(1.0 - sat(float(min(e.x, e.y)) / 14.0));
    imageStore(rippleImg, ivec2(c.x, c.y + pageW), vec4(clamp(v, -0.4, 0.4), h.x, 0.0, 0.0));
}
#else
void main() {}
#endif
