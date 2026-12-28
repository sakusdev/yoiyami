// Applies the fog buffer with a depth-aware upsample and hides the render distance edge.
#include "/lib/settings.glsl"
#include "/lib/uniforms.glsl"
#include "/lib/common.glsl"
#include "/lib/space.glsl"
#include "/lib/skymap.glsl"
#include "/lib/lighting.glsl"
#ifdef WORLD_OVERWORLD
#include "/lib/weather.glsl"
#include "/lib/season.glsl"
  #ifdef VOXEL_LIGHT
#include "/lib/materials.glsl"
#include "/lib/voxel.glsl"
uniform usampler3D voxelIds;
#include "/lib/fireflies.glsl"
#include "/lib/airborne.glsl"
#include "/lib/climate.glsl"
  #endif
#endif
#ifdef VSH
flat out float vFly;
flat out vec2 vAirborne;      // x: ice crystals, y: falling leaves
#ifdef WORLD_OVERWORLD
flat out float vBow;
flat out vec3 vNegSunDir, vSkyDirect;
  #ifdef VOXEL_LIGHT
flat out vec3 vLightDir, vLeafAmb;
flat out vec3 vDustBase, vLeafBase, vFlyBase;
flat out vec3 vAirAngles;     // x: dust, y: leaves, z: fireflies
  #endif
#endif
#ifdef WORLD_NETHER
flat out vec3 vEmberTint, vEmberBase, vEmberParams;
#endif
void main() {
    vAirborne = vec2(0.0);
    gl_Position = regionQuad(ftransform());
    vFly = 0.0;
#ifdef WORLD_OVERWORLD
    vBow = isEyeInWater == 0 ? rainbowAmount() : 0.0;
    vNegSunDir = -sunDirScene();
    vSkyDirect = skyTexel(0);
  #ifdef VOXEL_LIGHT
    vFly = fireflyAmount();
    #ifdef DIAMOND_DUST
    vAirborne.x = smoothstep(0.35, 0.9, climate().z) * (biome_precipitation == 2 ? 1.0 : 0.0) * sat(1.0 - rainStrength * 4.0) * smoothstep(0.04, 0.20, sunDirScene().y) * smoothstep(0.55, 0.9, float(eyeBrightnessSmooth.y) * (1.0 / 240.0));
    #endif
    #if defined FALLING_LEAVES && SEASONS != 0
    vAirborne.y = seasonWeights(texelFetch(colortex7, ivec2(9, 0), 0).z).y;
    #endif
    vLightDir = lightDirScene();
    vLeafAmb = (skyTexel(3) * 0.9 + skyTexel(4) * 0.4) * 0.75;
    float t0 = frameTimeCounter;
    vDustBase = mod(cameraPosition, 1.1 * 512.0) + vec3(t0 * 0.16, t0 * 0.13, t0 * 0.05);
    vLeafBase = vec3(mod(cameraPosition.xz, 1.7 * 512.0), cameraPosition.y).xzy;
    vFlyBase = mod(cameraPosition, 2.3 * 512.0);
    vAirAngles = vec3(0.9, 1.0, 1.15) / (gbufferProjection[1].y * viewSize.y);
  #endif
#endif
#ifdef WORLD_NETHER
    float t0 = frameTimeCounter;
    float angle = 1.2 / (gbufferProjection[1].y * viewSize.y);
    vec3 f = fogColor / max(maxOf(fogColor), 1e-3);
    float cold = smoothstep(0.02, 0.25, f.b - f.r);
    float pale = (1.0 - cold) * smoothstep(0.55, 0.85, f.b);
    vEmberTint = mix(mix(vec3(1.0, 0.34, 0.07), vec3(0.18, 0.75, 0.70), cold), vec3(0.50, 0.62, 0.72), pale);
    vec3 drift = vec3(sin(t0 * 0.23) * 0.9, mix(t0 * 0.42, t0 * -0.14, max(cold, pale)), cos(t0 * 0.19) * 0.9);
    vEmberBase = mod(cameraPosition, 2.9 * 512.0) - drift;
    vEmberParams = vec3(max(cold, pale), mix(0.30, 0.44, cold), angle);
#endif
}
#endif
#ifdef FSH
uniform sampler2D colortex0, colortex8;
uniform sampler2D depthtex0, depthtex1;
flat in float vFly;
flat in vec2 vAirborne;
#ifdef WORLD_OVERWORLD
flat in float vBow;
flat in vec3 vNegSunDir, vSkyDirect;
  #ifdef VOXEL_LIGHT
