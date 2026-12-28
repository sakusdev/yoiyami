// Every opaque surface: fills the G-buffer, lighting happens in deferred.
#include "/lib/settings.glsl"
#include "/lib/uniforms.glsl"
#include "/lib/common.glsl"
#include "/lib/space.glsl"
#include "/lib/materials.glsl"

#if defined GB_TERRAIN && defined WORLD_OVERWORLD
#include "/lib/season.glsl"
#endif

#ifdef GB_TERRAIN
#include "/lib/waving.glsl"
#endif
#ifdef VSH

out vec2 texcoord;
out vec2 lmcoord;
out vec4 glcolor;
out vec3 vNormal;
out vec4 vTangent;
out vec3 vScene;
flat out int vMat;
#if defined GB_TERRAIN && defined WORLD_OVERWORLD
flat out float vSnow;
flat out vec3 vSeason;
  #ifdef FOOTPRINTS
flat out float vTrackNow;
  #endif
uniform sampler2D colortex7;
#endif
#ifdef GB_TERRAIN
flat out int vKind;      // 1: evergreen, 2: made of snow
flat out float vGlow;    // light level of a block that no list knows, 0..1
in vec4 at_midBlock;
#endif
flat out vec4 vSprite;   // centre and half size of the texture tile in the atlas

#ifndef GB_UNTEXTURED
in vec4 at_tangent;
#endif
#ifdef GB_TERRAIN
in vec4 mc_Entity;
in vec4 mc_midTexCoord;
#endif

void main() {
    texcoord = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    lmcoord  = sat(((gl_TextureMatrix[1] * gl_MultiTexCoord1).xy - 0.03125) / 0.9375);
    glcolor  = gl_Color;
    vMat = 0;
    vSprite = vec4(0.0);
#if defined GB_TERRAIN && defined WORLD_OVERWORLD
    vec3 st = texelFetch(colortex7, ivec2(9, 0), 0).xyz;
    vSnow = st.x;
    vSeason = seasonWeights(st.z);
  #ifdef FOOTPRINTS
    vTrackNow = float(uint(mod(frameTimeCounter, 3600.0) * 2.0));
  #endif
#endif

    vec3 view = (gl_ModelViewMatrix * gl_Vertex).xyz;
    vScene = viewToScene(view);
    vNormal = normalize(dirToScene(gl_NormalMatrix * gl_Normal));
#ifndef GB_UNTEXTURED
    vTangent = vec4(normalize(dirToScene(gl_NormalMatrix * at_tangent.xyz) + vec3(1e-6)), at_tangent.w < 0.0 ? -1.0 : 1.0);
#else
    vTangent = vec4(1.0, 0.0, 0.0, 1.0);
#endif

#ifdef GB_TERRAIN
    vMat = mc_Entity.x >= 10000.0 ? int(mc_Entity.x + 0.5) - 10000 : 0;
    vKind = vMat == MAT_EVERGREEN ? 1 : vMat == MAT_SNOW ? 2 : 0;
    vMat = matBase(vMat);
  #ifdef AUTO_LIGHTS
    vGlow = vMat == 0 && at_midBlock.w > 1.5 ? min(at_midBlock.w * (1.0 / 15.0), 1.0) : 0.0;
  #else
    vGlow = 0.0;
  #endif
    vSprite = vec4(mc_midTexCoord.xy, abs(texcoord - mc_midTexCoord.xy));
    if (matIsFoliage(vMat)) {
        bool top = texcoord.y < mc_midTexCoord.y;
        vec3 w0 = vScene + cameraPosition;
        vScene += organicOffset(vMat, w0, top) + wavingOffset(vMat, w0, top, lmcoord.y);
        view = sceneToView(vScene);
        if (vMat != MAT_LEAVES && vMat != MAT_VINE && vMat != MAT_LILY) vNormal = normalize(vNormal * 0.35 + vec3(0.0, 1.0, 0.0));
    }
#endif
#if defined GB_ENTITY
    vMat = MAT_ENTITY;
#elif defined GB_HAND
    vMat = MAT_HAND;
#elif defined GB_EMISSIVE
    vMat = MAT_EMISSIVE;
#endif

    gl_Position = toRegion(gl_ProjectionMatrix * vec4(view, 1.0));
}
#endif

#ifdef FSH
in vec2 texcoord;
in vec2 lmcoord;
in vec4 glcolor;
in vec3 vNormal;
in vec4 vTangent;
in vec3 vScene;
flat in int vMat;
flat in vec4 vSprite;
#if defined GB_TERRAIN && defined WORLD_OVERWORLD
flat in float vSnow;
flat in vec3 vSeason;
  #ifdef FOOTPRINTS
flat in float vTrackNow;
  #endif
#endif
#ifdef GB_TERRAIN
flat in int vKind;
flat in float vGlow;
#endif

