#ifndef LIB_AIRBORNE
#define LIB_AIRBORNE
// Small things in the air close to the eye. Needs voxel.glsl, materials.glsl and voxelIds.

// Ice crystals drift in freezing air and flash when they turn toward the sun
vec3 diamondDustFast(vec3 dir, float dist, float amount, vec3 base, float angle) {
    const float C = 1.1, INV_C = 1.0 / 1.1, R = 0.0036, R2 = R * R;
    float t0 = frameTimeCounter;
    float densThresh = 0.62 * amount;
    float maxDist = min(dist, 9.0);
    float stopT = min(dist, 10.6);
    ivec3 last = ivec3(1 << 20);
    float S = 0.0;
    for (int i = 0; i < 9; i++) {
        float t = 0.8 + float(i) * 0.98;
        if (t > stopT) break;
        ivec3 cell = ivec3(floor((base + dir * t) * INV_C));
        if (cell == last) continue;
        last = cell;
        vec3 h = hash33(vec3(cell & 511) + 3.3);
        if (h.x > densThresh) continue;
        vec3 c = (vec3(cell) + 0.2 + 0.6 * h.yzx) * C - base;
        float td = dot(c, dir);
        if (td < 0.4 || td >= maxDist) continue;
        float d2 = max(dot(c, c) - td * td, 0.0), s = max(R, td * angle);
        float s2 = s * s;
        if (d2 > 14.0 * s2) continue;
        float on = sin(t0 * (1.1 + 2.0 * h.y) + h.z * 40.0);
        if (on < 0.90) continue;
        S += exp2(-d2 / s2 * INV_LN2) * (R2 / s2) * smoothstep(0.90, 0.985, on) * smoothstep(9.0, 5.0, td);
    }
    return vec3(S);
}
vec3 diamondDust(vec3 dir, float dist, float amount) {
    const float C = 1.1;
    float t0 = frameTimeCounter, angle = 0.9 / (gbufferProjection[1].y * viewSize.y);
    vec3 base = mod(cameraPosition, C * 512.0) + vec3(t0 * 0.16, t0 * 0.13, t0 * 0.05);
    return diamondDustFast(dir, dist, amount, base, angle);
}

// Leaves on their way down below autumn trees. rgb: colour, a: cover
bool belowLeaves(vec3 scene) {
    vec3 v = sceneToVoxel(scene);
    if (!insideVoxel(v)) return false;
    ivec3 c = ivec3(floor(v));
    if (!voxelSeeThrough(texelFetch(voxelIds, c, 0).r)) return false;
    for (int i = 1; i < 14; i++) {
        uint b = texelFetch(voxelIds, c + ivec3(0, i, 0), 0).r;
        if ((b & 255u) == uint(MAT_LEAVES)) return true;
        if (b != 0u && !voxelSeeThrough(b)) return false;
    }
    return false;
}
vec4 fallingLeavesFast(vec3 dir, float dist, float amount, vec3 base, float angle) {
    const float C = 1.7, INV_C = 1.0 / 1.7, V = 2.9, INV_V = 1.0 / 2.9, R = 0.082, R2 = R * R;
    float t0 = frameTimeCounter;
    float densThresh = 0.72 * amount;
    float maxDist = min(dist, 16.0);
    float stopT = min(dist, 18.0);
    ivec2 last = ivec2(1 << 20);
    for (int i = 0; i < 13; i++) {
        float t = 0.9 + float(i) * (0.80 + float(i) * 0.045);
        if (t > stopT) break;
        vec3 p = base + dir * t;
        ivec2 cell = ivec2(floor(p.xz * INV_C));
        if (cell == last) continue;
        last = cell;
        vec3 h = hash33(vec3(cell & 511, 7.0));
        if (h.x > densThresh) continue;
        vec3 k = hash33(vec3(cell & 511, 23.0));
        float fall = t0 * (0.50 + 0.35 * k.x) - h.z * V;
        float id = floor((p.y + fall) * INV_V + 0.5);
        vec3 c = vec3((float(cell.x) + 0.28 + 0.44 * h.y) * C, id * V - fall, (float(cell.y) + 0.28 + 0.44 * h.z) * C) - base;
        // Exact geometric reject before 4 trig ops and normalize (|sway| <= 0.51, |q| <= 0.11 + 2*td*angle)
        float td0 = dot(c, dir);
        float pad = 0.65 + (max(td0, 0.0) + 0.65) * (2.0 * angle);
        if (td0 < -0.30 || td0 > maxDist + pad || dot(c, c) - td0 * td0 > pad * pad) continue;
        float a = h.y * 40.0 + id, b = h.z * 40.0 - id * 1.7;
        c.xz += vec2(sin(t0 * 1.15 + a), cos(t0 * 0.95 + b)) * 0.36;
        vec3 n = normalize(vec3(sin(t0 * 1.9 + a) * 1.1, 0.75, cos(t0 * 1.6 + b) * 1.1));
        float dn = dot(dir, n), td = dot(c, n) / (abs(dn) < 0.08 ? (dn < 0.0 ? -0.08 : 0.08) : dn);
        if (td < 0.5 || td > maxDist) continue;
        vec3 q = dir * td - c;
        if (dot(q, q) > 0.012 + td * td * angle * angle * 4.0) continue;
        vec3 ax = normalize(cross(n, vec3(0.31, 0.12, 0.94))), ay = cross(n, ax);
        float sz = max(R, td * angle * 1.2);
        vec2 l = vec2(dot(q, ax), dot(q, ay)) / sz;
        float w = 0.62 * (1.0 - l.x * l.x);
        if (abs(l.x) > 1.0 || abs(l.y) > w || !belowLeaves(c)) continue;
        float hue = fract(h.x * 91.7 + id * 0.37);
        vec3 col = hue < 0.45 ? vec3(0.42, 0.24, 0.040) : hue < 0.75 ? vec3(0.38, 0.13, 0.030) : vec3(0.21, 0.105, 0.045);
        col *= 0.80 + 0.35 * smoothstep(0.0, 0.10, abs(l.y)) * step(0.0, l.y);        // a fold along the middle
        return vec4(col * (0.75 + 0.5 * abs(n.y)), (R2 / (sz * sz)) * smoothstep(16.0, 11.0, td));
    }
    return vec4(0.0);
}
vec4 fallingLeaves(vec3 dir, float dist, float amount) {
    const float C = 1.7;
    float angle = 1.0 / (gbufferProjection[1].y * viewSize.y);
    vec3 base = vec3(mod(cameraPosition.xz, C * 512.0), cameraPosition.y).xzy;
    return fallingLeavesFast(dir, dist, amount, base, angle);
}
#endif
