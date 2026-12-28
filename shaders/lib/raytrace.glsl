#ifndef LIB_RAYTRACE
#define LIB_RAYTRACE
// Rays through the block map, for what the screen cannot show: light bounced by sunlit walls behind
// the camera, and reflections of things outside the picture. Reaches about 60 blocks.
//
// rayColor: average colour of every visible block face (gamma 2) and the light in front of it,
//           six pages along Z: +y -y +x -x +z -z
// rayUV:    where the face's sprite sits in the block atlas (centre, half size), four pages: +y -y x z
//
// Needs materials.glsl, voxel.glsl, skymap.glsl, lighting.glsl, shadow.glsl and clouds.glsl.

#ifndef HAVE_VOXEL_IDS
uniform usampler3D voxelIds;
#endif
uniform sampler3D rayColor;
#ifdef RAY_TEXTURED
uniform sampler3D rayUV;
#endif

struct RayHit {
    float t;        // distance in blocks
    vec3 n;         // face normal
    ivec3 cell;
    uint raw;
    vec3 tint;      // colour of the glass passed on the way
    vec3 local;     // hit position inside the block, 0..1
                    // a ray that leaves the map keeps its way out in t and cell, with raw = 0
};

int rayColorPage(vec3 n) { return n.y > 0.5 ? 0 : n.y < -0.5 ? 1 : n.x > 0.5 ? 2 : n.x < -0.5 ? 3 : n.z > 0.0 ? 4 : 5; }
int rayUVPage(vec3 n)    { return n.y > 0.5 ? 0 : n.y < -0.5 ? 1 : abs(n.x) > 0.5 ? 2 : 3; }

vec4 faceColor(ivec3 c, vec3 n) { return texelFetch(rayColor, c + ivec3(0, 0, rayColorPage(n) * VOXEL_SIZE.z), 0); }
vec2 faceLight(float a) { // sky and block light level, 0..1
    int v = int(a * 255.0 + 0.5);
    return vec2(float(v >> 4), float(v & 15)) * (1.0 / 15.0);
}

#ifdef RAY_TEXTURED
vec4 faceTextureUV(RayHit h, vec3 dir, float cone, out vec2 uvCenter) {
    vec4 s = texelFetch(rayUV, h.cell + ivec3(0, 0, rayUVPage(h.n) * VOXEL_SIZE.z), 0);
    uvCenter = s.xy;
    if (s.z <= 0.0) return vec4(-1.0);
    vec2 f = abs(h.n.y) > 0.5 ? h.local.xz : abs(h.n.x) > 0.5 ? vec2(h.local.z, 1.0 - h.local.y) : vec2(h.local.x, 1.0 - h.local.y);
    vec2 px = vec2(textureSize(RAY_ATLAS, 0)) * s.zw * 2.0;
    float lod = log2(max(px.x * h.t * cone / max(abs(dot(dir, h.n)), 0.2), 1.0));
    vec4 c = textureLod(RAY_ATLAS, s.xy + s.zw * clamp(f * 2.0 - 1.0, vec2(-0.98), vec2(0.98)), min(lod, 4.0));
    return vec4(c.rgb, px.x > 20.0 ? c.a : -c.a - 2.0);     // negative alpha marks a low resolution sprite
}
vec4 faceTexture(RayHit h, vec3 dir, float cone) {
    vec2 dummy;
    return faceTextureUV(h, dir, cone, dummy);
}
#endif

// First filled eighth of a slab, stair or door on the way through its cell. a: entry point, 0..1
bool eighthHit(uint mask, vec3 a, vec3 dir, vec3 inv, float len, out float t, inout vec3 n) {
    vec3 q = clamp(a * 2.0, vec3(0.0), vec3(1.99999));
    ivec3 c = ivec3(q), st = ivec3(sign(dir));
    vec3 f = q - vec3(c);
    vec3 hinv = inv * 0.5;
    vec3 tm = mix(f, 1.0 - f, step(vec3(0.0), dir)) * hinv;
    t = 0.0;
    for (int i = 0; i < 4; i++) {
        if (((mask >> uint(c.x + c.y * 2 + c.z * 4)) & 1u) != 0u) return true;
        if (tm.x < tm.y && tm.x < tm.z) { t = tm.x; c.x += st.x; tm.x += hinv.x; n = vec3(-float(st.x), 0.0, 0.0); }
        else if (tm.y < tm.z)           { t = tm.y; c.y += st.y; tm.y += hinv.y; n = vec3(0.0, -float(st.y), 0.0); }
        else                            { t = tm.z; c.z += st.z; tm.z += hinv.z; n = vec3(0.0, 0.0, -float(st.z)); }
        if (any(greaterThan(uvec3(c), uvec3(1u))) || t > len) return false;
    }
    return false;
}