uniform sampler2D gtexture;
uniform sampler2D normals;
uniform sampler2D specular;
uniform sampler2D noisetex;
#ifdef GB_ENTITY
uniform vec4 entityColor;
uniform int entityId;
#endif
#if defined GB_BLOCK || defined GB_ENTITY
// The window into the End: layers of stars that slide against each other, over a slow nebula
vec3 endWindow(vec3 dir, vec3 n, vec3 world) {
    const vec2 END_CS[7] = vec2[7](
        vec2( 0.7648422,  0.6442177), vec2(-0.8568888,  0.5155014), vec2(-0.2107958, -0.9775301),
        vec2( 0.9931849,  0.1165492), vec2(-0.4313768,  0.9021718), vec2(-0.7142657, -0.6998747),
        vec2( 0.8932061, -0.4496475)
    );
    vec3 S = vec3(0.0);
    vec3 a = abs(n);
    float invDn = 1.0 / max(abs(dot(dir, n)), 0.08);
    for (int i = 0; i < 7; i++) {
        float fi = float(i);
        float z = 0.6 + fi * (0.9 + 0.5 * fi);
        vec3 p = world + dir * (z * invDn);
        vec2 q = a.y > 0.5 ? p.xz : a.x > 0.5 ? p.zy : p.xy;
        vec2 cs = END_CS[i];
        q = mat2(cs.x, cs.y, -cs.y, cs.x) * q + vec2(0.0, frameTimeCounter * (0.03 + 0.01 * fi));
        q *= 3.4 / (1.0 + fi * 0.55);
        vec2 id = floor(q), h = hash22(id + fi * 17.0);
        vec2 f = fract(q) - 0.25 - 0.5 * h;
        float mag = hash12(id * 1.3 + fi * 5.0);
        float mag4 = pow4(mag);
        float r = 0.035 + 0.05 * mag4;
        vec3 c = mix(vec3(0.30, 0.95, 0.85), mix(vec3(0.62, 0.42, 1.00), vec3(0.95, 0.98, 1.0), h.x), h.y);
        float d2 = dot(f, f), r2 = r * r;
        if (d2 < 14.0 * r2)
            S += c * (exp2(-d2 / r2 * INV_LN2) * (0.25 + 2.6 * mag4) * (0.75 + 0.25 * sin(frameTimeCounter * (1.0 + 2.0 * h.x) + mag * 40.0)) / (1.0 + fi * 0.16));
        if (i == 5) {
            float n1 = texture(noisetex, q * 0.012).r, n2 = texture(noisetex, q * 0.031 + n1 * 0.2).g;
            S += mix(vec3(0.020, 0.090, 0.085), vec3(0.090, 0.040, 0.150), n2) * (sq(smoothstep(0.30, 0.75, n1 * 0.6 + n2 * 0.4)) * 1.6);
        }
    }
    return S * 0.42 + vec3(0.0025, 0.0030, 0.0060);
}
#endif

/* RENDERTARGETS: 0,1,2,11 */
layout(location = 0) out vec4 outScene;
layout(location = 1) out vec4 outAlbedo;
layout(location = 2) out vec4 outNormal;
layout(location = 3) out vec4 outMaterial;

#ifdef GB_TERRAIN
#include "/lib/swash.glsl"
  #ifdef VOXEL_LIGHT
uniform usampler3D voxelIds;
#include "/lib/voxel.glsl"
    #ifdef FOOTPRINTS
#define TRACK_SAMPLING
#include "/lib/tracks.glsl"
    #endif
  #endif

struct Tile { vec2 atlas; ivec2 lo, sz; };

// Zero-modulo tile-wrapped 2x2 fetch from tile-local normalized uv in [0, 1)
void sampleTile2x2(vec2 luv, Tile k, out vec4 ca, out vec4 cb, out vec4 cc, out vec4 cd, out vec2 f) {
    vec2 p = luv * vec2(k.sz) - 0.5;
    f = fract(p);
    ivec2 i0 = ivec2(floor(p));
    if (i0.x < 0) i0.x += k.sz.x; else if (i0.x >= k.sz.x) i0.x -= k.sz.x;
    if (i0.y < 0) i0.y += k.sz.y; else if (i0.y >= k.sz.y) i0.y -= k.sz.y;
    ivec2 i1 = i0 + 1;
    if (i1.x >= k.sz.x) i1.x = 0;
    if (i1.y >= k.sz.y) i1.y = 0;
    ca = texelFetch(gtexture, k.lo + i0, 0);
    cb = texelFetch(gtexture, k.lo + ivec2(i1.x, i0.y), 0);
    cc = texelFetch(gtexture, k.lo + ivec2(i0.x, i1.y), 0);
    cd = texelFetch(gtexture, k.lo + i1, 0);
}

// Fetches the 4 surrounding texels ONCE for both smoothTexel and textureRelief
void sampleSmoothAndRelief(vec2 luv, Tile k, out vec4 smoothCol, out vec3 relief) {
    vec4 ca, cb, cc, cd;
    vec2 f;
    sampleTile2x2(luv, k, ca, cb, cc, cd, f);
    vec2 s = f * f * (3.0 - 2.0 * f);
    vec2 ds = 6.0 * f * (1.0 - f);
    smoothCol = mix(mix(ca, cb, s.x), mix(cc, cd, s.x), s.y);
    const vec3 lw = vec3(0.30, 0.55, 0.15);
    float a = dot(ca.rgb, lw) * ca.a;
    float b = dot(cb.rgb, lw) * cb.a;
    float c = dot(cc.rgb, lw) * cc.a;
    float d = dot(cd.rgb, lw) * cd.a;
    vec2 g = ds * vec2(mix(b - a, d - c, s.y), mix(c - a, d - b, s.x));
    relief = vec3(g * float(max(k.sz.x, k.sz.y)), mix(mix(a, b, s.x), mix(c, d, s.x), s.y));
}

// 2x2 texel-cell cached height lookup for vanilla POM & self-shadowing (zero modulo, bit-exact)
float sampleVanillaHeightCached(vec2 luv, Tile k, float mean, inout ivec2 cI, inout vec4 cH) {
    vec2 p = luv * vec2(k.sz) - 0.5;
    vec2 f = fract(p);
    ivec2 i0 = ivec2(floor(p));
    if (i0.x < 0) i0.x += k.sz.x; else if (i0.x >= k.sz.x) i0.x -= k.sz.x;
    if (i0.y < 0) i0.y += k.sz.y; else if (i0.y >= k.sz.y) i0.y -= k.sz.y;
    if (i0 != cI) {
        cI = i0;
        ivec2 i1 = i0 + 1;
        if (i1.x >= k.sz.x) i1.x = 0;
        if (i1.y >= k.sz.y) i1.y = 0;
        vec4 ca = texelFetch(gtexture, k.lo + i0, 0);
        vec4 cb = texelFetch(gtexture, k.lo + ivec2(i1.x, i0.y), 0);
        vec4 cc = texelFetch(gtexture, k.lo + ivec2(i0.x, i1.y), 0);
        vec4 cd = texelFetch(gtexture, k.lo + i1, 0);
        const vec3 lw = vec3(0.30, 0.55, 0.15);
        cH = vec4(dot(ca.rgb, lw) * ca.a, dot(cb.rgb, lw) * cb.a, dot(cc.rgb, lw) * cc.a, dot(cd.rgb, lw) * cd.a);
    }
    vec2 s = f * f * (3.0 - 2.0 * f);
    float hz = mix(mix(cH.x, cH.y, s.x), mix(cH.z, cH.w, s.x), s.y);
    return sat(0.42 - (hz - mean) * 1.9);
}
#endif

