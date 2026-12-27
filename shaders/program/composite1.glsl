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
void main() {
    vAirborne = vec2(0.0);
    gl_Position = regionQuad(ftransform());
    vFly = 0.0;
#if defined WORLD_OVERWORLD && defined VOXEL_LIGHT
    vFly = fireflyAmount();
  #ifdef DIAMOND_DUST
    vAirborne.x = smoothstep(0.35, 0.9, climate().z) * (biome_precipitation == 2 ? 1.0 : 0.0) * sat(1.0 - rainStrength * 4.0) * smoothstep(0.04, 0.20, sunDirScene().y) * smoothstep(0.55, 0.9, float(eyeBrightnessSmooth.y) * (1.0 / 240.0));
  #endif
  #if defined FALLING_LEAVES && SEASONS != 0
    vAirborne.y = seasonWeights(texelFetch(colortex7, ivec2(9, 0), 0).z).y;
  #endif
#endif
}
#endif
#ifdef FSH
uniform sampler2D colortex0, colortex8;
uniform sampler2D depthtex0, depthtex1;
flat in float vFly;
flat in vec2 vAirborne;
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
    vec3 c = exp(-sq((x - vec3(0.90, 0.56, 0.24)) * vec3(3.9, 4.3, 4.4)));
    c.r += 0.28 * exp(-sq((x - 0.02) * 6.0));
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

    // 3x3 joint bilateral over the half resolution buffer
    ivec2 hs = ivec2(viewSize) / 2;
    ivec2 b = px / 2;
    ivec2 hsMax = hs - 1;
    float invZ = -12.0 * INV_LN2 / max(z, 0.1);
    const float BW[3] = float[3](2.0, 1.3, 0.8);
    vec4 acc = vec4(0.0);
    float ws = 0.0;
    for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
        ivec2 q = clamp(b + ivec2(x, y), ivec2(0), hsMax);
        float zq = zAt(q * 2, seenDepth(q * 2));
        float w = exp2(abs(zq - z) * invZ) * BW[abs(x) + abs(y)] + 1e-5;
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
        float d = length(scene.xz) / farView;
        float f = 1.0 - exp(-pow(d * 1.12, 9.0) * 1.6);
        col = mix(col, skyClear(normalize(vec3(dir.x, max(dir.y, 0.0), dir.z))), f);
    }
#endif

    vec3 T = vec3(acc.a);
    if (isEyeInWater == 1) {
        vec2 uv = (vec2(px) + 0.5) * pixelSize;
        float dist = length(screenToView(uv, depth));
        T = exp(-diveExtinction() * min(dist, 200.0));
        float dark = max(blindness, darknessFactor * 0.85);
        if (dark > 0.0) T *= exp(-dist * 0.28 * dark);
    }
    col = col * T + acc.rgb;
#ifdef WORLD_OVERWORLD
    float bow = isEyeInWater == 0 ? rainbowAmount() : 0.0;
    if (bow > 0.0) {
        vec2 uv = (vec2(px) + 0.5) * pixelSize;
        vec3 dir = normalize(viewToScene(screenToView(uv, max(depth, 0.9))));
        float a = degrees(acos(clamp(dot(dir, -sunDirScene()), -1.0, 1.0)));
        if (a < 56.0) {
            vec3 c = bowColor(a, 42.6, 40.2) + bowColor(a, 50.2, 53.8) * 0.26;
            c += 0.10 * smoothstep(41.5, 38.0, a);                 // the sky inside the bow is a little brighter
            // droplets hang in the air between here and there: near things hide most of it
            float air = 1.0 - exp(-z * 0.0045);
            // patchy, brighter toward the ground
            float n = texture(noisetex, vec2(atan(dir.z, dir.x) * 0.55, dir.y * 0.7)).r;
            col += c * skyTexel(0) * 0.030 * bow * air * mix(0.45, 1.25, smoothstep(0.30, 0.65, n)) * smoothstep(-0.15, 0.05, dir.y) * mix(1.25, 0.75, sat(dir.y * 1.4));
        }
    }
#endif
#if defined WORLD_OVERWORLD && defined VOXEL_LIGHT
    float blind = 1.0 - sat(max(blindness, darknessFactor));
    if (isEyeInWater == 0 && vAirborne.x + vAirborne.y > 0.01 && !isHand(depth)) {
        vec2 uv = (vec2(px) + 0.5) * pixelSize;
        vec3 sc = viewToScene(screenToView(uv, depth));
        float len = length(sc);
        vec3 dir = sc / max(len, 1e-3);
        if (vAirborne.y > 0.01) {
            vec4 lf = fallingLeaves(dir, len, vAirborne.y);
            if (lf.a > 0.0) {
                vec3 light = (skyTexel(3) * 0.9 + skyTexel(4) * 0.4) * 0.75 + skyTexel(0) * (0.055 + 0.10 * pow4(sat(dot(dir, lightDirScene()))));
                col = mix(col, lf.rgb * light, lf.a);
            }
        }
        if (vAirborne.x > 0.01) col += diamondDust(dir, len, vAirborne.x) * skyTexel(0) * (0.6 + 2.0 * pow4(sat(dot(dir, lightDirScene())))) * blind;
    }
    if (vFly * blind > 0.01 && isEyeInWater == 0) {
        vec2 uv = (vec2(px) + 0.5) * pixelSize;
        vec3 sc = viewToScene(screenToView(uv, depth));
        float len = length(sc);
        col += fireflies(sc / max(len, 1e-3), len, vFly) * blind;
    }
#endif
#ifdef WORLD_NETHER
    if (EMBERS > 0.0 && isEyeInWater == 0) {
        vec2 uv = (vec2(px) + 0.5) * pixelSize;
        vec3 sc = viewToScene(screenToView(uv, depth));
        float len = length(sc);
        col += embers(sc / max(len, 1e-3), len) * (1.0 - sat(max(blindness, darknessFactor)));
    }
#endif
    outScene = vec4(max(col, vec3(0.0)), 1.0);
}
#endif
