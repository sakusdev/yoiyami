#ifndef LIB_SHADOW
#define LIB_SHADOW
#include "/lib/weather.glsl"

uniform sampler2D shadowtex0, shadowtex1, shadowcolor0;

float shadowDistortion(vec2 p) { return length(p) * 0.90 + 0.10; }
vec3 shadowDistort(vec3 p) {
    p.xy /= shadowDistortion(p.xy);
    p.z *= 0.25;
    return p;
}

// scene position -> undistorted shadow NDC
vec3 sceneToShadow(vec3 scene) {
    vec3 v = mat3(shadowModelView) * scene + shadowModelView[3].xyz;
    return vec3(shadowProjection[0].x, shadowProjection[1].y, shadowProjection[2].z) * v + shadowProjection[3].xyz;
}

vec3 shadowNormalOffsetFromNdc(vec2 p, vec3 n, vec3 L) {
    float texel = 2.0 * shadowDistance / float(shadowMapResolution) * sq(shadowDistortion(p)) / 0.10;
    float nl = sat(dot(n, L));
    return n * (0.03 + texel * (1.6 - nl));
}

vec3 shadowNormalOffset(vec3 scene, vec3 n, vec3 L) {
    return shadowNormalOffsetFromNdc(sceneToShadow(scene).xy, n, L);
}

float shadowFade(vec3 ndc) {
    float r = length(ndc.xy);
    return smoothstep(0.86, 0.98, r);
}

// one hard tap: x = lit by opaque casters
float shadowTapHard(vec3 ndc) {
    vec3 s = shadowDistort(ndc) * 0.5 + 0.5;
    return step(s.z, textureLod(shadowtex1, s.xy, 0.0).r);
}

vec3 shadowTap(vec3 ndc) {
    vec3 s = shadowDistort(ndc) * 0.5 + 0.5;
    float solid = step(s.z, textureLod(shadowtex1, s.xy, 0.0).r);
#ifdef COLORED_SHADOWS
    if (solid > 0.0) {
        float any = step(s.z, textureLod(shadowtex0, s.xy, 0.0).r);
        if (any < 0.5) {
            vec4 c = textureLod(shadowcolor0, s.xy, 0.0);
            return c.a < 0.02 ? vec3(1.0) : c.rgb * c.rgb; // water marks itself with alpha 0
        }
    }
#endif
    return vec3(solid);
}

// Lit-first variant: 1 fetch instead of 2 when unoccluded (shadowtex0 <= shadowtex1 always)
vec3 shadowTapLitFirst(vec3 ndc) {
    vec3 s = shadowDistort(ndc) * 0.5 + 0.5;
#ifdef COLORED_SHADOWS
    if (s.z <= textureLod(shadowtex0, s.xy, 0.0).r) return vec3(1.0);
    float solid = step(s.z, textureLod(shadowtex1, s.xy, 0.0).r);
    if (solid > 0.0) {
        vec4 c = textureLod(shadowcolor0, s.xy, 0.0);
        return c.a < 0.02 ? vec3(1.0) : c.rgb * c.rgb;
    }
    return vec3(0.0);
#else
    return vec3(step(s.z, textureLod(shadowtex1, s.xy, 0.0).r));
#endif
}

// 2x2 bilinear compare for the innermost, sharpest part of the penumbra
float shadowBilinear(vec3 ndc) {
    vec3 s = shadowDistort(ndc) * 0.5 + 0.5;
    vec2 uv = s.xy * float(shadowMapResolution) - 0.5;
    vec2 f = fract(uv);
    vec4 g = textureGather(shadowtex1, (floor(uv) + 1.0) / float(shadowMapResolution), 0);
    vec4 c = step(vec4(s.z), g);
    return mix(mix(c.w, c.z, f.x), mix(c.x, c.y, f.x), f.y);
}

