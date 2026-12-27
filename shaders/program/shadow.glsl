#include "/lib/settings.glsl"
#include "/lib/uniforms.glsl"
#include "/lib/common.glsl"
#include "/lib/materials.glsl"

#ifdef VSH
#include "/lib/waving.glsl"
#include "/lib/voxel.glsl"
#include "/lib/season.glsl"
uniform mat4 shadowModelViewInverse;

#ifdef SHADOW_TERRAIN
in vec4 mc_Entity;
in vec4 mc_midTexCoord;
  #ifdef VOXEL_LIGHT
in vec4 at_midBlock;   // xyz: to the centre of the block in 1/64, w: light level (Iris with Sodium)
in vec4 at_tangent;
uniform sampler2D gtexture;
layout(r32ui) uniform uimage3D voxelMap;
layout(rgba8) uniform writeonly image3D voxelColorImg;
    #ifdef RAY_FACES
layout(rgba8) uniform writeonly image3D rayColorImg;
    #endif
    #ifdef VOXEL_REFLECTIONS
layout(rgba16) uniform writeonly image3D rayUVImg;
    #endif
  #endif
#endif

#if defined SHADOW_ENTITIES && defined VOXEL_LIGHT && defined WATER_RIPPLES
#include "/lib/ripples.glsl"
layout(r32ui) uniform uimage2D rippleTouch;
#endif
#if defined SHADOW_ENTITIES && defined FOOTPRINTS
#include "/lib/tracks.glsl"
layout(r32ui) uniform writeonly uimage2D trackImg;
#endif
#if defined SHADOW_ENTITIES && defined LIVE_LIGHTS
uniform int entityId, currentRenderedItemId;
#endif
#if defined SHADOW_ENTITIES && defined VOXEL_LIGHT && (defined WATER_RIPPLES || defined FOOTPRINTS || defined LIVE_LIGHTS)
layout(r32ui) uniform uimage3D voxelMap;
#define blockAt(c) imageLoad(voxelMap, c).r
#endif
#if defined SHADOW_TERRAIN && defined VOXEL_LIGHT && defined AUTO_LIGHTS
// Colour of the glowing part of a sprite: bright and colourful texels count most
int glowId(vec2 tc, float level) {
    vec2 hs = abs(tc - mc_midTexCoord.xy);
    float px = maxOf(vec3(hs * 2.0 * vec2(textureSize(gtexture, 0)), 1.0)), lod = clamp(log2(px) - 3.0, 0.0, 4.0);
    vec3 acc = vec3(0.0);
    float ws = 1e-5;
    for (int i = 0; i < 25; i++) {
        vec4 q = textureLod(gtexture, mc_midTexCoord.xy + hs * ((vec2(i % 5, i / 5) + 0.5) * 0.4 - 1.0), lod);
        vec3 c = toLinear(q.rgb * gl_Color.rgb);
        float mx = maxOf(c), w = q.a * mx * mx * (0.15 + (mx - minOf(c)) / max(mx, 1e-3));
        acc += c * w; ws += w;
    }
    return autoLightId(acc / ws, level);
}
#endif

out vec2 texcoord;
out vec4 glcolor;
flat out int vMat;

float shadowDistortion(vec2 p) { return length(p) * 0.90 + 0.10; }

