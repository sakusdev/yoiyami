#ifndef LIB_VOXEL
#define LIB_VOXEL
// Block map, light colour, light positions and bounce light around the camera,
// 128 x 64 x 128 cells. Volumes that carry over between frames are stacked twice along Z.
//
// voxelIds: bits 0-7 material, bit 8 "not a full cube", bits 9-16 filled eighths of the block,
// bit 17 "carried by something that moves". Cell (0,0,0): bit 20 is set while such a light exists.

const ivec3 VOXEL_SIZE = ivec3(128, 64, 128);

// scene position -> voxel coordinate
vec3 sceneToVoxel(vec3 scene) { return scene + fract(cameraPosition) + vec3(VOXEL_SIZE / 2); }
bool insideVoxel(vec3 v) { return all(greaterThan(v, vec3(1.0))) && all(lessThan(v, vec3(VOXEL_SIZE) - 1.0)); }
vec3 voxelToBlock(ivec3 c) { return vec3(c - VOXEL_SIZE / 2) + floor(cameraPosition); }

bool voxelPartial(uint raw) { return (raw & 256u) != 0u; }
bool voxelSeeThrough(uint raw) {
    uint id = raw & 255u;
    return raw == 0u || id < 20u || id == 29u || (id >= 30u && id <= 45u);
}
// Can light spread through this cell at all?
bool voxelOpen(uint raw) { return voxelSeeThrough(raw) || voxelPartial(raw); }
const uint LIVE_BIT = 131072u, LIVE_ANY = 1048576u;
bool voxelEmits(uint raw) { uint id = raw & 255u; return id >= 100u && id < 200u; }

// Does the segment a-b (inside one cell, 0..1) cross a filled eighth of a slab, stair or door?
bool voxelShapeHit(uint raw, vec3 a, vec3 b) {
    uint m = (raw >> 9) & 255u;
    if (m == 0u || voxelSeeThrough(raw) || voxelEmits(raw)) return false;
    for (int i = 0; i < 4; i++) {
        ivec3 o = ivec3(step(vec3(0.5), mix(a, b, (float(i) + 0.5) * 0.25)));
        if (((m >> uint(o.x + o.y * 2 + o.z * 4)) & 1u) != 0u) return true;
    }
    return false;
}

// Light list entry: 5 bits per axis (offset + 16) and one "seen from here" bit
ivec3 listOffset(uint v) { return ivec3(int(v & 31u), int((v >> 5) & 31u), int((v >> 10) & 31u)) - 16; }
uint  listEncode(ivec3 o) { uvec3 u = uvec3(o + 16); return u.x | (u.y << 5) | (u.z << 10); }

vec3 volumeUV(vec3 v) {
    v = clamp(v, vec3(0.5), vec3(VOXEL_SIZE) - 0.5);
    return vec3(v.xy, v.z + float((frameCounter & 1) * VOXEL_SIZE.z)) / vec3(VOXEL_SIZE.xy, VOXEL_SIZE.z * 2);
}

#ifdef VOXEL_SAMPLING
uniform sampler3D lightVolume;
vec4 sampleLightVolume(vec3 scene, vec3 n) {
    vec3 v = sceneToVoxel(scene + n * 0.55);
    if (!insideVoxel(v)) return vec4(0.0);
    vec3 e = min(v, vec3(VOXEL_SIZE) - v);
    return vec4(textureLod(lightVolume, volumeUV(v), 0.0).rgb, smoothstep(1.0, 10.0, min(e.x, min(e.y, e.z))));
}
#endif

#endif
