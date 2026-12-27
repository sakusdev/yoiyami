// Runs once per frame on the voxel volume:
//  1. spreads block light colour, one cell per frame (used by water, particles, fallback)
//  2. spreads the positions of the four most important light sources near each cell,
//     so that a pixel can ask "which lamps could reach me?" and trace towards them
//  3. lets lamp light bounce off nearby blocks, picks up their colour and fills the room
#include "/lib/settings.glsl"
layout(local_size_x = 8, local_size_y = 8, local_size_z = 8) in;
const ivec3 workGroups = ivec3(16, 8, 16);

#ifdef VOXEL_LIGHT
#include "/lib/uniforms.glsl"
#include "/lib/common.glsl"
#include "/lib/materials.glsl"
#include "/lib/voxel.glsl"

layout(r32ui) uniform readonly uimage3D voxelMap;   // not as a sampler: Iris 1.10 leaves the atlas sampler on unit 0, which breaks integer textures there
layout(rgba16f) uniform image3D lightVolumeImg;
layout(rgba16ui) uniform uimage3D lightListImg;
layout(rgba16f) uniform image3D bounceImg;
layout(rgba8) uniform readonly image3D voxelColorImg;

const ivec3 DIRS[6] = ivec3[6](ivec3(1, 0, 0), ivec3(-1, 0, 0), ivec3(0, 1, 0), ivec3(0, -1, 0), ivec3(0, 0, 1), ivec3(0, 0, -1));

// 8 KB shared 10x10x10 tile reused across lightList, lightVolume and bounce passes (~4x fewer global 3D imageLoads)
shared uvec2 sTile[1000];
shared uint sAnyList;
shared uint sAnyLVol;
shared uint sAnyBounce;

int sIdx(ivec3 l) { return (l.z * 10 + l.y) * 10 + l.x; }
uvec4 unpackList(uvec2 pk) { return uvec4(pk.x & 65535u, pk.x >> 16u, pk.y & 65535u, pk.y >> 16u); }
vec3  unpackVec3(uvec2 pk) { return vec3(unpackHalf2x16(pk.x), unpackHalf2x16(pk.y).x); }

bool inVolume(ivec3 c) { return all(greaterThanEqual(c, ivec3(0))) && all(lessThan(c, VOXEL_SIZE)); }
uint voxelAt(ivec3 c) { return inVolume(c) ? imageLoad(voxelMap, c).r : 0u; }

uint  bestCode[4];
float bestWeight[4];

void offer(uint code, float w) {
    for (int k = 0; k < 4; k++) if ((bestCode[k] & 32767u) == (code & 32767u) && bestCode[k] != 0u) return;
    for (int k = 0; k < 4; k++) {
        if (w > bestWeight[k]) {
            for (int j = 3; j > k; j--) { bestCode[j] = bestCode[j - 1]; bestWeight[j] = bestWeight[j - 1]; }
            bestCode[k] = code; bestWeight[k] = w;
            return;
        }
    }
}

void offerList(uvec4 l, ivec3 c, ivec3 step1) {
    for (int k = 0; k < 4; k++) {
        if (l[k] == 0u) break;
        ivec3 o = listOffset(l[k]) + step1;
        if (any(greaterThan(abs(o), ivec3(15)))) continue;
        uint raw = voxelAt(c + o);
        if (!voxelEmits(raw)) continue;
        bool seen = (l[k] & 32768u) != 0u;
        float w = lightSourcePower(int(raw & 255u)) / (float(o.x * o.x + o.y * o.y + o.z * o.z) + 0.5);
        offer(listEncode(o) | (seen ? 32768u : 0u), w * (seen ? 1.0 : 0.12));
    }
}

// Does the centre of this cell see the source?
bool cellSees(ivec3 c, ivec3 o) {
    vec3 a = vec3(c) + 0.5, d = vec3(o);
    float len = length(d);
    vec3 dir = d / len;
    vec3 inv = 1.0 / max(abs(dir), vec3(1e-4));
    float t = 0.0;
    ivec3 st = ivec3(sign(dir)), p = c, end = c + o;
    vec3 tm = 0.5 * inv;
    for (int i = 0; i < 46; i++) {
        t = min(tm.x, min(tm.y, tm.z));
        if (tm.x < tm.y && tm.x < tm.z) { p.x += st.x; tm.x += inv.x; }
        else if (tm.y < tm.z)           { p.y += st.y; tm.y += inv.y; }
        else                            { p.z += st.z; tm.z += inv.z; }
        if (p == end) return true;
        uint raw = voxelAt(p);
        if (voxelPartial(raw)) {
            float tn = min(min(tm.x, tm.y), min(tm.z, len));
            if (voxelShapeHit(raw, a + dir * (t + 0.004) - vec3(p), a + dir * tn - vec3(p))) return false;
        } else if (!voxelSeeThrough(raw)) return false;
    }
    return true;
}

