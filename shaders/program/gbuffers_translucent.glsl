// Water, glass, ice and other translucent surfaces, shaded forward after deferred.
#include "/lib/settings.glsl"
#include "/lib/uniforms.glsl"
#include "/lib/common.glsl"
#include "/lib/space.glsl"
#include "/lib/materials.glsl"
#include "/lib/skymap.glsl"
#include "/lib/weather.glsl"

#ifdef VSH
out vec2 texcoord;
out vec2 lmcoord;
out vec4 glcolor;
out vec3 vNormal;
out vec4 vTangent;
out vec3 vScene;
flat out int vMat;
flat out vec3 vDirect, vCloud, vPX, vNX, vPY, vNY, vPZ, vNZ;
flat out vec3 vLightDir;
flat out vec4 vCloudP;

in vec4 at_tangent;
#ifdef GB_TERRAIN
in vec4 mc_Entity;
#endif
flat out float vPane;    // how much rain reaches this pane, on either side
#if defined RAINY_WINDOWS && defined GB_TERRAIN && defined WORLD_OVERWORLD
in vec4 at_midBlock;
  #ifdef VOXEL_LIGHT
#include "/lib/voxel.glsl"
uniform usampler3D voxelIds;
// Is the cell free, with nothing above it?
float rainAbove(ivec3 c) {
    for (int i = 1; i < 26 && c.y + i < VOXEL_SIZE.y; i++) if (!voxelSeeThrough(texelFetch(voxelIds, c + ivec3(0, i, 0), 0).r)) return 0.0;
    return 1.0;
}
float rainFalls(ivec3 c) { return voxelOpen(texelFetch(voxelIds, c, 0).r) ? rainAbove(c) : 0.0; }
// Wind drives some of it under narrow eaves
float rainSide(ivec3 c, ivec3 n) {
    ivec3 p1 = c + n;
    if (!voxelOpen(texelFetch(voxelIds, p1, 0).r)) return 0.0;
    if (rainAbove(p1) > 0.0) return 1.0;
    return 0.72 * rainFalls(c + n * 2);
}
  #endif
#endif

