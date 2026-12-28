#ifndef LIB_EMBERS
#define LIB_EMBERS
// Sparks and spores drifting through the Nether. Points in space, one per cell at most.
vec3 embersFast(vec3 dir, float dist, vec3 tint, vec3 base, vec3 params) {
    // params: x = coldOrPale, y = density, z = angle
    const float C = 2.9, INV_C = 1.0 / 2.9;
    float t0 = frameTimeCounter;
    float coldOrPale = params.x, density = params.y, angle = params.z;
    float S = 0.0;
    ivec3 last = ivec3(1 << 20);
    float maxDist = min(dist, 20.0);
    float stopT = min(dist, 24.0);
    for (int i = 0; i < 10; i++) {
        float t = 0.7 + float(i) * (1.65 + float(i) * 0.12);
        if (t > stopT) break;
        ivec3 cell = ivec3(floor((base + dir * t) * INV_C));
        if (cell == last) continue;
        last = cell;
        vec3 h = hash33(vec3(cell & 1023) + 1.5);
        if (h.x > density) continue;
        vec3 k = hash33(vec3(cell & 1023) + 47.3);
        vec3 c = (vec3(cell) + 0.22 + 0.56 * k) * C - base;
        // Exact bounding reject before sin/cos drift (|drift| <= 0.39)
        float td0 = dot(c, dir);
        if (td0 < -0.05 || td0 > maxDist + 0.40) continue;
        float maxR = 0.40 + 3.8 * max(0.0125, (max(td0, 0.0) + 0.40) * angle);
        if (dot(c, c) - td0 * td0 > maxR * maxR) continue;
        c += vec3(sin(t0 * (0.9 + h.y) + h.z * 40.0), sin(t0 * (1.3 + k.x) + k.y * 40.0) * 0.5, cos(t0 * (0.8 + k.z) + h.y * 40.0)) * 0.26;
        float td = dot(c, dir);
        if (td < 0.35 || td > maxDist) continue;
        float d2 = max(dot(c, c) - td * td, 0.0);
        float size = mix(0.0055, 0.0125, k.x * k.x), s = max(size, td * angle);
        float s2 = s * s;
        if (d2 > 14.0 * s2) continue;
        float fl = 0.55 + 0.45 * sin(t0 * (5.0 + 9.0 * h.z) + h.y * 60.0);
        S += exp2(-d2 / s2 * INV_LN2) * (size * size / s2) * mix(fl, 0.35, coldOrPale) * smoothstep(22.0, 9.0, td);
    }
    return S * tint * 6.5 * EMBERS;
}

vec3 embers(vec3 dir, float dist) {
    const float C = 2.9;
    float t0 = frameTimeCounter, angle = 1.2 / (gbufferProjection[1].y * viewSize.y);
    // the fog colour tells the biome: teal in warped forests, pale in soul sand valleys, orange elsewhere
    vec3 f = fogColor / max(maxOf(fogColor), 1e-3);
    float cold = smoothstep(0.02, 0.25, f.b - f.r);
    float pale = (1.0 - cold) * smoothstep(0.55, 0.85, f.b);
    vec3 tint = mix(mix(vec3(1.0, 0.34, 0.07), vec3(0.18, 0.75, 0.70), cold), vec3(0.50, 0.62, 0.72), pale);
    vec3 drift = vec3(sin(t0 * 0.23) * 0.9, mix(t0 * 0.42, t0 * -0.14, max(cold, pale)), cos(t0 * 0.19) * 0.9);
    vec3 base = mod(cameraPosition, C * 512.0) - drift;
    return embersFast(dir, dist, tint, base, vec3(max(cold, pale), mix(0.30, 0.44, cold), angle));
}
#endif
