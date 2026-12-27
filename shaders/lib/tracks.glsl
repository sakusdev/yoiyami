#ifndef LIB_TRACKS
#define LIB_TRACKS
// Footprints: 512 x 512 cells of 1/16 block that wrap around the camera. A cell remembers when it
// was last stepped on, at which height and in which tile of the world, so nothing has to be cleared.
const int   TRACK_SIZE = 512;
const float TRACK_CELLS = 16.0;          // per block
uint trackKey(ivec2 c, float y) {
    ivec2 t = (c >> 9) & 31;
    return (uint(int(floor(y - 0.06)) & 255) << 10) | (uint(t.x) << 5) | uint(t.y);
}
uint trackTime() { return uint(mod(frameTimeCounter, 3600.0) * 2.0); }        // half seconds, 0..7199

#ifdef TRACK_SAMPLING
uniform usampler2D trackMarks;
float trackAt(ivec2 c, float y, float now) {
    uint v = texelFetch(trackMarks, c & (TRACK_SIZE - 1), 0).r;
    if ((v >> 31) == 0u || (v & 262143u) != trackKey(c, y)) return 0.0;
    float age = mod(now - float((v >> 18) & 8191u) + 7200.0, 7200.0) * 0.5;
    return 1.0 - smoothstep(70.0, 210.0, age * (1.0 + 2.0 * rainStrength));       // falling snow fills them sooner
}
// xy: slope of the depth, per block. z: depth, 0..1
vec3 trackShape(vec3 world) {
    // uneven edges: the grid of cells must not show
    vec2 q = world.xz;
    vec2 wob = vec2(sin(q.y * 11.3 + q.x * 4.1) * 0.60 + sin(q.y * 27.0 - q.x * 9.0) * 0.26, sin(q.x * 12.1 - q.y * 3.7) * 0.60 + sin(q.x * 25.0 + q.y * 11.0) * 0.26);
    vec2 p = world.xz * TRACK_CELLS + wob, f = fract(p);
    ivec2 c = ivec2(floor(p));
    float now = float(trackTime());
    vec3 wx = vec3(0.5 * sq(1.0 - f.x), 0.5 + f.x - f.x * f.x, 0.5 * f.x * f.x), wy = vec3(0.5 * sq(1.0 - f.y), 0.5 + f.y - f.y * f.y, 0.5 * f.y * f.y);
    vec3 dx = vec3(f.x - 1.0, 1.0 - 2.0 * f.x, f.x), dy = vec3(f.y - 1.0, 1.0 - 2.0 * f.y, f.y);
    float v[9];
    float any1 = 0.0;
    for (int i = 0; i < 9; i++) { v[i] = trackAt(c + ivec2(i % 3, i / 3) - 1, world.y, now); any1 += v[i]; }
    if (any1 <= 0.0) return vec3(0.0);
    // close single gaps inside a print
    if (v[4] <= 0.0) v[4] = min(min(v[1], v[7]), min(v[3], v[5]));
    if (v[1] <= 0.0) v[1] = min(v[4], min(v[0], v[2]));
    if (v[7] <= 0.0) v[7] = min(v[4], min(v[6], v[8]));
    if (v[3] <= 0.0) v[3] = min(v[4], min(v[0], v[6]));
    if (v[5] <= 0.0) v[5] = min(v[4], min(v[2], v[8]));
    v[0] = max(v[0], min(v[1], v[3]));
    v[2] = max(v[2], min(v[1], v[5]));
    v[6] = max(v[6], min(v[7], v[3]));
    v[8] = max(v[8], min(v[7], v[5]));
    vec3 r = vec3(0.0);
    for (int i = 0; i < 9; i++) r += v[i] * vec3(dx[i % 3] * wy[i / 3], wx[i % 3] * dy[i / 3], wx[i % 3] * wy[i / 3]);
    float k = sat((r.z - 0.30) / 0.70);
    return vec3(r.xy * TRACK_CELLS * 6.0 * k * (1.0 - k) / 0.70, k * k * (3.0 - 2.0 * k));
}
#endif
#endif
