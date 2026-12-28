#ifndef LIB_ATMOSPHERE
#define LIB_ATMOSPHERE
// Single scattering through Rayleigh + Mie + ozone, with a cheap isotropic
// term standing in for multiple scattering.

const float ATM_R   = 6371000.0;
const float ATM_TOP = 6461000.0;
const vec3  ATM_RAY = vec3(5.802, 13.558, 33.100) * 1e-6;
const vec3  ATM_MIE = vec3(7.5e-6);
const vec3  ATM_MIE_EXT = vec3(8.6e-6);
const vec3  ATM_OZO = vec3(0.650, 1.881, 0.085) * 1e-6;

const vec3 SUN_ILLUMINANCE  = vec3(1.000, 0.970, 0.930) * 10.0;
const vec3 MOON_ILLUMINANCE = vec3(0.580, 0.790, 1.080) * 0.190;

vec3 atmDensity(float h) {
    h = max(h, 0.0);
    return vec3(exp2(h * (-INV_LN2 / 8000.0)), exp2(h * (-INV_LN2 / 1300.0)), max(0.0, 1.0 - abs(h - 25000.0) * (1.0 / 15000.0)));
}

// distance to a sphere of radius r from inside / outside (x: near, y: far); -1 when missed
vec2 atmSphereLo(vec3 o, float lo, vec3 d, float r) {
    float b = dot(o, d);
    float c = (lo - r) * (lo + r);
    float h = b * b - c;
    if (h < 0.0) return vec2(-1.0);
    h = sqrt(h);
    return vec2(-b - h, -b + h);
}
vec2 atmSphere(vec3 o, vec3 d, float r) { return atmSphereLo(o, length(o), d, r); }

vec3 atmTransmittanceLo(vec3 o, float lo, vec3 d) {
    vec2 g = atmSphereLo(o, lo, d, ATM_R - 1500.0);
    if (g.x > 0.0) return vec3(0.0);
    float t = atmSphereLo(o, lo, d, ATM_TOP).y;
    vec3 od = vec3(0.0);
    float prev = 0.0;
    for (int i = 0; i < 5; i++) {
        float x = float(i + 1) * (1.0 / 5.0);
        float te = t * x * x;
        float dt = te - prev;
        od += atmDensity(length(o + d * (prev + dt * 0.5)) - ATM_R) * dt;
        prev = te;
    }
    return exp2(-(ATM_RAY * od.x + ATM_MIE_EXT * od.y + ATM_OZO * od.z) * INV_LN2);
}
vec3 atmTransmittance(vec3 o, vec3 d) { return atmTransmittanceLo(o, length(o), d); }

vec3 atmOrigin() { return vec3(0.0, ATM_R + 250.0 + clamp(eyeAltitude - 62.0, 0.0, 4000.0) * 2.0, 0.0); }

vec3 atmScatter(vec3 dir, vec3 sunD, vec3 moonD) {
    vec3 o = atmOrigin();
    float lo0 = o.y;
    float t = atmSphereLo(o, lo0, dir, ATM_TOP).y;
    vec2 g = atmSphereLo(o, lo0, dir, ATM_R);
    if (g.x > 0.0) t = g.x;

    float cs = dot(dir, sunD), cm = dot(dir, moonD);
    bool useSun  = sunD.y  > -0.22;
    bool useMoon = moonD.y > -0.12;
    float rs = phaseRayleigh(cs), rm = phaseRayleigh(cm);
    float ms = mix(phaseHG(cs, 0.76), phaseHG(cs, 0.35), 0.35);
    float mm = mix(phaseHG(cm, 0.76), phaseHG(cm, 0.35), 0.35);
    const float iso = 0.55 / (4.0 * PI);

    vec3 L = vec3(0.0), T = vec3(1.0);
    float prev = 0.0;
    for (int i = 0; i < 10; i++) {
        float x = float(i + 1) * (1.0 / 10.0);
        float te = t * x * x;
        float dt = te - prev;
        vec3 p = o + dir * (prev + dt * 0.5);
        prev = te;
        float lp = length(p);
        vec3 dn = atmDensity(lp - ATM_R);
        vec3 sr = ATM_RAY * dn.x, sm = ATM_MIE * dn.y;
        vec3 ex = sr + ATM_MIE_EXT * dn.y + ATM_OZO * dn.z;
        vec3 S = vec3(0.0);
        if (useSun)  S += SUN_ILLUMINANCE  * atmTransmittanceLo(p, lp, sunD)  * (sr * (rs + iso) + sm * (ms + iso));
        if (useMoon) S += MOON_ILLUMINANCE * NIGHT_BRIGHTNESS * atmTransmittanceLo(p, lp, moonD) * (sr * (rm + iso) + sm * (mm + iso));
        vec3 st = exp2(-ex * (dt * INV_LN2));
        L += T * S * (1.0 - st) / max(ex, vec3(1e-12));
        T *= st;
    }
    return L;
}

#endif