// Percentage-closer soft shadows with precomputed baseNdc and overcast.
vec3 shadowPCSSFast(vec3 scene, vec3 baseNdc, vec3 n, vec3 L, float rot, float minRadius, float oc) {
    vec3 ndc = sceneToShadow(scene + shadowNormalOffsetFromNdc(baseNdc.xy, n, L));
    if (abs(ndc.x) >= 1.0 || abs(ndc.y) >= 1.0 || abs(ndc.z) >= 4.0) return vec3(1.0);

    float zRange = 2.0 / abs(shadowProjection[2].z);   // blocks covered by ndc z in [-1,1]
    float inv = 1.0 / shadowDistance;

    // blocker search using GOLDEN_ROT recurrence (1 sin/cos total)
    vec3 s0 = shadowDistort(ndc) * 0.5 + 0.5;
    float recv = s0.z;
    float sum = 0.0, cnt = 0.0;
    float soft = SHADOW_SOFTNESS * (1.0 + 1.9 * oc);
    float searchR = 1.6 * soft * inv;
  #ifdef PHOTO_MODE
    const int BLOCKERS = 20;
  #else
    const int BLOCKERS = 6;
  #endif
    const float INV_BLOCKERS = 1.0 / float(BLOCKERS);
    vec2 rotDir = vogelStart(rot);
    vec2 d = rotDir;
    for (int i = 0; i < BLOCKERS; i++) {
        float r = sqrt((float(i) + 0.5) * INV_BLOCKERS) * searchR;
        vec3 q = ndc; q.xy += d * r;
        vec2 uv = shadowDistort(q).xy * 0.5 + 0.5;
        float z = textureLod(shadowtex0, uv, 0.0).r;
        if (z < recv - 0.00002) { sum += z; cnt += 1.0; }
        d = GOLDEN_ROT * d;
    }

    float radius = minRadius;
    if (cnt > 0.0) {
        float dist = (recv - sum / cnt) * 4.0 * zRange;   // z was squashed by 0.25
        radius = max(minRadius, min(dist * 0.016 * soft, 1.6 * soft));
    }
    radius *= inv;
    float texelR = 0.8 / float(shadowMapResolution) * 2.0 * shadowDistortion(ndc.xy);
    radius = max(radius, texelR);

    const float INV_SAMPLES = 1.0 / float(SHADOW_SAMPLES);
    d = rotDir;
    if (cnt == 0.0) {
        // No blockers found in searchR: if the PCF disk is ~1 texel wide and all 4 surrounding
        // shadowtex0 texels are unoccluded, every sample inside the disk is guaranteed lit.
        if (radius <= texelR * 1.25) {
            vec2 guv = s0.xy * float(shadowMapResolution) - 0.5;
            vec4 g = textureGather(shadowtex0, (floor(guv) + 1.0) / float(shadowMapResolution), 0);
            if (all(greaterThanEqual(g, vec4(recv)))) return vec3(1.0);
        }
        vec3 acc = vec3(0.0);
        for (int i = 0; i < SHADOW_SAMPLES; i++) {
            float r = sqrt((float(i) + 0.5) * INV_SAMPLES) * radius;
            vec3 q = ndc; q.xy += d * r;
            acc += shadowTapLitFirst(q);
            d = GOLDEN_ROT * d;
        }
        return acc * INV_SAMPLES;
    }

    vec3 acc = vec3(0.0);
    for (int i = 0; i < SHADOW_SAMPLES; i++) {
        float r = sqrt((float(i) + 0.5) * INV_SAMPLES) * radius;
        vec3 q = ndc; q.xy += d * r;
        acc += shadowTap(q);
        d = GOLDEN_ROT * d;
    }
    return acc * INV_SAMPLES;
}

vec3 shadowPCSS(vec3 scene, vec3 n, vec3 L, float rot, float minRadius) {
    return shadowPCSSFast(scene, sceneToShadow(scene), n, L, rot, minRadius, overcastBase());
}

#endif
