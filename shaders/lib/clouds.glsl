#ifndef LIB_CLOUDS
#define LIB_CLOUDS
// Volumetric cumulus layer plus a thin high cirrus sheet.

#include "/lib/weather.glsl"
uniform sampler3D cloudNoise;

const float CLOUD_THICKNESS = 340.0;

vec2 cloudWind() { return vec2(0.86, 0.35) * frameTimeCounter * 5.0 * CLOUD_SPEED; }

// Frame-constant cloud parameters to avoid recomputing overcastBase() / wind inside march loops
struct CloudParams {
    vec2 wind;
    float covThresh;
    float oc;
    float yDrift;
};

CloudParams computeCloudParams() {
    float oc = overcastBase();
    float c = mix(CLOUD_COVERAGE * (1.0 - 0.34 * oc), 0.95, rainStrength);
    return CloudParams(cloudWind(), 0.86 - c * 0.80, oc, frameTimeCounter * 1.2 * CLOUD_SPEED);
}

float cloudFieldFast(vec2 xz, CloudParams cp) {
    vec2 q = xz + cp.wind;
    float a = textureLod(noisetex, q * (1.0 / 9000.0), 0.0).r;
    float b = textureLod(noisetex, q * (1.0 / 3400.0) + 0.37, 0.0).g;
    return sat((a * 0.68 + b * 0.32 - cp.covThresh) * (1.0 / 0.34));
}

float cloudField(vec2 xz) {
    return cloudFieldFast(xz, computeCloudParams());
}

// detailLevel: 0 = coarse, 1 = light-march (billows e+e2), 2 = full primary detail with exact bounds + distance LOD
float cloudDensityFast(vec3 p, int detailLevel, float fade3, float fade4, CloudParams cp) {
    float h = (p.y - CLOUD_ALTITUDE) * (1.0 / CLOUD_THICKNESS);
    if (h <= 0.0 || h >= 1.0) return 0.0;
    float cov = cloudFieldFast(p.xz, cp);
    if (cov <= 0.0) return 0.0;
    float top = mix(0.30, 1.0, cov);
    float prof = sat(h * 16.0) * sat((top - h) / (top * 0.85));
    // Exact early rejection: since n <= 1.0, d <= 0 whenever cov*0.60 + prof*0.50 <= 0.44
    if (cov * 0.60 + prof * 0.50 <= 0.44) return 0.0;
    vec3 q = vec3(p.x + cp.wind.x, p.y, p.z + cp.wind.y);
    float n = textureLod(cloudNoise, q.xzy * vec3(1.0 / 1500.0, 1.0 / 1500.0, 1.0 / 1150.0), 0.0).r;
    float d = sat((n * 0.66 + cov * 0.60 - 0.60 + (prof - 1.0) * 0.50) * 2.0);
    if (d <= 0.0) return 0.0;
    if (detailLevel > 0) {
        // When d >= 0.9572, even max erosion (er=1.0) yields sat((d - 0.60)*2.8) == 1.0, so skip all 4 fetches!
        if (d >= 0.9572) return mix(0.090, 0.200, sat(h * 1.6));
        q.y -= cp.yDrift;
        vec3 qxzy = q.xzy;
        vec4 e = textureLod(cloudNoise, qxzy * (1.0 / 330.0), 0.0);
        vec4 e2 = textureLod(cloudNoise, qxzy * (1.0 / 92.0), 0.0);
        float baseEr = e.g * 0.36 + e.b * 0.22 + e2.g * 0.20;
        float wh = sat(h * 4.0);
        float er;
        if (detailLevel == 1) {
            er = sat((baseEr + 0.11 - 0.47) * 3.1 + 0.47);
            er = mix(er, 1.0 - er, wh);
        } else {
            // Exact interval bounds for e3*0.14 + e4*0.08 in [0.0, 0.22]
            float erLo = sat((baseEr - 0.47) * 3.1 + 0.47);
            float erHi = sat((baseEr + 0.22 - 0.47) * 3.1 + 0.47);
            float vLo = mix(erLo, 1.0 - erLo, wh);
            float vHi = mix(erHi, 1.0 - erHi, wh);
            if (d <= min(vLo, vHi) * 0.60) return 0.0;
            if (d >= max(vLo, vHi) * 0.60 + 0.3572) return mix(0.090, 0.200, sat(h * 1.6));
            if (erLo == erHi) {
                er = vLo;
            } else {
                float e3 = fade3 > 0.0 ? mix(0.5, textureLod(cloudNoise, qxzy * (1.0 / 34.0) + e2.r * 0.16, 0.0).g, fade3) : 0.5;
                float baseEr3 = baseEr + e3 * 0.14;
                float e4 = 0.5;
                if (fade4 > 0.0 && baseEr3 < 0.642 && baseEr3 > 0.238) {
                    e4 = mix(0.5, textureLod(cloudNoise, qxzy * (1.0 / 12.5) + e3 * 0.12, 0.0).b, fade4);
                }
                er = sat((baseEr3 + e4 * 0.08 - 0.47) * 3.1 + 0.47);
                er = mix(er, 1.0 - er, wh);
            }
        }
        d = sat((d - er * 0.60) * 2.8);
    }
    return d * mix(0.090, 0.200, sat(h * 1.6));
}