void main() {
    texcoord = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    glcolor = gl_Color;
    vMat = 0;
    vec4 view = gl_ModelViewMatrix * gl_Vertex;

#ifdef SHADOW_TERRAIN
    int id = int(floor(mc_Entity.x + 0.5));
    vMat = id >= 10000 ? id - 10000 : 0;
    bool evergreen = vMat == MAT_EVERGREEN;
    vMat = matBase(vMat);
    vec3 scene = (shadowModelViewInverse * view).xyz;

  #ifdef VOXEL_LIGHT
    ivec3 v = ivec3(floor(sceneToVoxel(scene + at_midBlock.xyz / 64.0)));
    if (all(greaterThanEqual(v, ivec3(0))) && all(lessThan(v, VOXEL_SIZE))) {
        uint bits = vMat == MAT_PORTAL ? 123u : vMat > 0 ? uint(min(vMat, 253)) : 254u;
        bool autoLight = false;
    #ifdef AUTO_LIGHTS
        // blocks of other mods: lamps tell their light level, glass and leaves show in their texture
        if (vMat == 0) {
            if (at_midBlock.w > 1.5) { autoLight = true; bits = uint(glowId(texcoord, at_midBlock.w)); }
      #if defined SHADOW_TRANSLUCENT
            else bits = uint(MAT_GLASS);
      #elif defined SHADOW_CUTOUT
            else {
                float a = textureLod(gtexture, mc_midTexCoord.xy, 4.0).a;
                if (a < 0.30) bits = uint(MAT_PASS); else if (a < 0.85) bits = uint(MAT_LEAVES);
            }
      #endif
        }
    #endif
    #ifdef RAY_FACES
        // average colour, light level and sprite of this face, for rays that hit it later
        if ((gl_VertexID & 3) == 0 && vMat != MAT_WATER && (!matIsFoliage(vMat) || vMat == MAT_LEAVES)) {
            vec2 hs = abs(texcoord - mc_midTexCoord.xy);
            vec2 spritePx = hs * 2.0 * vec2(textureSize(gtexture, 0));
            vec4 a4 = vec4(0.0);
            for (int k = 0; k < 4; k++) {
                vec4 q = textureLod(gtexture, mc_midTexCoord.xy + hs * (vec2(k & 1, k >> 1) - 0.5), min(4.0, log2(max(spritePx.x, 1.0)) - 1.0));
                a4 += vec4(q.rgb * q.a, q.a);
            }
            if (a4.a > 1.6) {                            // overlays that cover only part of a face do not count
                vec3 fn = normalize(mat3(shadowModelViewInverse) * (gl_NormalMatrix * gl_Normal));
                vec3 lin = toLinear(a4.rgb / a4.a * gl_Color.rgb);
      #if defined WORLD_OVERWORLD && SEASONS != 0
                if (!evergreen) lin = seasonTint(lin, gl_Color.rgb, seasonWeights(seasonCool(temperature)), vMat == MAT_LEAVES, 0.5, 0.5);
      #endif
      #ifdef NATURAL_ALBEDO
                lin = naturalAlbedo(lin, spritePx.x > 20.0 ? 0.35 : 1.0);
      #endif
                vec2 lv = floor(clamp(gl_MultiTexCoord1.xy / 16.0, vec2(0.0), vec2(15.0)));
                int pg = fn.y > 0.5 ? 0 : fn.y < -0.5 ? 1 : fn.x > 0.5 ? 2 : fn.x < -0.5 ? 3 : fn.z > 0.0 ? 4 : 5;
                imageStore(rayColorImg, v + ivec3(0, 0, pg * VOXEL_SIZE.z), vec4(sqrt(lin), (lv.y * 16.0 + lv.x) / 255.0));
      #ifdef VOXEL_REFLECTIONS
                imageStore(rayUVImg, v + ivec3(0, 0, (pg < 2 ? pg : pg < 4 ? 2 : 3) * VOXEL_SIZE.z), vec4(mc_midTexCoord.xy, hs));
      #endif
            }
        }
    #endif
        // Water & foliage never need partial/octant bits or voxelColorImg: 1 atomic per quad
        if (vMat == MAT_WATER || matIsFoliage(vMat)) {
            if ((gl_VertexID & 3) == 0) imageAtomicOr(voxelMap, v, bits);
        } else {
            vec3 am = abs(at_midBlock.xyz);
            // a corner that is not half a block from the centre belongs to a slab, stair, door...
            if (any(lessThan(am, vec3(31.0)))) bits |= 256u;
            bool skipOct = voxelSeeThrough(bits) || voxelEmits(bits);
            // corners on the half-block grid tell which eighths are filled (only read for solid partial blocks)
            if (!skipOct && all(lessThan(min(am, abs(am - 32.0)), vec3(0.6)))) {
                mat3 r = mat3(shadowModelViewInverse);
                vec3 n = normalize(r * (gl_NormalMatrix * gl_Normal));
                vec3 t = normalize(r * (gl_NormalMatrix * at_tangent.xyz));
                vec3 b = cross(t, n) * (at_tangent.w < 0.0 ? -1.0 : 1.0);
                vec2 q = sign(mc_midTexCoord.xy - texcoord);
                vec3 inside = 0.5 - at_midBlock.xyz / 64.0 + (t * q.x + b * q.y - n) * 0.25;
                ivec3 o = ivec3(step(vec3(0.5), inside));
                bits |= 1u << uint(9 + o.x + o.y * 2 + o.z * 4);
            }
            // the faces of a block may disagree about its colour: the highest number wins, whole
            if (autoLight) imageAtomicMax(voxelMap, v, bits); else imageAtomicOr(voxelMap, v, bits);
    #ifdef BLOCK_BOUNCE
            if (!skipOct && (gl_VertexID & 3) == 0) {
                vec4 c = textureLod(gtexture, mc_midTexCoord.xy, 4.0);
                imageStore(voxelColorImg, v, vec4(c.rgb * gl_Color.rgb, 1.0));
            }
    #endif
        }
    }
  #endif

#ifndef WORLD_NETHER
    if (matIsFoliage(vMat)) {
        float sky = sat((gl_MultiTexCoord1.y - 8.0) / 232.0);
        vec3 w0 = scene + cameraPosition;
        bool top = texcoord.y < mc_midTexCoord.y;
        scene += organicOffset(vMat, w0, top) + wavingOffset(vMat, w0, top, sky);
        view = shadowModelView * vec4(scene, 1.0);
    }
#endif
#endif
#if defined SHADOW_ENTITIES && defined VOXEL_LIGHT && defined WATER_RIPPLES
    // bodies and boats that stick out of the water disturb it
    {
        vec3 es = (shadowModelViewInverse * view).xyz;
        vec3 ev = sceneToVoxel(es);
        if (insideVoxel(ev) && all(lessThan(abs(es.xz), vec2(15.5)))) {
            ivec3 ec = ivec3(floor(ev));
            if ((blockAt(ec) & 255u) == 1u && (blockAt(ec + ivec3(0, 1, 0)) & 255u) != 1u) {
                ivec2 rc = ivec2(floor((es.xz + cameraPosition.xz) / RIPPLE_CELL)) - rippleOrigin(cameraPosition);
                for (int k = 0; k < 9; k++) imageAtomicOr(rippleTouch, clamp(rc + ivec2(k % 3 - 1, k / 3 - 1), ivec2(0), ivec2(RIPPLE_SIZE - 1)), 1u);
            }
        }
    }
#endif

#if defined SHADOW_ENTITIES && defined LIVE_LIGHTS
    // light that moves: written into the block map as if a lamp stood there for this frame
    if ((gl_VertexID & 3) == 0) {
        bool item = currentRenderedItemId >= 10100 && currentRenderedItemId < 10200;
        int lid = item ? currentRenderedItemId - 10000 : entityId >= 10100 && entityId < 10200 ? entityId - 10000 : 0;
        if (lid > 0) {
            vec3 es = (shadowModelViewInverse * view).xyz;
            // what the player holds is lit from the eye instead, see heldLight
            bool own = item && dot(relativeEyePosition, relativeEyePosition) < 1.0 && dot(es + relativeEyePosition, es + relativeEyePosition) < 4.0;
            vec3 ev = sceneToVoxel(es + vec3(0.0, item ? 0.15 : 0.45, 0.0));
            if (!own && insideVoxel(ev)) {
                ivec3 ec = ivec3(floor(ev));
                uint val = uint(lid) | 256u | LIVE_BIT, old = imageAtomicCompSwap(voxelMap, ec, 0u, val);
                if (old >= 10u && old < 17u) old = imageAtomicCompSwap(voxelMap, ec, old, val) == old ? 0u : 1u;       // standing in grass
                if (old == 0u || (old & LIVE_BIT) != 0u) imageAtomicOr(voxelMap, ivec3(0), LIVE_ANY);
            }
        }
    }
#endif

#if defined SHADOW_ENTITIES && defined FOOTPRINTS
    // whatever touches the ground leaves a print there
    {
        vec3 es = (shadowModelViewInverse * view).xyz;
        if (all(lessThan(abs(es.xz), vec2(15.4))) && insideVoxel(sceneToVoxel(es))) {
            vec3 w = es + cameraPosition;
            uint below = blockAt(ivec3(floor(sceneToVoxel(es - vec3(0.0, 0.07, 0.0)))));
            if (below != 0u && !voxelSeeThrough(below) && !voxelEmits(below) && (fract(w.y + 0.03) < 0.09 || (voxelPartial(below) && fract((w.y + 0.03) * 8.0) < 0.6))) {
                // the sides of a leg point outward: press from its corners to the inside
                vec3 n = mat3(shadowModelViewInverse) * (gl_NormalMatrix * gl_Normal);
                vec2 inward = abs(n.y) < 0.6 * length(n) ? -normalize(n.xz + 1e-6) : vec2(0.0);
                uint now = (1u << 31) | (trackTime() << 18);
                for (int s = 0; s < 3; s++) {
                    ivec2 c = ivec2(floor(w.xz * TRACK_CELLS + inward * (0.6 + float(s) * 1.6)));
                    for (int k = 0; k < 9; k++) {
                        ivec2 q = c + ivec2(k % 3 - 1, k / 3 - 1);
                        imageStore(trackImg, q & (TRACK_SIZE - 1), uvec4(now | trackKey(q, w.y)));
                    }
                }
            }
        }
    }
#endif

#ifdef WORLD_NETHER
    // Nether never reads the shadow map; shadow pass only populates the voxel grid above.
    gl_Position = vec4(2.0, 2.0, 2.0, 1.0);
#else
    gl_Position = gl_ProjectionMatrix * view;
    gl_Position.xy /= shadowDistortion(gl_Position.xy);
    gl_Position.z *= 0.25;
#endif
}
#endif

#ifdef FSH
in vec2 texcoord;
in vec4 glcolor;
flat in int vMat;
uniform sampler2D gtexture;

/* RENDERTARGETS: 0 */
layout(location = 0) out vec4 outColor;

void main() {
#if defined SHADOW_SOLID
    // Opaque shadow casters never need alpha discard or shadowcolor0 tinting -> enables Early-Z
    outColor = vec4(1.0);
#elif defined SHADOW_CUTOUT
    if (textureLod(gtexture, texcoord, 0.0).a < 0.1) discard;
    outColor = vec4(1.0);
#else
    if (vMat == MAT_WATER) { outColor = vec4(1.0, 1.0, 1.0, 0.0); return; }
    vec4 c = textureLod(gtexture, texcoord, 0.0);
    if (c.a < 0.1) discard;
    c.rgb *= glcolor.rgb;
    float a = sat(c.a * 1.35);
    outColor = vec4(mix(vec3(1.0), c.rgb, a), 1.0);
#endif
}
#endif