void main() {
#ifdef SCALED
    if (offRegion()) { outScene = outAlbedo = outNormal = outMaterial = vec4(0.0); return; }
#endif
    vec2 tc = texcoord;
    vec3 gN = normalize(vNormal);
#ifdef GB_TERRAIN
    vec2 dx = dFdx(texcoord) * texScale.x, dy = dFdy(texcoord) * texScale.y;
    Tile tile;
    tile.atlas = vec2(textureSize(gtexture, 0));
    tile.sz = max(ivec2(vSprite.zw * 2.0 * tile.atlas + 0.5), ivec2(1));
    tile.lo = ivec2((vSprite.xy - vSprite.zw) * tile.atlas + 0.5);
    vec2 org = vSprite.xy - vSprite.zw;
    vec2 ext = max(vSprite.zw * 2.0, vec2(1e-6));
    vec2 invExt = 1.0 / ext;
    vec2 ltc = fract((texcoord - org) * invExt);
    vec2 fw = (abs(dx) + abs(dy)) * tile.atlas;
    float close01 = 1.0 - smoothstep(0.45, 1.5, max(fw.x, fw.y));    // texels large enough to show relief
    float viewDist = length(vScene);
    vec3 gT = normalize(vTangent.xyz - gN * dot(vTangent.xyz, gN)), gB = cross(gT, gN) * vTangent.w;
    bool turf = vMat == MAT_SOIL && min(glcolor.r, glcolor.g) - glcolor.b > 0.06;      // the grown top of a grass block
    bool solidLook = !matIsFoliage(vMat) && vMat < MAT_LIGHT0 && vSprite.z > 0.0;

    // Does the resource pack describe this block? Judged per tile, not per texel.
    bool hiRes = tile.sz.x > 32, packMap = false, hasHeight = false;
  #ifdef LABPBR
    vec4 nAvg = textureLod(normals, vSprite.xy, 4.0), sAvg = textureLod(specular, vSprite.xy, 4.0);
    hasHeight = nAvg.a > 0.004 && nAvg.a < 0.996;
    packMap = hasHeight || dot(sAvg, vec4(1.0)) > 0.006;
  #endif
    dx *= hiRes ? 0.70 : 1.0; dy *= hiRes ? 0.70 : 1.0;          // the temporal filter can carry sharper mips
    float relShadow = 1.0;
  #ifdef PARALLAX
    float reachP = hasHeight ? 30.0 : 14.0;
    float amount = (hasHeight ? 1.0 - smoothstep(1.2, 6.0, max(fw.x, fw.y)) : close01) * sat(1.6 - viewDist / reachP);
    if (solidLook && amount > 0.02) {
        vec3 V = -vScene / max(viewDist, 1e-4);
        vec3 vt = vec3(dot(V, gT), dot(V, gB), max(dot(V, gN), 0.10));
        float depth = 0.055;
        if (vMat == MAT_SOIL) depth = turf ? 0.045 : 0.080;
        else if (vMat >= MAT_SILVER && vMat <= MAT_GEM) depth = 0.016;
        else if (vMat == MAT_WOOD) depth = 0.040;
        if (hasHeight) depth = 0.22;
        depth *= PARALLAX_DEPTH * amount;
        vec2 localUV = (texcoord - org) * invExt;
        vec2 localFull = -vt.xy / vt.z * depth;                     // tile-normalized uv shift at deepest point
  #if defined PHOTO_MODE
        const int N0 = 96;
  #elif SHADOW_SAMPLES >= 12
        const int N0 = 30;
  #else
        const int N0 = 18;
  #endif
        int steps = hasHeight ? N0 : min(N0, 14);
        steps = int(mix(float(steps), float(steps) * 0.45, sq(vt.z)));
        float invSteps = 1.0 / float(steps);
        float jit = fract(texelFetch(noisetex, ivec2(gl_FragCoord.xy) & 255, 0).b + 0.61803399 * float(frameCounter & 255));
        float hPrev = 0.0, tPrev = 0.0, tHit = 0.0;
        if (hasHeight) {
            for (int i = 0; i <= steps; i++) {
                float t = (float(i) + jit * 0.8) * invSteps;
                float h = 1.0 - textureLod(normals, org + fract(localUV + localFull * t) * ext, 0.0).a;
                if (t >= h) {
                    float k = sat((h - t) / min((h - t) - (hPrev - tPrev), -1e-4));
                    tHit = mix(t, tPrev, k);
                    break;
                }
                hPrev = h; tPrev = t; tHit = t;
            }
            vec2 hitLocal = localUV + localFull * tHit;
            ltc = fract(hitLocal);
            tc = org + ltc * ext;
    #ifndef WORLD_NETHER
            vec3 Ls = normalize(mat3(gbufferModelViewInverse) * shadowLightPosition);
            vec3 lt = vec3(dot(Ls, gT), dot(Ls, gB), dot(Ls, gN));
            if (lt.z > 0.03 && tHit > 0.02) {
                vec2 localDl = lt.xy / max(lt.z, 0.12) * depth * tHit;
                float occ = 0.0;
      #ifdef PHOTO_MODE
                const int M = 24;
      #else
                const int M = 7;
      #endif
                const float INV_M = 1.0 / float(M);
                for (int i = 0; i < M; i++) {
                    float u = (float(i) + 0.3 + jit * 0.7) * INV_M;
                    float z = tHit * (1.0 - u);
                    float h = 1.0 - textureLod(normals, org + fract(hitLocal + localDl * u) * ext, 0.0).a;
                    occ = max(occ, (z - h) * (1.0 - u * 0.5));
                    if (occ >= 0.10) break;
                }
                relShadow = 1.0 - smoothstep(0.015, 0.10, occ);
            }
    #endif
        } else {
            float mean = dot(textureLod(gtexture, vSprite.xy, 4.0).rgb, vec3(0.30, 0.55, 0.15));
            ivec2 cI = ivec2(-9999);
            vec4 cH = vec4(0.0);
            for (int i = 0; i <= steps; i++) {
                float t = (float(i) + jit * 0.8) * invSteps;
                float h = sampleVanillaHeightCached(fract(localUV + localFull * t), tile, mean, cI, cH);
                if (t >= h) {
                    float k = sat((h - t) / min((h - t) - (hPrev - tPrev), -1e-4));
                    tHit = mix(t, tPrev, k);
                    break;
                }
                hPrev = h; tPrev = t; tHit = t;
            }
            vec2 hitLocal = localUV + localFull * tHit;
            ltc = fract(hitLocal);
            tc = org + ltc * ext;
    #ifndef WORLD_NETHER
            vec3 Ls = normalize(mat3(gbufferModelViewInverse) * shadowLightPosition);
            vec3 lt = vec3(dot(Ls, gT), dot(Ls, gB), dot(Ls, gN));
            if (lt.z > 0.03 && tHit > 0.02) {
                vec2 localDl = lt.xy / max(lt.z, 0.12) * depth * tHit;
                float occ = 0.0;
      #ifdef PHOTO_MODE
                const int M = 24;
      #else
                const int M = 7;
      #endif
                const float INV_M = 1.0 / float(M);
                for (int i = 0; i < M; i++) {
                    float u = (float(i) + 0.3 + jit * 0.7) * INV_M;
                    float z = tHit * (1.0 - u);
                    float h = sampleVanillaHeightCached(fract(hitLocal + localDl * u), tile, mean, cI, cH);
                    occ = max(occ, (z - h) * (1.0 - u * 0.5));
                    if (occ >= 0.10) break;
                }
                relShadow = 1.0 - smoothstep(0.015, 0.10, occ);
            }
    #endif
        }
    }
  #endif
#endif

#ifdef GB_TERRAIN
    bool tileSampled = false;
    vec3 cachedRelief = vec3(0.0);
#endif

#ifdef GB_UNTEXTURED
    vec4 albedo = vec4(glcolor.rgb, 1.0);
    if (glcolor.a < 0.05) discard;
    float vao = 1.0;
#else
  #ifdef GB_TERRAIN
    vec4 albedo = textureGrad(gtexture, tc, dx, dy);
    #ifndef GB_SOLID
    if (albedo.a < 0.1) discard;
    #endif
    #ifdef SMOOTH_TEXTURES
    // blend away the texel grid of low resolution textures when seen up close
    if (solidLook && tile.sz.x <= 32 && close01 > 0.0) {
        vec4 smCol;
        sampleSmoothAndRelief(ltc, tile, smCol, cachedRelief);
        tileSampled = true;
        albedo.rgb = mix(albedo.rgb, smCol.rgb, close01 * 0.88);
    }
    #endif
    float vao = glcolor.a;          // separateAo
  #else
    vec4 albedo = texture(gtexture, texcoord);
    if (albedo.a < 0.1) discard;
    float vao = 1.0;
  #endif
    albedo.rgb *= glcolor.rgb;
#endif
#ifdef GB_ENTITY
    albedo.rgb = mix(albedo.rgb, entityColor.rgb, entityColor.a);
#endif

    vec3 flatN = gN;
    if (!gl_FrontFacing && !matIsFoliage(vMat)) flatN = -flatN;
    vec3 N = flatN;
    int m = vMat;
    vec3 lin = toLinear(albedo.rgb);
    if (m == MAT_ICE) lin = iceAlbedo(lin);
    Material mt = autoMaterial(m, lin);
    float ao = vao;
#if defined GB_TERRAIN && defined WORLD_OVERWORLD
  #ifndef GB_SOLID
    // winter crowns are thin
    if (m == MAT_LEAVES && vKind == 0 && vSeason.z > 0.0 && min(glcolor.r, glcolor.g) - glcolor.b > 0.06) {
        vec2 q = floor(ltc * min(vec2(tile.sz), vec2(24.0)));
        if (hash12(q + floor(vScene.xz + cameraPosition.xz - gN.xz * 0.5 + 0.01) * 7.0 + floor(vScene.y + cameraPosition.y - gN.y * 0.5) * 3.0) < 0.40 * vSeason.z) discard;
    }
  #endif
  #if SEASONS != 0 && SEASONS != 3
    if (vKind == 0 && vSeason.x + vSeason.y + vSeason.z > 0.0 && min(glcolor.r, glcolor.g) - glcolor.b > 0.03) {
        vec3 sw = vScene + cameraPosition;
        float n1 = texture(noisetex, sw.xz * (1.0 / 37.0) + 0.37).r, n2 = texture(noisetex, sw.xz * (1.0 / 9.7) + sw.y * 0.031).g;
        lin = seasonTint(lin, glcolor.rgb, vSeason, m == MAT_LEAVES || m == MAT_VINE, n1, n2);
    }
  #endif
#endif
#ifdef GB_TERRAIN
    // blocks of other mods: the bright and colourful parts of a lamp shine
    if (vGlow > 0.0) mt.emission = max(mt.emission, sat(smoothstep(0.22, 0.72, luma(lin)) + (maxOf(lin) - minOf(lin)) * smoothstep(0.10, 0.45, maxOf(lin)) * 0.75) * vGlow);
    if (m == MAT_PLANT || m == MAT_PLANT_L || m == MAT_CROP) {
        // stems sit in each other's shade near the ground
        float root = sat((texcoord.y - vSprite.y + vSprite.w) / max(vSprite.w * 2.0, 1e-6));
        ao *= mix(0.95, 0.46, root * root);
        lin *= mix(0.96, 0.76, root);
    }
  #if defined WAVING_PLANTS && defined WORLD_OVERWORLD
    // bent grass shows its pale side: gusts run over a meadow as waves of light
    if (turf || m == MAT_PLANT || m == MAT_PLANT_U || m == MAT_PLANT_L || m == MAT_CROP)
        lin *= lmcoord.y > 0.75 ? 0.96 + 0.24 * windGust(vScene.xz + cameraPosition.xz) * smoothstep(0.75, 0.97, lmcoord.y) : 0.96;
  #endif
    if (m == MAT_LEAVES) {
        float cl = texture(noisetex, (vScene.xz + cameraPosition.xz + (vScene.y + cameraPosition.y) * vec2(0.7, 0.3)) * (1.0 / 6.1)).g;
        ao *= mix(0.60, 1.0, smoothstep(0.30, 0.62, cl));       // clumps and gaps in the crown
        lin *= mix(vec3(0.74, 0.80, 0.80), vec3(1.18, 1.08, 0.86), cl);
    }
#endif
    bool hasMap = false;
    float nmAlpha = 1.0;

#if defined LABPBR && !defined GB_UNTEXTURED && !defined GB_EMISSIVE
  #ifdef GB_TERRAIN
    vec4 nm = textureGrad(normals, tc, dx, dy);
  #else
    vec4 nm = texture(normals, tc);
  #endif
    nmAlpha = nm.a;
    vec2 nxy = nm.xy * 2.0 - 1.0;
    hasMap = nm.x + nm.y > 0.01 && dot(nxy, nxy) > 2.5e-4;
    if (hasMap) {
        nxy *= NORMAL_STRENGTH;
        vec3 tn = vec3(nxy, sqrt(max(1.0 - dot(nxy, nxy), 0.02)));
        vec3 T = normalize(vTangent.xyz - flatN * dot(vTangent.xyz, flatN));
        N = normalize(mat3(T, cross(T, flatN) * vTangent.w, flatN) * tn);
        ao *= mix(1.0, nm.z, 0.85);
    }
  #ifdef GB_TERRAIN
    labMaterial(textureGrad(specular, tc, dx, dy), mt);
    hasMap = packMap;
  #else
    hasMap = labMaterial(texture(specular, tc), mt) || hasMap;
  #endif
#endif

#ifdef GB_TERRAIN
    vec3 world = vScene + cameraPosition;
  #ifdef AUTO_RELIEF
    // relief, cavities and uneven polish guessed from the vanilla texture
    float relief = close01;
    if (!hasMap && relief > 0.0 && m < MAT_LIGHT0 && vSprite.z > 0.0 && (!matIsFoliage(m) || m == MAT_LEAVES)) {
        vec3 r;
        if (tileSampled) {
            r = cachedRelief;
        } else {
            vec4 dummyCol;
            sampleSmoothAndRelief(ltc, tile, dummyCol, r);
        }
        float amp = 0.120;
        if (m == MAT_LEAVES) amp = 0.200;
        else if (m == MAT_SOIL) amp = turf ? 0.085 : 0.160;
        else if (m == MAT_WOOD) amp = 0.120;
        else if (m >= MAT_SILVER && m <= MAT_GEM) amp = 0.030;
        else if (m == MAT_ICE) amp = 0.020;
        vec2 g = r.xy * amp * RELIEF_STRENGTH * relief;
        g /= 1.0 + length(g) * 0.55;
        vec3 T = normalize(vTangent.xyz - flatN * dot(vTangent.xyz, flatN));
        N = normalize(flatN - T * g.x - cross(T, flatN) * vTangent.w * g.y);
        vec4 mc = textureLod(gtexture, tc, 2.0);
        float cav = r.z - dot(mc.rgb, vec3(0.30, 0.55, 0.15));
        ao *= clamp(1.0 + cav * 2.4 * relief, 0.45, 1.0);
        mt.smoothness = clamp(mt.smoothness + cav * 0.45 * relief, 0.02, 0.96);
    }
  #endif
  #ifdef SMOOTH_TEXTURES
    // grain and small bumps finer than a 16 pixel texture can hold
    if (solidLook && !hasMap && !hiRes) {
        float near01 = sat(1.4 - viewDist * (1.0 / 18.0));
        if (near01 > 0.0 && tile.sz.x <= 32) {
            vec2 q = abs(flatN.y) > 0.5 ? world.xz : abs(flatN.x) > 0.5 ? world.zy : world.xy;
            bool polished = m == MAT_ICE || (m >= MAT_SILVER && m <= MAT_GEM);
            float k = (polished ? 0.25 : 1.0) * near01;
            const vec2 e = vec2(1.0 / 128.0, 0.0);
            float n0 = texture(noisetex, q * (1.0 / 1.31)).r;
            float nx = texture(noisetex, (q + e.xy) * (1.0 / 1.31)).r;
            float ny = texture(noisetex, (q + e.yx) * (1.0 / 1.31)).r;
            float f0 = texture(noisetex, q * (1.0 / 0.47) + 0.3).g;
            lin *= 1.0 + ((n0 - 0.5) * 0.55 + (f0 - 0.5) * 0.42) * k;
            vec2 g = vec2(nx - n0, ny - n0) * 2.6 * k * RELIEF_STRENGTH;
            vec3 a1 = abs(flatN.y) > 0.5 ? vec3(1.0, 0.0, 0.0) : abs(flatN.x) > 0.5 ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0);
            vec3 a2 = abs(flatN.y) > 0.5 ? vec3(0.0, 0.0, 1.0) : vec3(0.0, 1.0, 0.0);
            N = normalize(N - a1 * g.x - a2 * g.y);
            mt.smoothness = clamp(mt.smoothness + (f0 - 0.5) * 0.16 * k, 0.02, 0.96);
        }
    }
  #endif
  #if defined VOXEL_LIGHT && (defined SOFT_EDGES || defined WET_SHORES)
    // what surrounds this block: soften outer edges, darken inner corners, wet the waterline
    if (solidLook && viewDist < 46.0) {
        ivec3 n = ivec3(round(flatN));
        if (abs(n.x) + abs(n.y) + abs(n.z) == 1) {
            vec3 v = sceneToVoxel(vScene - flatN * 0.02);
            if (insideVoxel(v)) {
                ivec3 c = ivec3(floor(v));
                uint self = texelFetch(voxelIds, c, 0).r;
                if (self != 0u && !voxelPartial(self)) {
                    vec3 loc = v - vec3(c) - 0.5;
    #if defined SOFT_EDGES
                    bool needBlockFx = n.y >= 0 || 0.5 - abs(loc.x) < 0.30 || 0.5 - abs(loc.z) < 0.30;
    #else
                    bool needBlockFx = n.y >= 0;
    #endif
                    if (needBlockFx) {
                    float wob = texture(noisetex, (world.xz + world.y * 0.7) * (1.0 / 2.3)).r;
                    float shore = 0.0, swashWet = 0.0, swashFoam = 0.0;
                    float wEdge = 0.050 + 0.055 * wob;
    #if defined WET_SHORES && defined SHORE_WAVES
                    bool haveSwash = false;
                    vec2 swashR = vec2(0.0);
    #endif
                    for (int a = 0; a < 3; a++) {
                        if (n[a] != 0) continue;
                        float e = 0.5 - abs(loc[a]);
    #ifdef WET_SHORES
                        bool needShore = (n.y == 1);
    #else
                        const bool needShore = false;
    #endif
    #ifdef SOFT_EDGES
                        bool needInner = e < 0.30;
                        bool needOuter = e < wEdge;
    #else
                        const bool needInner = false;
                        const bool needOuter = false;
    #endif
                        if (!needShore && !needInner) continue;
                        ivec3 s = ivec3(0); s[a] = loc[a] > 0.0 ? 1 : -1;
                        bool frontSolid = false;
                        if (needInner) {
                            uint front = texelFetch(voxelIds, c + s + n, 0).r;
                            frontSolid = front != 0u && !voxelOpen(front);
                        }
                        uint side = 0u;
                        if (needShore || (needOuter && !frontSolid)) {
                            side = texelFetch(voxelIds, c + s, 0).r;
                        }
    #ifdef SOFT_EDGES
                        if (frontSolid) {
                            float k = sq(sat(1.0 - e * (1.0 / 0.30)));
                            ao *= 1.0 - 0.42 * k;
                            lin *= mix(vec3(1.0), vec3(0.72, 0.69, 0.64), k);
                        } else if (needOuter) {
                            bool sideOpen = side == 0u || voxelPartial(side) || ((side & 255u) < 20u && int(side & 255u) != MAT_ICE);
                            if (sideOpen) {
                                float k = sq(sat(1.0 - e / wEdge));
                                N = normalize(N + vec3(s) * k * 1.15);
                                lin *= 1.0 + 0.16 * k;
                            }
                        }
    #endif
    #ifdef WET_SHORES
                        if (needShore && (side & 255u) == 1u) {
                            shore = max(shore, smoothstep(0.95, 0.10, e + (wob - 0.5) * 0.9) * (turf ? 0.45 : 1.0));
      #ifdef SHORE_WAVES
                            // a thin sheet of water runs up the bank and slides back
                            if (lmcoord.y > 0.5 && !turf) {
                                if (!haveSwash) { swashR = swashReach(world.xz); haveSwash = true; }
                                if ((swashR.x > 0.0 || swashR.y > 0.0) && e < swashR.x + 0.28) {
                                    float ed = e + (texture(noisetex, world.xz * 0.9).g - 0.5) * 0.16;
                                    float sheet = smoothstep(0.03, -0.03, ed - swashR.x) * step(0.01, swashR.x);
                                    float foam = 0.0;
                                    if (swashR.y > 0.0) {
                                        if (abs(ed - swashR.x) < 0.20)
                                            foam = exp2(-sq((ed - swashR.x) * 26.0) * INV_LN2) * swashR.y * smoothstep(0.35, 0.62, texture(noisetex, world.xz * 1.7 + 0.2).r + 0.12);
                                        if (sheet > 0.0)
                                            foam = max(foam, sheet * swashR.y * 0.40 * smoothstep(0.52, 0.66, texture(noisetex, world.xz * 0.75 + swashR.x * 0.4).g));
                                    }
                                    swashWet = max(swashWet, sheet);
                                    swashFoam = max(swashFoam, foam);
                                }
                            }
      #endif
                        }
    #endif
                    }
    #ifdef WET_SHORES
                    if (n.y == 0) {
                        // vertical bank above water: damp up to an uneven line
                        uint fr = texelFetch(voxelIds, c + n, 0).r;
                        if ((fr & 255u) == 1u) shore = 1.0;
                        else {
                            uint dn = texelFetch(voxelIds, c + n - ivec3(0, 1, 0), 0).r;
                            if ((dn & 255u) == 1u) shore = smoothstep(0.75, 0.15, loc.y + 0.5 + (wob - 0.5) * 0.7);
                        }
                    }
                    if (shore > 0.0 && !isMetal(mt.f0)) {
                        lin *= mix(1.0, 0.50, shore);
                        mt.smoothness = mix(mt.smoothness, 0.74, shore * 0.85);
                        mt.f0 = max(mt.f0, 0.024);
                        if (swashWet > 0.0) {
                            lin *= mix(vec3(1.0), vec3(0.72, 0.80, 0.80), swashWet);
                            mt.smoothness = mix(mt.smoothness, 0.95, swashWet);
                            N = normalize(mix(N, flatN, swashWet * 0.9));
                        }
                        if (swashFoam > 0.0) {
                            lin = mix(lin, vec3(0.62, 0.66, 0.66), swashFoam * 0.36);
                            mt.smoothness = mix(mt.smoothness, 0.35, swashFoam);
                        }
                    }
    #endif
                    }
                }
            }
        }
    }
  #endif
  #ifdef SURFACE_VARIATION
    // broad, irregular patches so that tiled ground stops looking tiled
    float nat = matIsFoliage(m) || m == MAT_SOIL ? 1.0 : m == 0 ? 0.55 : m == MAT_WOOD || m == MAT_POLISH ? 0.30 : 0.0;
    if (hiRes || packMap) nat *= 0.55;
    if (nat > 0.0) {
        vec2 q = world.xz + world.y * vec2(0.63, 0.41);
        float v1 = texture(noisetex, q * (1.0 / 71.0)).r, v2 = texture(noisetex, q * (1.0 / 17.0) + 0.4).g, v3 = texture(noisetex, q * (1.0 / 4.3) + 0.7).r;
        float v = v1 * 0.42 + v2 * 0.34 + v3 * 0.24;
        lin *= mix(1.0, mix(0.58, 1.34, v), nat);
        lin *= mix(vec3(1.0), mix(vec3(1.10, 0.99, 0.82), vec3(0.93, 1.00, 1.03), smoothstep(0.30, 0.68, v1)), nat * 0.8);
        mt.smoothness = max(mt.smoothness - (v3 - 0.5) * 0.10 * nat, 0.02);
    }
  #endif
