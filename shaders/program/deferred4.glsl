// Reflections on smooth and wet opaque surfaces.
#include "/lib/settings.glsl"
#include "/lib/uniforms.glsl"
#include "/lib/common.glsl"
#include "/lib/space.glsl"
#include "/lib/materials.glsl"
#include "/lib/skymap.glsl"
#include "/lib/lighting.glsl"
#ifdef VOXEL_REFLECTIONS
#include "/lib/weather.glsl"
#endif
#ifdef VSH
flat out vec3 vPX, vNX, vPY, vNY, vPZ, vNZ;
flat out vec3 vDirect, vLightDir;
#ifdef VOXEL_REFLECTIONS
flat out vec4 vCloudP;
#endif
void main() {
    gl_Position = regionQuad(ftransform());
    LightEnv e = fetchLightEnv();
    vPX = e.px; vNX = e.nx; vPY = e.py; vNY = e.ny; vPZ = e.pz; vNZ = e.nz;
    vDirect = e.direct; vLightDir = lightDirScene();
#ifdef VOXEL_REFLECTIONS
    float oc = overcastBase();
    float covC = mix(CLOUD_COVERAGE * (1.0 - 0.34 * oc), 0.95, rainStrength);
    vCloudP = vec4(vec2(0.86, 0.35) * frameTimeCounter * 5.0 * CLOUD_SPEED, 0.86 - covC * 0.80, oc);
#endif
}
#endif
#ifdef FSH
flat in vec3 vPX, vNX, vPY, vNY, vPZ, vNZ;
flat in vec3 vDirect, vLightDir;
#ifdef VOXEL_REFLECTIONS
flat in vec4 vCloudP;
#endif
uniform sampler2D colortex0, colortex1, colortex2, colortex4, colortex11;
uniform sampler2D depthtex1;
uniform sampler2D noisetex;
#include "/lib/ssr.glsl"
#ifdef VOXEL_REFLECTIONS
uniform sampler2D blockAtlas;
#define RAY_TEXTURED
#define RAY_ATLAS blockAtlas
#define VOXEL_SAMPLING
#include "/lib/shadow.glsl"
#include "/lib/clouds.glsl"
#include "/lib/voxel.glsl"
#include "/lib/blocklight.glsl"
#include "/lib/raytrace.glsl"
#include "/lib/rayreflect.glsl"
#endif
/* RENDERTARGETS: 0 */
layout(location = 0) out vec4 outScene;

void main() {
    ivec2 px = ivec2(gl_FragCoord.xy);
    outScene = texelFetch(colortex0, px, 0);
#ifdef OPAQUE_REFLECTIONS
    float depth = texelFetch(depthtex1, px, 0).r;
    if (depth >= 1.0) return;
    vec4 g3 = texelFetch(colortex11, px, 0);
    float smoothness = g3.r, f0 = g3.g;
    if (smoothness < 0.50) return;
    bool metal = isMetal(f0);

    vec2 uv = (vec2(px) + 0.5) * pixelSize;
    vec4 g2 = texelFetch(colortex2, px, 0);
    vec3 N = decodeNormal(g2.xy);
    vec2 lm = unpack2x8(g2.w);
    vec3 view = screenToView(uv, depth);
    vec3 Vv = normalize(-view), Nv = dirToView(N);

    float nv = sat(dot(Nv, Vv));
    vec3 albedo = metal ? toLinear(texelFetch(colortex1, px, 0).rgb) : vec3(0.0);
    vec3 F = metal ? fresnelSchlick(nv, metalF0(f0, albedo)) : vec3(fresnelRough(nv, f0, smoothness * smoothness));
    float fade = smoothstep(0.50, 0.68, smoothness);
    vec3 k = F * fade;
    if (maxOf(k) < 0.015) return;

    // jitter the normal by roughness; TAA averages the result
    float rough = sq(1.0 - smoothness);
    float r1 = fract(texelFetch(noisetex, px & 255, 0).b + 0.61803399 * float(frameCounter & 255));
    float r2 = ignT(gl_FragCoord.yx, frameCounter);
    vec3 t = normalize(cross(Nv, abs(Nv.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0)));
    vec3 b = cross(Nv, t);
    float ct = sqrt(r1 * rough * rough / max(1.0 - r1 * 0.85, 0.05)) * 0.75;
    float a2 = r2 * TAU;
    vec3 H = normalize(Nv + (t * cos(a2) + b * sin(a2)) * ct);
    vec3 R = reflect(-Vv, H);
    float rnv = dot(R, Nv);
    if (rnv < 0.02) R = normalize(R + Nv * (0.04 - rnv));

    vec3 hit = (isHand(depth) || -view.z > 48.0 || rough > 0.35) ? vec3(0.0) : traceSSR(depthtex1, view + Nv * 0.02 * (1.0 + -view.z * 0.02), R, r2, SSR_STEPS);
    vec3 refl;
    if (hit.z >= 0.999) {
        refl = min(textureLod(colortex4, rt(hit.xy), 0.0).rgb, vec3(24.0));
    } else {
        vec3 Rs = dirToScene(R);
        vec4 vox = vec4(0.0);
#ifdef VOXEL_REFLECTIONS
        if (!isHand(depth)) {
            vec3 fN = decodeNormal(unpack2x8(g2.z));
            if (dot(Rs, fN) > 0.0) {
                CloudParams cp = CloudParams(vCloudP.xy, vCloudP.z, vCloudP.w, 0.0);
                vox = rayReflectionFast(viewToScene(view) + fN * 0.04, Rs, r1, 0.0016 + rough * 0.20, LightEnv(vDirect, vec3(0.0), vPX, vNX, vPY, vNY, vPZ, vNZ), vLightDir, cp);
            }
            if (vox.a < 0.999 && hit.z <= 0.0) { hit = ssrTail(depthtex1, view, R); hit.z *= smoothstep(0.36, 0.10, Rs.y) * (1.0 - vox.a); }
        }
#endif
        vec3 env = vec3(0.0);
        if (vox.a < 0.999) {
#ifdef WORLD_OVERWORLD
            float skyV = smoothstep(0.45, 0.95, lm.y);
            if (skyV > 0.0) env = skyCloudy(vec3(Rs.x, abs(Rs.y) * 0.98 + 0.02, Rs.z)) * skyV;
            if (skyV < 1.0) {
                LightEnv le = LightEnv(vec3(0.0), vec3(0.0), vPX, vNX, vPY, vNY, vPZ, vNZ);
                env += ambientFrom(le, Rs) * 0.10 * lm.y * (1.0 - skyV);
            }
#else
            env = skyClear(Rs) * 0.8;
#endif
            if (vox.a > 0.0) env = mix(env, vox.rgb, vox.a);
        } else {
            env = vox.rgb;
        }
        refl = hit.z > 0.0 ? mix(env, min(textureLod(colortex4, rt(hit.xy), 0.0).rgb, vec3(24.0)), hit.z) : env;
    }

    outScene.rgb = outScene.rgb * (metal ? vec3(1.0) : 1.0 - k) + refl * k;
#endif
}
#endif
