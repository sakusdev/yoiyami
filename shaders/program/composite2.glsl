// Optional lens and shutter: depth of field and motion blur.
#include "/lib/settings.glsl"
#include "/lib/uniforms.glsl"
#include "/lib/common.glsl"
#include "/lib/space.glsl"
#ifdef VSH
void main() { gl_Position = regionQuad(ftransform()); }
#endif
#ifdef FSH
uniform sampler2D colortex0, colortex3;
uniform sampler2D depthtex0;
/* RENDERTARGETS: 0 */
layout(location = 0) out vec4 outScene;

#ifdef PHOTO_MODE
const float MAX_COC = 0.028;
const int TAPS = 180, BLUR_TAPS = 32;
#else
const float MAX_COC = 0.012;
const int TAPS = 36, BLUR_TAPS = 9;
#endif

float cocAt(float z, float invFocus) {
    return min(abs(invFocus - 1.0 / z) * (0.030 * DOF_STRENGTH), MAX_COC);
}

void main() {
    vec2 uv = gl_FragCoord.xy * pixelSize;
    outScene = texelFetch(colortex0, ivec2(gl_FragCoord.xy), 0);
    float d = texelFetch(depthtex0, ivec2(gl_FragCoord.xy), 0).r;
    float rot = ignT(gl_FragCoord.xy, frameCounter);
    vec2 vel = vec2(0.0);
#ifdef MOTION_BLUR
    if (!isHand(d)) {
        vec3 s = viewToScene(screenToView(uv, d));
        bool sky = d >= 1.0;
        vel = (uv - getJitter() * 0.5) - reprojectScene(sky ? normalize(s) * farView * 16.0 : s, sky).xy;
        vel *= SHUTTER;
        float l = length(vel);
        if (l > 0.045) vel *= 0.045 / l;
    }
#endif
#ifdef DOF
  // FOCUS_DISTANCE 0 follows the crosshair
    float invFocus = FOCUS_DISTANCE > 0.0 ? 1.0 / max(FOCUS_DISTANCE, 0.3) : clamp(texelFetch(colortex3, ivec2(0, 0), 0).a, 1e-4, 1.7);
    float z = linearDepth(d);
    float absCoc = isHand(d) ? 0.0 : cocAt(z, invFocus);
    float maxRad = min(0.030 * DOF_STRENGTH, MAX_COC);
    vec2 aspectScale = vec2(1.0 / aspectRatio, 1.0);
    vec2 side = (uv - 0.5) * vec2(aspectRatio, 1.0);
    vec3 acc = outScene.rgb;
    float w = 1.0;
    const float INV_TAPS = 1.0 / float(TAPS);
    vec2 dir = vogelStart(rot);
  #if APERTURE_BLADES > 0
    const float BLADE_S = TAU / float(APERTURE_BLADES);
    const float BLADE_HALF = BLADE_S * 0.5;
    float invBladeCos = 1.0 / cos(BLADE_HALF);
    float ang = rot * TAU + 0.35;
  #endif
    for (int i = 0; i < TAPS; i++) {
        float r = sqrt((float(i) + 0.5) * INV_TAPS) * maxRad;
        vec2 o = dir * r;
  #if APERTURE_BLADES > 0
        float rr = r * (cos(mod(ang, BLADE_S) - BLADE_HALF) * invBladeCos);
        ang += 2.39996323;
  #else
        float rr = r;
  #endif
        dir = GOLDEN_ROT * dir;
        vec2 q = uv + o * aspectScale
  #ifdef MOTION_BLUR
            + vel * (fract(rot + float(i) * 0.61803399) - 0.5)
  #endif
            ;
        float dq = textureLod(depthtex0, rt(q), 0.0).r;
        float zq = linearDepth(dq);
        float absCq = isHand(dq) ? 0.0 : cocAt(zq, invFocus);
        float reach = zq > z ? min(absCq, absCoc) : absCq;
        float k = smoothstep(rr - 0.0012, rr + 0.0002, reach);
        if (k > 0.0) {
  #ifdef LENS_EFFECTS
            // discs toward the corners get clipped by the barrel, like cat's eyes
            k *= 1.0 - smoothstep(1.02, 1.12, length(o / max(reach, 1e-4) + side * 0.75));
            if (k > 0.0)
  #endif
            {
                acc += min(textureLod(colortex0, rt(q), 0.0).rgb, vec3(60.0)) * k;
                w += k;
            }
        }
    }
    outScene.rgb = acc / w;
#elif defined MOTION_BLUR
    if (dot(vel * viewSize, vel * viewSize) > 0.3) {
        vec3 acc = vec3(0.0);
        float w = 0.0;
        for (int i = 0; i < BLUR_TAPS; i++) {
            vec2 q = uv + vel * ((float(i) + rot) / float(BLUR_TAPS) - 0.5);
            if (isHand(textureLod(depthtex0, rt(q), 0.0).r)) continue;
            acc += min(textureLod(colortex0, rt(q), 0.0).rgb, vec3(60.0));
            w += 1.0;
        }
        if (w > 0.0) outScene.rgb = acc / w;
    }
#endif
}
#endif