float cloudDensity(vec3 p, bool detail) {
    return cloudDensityFast(p, detail ? 2 : 0, 1.0, 1.0, computeCloudParams());
}

// Cheap projected shadow for terrain and fog
float cloudShadowFast(vec3 world, vec3 L, CloudParams cp) {
#if defined CLOUD_SHADOWS && CLOUD_QUALITY > 0
    if (L.y < 0.03) return 1.0;
    float t = (CLOUD_ALTITUDE + CLOUD_THICKNESS * 0.22 - world.y) / max(L.y, 0.08);
    if (t < 0.0) return 1.0;
    vec2 q = world.xz + L.xz * t;
    float c = cloudFieldFast(q, cp);
    float s = 1.0 - smoothstep(0.30, 0.85, c) * 0.86;
    return mix(1.0, s, linstep(0.03, 0.12, L.y));
#else
    return 1.0;
#endif
}

float cloudShadow(vec3 world, vec3 L) {
#if defined CLOUD_SHADOWS && CLOUD_QUALITY > 0
    return cloudShadowFast(world, L, computeCloudParams());
#else
    return 1.0;
#endif
}

vec4 cloudMarchFast(vec3 dir, float dither, int steps, int lightSteps, float maxDist, vec3 lightDir, LightEnv env, bool detail, CloudParams cp, out float meanDist) {
    meanDist = 1e5;
    float o = cameraPosition.y;
    if ((o <= CLOUD_ALTITUDE && dir.y <= 1e-4) || (o >= CLOUD_ALTITUDE + CLOUD_THICKNESS && dir.y >= -1e-4))
        return vec4(0.0, 0.0, 0.0, 1.0);
    float invDy = 1.0 / (abs(dir.y) < 1e-5 ? (dir.y >= 0.0 ? 1e-5 : -1e-5) : dir.y);
    float a = (CLOUD_ALTITUDE - o) * invDy;
    float b = (CLOUD_ALTITUDE + CLOUD_THICKNESS - o) * invDy;
    float t0 = max(min(a, b), 0.0), t1 = max(a, b);
    if (o > CLOUD_ALTITUDE && o < CLOUD_ALTITUDE + CLOUD_THICKNESS) t0 = 0.0;
    t1 = min(t1, maxDist);
    if (t1 <= t0 || t0 > 9000.0) return vec4(0.0, 0.0, 0.0, 1.0);
    t1 = min(t1, t0 + 2600.0);

    float mu = dot(dir, lightDir);
    // three scattering octaves: each one is wider, dimmer and less attenuated
    float p0 = mix(phaseHG(mu, 0.78), phaseHG(mu, -0.22), 0.32);
    float p1 = mix(phaseHG(mu, 0.45), phaseHG(mu, -0.12), 0.40);
    float p2 = 1.0 / (4.0 * PI);

    vec3 ambTop = env.py;
    vec3 ambBot = env.ny * 0.6 + (env.px + env.nx + env.pz + env.nz) * 0.055;

    vec3 L = vec3(0.0);
    float T = 1.0, wsum = 0.0, dsum = 0.0;
    // coarse search for the first cloud along the ray, then short steps from there
    float dc = (t1 - t0) * (1.0 / 14.0), tIn = -1.0;
    for (int i = 0; i < 14; i++) {
        float t = t0 + (float(i) + dither) * dc;
        if (cloudDensityFast(cameraPosition + dir * t, 0, 0.0, 0.0, cp) > 0.0) { tIn = max(t - dc, t0); break; }
    }
    if (tIn < 0.0) return vec4(0.0, 0.0, 0.0, 1.0);
    float dt = (detail ? 7.0 : 22.0) * 28.0 / float(steps) * (1.0 + tIn * (1.0 / 1800.0));
    float t = tIn + dt * dither;
    int primDetail = detail ? 2 : 0;
    for (int i = 0; i < steps && t < t1; i++) {
        vec3 p = cameraPosition + dir * t;
#ifdef PHOTO_MODE
        float fade3 = 1.0, fade4 = 1.0;
#else
        float fade4 = 1.0 - smoothstep(1600.0, 2600.0, t);
        float fade3 = 1.0 - smoothstep(3800.0, 5200.0, t);
#endif
        float d = cloudDensityFast(p, primDetail, fade3, fade4, cp);
        float here = t;
        t += d < 1e-4 ? dt * 1.8 : dt;
        dt *= 1.035;
        if (d < 1e-4) continue;
        float od = 0.0, ls = 18.0, lt = 0.0;
        for (int j = 0; j < lightSteps; j++) {
            int lDetail = (detail && j < 2) ? 1 : 0;
            od += cloudDensityFast(p + lightDir * (lt + ls * 0.5), lDetail, 0.0, 0.0, cp) * ls;
            lt += ls; ls *= 1.95;
        }
        float h = sat((p.y - CLOUD_ALTITUDE) * (1.0 / CLOUD_THICKNESS));
        float powder = 1.0 - 0.62 * exp2(-d * (34.0 * INV_LN2));
        vec3 S = env.cloud * powder * (1.25 * p0 * exp2(-od * INV_LN2) + 1.25 * p1 * exp2(-od * (0.42 * INV_LN2)) + 1.22 * p2 * exp2(-od * (0.17 * INV_LN2)));
        S += mix(ambBot, ambTop, h * 0.75 + 0.10) * 0.30;
        float st = exp2(-d * dt * INV_LN2);
        float w = T * (1.0 - st);
        L += S * w;
        wsum += w; dsum += w * here;
        T *= st;
        if (T < 0.015) break;
    }
    T = linstep(0.015, 1.0, T);
    if (T >= 0.9999) return vec4(0.0, 0.0, 0.0, 1.0);
    if (wsum > 0.0) meanDist = dsum / wsum;
    // aerial perspective: distant clouds sink into the haze
    float fade = exp2(-sq(min(meanDist, 1e5) * (1.0 / 5200.0)) * INV_LN2);
    fade *= 1.0 - smoothstep(6000.0, 9000.0, t0);
    vec3 haze = skyClear(dir);
    L = mix(haze * (1.0 - T), L, fade);
    return vec4(L, T);
}

