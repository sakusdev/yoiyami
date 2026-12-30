// Block light with real occlusion: each pixel traces through the voxel map towards
// the lamps that could reach it. Light no longer creeps around corners, so a wall
// next to a lit window stays dark while the ground in front of it is lit.
#include "/lib/settings.glsl"
#include "/lib/uniforms.glsl"
#include "/lib/common.glsl"
#include "/lib/space.glsl"
#include "/lib/materials.glsl"
#include "/lib/lighting.glsl"
#ifdef LIVE_LIGHTS
  #ifdef VSH
uniform usampler3D voxelIds;
flat out int vLive;
  #else
flat in int vLive;
  #endif
#endif
#ifdef VSH
void main() {
    gl_Position = regionQuad(ftransform());
#ifdef LIVE_LIGHTS
    vLive = (texelFetch(voxelIds, ivec3(0), 0).r & 1048576u) != 0u ? 1 : 0;
#endif
}
#endif
#ifdef FSH
/* RENDERTARGETS: 12 */
layout(location = 0) out vec4 outLight;

#ifdef VOXEL_LIGHT
uniform sampler2D colortex1, colortex2;
uniform sampler2D depthtex1;
uniform sampler2D noisetex;
#define VOXEL_SAMPLING
#include "/lib/voxel.glsl"
#include "/lib/voxeltrace.glsl"
#include "/lib/blocklight.glsl"
uniform sampler3D bounceVolume;
#endif

