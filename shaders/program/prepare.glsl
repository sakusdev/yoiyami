// Clear sky into the lower half of colortex7. The upper half is carried over.
#include "/lib/settings.glsl"
#include "/lib/uniforms.glsl"
#include "/lib/common.glsl"
#include "/lib/atmosphere.glsl"
#include "/lib/skymap.glsl"
#include "/lib/weather.glsl"
#include "/lib/season.glsl"
#include "/lib/climate.glsl"
#ifdef VSH
flat out vec3 vSunD, vMoonD;
flat out vec3 vSkyParams; // x: skyDeepen, y: dusk, z: overcast
flat out int vFullUpdate;
#if defined WORLD_NETHER
flat out vec3 vNetherFog;
#elif defined WORLD_OVERWORLD
flat out vec2 vSunXZ;
flat out float vDuskLow, vOcGlowK;
flat out vec3 vOcDome, vRainDome;
#endif
void main() {
    gl_Position = ftransform();
    vSunD = sunDirScene();
    vMoonD = moonDirScene();
    vSkyParams = vec3(skyDeepen(), duskAmount() * SUNSET_COLOR, overcastBase());
    vec4 st = texelFetch(colortex7, ivec2(8, 0), 0);
#if defined WORLD_NETHER
    vFullUpdate = (st.w < 0.5 || length(st.rgb - fogColor) > 0.0008) ? 1 : 0;
    vec3 fog = toLinear(fogColor);
    vNetherFog = mix(vec3(luma(fog)), fog, 0.72);
#elif defined WORLD_END
    vFullUpdate = (st.w < 0.5) ? 1 : 0;
#else
    vFullUpdate = (st.w < 0.5 || abs(st.x - vSunD.y) > 0.0015 || abs(st.y - rainStrength) > 0.0005 || abs(st.z - eyeAltitude) > 20.0) ? 1 : 0;
    float dust = SANDSTORM > 0.0 ? climate().x : 0.0;
    vSunXZ = normalize(vSunD.xz + 1e-5);
    float sy = vSunD.y;
    vDuskLow = vSkyParams.y * (1.0 - smoothstep(-0.02, 0.22, sy));
    vec3 ocTint = mix(vec3(0.70, 0.92, 1.26), vec3(0.91, 1.00, 1.09), smoothstep(0.0, 0.40, sy));
    vOcDome = SUN_ILLUMINANCE * 0.082 * smoothstep(-0.12, 0.50, sy) * ocTint
            + MOON_ILLUMINANCE * NIGHT_BRIGHTNESS * 0.030 * smoothstep(0.02, -0.12, sy);
    vOcGlowK = 1.1 * smoothstep(-0.05, 0.12, sy);
    vec3 rDay = SUN_ILLUMINANCE * 0.046 * smoothstep(-0.10, 0.45, sy);
    vec3 rNit = MOON_ILLUMINANCE * NIGHT_BRIGHTNESS * 0.022;
    vRainDome = (rDay * vec3(0.86, 0.97, 1.08) + rNit) * mix(vec3(1.0), STORM_TINT * 1.25, dust);
#endif
}
#endif
#ifdef FSH
flat in vec3 vSunD, vMoonD;
flat in vec3 vSkyParams;
flat in int vFullUpdate;
#if defined WORLD_NETHER
flat in vec3 vNetherFog;
#elif defined WORLD_OVERWORLD
flat in vec2 vSunXZ;
flat in float vDuskLow, vOcGlowK;
flat in vec3 vOcDome, vRainDome;
#endif
uniform sampler2D noisetex;
/* RENDERTARGETS: 7 */
layout(location = 0) out vec4 outSky;