vec4 cloudMarch(vec3 dir, float dither, int steps, int lightSteps, float maxDist, vec3 lightDir, LightEnv env, bool detail, out float meanDist) {
    return cloudMarchFast(dir, dither, steps, lightSteps, maxDist, lightDir, env, detail, computeCloudParams(), meanDist);
}

vec4 cirrusFast(vec3 dir, vec3 lightDir, LightEnv env, vec2 wind) {
    if (dir.y < 0.02 || cameraPosition.y > 1500.0 || rainStrength >= 0.999) return vec4(0.0, 0.0, 0.0, 1.0);
    vec2 q = cameraPosition.xz + dir.xz / dir.y * 1700.0 + wind * 1.8;
    vec2 s = vec2(q.x * 0.86 + q.y * 0.5, (q.y * 0.86 - q.x * 0.5) * 2.6);
    float n = textureLod(noisetex, s * (1.0 / 9000.0), 0.0).g * 0.55;
    n += textureLod(noisetex, s * (1.0 / 3100.0) + n * 0.25, 0.0).r * 0.30;
    if (n <= 0.35) return vec4(0.0, 0.0, 0.0, 1.0);
    n += textureLod(noisetex, s * (1.0 / 900.0) + n * 0.30, 0.0).g * 0.15;
    if (n <= 0.50) return vec4(0.0, 0.0, 0.0, 1.0);
    float d = sq(sat((n - 0.50) * 2.6)) * smoothstep(0.02, 0.30, dir.y) * (1.0 - rainStrength);
    float mu = dot(dir, lightDir);
    vec3 S = env.cloud * (phaseHG(mu, 0.70) * 0.6 + 0.045) + env.py * 0.35;
    float a = d * 0.55;
    return vec4(S * a, 1.0 - a);
}