void main() {
    outLight = vec4(0.0, 0.0, 0.0, 1.0);
#ifdef VOXEL_LIGHT
    ivec2 px = ivec2(gl_FragCoord.xy);
    float depth = texelFetch(depthtex1, px, 0).r;
    if (depth >= 1.0) return;
    vec4 g2 = texelFetch(colortex2, px, 0);
    float level = unpack2x8(g2.w).x;
    bool hasHeld = max(heldBlockLightValue, heldBlockLightValue2) > 0;
  #ifdef LIVE_LIGHTS
    bool live = vLive != 0;
  #else
    const bool live = false;
  #endif
    // Fast exit for unlit daytime pixels before decoding normals/position/colortex1/lightVolume
    if (level <= 1e-4 && !hasHeld && !live) return;

    vec3 fN = decodeNormal(unpack2x8(g2.z));
    vec3 scene = viewToScene(screenToView((vec2(px) + 0.5) * pixelSize, depth));
    if ((level < 0.005 && !live) || isHand(depth)) {
        outLight.rgb = blockLight(level, scene, fN);
        return;
    }

    vec3 plain = blockLight(level, scene, fN);     // vanilla spread, tinted
    float d2Scene = dot(scene, scene);
    if (d2Scene >= 1600.0) { outLight.rgb = plain; return; }
    vec3 v = sceneToVoxel(scene + fN * 0.03);
    vec3 e = min(v, vec3(VOXEL_SIZE) - v);
    float edge = smoothstep(1.0, 8.0, min(e.x, min(e.y, e.z))) * smoothstep(40.0, 32.0, sqrt(d2Scene));
    if (edge <= 0.0) { outLight.rgb = plain; return; }

    ivec3 cell = clamp(ivec3(floor(v)), ivec3(0), VOXEL_SIZE - 1);
    uvec4 list = texelFetch(lightList, cell + ivec3(0, 0, (frameCounter & 1) * VOXEL_SIZE.z), 0);

    vec3 traced = plain;
    if (list.x != 0u) {
        // weigh the candidates, then trace all of them or a random few
        float w[4];
        ivec3 lcs[4];
        int ids[4];
        float ws = 0.0;
        int nCand = 0;
        vec3 moving = vec3(0.0);
        bool haveSurf = false, foliage = false;
        vec3 N = vec3(0.0);
        bool haveRnd = false;
        vec3 rnd = vec3(0.0);
        for (int k = 0; k < 4; k++) {
            w[k] = 0.0; ids[k] = 0; lcs[k] = cell;
            if (list[k] == 0u) break;
            ivec3 lc = cell + listOffset(list[k]);
            uint raw = texelFetch(voxelIds, clamp(lc, ivec3(0), VOXEL_SIZE - 1), 0).r;
            if (!voxelEmits(raw)) continue;
  #ifdef LIVE_LIGHTS
            if ((raw & LIVE_BIT) != 0u) {
                // the game gives these no light level, so distance decides
                int lid = int(raw & 255u);
                vec3 lp = vec3(lc) + 0.5, dl = lp - v;
                float maxR = liveLightLevel(lid);
                float len2 = dot(dl, dl);
                if (len2 < maxR * maxR) {
                    if (!haveSurf) {
                        N = decodeNormal(g2.xy);
                        foliage = matIsFoliage(int(texelFetch(colortex1, px, 0).a * 255.0 + 0.5));
                        haveSurf = true;
                    }
                    float len = sqrt(len2), reach = maxR - len;
                    float nl = foliage ? 0.55 : sat(dot(N, dl / max(len, 0.05))) * step(0.0, dot(fN, dl));
                    if (nl > 0.0) {
                        if (!haveRnd) {
                            float fr = float(frameCounter & 255);
                            rnd = fract(vec3(texelFetch(noisetex, px & 255, 0).b, texelFetch(noisetex, (px + ivec2(37, 91)) & 255, 0).b, texelFetch(noisetex, (px + ivec2(113, 53)) & 255, 0).b) + vec3(0.61803399, 0.75487767, 0.56984029) * fr);
                            haveRnd = true;
                        }
                        moving = max(moving, lightSourceColor(lid) * traceVoxels(v, lp + (rnd - 0.5) * 0.45, lc) * (nl * blockLightCurve(reach * (1.0 / 15.0)) * 1.3 * flicker(lid == 106 ? 100 : lid, vec3(7.0))));
                    }
                }
                continue;
            }
  #endif
            lcs[k] = lc; ids[k] = int(raw & 255u) | (voxelPartial(raw) ? 0 : 256);
            vec3 d = vec3(lc) + 0.5 - v;
            w[k] = lightSourcePower(ids[k] & 255) / (dot(d, d) + 0.5);
            ws += w[k];
            nCand++;
        }
        if (ws > 0.0) {
            if (!haveSurf) {
                N = decodeNormal(g2.xy);
                foliage = matIsFoliage(int(texelFetch(colortex1, px, 0).a * 255.0 + 0.5));
            }
            if (!haveRnd) {
                float fr = float(frameCounter & 255);
                rnd = fract(vec3(texelFetch(noisetex, px & 255, 0).b, texelFetch(noisetex, (px + ivec2(37, 91)) & 255, 0).b, texelFetch(noisetex, (px + ivec2(113, 53)) & 255, 0).b) + vec3(0.61803399, 0.75487767, 0.56984029) * fr);
            }
            float r2 = rnd.y;

            vec3 sum = vec3(0.0);
  #if BLOCKLIGHT_RAYS >= 4
            const int RAYS = 4;
  #else
            const int RAYS = BLOCKLIGHT_RAYS;
  #endif
            for (int i = 0; i < RAYS; i++) {
                int k = i;
                float weight = w[i];
  #if BLOCKLIGHT_RAYS < 4
                if (nCand > 1) {
                    float pick = (float(i) + fract(r2 + float(i) * 0.37)) * (ws / float(RAYS));
                    k = 0;
                    for (int j = 0; j < 3; j++) { if (pick < w[k]) break; pick -= w[k]; k++; }
                } else {
                    k = w[0] > 0.0 ? 0 : (w[1] > 0.0 ? 1 : (w[2] > 0.0 ? 2 : 3));
                }
                weight = ws * (1.0 / float(RAYS));
  #endif
                if (w[k] <= 0.0) continue;
                bool big = ids[k] >= 256;                     // a full glowing cube or a small flame
                int id = ids[k] & 255;
                vec3 blk = voxelToBlock(lcs[k]);
                vec3 rk = fract(rnd + float(i) * vec3(0.61, 0.38, 0.77) + 0.5) - 0.5;
                vec3 lp = vec3(lcs[k]) + 0.5 + (big ? rk * 0.92 : rk * 0.16 + vec3(0.0, 0.12, 0.0) + flameDrift(id, blk));
                vec3 dir = normalize(lp - v);
                float nl = foliage ? 0.55 : big ? sat(dot(N, dir) * 0.85 + 0.15) * step(-0.25, dot(fN, dir)) : sat(dot(N, dir)) * step(0.0, dot(fN, dir));
                if (nl <= 0.0) continue;
                sum += lightSourceColor(id) * traceVoxels(v, lp, lcs[k]) * (nl * weight * flicker(id, blk));
            }
            // nothing leaks any more, so what does arrive may carry further
            traced = sum / ws * (blockLightCurve(level) * 0.62 + 0.78 * pow(level, 1.6)) * BLOCKLIGHT_POWER * BLOCKLIGHT_BRIGHTNESS * 1.55;
            traced += plain * 0.012 + heldLight(scene, N);
        }
        traced += moving * BLOCKLIGHT_POWER * BLOCKLIGHT_BRIGHTNESS;
    }
  #ifdef BLOCK_BOUNCE
    vec3 bn = textureLod(bounceVolume, volumeUV(sceneToVoxel(scene + fN * 0.62)), 0.0).rgb;
    traced += bn * BLOCKLIGHT_POWER * BLOCKLIGHT_BRIGHTNESS * BOUNCE_STRENGTH * 3.2;
  #else
    traced += plain * 0.035;
  #endif
    outLight.rgb = mix(plain, traced, edge);
#endif
}
#endif
