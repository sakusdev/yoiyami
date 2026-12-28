#ifndef LIB_SEASON
#define LIB_SEASON
// Seasons follow the days of the world: summer first, then autumn, winter and spring.
// x: spring, y: autumn, z: winter. What is left is summer, the colours of the resource pack.
vec3 seasonWeights(float cool) {
#if SEASONS == 0 || SEASONS == 3
    return vec3(0.0);
#elif SEASONS == 2
    return vec3(cool, 0.0, 0.0);
#elif SEASONS == 4
    return vec3(0.0, cool, 0.0);
#elif SEASONS == 5
    return vec3(0.0, 0.0, cool);
#else
    float p = mod((float(worldDay) + float(worldTime) / 24000.0) / float(SEASON_LENGTH), 4.0);
    float a = smoothstep(0.75, 1.15, p), w = smoothstep(1.75, 2.15, p), s = smoothstep(2.75, 3.10, p), e = smoothstep(3.75, 4.0, p);
    return vec3(s - e, a - w, w - s) * cool;
#endif
}
// Hot regions keep their colours all year
float seasonCool(float temp) { return 1.0 - smoothstep(0.82, 0.93, temp); }

// Turns the colour of leaves and grass. Only what the game tints by region changes,
// so blossoms, spruce and coloured blocks stay as they are.
// `tint` is the vertex colour, n1 and n2 are noise values (whole trees, single branches).
vec3 seasonTint(vec3 lin, vec3 tint, vec3 w, bool leaves, float n1, float n2) {
#if SEASONS != 0 && SEASONS != 3
    float k = smoothstep(0.03, 0.16, min(tint.r, tint.g) - tint.b);
    if (k <= 0.0 || w.x + w.y + w.z <= 0.0) return lin;
    float l = luma(lin);
    vec3 base = lin;
    if (leaves) {
        if (w.z > 0.0) {
            vec3 wi = l * vec3(1.52, 1.14, 0.80) * (0.86 + 0.28 * n2);
            lin = mix(lin, wi, w.z * 0.88 * k);
        }
        if (w.y >= 1e-4) {
            float v = n1 * 0.72 + n2 * 0.28;
            // each tree turns to its own shade, and not all at the same time
            vec3 hue = mix(vec3(1.42, 1.34, 0.42), vec3(2.62, 1.50, 0.30), smoothstep(0.42, 0.50, v));
            hue = mix(hue, vec3(2.70, 0.98, 0.30), smoothstep(0.59, 0.68, v));
            vec3 au = mix(base, l * hue, sat(w.y * 1.8 - 0.8 + v) * 0.92);
            lin = mix(lin, au, k);
        }
        if (w.x > 0.0) lin = mix(lin, base * vec3(1.14, 1.12, 0.78), w.x * k);
    } else {
        float v = (w.y >= 1e-4 || w.z > 0.0) ? smoothstep(0.35, 0.65, n1 * 0.6 + n2 * 0.4) : 0.0;
        if (w.z > 0.0) {
            vec3 wi = l * mix(vec3(1.22, 1.00, 0.66), vec3(1.34, 0.98, 0.58), v) * 0.94;
            lin = mix(lin, wi, w.z * 0.82 * k);
        }
        if (w.y >= 1e-4) {
            vec3 au = mix(base, l * vec3(1.58, 1.08, 0.42), w.y * mix(0.50, 0.92, v));
            lin = mix(lin, au, k);
        }
        if (w.x > 0.0) lin = mix(lin, base * vec3(0.98, 1.09, 0.84), w.x * k);
    }
#endif
    return lin;
}
#endif
