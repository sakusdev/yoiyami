#ifndef LIB_BLOCKLIGHT
#define LIB_BLOCKLIGHT
// Vanilla light level gives the intensity, the voxel volume (if any) the colour.

vec3 heldTint(int item) { return item >= 10100 ? lightSourceColor(item - 10000) : BLOCKLIGHT_TINT; }

// light carried by the player
vec3 heldLight(vec3 scene, vec3 n) {
    float hl = float(max(heldBlockLightValue, heldBlockLightValue2));
    if (hl < 0.5) return vec3(0.0);
  #ifdef LIVE_LIGHTS
    if (dot(relativeEyePosition, relativeEyePosition) >= 1.0) return vec3(0.0);       // seen from outside: the lamp in the hand does it
  #endif
    vec3 d = scene + relativeEyePosition + vec3(0.0, 0.35, 0.0);
    float d2 = dot(d, d);
    if (d2 >= hl * hl) return vec3(0.0);
    float dist = sqrt(d2);
    float nl = dist < 0.9 ? 0.8 : sat(dot(n, -d / dist)) * 0.80 + 0.20;
    return heldTint(heldBlockLightValue >= heldBlockLightValue2 ? heldItemId : heldItemId2) * blockLightCurve((hl - dist) * (1.0 / 15.0)) * nl * 1.5 * BLOCKLIGHT_POWER * BLOCKLIGHT_BRIGHTNESS;
}

vec3 blockLight(float level, vec3 scene, vec3 n) {
    vec3 hl = heldLight(scene, n);
    if (level <= 1e-4) return hl;
    vec3 tint = BLOCKLIGHT_TINT;
#ifdef VOXEL_LIGHT
    vec4 v = sampleLightVolume(scene, n);
    float l = maxOf(v.rgb);
    if (l > 1e-5) tint = mix(tint, v.rgb / l * mix(1.0, 0.85, sat(l)), v.a * smoothstep(0.0, 0.0025, l));
#endif
    return tint * blockLightCurve(level) * BLOCKLIGHT_POWER * BLOCKLIGHT_BRIGHTNESS + hl;
}

#endif
