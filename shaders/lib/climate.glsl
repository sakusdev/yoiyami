#ifndef LIB_CLIMATE
#define LIB_CLIMATE
// What kind of land the player is in, from the temperature and rainfall of its biome, so that
// biomes of other mods work as well. x: arid, y: humid, z: freezing.
// Kept in colortex7 (10, 0), where it eases in after crossing a border.
vec3 climateHere() {
#ifdef CLIMATE_AIR
    return vec3(smoothstep(0.95, 1.50, temperature) * smoothstep(0.35, 0.10, rainfall),
                smoothstep(0.62, 0.88, rainfall) * smoothstep(0.15, 0.45, temperature) * smoothstep(1.4, 1.0, temperature),
                smoothstep(0.18, 0.02, temperature));
#else
    return vec3(0.0);
#endif
}
#ifdef LIB_SKYMAP
vec3 climate() { return texelFetch(colortex7, ivec2(10, 0), 0).xyz; }
#endif
// Light coloured by dust
const vec3 DUST_TINT = vec3(1.12, 0.96, 0.74);
const vec3 STORM_TINT = vec3(1.42, 0.98, 0.54);
#endif