void main() {
    ivec3 c = ivec3(gl_GlobalInvocationID);
    uint tid = gl_LocalInvocationIndex;
    int cur = frameCounter & 1, prv = 1 - cur;
    ivec3 pageR = ivec3(0, 0, prv * VOXEL_SIZE.z), pageW = ivec3(0, 0, cur * VOXEL_SIZE.z);
    ivec3 camDelta = ivec3(floor(cameraPosition)) - ivec3(floor(previousCameraPosition));
    ivec3 baseP = ivec3(gl_WorkGroupID) * 8 + camDelta - ivec3(1);
    ivec3 lc = ivec3(gl_LocalInvocationID) + ivec3(1);

    if (tid == 0u) { sAnyList = 0u; sAnyLVol = 0u; sAnyBounce = 0u; }
    memoryBarrierShared();
    barrier();

    uint raw = imageLoad(voxelMap, c).r;
    int id = int(raw & 255u);
    bool emits = voxelEmits(raw), open = voxelOpen(raw);

    for (int k = 0; k < 4; k++) { bestCode[k] = 0u; bestWeight[k] = 0.0; }
    vec3 L = vec3(0.0), B = vec3(0.0);
    if (emits) {
        L = lightSourceColor(id) * lightSourcePower(id);
        offer(listEncode(ivec3(0)) | 32768u, 1e6);
    }

    // ── Phase 1: Tiled lightListImg load + candidate propagation ──
    bool foundList = emits;
    for (uint idx = tid; idx < 1000u; idx += 512u) {
        uint lz = idx / 100u;
        uint rem = idx - lz * 100u;
        uint ly = rem / 10u;
        uint lx = rem - ly * 10u;
        if (int(lx == 0u || lx == 9u) + int(ly == 0u || ly == 9u) + int(lz == 0u || lz == 9u) < 2) {
            ivec3 gp = baseP + ivec3(lx, ly, lz);
            uvec2 pk = uvec2(0u);
            if (inVolume(gp)) {
                uvec4 lv = imageLoad(lightListImg, gp + pageR);
                if (lv.x != 0u) {
                    pk = uvec2(lv.x | (lv.y << 16u), lv.z | (lv.w << 16u));
                    foundList = true;
                }
            }
            sTile[idx] = pk;
        }
    }
    if (foundList) atomicOr(sAnyList, 1u);
    memoryBarrierShared();
    barrier();

    if ((emits || open) && sAnyList != 0u) {
        uvec2 selfPk = sTile[sIdx(lc)];
        if (selfPk.x != 0u) offerList(unpackList(selfPk), c, ivec3(0));
        for (int i = 0; i < 6; i++) {
            uvec2 pk = sTile[sIdx(lc + DIRS[i])];
            if (pk.x != 0u) offerList(unpackList(pk), c, DIRS[i]);
        }
        // re-check one of the four entries each frame
        int k = (frameCounter >> 1) & 3;
        if (bestCode[k] != 0u) {
            ivec3 o = listOffset(bestCode[k]);
            bestCode[k] &= 32767u;
            if (o == ivec3(0) || cellSees(c, o)) bestCode[k] |= 32768u;
        }
    }
    barrier();

    // ── Phase 2: Tiled lightVolumeImg load + colour spread ──
    bool foundLVol = false;
    for (uint idx = tid; idx < 1000u; idx += 512u) {
        uint lz = idx / 100u;
        uint rem = idx - lz * 100u;
        uint ly = rem / 10u;
        uint lx = rem - ly * 10u;
        if (int(lx == 0u || lx == 9u) + int(ly == 0u || ly == 9u) + int(lz == 0u || lz == 9u) < 2) {
            ivec3 gp = baseP + ivec3(lx, ly, lz);
            uvec2 pk = uvec2(0u);
            if (inVolume(gp)) {
                vec3 lv = imageLoad(lightVolumeImg, gp + pageR).rgb;
                if (lv.r + lv.g + lv.b > 0.0) {
                    pk = uvec2(packHalf2x16(lv.rg), packHalf2x16(vec2(lv.b, 0.0)));
                    foundLVol = true;
                }
            }
            sTile[idx] = pk;
        }
    }
    if (foundLVol) atomicOr(sAnyLVol, 1u);
    memoryBarrierShared();
    barrier();

    if (!emits && open && sAnyLVol != 0u) {
        vec3 S = vec3(0.0);
        for (int i = 0; i < 6; i++) {
            uvec2 pk = sTile[sIdx(lc + DIRS[i])];
            if ((pk.x | pk.y) != 0u) S += unpackVec3(pk);
        }
        L = S * (0.985 / 6.0);
        if (id == MAT_WATER) L *= vec3(0.86, 0.95, 0.97);
        else if (id == MAT_LEAVES) L *= 0.8;
        else if (id >= 30 && id <= 45) L *= glassTint(id);
    }

  #ifdef BLOCK_BOUNCE
    barrier();
    // ── Phase 3: Tiled bounceImg load + wall bounce ──
    bool foundBounce = false;
    for (uint idx = tid; idx < 1000u; idx += 512u) {
        uint lz = idx / 100u;
        uint rem = idx - lz * 100u;
        uint ly = rem / 10u;
        uint lx = rem - ly * 10u;
        if (int(lx == 0u || lx == 9u) + int(ly == 0u || ly == 9u) + int(lz == 0u || lz == 9u) < 2) {
            ivec3 gp = baseP + ivec3(lx, ly, lz);
            uvec2 pk = uvec2(0u);
            if (inVolume(gp)) {
                vec3 bv = imageLoad(bounceImg, gp + pageR).rgb;
                if (bv.r + bv.g + bv.b > 0.0) {
                    pk = uvec2(packHalf2x16(bv.rg), packHalf2x16(vec2(bv.b, 0.0)));
                    foundBounce = true;
                }
            }
            sTile[idx] = pk;
        }
    }
    if (foundBounce) atomicOr(sAnyBounce, 1u);
    memoryBarrierShared();
    barrier();

    if ((emits || open) && (sAnyBounce != 0u || sAnyList != 0u)) {
        vec3 own = sAnyBounce != 0u ? unpackVec3(sTile[sIdx(lc)]) : vec3(0.0);
        bool lit = bestCode[0] != 0u || own.r + own.g + own.b > 1e-5;
        bool lightPrep = false;
        int nVis = 0;
        vec3 visOff[4], visCol[4];
        for (int i = 0; i < 6; i++) {
            ivec3 q = c + DIRS[i];
            uint nb = voxelAt(q);
            if (voxelOpen(nb) || voxelEmits(nb)) {
                if (sAnyBounce != 0u) {
                    uvec2 pk = sTile[sIdx(lc + DIRS[i])];
                    if ((pk.x | pk.y) != 0u) B += unpackVec3(pk);
                }
            } else if (lit) {
                if (!lightPrep && bestCode[0] != 0u) {
                    for (int j = 0; j < 4; j++) {
                        if ((bestCode[j] & 32768u) == 0u) continue;
                        ivec3 o = listOffset(bestCode[j]);
                        if (o == ivec3(0)) continue;
                        int lid = int(voxelAt(c + o) & 255u);
                        visOff[nVis] = vec3(o);
                        visCol[nVis] = lightSourceColor(lid) * lightSourcePower(lid);
                        nVis++;
                    }
                    lightPrep = true;
                }
                vec3 E = vec3(0.0);
                vec3 dirF = vec3(DIRS[i]);
                for (int j = 0; j < nVis; j++) {
                    vec3 d = visOff[j] - dirF * 0.5;
                    float d2 = dot(d, d);
                    float dl = sqrt(d2);
                    float nl = max(dot(d, -dirF), 0.0) / dl;
                    E += visCol[j] * (nl / (d2 + 0.5) * sq(sat(1.0 - dl * (1.0 / 16.0))));
                }
                vec3 alb = toLinear(imageLoad(voxelColorImg, q).rgb);
                B += min(alb, vec3(0.80)) * (E * 1.6 + own);
            }
        }
        B *= 0.975 / 6.0;
    }
  #endif

    imageStore(lightVolumeImg, c + pageW, vec4(L, 1.0));
    imageStore(bounceImg, c + pageW, vec4(B, 1.0));
    imageStore(lightListImg, c + pageW, uvec4(bestCode[0], bestCode[1], bestCode[2], bestCode[3]));
}
#else
void main() {}
#endif
