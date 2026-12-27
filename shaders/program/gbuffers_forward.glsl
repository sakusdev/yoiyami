// Particles, weather and other simple forward geometry.
#include "/lib/settings.glsl"
#include "/lib/uniforms.glsl"
#include "/lib/common.glsl"
#include "/lib/space.glsl"
#include "/lib/materials.glsl"
#include "/lib/skymap.glsl"

#ifdef VSH
out vec2 texcoord;
out vec2 lmcoord;
out vec4 glcolor;
out vec3 vScene;
flat out vec3 vAmbAvg, vDirect, vLightDir;
void main() {
    texcoord = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    lmcoord  = sat(((gl_TextureMatrix[1] * gl_MultiTexCoord1).xy - 0.03125) / 0.9375);
    glcolor  = gl_Color;
    vec3 view = (gl_ModelViewMatrix * gl_Vertex).xyz;
    vScene = viewToScene(view);
#ifdef GB_WEATHER
    // wind-blown rain
    vScene.xz += vec2(0.13, 0.05) * (vScene.y - 4.0);
    view = sceneToView(vScene);
#endif
    LightEnv env = fetchLightEnv();
    vAmbAvg = (env.py + env.ny + env.px + env.nx + env.pz + env.nz) * (1.0 / 6.0);
    vDirect = env.direct;
    vLightDir = lightDirScene();
    gl_Position = toRegion(gl_ProjectionMatrix * vec4(view, 1.0));
}
#endif

#ifdef FSH
in vec2 texcoord;
in vec2 lmcoord;
in vec4 glcolor;
in vec3 vScene;
flat in vec3 vAmbAvg, vDirect, vLightDir;
uniform sampler2D gtexture;
uniform sampler2D noisetex;
#include "/lib/lighting.glsl"
#include "/lib/shadow.glsl"
#define VOXEL_SAMPLING
#include "/lib/voxel.glsl"
#include "/lib/blocklight.glsl"
/* RENDERTARGETS: 0 */
layout(location = 0) out vec4 outScene;

void main() {
    if (offRegion()) discard;
    vec4 c = texture(gtexture, texcoord) * glcolor;
    if (c.a < 0.03) discard;
    vec3 albedo = toLinear(c.rgb);
#ifdef WORLD_OVERWORLD
    float skyL = skyLightCurve(lmcoord.y);
#else
    float skyL = 1.0;
#endif
    vec3 lit = vAmbAvg * skyL + vec3(0.00016) * CAVE_BRIGHTNESS;
    lit += blockLight(lmcoord.x, vScene, vec3(0.0, 1.0, 0.0)) * (2.1 / PI);
#ifndef WORLD_NETHER
    if (dot(vDirect, vec3(1.0)) > 1e-6) {
        float os = openSky(lmcoord.y, 0.70, 0.95);
        if (os > 0.0) {
            float sh = shadowTapHard(sceneToShadow(vScene));
            float mu = dot(normalize(vScene), vLightDir);
            lit += vDirect * (sh * os * (0.10 + phaseHG(mu, 0.5) * 0.9));
        }
    }
#endif
#ifdef GB_WEATHER
    // rain is nearly clear: it mostly bends skylight
    float isRain = smoothstep(0.02, 0.12, albedo.b - albedo.r);
    vec3 rain = lit * vec3(0.62, 0.68, 0.74) * 1.4;
    outScene = vec4(mix(albedo * lit * 1.2, rain, isRain), c.a * mix(0.85, 0.24, isRain));
#else
    // fully lit particles (flames, sparks, portal dust) glow
    float glow = smoothstep(0.985, 1.0, lmcoord.x) * smoothstep(0.12, 0.55, maxOf(albedo));
    vec3 col = albedo * lit + albedo * glow * 2.2 * EMISSION_STRENGTH;
    outScene = vec4(col, c.a);
#endif
}
#endif