#endif
#if defined GB_TERRAIN && defined LAVA_DETAIL
    // lava: slabs of dark crust drift over a glowing melt
    if (m == 105) {
        bool flat1 = flatN.y > 0.5;
        float t = frameTimeCounter;
        vec2 q = flat1 ? world.xz * 0.115 : vec2(world.x + world.z, world.y * 0.45 + t * 0.35) * 0.16;
        vec2 fl = vec2(t * 0.0045, -t * 0.0031);
        float a = texture(noisetex, q * 0.31 + fl * 0.5).r;
        float b = texture(noisetex, q + fl + a * 0.10).g;
        float c = texture(noisetex, q * 3.1 - fl * 1.4 + b * 0.09).r;
        float h = a * 0.42 + b * 0.38 + c * 0.20;
        float crust = smoothstep(0.455, 0.560, h) * (flat1 ? 1.0 : 0.88);
        float edge = exp2(-sq((h - 0.470) * 34.0) * INV_LN2);              // hottest where the crust tears
        // thin glowing cracks inside the slabs (only needed on crust with h < 0.80 and c > 0.35)
        float vein = 0.0;
        if (crust > 0.0 && h < 0.80 && c > 0.35) {
            float v0 = texture(noisetex, q * 1.9 + fl * 0.8 + c * 0.05).r;
            vein = smoothstep(0.045, 0.0, abs(v0 - 0.5)) * smoothstep(0.35, 0.65, c) * smoothstep(0.80, 0.50, h);
        }
        vec3 melt = mix(vec3(0.86, 0.17, 0.020), vec3(1.00, 0.46, 0.10), sat(1.3 - h * 2.2 + (c - 0.5) * 1.2));
        lin = mix(melt * (0.75 + 0.5 * c), vec3(0.030, 0.021, 0.018) * (0.6 + 0.8 * c), crust);
        lin = mix(lin, vec3(1.00, 0.50, 0.14), edge * 0.55);
        mt.emission = mix(mix(0.62, 1.0, sat(1.5 - h * 2.4)), 0.022, crust);
        mt.emission = max(mt.emission, max(edge * 0.85, vein * 0.42 * crust));
        lin = mix(lin, vec3(0.95, 0.30, 0.05), vein * crust * 0.8);
        mt.smoothness = mix(0.30, 0.42, crust);
        mt.f0 = 0.04;
        if (flat1) {
            if (crust > 0.0) {
                float hx = texture(noisetex, (q + vec2(0.012, 0.0)) * 3.1 - fl * 1.4 + b * 0.09).r;
                float hz = texture(noisetex, (q + vec2(0.0, 0.012)) * 3.1 - fl * 1.4 + b * 0.09).r;
                N = normalize(vec3((c - hx) * 2.4 * crust, 1.0, (c - hz) * 2.4 * crust));
            } else {
                N = vec3(0.0, 1.0, 0.0);
            }
        }
        relShadow = 1.0;
    }
