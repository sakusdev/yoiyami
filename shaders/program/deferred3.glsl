// Main lighting: sun or moon, sky, bounce, block light, emission. Also draws the sky.
#include "/lib/settings.glsl"
#include "/lib/uniforms.glsl"
#include "/lib/common.glsl"
#include "/lib/space.glsl"
#include "/lib/materials.glsl"
#include "/lib/skymap.glsl"
#include "/lib/lighting.glsl"
#include "/lib/weather.glsl"
#ifdef VSH
flat out vec3 vDirect, vCloud, vPX, vNX, vPY, vNY, vPZ, vNZ;
flat out vec3 vLightDir, vCloudLightDir;
flat out vec4 vCloudP; // xy: wind, z: covThresh, w: oc
#ifdef WORLD_OVERWORLD
flat out float vAurora, vBoltFlash;
flat out vec3 vBoltPos, vBoltDir;
uniform sampler2D noisetex;
#include "/lib/aurora.glsl"
#endif
void main() {
#ifdef WORLD_OVERWORLD
    vAurora = auroraStrength(texelFetch(colortex7, ivec2(9, 0), 0).y);
    vBoltFlash = boltFlash();
    vBoltPos = vBoltFlash > 0.0 ? boltPosition() : vec3(0.0, 1.0, 0.0);
    vBoltDir = normalize(vBoltPos);
#endif
    gl_Position = regionQuad(ftransform());
    LightEnv e = fetchLightEnv();
    vDirect = e.direct; vCloud = e.cloud;
    vPX = e.px; vNX = e.nx; vPY = e.py; vNY = e.ny; vPZ = e.pz; vNZ = e.nz;
    vLightDir = lightDirScene();
    vCloudLightDir = cloudLightDir();
    float oc = overcastBase();
    float covC = mix(CLOUD_COVERAGE * (1.0 - 0.34 * oc), 0.95, rainStrength);
    vCloudP = vec4(vec2(0.86, 0.35) * frameTimeCounter * 5.0 * CLOUD_SPEED, 0.86 - covC * 0.80, oc);
}
#endif
#ifdef FSH
flat in vec3 vDirect, vCloud, vPX, vNX, vPY, vNY, vPZ, vNZ;
flat in vec3 vLightDir, vCloudLightDir;
flat in vec4 vCloudP;
uniform sampler2D colortex0, colortex1, colortex2, colortex5, colortex6, colortex9, colortex11;
uniform sampler2D depthtex1;
#ifdef DISTANT_HORIZONS
uniform sampler2D dhDepthTex1;
#endif
uniform sampler2D noisetex;
#include "/lib/shadow.glsl"
#include "/lib/water.glsl"
#include "/lib/clouds.glsl"
#ifdef VOXEL_LIGHT
uniform sampler2D colortex12;
#else
#include "/lib/voxel.glsl"
#include "/lib/blocklight.glsl"
#endif
#include "/lib/stars.glsl"
#ifdef WORLD_OVERWORLD
flat in float vAurora, vBoltFlash;
flat in vec3 vBoltPos, vBoltDir;
#include "/lib/aurora.glsl"
  #ifdef PHOTO_MODE
const int AURORA_STEPS = 48;
  #elif CLOUD_QUALITY >= 2
const int AURORA_STEPS = 20;
  #else
const int AURORA_STEPS = 11;
  #endif
#endif
#ifdef WORLD_END
#include "/lib/endsky.glsl"
#endif

/* RENDERTARGETS: 0,4 */
layout(location = 0) out vec4 outScene;
layout(location = 1) out vec4 outCopy;

