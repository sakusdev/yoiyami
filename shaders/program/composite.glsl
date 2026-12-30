// Half resolution ray march through fog or water: light shafts and scattering.
#include "/lib/settings.glsl"
#include "/lib/uniforms.glsl"
#include "/lib/common.glsl"
#include "/lib/space.glsl"
#include "/lib/materials.glsl"
#include "/lib/skymap.glsl"
#include "/lib/lighting.glsl"
#include "/lib/weather.glsl"
#include "/lib/climate.glsl"
#ifdef VSH
flat out vec3 vDirect, vCloud, vPX, vNX, vPY, vNY, vPZ, vNZ;
flat out vec3 vLightDir;
flat out vec4 vFogP;    // x: base, y: rain, z: mist, w: oc
flat out vec2 vFogWind;
flat out float vDusk;
flat out vec4 vAir;     // rgb: colour of the haze, a: sandstorm
flat out vec4 vCloudP;  // xy: wind, z: covThresh, w: oc
void main() {
    gl_Position = regionQuad(ftransform());
    vDusk = 0.0;
#ifdef WORLD_OVERWORLD
    vDusk = duskAmount() * sat(SUNSET_COLOR);
#endif
    LightEnv e = fetchLightEnv();
    vDirect = e.direct; vCloud = e.cloud;
    vPX = e.px; vNX = e.nx; vPY = e.py; vNY = e.ny; vPZ = e.pz; vNZ = e.nz;
    vLightDir = lightDirScene();
    float oc = overcastBase();
    float covC = mix(CLOUD_COVERAGE * (1.0 - 0.34 * oc), 0.95, rainStrength);
    vCloudP = vec4(vec2(0.86, 0.35) * frameTimeCounter * 5.0 * CLOUD_SPEED, 0.86 - covC * 0.80, oc);
#if defined WORLD_OVERWORLD
    float day = sunDirScene().y;
    float tod = mix(2.0, 1.0, smoothstep(-0.05, 0.55, day)) * mix(1.0, 0.85, smoothstep(0.0, -0.3, day));
    vec3 cl = climate();
    float rising = sat((wetness - rainStrength) * 1.5) * smoothstep(0.02, 0.25, day) * (1.0 - cl.x) * (1.0 - cl.z);       // the sun is out again, the ground steams
    vFogP = vec4(
        0.00072 * tod * (1.0 + 1.5 * oc) * (1.0 + 1.7 * cl.x + 0.8 * cl.y - 0.45 * cl.z * (1.0 - rainStrength)),
        0.0085 * rainStrength * 0.55 * (1.0 - cl.x) * (1.0 + 0.9 * cl.z),
        0.0105 * (max(max(smoothstep(0.62, 0.02, day), oc * 0.42), cl.y * 0.50) * (1.0 + 0.7 * cl.y) * (1.0 - rainStrength * 0.6) + rising) * (1.0 - cl.x),
        oc
    );
    float storm = cl.x * rainStrength * SANDSTORM;
    vAir = vec4(mix(mix(vec3(1.0), DUST_TINT, cl.x), STORM_TINT, sat(storm)), storm * 0.0125);
    vFogWind = vec2(0.9, 0.35) * frameTimeCounter * 0.9;
#else
    vFogP = vec4(0.0, 0.0, 0.0, oc);
    vFogWind = vec2(frameTimeCounter * 0.8, frameTimeCounter * 0.5);
    vAir = vec4(1.0, 1.0, 1.0, 0.0);
#endif
}
#endif
#ifdef FSH
flat in vec3 vDirect, vCloud, vPX, vNX, vPY, vNY, vPZ, vNZ;
flat in vec3 vLightDir;
flat in vec4 vFogP;
flat in vec2 vFogWind;
flat in vec4 vAir;
flat in float vDusk;
flat in vec4 vCloudP;
uniform sampler2D depthtex0, depthtex1;
#include "/lib/seendepth.glsl"
#ifdef DISTANT_HORIZONS
uniform sampler2D dhDepthTex0;
#endif
uniform sampler2D noisetex;
#include "/lib/shadow.glsl"
#include "/lib/water.glsl"
#include "/lib/clouds.glsl"
#include "/lib/fog.glsl"
#ifdef VOXEL_LIGHT
#include "/lib/voxel.glsl"
#include "/lib/voxeltrace.glsl"

