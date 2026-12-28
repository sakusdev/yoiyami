#ifndef LIB_AURORA
#define LIB_AURORA
// Curtains of light 100 km up, seen from below. Needs noisetex and skymap.glsl.

// How strong it is right now. `region` (0..1) eases in while entering a cold biome.
float auroraStrength(float region) {
#if AURORA > 0 && defined WORLD_OVERWORLD
    float up = dot(normalize(sunPosition), normalize(gbufferModelView[1].xyz));
    float night = smoothstep(-0.10, -0.30, up) * (1.0 - rainStrength);
    if (night * region <= 0.0) return 0.0;
    float h = fract(sin(float(worldDay & 1023) * 12.9898 + 4.1) * 43758.5453);     // every night is different
    float swell = 0.72 + 0.28 * sin(frameTimeCounter * 0.041 + h * 20.0);
    return AURORA_BRIGHTNESS * night * region * mix(0.40, 1.0, h) * swell;
#else
    return 0.0;
#endif
}
const vec3 AURORA_LOW = vec3(0.34, 1.00, 0.60), AURORA_HIGH = vec3(0.42, 0.34, 0.58);

vec3 aurora(vec3 dir, float strength, float dither, int steps) {
    if (strength <= 0.0 || dir.y < 0.02) return vec3(0.0);
    float t = frameTimeCounter;
    vec2 base19 = dir.xz * (1.9 / (dir.y + 0.035));
    float t1 = t * 0.0130, t2 = 2.1 - t * 0.0210, t3 = t * 0.0370;
    float tr = t * 0.0016, tf = -t * 0.0042, tp = t * 0.0011;
    vec3 S = vec3(0.0);
    float inv = 1.0 / float(steps);
    for (int i = 0; i < steps; i++) {
        float a = (float(i) + dither) * inv, h = a * a * 0.72;             // 0 at the lower edge
        vec2 p = base19 * (1.0 + h);
        // folded bands that run roughly east to west
        float f = p.y * 0.46 + 0.95 * sin(p.x * 0.33 + t1) + 0.42 * sin(p.x * 0.81 - p.y * 0.37 + t2)
                + 0.17 * sin(p.x * 2.10 + p.y * 0.90 + t3);
        float band = floor(f * 0.4), d = abs(f - (band + 0.5) * 2.5);
        if (d > 0.60) continue;
        // Fetch patchy first: skips ray + fine fetches and exp2 whenever the curtain has a gap
        float patchy = textureLod(noisetex, vec2(p.x * 0.026 + tp, band * 0.31), 0.0).r;
        float pMask = smoothstep(0.37, 0.57, patchy);
        if (pMask <= 0.0) continue;
        // rays: fine stripes along the band, some reach higher than others
        float ray = textureLod(noisetex, vec2(p.x * 0.150 + band * 0.37, band * 0.21 + tr), 0.0).r;
        float reach = mix(0.10, 0.62, smoothstep(0.30, 0.68, ray));
        float body = exp2((-d * mix(13.0, 5.5, h) - h / reach) * INV_LN2) * smoothstep(0.0, 0.035, h + 0.012) * pMask;
        if (body < 1e-4) continue;
        float fine = textureLod(noisetex, vec2(p.x * 0.620 - band * 0.19 + tf, band * 0.43 + 0.3), 0.0).g;
        body *= mix(0.45, 1.25, smoothstep(0.32, 0.66, fine));
        S += mix(AURORA_LOW, AURORA_HIGH, smoothstep(0.16, 0.58, h)) * (body * a);
    }
    float north = mix(0.40, 1.0, smoothstep(0.55, -0.55, dir.z));
    return S * (inv * 9.0 * strength * north) * sq(smoothstep(0.02, 0.24, dir.y));
}
#endif
