#ifndef LIB_VOXELTRACE
#define LIB_VOXELTRACE
// Needs materials.glsl and voxel.glsl. Walks from a to b and returns what light survives.
uniform usampler3D voxelIds;
uniform usampler3D lightList;

vec3 traceVoxels(vec3 a, vec3 b, ivec3 end) {
    vec3 d = b - a;
    float len = max(length(d), 1e-4);
    vec3 dir = d / len;
    vec3 inv = 1.0 / max(abs(dir), vec3(1e-5));
    ivec3 st = ivec3(sign(dir)), p = ivec3(floor(a));
    vec3 f = fract(a);
    vec3 tm = mix(f, 1.0 - f, step(vec3(0.0), dir)) * inv;
    vec3 tr = vec3(1.0);
    float t = 0.0;
    for (int i = 0; i < 50; i++) {
        if (p == end) return tr;
        uint raw = texelFetch(voxelIds, p, 0).r;
        if (raw != 0u) {
            int id = int(raw & 255u);
            if (voxelPartial(raw)) {
                float tn = min(min(tm.x, tm.y), min(tm.z, len));
                if (voxelShapeHit(raw, a + dir * (t + 0.004) - vec3(p), a + dir * tn - vec3(p))) return vec3(0.0);
                if (id >= 30 && id <= 45) tr *= glassTint(id);
            } else if (i > 0) {
                if (!voxelSeeThrough(raw)) return vec3(0.0);
                if (id >= 30 && id <= 45) tr *= glassTint(id);
                else if (id == MAT_LEAVES) tr *= 0.45;
                else if (id == MAT_WATER) tr *= vec3(0.80, 0.90, 0.92);
            }
            if (maxOf(tr) < 0.02) return vec3(0.0);
        }
        if (tm.x < tm.y && tm.x < tm.z) { t = tm.x; p.x += st.x; tm.x += inv.x; }
        else if (tm.y < tm.z)           { t = tm.y; p.y += st.y; tm.y += inv.y; }
        else                            { t = tm.z; p.z += st.z; tm.z += inv.z; }
        if (t >= len) return tr;
    }
    return tr;
}

// Flames waver: brightness per source, and a small drift of the flame itself
float flicker(int id, vec3 block) {
#ifdef FLICKER
    float amp = (id == 100 || id == 101 || id == 106 || id == 116) ? 0.30 : (id == 107 || id == 115) ? 0.12 : id == 105 ? 0.08 : 0.0;
    if (amp == 0.0) return 1.0;
    float h = hash12(mod(block.xz, 512.0) + block.y * 3.7) * 60.0;
    float t = frameTimeCounter * (id == 105 ? 0.35 : 1.0) + h;
    float s = sin(t * 6.1) * 0.42 + sin(t * 11.7 + 1.3) * 0.30 + sin(t * 2.3 + 0.7) * 0.28;
    s -= 0.9 * pow6(sat(sin(t * 0.83) * sin(t * 1.27 + 2.0)));     // now and then a gust
    return 1.0 + amp * (s * 0.55 - 0.12);
#else
    return 1.0;
#endif
}
vec3 flameDrift(int id, vec3 block) {
#ifdef FLICKER
    if (id != 100 && id != 101 && id != 106 && id != 116) return vec3(0.0);
    float t = frameTimeCounter + hash12(mod(block.xz, 512.0)) * 40.0;
    return vec3(sin(t * 4.7) + sin(t * 7.9 + 1.0) * 0.6, sin(t * 6.3) * 0.7, sin(t * 5.3 + 2.0) + sin(t * 8.7) * 0.6) * 0.030;
#else
    return vec3(0.0);
#endif
}
#endif
