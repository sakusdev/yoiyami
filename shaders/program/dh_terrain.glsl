// Far terrain drawn by the Distant Horizons mod: plain coloured blocks, no textures.
#include "/lib/settings.glsl"
#include "/lib/uniforms.glsl"
#include "/lib/common.glsl"
#include "/lib/space.glsl"
#include "/lib/materials.glsl"
#ifdef WORLD_OVERWORLD
#include "/lib/season.glsl"
#endif
#ifdef VSH
#ifdef WORLD_OVERWORLD
flat out vec3 vSeason;
#endif
out vec4 glcolor;
out vec2 lmcoord;
out vec3 vNormal, vScene;
flat out int vMat;
flat out float vSnow;
uniform sampler2D colortex7;
void main() {
    vec3 view = (gl_ModelViewMatrix * gl_Vertex).xyz;
    vScene = viewToScene(view);
    vNormal = gl_Normal;
    glcolor = gl_Color;
    lmcoord = sat(((gl_TextureMatrix[1] * gl_MultiTexCoord1).xy - 0.03125) / 0.9375);
    vMat = dhMaterialId;
    vec3 st = texelFetch(colortex7, ivec2(9, 0), 0).xyz;
    vSnow = st.x;
#ifdef WORLD_OVERWORLD
    vSeason = seasonWeights(st.z);
#endif
    gl_Position = toRegion(gl_ProjectionMatrix * vec4(view, 1.0));
}
#endif
#ifdef FSH
#ifdef WORLD_OVERWORLD
flat in vec3 vSeason;
#endif
in vec4 glcolor;
in vec2 lmcoord;
in vec3 vNormal, vScene;
flat in int vMat;
flat in float vSnow;
uniform sampler2D noisetex;
/* RENDERTARGETS: 0,1,2,11 */
layout(location = 0) out vec4 outScene;
layout(location = 1) out vec4 outAlbedo;
layout(location = 2) out vec4 outNormal;
layout(location = 3) out vec4 outMaterial;
#ifdef DH_GENERIC
void main() { discard; outScene = outAlbedo = outNormal = outMaterial = vec4(0.0); }
#else
void main() {
    if (offRegion()) discard;
    // the game's own chunks take over close by
    float d = length(vScene.xz);
    if (d < far - 26.0 + 14.0 * ign(gl_FragCoord.xy)) discard;
    vec3 N = normalize(vNormal), world = vScene + cameraPosition;
    vec3 lin = toLinear(glcolor.rgb);
    int m = 0;
    Material mt = Material(0.14, 0.04, 0.0, 0.0, 0.85);
    float ao = 1.0;
    bool leaves = vMat == DH_BLOCK_LEAVES;
    if (leaves) { m = MAT_LEAVES; mt.sss = 0.7; mt.smoothness = 0.26; }
    else if (vMat == DH_BLOCK_LAVA) { m = 105; mt.emission = 0.55; }
    else if (vMat == DH_BLOCK_ILLUMINATED) { m = 103; mt.emission = 0.7; }
    else if (vMat == DH_BLOCK_METAL) mt.smoothness = 0.55;
    else if (vMat == DH_BLOCK_GRASS || vMat == DH_BLOCK_DIRT || vMat == DH_BLOCK_SAND) mt.smoothness = 0.08;

  #if defined WORLD_OVERWORLD && SEASONS != 0 && SEASONS != 3
    if (vSeason.x + vSeason.y + vSeason.z > 0.0 && (leaves || vMat == DH_BLOCK_GRASS) && min(glcolor.r, glcolor.g) - glcolor.b > 0.03) {
        float n1 = texture(noisetex, world.xz * (1.0 / 37.0) + 0.37).r, n2 = texture(noisetex, world.xz * (1.0 / 9.7) + world.y * 0.031).g;
        lin = seasonTint(lin, glcolor.rgb, vSeason, leaves, n1, n2);
    }
  #endif
    // grain the size of blocks, then broad patches, so that flat colours read as ground
    float near01 = smoothstep(900.0, 200.0, d);
    if (near01 > 0.0) {
        vec3 bl = floor(world - N * 0.05);
        float g = hash12(mod(bl.xz, 1024.0) + bl.y * 5.3);
        lin *= 1.0 + (g - 0.5) * (leaves ? 0.46 : 0.26) * near01;
        if (leaves) ao = mix(0.72, 0.55 + 0.45 * hash12(mod(bl.zx, 1024.0) + bl.y * 3.1), near01);
    } else if (leaves) {
        ao = 0.72;
    }
  #ifdef SURFACE_VARIATION
    vec2 q = abs(N.y) > 0.5 ? world.xz : world.xz + world.y * vec2(0.63, 0.41);
    float v1 = texture(noisetex, q * (1.0 / 71.0)).r, v2 = texture(noisetex, q * (1.0 / 17.0) + 0.4).g;
    float vMix = v1 * 0.55 + v2 * 0.45;
    lin *= mix(0.62, 1.30, vMix);
    lin *= mix(vec3(1.0), mix(vec3(1.10, 0.99, 0.82), vec3(0.93, 1.00, 1.03), smoothstep(0.30, 0.68, v1)), 0.8);
  #endif
  #ifdef NATURAL_ALBEDO
    if (mt.emission < 0.05) {
        float gr = sat((lin.g - max(lin.r, lin.b)) / max(lin.g, 1e-3) * 3.0);
        lin = mix(lin, vec3(luma(lin)), 0.10 + 0.26 * gr);
        lin *= mix(vec3(0.82), vec3(0.80, 0.72, 0.62), gr);
    }
  #endif
  #ifdef WORLD_OVERWORLD
    if (biome_precipitation == 1 && wetness > 0.0 && lmcoord.y > 0.80) {
        float wet = wetness * smoothstep(0.80, 0.97, lmcoord.y);
        lin *= mix(1.0, 0.62, wet);
        mt.smoothness = mix(mt.smoothness, 0.55, wet * smoothstep(0.5, 0.9, N.y));
    }
    #ifdef SNOW_COVER
    if (N.y > 0.35 && lmcoord.y > 0.80) {
      #ifndef SURFACE_VARIATION
        vec2 q = abs(N.y) > 0.5 ? world.xz : world.xz + world.y * vec2(0.63, 0.41);
        float v1 = texture(noisetex, q * (1.0 / 71.0)).r, v2 = texture(noisetex, q * (1.0 / 17.0) + 0.4).g;
        float vMix = v1 * 0.55 + v2 * 0.45;
      #endif
        float s = smoothstep(0.0, 0.16, vSnow * 1.25 - vMix * 1.05 + 0.02) * smoothstep(0.35, 0.80, N.y) * smoothstep(0.80, 0.97, lmcoord.y);
        lin = mix(lin, vec3(0.74, 0.79, 0.86), s);
    }
    #endif
  #endif
    outScene = vec4(0.0, 0.0, 0.0, 15.0 + ao * 0.98);
    outAlbedo = vec4(toSRGB(lin), (float(m) + 0.25) / 255.0);
    outNormal = vec4(encodeNormal(N), pack2x8(encodeNormal(N)), pack2x8(lmcoord));
    outMaterial = vec4(mt.smoothness, mt.f0, sat(mt.emission), sat(mt.sss));
}
#endif
#endif
