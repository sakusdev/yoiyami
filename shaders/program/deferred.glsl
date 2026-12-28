// Half resolution: ambient occlusion and one bounce of screen-space light,
// using a 32-sector visibility bitmask per slice, accumulated over time.
#include "/lib/settings.glsl"
#include "/lib/uniforms.glsl"
#include "/lib/common.glsl"
#include "/lib/space.glsl"
#if defined VOXEL_GI && !defined WORLD_NETHER
#include "/lib/materials.glsl"
#include "/lib/skymap.glsl"
#include "/lib/lighting.glsl"
#include "/lib/weather.glsl"
#endif
#ifdef VSH
  #if defined VOXEL_GI && !defined WORLD_NETHER
flat out vec3 vDirect, vPX, vNX, vPY, vNY, vPZ, vNZ, vLightDir;
flat out vec4 vCloudP;
  #endif
void main() {
    gl_Position = regionQuad(ftransform());
  #if defined VOXEL_GI && !defined WORLD_NETHER
    LightEnv e = fetchLightEnv();
    vDirect = e.direct;
    vPX = e.px; vNX = e.nx; vPY = e.py; vNY = e.ny; vPZ = e.pz; vNZ = e.nz;
    vLightDir = lightDirScene();
    float oc = overcastBase();
    float covC = mix(CLOUD_COVERAGE * (1.0 - 0.34 * oc), 0.95, rainStrength);
    vCloudP = vec4(vec2(0.86, 0.35) * frameTimeCounter * 5.0 * CLOUD_SPEED, 0.86 - covC * 0.80, oc);
  #endif
}
#endif
#ifdef FSH
uniform sampler2D colortex2, colortex4, colortex5, colortex6;
uniform sampler2D depthtex1;
uniform sampler2D noisetex;
#if defined VOXEL_GI && !defined WORLD_NETHER
flat in vec3 vDirect, vPX, vNX, vPY, vNY, vPZ, vNZ, vLightDir;
flat in vec4 vCloudP;
#include "/lib/shadow.glsl"
#include "/lib/clouds.glsl"
#include "/lib/voxel.glsl"
#include "/lib/raytrace.glsl"
  #if defined PHOTO_MODE
const int RAYS = 4, RAY_STEPS = 128;
  #elif RAY_GI == 1
const int RAYS = 1, RAY_STEPS = 40;
  #elif RAY_GI == 2
const int RAYS = 2, RAY_STEPS = 52;
  #else
const int RAYS = 4, RAY_STEPS = 68;
  #endif
#endif
/* RENDERTARGETS: 5,6 */
layout(location = 0) out vec4 outGI;
layout(location = 1) out vec4 outHist;

#if defined PHOTO_MODE
const int GI_SLICES = 6, GI_STEPS = 18;
#elif GI_QUALITY == 1
const int GI_SLICES = 1, GI_STEPS = 3;
#elif GI_QUALITY == 2
const int GI_SLICES = 1, GI_STEPS = 5;
#else
const int GI_SLICES = 2, GI_STEPS = 6;
#endif

uint sectorBits(float lo, float hi) {
    uint start = uint(clamp(lo, 0.0, 1.0) * 32.0);
    uint count = uint(ceil(clamp(hi - lo, 0.0, 1.0) * 32.0));
    uint bits = count >= 32u ? 0xFFFFFFFFu : ((1u << count) - 1u);
    return start >= 32u ? 0u : bits << start;
}