flat in vec3 vLightDir, vLeafAmb;
flat in vec3 vDustBase, vLeafBase, vFlyBase;
flat in vec3 vAirAngles;
  #endif
#endif
#ifdef WORLD_NETHER
flat in vec3 vEmberTint, vEmberBase, vEmberParams;
#endif
uniform sampler2D noisetex;
#include "/lib/seendepth.glsl"
#include "/lib/water.glsl"
#include "/lib/weather.glsl"
#ifdef DISTANT_HORIZONS
uniform sampler2D dhDepthTex0;
#endif
#ifdef WORLD_NETHER
#include "/lib/embers.glsl"
#endif

// distance along the view axis, whichever terrain is there
float zAt(ivec2 p, float d) {
#ifdef DISTANT_HORIZONS
    if (d >= 1.0) { float h = texelFetch(dhDepthTex0, p, 0).r; return h < 1.0 ? dhLinear(h) : farView * 4.0; }
#endif
    return linearDepth(d);
}

// Colours of a bow, x = angle from the point opposite the sun in degrees
vec3 bowColor(float a, float r0, float r1) {   // r0 red side, r1 violet side
    float x = (a - r1) / (r0 - r1);
    vec3 c = exp2(-sq((x - vec3(0.90, 0.56, 0.24)) * vec3(3.9, 4.3, 4.4)) * INV_LN2);
    c.r += 0.28 * exp2(-sq((x - 0.02) * 6.0) * INV_LN2);
    return c;
}
/* RENDERTARGETS: 0 */
layout(location = 0) out vec4 outScene;

