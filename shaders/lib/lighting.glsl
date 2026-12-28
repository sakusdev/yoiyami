#ifndef LIB_LIGHTING
#define LIB_LIGHTING

vec3 fresnelSchlick(float vh, vec3 f0) { return f0 + (1.0 - f0) * pow5(1.0 - vh); }
float fresnelRough(float nv, float f0, float smoothness) { return f0 + (max(smoothness, f0) - f0) * pow5(1.0 - nv); }

// GGX lobe with height-correlated visibility, multiplied by N.L (reuses precomputed nh, nl, nv)
float specGGXFast(float nh, float nl, float nv, float a) {
    nv = max(nv, 1e-3);
    float a2 = max(a * a, 2e-5);
    float d = nh * nh * (a2 - 1.0) + 1.0;
    float D = a2 / (PI * d * d);
    float vis = 0.5 / max(nl * sqrt(nv * nv * (1.0 - a2) + a2) + nv * sqrt(nl * nl * (1.0 - a2) + a2), 1e-4);
    return D * vis * nl;
}
float specGGX(vec3 N, vec3 V, vec3 L, float a) {
    vec3 H = normalize(V + L);
    return specGGXFast(sat(dot(N, H)), sat(dot(N, L)), dot(N, V), a);
}

float diffuseBurley(float nl, float nv, float lh, float rough) {
    float f90 = 0.5 + 2.0 * lh * lh * rough;
    return (1.0 + (f90 - 1.0) * pow5(1.0 - nl)) * (1.0 + (f90 - 1.0) * pow5(1.0 - nv));
}

// Vanilla light level (0..1) to linear irradiance
float blockLightCurve(float l) {
    float d = 1.0 - l;
    float inv = 1.0 / (1.0 + 14.0 * d * d * 3.2) - 1.0 / (1.0 + 14.0 * 3.2);
    return max(inv, 0.0) * sat(l * 16.0) + sq(sq(l)) * 0.10;
}
// Guess of direct light from the sky light level, for places without a shadow map.
// The End has no sky light at all, so everything counts as open there.
float openSky(float l, float a, float b) {
#ifdef WORLD_END
    return 1.0;
#else
    return smoothstep(a, b, l);
#endif
}
float skyLightCurve(float l) { return l * l * (0.35 + 0.65 * l * l); }

const vec3 NIGHT_VISION = vec3(0.50, 0.62, 0.58) * 0.85;     // what the potion adds to the ambient light
const vec3 BLOCKLIGHT_TINT = vec3(1.00, 0.50, 0.20);
const float BLOCKLIGHT_POWER = 3.60;

#endif
