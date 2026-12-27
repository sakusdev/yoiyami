#ifndef LIB_FOG
#define LIB_FOG
#include "/lib/weather.glsl"

// Frame-constant fog parameters to avoid per-step sun/overcast recomputation
struct FogParams {
    float base;
    float rain;
    float mist;
    vec2 wind;
};

FogParams computeFogParams() {
    FogParams fp;
#if defined WORLD_OVERWORLD
    float day = sunDirScene().y;
    float tod = mix(2.0, 1.0, smoothstep(-0.05, 0.55, day)) * mix(1.0, 0.85, smoothstep(0.0, -0.3, day));
    float oc = overcastBase();
    fp.base = 0.00072 * tod * (1.0 + 1.5 * oc);
    fp.rain = 0.0085 * rainStrength * 0.55;
    fp.mist = 0.0105 * max(smoothstep(0.62, 0.02, day), oc * 0.42) * (1.0 - rainStrength * 0.6);
    fp.wind = vec2(0.9, 0.35) * frameTimeCounter * 0.9;
#else
    fp.base = 0.0;
    fp.rain = 0.0;
    fp.mist = 0.0;
    fp.wind = vec2(frameTimeCounter * 0.8, frameTimeCounter * 0.5);
#endif
    return fp;
}

// Extinction per block at a world height
float fogDensityAtFast(vec3 w, FogParams fp) {
#if defined WORLD_OVERWORLD
    float h = w.y - 63.0;
    float hm = max(h, 0.0);
    float d = fp.base * exp2(hm * (-INV_LN2 / 85.0));
    if (fp.rain > 0.0) d += fp.rain * exp2(hm * (-INV_LN2 / 120.0));
  #ifdef GROUND_MIST
    if (h < 34.0 && fp.mist > 0.0) {
        vec2 q = w.xz + fp.wind;
        float n = textureLod(noisetex, q * (1.0 / 340.0), 0.0).r * 0.65 + textureLod(noisetex, q * (1.0 / 97.0) + w.y * 0.013, 0.0).g * 0.35;
        float mist = smoothstep(0.42, 0.80, n) * exp2(-sq(max(h - 1.0, 0.0) * (1.0 / 11.0)) * INV_LN2) * smoothstep(-22.0, -4.0, h);
        d += mist * fp.mist;
    }
  #endif
    return d * FOG_DENSITY;
#elif defined WORLD_NETHER
    float n = textureLod(noisetex, (w.xz + fp.wind.x) * (1.0 / 140.0) + w.y * 0.011, 0.0).r;
    return (0.0042 + 0.0110 * sq(n)) * FOG_DENSITY;
#else
    float n = textureLod(noisetex, (w.xz + fp.wind.y) * (1.0 / 230.0) + w.y * 0.006, 0.0).g;
    return (0.0010 + 0.0090 * exp2(-abs(w.y - 48.0) * (INV_LN2 / 26.0)) * sq(n)) * FOG_DENSITY;
#endif
}

float fogDensityAt(vec3 w) { return fogDensityAtFast(w, computeFogParams()); }

#endif