void main() {
    texcoord = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    lmcoord  = sat(((gl_TextureMatrix[1] * gl_MultiTexCoord1).xy - 0.03125) / 0.9375);
    glcolor  = gl_Color;
    vMat = 0;
#ifdef GB_TERRAIN
    vMat = mc_Entity.x >= 10000.0 ? int(mc_Entity.x + 0.5) - 10000 : 0;
#endif
    vec3 view = (gl_ModelViewMatrix * gl_Vertex).xyz;
    vScene = viewToScene(view);
    vNormal = normalize(dirToScene(gl_NormalMatrix * gl_Normal));
    vTangent = vec4(normalize(dirToScene(gl_NormalMatrix * at_tangent.xyz) + vec3(1e-6)), at_tangent.w < 0.0 ? -1.0 : 1.0);
    vPane = 0.0;
#if defined RAINY_WINDOWS && defined GB_TERRAIN && defined WORLD_OVERWORLD
    if (wetness > 0.01 && matIsGlass(vMat) && biome_precipitation == 1 && dot(vScene, vScene) < 2304.0) {
        vPane = smoothstep(0.80, 0.95, lmcoord.y);
  #ifdef VOXEL_LIGHT
        vec3 v = sceneToVoxel(vScene + at_midBlock.xyz / 64.0);
        ivec3 n = ivec3(round(vNormal));
        if (all(greaterThan(v, vec3(2.0))) && all(lessThan(v, vec3(VOXEL_SIZE) - 2.0))) {
            ivec3 vc = ivec3(floor(v));
            if (n.y != 0) vPane = rainFalls(vc + ivec3(0, 1, 0));
            else { float p1 = rainSide(vc, n); vPane = p1 >= 1.0 ? 1.0 : max(p1, rainSide(vc, -n)); }
        }
  #endif
        vPane *= max(rainStrength, wetness * 0.8);
    }
#endif
    LightEnv e = fetchLightEnv();
    vDirect = e.direct; vCloud = e.cloud;
    vPX = e.px; vNX = e.nx; vPY = e.py; vNY = e.ny; vPZ = e.pz; vNZ = e.nz;
    vLightDir = lightDirScene();
    float oc = overcastBase();
    float covC = mix(CLOUD_COVERAGE * (1.0 - 0.34 * oc), 0.95, rainStrength);
    vCloudP = vec4(vec2(0.86, 0.35) * frameTimeCounter * 5.0 * CLOUD_SPEED, 0.86 - covC * 0.80, oc);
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
flat in float vPane;
flat in vec3 vDirect, vCloud, vPX, vNX, vPY, vNY, vPZ, vNZ;
flat in vec3 vLightDir;
flat in vec4 vCloudP;

uniform sampler2D gtexture;
uniform sampler2D normals;
uniform sampler2D specular;
uniform sampler2D noisetex;
uniform sampler2D colortex4;
uniform sampler2D depthtex1;

#include "/lib/lighting.glsl"
#include "/lib/shadow.glsl"
#include "/lib/water.glsl"
#include "/lib/clouds.glsl"
#include "/lib/ssr.glsl"
#define VOXEL_SAMPLING
#include "/lib/voxel.glsl"
#if defined VOXEL_LIGHT && defined GB_TERRAIN
  #ifdef WATER_RIPPLES
#define RIPPLE_SAMPLING
#include "/lib/ripples.glsl"
  #endif
  #ifdef SHORE_WAVES
#include "/lib/swash.glsl"
uniform usampler3D voxelIds;
#define HAVE_VOXEL_IDS
// x: horizontal distance to the nearest bank (9 when none within 2 blocks or in narrow ditches), y: openness
vec2 bankDistance(vec3 scene) {
    vec3 v = sceneToVoxel(scene - vec3(0.0, 0.3, 0.0));
    if (!insideVoxel(v)) return vec2(9.0, 1.0);
    ivec3 c = ivec3(floor(v));
    vec2 f = fract(v.xz) - 0.5;
    float d2 = 4.0;
    int solid = 0;
    uint deferMask = 0u, bit = 1u;
    for (int z = -2; z <= 2; z++) {
        float qz = max(abs(float(z) - f.y) - 0.5, 0.0);
        float qz2 = qz * qz;
        for (int x = -2; x <= 2; x++) {
            float qx = max(abs(float(x) - f.x) - 0.5, 0.0);
            float cand2 = qx * qx + qz2;
            if (cand2 >= 4.0) {
                deferMask |= bit;
            } else {
                uint raw = texelFetch(voxelIds, c + ivec3(x, 0, z), 0).r;
                if (!voxelOpen(raw)) {
                    solid++;
                    if (solid >= 18) return vec2(9.0, 0.0);
                    d2 = min(d2, cand2);
                }
            }
            bit <<= 1u;
        }
    }
    if (d2 >= 4.0) return vec2(9.0, 1.0);
    while (deferMask != 0u) {
        int idx = findLSB(deferMask);
        deferMask &= deferMask - 1u;
        int z = idx / 5 - 2;
        int x = idx - (z + 2) * 5 - 2;
        uint raw = texelFetch(voxelIds, c + ivec3(x, 0, z), 0).r;
        if (!voxelOpen(raw)) {
            solid++;
            if (solid >= 18) return vec2(9.0, 0.0);
        }
    }
    return vec2(sqrt(d2), float(25 - solid) * 0.04);
}
  #endif
#endif
#include "/lib/blocklight.glsl"
#if defined VOXEL_REFLECTIONS && defined GB_TERRAIN
#define RAY_TEXTURED
#define RAY_ATLAS gtexture
#include "/lib/raytrace.glsl"
#include "/lib/rayreflect.glsl"
#endif

/* RENDERTARGETS: 0,11 */
layout(location = 0) out vec4 outScene;
layout(location = 1) out vec4 outMark;       // glass: the passes after this one look through it, see seendepth.glsl
#ifdef RAINY_WINDOWS
#include "/lib/raindrops.glsl"
#endif

float quickShadowNoCloud(vec3 scene, vec3 n, vec3 L, float sky) {
    vec3 baseNdc = sceneToShadow(scene);
    vec3 ndc = sceneToShadow(scene + shadowNormalOffsetFromNdc(baseNdc.xy, n, L));
    float f = openSky(sky, 0.88, 0.96);
    float k = 1.0 - smoothstep(0.86, 0.98, length(ndc.xy));
    return mix(f, k > 0.0 ? shadowBilinear(ndc) : f, k);
}

vec3 reflectionColor(vec3 view, float sceneY, vec3 Rv, vec3 Rs, float dither, LightEnv env, float sky, CloudParams cp, bool useSSR) {
    vec3 h = useSSR ? traceSSR(depthtex1, view, Rv, dither, SSR_STEPS) : vec3(0.0);
    if (h.z > 0.0 && Rs.y > 0.0) {
        // the depth buffer has no water in it: ignore hits on the bed below the surface
        float y = viewToScene(screenToView(h.xy, textureLod(depthtex1, rt(h.xy), 0.0).r)).y;
        h.z *= smoothstep(-0.6, -0.1, y - sceneY);
    }
    if (h.z >= 0.999) return min(textureLod(colortex4, rt(h.xy), 0.0).rgb, vec3(24.0));
    vec4 vox = vec4(0.0);
#if defined VOXEL_REFLECTIONS && defined GB_TERRAIN
    vox = rayReflectionFast(vScene + Rs * 0.03 + vec3(0.0, 0.02, 0.0), Rs, dither, 0.0016, env, vLightDir, cp);
#endif
    vec3 e = vec3(0.0);
    if (vox.a < 0.999) {
#ifdef WORLD_OVERWORLD
        float skyV = smoothstep(0.35, 0.92, sky);
        if (skyV > 0.0) e = skyCloudy(vec3(Rs.x, max(Rs.y, 0.004), Rs.z)) * skyV;
        if (skyV < 1.0) e += ambientFrom(env, Rs) * 0.06 * sky * (1.0 - skyV);
#else
        e = skyClear(Rs) * 0.8;
#endif
#if defined VOXEL_REFLECTIONS
        if (h.z <= 0.0) {
            vec3 k = ssrTail(depthtex1, view, Rv);
            if (k.z > 0.0) e = mix(e, min(textureLod(colortex4, rt(k.xy), 0.0).rgb, vec3(24.0)), k.z * smoothstep(0.36, 0.10, Rs.y));
        }
        if (vox.a > 0.0) e = mix(e, vox.rgb, vox.a);
#endif
    } else {
        e = vox.rgb;
    }
    if (h.z > 0.0) e = mix(e, min(textureLod(colortex4, rt(h.xy), 0.0).rgb, vec3(24.0)), h.z);
    return e;
}

float thick0F(float zb, float d) { return max(linearDepth(zb) - d, 0.0); }

void main() {
    if (offRegion()) discard;
    vec4 tex = texture(gtexture, texcoord);
    int m = vMat;
#if defined RAINY_WINDOWS && defined GB_TERRAIN
    if (m != MAT_WATER && !matIsGlass(m) && tex.a * glcolor.a < 0.02) discard;
#else
    if (m != MAT_WATER && tex.a * glcolor.a < 0.02) discard;
#endif
    outMark = vec4(matIsGlass(m) ? 1.0 : 0.0, 0.0, matIsGlass(m) ? 1.0 : 0.0, 1.0);

    vec2 uv = gl_FragCoord.xy * pixelSize;
    vec3 view = sceneToView(vScene);
    vec3 V = normalize(-dirToScene(view));
    float dist = length(view);
    float dither = ignT(gl_FragCoord.xy, frameCounter);
    vec3 L = vLightDir;
    LightEnv env = LightEnv(vDirect, vCloud, vPX, vNX, vPY, vNY, vPZ, vNZ);
    CloudParams cp = CloudParams(vCloudP.xy, vCloudP.z, vCloudP.w, frameTimeCounter * 1.2 * CLOUD_SPEED);
    vec3 fN = normalize(vNormal);
    bool below = dot(fN, V) < 0.0;
    vec3 world = vScene + cameraPosition;

    if (m == MAT_WATER) {
        // ───── water ─────
        vec3 N = fN;
        if (fN.y > 0.5) {
            N = waterNormal(world.xz, dist, V, 2.0 / (gbufferProjection[1].y * viewSize.y));
            if (rainStrength > 0.01 && lmcoord.y > 0.86 && dist < 24.0 && biome_precipitation == 1) {
                vec2 r = rainRipples(world.xz) * 0.16 * rainStrength * (1.0 - dist * (1.0 / 24.0));
                N = normalize(N + vec3(r.x, 0.0, r.y));
            }
#if defined VOXEL_LIGHT && defined GB_TERRAIN && defined WATER_RIPPLES
            if (dist < 16.0) {
                vec3 rp = ripples(vScene);
                N = normalize(N - vec3(rp.x, 0.0, rp.y) * 1.8);
            }
#endif
            // keep the reflected ray above the surface at grazing angles
            float g = dot(N, below ? -V : V);
            if (g < 0.03) N = normalize(N + (below ? -V : V) * (0.03 - g));
        } else if (fN.y > -0.5) {
            vec2 p = abs(fN.x) > 0.5 ? world.zy : world.xy;
            vec3 w = waterWaves(p * 1.4 + vec2(0.0, frameTimeCounter * 1.2), 4);
            vec3 T = normalize(cross(vec3(0.0, 1.0, 0.0), fN));
            N = normalize(fN - T * w.y * 0.9 - vec3(0.0, w.z * 0.9, 0.0));
        }
        if (below) N = -N;
        vec3 Nv = dirToView(N);

        float skyL = skyLightCurve(lmcoord.y);
        float sh = 0.0;
        float cSh = 1.0;
        bool hasDirect = dot(env.direct, vec3(1.0)) > 1e-6;
#ifndef WORLD_NETHER
        if (hasDirect) {
            cSh = cloudShadowFast(world, L, cp);
            sh = quickShadowNoCloud(vScene, fN, L, lmcoord.y) * cSh;
        }
#endif

        // what lies behind the surface
        float zb = texelFetch(depthtex1, ivec2(gl_FragCoord.xy), 0).r;
        vec2 ruv = uv;
        float sceneD = linearDepth(gl_FragCoord.z);
        float behind = linearDepth(zb);
#ifdef WATER_REFRACTION
        float thick0 = max(behind - sceneD, 0.0);
        vec2 off = (Nv.xy - dirToView(below ? -fN : fN).xy) * 0.42 * sat(thick0 * 0.35) / (1.0 + sceneD * 0.10);
        ruv = uv + off * vec2(1.0 / aspectRatio, 1.0) * gbufferProjection[1].y * 0.6;
        ruv = clamp(ruv, pixelSize, 1.0 - pixelSize);
        float zr = textureLod(depthtex1, rt(ruv), 0.0).r;
        if (zr < gl_FragCoord.z) { ruv = uv; zr = zb; }
        zb = zr; behind = linearDepth(zb);
#endif
        vec3 back = textureLod(colortex4, rt(ruv), 0.0).rgb;
        vec3 ext = waterExtinction();

        float nv = sat(dot(N, V));
        float F = 0.02 + 0.98 * pow5(1.0 - nv);
        vec3 col;

        if (!below) {
            float cosD = max(dot(-V, dirToScene(vec3(0.0, 0.0, -1.0))), 0.15);
            float rawThick = max(behind - sceneD, 0.0);
            float thick = zb >= 1.0 ? 60.0 : rawThick / cosD;
            vec3 T = exp(-ext * thick);
            float ph = phaseHG(dot(-V, L), 0.45) * 0.7 + 0.03;
            // sunlight inside the water: probe the shadow along the refracted ray (hoisted cloudShadow & linear shadow proj)
            float shV = 0.0;
  #ifndef WORLD_NETHER
            if (hasDirect) {
                if (thick < 0.05) {
                    shV = sh;
                } else {
                    vec3 rd = refract(-V, N, 0.75);
                    float reach = min(thick, 7.0);
                    vec3 pStart = vScene - vec3(0.0, 0.05, 0.0);
                    vec3 baseNdc = sceneToShadow(pStart);
                    vec3 nOff = shadowNormalOffsetFromNdc(baseNdc.xy, vec3(0.0, 1.0, 0.0), L);
                    vec3 ndc0 = sceneToShadow(pStart + nOff);
                    vec3 ndcD = sceneToShadow(pStart + nOff + rd * reach) - ndc0;
                    float fOpen = openSky(lmcoord.y, 0.88, 0.96);
                    for (int i = 0; i < 2; i++) {
                        float t = (float(i) + dither) * 0.5;
                        vec3 ndc = ndc0 + ndcD * (t * t);
                        float k = 1.0 - smoothstep(0.86, 0.98, length(ndc.xy));
                        shV += mix(fOpen, k > 0.0 ? shadowBilinear(ndc) : fOpen, k);
                    }
                    shV *= cSh * 0.5;
                }
            }
  #endif
            vec3 inL = env.direct * shV * ph * exp(-ext * thick * 0.35) * 1.9 + env.py * skyL * 0.42;
            inL += blockLight(lmcoord.x, vScene, fN) * 0.05;
            vec3 scat = WATER_SCATTER / (WATER_ABSORB + WATER_SCATTER) * inL;
            col = back * T + scat * (1.0 - T);
            // thin broken foam where the water runs out (only fetch noise near shore where thick0 < 0.58)
            if (fN.y > 0.5 && rawThick < 0.58) {
                float fn = textureLod(noisetex, world.xz * (1.0 / 5.5) + vec2(frameTimeCounter * 0.010, 0.0), 0.0).r * 0.6
                         + textureLod(noisetex, world.xz * (1.0 / 1.7) - vec2(0.0, frameTimeCounter * 0.016), 0.0).g * 0.4;
                float lap = 0.5 + 0.5 * sin(frameTimeCounter * 0.9 + fn * 9.0 + world.x * 0.12 + world.z * 0.17);
                float foam = smoothstep(0.30 + 0.16 * lap, 0.02, rawThick * 0.8) * smoothstep(0.44, 0.62, fn);
                col = mix(col, (env.py * skyL + env.direct * sh * sat(L.y) * (1.0 / PI)) * 0.42, foam * 0.36);
            }
#if defined VOXEL_LIGHT && defined GB_TERRAIN && defined SHORE_WAVES
            // small waves travelling to the bank, broken into lace
            if (fN.y > 0.5 && dist < 28.0 && lmcoord.y > 0.5) {
                vec2 bank = bankDistance(vScene);
                float bd = bank.x;
                if (bd < 2.0 && bank.y > 0.30) {
                    vec2 fr = swashFront(world.xz);
                    if (fr.y > 0.0 || bd < 0.32) {
                        float wob = textureLod(noisetex, world.xz * 0.55, 0.0).g, lace = textureLod(noisetex, world.xz * 1.35 + vec2(wob, -wob) * 0.12, 0.0).r;
                        float dd = bd + (wob - 0.5) * 0.42 - fr.x;
                        float crestF = exp2(-sq(dd * (dd < 0.0 ? 13.0 : 6.5)) * INV_LN2);
                        float trail = step(0.0, dd) * exp2(-dd * (2.6 * INV_LN2)) * 0.55;
                        float foam = (crestF * smoothstep(0.30, 0.55, lace) + trail * smoothstep(0.47, 0.62, lace)) * fr.y;
                        foam += smoothstep(0.22, 0.0, bd + (wob - 0.5) * 0.2) * smoothstep(0.42, 0.60, lace) * 0.30;
                        foam *= smoothstep(28.0, 16.0, dist) * smoothstep(0.30, 0.72, bank.y);      // no surf in ditches and ponds
                        col = mix(col, (env.py * skyL + env.direct * sh * sat(L.y) * (1.0 / PI)) * 0.62, sat(foam) * 0.44);
                    }
                }
            }
#endif
            // sun shining through the back of a wave
            float crest = sat(1.0 - N.y) * 3.0;
            col += env.direct * sh * vec3(0.05, 0.24, 0.22) * crest * pow4(sat(dot(-V, L))) * 0.05;
        } else {
            // seen from underneath: bright window straight up, mirror beyond it
            float eta = 1.333;
            float k = 1.0 - eta * eta * (1.0 - nv * nv);
            if (k > 0.0) {
                vec3 rd = normalize(refract(-V, N, eta) + vec3(0.0, 1e-4, 0.0));
                float ct = sqrt(k);
                F = 0.02 + 0.98 * pow5(1.0 - ct);
                col = zb >= 1.0 ? skyCloudy(vec3(rd.x, max(rd.y, 0.01), rd.z)) * smoothstep(0.2, 0.9, lmcoord.y) : back;
            } else { F = 1.0; col = vec3(0.0); }
        }

        vec3 Rv = reflect(-dirToView(V), Nv);
        vec3 Rs = dirToScene(Rv);
        vec3 refl;
        if (below) {
            refl = env.py * diveLight(lmcoord.y) * vec3(0.050, 0.125, 0.135);
            vec3 h = traceSSR(depthtex1, view, Rv, dither, SSR_STEPS / 2);
            if (h.z > 0.0) refl = mix(refl, textureLod(colortex4, rt(h.xy), 0.0).rgb * 0.7, h.z);
        } else {
            refl = reflectionColor(view, vScene.y, Rv, Rs, dither, env, lmcoord.y, cp, true);
        }
        col = mix(col, refl, F);

        // sun and moon glitter; distant waves are finer than a pixel, so widen the lobe
        if (!below && sh > 0.0) {
            float nlW = dot(N, L);
            if (nlW > 0.0) {
                float a = mix(0.0045, 0.030, sat(dist * (1.0 / 90.0))) + rainStrength * 0.02;
                vec3 H = normalize(V + L);
                float D = min(specGGXFast(sat(dot(N, H)), nlW, nv, a), 900.0);
                col += env.direct * sh * D * (0.02 + 0.98 * pow5(1.0 - sat(dot(V, H)))) * 0.9;
            }
        }

        outScene = vec4(max(col, vec3(0.0)), 1.0);
        return;
    }

    // ───── glass, ice, slime, portals, translucent entities ─────
    vec4 c = tex * vec4(glcolor.rgb, glcolor.a);
#ifdef GB_TERRAIN
    c.a = tex.a;                              // vertex alpha holds the block AO
#endif
    vec3 albedo = toLinear(c.rgb);
    if (m == MAT_ICE) albedo = iceAlbedo(albedo);
    vec3 N = below ? -fN : fN;
    Material mt = autoMaterial(m, albedo);
    if (matIsGlass(m)) { mt.smoothness = 0.94; mt.f0 = 0.04; }
    if (m == MAT_SLIME) { mt.smoothness = 0.80; mt.f0 = 0.04; }
#if defined AUTO_LIGHTS && defined GB_TERRAIN
    if (m == 0) { mt.smoothness = 0.90; mt.f0 = 0.04; }        // glass and liquids of other mods
#endif
#if defined LABPBR && defined GB_TERRAIN
    vec4 nm = texture(normals, texcoord);
    vec2 nxy = (nm.xy * 2.0 - 1.0) * NORMAL_STRENGTH;
    if (nm.x + nm.y > 0.01 && dot(nxy, nxy) > 2.5e-4) {
        vec3 T = normalize(vTangent.xyz - N * dot(vTangent.xyz, N));
        N = normalize(mat3(T, cross(T, N) * vTangent.w, N) * vec3(nxy, sqrt(max(1.0 - dot(nxy, nxy), 0.02))));
    }
    labMaterial(texture(specular, texcoord), mt);
#endif

    float sh = 0.0;
#ifndef WORLD_NETHER
    if (dot(env.direct, vec3(1.0)) > 1e-6) {
        sh = quickShadowNoCloud(vScene, below ? -fN : fN, L, lmcoord.y) * cloudShadowFast(world, L, cp);
    }
#endif
#ifdef WORLD_OVERWORLD
    float skyL = skyLightCurve(lmcoord.y);
#else
    float skyL = 1.0;
#endif
    vec3 amb = ambientFrom(env, N);
#ifdef WORLD_OVERWORLD
    amb *= isEyeInWater == 1 ? diveLight(lmcoord.y) : vec3(skyL);
#endif
    amb += vec3(0.6, 0.74, 1.0) * (0.00016 * CAVE_BRIGHTNESS) + NIGHT_VISION * nightVision;
    float nl = dot(N, L);
    vec3 lit = amb + env.direct * sh * (sat(nl) * 0.65 + sat(-nl) * 0.35) * (1.0 / PI);
    lit += blockLight(lmcoord.x, vScene, N) * (2.1 / PI);
    vec3 col = albedo * lit;

    if (m == MAT_PORTAL) {
        float n = textureLod(noisetex, (abs(fN.x) > 0.5 ? world.zy : world.xy) * 0.06 + vec2(0.0, frameTimeCounter * 0.02), 0.0).r;
        col = lightSourceColor(112) * (0.10 + 1.9 * sq(luma(albedo)) + 0.55 * pow4(n)) * EMISSION_STRENGTH;
        c.a = 0.82;
    }
    col += albedo * mt.emission * 2.0;

    float alpha = c.a;
    if (mt.smoothness > 0.5 && m != MAT_PORTAL) {
        float nv = sat(dot(N, V));
        float F = mt.f0 + (1.0 - mt.f0) * pow5(1.0 - nv);
        vec3 Rv = reflect(-dirToView(V), dirToView(N));
        vec3 refl = reflectionColor(view, vScene.y, Rv, dirToScene(Rv), dither, env, lmcoord.y, cp, dist < 36.0);
        if (sh > 0.0 && nl > 0.0) refl += env.direct * sh * min(specGGX(N, V, L, max(sq(1.0 - mt.smoothness), 0.004)), 300.0);
        float na = mix(alpha, 1.0, F);
        col = (col * alpha * (1.0 - F) + refl * F) / max(na, 1e-3);
        alpha = na;
    }
#if defined RAINY_WINDOWS && defined GB_TERRAIN && defined WORLD_OVERWORLD
    if (vPane > 0.01) {
        // rain on the pane: beads bend the view, the film between them blurs it
        vec2 p = abs(fN.y) > 0.5 ? world.xz : vec2(abs(fN.x) > 0.5 ? world.z : world.x, world.y);
        float px = dist * 2.0 / (gbufferProjection[1].y * viewSize.y);
        vec3 dr = paneDrops(p, frameTimeCounter, vPane, px, abs(fN.y) < 0.5);
        // from the pane into the picture: right and up as seen from here
        vec3 ax = abs(fN.y) > 0.5 ? vec3(1.0, 0.0, 0.0) : abs(fN.x) > 0.5 ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0), ay = abs(fN.y) > 0.5 ? vec3(0.0, 0.0, 1.0) : vec3(0.0, 1.0, 0.0);
        vec2 sx = dirToView(ax).xy, sy = dirToView(ay).xy;
        float th = dither * TAU, rr = sqrt(fract(dither * 7.13 + 0.31));
        vec2 blur = vec2(cos(th), sin(th)) * (rr * 0.011 * vPane);
        float e2 = dot(dr.xy, dr.xy);
        vec2 bend = -(sx * dr.x + sy * dr.y) * (dr.z * (0.115 + 0.075 * e2));
        vec2 ruv = clamp(uv + (bend + blur * (1.0 - dr.z)) * vec2(1.0 / aspectRatio, 1.0), pixelSize * 2.0, 1.0 - pixelSize * 2.0);
        vec3 back = min(textureLod(colortex4, rt(ruv), 0.0).rgb, vec3(40.0));
        float tintA = sat(tex.a * 1.35);
        back *= mix(vec3(1.0), albedo / max(maxOf(albedo), 0.05), m == MAT_GLASS ? 0.0 : tintA);
        vec3 drop = back * mix(1.0, 0.50, smoothstep(0.45, 1.0, e2));                    // the rim turns the light away
        drop += (env.py * skyL * 0.9 + lit * 0.10) * smoothstep(0.55, 0.85, dr.y) * 0.16;    // the sky in its upper edge
        float clear1 = 1.0 - smoothstep(0.55, 0.80, c.a);                                 // the frame is not see-through
        float film = 0.72 * vPane * clear1, cover = dr.z * clear1;
        col *= 1.0 + (0.22 * dr.y - 0.10) * dr.z * (1.0 - clear1);
        vec3 wetCol = mix(back, drop, cover);
        float wa = max(film, cover);
        // put the water behind the reflection the glass already has
        float na = alpha + wa * (1.0 - alpha);
        col = (col * alpha + wetCol * wa * (1.0 - alpha)) / max(na, 1e-3);
        col = mix(col, drop, cover * 0.75);
        alpha = max(alpha, max(na, cover));
    }
#endif
    outScene = vec4(max(col, vec3(0.0)), sat(alpha));
}
#endif
