#ifndef LIB_ENDSKY
#define LIB_ENDSKY
// The End: a black hole that bends the light of its own disc and of the stars behind it.
// Rays follow the photon equation of a non-rotating hole, a = -3/2 h^2 r / |r|^5, with the
// horizon at r = 1.

#ifdef PHOTO_MODE
const int BH_STEPS = 150;
#elif VL_QUALITY >= 2
const int BH_STEPS = 48;
#else
const int BH_STEPS = 32;
#endif
const float BH_DIST = 25.0;
const vec3 END_BAND_N = vec3(0.4205682, 0.5507440, -0.7209740);

vec4 accretion(vec3 x, vec3 n, vec3 ex, vec3 ey, vec3 v, float tShift0, float tShift1, float fBlend) { // rgb: light, a: opacity
    const float R0 = 2.7, R1 = 9.6;
    float r2 = dot(x, x);
    if (r2 < R0 * R0 || r2 > R1 * R1) return vec4(0.0);
    float invR = inversesqrt(r2), r = r2 * invR, sqrtInvR = sqrt(invR);
    float ph = atan(dot(x, ey), dot(x, ex)) * (1.0 / TAU);
    // rings turn at their own speed; two copies fade into each other so the shear never winds up
    float om = 0.52 * invR * sqrtInvR;
    float rTex = r * 0.060;
    vec2 q0 = vec2(ph + om * tShift0, rTex), q1 = vec2(ph + om * tShift1 + 0.37, rTex + 0.4);
    float a0 = textureLod(noisetex, q0, 0.0).r * 0.55 + textureLod(noisetex, q0 * vec2(3.0, 4.5), 0.0).g * 0.45;
    float a1 = textureLod(noisetex, q1, 0.0).r * 0.55 + textureLod(noisetex, q1 * vec2(3.0, 4.5), 0.0).g * 0.45;
    float n0 = mix(a0, a1, fBlend);
    float rings = 0.55 + 0.45 * sin(r * 7.0 + n0 * 5.0);
    float dens = smoothstep(0.26, 0.72, n0) * (0.55 + 0.45 * rings) * smoothstep(R0, R0 + 0.7, r) * smoothstep(R1, R1 * 0.55, r);
    float heat = pow(R0 * invR, 1.9);
    vec3 c = mix(vec3(0.92, 0.36, 0.13), vec3(1.0, 0.80, 0.60), smoothstep(0.10, 0.75, heat));
    // the side that turns toward us is brighter (0.52 * sqrt(2.7) = 0.85444719)
    vec3 tang = normalize(cross(n, x));
    float beam = 1.0 / (1.0 + 0.8544472 * sqrtInvR * dot(tang, v));
    beam *= beam * beam;
    return vec4(c * (0.10 + 1.25 * heat) * beam, 1.0) * sat(dens * 1.25);
}

vec3 endStars(vec3 d) {
    float bandN = dot(d, END_BAND_N);
    float band = exp2(-sq(bandN * 3.6) * INV_LN2);
    vec3 s = starField(d, 0.045 + 0.05 * band) * 0.20;
    s += starLayer(d, 250.0, 0.05 + 0.30 * band, 4.0, 9.0) * (0.03 + 0.10 * band);
    return s * STARS_BRIGHTNESS;
}

vec3 endSkyFast(vec3 dir, vec3 bh) {
#ifdef BLACK_HOLE
    float ca = dot(dir, bh);
    if (ca < 0.62) return skyClear(dir) + endStars(dir);
    vec3 up = normalize(vec3(0.25, 1.0, 0.15) - bh * dot(vec3(0.25, 1.0, 0.15), bh));
    vec3 n = normalize(up + bh * 0.17);                       // the disc, seen a little from above
    vec3 v = dir, p0 = -bh * BH_DIST, p = p0;
    vec3 h = cross(p, v);
    float h2 = dot(h, h), b = sqrt(h2);
    p += v * max(-dot(p, v) - 14.0, 0.0);                     // space is flat enough until here
    vec3 S = vec3(0.0);
    float T = 1.0;
    bool fell = false;
    if (b < 13.5) {
        vec3 ex = normalize(cross(n, vec3(0.31, 0.2, 0.93))), ey = cross(n, ex);
        float f0 = fract(frameTimeCounter * (1.0 / 26.0)), f1 = fract(f0 + 0.5);
        float tShift0 = (f0 - 0.5) * (26.0 * 0.16), tShift1 = (f1 - 0.5) * (26.0 * 0.16);
        float fBlend = abs(f0 * 2.0 - 1.0);
        float dither = fract(ign(gl_FragCoord.xy) + 0.61803399 * float(frameCounter & 255));
        float s0 = dot(p, n);
        float neg15h2 = -1.5 * h2;
        const float STEP_K = BH_STEPS > 60 ? 0.13 : (BH_STEPS > 40 ? 0.17 : 0.24);
        for (int i = 0; i < BH_STEPS; i++) {
            float r2 = dot(p, p);
            if (r2 < 1.0) { fell = true; break; }
            if (r2 > 169.0 && dot(p, v) > 0.0) break;
            float invR = inversesqrt(r2);
            float r = r2 * invR;
            float dt = max((r - 0.85) * STEP_K, 0.035);
            if (i == 0) dt *= 0.35 + 0.65 * dither;
            float invR2 = invR * invR;
            v += p * (neg15h2 * invR2 * invR2 * invR * dt);
            vec3 q = p + v * dt;
            float s1 = dot(q, n);
            if (s0 * s1 < 0.0 && T > 0.02) {
                vec4 a = accretion(mix(p, q, s0 / (s0 - s1)), n, ex, ey, normalize(v), tShift0, tShift1, fBlend);
                S += a.rgb * T;
                T *= 1.0 - a.a * 0.88;
            }
            p = q;
            s0 = s1;
        }
        // a ray that is still circling after all steps ends up in the hole
        if (!fell && dot(p, p) < 4.0) fell = true;
    }
    vec3 back = vec3(0.0);
    if (!fell) {
        v = normalize(v);
        float wMix = smoothstep(8.5, 13.0, b);
        if (wMix > 0.0) {
            vec3 weak = normalize(dir - normalize(p0 - dir * dot(p0, dir)) * (2.0 / b * smoothstep(19.4, 13.0, b)));
            v = normalize(mix(v, weak, wMix));
        }
        back = skyClear(v) + endStars(v);
        // faint light of the disc on the dust around it
        float an = fastAcos(clamp(ca, -1.0, 1.0));
        back += vec3(1.0, 0.72, 0.52) * (0.020 * exp2(-an * (5.0 * INV_LN2)) + 0.006 * exp2(-an * (1.8 * INV_LN2)));
    }
    return back * T + S * 0.62;
#else
    return skyClear(dir) + endStars(dir);
#endif
}

vec3 endSky(vec3 dir) {
    return endSkyFast(dir, lightDirScene());
}
#endif
