#ifndef LIB_AIRBORNE
#define LIB_AIRBORNE
// Small things in the air close to the eye. Needs voxel.glsl, materials.glsl and voxelIds.

// Ice crystals drift in freezing air and flash when they turn toward the sun
vec3 diamondDust(vec3 dir, float dist, float amount) {
    const float C = 1.1, R = 0.0036;
    float t0 = frameTimeCounter, angle = 0.9 / (gbufferProjection[1].y * viewSize.y);
    vec3 base = mod(cameraPosition, C * 512.0) + vec3(t0 * 0.16, t0 * 0.13, t0 * 0.05);
    ivec3 last = ivec3(1 << 20);
    float S = 0.0;
    for (int i = 0; i < 9; i++) {
        float t = 0.8 + float(i) * 0.98;
        if (t > dist) break;
        ivec3 cell = ivec3(floor((base + dir * t) / C));
        if (cell == last) continue;
        last = cell;
        vec3 h = hash33(vec3(cell & 511) + 3.3);
        if (h.x > 0.62 * amount) continue;
        float on = sin(t0 * (1.1 + 2.0 * h.y) + h.z * 40.0);
        if (on < 0.90) continue;
        vec3 c = (vec3(cell) + 0.2 + 0.6 * h.yzx) * C - base;
        float td = dot(c, dir);
        if (td < 0.4 || td > dist) continue;
        float d2 = max(dot(c, c) - td * td, 0.0), s = max(R, td * angle);
        S += exp(-d2 / (s * s)) * (R * R) / (s * s) * smoothstep(0.90, 0.985, on) * smoothstep(9.0, 5.0, td);
    }
    return vec3(S);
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
vec4 fallingLeaves(vec3 dir, float dist, float amount) {
    const float C = 2.4, V = 5.5, R = 0.085;
    float t0 = frameTimeCounter, angle = 1.0 / (gbufferProjection[1].y * viewSize.y);
    vec3 base = vec3(mod(cameraPosition.xz, C * 512.0), cameraPosition.y).xzy;
    ivec2 last = ivec2(1 << 20);
    for (int i = 0; i < 11; i++) {
        float t = 1.0 + float(i) * (0.95 + float(i) * 0.055);
        if (t > dist) break;
        vec3 p = base + dir * t;
        ivec2 cell = ivec2(floor(p.xz / C));
        if (cell == last) continue;
        last = cell;
        vec3 h = hash33(vec3(cell & 511, 7.0));
        if (h.x > 0.42 * amount) continue;
        vec3 k = hash33(vec3(cell & 511, 23.0));
        float fall = t0 * (0.50 + 0.35 * k.x) - h.z * V;
        float id = floor((p.y + fall) / V + 0.5);
        vec3 c = vec3((float(cell.x) + 0.28 + 0.44 * h.y) * C, id * V - fall, (float(cell.y) + 0.28 + 0.44 * h.z) * C) - base;
        float a = h.y * 40.0 + id, b = h.z * 40.0 - id * 1.7;
        c.xz += vec2(sin(t0 * 1.15 + a), cos(t0 * 0.95 + b)) * 0.36;
        vec3 n = normalize(vec3(sin(t0 * 1.9 + a) * 1.1, 0.75, cos(t0 * 1.6 + b) * 1.1));
        float dn = dot(dir, n), td = dot(c, n) / (abs(dn) < 0.08 ? (dn < 0.0 ? -0.08 : 0.08) : dn);
        if (td < 0.5 || td > dist || td > 16.0) continue;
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
        return vec4(col * (0.75 + 0.5 * abs(n.y)), (R * R) / (sz * sz) * smoothstep(16.0, 11.0, td));
    }
    return vec4(0.0);
}
#endif