vec4 sampleGI(vec2 uv, float dist, vec3 N) {
#if GI_QUALITY > 0
    vec4 acc = vec4(0.0);
    float ws = 0.0;
    vec2 hp = pixelSize * 2.0;
    float invDist = -14.0 * INV_LN2 / dist;
    ivec2 lim = ivec2(viewSize) - 1;

    // i == 0 (center): normal matches N so dot(n, N) == 1.0 (skips colortex2 fetch & decode)
    float z0 = textureLod(colortex6, rtHalf(uv), 0.0).r;
    if (z0 > 0.0) {
        float w0 = exp2(abs(z0 - dist) * invDist) + 1e-5;
        acc += textureLod(colortex5, rtHalf(uv), 0.0) * w0;
        ws += w0;
    }

    float rot = ignT(gl_FragCoord.xy, frameCounter);
    vec2 d = GOLDEN_ROT * vogelStart(rot);
    const float R_SCALE = 3.4 / 3.0; // 3.4 * sqrt((i + 0.5) / 9.0) = (3.4/3) * sqrt(i + 0.5)
    for (int i = 1; i < 9; i++) {
        vec2 suv = uv + (d * (sqrt(float(i) + 0.5) * R_SCALE)) * hp;
        d = GOLDEN_ROT * d;
        float z = textureLod(colortex6, rtHalf(suv), 0.0).r;
        if (z <= 0.0) continue;
        vec3 n = decodeNormal(unpack2x8(texelFetch(colortex2, clamp(ivec2(suv * viewSize), ivec2(0), lim), 0).z));
        float w = exp2(abs(z - dist) * invDist) * pow4(sat(dot(n, N))) + 1e-5;
        acc += textureLod(colortex5, rtHalf(suv), 0.0) * w;
        ws += w;
    }
    if (ws < 1e-6) return vec4(0.0, 0.0, 0.0, 1.0);
    return acc / ws;
#else
    return vec4(0.0, 0.0, 0.0, 1.0);
#endif
}

float contactShadow(vec3 P, vec3 Lv, float dither) {
#ifdef CONTACT_SHADOWS
    float len = 0.35 + -P.z * 0.012;
    vec3 stepV = Lv * (len * (1.0 / 8.0));
    vec3 p0 = P + stepV * (dither + 0.3);
    // Project linearly in homogeneous clip space (2 mat4 muls total instead of 8)
    vec4 h = gbufferProjection * vec4(p0, 1.0);
    vec4 dh = gbufferProjection * vec4(stepV, 0.0);
    vec2 jitter = getJitter();
    float pz = -p0.z;
    float maxThick = len * 0.9;
    for (int i = 0; i < 8; i++) {
        vec3 ndc = h.xyz / h.w;
        vec3 s = vec3(ndc.xy + jitter, ndc.z) * 0.5 + 0.5;
        if (s.x < 0.0 || s.y < 0.0 || s.x > 1.0 || s.y > 1.0) return 1.0;
        float z = textureLod(depthtex1, rt(s.xy), 0.0).r;
        if (z < s.z && z > 0.56) {
            float d = pz - linearDepth(z);
            if (d > 0.012 && d < maxThick) return 0.0;
        }
        h += dh;
        pz -= stepV.z;
    }
#endif
    return 1.0;
}

