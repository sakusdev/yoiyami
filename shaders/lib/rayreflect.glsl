#ifndef LIB_RAYREFLECT
#define LIB_RAYREFLECT
// Needs raytrace.glsl with RAY_TEXTURED, and blocklight.glsl.
#if defined PHOTO_MODE || SSR_QUALITY >= 3
const int RAY_REFL_STEPS = 190;
#else
const int RAY_REFL_STEPS = 140;
#endif
int groundBelow(ivec3 e, out uint raw) {
    raw = 0u;
    for (int k = 0; k <= 30 && e.y - k >= 0; k++) {
        raw = texelFetch(voxelIds, e - ivec3(0, k, 0), 0).r;
        if (!voxelOpen(raw)) return k;
    }
    return 40;
}

// What a reflected ray meets in the block map. a: how sure (0..1). rough widens the footprint.
vec4 rayReflectionFast(vec3 org, vec3 dir, float rnd, float cone, LightEnv env, vec3 L, CloudParams cp) {
    vec3 v = sceneToVoxel(org);
    if (!insideVoxel(v)) return vec4(0.0);
    RayHit h;
    float sure = 1.0;
    bool beyond = false;
    if (!castRay(v, dir, 200.0, RAY_REFL_STEPS, rnd, h)) {
        // Out through a side of the map. If the ground there climbs faster than the ray,
        // the hill goes on and will be hit further out; otherwise this is open sky.
        ivec3 e = h.cell;
        float flat2 = length(dir.xz);
        if (h.t >= 200.0 || flat2 < 0.3 || (e.y > VOXEL_SIZE.y - 2 && dir.y > 0.0)) return vec4(0.0);
        vec2 way = dir.xz / flat2;
        float slope = dir.y / flat2;
        int gap = groundBelow(e, h.raw);
        if (gap > 30) return vec4(0.0);
        ivec3 e2 = e - ivec3(round(vec3(way.x, slope, way.y) * 12.0));
        uint r2;
        float climb = (float(e.y - gap) - float(e2.y - groundBelow(e2, r2))) * (1.0 / 12.0);
        float reach = float(gap) / max(climb - slope, 1e-3);
        sure = smoothstep(110.0, 30.0, reach) * smoothstep(0.02, 0.15, climb - slope);
        if (sure <= 0.0) return vec4(0.0);
        beyond = true;
        h.cell = e - ivec3(0, gap, 0); h.n = vec3(0.0, 1.0, 0.0); h.local = vec3(0.5, 1.0, 0.5);
    }
    vec3 hs = org + dir * h.t;
    vec4 fc = faceColor(h.cell, h.n);
    vec3 alb = fc.rgb * fc.rgb;
    vec2 uvCenter;
    vec4 tx = faceTextureUV(h, dir, cone, uvCenter);
    if (tx.a != -1.0) {
        // the sprite gives the detail, the stored average the tint (reuses uvCenter without a 2nd rayUV fetch)
        vec3 lin = toLinear(tx.rgb), base = toLinear(textureLod(RAY_ATLAS, uvCenter, 4.0).rgb);
        alb = min(alb * mix(vec3(1.0), clamp(lin / max(base, vec3(0.012)), vec3(0.15), vec3(3.0)), 0.9), vec3(0.95));
    }
    if (beyond) alb *= min(1.0, 0.15 / max(luma(alb), 0.01));   // a guess should not stand out
    vec2 lv = faceLight(fc.a);
    int id = int(h.raw & 255u);
    vec3 c = rayRadiance(h, hs, alb, lv, L, cloudShadowFast(hs + cameraPosition, L, cp), env);
    c += alb * blockLight(lv.y, hs, h.n) * (2.1 / PI);
    if (voxelEmits(h.raw)) c += lightSourceColor(id) * (0.35 + 0.65 * maxOf(alb)) * 1.6 * EMISSION_STRENGTH;
    return vec4(min(c, vec3(24.0)) * h.tint, sure);
}
vec4 rayReflection(vec3 org, vec3 dir, float rnd, float cone, LightEnv env, vec3 L) {
    return rayReflectionFast(org, dir, rnd, cone, env, L, computeCloudParams());
}
#endif