// a: start in voxel coordinates. rnd decides whether a ray slips through a leaf block.
bool castRay(vec3 a, vec3 dir, float maxT, int steps, float rnd, out RayHit h) {
    h.tint = vec3(1.0); h.t = maxT; h.n = -dir; h.cell = ivec3(0); h.raw = 0u; h.local = vec3(0.5);
    dir += vec3(lessThan(abs(dir), vec3(1e-5))) * 2e-5;
    vec3 inv = 1.0 / abs(dir);
    ivec3 st = ivec3(sign(dir)), p = ivec3(floor(a));
    vec3 f = fract(a);
    vec3 tm = mix(f, 1.0 - f, step(vec3(0.0), dir)) * inv;
    int axis = -1;
    float t = 0.0;
    uint last = 0u;
    for (int i = 0; i < steps; i++) {
        uint raw = texelFetch(voxelIds, p, 0).r;
        if (raw != 0u) {
            int id = int(raw & 255u);
            float tn = min(tm.x, min(tm.y, tm.z));
            bool hit = false;
            float dt = 0.0;
            vec3 n = axis < 0 ? -dir : (axis == 0 ? vec3(-float(st.x), 0.0, 0.0) : axis == 1 ? vec3(0.0, -float(st.y), 0.0) : vec3(0.0, 0.0, -float(st.z)));
            vec3 hn = n;
            if (voxelPartial(raw)) {
                uint mask = (raw >> 9) & 255u;
                if (mask != 0u && !voxelSeeThrough(raw)) hit = eighthHit(mask, a + dir * t - vec3(p), dir, inv, tn - t, dt, hn);
            } else if (i > 0) {
                if (!voxelSeeThrough(raw)) hit = true;
#ifdef RAY_TEXTURED
                else if (id == MAT_LEAVES) {
                    h.t = t; h.n = n; h.cell = p; h.local = a + dir * t - vec3(p);
                    float al = faceTexture(h, dir, 0.002).a;
                    hit = (al < -1.5 ? -al - 2.0 : al) > 0.5 || al == -1.0;
                }
#else
                else if (id == MAT_LEAVES) { hit = rnd < 0.62; rnd = fract(rnd * 7.31 + 0.27); }
#endif
                else if (id >= 30 && id <= 45) { if (raw != last) h.tint *= glassTint(id); }
            }
            if (hit) {
                h.t = t + dt; h.n = hn; h.cell = p; h.raw = raw;
                h.local = clamp(a + dir * h.t - vec3(p), vec3(0.0), vec3(1.0));
                return h.t < maxT;
            }
        }
        last = raw;
        if (tm.x < tm.y && tm.x < tm.z) {
            t = tm.x; p.x += st.x; tm.x += inv.x; axis = 0;
            if (uint(p.x) >= uint(VOXEL_SIZE.x)) { p.x -= st.x; h.t = t; h.cell = p; return false; }
        } else if (tm.y < tm.z) {
            t = tm.y; p.y += st.y; tm.y += inv.y; axis = 1;
            if (uint(p.y) >= uint(VOXEL_SIZE.y)) { p.y -= st.y; h.t = t; h.cell = p; return false; }
        } else {
            t = tm.z; p.z += st.z; tm.z += inv.z; axis = 2;
            if (uint(p.z) >= uint(VOXEL_SIZE.z)) { p.z -= st.z; h.t = t; h.cell = p; return false; }
        }
        if (t >= maxT) return false;
    }
    return false;
}

// Things near the rim of the map fade out, so that nothing pops while walking
float rayEdge(RayHit h) {
    vec3 c = vec3(h.cell) + 0.5, e = min(c, vec3(VOXEL_SIZE) - c);
    return smoothstep(1.0, 9.0, min(e.x, min(e.y, e.z)));
}

// Light leaving a face that a ray has found. scene: hit position, cloud: cloud shadow there
vec3 rayRadiance(RayHit h, vec3 scene, vec3 alb, vec2 lv, vec3 L, float cloud, LightEnv env) {
#if defined WORLD_OVERWORLD
    float skyL = skyLightCurve(lv.x);
#else
    float skyL = 1.0;
#endif
    vec3 E = ambientFrom(env, h.n) * skyL;
#ifndef WORLD_NETHER
    bool leaf = (h.raw & 255u) == uint(MAT_LEAVES);
    float nl = leaf ? 0.45 : dot(h.n, L);
    if (nl > 0.0 && dot(env.direct, vec3(1.0)) > 1e-6) {
        vec3 ndc = sceneToShadow(scene + h.n * 0.06 + L * (leaf ? 0.6 : 0.02));
        float far01 = shadowFade(ndc);
        vec3 sh = vec3(openSky(lv.x, 0.88, 0.96));
        if (far01 < 1.0) sh = mix(shadowTapLitFirst(ndc - vec3(0.0, 0.0, 0.002)), sh, far01);
        E += env.direct * sh * (nl * cloud / PI);
    }
#endif
    return alb * E;
}
#endif
