#ifndef LIB_WATER
#define LIB_WATER

const vec3 WATER_ABSORB  = vec3(0.275, 0.122, 0.128);
const vec3 WATER_SCATTER = vec3(0.0078, 0.0094, 0.0090);

vec3 waterExtinction() { return (WATER_ABSORB + WATER_SCATTER) / WATER_CLARITY; }
// The same water for an eye that is in it: it has adapted, and sees far
const vec3 DIVE_EXT = vec3(0.115, 0.052, 0.042);
const vec3 DIVE_SCATTER = vec3(0.0150, 0.0190, 0.0185);
vec3 diveExtinction() { return DIVE_EXT / WATER_CLARITY; }
// Skylight left at a light level: the game takes one level per block of water, real water takes far less
vec3 diveLight(float l) { return exp(-diveExtinction() * (1.0 - l) * 13.0) * smoothstep(0.0, 0.10, l); }

// Precomputed octave parameters: (dir.x, dir.y, freq, speed = sqrt(9*freq)*0.52)
const vec4 WAVE_PARAMS[14] = vec4[14](
    vec4( 0.9847265,  0.1741081,  0.5800000, 1.1880606),
    vec4( 0.3984808,  0.9171767,  0.7888000, 1.3855048),
    vec4( 0.8655025,  0.5009047,  1.0727680, 1.6157624),
    vec4( 0.9727750, -0.2317518,  1.4589645, 1.8842866),
    vec4( 0.5187818,  0.8549067,  1.9841917, 2.1974369),
    vec4( 0.9834128,  0.1813813,  2.6985007, 2.5626298),
    vec4(-0.1061848,  0.9943464,  3.6699610, 2.9885142),
    vec4( 0.7318638,  0.6814510,  4.9911469, 3.4851765),
    vec4( 0.9553589, -0.2954477,  6.7879598, 4.0643793),
    vec4( 0.1024369,  0.9947395,  9.2316253, 4.7398400),
    vec4( 0.9447210,  0.3278753, 12.5550104, 5.5275558),
    vec4( 0.6039878, -0.7969936, 17.0748142, 6.4461824),
    vec4( 0.4364789,  0.8997145, 23.2217473, 7.5174759),
    vec4( 0.9755255, -0.2198865, 31.5815763, 8.7668081)
);
const float WAVE_AMP[14] = float[14](
    1.0000000, 0.7150000, 0.5112250, 0.3655259, 0.2613510, 0.1868660, 0.1336092,
    0.0955306, 0.0683043, 0.0488376, 0.0349189, 0.0249670, 0.0178514, 0.0127638
);
const float WAVE_INV_TOT[14] = float[14](
    0.1500000, 0.0874636, 0.0673786, 0.0578759, 0.0525744, 0.0493426, 0.0472653,
    0.0458841, 0.0449450, 0.0442968, 0.0438447, 0.0435270, 0.0433027, 0.0431437
);
// amp * freq * sinc(freq * 0.16) for analytical caustics matching the original filter bandwidth
const float WAVE_CAUSTIC_AF[8] = float[8](
    0.5791679, 0.5624969, 0.5457372, 0.5284587, 0.5099043, 0.4887439, 0.4626402, 0.4277694
);

// Sum of sharpened directional waves. Each octave is displaced by the slope of
// the ones before it, which gathers detail on the crests.
// Returns height in x and slope in yz.
vec3 waterWavesFiltered(vec2 p, int octaves, vec2 along, float fpLong, float fpWide) {
    float t = frameTimeCounter * 0.85;
    vec2 q = p, slope = vec2(0.0);
    vec2 alongLong = along * fpLong;
    float h = 0.0;
    for (int i = 0; i < octaves; i++) {
        vec4 wp = WAVE_PARAMS[i];
        float amp = WAVE_AMP[i];
        float ph = dot(q, wp.xy) * wp.z + t * wp.w + float(i) * 1.7;
        float s = sin(ph), c = cos(ph);
        float w = exp2((s - 1.0) * (1.6 * INV_LN2));
        float dw = 1.6 * c * w;
        float fp = wp.z * (abs(dot(wp.xy, alongLong)) + fpWide);
        float dwa = dw * amp / (1.0 + fp * fp * 0.55);
        h += w * amp;
        slope += wp.xy * (dwa * wp.z);
        q -= wp.xy * (dwa * 0.32);
    }
    // slow gusts change the wave height across a lake
    float gust = textureLod(noisetex, p * (1.0 / 210.0) + t * 0.0045, 0.0).r;
    float k = mix(0.30, 1.55, smoothstep(0.25, 0.75, gust)) * (1.0 + rainStrength * 0.6) * WATER_WAVE_HEIGHT;
    return vec3(h, slope) * (k * WAVE_INV_TOT[clamp(octaves, 1, 14) - 1]);
}

