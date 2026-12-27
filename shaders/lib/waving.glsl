#ifndef LIB_WAVING
#define LIB_WAVING

vec3 plantWave(vec3 w, float amount) {
    float t = frameTimeCounter;
    float gust = 0.55 + 0.45 * sin(t * 0.7 + w.x * 0.045 + w.z * 0.06) + rainStrength * 0.8;
    float a = sin(t * 1.9 + w.x * 0.55 + w.z * 0.35 + w.y * 0.2);
    float b = sin(t * 2.7 + w.x * 0.32 - w.z * 0.71 + 1.3);
    float c = sin(t * 4.3 + (w.x + w.z) * 1.9 + w.y * 1.1);
    return vec3(a * 0.62 + c * 0.16 + 0.30, -abs(a) * 0.10, b * 0.62 - c * 0.14) * amount * gust;
}

// `top` is true for vertices on the upper edge of the texture, `sky` the sky light level
vec3 wavingOffset(int m, vec3 world, bool top, float sky) {
#ifdef WAVING_PLANTS
    float k = sat(sky * 1.4 - 0.2);
    if (k <= 0.0) return vec3(0.0);
    if (m == MAT_PLANT)   return top ? plantWave(world, 0.095) * k : vec3(0.0);
    if (m == MAT_CROP)    return top ? plantWave(world, 0.055) * k : vec3(0.0);
    if (m == MAT_PLANT_L) return top ? plantWave(floor(world + 0.01) + vec3(0.5, 0.0, 0.5), 0.060) * k : vec3(0.0);
    if (m == MAT_PLANT_U) return plantWave(floor(world + 0.01) + vec3(0.5, 0.0, 0.5), top ? 0.13 : 0.060) * k;
    if (m == MAT_LEAVES)  return plantWave(world, 0.036) * k;
    if (m == MAT_VINE)    return plantWave(world, 0.026) * k;
#endif
    return vec3(0.0);
}

// Breaks the cube silhouette of leaves and varies the height and lean of grass.
// Vertices that share a corner always move together, so no gaps open up.
vec3 organicOffset(int m, vec3 world, bool top) {
#ifdef ORGANIC_PLANTS
    if (m == MAT_LEAVES) {
        vec3 k = floor(world + 0.5);
        return (hash33(k * 1.17 + 3.1) - 0.5) * vec3(0.50, 0.44, 0.50);
    }
    if (m == MAT_PLANT && top) {
        vec3 b = floor(world - vec3(0.0, 0.4, 0.0));
        vec2 h = hash22(b.xz + b.y * 7.0);
        return vec3((h.x - 0.5) * 0.30, (hash12(b.xz * 1.7 + 5.0) - 0.68) * 0.62, (h.y - 0.5) * 0.30);
    }
#endif
    return vec3(0.0);
}

#endif