#endif
#ifdef NATURAL_ALBEDO
    // Vanilla textures reflect more light and colour than real wood, soil and plants
    if (!isMetal(mt.f0) && m < MAT_LIGHT0 && mt.emission < 0.05) {
  #ifdef GB_TERRAIN
        float own = hiRes || packMap ? 0.35 : 1.0;          // detailed packs are already close to real values
  #else
        float own = 1.0;
  #endif
        lin = naturalAlbedo(lin, own);
    }
#endif

#ifdef GB_EMISSIVE
    // Written as light, not as a surface: depending on the version, the game draws bolts and beams after the lighting pass
    if (glcolor.a < 0.6) discard;           // the faint shell around a beacon beam
    {
        vec3 c = lin / max(maxOf(lin), 0.05) * (0.35 + 0.65 * maxOf(lin)) * 2.3 * EMISSION_STRENGTH;
        outScene = vec4(c, 15.0 + 0.98);
        outAlbedo = vec4(0.0, 0.0, 0.0, (float(MAT_EMISSIVE) + 0.25) / 255.0);
        outNormal = vec4(encodeNormal(flatN), pack2x8(encodeNormal(flatN)), pack2x8(lmcoord));
        outMaterial = vec4(0.0, 0.04, 0.0, 0.0);
        return;
    }