#ifdef PHOTO_MODE
const int GLOW_STEPS = 56;
#elif VL_QUALITY >= 2
const int GLOW_STEPS = 10;
#else
const int GLOW_STEPS = 6;
#endif

// Lamp light scattered by the air on the way to the eye. Only lamps that the
// sampled spot can see count, so beams fall out of windows and stop at walls.
vec3 airGlow(vec3 dir, float dist, float dither, FogParams fp, bool wet) {
    vec3 S = vec3(0.0);
    float maxD = min(dist, wet ? 18.0 : 28.0), prev = 0.0;
    vec3 ext = wet ? diveExtinction() : vec3(0.0);
    const float INV_STEPS = 1.0 / float(GLOW_STEPS);
    int pageZ = (frameCounter & 1) * VOXEL_SIZE.z;
    for (int i = 0; i < GLOW_STEPS; i++) {
        float x = float(i + 1) * INV_STEPS;
        float te = maxD * mix(x, x * x, 0.6), dt = te - prev;
        vec3 p = dir * (prev + dt * dither);
        prev = te;
        vec3 v = sceneToVoxel(p);
        if (!insideVoxel(v)) break;
        ivec3 cell = ivec3(floor(v));
        uvec4 list = texelFetch(lightList, cell + ivec3(0, 0, pageZ), 0);
        if (list.x == 0u) continue;
        vec3 I = vec3(0.0);
  #if !defined PHOTO_MODE && VL_QUALITY < 2
        for (int k = 0; k < 2; k++) {
  #else
        for (int k = 0; k < 3; k++) {
  #endif
            uint entry = list[k];
            if (entry == 0u) break;
  #if !defined PHOTO_MODE && VL_QUALITY < 2
            if ((entry & 32768u) == 0u) continue;
  #endif
            ivec3 lc = cell + listOffset(entry);
            vec3 lp = vec3(lc) + 0.5, d = lp - v;
            float d2 = dot(d, d);
            if (d2 >= 225.0) continue; // dl >= 15.0 -> zero contribution before voxelIds fetch
            uint raw = texelFetch(voxelIds, clamp(lc, ivec3(0), VOXEL_SIZE - 1), 0).r;
            if (!voxelEmits(raw)) continue;
            int id = int(raw & 255u);
            float dl = sqrt(d2);
            vec3 c = lightSourceColor(id) * lightSourcePower(id) * flicker(id, voxelToBlock(lc));
            c *= sq(1.0 - dl * (1.0 / 15.0)) / (d2 + 0.9);
            c *= mix(phaseHG(dot(dir, -d / max(dl, 0.01)), 0.45), 1.0 / (4.0 * PI), 0.45) * (4.0 * PI);
            if (maxOf(c) < 0.0015) continue;
  #if defined PHOTO_MODE || VL_QUALITY >= 2
            c *= traceVoxels(v, lp, lc);
  #endif
            I += c;
        }
        if (I.r + I.g + I.b > 0.0) {
            if (wet) S += I * exp(-ext * prev) * (0.034 * dt);
            else {
                float dens = 0.0032 + 0.010 * rainStrength + fogDensityAtFast(p + cameraPosition, fp) * 1.6;
                S += I * (dens * dt * exp2(-prev * (0.012 * INV_LN2)));
            }
        }
    }
    return S * (AIR_GLOW * BLOCKLIGHT_BRIGHTNESS * 2.2);
}
#endif
/* RENDERTARGETS: 8 */
layout(location = 0) out vec4 outFog;

#if defined PHOTO_MODE
const int VL_STEPS = 96;
#elif VL_QUALITY == 1
const int VL_STEPS = 6;
#elif VL_QUALITY == 2
const int VL_STEPS = 10;
#else
const int VL_STEPS = 18;
#endif

void main() {
    ivec2 full = ivec2(gl_FragCoord.xy) * 2;
    ivec2 pFull = min(full, ivec2(viewSize) - 1);
    float depth = seenDepth(pFull);
    vec2 uv = (vec2(full) + 0.5) * pixelSize;
    vec3 P;
#ifdef DISTANT_HORIZONS
    bool lod = false;
    if (depth >= 1.0) {
        float dd = texelFetch(dhDepthTex0, pFull, 0).r;
        if (dd < 1.0) { P = viewToScene(dhToView(uv, dd)); lod = true; }
        else P = viewToScene(screenToView(uv, 1.0));
    } else {
        P = viewToScene(screenToView(uv, depth));
    }
#else
    P = viewToScene(screenToView(uv, depth));
#endif
    float dist = length(P);
    vec3 dir = P / max(dist, 1e-4);
    LightEnv env = LightEnv(vDirect, vCloud, vPX, vNX, vPY, vNY, vPZ, vNZ);
    FogParams fp = FogParams(vFogP.x, vFogP.y, vFogP.z, vFogWind, vAir.a);
    CloudParams cp = CloudParams(vCloudP.xy, vCloudP.z, vCloudP.w, frameTimeCounter * 1.2 * CLOUD_SPEED);
    vec3 L = vLightDir;
    float mu = dot(dir, L);
    float dither = fract(texelFetch(noisetex, ivec2(gl_FragCoord.xy) & 255, 0).b + 0.61803399 * float(frameCounter & 255));
    float eyeSky = float(eyeBrightnessSmooth.y) * (1.0 / 240.0);

    vec3 S = vec3(0.0), T = vec3(1.0);
    bool hasDirect = dot(env.direct, vec3(1.0)) > 1e-6;

    if (isEyeInWater == 1) {
        // ── inside water ──
        vec3 ext = diveExtinction();
        float maxD = min(dist, 110.0);
        float ph = mix(phaseHG(mu, 0.72), phaseHG(mu, 0.10), 0.35);
        float dt = maxD * (1.0 / float(VL_STEPS));
        vec3 st = exp(-ext * dt);
        vec3 scatStep = DIVE_SCATTER / (ext * WATER_CLARITY) * (1.0 - st);
        float upward = mix(0.10, 0.62, sq(sat(dir.y * 0.55 + 0.5)));
        vec3 waterAmb = env.py * diveLight(eyeSky) * upward;
        vec3 deepAmb = env.py * (upward * smoothstep(0.35, 0.0, eyeSky));   // below the reach of the game's skylight
        bool doWaterShafts = hasDirect && SHAFT_STRENGTH > 0.0;
        vec3 ndc0 = vec3(0.0), ndcD = vec3(0.0);
        float invProjZ = 0.0;
        if (doWaterShafts) {
            ndc0 = sceneToShadow(vec3(0.0));
            ndcD = sceneToShadow(dir) - ndc0;
            invProjZ = 8.0 / abs(shadowProjection[2].z);
        }
        for (int i = 0; i < VL_STEPS; i++) {
            float t = (float(i) + dither) * dt;
            vec3 I = waterAmb;
            if (doWaterShafts) {
                vec3 s = shadowDistort(ndc0 + ndcD * t) * 0.5 + 0.5;
                float solid = step(s.z, textureLod(shadowtex1, s.xy, 0.0).r);
                if (solid > 0.0) {
                    float zw = textureLod(shadowtex0, s.xy, 0.0).r;
                    float path = max(s.z - zw, 0.0) * invProjZ;
                    vec3 down = exp(-ext * path);
                    vec3 sun = env.direct * down;
                    I += deepAmb * down;
                    sun *= mix(1.0, waterCaustics(dir * t + cameraPosition, L, clamp(path, 0.5, 6.0)), 0.75);
                    I += sun * (ph * SHAFT_STRENGTH);
                }
            }
            S += T * I * scatStep;
            T *= st;
        }
        T = exp(-ext * dist);
    } else if (isEyeInWater == 2) {
        T = vec3(exp2(-dist * (2.2 * INV_LN2)));
        S = vec3(1.0, 0.20, 0.03) * 1.1 * (1.0 - T);
    } else if (isEyeInWater == 3) {
        T = vec3(exp2(-dist * (1.6 * INV_LN2)));
        S = (env.py + 0.002) * 0.8 * (1.0 - T);
    } else {
        // ── air ──
#if VL_QUALITY > 0
        if (FOG_DENSITY > 0.0) {
            float maxD = min(dist, max(far * 1.15, 192.0));
            float ph = mix(phaseHG(mu, 0.74), phaseHG(mu, 0.12), 0.42);
            vec3 ambF = (env.px + env.nx + env.pz + env.nz + env.py) * 0.2;
  #if defined WORLD_OVERWORLD
            vec3 hor = skyClear(normalize(vec3(dir.x, max(dir.y, 0.03), dir.z)));
            ambF = mix(ambF, hor, 0.55);
            ambF = mix(ambF, vec3(luma(ambF)), 0.30 * vDusk) * vAir.rgb;
            float indoor = mix(eyeSky, 1.0, 0.04);
  #elif defined WORLD_NETHER
            vec3 netherSky = skyClear(dir) * 1.15;
  #else
            float indoor = 1.0;
  #endif
  #ifndef WORLD_NETHER
            bool doShafts = hasDirect && SHAFT_STRENGTH > 0.0;
  #ifdef WORLD_END
            ph *= 0.22;                    // keep the thin haze from washing out the black hole
            ambF *= 0.6;
  #endif
            vec3 directPh = env.direct * vAir.rgb * (ph * SHAFT_STRENGTH * 1.15);
            vec3 defSh = vec3(mix(0.15, 1.0, openSky(eyeSky, 0.0, 1.0)));
            vec3 ndc0 = vec3(0.0), ndcD = vec3(0.0);
            if (doShafts) {
                ndc0 = sceneToShadow(vec3(0.0));
                ndcD = sceneToShadow(dir) - ndc0;
            }
  #endif
            float prev = 0.0;
            float Tair = 1.0;
            const float INV_VL = 1.0 / float(VL_STEPS);
            for (int i = 0; i < VL_STEPS; i++) {
                float x = (float(i) + 1.0) * INV_VL;
                float te = maxD * mix(x, x * x, 0.65);
                float dt = te - prev;
                float t = prev + dt * dither;
                prev = te;
                vec3 p = dir * t;
                vec3 w = p + cameraPosition;
                float d = fogDensityAtFast(w, fp);
                float st = exp2(-d * dt * INV_LN2);
                vec3 I;
  #ifdef WORLD_NETHER
                I = netherSky;
  #else
                // deep inside caves the fog must not glow with sky light
                I = ambF * mix(indoor, 1.0, smoothstep(24.0, 110.0, t));
                if (doShafts) {
                    vec3 ndc = ndc0 + ndcD * t;
                    vec3 sh = dot(ndc.xy, ndc.xy) < 0.9604 ? shadowTapLitFirst(ndc) : defSh;
                    if (sh.r + sh.g + sh.b > 0.0) {
                        I += directPh * sh * cloudShadowFast(w, L, cp);
                    }
                }
  #endif
                S += Tair * I * (1.0 - st);
                Tair *= st;
            }
  #if defined DISTANT_HORIZONS && defined WORLD_OVERWORLD
            // beyond the marched part the haze is smooth enough for a closed form
            if (lod && dist > maxD) {
                float od = 0.0;
                for (int i = 0; i < 3; i++) {
                    float h = max(cameraPosition.y + dir.y * mix(maxD, dist, (float(i) + 0.5) / 3.0) - 63.0, 0.0);
                    od += fp.base * 0.62 * exp2(h * (-INV_LN2 / 150.0)) + fp.rain * 0.8 * exp2(h * (-INV_LN2 / 120.0));
                }
                od *= (dist - maxD) / 3.0 * FOG_DENSITY;
                float st = exp2(-od * INV_LN2);
                S += Tair * (ambF + directPh * 0.40) * (1.0 - st);
                Tair *= st;
            }
  #endif
            T = vec3(Tair);
        }
#endif
    }

#ifdef VOXEL_LIGHT
    if (AIR_GLOW > 0.0 && isEyeInWater < 2) S += airGlow(dir, dist, dither, fp, isEyeInWater == 1);
#endif

    // blindness and the warden's darkness
    float dark = max(blindness, darknessFactor * 0.85);
    if (dark > 0.0) { float k = exp2(-dist * (0.28 * INV_LN2) * dark); S *= k; T *= k; }

    float tl = luma(T);
    outFog = vec4(max(S, vec3(0.0)), tl);
    if (any(isnan(outFog))) outFog = vec4(0.0, 0.0, 0.0, 1.0);
}
#endif
