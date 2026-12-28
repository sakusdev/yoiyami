// Far water of the Distant Horizons mod: sky reflection, glitter and depth colour.
#include "/lib/settings.glsl"
#include "/lib/uniforms.glsl"
#include "/lib/common.glsl"
#include "/lib/space.glsl"
#include "/lib/skymap.glsl"
#include "/lib/weather.glsl"
#ifdef VSH
out vec4 glcolor;
out vec2 lmcoord;
out vec3 vNormal, vScene;
flat out int vMat;
flat out vec3 vDirect, vPY, vLightDir;
flat out vec4 vCloudP;
void main() {
    vec3 view = (gl_ModelViewMatrix * gl_Vertex).xyz;
    vScene = viewToScene(view);
    vNormal = gl_Normal;
    glcolor = gl_Color;
    lmcoord = sat(((gl_TextureMatrix[1] * gl_MultiTexCoord1).xy - 0.03125) / 0.9375);
    vMat = dhMaterialId;
    LightEnv e = fetchLightEnv();
    vDirect = e.direct; vPY = e.py;
    vLightDir = lightDirScene();
    float oc = overcastBase();
    float covC = mix(CLOUD_COVERAGE * (1.0 - 0.34 * oc), 0.95, rainStrength);
    vCloudP = vec4(vec2(0.86, 0.35) * frameTimeCounter * 5.0 * CLOUD_SPEED, 0.86 - covC * 0.80, oc);
    gl_Position = toRegion(gl_ProjectionMatrix * vec4(view, 1.0));
}
#endif
#ifdef FSH
in vec4 glcolor;
in vec2 lmcoord;
in vec3 vNormal, vScene;
flat in int vMat;
flat in vec3 vDirect, vPY, vLightDir;
flat in vec4 vCloudP;
uniform sampler2D noisetex;
uniform sampler2D colortex4;
uniform sampler2D depthtex1;
uniform sampler2D dhDepthTex1;
#include "/lib/lighting.glsl"
#include "/lib/water.glsl"
#include "/lib/clouds.glsl"
/* RENDERTARGETS: 0 */
layout(location = 0) out vec4 outScene;
void main() {
    if (offRegion()) discard;
    float d = length(vScene.xz);
    ivec2 px = ivec2(gl_FragCoord.xy);
    if (d < far - 26.0 + 14.0 * ign(gl_FragCoord.xy) || texelFetch(depthtex1, px, 0).r < 1.0) discard;
    float skyL = skyLightCurve(lmcoord.y);
    if (vMat != DH_BLOCK_WATER) {      // far glass and ice
        vec3 lin = toLinear(glcolor.rgb);
        outScene = vec4(lin * (vPY * skyL + vDirect * sat(vLightDir.y) * 0.3 * skyL), glcolor.a);
        return;
    }
    vec3 V = normalize(gbufferModelViewInverse[3].xyz - vScene), world = vScene + cameraPosition;
    float dist = length(vScene);
    vec3 N = normalize(vNormal);
    if (N.y > 0.5) {
        vec2 s = waterWaves(world.xz, 3).yz * 1.1 / (1.0 + dist * 0.0045);
        N = normalize(vec3(-s.x, 1.0, -s.y));
        float g = dot(N, V);
        if (g < 0.02) N = normalize(N + V * (0.02 - g));
    }
    float nv = sat(dot(N, V)), F = 0.02 + 0.98 * pow5(1.0 - nv);
    F *= mix(1.0, 0.72, smoothstep(200.0, 1500.0, dist));       // rough at this distance: part of it looks up steeper
    float zb = texelFetch(dhDepthTex1, px, 0).r;
    float thick = zb >= 1.0 ? 60.0 : max(dhLinear(zb) - dhLinear(gl_FragCoord.z), 0.0);
    vec3 T = exp2(-waterExtinction() * (thick * INV_LN2));
    CloudParams cp = CloudParams(vCloudP.xy, vCloudP.z, vCloudP.w, 0.0);
    float skyOpen = smoothstep(0.80, 0.97, lmcoord.y);
    float sh = skyOpen > 0.0 ? cloudShadowFast(world, vLightDir, cp) * skyOpen : 0.0;
    vec3 inL = vDirect * sh * (phaseHG(dot(-V, vLightDir), 0.45) * 0.7 + 0.03) * 1.6 + vPY * skyL * 0.42;
    vec3 col = texelFetch(colortex4, px, 0).rgb * T + WATER_SCATTER / (WATER_ABSORB + WATER_SCATTER) * inL * (1.0 - T);
    float skyV = smoothstep(0.35, 0.92, lmcoord.y);
    if (skyV > 0.0) {
        vec3 R = reflect(-V, N);
        R.y = max(R.y, 0.004) + smoothstep(200.0, 1500.0, dist) * 0.05;
        col = mix(col, skyCloudy(normalize(R)) * skyV, F);
    } else {
        col *= (1.0 - F);
    }
    float nl = dot(N, vLightDir);
    if (sh > 0.0 && nl > 0.0 && dot(vDirect, vec3(1.0)) > 1e-6) {
        float a = mix(0.030, 0.075, sat(dist * (1.0 / 1400.0))) + rainStrength * 0.03;
        vec3 H = normalize(V + vLightDir);
        col += vDirect * (sh * min(specGGXFast(sat(dot(N, H)), min(nl, 1.0), nv, a), 200.0) * (0.02 + 0.98 * pow5(1.0 - sat(dot(V, H)))) * 0.9);
    }
    outScene = vec4(max(col, vec3(0.0)), 1.0);
}
#endif