#endif
#ifdef GB_ENTITY
    if (entityId == 10001) mt.emission = 1.0;
#endif

#if defined GB_TERRAIN && !defined WORLD_NETHER && !defined WORLD_END
    // rain: darken porous blocks, pool water in the hollows
  #ifdef SNOW_COVER
    float wet = biome_precipitation != 1 ? 0.0 : wetness * smoothstep(0.86, 0.97, lmcoord.y);
  #else
    float wet = biome_precipitation == 0 ? 0.0 : wetness * smoothstep(0.86, 0.97, lmcoord.y);
  #endif
    if (wet > 0.001 && !isMetal(mt.f0)) {
        float porous = mt.porosity * (1.0 - mt.smoothness * 0.7);
        float up = smoothstep(0.55, 0.95, flatN.y);
        vec3 w = world;
        float pud = 0.0;
  #ifdef RAIN_PUDDLES
        if (up > 0.0 && !matIsFoliage(m)) {
            float n = texture(noisetex, w.xz * (1.0 / 46.0)).r * 0.65 + texture(noisetex, w.xz * (1.0 / 13.0)).g * 0.35;
            pud = smoothstep(0.50, 0.60, n + wet * 0.10 - 0.04) * up;
    #ifdef LABPBR
            // water gathers in the hollows of the height map first (reuses nm.a from above)
            if (hasHeight) pud = smoothstep(0.02, 0.10, pud * 1.05 - nmAlpha * 0.75 + 0.20 * pud);
    #endif
        }
  #endif
        lin *= mix(1.0, 0.52, wet * porous * 0.85);
        mt.smoothness = mix(mt.smoothness, mix(0.62, 0.97, pud), wet * mix(0.45, 1.0, up));
        mt.f0 = max(mt.f0, 0.022);
        if (pud > 0.0) N = normalize(mix(N, flatN, pud * wet * 0.95));
    }
  #ifdef FOOTPRINTS
    // steps in built snow (settled snow checks footprints lazily only when s > 0 below)
    if (vKind == 2 && flatN.y > 0.5 && viewDist < 17.0 && !matIsFoliage(m)) {
        vec3 step3 = trackShapeFast(world, vTrackNow) * smoothstep(17.0, 13.0, viewDist);
        if (step3.z > 0.0) {
            N = normalize(N + vec3(step3.x, 0.0, step3.y) * 0.062);
            lin *= mix(vec3(1.0), vec3(0.60, 0.66, 0.76), step3.z);
            ao *= 1.0 - 0.42 * step3.z;
        }
    }
  #endif
  #ifdef SNOW_COVER
    // snow settles on everything that faces the open sky: hollows first, edges last
    if (vSnow > 0.004 && lmcoord.y > 0.90 && m != 105 && !(m >= MAT_LIGHT0 && mt.emission > 0.3)) {
        float open1 = smoothstep(0.90, 0.985, lmcoord.y);
        float s = 0.0;
        if (abs(flatN.y) < 0.3 && !matIsFoliage(m)) {
            // a little sticks to the windward sides
            float wind = smoothstep(0.1, 0.9, dot(flatN, vec3(-0.93, 0.0, -0.36)));
            if (wind > 0.0) {
                vec2 q = abs(flatN.x) > 0.5 ? world.zy : world.xy;
                float ns = texture(noisetex, q * (1.0 / 5.3)).r * 0.45 + texture(noisetex, q * (1.0 / 1.1)).g * 0.55;
                s = smoothstep(0.70, 0.86, vSnow * 0.42 + ns * 0.72) * open1 * 0.50 * wind;
            }
        } else {
            float up = matIsFoliage(m) && m != MAT_LEAVES ? 0.45 * sat(1.0 - (texcoord.y - vSprite.y + vSprite.w) / max(vSprite.w * 2.0, 1e-6)) : smoothstep(0.35, 0.80, flatN.y);
            if (up > 0.0) {
                float n = texture(noisetex, world.xz * (1.0 / 9.0)).r * 0.55 + texture(noisetex, world.xz * (1.0 / 1.9) + world.y * 0.13).g * 0.45;
                float cav = hasHeight ? (0.5 - nmAlpha) * 0.5 : 0.0;
                s = smoothstep(0.0, 0.16, vSnow * 1.25 + cav - n * 1.05 + 0.02) * up * open1;
            }
        }
        if (s > 0.0) {
            vec2 e = vec2(1.0 / 40.0, 0.0), q = world.xz * (1.0 / 2.6);
            float h0 = texture(noisetex, q).g, hx = texture(noisetex, q + e.xy).g, hy = texture(noisetex, q + e.yx).g;
            vec3 sn = normalize(flatN * 1.0 + vec3(h0 - hx, 0.0, h0 - hy) * 1.1);
            float fine = texture(noisetex, world.xz * 1.9 + world.y).r;
            lin = mix(lin, vec3(0.74, 0.79, 0.86) * (0.90 + 0.14 * fine), s);
            N = normalize(mix(N, sn, s));
            mt.smoothness = mix(mt.smoothness, 0.26 + 0.10 * fine, s);
            mt.f0 = mix(mt.f0, 0.03, s);
            mt.sss = mix(mt.sss, 0.30, s);
            mt.emission *= 1.0 - s;
            relShadow = mix(relShadow, 1.0, s);
    #ifdef FOOTPRINTS
            if (vKind != 2 && flatN.y > 0.5 && viewDist < 17.0 && !matIsFoliage(m)) {
                vec3 step3 = trackShapeFast(world, vTrackNow) * smoothstep(17.0, 13.0, viewDist);
                if (step3.z > 0.0) {
                    N = normalize(N + vec3(step3.x, 0.0, step3.y) * 0.062 * s);
                    lin *= mix(vec3(1.0), vec3(0.54, 0.59, 0.67), step3.z * s);      // pressed thin, the ground shows through
                    ao *= 1.0 - 0.42 * step3.z * s;
                }
            }
    #endif
        }
    }
  #endif