float sheetField(vec2 q) {
    float a = textureLod(noisetex, q * (1.0 / 7400.0), 0.0).r;
    float b = textureLod(noisetex, q * (1.0 / 2700.0) + a * 0.22, 0.0).g;
    float c = textureLod(noisetex, q * (1.0 / 900.0) + b * 0.30, 0.0).r;
    float d = textureLod(noisetex, q * (1.0 / 270.0) + c * 0.34, 0.0).g;
    return a * 0.36 + b * 0.32 + c * 0.21 + d * 0.11;
}
float sheetFieldEarly(vec2 q, float thresh) {
    float a = textureLod(noisetex, q * (1.0 / 7400.0), 0.0).r;
    float s = a * 0.36;
    if (s + 0.64 <= thresh) return 0.0;
    float b = textureLod(noisetex, q * (1.0 / 2700.0) + a * 0.22, 0.0).g;
    s += b * 0.32;
    if (s + 0.32 <= thresh) return 0.0;
    float c = textureLod(noisetex, q * (1.0 / 900.0) + b * 0.30, 0.0).r;
    s += c * 0.21;
    if (s + 0.11 <= thresh) return 0.0;
    float d = textureLod(noisetex, q * (1.0 / 270.0) + c * 0.34, 0.0).g;
    return s + d * 0.11;
}
// Layered grey cloud deck seen from below, the usual northern sky
vec4 stratusFast(vec3 dir, vec3 lightDir, LightEnv env, float oc, vec2 wind) {
    if (oc < 0.02 || dir.y < 0.004 || cameraPosition.y > 1200.0) return vec4(0.0, 0.0, 0.0, 1.0);
    vec2 q = cameraPosition.xz + dir.xz / (dir.y + 0.055) * 1250.0 + wind * 1.4;
    q = vec2(q.x * 0.90 + q.y * 0.43, (q.y * 0.90 - q.x * 0.43) * 1.45);
    float thresh = mix(0.80, 0.22, oc);
    float f = sheetFieldEarly(q, thresh);
    if (f <= thresh) return vec4(0.0, 0.0, 0.0, 1.0);
    float d = smoothstep(0.0, 1.0, (f - thresh) * 2.0);
    vec2 l2 = vec2(lightDir.x * 0.90 + lightDir.z * 0.43, (lightDir.z * 0.90 - lightDir.x * 0.43) * 1.45);
    float g = sheetField(q + l2 / max(length(l2), 0.05) * 170.0);
    float a = 1.0 - exp2(-d * d * (7.0 * INV_LN2));
    vec3 dome = skyClear(vec3(dir.x, max(dir.y, 0.02), dir.z));
    // thick folds are darker below, edges turned to the light are brighter
    float shade = mix(1.14, 0.74, d) + clamp((f - g) * 2.0, -0.16, 0.20);
    vec3 S = mix(dome, vec3(luma(dome)) * vec3(0.95, 1.0, 1.05), 0.55) * shade;
    float mu = dot(dir, lightDir);
    S += env.cloud * (phaseHG(mu, 0.86) * 0.55 + phaseHG(mu, 0.55) * 0.25) * exp2(-d * (3.2 * INV_LN2));
    a *= smoothstep(0.004, 0.10, dir.y) * smoothstep(0.02, 0.20, oc);
    return vec4(S * a, 1.0 - a);
}
vec4 highCloudsFast(vec3 dir, vec3 lightDir, LightEnv env, CloudParams cp) {
    if (dir.y < 0.004) return vec4(0.0, 0.0, 0.0, 1.0);
    float oc = cp.oc * (1.0 - rainStrength);
    vec4 c = (oc < 0.999) ? mix(vec4(0.0, 0.0, 0.0, 1.0), cirrusFast(dir, lightDir, env, cp.wind), 1.0 - oc) : vec4(0.0, 0.0, 0.0, 1.0);
    vec4 s = stratusFast(dir, lightDir, env, oc, cp.wind);
    return vec4(c.rgb * s.a + s.rgb, c.a * s.a);
}
vec4 highClouds(vec3 dir, vec3 lightDir, LightEnv env) {
    return highCloudsFast(dir, lightDir, env, computeCloudParams());
}

#endif
