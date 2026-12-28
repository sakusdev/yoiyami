#ifndef LIB_RIPPLES
#define LIB_RIPPLES
// Height field of the water around the camera, 256 x 256 cells of 1/8 block, fixed to the world grid.
// Two pages are stacked along Y; x = height, y = height one frame earlier.
const int   RIPPLE_SIZE = 256;
const float RIPPLE_CELL = 0.125;
ivec2 rippleOrigin(vec3 cam) { return ivec2(floor(cam.xz / RIPPLE_CELL)) - RIPPLE_SIZE / 2; }
#ifdef RIPPLE_SAMPLING
uniform sampler2D rippleTex;
float rippleAt(vec2 c, float pageOff) {
    c = clamp(c, vec2(0.5), vec2(float(RIPPLE_SIZE) - 0.5));
    return textureLod(rippleTex, vec2(c.x * (1.0 / float(RIPPLE_SIZE)), (c.y + pageOff) * (1.0 / float(RIPPLE_SIZE * 2))), 0.0).r;
}
// xy: slope (z omitted when unused to save a texture fetch)
vec3 ripples(vec3 scene) {
    float d = maxOf(vec3(abs(scene.xz), 0.0));
    if (d > 15.0 || abs(scene.y + relativeEyePosition.y + 1.0) > 3.6) return vec3(0.0);
    float pageOff = float((frameCounter & 1) * RIPPLE_SIZE);
    vec2 c = (scene.xz + cameraPosition.xz) * (1.0 / RIPPLE_CELL) - vec2(rippleOrigin(cameraPosition));
    float x0 = rippleAt(c - vec2(1.0, 0.0), pageOff), x1 = rippleAt(c + vec2(1.0, 0.0), pageOff);
    float y0 = rippleAt(c - vec2(0.0, 1.0), pageOff), y1 = rippleAt(c + vec2(0.0, 1.0), pageOff);
    return vec3(x1 - x0, y1 - y0, 0.0) * (smoothstep(15.0, 11.0, d) * (1.0 / (2.0 * RIPPLE_CELL)));
}
#endif
#endif