#endif

    vec2 light = lmcoord;
#if defined GB_TERRAIN && !defined VOXEL_LIGHT
    // Without the traced light, judge its direction from how fast the light level changes
    // along the surface: steep change means it only grazes this wall, so it counts less.
    if (light.x > 0.02 && light.x < 0.97 && !matIsFoliage(m) && abs(gN.y) < 0.5) {      // floors and ceilings would show the block under a torch as a square
        vec3 px = dFdx(vScene), py = dFdy(vScene);
        vec3 r1 = cross(py, gN), r2 = cross(gN, px);
        vec3 g = (r1 * dFdx(lmcoord.x) + r2 * dFdy(lmcoord.x)) / (abs(dot(px, r1)) + 1e-9);
        float s = sat(length(g) * 15.0);
        light.x *= mix(0.74, 1.0, sqrt(1.0 - s * s * 0.96));
    }
#endif

#ifdef GB_TERRAIN
    float aoRelief = floor(sat(relShadow) * 15.0 + 0.5) + sat(ao) * 0.98;
#else
    float aoRelief = 15.0 + sat(ao) * 0.98;
#endif
#if defined GB_BLOCK || defined GB_ENTITY
    if (all(lessThan(abs(glcolor.rgb - vec3(0.075, 0.15, 0.20)), vec3(0.006)))) {      // the colour Iris paints portals to the End with
        outScene = vec4(endWindow(normalize(vScene), gN, vScene + cameraPosition), aoRelief);
        outAlbedo = vec4(0.0, 0.0, 0.0, 0.25 / 255.0);
        outNormal = vec4(encodeNormal(flatN), pack2x8(encodeNormal(flatN)), pack2x8(light));
        outMaterial = vec4(0.0, 0.04, 0.0, 0.0);
        return;
    }
#endif
    outScene = vec4(0.0, 0.0, 0.0, aoRelief);
    outAlbedo = vec4(toSRGB(lin), (float(m) + 0.25) / 255.0);
    outNormal = vec4(encodeNormal(N), pack2x8(encodeNormal(flatN)), pack2x8(light));
    outMaterial = vec4(mt.smoothness, mt.f0, sat(mt.emission), sat(mt.sss));
}
#endif