vec3 waterWaves(vec2 p, int octaves) {
    float t = frameTimeCounter * 0.85;
    vec2 q = p, slope = vec2(0.0);
    float h = 0.0;
    for (int i = 0; i < octaves; i++) {
        vec4 wp = WAVE_PARAMS[i];
        float amp = WAVE_AMP[i];
        float ph = dot(q, wp.xy) * wp.z + t * wp.w + float(i) * 1.7;
        float s = sin(ph), c = cos(ph);
        float w = exp2((s - 1.0) * (1.6 * INV_LN2));
        float dwa = 1.6 * c * w * amp;
        h += w * amp;
        slope += wp.xy * (dwa * wp.z);
        q -= wp.xy * (dwa * 0.32);
    }
    float gust = textureLod(noisetex, p * (1.0 / 210.0) + t * 0.0045, 0.0).r;
    float k = mix(0.30, 1.55, smoothstep(0.25, 0.75, gust)) * (1.0 + rainStrength * 0.6) * WATER_WAVE_HEIGHT;
    return vec3(h, slope) * (k * WAVE_INV_TOT[clamp(octaves, 1, 14) - 1]);
}

// v: from the surface to the eye, px: size of a pixel at a distance of 1
vec3 waterNormal(vec2 p, float dist, vec3 v, float px) {
    int oct = dist < 24.0 ? 14 : (dist < 80.0 ? 10 : 7);
    float wide = dist * px;
    vec3 w = waterWavesFiltered(p, oct, normalize(v.xz + 1e-5), wide / max(abs(v.y), 0.02), wide);
    vec2 s = w.yz * 1.35 / (1.0 + dist * 0.006);
    return normalize(vec3(-s.x, 1.0, -s.y));
}

// Rain rings on wet surfaces and water
vec2 rainRipples(vec2 p) {
    vec2 g = vec2(0.0);
    for (int k = 0; k < 2; k++) {
        vec2 q = p * (k == 0 ? 1.6 : 2.3) + float(k) * 7.3;
        vec2 id = floor(q), f = fract(q) - 0.5;
        float r = hash12(id + float(k) * 31.0);
        float ft = frameTimeCounter * 1.15 + r;
        float t = fract(ft);
        vec2 c = (hash22(id + floor(ft) * 3.7) - 0.5) * 0.45;
        vec2 d = f - c;
        float l = length(d);
        float dr = l - t * 0.5;
        float ring = sin(dr * 42.0) * exp2(-sq(dr * 16.0) * INV_LN2) * (1.0 - t);
        g += d / max(l, 1e-3) * ring;
    }
    return g;
}

// Light focusing from the analytical curvature (2x2 Hessian) of the wave field
// (1 pass x 8 octaves instead of 4 finite-difference passes x 8 octaves)
float waterCaustics(vec3 world, vec3 L, float depth) {
#ifdef WATER_CAUSTICS
    vec2 p = world.xz + L.xz / max(L.y, 0.25) * depth;
    float f = clamp(depth * 0.55, 0.25, 2.6);
    float t = frameTimeCounter * 0.85;
    vec2 q = p;
    vec2 j0 = vec2(1.0, 0.0), j1 = vec2(0.0, 1.0); // columns of dq/dp
    vec2 dx = vec2(0.0), dy = vec2(0.0);
    for (int i = 0; i < 8; i++) {
        vec4 wp = WAVE_PARAMS[i];
        float amp = WAVE_AMP[i];
        float ph = dot(q, wp.xy) * wp.z + t * wp.w + float(i) * 1.7;
        float s = sin(ph), c = cos(ph);
        float w = exp2((s - 1.0) * (1.6 * INV_LN2));
        float dw = 1.6 * c * w;
        float d2w = 1.6 * w * (1.6 * c * c - s);
        vec2 dph = vec2(dot(j0, wp.xy), dot(j1, wp.xy)) * wp.z;
        float af = d2w * WAVE_CAUSTIC_AF[i];
        dx += wp.xy * (af * dph.x);
        dy += wp.xy * (af * dph.y);
        q  -= wp.xy * (dw * amp * 0.32);
        float aw2 = d2w * amp * 0.32;
        j0 -= wp.xy * (aw2 * dph.x);
        j1 -= wp.xy * (aw2 * dph.y);
    }
    float gust = textureLod(noisetex, p * (1.0 / 210.0) + t * 0.0045, 0.0).r;
    float scale = mix(0.30, 1.55, smoothstep(0.25, 0.75, gust)) * (1.0 + rainStrength * 0.6) * WATER_WAVE_HEIGHT * WAVE_INV_TOT[7] * f;
    dx *= scale;
    dy *= scale;
    float j = (1.0 + dx.x) * (1.0 + dy.y) - dx.y * dy.x;
    float k = 1.0 / max(abs(j), 0.16);
    return mix(1.0, clamp(k, 0.0, 6.0) * 0.82, sat(depth * 0.9));
#else
    return 1.0;
#endif
}

#endif
