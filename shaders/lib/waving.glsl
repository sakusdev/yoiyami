#ifndef LIB_WAVING
#define LIB_WAVING

// Fronts of wind that travel across the land, 0..1
float windGust(vec2 p) {
    float t = frameTimeCounter, a = dot(p, vec2(0.93, 0.36)), b = dot(p, vec2(-0.36, 0.93));
    float f = 0.5 + 0.5 * sin(a * 0.085 - t * 1.15 + 1.7 * sin(b * 0.045 + t * 0.11)), f2 = 0.5 + 0.5 * sin(a * 0.21 - t * 1.90 + 1.2 * sin(b * 0.09 + 2.0));
    return f * f * f * (0.55 + 0.45 * f2);
}

vec3 plantWave(vec3 w, float amount) {
    float t = frameTimeCounter;
    float g = windGust(w.xz), gust = 0.50 + 0.65 * g + rainStrength * 0.8;
    float a = sin(t * 1.9 + w.x * 0.55 + w.z * 0.35 + w.y * 0.2);
    float b = sin(t * 2.7 + w.x * 0.32 - w.z * 0.71 + 1.3);
    float c = sin(t * 4.3 + (w.x + w.z) * 1.9 + w.y * 1.1);
    return (vec3(a * 0.62 + c * 0.16 + 0.20, -abs(a) * 0.10, b * 0.62 - c * 0.14) * gust + vec3(0.93, -0.22, 0.36) * (1.15 * g + 0.5 * rainStrength)) * amount;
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
