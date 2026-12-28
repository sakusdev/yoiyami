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
#ifndef GB_WEATHER
out vec2 vCorner;               // place on the particle, 0..1
flat out vec4 vAnchor;          // the same and its texture coordinate at one corner
#endif
flat out vec3 vAmbAvg, vDirect, vLightDir;
void main() {
    texcoord = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    lmcoord  = sat(((gl_TextureMatrix[1] * gl_MultiTexCoord1).xy - 0.03125) / 0.9375);
    glcolor  = gl_Color;
#ifndef GB_WEATHER
    int k = gl_VertexID & 3;
    vCorner = vec2(k < 2 ? 1.0 : 0.0, k == 1 || k == 2 ? 1.0 : 0.0);
    vAnchor = vec4(vCorner, texcoord);
#endif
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
#ifndef GB_WEATHER
in vec2 vCorner;
flat in vec4 vAnchor;
uniform sampler2D depthtex1;
#endif
flat in vec3 vAmbAvg, vDirect, vLightDir;
uniform sampler2D gtexture;
uniform sampler2D noisetex;
#include "/lib/lighting.glsl"
#include "/lib/shadow.glsl"
#include "/lib/water.glsl"
#define VOXEL_SAMPLING
#include "/lib/voxel.glsl"
#include "/lib/blocklight.glsl"
/* RENDERTARGETS: 0 */
layout(location = 0) out vec4 outScene;

#if defined SOFT_PARTICLES && !defined GB_WEATHER
// Smoke and dust without the pixels: the sprite is found from one corner, then read through a wide smooth filter.
// Returns false for everything that is not a whole small sprite, such as crumbs of a broken block.
float spritePx = 0.0;
bool smoothSprite(out vec4 col, bool lamp) {
    col = vec4(0.0);
    vec2 d = vCorner - vAnchor.xy;
    if (min(abs(d.x), abs(d.y)) < 0.004) return false;
    vec2 size = (texcoord - vAnchor.zw) / d, ts = vec2(textureSize(gtexture, 0));
    vec2 n = abs(size) * ts;
    if (min(n.x, n.y) < 6.5 || max(n.x, n.y) > 34.0 || abs(n.x - n.y) > 0.6 || (lamp && n.x <= 12.0)) return false;
    spritePx = n.x;
    vec2 o = vAnchor.zw - vAnchor.xy * size;
    vec2 lo = min(o, o + size) * ts, hi = max(o, o + size) * ts;
    ivec2 a = ivec2(lo + 0.5), b = ivec2(hi + 0.5) - 1;
    float k = max(n.x * (1.0 / 16.0), 1.0);               // large sprites are read coarser
    vec2 p = texcoord * ts / k - 0.5, i = floor(p), f = p - i, g = 1.0 - f;
    vec4 wx = vec4(g.x * g.x * g.x, 0.0, 0.0, f.x * f.x * f.x) * (1.0 / 6.0), wy = vec4(g.y * g.y * g.y, 0.0, 0.0, f.y * f.y * f.y) * (1.0 / 6.0);
    wx.y = (4.0 + f.x * f.x * (3.0 * f.x - 6.0)) * (1.0 / 6.0); wx.z = 1.0 - wx.x - wx.y - wx.w;
    wy.y = (4.0 + f.y * f.y * (3.0 * f.y - 6.0)) * (1.0 / 6.0); wy.z = 1.0 - wy.x - wy.y - wy.w;
    int qx[4];
    for (int x = 0; x < 4; x++) qx[x] = int((i.x + float(x) - 0.5) * k);
    for (int y = 0; y < 4; y++) {
        int qy = int((i.y + float(y) - 0.5) * k);
        if (qy < a.y || qy > b.y) continue;
        float wY = wy[y];
        for (int x = 0; x < 4; x++) {
            int cx = qx[x];
            if (cx < a.x || cx > b.x) continue;
            vec4 t = texelFetch(gtexture, ivec2(cx, qy), 0);
            col += vec4(t.rgb * t.a, t.a) * (wx[x] * wY);
        }
    }
    if (col.a > 1e-4) col.rgb /= col.a;
    return true;
}
#endif

void main() {
    if (offRegion()) discard;
    vec4 c = texture(gtexture, texcoord) * glcolor;
#ifndef GB_WEATHER
    float shade = 1.0, clear = 0.0, dim = 1.0;
    bool lamp = lmcoord.x > 0.985;
  #ifdef SOFT_PARTICLES
    gl_FragDepth = gl_FragCoord.z;
    vec4 sm;
    if (smoothSprite(sm, lamp)) {      // sparks stay sharp, the puffs of an explosion do not
        sm *= glcolor;
        if (sm.b > 0.2 && sm.b - max(sm.r, sm.g * 0.8) > 0.45 * sm.b) c = vec4(sm.rgb, sm.a * 0.8);      // a drop, not a square
        float grey = 1.0 - smoothstep(0.16, 0.34, (maxOf(sm.rgb) - minOf(sm.rgb)) / max(maxOf(sm.rgb), 0.02));
        if (grey > 0.0 && sm.a > 0.002) {
            // a puff: thin at the rim, uneven inside, round in the light, and no hard line where it meets the ground
            float nz = texture(noisetex, vCorner * 0.20 + vAnchor.zw * 7.0 + frameTimeCounter * 0.004).r;
            float a = sm.a * smoothstep(0.10, 0.85, sm.a / max(glcolor.a, 0.05) + (nz - 0.5) * 0.7) * 0.62;
            float zb = texelFetch(depthtex1, ivec2(gl_FragCoord.xy), 0).r;
            if (zb > 0.56) a *= sat((linearDepth(zb) - linearDepth(gl_FragCoord.z)) * 2.6);
            c = mix(c, vec4(mix(sm.rgb, vec3(0.80) * glcolor.rgb, 0.80), a), grey);
            // the haze is laid over the picture by depth: where the puff is thin, keep the depth of what shows through,
            // otherwise the far haze is missing there and the rim turns dark
            float fine = fract(texelFetch(noisetex, ivec2(gl_FragCoord.xy) & 255, 0).b + 0.61803399 * float(frameCounter & 255));
            if (zb > gl_FragCoord.z && zb > 0.56 && c.a < fine * 0.60) gl_FragDepth = zb;
            if (lamp) dim = 1.0 - 0.85 * grey;
            shade = mix(1.0, 0.78 + 0.44 * vCorner.y, grey);
        }
    }
  #endif
    // splashes and drips are drawn in paint blue: make them clear water
    float wtr = isEyeInWater == 1 ? 1.0 : lamp ? 0.0 : smoothstep(0.34, 0.60, (c.b - max(c.r, c.g * 0.8)) / max(c.b, 0.02)) * step(0.2, c.b);
    clear = wtr;
#endif
    if (c.a < 0.004) discard;
#ifdef GB_WEATHER
    if (c.a < 0.03) discard;
#endif
    vec3 albedo = toLinear(c.rgb);
#ifdef WORLD_OVERWORLD
    float skyL = skyLightCurve(lmcoord.y);
#else
    float skyL = 1.0;
#endif
    vec3 lit = vAmbAvg * (isEyeInWater == 1 ? max(diveLight(lmcoord.y), vec3(0.06)) : vec3(skyL)) + vec3(0.00016) * CAVE_BRIGHTNESS;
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
    float glow = dim * smoothstep(0.985, 1.0, lmcoord.x) * smoothstep(0.12, 0.55, maxOf(albedo));
    vec3 col = albedo * lit * shade + albedo * glow * 2.2 * EMISSION_STRENGTH;
    col = mix(col, lit * vec3(0.80, 0.88, 0.92), clear);
    if (isEyeInWater == 1) c.a *= smoothstep(0.50, 0.15, length(vCorner - 0.5));
    outScene = vec4(col, c.a * mix(1.0, isEyeInWater == 1 ? 0.34 : 0.13, clear));
#endif
}
#endif
