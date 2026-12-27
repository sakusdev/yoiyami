#ifndef LIB_SWASH
#define LIB_SWASH
// Small waves that arrive at the bank, run up and slide back. Shared by the water
// surface (front still travelling) and by the ground next to it (thin sheet on land).
float swashPhase(vec2 w) {
    float n = texture(noisetex, w * (1.0 / 37.0)).r * 1.7 + texture(noisetex, w * (1.0 / 9.0) + 0.3).g * 0.35;
    return fract(frameTimeCounter * 0.155 + n);
}
// on land: x = how far the sheet reaches in blocks, y = foam
vec2 swashReach(vec2 w) {
    float p = swashPhase(w);
    float k = clamp((p - 0.52) / 0.48, 0.0, 1.0);
    float r = k <= 0.0 ? 0.0 : sin(pow(k, 0.62) * 3.14159265) * 0.40;
    return vec2(r, (1.0 - k) * step(0.001, k));
}
// on the water: distance of the front from the bank, and its strength
vec2 swashFront(vec2 w) {
    float p = swashPhase(w);
    float k = p / 0.56;
    return vec2(1.75 * (1.0 - k) * (1.0 - 0.35 * k), k < 1.0 ? smoothstep(0.0, 0.45, k) : 1.0 - smoothstep(1.0, 1.7, k));
}
#endif
