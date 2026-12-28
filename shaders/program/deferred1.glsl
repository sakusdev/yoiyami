// Half resolution volumetric clouds with temporal accumulation.
#include "/lib/settings.glsl"
#include "/lib/uniforms.glsl"
#include "/lib/common.glsl"
#include "/lib/space.glsl"
#include "/lib/skymap.glsl"
#include "/lib/weather.glsl"
#ifdef VSH
flat out vec3 vDirect, vCloud, vPX, vNX, vPY, vNY, vPZ, vNZ;
flat out vec3 vCloudLightDir;
flat out vec4 vCloudP; // xy: wind, z: covThresh, w: oc
void main() {
    gl_Position = regionQuad(ftransform());
    LightEnv e = fetchLightEnv();
    vDirect = e.direct; vCloud = e.cloud;
    vPX = e.px; vNX = e.nx; vPY = e.py; vNY = e.ny; vPZ = e.pz; vNZ = e.nz;
    vCloudLightDir = cloudLightDir();
    float oc = overcastBase();
    float covC = mix(CLOUD_COVERAGE * (1.0 - 0.34 * oc), 0.95, rainStrength);
    vCloudP = vec4(vec2(0.86, 0.35) * frameTimeCounter * 5.0 * CLOUD_SPEED, 0.86 - covC * 0.80, oc);
}
#endif
#ifdef FSH
flat in vec3 vDirect, vCloud, vPX, vNX, vPY, vNY, vPZ, vNZ;
flat in vec3 vCloudLightDir;
flat in vec4 vCloudP;
uniform sampler2D colortex9;
uniform sampler2D depthtex1;
#ifdef DISTANT_HORIZONS
uniform sampler2D dhDepthTex1;
#endif
uniform sampler2D noisetex;
#include "/lib/clouds.glsl"
/* RENDERTARGETS: 9 */
layout(location = 0) out vec4 outCloud;

#if CLOUD_QUALITY == 1
const int CL_STEPS = 12, CL_LIGHT = 3;
#elif CLOUD_QUALITY == 2
const int CL_STEPS = 28, CL_LIGHT = 5;
#elif defined PHOTO_MODE
const int CL_STEPS = 150, CL_LIGHT = 8;
#else
const int CL_STEPS = 56, CL_LIGHT = 6;
#endif
// photo mode renders the clouds at full resolution
#ifdef PHOTO_MODE
  #define CL_SCALE 1
#else
  #define CL_SCALE 2
#endif

void main() {
    outCloud = vec4(0.0, 0.0, 0.0, 1.0);
#if CLOUD_QUALITY > 0 && defined WORLD_OVERWORLD
    ivec2 full = ivec2(gl_FragCoord.xy) * CL_SCALE;
    vec2 uv = (vec2(full) + 0.5 * float(CL_SCALE)) * pixelSize;
    vec4 dz = textureGather(depthtex1, rt(uv), 0);
    float dMax = max(max(dz.x, dz.y), max(dz.z, dz.w));
    bool above = cameraPosition.y > CLOUD_ALTITUDE;
#ifdef DISTANT_HORIZONS
    if (dMax < 1.0 && !above) return;
    vec3 P;
    if (dMax >= 1.0) {
        vec4 dh = textureGather(dhDepthTex1, rt(uv), 0);
        float hMax = max(max(dh.x, dh.y), max(dh.z, dh.w));
        if (hMax < 1.0) {
            if (!above) return;
            dMax = 0.999;
            P = viewToScene(dhToView(uv, hMax));
        } else {
            P = viewToScene(screenToView(uv, 1.0));
        }
    } else {
        P = viewToScene(screenToView(uv, dMax));
    }
#else
    vec3 P = viewToScene(screenToView(uv, dMax));
    if (dMax < 1.0 && !above && dot(P.xz, P.xz) < far * far * 0.49) return;
#endif
    float invLen = inversesqrt(max(dot(P, P), 1e-8));
    vec3 dir = P * invLen;
    // Early exit for rays that cannot intersect the cloud layer
    if ((cameraPosition.y <= CLOUD_ALTITUDE && dir.y <= 1e-4) || (cameraPosition.y >= CLOUD_ALTITUDE + CLOUD_THICKNESS && dir.y >= -1e-4)) return;
    float maxD = dMax < 1.0 && above ? 1.0 / invLen : 9000.0;

    LightEnv env = LightEnv(vDirect, vCloud, vPX, vNX, vPY, vNY, vPZ, vNZ);
    CloudParams cp = CloudParams(vCloudP.xy, vCloudP.z, vCloudP.w, frameTimeCounter * 1.2 * CLOUD_SPEED);
    float dither = fract(texelFetch(noisetex, ivec2(gl_FragCoord.xy) & 255, 0).b + 0.61803399 * float(frameCounter & 255));
    float md;
    vec4 c = cloudMarchFast(dir, dither, CL_STEPS, CL_LIGHT, maxD, vCloudLightDir, env, true, cp, md);
    if (any(isnan(c))) c = vec4(0.0, 0.0, 0.0, 1.0);

    vec3 pv = reprojectScene(dir * clamp(md, 400.0, 6000.0), false);
    if (pv.z > 0.0 && pv.x > 0.0 && pv.y > 0.0 && pv.x < 1.0 && pv.y < 1.0) {
        vec4 h = textureLod(colortex9, rtHalf(pv.xy), 0.0);
        bool ok = !(h.a >= 1.0 && c.a < 0.6) && !any(isnan(h));
        c = mix(c, h, ok ? 0.90 : 0.0);
    }
    outCloud = c;
#endif
}
#endif