void main() {
    ivec2 px = ivec2(gl_FragCoord.xy);
    float depth = seenDepth(px);
    vec3 col = texelFetch(colortex0, px, 0).rgb;
    float z = zAt(px, depth);
#ifdef WORLD_NETHER
    // hot air: the picture swims, more so the further away
    if (HEAT_HAZE > 0.0 && !isHand(depth) && isEyeInWater == 0) {
        vec2 uv = (vec2(px) + 0.5) * pixelSize;
        float t = frameTimeCounter;
        vec2 q = vec2(uv.x * aspectRatio, uv.y) * mix(3.2, 6.0, sat(z / 90.0));
        vec2 n = vec2(texture(noisetex, q * 0.42 + vec2(t * 0.010, -t * 0.115)).r, texture(noisetex, q * 0.55 + vec2(0.4 - t * 0.012, -t * 0.140)).g) - 0.5;
        vec2 o = n * 0.0105 * HEAT_HAZE * smoothstep(5.0, 70.0, z);
        ivec2 hp = clamp(ivec2((uv + o) * viewSize), ivec2(0), ivec2(viewSize) - 1);
        if (linearDepth(texelFetch(depthtex0, hp, 0).r) > min(z * 0.6, 12.0)) col = texelFetch(colortex0, hp, 0).rgb;
    }
#endif

    // 5-tap cross joint bilateral over the half resolution buffer
    ivec2 hs = ivec2(viewSize) / 2;
    ivec2 b = px / 2;
    ivec2 hsMax = hs - 1;
    float invZ = -12.0 * INV_LN2 / max(z, 0.1);
    const ivec2 OFF[5] = ivec2[5](ivec2(0, 0), ivec2(1, 0), ivec2(-1, 0), ivec2(0, 1), ivec2(0, -1));
    const float BW[5]  = float[5](2.0, 1.2, 1.2, 1.2, 1.2);
    vec4 acc = vec4(0.0);
    float ws = 0.0;
    for (int i = 0; i < 5; i++) {
        ivec2 q = clamp(b + OFF[i], ivec2(0), hsMax);
        ivec2 q2 = q * 2;
        float zq = zAt(q2, seenDepth(q2));
        float w = exp2(abs(zq - z) * invZ) * BW[i] + 1e-5;
        acc += texelFetch(colortex8, q, 0) * w;
        ws += w;
    }
    acc /= ws;

#if defined BORDER_FOG && !defined WORLD_NETHER
    // opaque terrain was already faded in deferred3, this covers distant water/translucents only
    if (depth < 1.0 && isEyeInWater == 0 && depth < texelFetch(depthtex1, px, 0).r) {
        vec2 uv = (vec2(px) + 0.5) * pixelSize;
        vec3 scene = viewToScene(screenToView(uv, depth));
        float dist = length(scene);
        vec3 dir = scene / max(dist, 1e-4);
        float d = length(scene.xz) * (1.12 / farView);
        float d2 = d * d, d4 = d2 * d2;
        float f = 1.0 - exp2(-(d4 * d4 * d) * (1.6 * INV_LN2));
        col = mix(col, skyClear(dir), f);
    }
#endif

    vec3 T = vec3(acc.a);
    if (isEyeInWater == 1) {
        vec2 uv = (vec2(px) + 0.5) * pixelSize;
        float dist = length(screenToView(uv, depth));
        T = exp(-diveExtinction() * min(dist, 200.0));
        float dark = max(blindness, darknessFactor * 0.85);
        if (dark > 0.0) T *= exp2(-dist * (0.28 * INV_LN2) * dark);
    }
    col = col * T + acc.rgb;
#ifdef WORLD_OVERWORLD
    if (vBow > 0.0) {
        vec2 uv = (vec2(px) + 0.5) * pixelSize;
        vec3 dir = normalize(viewToScene(screenToView(uv, max(depth, 0.9))));
        float cosA = dot(dir, vNegSunDir);
        if (cosA > 0.5591929) { // cos(56 deg)
            float a = fastAcos(min(cosA, 1.0)) * (180.0 / PI);
            vec3 c = bowColor(a, 42.6, 40.2) + bowColor(a, 50.2, 53.8) * 0.26;
            c += 0.10 * smoothstep(41.5, 38.0, a);                 // the sky inside the bow is a little brighter
            // droplets hang in the air between here and there: near things hide most of it
            float air = 1.0 - exp2(-z * (0.0045 * INV_LN2));
            // patchy, brighter toward the ground
            float n = texture(noisetex, vec2(atan(dir.z, dir.x) * 0.55, dir.y * 0.7)).r;
            col += c * vSkyDirect * (0.030 * vBow * air * mix(0.45, 1.25, smoothstep(0.30, 0.65, n)) * smoothstep(-0.15, 0.05, dir.y) * mix(1.25, 0.75, sat(dir.y * 1.4)));
        }
    }
#endif
#if defined WORLD_OVERWORLD && defined VOXEL_LIGHT
    if (isEyeInWater == 0) {
        float blind = 1.0 - sat(max(blindness, darknessFactor));
        bool doAir = (vAirborne.x + vAirborne.y > 0.01) && !isHand(depth);
        bool doFly = vFly * blind > 0.01;
        if (doAir || doFly) {
            vec2 uv = (vec2(px) + 0.5) * pixelSize;
            vec3 sc = viewToScene(screenToView(uv, depth));
            float len = length(sc);
            vec3 dir = sc / max(len, 1e-3);
            if (doAir) {
                float dl4 = pow4(sat(dot(dir, vLightDir)));
                if (vAirborne.y > 0.01) {
                    vec4 lf = fallingLeavesFast(dir, len, vAirborne.y, vLeafBase, vAirAngles.y);
                    if (lf.a > 0.0) {
                        vec3 light = vLeafAmb + vSkyDirect * (0.055 + 0.10 * dl4);
                        col = mix(col, lf.rgb * light, lf.a);
                    }
                }
                if (vAirborne.x > 0.01) col += diamondDustFast(dir, len, vAirborne.x, vDustBase, vAirAngles.x) * vSkyDirect * ((0.6 + 2.0 * dl4) * blind);
            }
            if (doFly) col += firefliesFast(dir, len, vFly, vFlyBase, vAirAngles.z) * blind;
        }
    }
#endif
#ifdef WORLD_NETHER
    if (EMBERS > 0.0 && isEyeInWater == 0) {
        float blind = 1.0 - sat(max(blindness, darknessFactor));
        if (blind > 0.0) {
            vec2 uv = (vec2(px) + 0.5) * pixelSize;
            vec3 sc = viewToScene(screenToView(uv, depth));
            float len = length(sc);
            col += embersFast(sc / max(len, 1e-3), len, vEmberTint, vEmberBase, vEmberParams) * blind;
        }
    }
#endif
    outScene = vec4(max(col, vec3(0.0)), 1.0);
}
#endif
