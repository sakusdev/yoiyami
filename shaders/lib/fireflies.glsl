#ifndef LIB_FIREFLIES
#define LIB_FIREFLIES
// Summer nights: points of light that wander over grass and water. Needs voxel.glsl and season.glsl.
float fireflyAmount() {
    float up = dot(normalize(sunPosition), normalize(gbufferModelView[1].xyz));
    float a = FIREFLIES * smoothstep(-0.02, -0.16, up) * (1.0 - sat(rainStrength * 3.0)) * smoothstep(0.28, 0.45, temperature);
#if SEASONS != 0
    vec3 w = seasonWeights(1.0);
    a *= sat(1.0 - w.y - w.z - w.x * 0.65);
#endif
    return a * (1.0 - smoothstep(0.96, 1.5, temperature) * 0.85);      // hardly any in deserts
}
// Close above grass, soil or water, and under the open sky
bool fireflyHome(vec3 scene) {
    vec3 v = sceneToVoxel(scene);
    if (!insideVoxel(v)) return false;
    ivec3 c = ivec3(floor(v));
    uint raw = texelFetch(voxelIds, c, 0).r;
    if (raw != 0u && !matIsFoliage(int(raw & 255u))) return false;
    bool ground = false;
    for (int i = 1; i < 4; i++) {
        uint b = texelFetch(voxelIds, c - ivec3(0, i, 0), 0).r;
        int id = int(b & 255u);
        if (b == 0u || (matIsFoliage(id) && id != MAT_LEAVES)) continue;
        ground = id == MAT_SOIL || id == MAT_WATER;
        break;
    }
    if (!ground) return false;
    for (int i = 1; i < 14; i++) if (!voxelSeeThrough(texelFetch(voxelIds, c + ivec3(0, i, 0), 0).r)) return false;
    return true;
}
vec3 firefliesFast(vec3 dir, float dist, float amount, vec3 base, float angle) {
    const float C = 2.3, INV_C = 1.0 / 2.3, size = 0.017, size2 = size * size;
    float t0 = frameTimeCounter;
    float densThresh = 0.66 * amount;
    vec3 S = vec3(0.0);
    ivec3 last = ivec3(1 << 20);
    // they stay close to the ground: rays that leave this layer are done
    float maxDist = min(dist, 23.0);
    float reach = maxDist;
    if (dir.y > 0.0) reach = min(reach, 6.5 / max(dir.y, 1e-3));
    for (int i = 0; i < 12; i++) {
        float t = 0.9 + float(i) * (1.25 + float(i) * 0.055);
        if (t > reach) break;
        ivec3 cell = ivec3(floor((base + dir * t) * INV_C));
        if (cell == last) continue;
        last = cell;
        ivec3 ci = cell & 511;
        if (hash12(vec2(ci.xz) + float(ci.y) * 37.3 + 8.7) > densThresh) continue;
        vec3 h = hash33(vec3(ci) + 8.7);
        // on for a moment, dark for longer
        float on = smoothstep(0.25, 0.80, sin(t0 * (0.85 + 0.75 * h.y) + h.z * 40.0));
        if (on <= 0.0) continue;
        vec3 c = (vec3(cell) + 0.25 + 0.50 * h.zyx) * C - base;
        // Exact bounding reject before hash33(k), 6 trig ops, 2 exps, and 18 voxelIds fetches (|drift| <= 0.62)
        float td0 = dot(c, dir);
        if (td0 < 0.05 || td0 > maxDist + 0.63) continue;
        float sMax = max(size, (td0 + 0.63) * angle);
        float maxR = 0.63 + 18.0 * sMax;
        if (dot(c, c) - td0 * td0 > maxR * maxR) continue;
        vec3 k = hash33(vec3(ci) + 61.9);
        c += vec3(sin(t0 * (0.35 + 0.3 * h.y) + h.z * 40.0) + 0.4 * sin(t0 * 1.1 + k.x * 30.0), sin(t0 * (0.45 + 0.3 * k.z) + k.x * 40.0) * 0.55, cos(t0 * (0.31 + 0.3 * k.y) + h.y * 40.0) + 0.4 * cos(t0 * 0.9 + k.z * 30.0)) * 0.30;
        float td = dot(c, dir);
        if (td < 0.7 || td > maxDist) continue;
        float d2 = max(dot(c, c) - td * td, 0.0);
        float s = max(size, td * angle);
        float s2 = s * s;
        if (d2 > 310.0 * s2) continue;
        float invS2 = 1.0 / s2;
        float core = exp2(-d2 * invS2 * INV_LN2) * (size2 * invS2);
        float halo = exp2(-d2 * (invS2 * (INV_LN2 / 60.0))) * (size2 * invS2 * 0.015);
        if (core + halo < 1e-4 || !fireflyHome(c)) continue;
        S += mix(vec3(0.74, 1.00, 0.20), vec3(1.00, 0.86, 0.24), k.z * k.z) * ((core + halo) * on * smoothstep(23.0, 12.0, td));
    }
    return S * 9.0;
}
vec3 fireflies(vec3 dir, float dist, float amount) {
    const float C = 2.3;
    float angle = 1.15 / (gbufferProjection[1].y * viewSize.y);
    return firefliesFast(dir, dist, amount, mod(cameraPosition, C * 512.0), angle);
}
#endif
