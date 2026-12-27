#ifndef LIB_ENDSKY
#define LIB_ENDSKY
// The End: a black hole that bends the light of its own disc and of the stars behind it.
// Rays follow the photon equation of a non-rotating hole, a = -3/2 h^2 r / |r|^5, with the
// horizon at r = 1.

#ifdef PHOTO_MODE
const int BH_STEPS = 150;
#elif VL_QUALITY >= 2
const int BH_STEPS = 72;
#else
const int BH_STEPS = 46;
#endif
const float BH_DIST = 25.0;

vec4 accretion(vec3 x, vec3 n, vec3 v) {       // rgb: light, a: opacity
    const float R0 = 2.7, R1 = 9.6;
    float r = length(x);
    if (r < R0 || r > R1) return vec4(0.0);
    vec3 ex = normalize(cross(n, vec3(0.31, 0.2, 0.93))), ey = cross(n, ex);
    float ph = atan(dot(x, ey), dot(x, ex)) / TAU;
    // rings turn at their own speed; two copies fade into each other so the shear never winds up
    float om = 0.52 * pow(r, -1.5), T = 26.0;
    float f0 = fract(frameTimeCounter / T), f1 = fract(frameTimeCounter / T + 0.5);
    vec2 q0 = vec2(ph + om * (f0 - 0.5) * T * 0.16, r * 0.060), q1 = vec2(ph + om * (f1 - 0.5) * T * 0.16 + 0.37, r * 0.060 + 0.4);
    float a0 = textureLod(noisetex, q0, 0.0).r * 0.55 + textureLod(noisetex, q0 * vec2(3.0, 4.5), 0.0).g * 0.45;
    float a1 = textureLod(noisetex, q1, 0.0).r * 0.55 + textureLod(noisetex, q1 * vec2(3.0, 4.5), 0.0).g * 0.45;
    float n0 = mix(a0, a1, abs(f0 * 2.0 - 1.0));
    float rings = 0.55 + 0.45 * sin(r * 7.0 + n0 * 5.0);
    float dens = smoothstep(0.26, 0.72, n0) * (0.55 + 0.45 * rings) * smoothstep(R0, R0 + 0.7, r) * smoothstep(R1, R1 * 0.55, r);
    float heat = pow(R0 / r, 1.9);
    vec3 c = mix(vec3(0.92, 0.36, 0.13), vec3(1.0, 0.80, 0.60), smoothstep(0.10, 0.75, heat));
    // the side that turns toward us is brighter
    vec3 tang = normalize(cross(n, x));
    float beam = 1.0 / (1.0 + 0.52 * pow(R0 / r, 0.5) * dot(tang, v));
    beam *= beam * beam;
    return vec4(c * (0.10 + 1.25 * heat) * beam, 1.0) * sat(dens * 1.25);
}

vec3 endStars(vec3 d) {
    float bandN = dot(d, normalize(vec3(0.42, 0.55, -0.72)));
    float band = exp(-sq(bandN * 3.6));
    vec3 s = starField(d, 0.045 + 0.05 * band) * 0.20;
    s += starLayer(d, 250.0, 0.05 + 0.30 * band, 4.0, 9.0) * (0.03 + 0.10 * band);
    return s * STARS_BRIGHTNESS;
}

vec3 endSky(vec3 dir) {
#ifdef BLACK_HOLE
    vec3 bh = lightDirScene();
    float ca = dot(dir, bh);
    if (ca < 0.62) return skyClear(dir) + endStars(dir);
    vec3 up = normalize(vec3(0.25, 1.0, 0.15) - bh * dot(vec3(0.25, 1.0, 0.15), bh));
    vec3 n = normalize(up + bh * 0.17);                       // the disc, seen a little from above
    vec3 v = dir, p = -bh * BH_DIST;
    vec3 h = cross(p, v);
    float h2 = dot(h, h), b = sqrt(h2);
    vec3 weak = normalize(v - normalize(p - v * dot(p, v)) * 2.0 / b * smoothstep(19.4, 13.0, b));   // far from the hole
    p += v * max(-dot(p, v) - 14.0, 0.0);                     // space is flat enough until here
    vec3 S = vec3(0.0);
    float T = 1.0;
    bool fell = false;
    float dither = fract(ign(gl_FragCoord.xy) + 0.61803399 * float(frameCounter & 255));
    if (b < 13.5) {
        for (int i = 0; i < BH_STEPS; i++) {
            float r2 = dot(p, p), r = sqrt(r2);
            if (r < 1.0) { fell = true; break; }
            if (r > 13.0 && dot(p, v) > 0.0) break;
            float dt = max((r - 0.85) * (BH_STEPS > 60 ? 0.13 : 0.19), 0.035);
            if (i == 0) dt *= 0.35 + 0.65 * dither;
            v += p * (-1.5 * h2 / (r2 * r2 * r)) * dt;
            vec3 q = p + v * dt;
            float s0 = dot(p, n), s1 = dot(q, n);
            if (s0 * s1 < 0.0 && T > 0.02) {
                vec4 a = accretion(mix(p, q, s0 / (s0 - s1)), n, normalize(v));
                S += a.rgb * T;
                T *= 1.0 - a.a * 0.88;
            }
            p = q;
        }
        // a ray that is still circling after all steps ends up in the hole
        if (!fell && dot(p, p) < 4.0) fell = true;
    }
    v = normalize(mix(normalize(v), weak, smoothstep(8.5, 13.0, b)));
    vec3 back = fell ? vec3(0.0) : skyClear(v) + endStars(v);
    // faint light of the disc on the dust around it
    float an = acos(clamp(ca, -1.0, 1.0));
    back += vec3(1.0, 0.72, 0.52) * (0.020 * exp(-an * 5.0) + 0.006 * exp(-an * 1.8)) * (fell ? 0.0 : 1.0);
    return back * T + S * 0.62;
#else
    return skyClear(dir) + endStars(dir);
#endif
}
#endif