void main() {
    ivec2 px = ivec2(gl_FragCoord.xy);
    if (px.y >= 256) { outSky = texelFetch(colortex7, px, 0); return; }
    // Store sky invalidation and climate state in unused texels (8..10, 0) (clamped out by skyDirToUV)
    if (px.y == 0 && px.x >= 8 && px.x <= 10) {
        if (px.x == 8) {
#if defined WORLD_NETHER
            outSky = vec4(fogColor, 1.0);
#elif defined WORLD_END
            outSky = vec4(0.0, 0.0, 0.0, 1.0);
#else
            outSky = vec4(vSunD.y, rainStrength, eyeAltitude, 1.0);
#endif
            return;
        }
#if defined WORLD_OVERWORLD
        // texel (9, 0), x: how much snow has settled. Falls over about a minute, melts slowly in the cold.
        // y: aurora country, z: does this climate have seasons? Both ease in after crossing a border.
        if (px.x == 9) {
            vec4 s = texelFetch(colortex7, px, 0);
            bool cold = biome_precipitation == 2;
            float dt = min(frameTime, 0.2);
            bool fresh = s.w < 0.5 || any(isnan(s));
            float v = fresh ? (cold ? rainStrength * 0.7 : 0.0) : s.x;
            v += cold && rainStrength > 0.05 ? rainStrength * dt / 55.0 : -dt / (cold ? 420.0 : 35.0);
  #if AURORA == 2
            vec2 region = vec2(1.0, seasonCool(temperature));
  #else
            vec2 region = vec2(cold || temperature < 0.32 ? 1.0 : 0.0, seasonCool(temperature));
  #endif
            outSky = vec4(clamp(v, 0.0, 1.0), fresh ? region : mix(s.yz, region, 1.0 - exp(-dt / vec2(10.0, 4.0))), 1.0);
            return;
        }
#endif
        if (px.x == 10) {
            vec4 s = texelFetch(colortex7, px, 0);
            bool fresh = s.w < 0.5 || any(isnan(s));
            outSky = vec4(mix(fresh ? climateHere() : s.xyz, climateHere(), 1.0 - exp(-min(frameTime, 0.2) / 5.0)), 1.0);
            return;
        }
    }
    // a quarter per frame; everything at once on load, time jumps and while the weather turns
    if (vFullUpdate == 0 && skyBlockIdle(px)) {
        outSky = texelFetch(colortex7, px, 0);
        return;
    }
    vec3 dir = skyUVToDir((vec2(px) + 0.5) / SKYMAP_REGION);
    vec3 L;
#if defined WORLD_NETHER
    L = vNetherFog * mix(0.80, 0.42, sat(dir.y * 0.5 + 0.5)) + vec3(0.0120, 0.0054, 0.0034);
#elif defined WORLD_END
    float h = dir.y;
    float n = texture(noisetex, dir.xz * 0.22 / (1.15 + abs(h)) + vec2(0.0, frameTimeCounter * 0.0004)).r;
    float n2 = texture(noisetex, dir.zx * 0.55 / (1.05 + abs(h)) + n * 0.12).g;
    float neb = sq(sat(n * 1.4 + n2 * 0.7 - 0.72));
    L = mix(vec3(0.0055, 0.0045, 0.0085), vec3(0.0016, 0.0016, 0.0034), sat(h * 0.6 + 0.5));
    L += neb * mix(vec3(0.060, 0.038, 0.095), vec3(0.028, 0.060, 0.070), n2) * 0.55;
    L *= 2.4;
#else
    vec3 sd = vSunD;
    vec3 dirH = dir.y < 0.004 ? normalize(vec3(dir.x, 0.004, dir.z)) : dir;
    L = atmScatter(dirH, sd, vMoonD) * vSkyParams.x;
    float dusk = vSkyParams.y;
    if (dusk > 0.0) {
        float az = dot(normalize(dir.xz + 1e-5), vSunXZ);
        float toward = 0.5 + 0.5 * az, e = max(dir.y, 0.0);
        L = max(mix(vec3(luma(L)), L, 1.0 + 0.22 * dusk), vec3(0.0));
        // red band above the horizon, violet higher up, a rose belt on the opposite side
        float t2 = toward * toward;
        L += vec3(1.00, 0.34, 0.135) * (0.125 * vDuskLow * exp2(-e * (8.5 * INV_LN2)) * (t2 * toward));
        L += vec3(1.00, 0.58, 0.36) * (0.040 * vDuskLow * exp2(-e * (3.6 * INV_LN2)) * t2);
        L += vec3(0.52, 0.36, 0.56) * (0.016 * vDuskLow * exp2(-sq((e - 0.34) * 3.6) * INV_LN2) * (0.35 + 0.65 * toward));
        L += vec3(0.80, 0.52, 0.56) * (0.018 * vDuskLow * exp2(-sq((e - 0.17) * 8.0) * INV_LN2) * sq(1.0 - toward));
        // between the orange and the blue a real evening sky is pale, never olive
        float olive = sat((min(L.r, L.g) - L.b) / max(L.g, 1e-5)) * (1.0 - sat((L.r / max(L.g, 1e-5) - 1.05) * 1.7));
        L = mix(L, luma(L) * vec3(1.13, 0.98, 0.80), 0.62 * olive * sat(dusk));
    }
    // thin cloud cover: a bright, cool and even dome, whitest near the horizon
    float oc = vSkyParams.z;
    if (oc > 0.0) {
        vec3 dome = vOcDome * ((0.78 + 0.30 * sat(dir.y)) * (1.0 + vOcGlowK * pow7(sat(dot(dir, sd)))));
        L = mix(L, dome, oc * 0.86);
    }
    // overcast: a flat, dim and nearly colourless dome
    if (rainStrength > 0.0) {
        L = mix(L, vRainDome * (0.55 + 0.45 * sat(dir.y * 1.2 + 0.2)), rainStrength * 0.93);
    }
    L += vec3(0.30, 0.42, 0.62) * 0.00016 * NIGHT_BRIGHTNESS; // airglow
    if (dir.y < 0.0) {
        // hazy land far away, not a copy of the glow above it
        float dn = smoothstep(-0.004, -0.26, dir.y), dk = smoothstep(0.0, -0.10, dir.y) * vSkyParams.y;
        L = mix(L, vec3(luma(L)) * vec3(0.92, 0.94, 1.10), dk * 0.72) * mix(1.0, 0.55, dk);
        L *= mix(vec3(1.0), vec3(0.34, 0.41, 0.50), dn);
    }
#endif
    outSky = vec4(max(L, vec3(0.0)), 1.0);
}
#endif
