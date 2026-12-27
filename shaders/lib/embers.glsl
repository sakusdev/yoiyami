#ifndef LIB_EMBERS
#define LIB_EMBERS
// Sparks and spores drifting through the Nether. Points in space, one per cell at most.
vec3 embers(vec3 dir, float dist) {
    const float C = 2.9;
    float t0 = frameTimeCounter, angle = 1.2 / (gbufferProjection[1].y * viewSize.y);
    // the fog colour tells the biome: teal in warped forests, pale in soul sand valleys, orange elsewhere
    vec3 f = fogColor / max(maxOf(fogColor), 1e-3);
    float cold = smoothstep(0.02, 0.25, f.b - f.r);
    float pale = (1.0 - cold) * smoothstep(0.55, 0.85, f.b);
    vec3 tint = mix(mix(vec3(1.0, 0.34, 0.07), vec3(0.18, 0.75, 0.70), cold), vec3(0.50, 0.62, 0.72), pale);
    vec3 drift = vec3(sin(t0 * 0.23) * 0.9, mix(t0 * 0.42, t0 * -0.14, max(cold, pale)), cos(t0 * 0.19) * 0.9);
    float density = mix(0.30, 0.44, cold);
    vec3 S = vec3(0.0);
    ivec3 last = ivec3(1 << 20);
    vec3 base = mod(cameraPosition, C * 512.0) - drift;
    for (int i = 0; i < 16; i++) {
        float t = 0.7 + float(i) * (1.0 + float(i) * 0.06);
        if (t > dist) break;
        ivec3 cell = ivec3(floor((base + dir * t) / C));
        if (cell == last) continue;
        last = cell;
        vec3 h = hash33(vec3(cell & 1023) + 1.5);
        if (h.x > density) continue;
        vec3 k = hash33(vec3(cell & 1023) + 47.3);
        vec3 c = (vec3(cell) + 0.22 + 0.56 * k) * C - base;
        c += vec3(sin(t0 * (0.9 + h.y) + h.z * 40.0), sin(t0 * (1.3 + k.x) + k.y * 40.0) * 0.5, cos(t0 * (0.8 + k.z) + h.y * 40.0)) * 0.26;
        float td = dot(c, dir);
        if (td < 0.35 || td > dist) continue;
        float d2 = max(dot(c, c) - td * td, 0.0);
        float size = mix(0.0055, 0.0125, k.x * k.x), s = max(size, td * angle);
        float fl = 0.55 + 0.45 * sin(t0 * (5.0 + 9.0 * h.z) + h.y * 60.0);
        S += exp(-d2 / (s * s)) * (size * size) / (s * s) * mix(fl, 0.35, max(cold, pale)) * smoothstep(22.0, 9.0, td);
    }
    return S.r * tint * 6.5 * EMBERS;
}
#endif
