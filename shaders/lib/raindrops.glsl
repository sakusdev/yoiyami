#ifndef LIB_RAINDROPS
#define LIB_RAINDROPS
// Water on a pane. xy: how far the drop bends the view (-1..1), z: how much of the pixel is a drop.

// Beads that sit still, grow and dry up again. `px` is the size of a pixel on the glass.
vec3 restingDrops(vec2 p, float cell, float t, float amount, float seed, float px) {
    vec2 q = p / cell, id = floor(q);
    vec3 h = hash33(vec3(id, seed));
    if (h.z > amount) return vec3(0.0);
    float life = fract(t * (0.020 + 0.030 * h.x) + h.y * 13.0);
    float r = cell * mix(0.16, 0.40, h.x * h.x) * smoothstep(0.0, 0.25, life) * smoothstep(1.0, 0.86, life);
    vec2 d = (fract(q) - 0.5 - (h.xy - 0.5) * 0.36) * cell;
    d.y *= 0.90;
    float l = length(d);
    if (l > r || r < 1e-5) return vec3(0.0);
    return vec3(d / r, 1.0) * smoothstep(r, r * 0.72, l) * smoothstep(1.1, 0.35, px / r);
}
// Drops that hang, let go and slide down, leaving a broken trail
vec3 runningDrops(vec2 p, float t, float amount, float px) {
    const vec2 S = vec2(0.105, 0.70);
    float lane = floor(p.x / S.x), h0 = hash12(vec2(lane, 3.1));
    float y = p.y / S.y + t * (0.05 + 0.09 * h0) + h0 * 17.0, row = floor(y), fy = y - row;
    vec3 h = hash33(vec3(lane, row, 5.0));
    if (h.z > amount) return vec3(0.0);
    float s = fract(t * (0.07 + 0.10 * h.x) + h.y * 7.0);
    float pos = mix(0.86, 0.14, s * s * (3.0 - 2.0 * s)) - 0.05 * sin(s * 25.0) * (1.0 - s);
    float wig = (h.y - 0.5) * 0.38 + 0.10 * sin(fy * 8.0 + h.x * 40.0) + 0.05 * sin(fy * 21.0 + h.y * 30.0);
    vec2 d = vec2((p.x / S.x - lane - 0.5 - wig) * S.x, (fy - pos) * S.y);
    float r = mix(0.0095, 0.0185, h.x) * smoothstep(0.0, 0.06, s) * smoothstep(1.0, 0.95, s);
    if (r < 1e-4) return vec3(0.0);
    float vis = smoothstep(1.2, 0.35, px / r);
    vec2 e = d * vec2(1.0, d.y > 0.0 ? 0.62 : 0.86);                 // a longer tail than nose
    float l = length(e);
    if (l < r) return vec3(e / r, 1.0) * smoothstep(r, r * 0.74, l) * vis;
    if (d.y > 0.0 && d.y < 0.5) {
        float fade = exp(-d.y * 4.0);
        // beads left behind
        float n = floor(d.y * 34.0), hb = hash12(vec2(lane * 7.0 + row, n));
        vec2 b = vec2(d.x - (hb - 0.5) * r * 0.5, (fract(d.y * 34.0) - 0.5) / 34.0);
        float rb = r * mix(0.20, 0.50, hb) * fade, lb = length(b);
        if (lb < rb) return vec3(b / rb, 1.0) * smoothstep(rb, rb * 0.65, lb) * smoothstep(1.0, 0.3, px / rb);
        // and a thin film
        float film = smoothstep(r * 0.62, r * 0.25, abs(d.x)) * fade * 0.55;
        return vec3(d.x / r * 1.3 * film, 0.0, film) * vis;
    }
    return vec3(0.0);
}
vec3 paneDrops(vec2 p, float t, float amount, float px, bool upright) {
    vec3 r = upright ? runningDrops(p, t, 0.85 * amount, px) : vec3(0.0);
    if (r.z < 0.5) { vec3 b = restingDrops(p, 0.047, t, 0.52 * amount, 1.0, px); if (b.z > r.z) r = b; }
    if (r.z < 0.5) { vec3 b = restingDrops(p + 0.013, 0.021, t, 0.55 * amount, 2.0, px); if (b.z > r.z) r = b; }
    return r;
}
#endif
