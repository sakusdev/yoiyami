#ifndef LIB_BLOOMTILES
#define LIB_BLOOMTILES
// xy: offset, z: scale, in uv of the half resolution buffer
vec3 bloomTile(int i) {
    if (i == 0) return vec3(0.02, 0.02, 0.5);
    if (i == 1) return vec3(0.56, 0.02, 0.25);
    if (i == 2) return vec3(0.56, 0.32, 0.125);
    if (i == 3) return vec3(0.73, 0.32, 0.0625);
    if (i == 4) return vec3(0.84, 0.32, 0.03125);
    return vec3(0.92, 0.32, 0.015625);
}
#endif