void main() {
    ivec2 full = ivec2(gl_FragCoord.xy) * 2 + ivec2(frameCounter & 1, (frameCounter >> 1) & 1);
    full = min(full, ivec2(viewSize) - 1);
    float depth = texelFetch(depthtex1, full, 0).r;
    outGI = vec4(0.0, 0.0, 0.0, 1.0);
    outHist = vec4(0.0);
#if GI_QUALITY > 0
    if (depth >= 1.0 || isHand(depth)) return;

    vec2 jitter = getJitter();
    vec2 uv = (vec2(full) + 0.5) * pixelSize;
    vec3 P = screenToViewNoHand(uv, depth, jitter);
    if (-P.z >= 96.0) return;
    vec4 g2 = texelFetch(colortex2, full, 0);
    vec3 fN = decodeNormal(unpack2x8(g2.z));
    vec3 N = dirToView(fN);
    vec3 V = normalize(-P);
    P += N * 0.012 * -P.z * 0.1;

    vec3 scene = viewToScene(P);
    vec3 prev = reprojectScene(scene, false);
    vec2 toPrev = prev.xy - uv;

    vec2 bn = fract(texelFetch(noisetex, ivec2(gl_FragCoord.xy) & 255, 0).b + vec2(0.7548777, 0.5698403) * float(frameCounter & 255));
    float jit = fract(bn.y + ign(gl_FragCoord.xy));

    const float RADIUS = 5.0;
    const float MAX_LEN2 = (RADIUS * 2.2) * (RADIUS * 2.2);
    const float THICK = 0.55;
    float screenR = RADIUS * gbufferProjection[1].y * 0.5 / max(-P.z, 0.2);
    screenR = clamp(screenR, 6.0 * pixelSize.y, 0.33);
    vec2 aspectScale = vec2(1.0 / aspectRatio, 1.0);
    const float INV_STEPS = 1.0 / float(GI_STEPS);

    vec3 gi = vec3(0.0);
    float vis = 0.0;
    for (int s = 0; s < GI_SLICES; s++) {
        float phi = (float(s) + bn.x) * (PI / float(GI_SLICES));
        vec2 om = vec2(cos(phi), sin(phi));
        vec3 dirV = vec3(om, 0.0);
        vec3 ortho = dirV - V * dot(dirV, V);
        vec3 axis = normalize(cross(dirV, V));
        vec3 pn = N - axis * dot(N, axis);
        float pl = max(length(pn), 1e-4);
        float n = sign(dot(ortho, pn)) * fastAcos(clamp(dot(pn, V) / pl, -1.0, 1.0));
        vec2 omScaled = om * aspectScale;

        uint occ = 0u;
        for (int side = 0; side < 2; side++) {
            float sd = side == 0 ? -1.0 : 1.0;
            vec2 stepDir = omScaled * sd;
            for (int j = 0; j < GI_STEPS; j++) {
                float t = (float(j) + jit) * INV_STEPS;
                t = t * t;
                vec2 suv = uv + stepDir * (t * screenR + 1.6 * pixelSize.y);
                if (suv.x <= 0.0 || suv.y <= 0.0 || suv.x >= 1.0 || suv.y >= 1.0) break;
                float sdp = textureLod(depthtex1, rt(suv), 0.0).r;
                if (sdp >= 1.0 || sdp < 0.56) continue;
                vec3 D = screenToViewNoHand(suv, sdp, jitter) - P;
                float len2 = dot(D, D);
                if (len2 > MAX_LEN2 || len2 < 1e-8) continue;
                float invLen = inversesqrt(len2);
                float len = len2 * invLen;
                vec3 dn = D * invLen;
                vec3 bk = D - V * (THICK + len * 0.12);
                vec2 fb = fastAcos(clamp(vec2(dot(dn, V), dot(bk, V) * inversesqrt(max(dot(bk, bk), 1e-8))), -1.0, 1.0));
                fb = sat((sd * fb - n + 0.5 * PI) * (1.0 / PI));
                if (sd < 0.0) fb = fb.yx;
                uint bits = sectorBits(fb.x, fb.y);
                uint fresh = bits & ~occ;
                if (fresh != 0u) {
                    if (GI_STRENGTH > 0.0) {
                        float nl = sat(dot(N, dn));
                        if (nl > 0.0) {
                            vec3 sn = dirToView(decodeNormal(textureLod(colortex2, rt(suv), 0.0).xy));
                            float face = sat(-dot(sn, dn) * 1.6 + 0.15);
                            if (face > 0.0) {
                                vec3 L = min(textureLod(colortex4, rt(suv + toPrev), 0.0).rgb, vec3(12.0));
                                gi += L * (float(bitCount(fresh)) * (1.0 / 32.0)) * nl * face * exp2(-len * (0.18 * INV_LN2));
                            }
                        }
                    }
                    occ |= bits;
                }
            }
        }
        vis += 1.0 - float(bitCount(occ)) * (1.0 / 32.0);
    }
    float dFade = smoothstep(96.0, 64.0, -P.z);
    gi /= float(GI_SLICES);
    vis /= float(GI_SLICES);
    vis = mix(1.0, vis, exp(P.z * 0.006) * dFade);
    gi *= 1.55 * dFade;

#if defined VOXEL_GI && !defined WORLD_NETHER
    // The same question again, asked of the block map: what lies in this direction that the
    // screen does not show? It adds its light and takes away the sky behind it.
    vec3 origS = scene + fN * 0.04;
    vec3 v0 = sceneToVoxel(origS);
    if (-P.z < 64.0 && insideVoxel(v0)) {
        vec3 T = normalize(cross(fN, abs(fN.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0))), B = cross(fN, T);
        LightEnv env = LightEnv(vDirect, vec3(0.0), vPX, vNX, vPY, vNY, vPZ, vNZ);
        CloudParams cp = CloudParams(vCloudP.xy, vCloudP.z, vCloudP.w, 0.0);
        float cloud = cloudShadowFast(scene + cameraPosition, vLightDir, cp);
        ivec2 np = ivec2(gl_FragCoord.xy);
        vec3 rn = vec3(texelFetch(noisetex, (np + ivec2(71, 13)) & 255, 0).b, texelFetch(noisetex, (np + ivec2(29, 101)) & 255, 0).b, texelFetch(noisetex, (np + ivec2(157, 59)) & 255, 0).b);
        float fr = float(frameCounter & 1023) * float(RAYS);
        vec3 far3 = vec3(0.0);
        float hidden = 0.0;
        for (int i = 0; i < RAYS; i++) {
            vec3 r = fract(rn + vec3(0.8191725, 0.6710436, 0.5497005) * (fr + float(i)));
            float ph = r.x * TAU, rad = sqrt(r.y);
            vec3 dir = normalize(T * (cos(ph) * rad) + B * (sin(ph) * rad) + fN * sqrt(max(1.0 - r.y, 1e-4)));
            RayHit h;
            if (!castRay(v0, dir, 48.0, RAY_STEPS, r.z, h)) continue;
            vec3 hs = origS + dir * h.t;
            vec3 hv = sceneToView(hs);
            bool seen = false;
            if (hv.z < -0.15) {
                vec2 s = (projectDivide(gbufferProjection, hv).xy + jitter) * 0.5 + 0.5;
                if (s.x > 0.0 && s.y > 0.0 && s.x < 1.0 && s.y < 1.0) {
                    float zs = textureLod(depthtex1, rt(s), 0.0).r;
                    seen = zs > 0.56 && zs < 1.0 && abs(linearDepth(zs) + hv.z) < 0.35 - hv.z * 0.02;
                }
            }
            if (seen && h.t < RADIUS) continue;                  // counted above
            float w = rayEdge(h);
            hidden += w;
            vec3 rad3 = vec3(0.0);
            bool have = false;
            if (seen) {                                          // visible but far away: last frame knows its light exactly
                vec3 q = reprojectScene(hs, false);
                if (q.x > 0.0 && q.y > 0.0 && q.x < 1.0 && q.y < 1.0 && q.z > 0.0) { rad3 = min(textureLod(colortex4, rt(q.xy), 0.0).rgb, vec3(12.0)); have = true; }
            }
            if (!have && !voxelEmits(h.raw)) {
                vec4 fc = faceColor(h.cell, h.n);
                rad3 = rayRadiance(h, hs, fc.rgb * fc.rgb, faceLight(fc.a), vLightDir, cloud, env) * 1.25;   // 1.25: further bounces
            }
            far3 += rad3 * h.tint * w;
        }
        gi += far3 * (1.0 / float(RAYS));
        hidden *= 1.0 / float(RAYS);
        // the light level already knows part of what covers the sky: only take away the rest
  #ifdef WORLD_OVERWORLD
        float skyL = skyLightCurve(unpack2x8(g2.w).y);
  #else
        float skyL = 1.0;
  #endif
        float open1 = min(vis, mix(vis, sat(max(vis - hidden, 0.0) / max(skyL, 0.05)), 0.60));
        gi -= ambientFrom(env, fN) * skyL * (vis - open1);          // vis itself also dims lamps, which this must not
    }
#endif
    vec4 cur = vec4(gi, vis);
    if (any(isnan(cur)) || any(isinf(cur))) cur = vec4(0.0, 0.0, 0.0, 1.0);

    // temporal accumulation
    float age = 0.0;
    vec4 hist = cur;
    if (prev.x > 0.0 && prev.y > 0.0 && prev.x < 1.0 && prev.y < 1.0 && prev.z > 0.0) {
        vec2 h = textureLod(colortex6, rtHalf(prev.xy), 0.0).rg;
        float rel = abs(h.x - prev.z) / prev.z;
        if (rel < 0.06) { hist = textureLod(colortex5, rtHalf(prev.xy), 0.0); age = h.y; }
        if (any(isnan(hist))) { hist = cur; age = 0.0; }
    }
  #if defined VOXEL_GI
    age = min(age + 1.0, 32.0);
  #else
    age = min(age + 1.0, 20.0);
  #endif
    outGI = mix(hist, cur, 1.0 / age);
    outHist = vec4(-P.z, age, 0.0, 0.0);
#endif
}
#endif