void main() {
    ivec2 px = ivec2(gl_FragCoord.xy);
    vec2 uv = (vec2(px) + 0.5) * pixelSize;
    float depth = texelFetch(depthtex1, px, 0).r;
    vec4 pre = texelFetch(colortex0, px, 0);
    LightEnv env = LightEnv(vDirect, vCloud, vPX, vNX, vPY, vNY, vPZ, vNZ);
    CloudParams cp = CloudParams(vCloudP.xy, vCloudP.z, vCloudP.w, frameTimeCounter * 1.2 * CLOUD_SPEED);
    vec3 L = vLightDir;

    vec3 view;
    bool lod = false;
#ifdef DISTANT_HORIZONS
    if (depth >= 1.0) {
        float dd = texelFetch(dhDepthTex1, px, 0).r;
        if (dd < 1.0) { lod = true; view = dhToView(uv, dd); }
        else view = screenToView(uv, 1.0);
    } else {
        view = screenToView(uv, depth);
    }
#else
    view = screenToView(uv, depth);
#endif
    bool isSky = depth >= 1.0 && !lod;
    vec3 scene = viewToScene(view);
    vec3 V = normalize(-dirToScene(view));

    // terrain dissolves into the sky before the render distance ends
    float border = 0.0;
#if defined BORDER_FOG && !defined WORLD_NETHER
    {
        float bx = length(scene.xz) * (1.12 / farView);
        float b2 = bx * bx, b4 = b2 * b2;
        border = 1.0 - exp2(-(b4 * b4 * bx) * (1.6 * INV_LN2));
    }
#endif
    vec3 sky = vec3(0.0);
    if (isSky || border > 0.003) {
        vec3 dir = -V;
  #ifdef WORLD_END
        sky = isSky ? endSkyFast(dir, L) : skyClear(dir);
  #else
        sky = skyClear(dir);
        if (isSky) sky += celestials(dir);
  #endif
  #ifdef WORLD_OVERWORLD
        if (isSky && vAurora > 0.0) sky += aurora(dir, vAurora, ignT(gl_FragCoord.xy, frameCounter), AURORA_STEPS);
        if (vBoltFlash > 0.0) {
            float an = fastAcos(clamp(dot(dir, vBoltDir), -1.0, 1.0));
            vec2 bq = dir.xz / (abs(dir.y) + 0.16);
            float cl = textureLod(noisetex, bq * 0.21, 0.0).r * 0.65 + textureLod(noisetex, bq * 0.62, 0.0).g * 0.35;
            sky += BOLT_COLOR * (vBoltFlash * (0.10 + 1.15 * exp2(-an * (3.0 * INV_LN2))) * (0.35 + 1.5 * sq(cl)) * smoothstep(-0.05, 0.10, dir.y));
        }
  #endif
#if CLOUD_QUALITY > 0 && defined WORLD_OVERWORLD
        vec4 ci = highCloudsFast(dir, vCloudLightDir, env, cp);
        sky = sky * ci.a + ci.rgb;
        vec4 c = textureLod(colortex9, rtHalf(uv), 0.0);
  #ifndef PHOTO_MODE
        if (c.a < 0.999) {
            // the clouds are drawn at half size: bring their edges back
            vec2 o = pixelSize * 2.6;
            vec4 a = textureLod(colortex9, rtHalf(uv + vec2(o.x, 0.0)), 0.0) + textureLod(colortex9, rtHalf(uv - vec2(o.x, 0.0)), 0.0) + textureLod(colortex9, rtHalf(uv + vec2(0.0, o.y)), 0.0) + textureLod(colortex9, rtHalf(uv - vec2(0.0, o.y)), 0.0);
            c += clamp((c - a * 0.25) * 1.1, -0.35 * abs(c) - 0.02, 0.35 * abs(c) + 0.02);
            c = vec4(max(c.rgb, vec3(0.0)), sat(c.a));
        }
  #endif
        sky = sky * c.a + c.rgb;
#endif
    }
    if (isSky) {
        outScene = vec4(sky + pre.rgb, 1.0);
        outCopy = vec4(sky, 1.0);
        return;
    }

    vec4 g1 = texelFetch(colortex1, px, 0);
    vec4 g2 = texelFetch(colortex2, px, 0);
    vec4 g3 = texelFetch(colortex11, px, 0);
    vec3 albedo = toLinear(g1.rgb);
    int m = int(g1.a * 255.0 + 0.5);
    vec3 N = decodeNormal(g2.xy);
    vec3 fN = decodeNormal(unpack2x8(g2.z));
    vec2 lm = unpack2x8(g2.w);
    float smoothness = g3.r, f0 = g3.g, emission = g3.b, sss = g3.a;
    bool metal = isMetal(f0);
    bool foliage = matIsFoliage(m);
    float relief = floor(pre.a) * (1.0 / 15.0);      // self shadowing of the parallax relief
    float vao = fract(pre.a) * (1.0 / 0.98);
    float dist = max(-view.z, 0.05);

    // ── indirect ──
    vec4 gi = isHand(depth) || lod ? vec4(0.0, 0.0, 0.0, 1.0) : sampleGI(uv, dist, fN);
    float ao = pow(sat(gi.a), AO_STRENGTH) * vao;
    vec3 amb = ambientFrom(env, N);
#if defined WORLD_OVERWORLD
    float skyL = skyLightCurve(lm.y);
    if (foliage) skyL = mix(skyL, lm.y * 0.85, 0.55);       // light finds its way from leaf to leaf
    if (isEyeInWater == 1) amb *= max(diveLight(lm.y), vec3(skyL * 0.5)); else amb *= skyL;
#else
    float skyL = 1.0;
#endif
    vec3 floorL = vec3(0.60, 0.74, 1.00) * 0.00016 * CAVE_BRIGHTNESS;
    floorL += NIGHT_VISION * nightVision;
    vec3 indirect = (amb + floorL) * ao + gi.rgb * GI_STRENGTH;
#ifdef VOXEL_GI
    indirect = max(indirect, (amb * 0.05 + floorL) * ao);      // the bounce buffer also carries what covers the sky
#endif

    // ── direct ──
    vec3 direct = vec3(0.0);
    vec3 spec = vec3(0.0);
    vec3 leafLight = vec3(0.0);
#ifndef WORLD_NETHER
    float nl = dot(N, L), fnl = dot(fN, L);
    float lit = foliage ? 1.0 : smoothstep(-0.02, 0.06, fnl);
    if (((lit > 0.0 && nl > 0.0) || sss > 0.0) && dot(env.direct, vec3(1.0)) > 1e-6) {
        float rot = fract(texelFetch(noisetex, px & 255, 0).b + 0.61803399 * float(frameCounter & 255));
        vec3 baseNdc = sceneToShadow(scene);
        float ndcR2 = dot(baseNdc.xy, baseNdc.xy);
        float distSh = ndcR2 < 0.9604 ? 1.0 - smoothstep(0.86, 0.98, sqrt(ndcR2)) : 0.0;
        float far01 = openSky(lm.y, 0.88, 0.96);
        vec3 near3 = vec3(far01);
        if (distSh > 0.0 && !lod) {
            near3 = shadowPCSSFast(scene, baseNdc, foliage ? vec3(0.0, 0.4, 0.0) : fN, L, rot, foliage ? 0.09 : 0.02, cp.oc);
        }
        vec3 sh = mix(vec3(far01), near3, distSh);
        if (sh.r + sh.g + sh.b > 0.0) {
            if (!isHand(depth) && !lod && !foliage && dist < 60.0)
                sh *= contactShadow(view + dirToView(fN) * (0.002 * dist), dirToView(L), rot);
            sh *= cloudShadowFast(scene + cameraPosition, L, cp);
            if (distSh > 0.0 && !lod && sh.r + sh.g + sh.b > 0.0) {
                // sun path through water above this point
                vec3 s = shadowDistort(baseNdc) * 0.5 + 0.5;
                float zw = textureLod(shadowtex0, s.xy, 0.0).r;
                if (zw < s.z - 0.0002 && textureLod(shadowcolor0, s.xy, 0.0).a < 0.02) {
                    float waterPath = (s.z - zw) * 8.0 / abs(shadowProjection[2].z);
                    if (waterPath > 0.02) {
                        vec3 through = exp(-(isEyeInWater == 1 ? diveExtinction() : waterExtinction()) * waterPath * 0.8);
                        // deep down the game knows no skylight, but where the sun gets, the sky gets too
                        if (isEyeInWater == 1) indirect += env.py * through * sh * (0.40 * ao * smoothstep(0.35, 0.0, lm.y) * (0.6 + 0.4 * N.y));
                        sh *= through;
                        sh *= waterCaustics(scene + cameraPosition, L, waterPath);
                    }
                }
            }
            sh *= relief;
            float nlS = sat(nl);
            float diff = 0.0;
            if (lit > 0.0 && nl > 0.0) {
                float nv = sat(dot(N, V));
                vec3 H = normalize(V + L);
                float lh = sat(dot(L, H));
                diff = nlS * lit * diffuseBurley(nlS, nv, lh, 1.0 - smoothness);
                float a = sq(1.0 - smoothness);
                vec3 F = fresnelSchlick(lh, metal ? metalF0(f0, albedo) : vec3(f0));
                // very rough ground scatters light inside itself instead of glaring at low angles
                if (!metal) F *= mix(0.22, 1.0, smoothstep(0.10, 0.52, smoothness));
                if (foliage) F *= 0.45 * sat(nv * 3.0);        // leaves are rough and point everywhere
                spec = env.direct * sh * lit * F * min(specGGXFast(sat(dot(N, H)), nlS, nv, max(a, 0.012)), 60.0);
            }
            if (sss > 0.0) {
                // light leaking through thin leaves, strongest when facing the sun
                float through = phaseHG(dot(-V, L), 0.55) * 2.6 + 0.22;
                float wrap = foliage ? 1.0 : sat(1.0 + nl);
                diff = mix(diff, 0.52 * nlS, sss * 0.80);
                // what passes through a leaf comes out more saturated than what bounces off it
                leafLight = env.direct * sh * through * wrap * sss * (0.155 / PI) * albedo / max(maxOf(albedo), 0.02);
            }
            direct = env.direct * sh * diff * (1.0 / PI);
        }
    }
#endif

#ifdef WORLD_OVERWORLD
    // a stroke of lightning is one more light, high up
    if (vBoltFlash > 0.0 && lm.y > 0.55) {
        float skyW = smoothstep(0.55, 0.95, lm.y);
        vec3 Lb = normalize(vBoltPos - scene);
        float ndlB = sat(dot(N, Lb));
        float nlb = foliage ? 0.5 : ndlB;
        direct += BOLT_COLOR * (vBoltFlash * (3.6 / PI) * nlb * skyW);
        if (ndlB > 0.0) {
            vec3 Hb = normalize(V + Lb);
            spec += BOLT_COLOR * (vBoltFlash * 0.5 * skyW * f0 * min(specGGXFast(sat(dot(N, Hb)), ndlB, dot(N, V), max(sq(1.0 - smoothness), 0.04)), 12.0));
        }
    }
#endif

#ifdef VOXEL_LIGHT
    vec3 block = lod ? BLOCKLIGHT_TINT * blockLightCurve(lm.x) * BLOCKLIGHT_POWER * BLOCKLIGHT_BRIGHTNESS : texelFetch(colortex12, px, 0).rgb;
  #if BLOCKLIGHT_RAYS < 4
    if ((lm.x > 0.01 || block.r + block.g + block.b > 1e-5) && !lod && !isHand(depth)) {
        float ws = 1.0, inv = -30.0 * INV_LN2 / dist;
        vec2 d = vogelStart(ignT(gl_FragCoord.xy, frameCounter)) * 1.35;
        ivec2 lim = ivec2(viewSize) - 1;
        for (int i = 0; i < 6; i++) {
            ivec2 q = clamp(px + ivec2(round(d * (1.0 + float(i) * 0.42))), ivec2(0), lim);
            d = GOLDEN_ROT * d;
            float wz = exp2(abs(linearDepth(texelFetch(depthtex1, q, 0).r) - dist) * inv);
            if (wz < 1e-4) continue;
            float nd = sat(dot(decodeNormal(texelFetch(colortex2, q, 0).xy), N));
            if (nd <= 0.0) continue;
            float w = wz * pow4(nd);
            block += texelFetch(colortex12, q, 0).rgb * w;
            ws += w;
        }
        block /= ws;
    }
  #endif
#else
    vec3 block = blockLight(lm.x, scene, fN);
#endif
    block *= mix(ao, 1.0, sq(sq(lm.x))) / PI * 2.1;

    vec3 diffuseA = metal ? albedo * 0.12 : albedo;
    vec3 col = diffuseA * (indirect + direct + block + leafLight) + spec;

    // emission keeps the hue of the texture and lifts the brightest texels
    if (emission > 0.0) {
        float maxA = maxOf(albedo);
        vec3 baseE = albedo / max(maxA, 0.05);
        vec3 e = baseE;
        float p = m == MAT_ENTITY ? 1.4 : 2.3;
        if (m >= MAT_LIGHT0) e = mix(e, lightSourceColor(m), 0.50);
        if (m == 105) p = 0.80;
#ifdef LAVA_DETAIL
        if (m == 105) { p = 1.6; e = baseE; }
#endif
        if (m == 119 || m == 120) p = 0.9;
#ifdef FLICKER
        if (m == 100 || m == 101 || m == 106 || m == 116) {
            vec3 bl = floor(scene + cameraPosition - fN * 0.05);
            float h = hash12(mod(bl.xz, 512.0) + bl.y * 3.7) * 60.0, t = frameTimeCounter + h;
            p *= 0.96 + 0.16 * (sin(t * 6.1) * 0.42 + sin(t * 11.7 + 1.3) * 0.30 + sin(t * 2.3 + 0.7) * 0.28);
        }
#endif
        col += e * ((0.35 + 0.65 * maxA) * emission * p * EMISSION_STRENGTH);
    }

    col = mix(col, sky, border);
    outCopy = vec4(col, 1.0);
    outScene = vec4(col + pre.rgb * (1.0 - border), 1.0);
#if CLOUD_QUALITY > 0 && defined WORLD_OVERWORLD
    if (cameraPosition.y > CLOUD_ALTITUDE) {
        vec4 c = textureLod(colortex9, rtHalf(uv), 0.0);
        outScene.rgb = outScene.rgb * c.a + c.rgb;
        outCopy = outScene;
    }
#endif
}
#endif
