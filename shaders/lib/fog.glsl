#ifndef LIB_FOG
#define LIB_FOG
#include "/lib/weather.glsl"

#include "/lib/climate.glsl"

// Frame-constant fog parameters to avoid per-step sun/overcast recomputation
struct FogParams {
    float base;
    float rain;
    float mist;
    vec2 wind;
    float storm;
};

// Extinction per block at a world height
float fogDensityAtFast(vec3 w, FogParams fp) {
#if defined WORLD_OVERWORLD
    float h = w.y - 63.0;
    float hm = max(h, 0.0);
    float d = fp.base * exp2(hm * (-INV_LN2 / 85.0));
    if (fp.rain > 0.0) d += fp.rain * exp2(hm * (-INV_LN2 / 120.0));
    if (fp.storm > 0.0) {
        // sand in gusts: walls of it race past, thickest near the ground
        vec2 q = w.xz + fp.wind * 15.0;
        float n = textureLod(noisetex, q * (1.0 / 160.0) + w.y * 0.006, 0.0).r * 0.62 + textureLod(noisetex, q * (1.0 / 47.0) - w.y * 0.017, 0.0).g * 0.38;
        d += fp.storm * (0.30 + 1.9 * sq(smoothstep(0.30, 0.72, n))) * exp2(hm * (-INV_LN2 / 60.0));
    }
  #ifdef GROUND_MIST
    if (h > -22.0 && h < 34.0 && fp.mist > 0.0) {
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

#endif
