#ifndef LIB_WEATHER
#define LIB_WEATHER
// How grey the sky is, 0..1, without counting rain. Drifts slowly from day to day.
float overcastBase() {
    float o = OVERCAST;
#ifdef WEATHER_DRIFT
    float d = float(worldDay & 255) + float(worldTime) / 24000.0;
    float w = sin(d * 2.3) * 0.6 + sin(d * 5.1 + 1.7) * 0.4;
    o += w * 0.20 * smoothstep(0.0, 0.15, OVERCAST) * smoothstep(1.0, 0.85, OVERCAST);
#endif
    // the night sky opens up a little so that moonlight can reach the ground
    float up = dot(normalize(sunPosition), normalize(gbufferModelView[1].xyz));
    return clamp(o, 0.0, 1.0) * mix(0.42, 1.0, smoothstep(-0.10, 0.12, up));
}
// Clear daytime sky is drawn deeper than it lights the ground, like a polarising filter
float skyDeepen() {
    float up = dot(normalize(sunPosition), normalize(gbufferModelView[1].xyz));
    return mix(1.0, 0.56, smoothstep(0.05, 0.40, up) * (1.0 - overcastBase()) * (1.0 - rainStrength));
}
// 1 around sunrise and sunset
float duskAmount() {
    float up = dot(normalize(sunPosition), normalize(gbufferModelView[1].xyz));
    return smoothstep(-0.20, -0.03, up) * (1.0 - smoothstep(0.08, 0.32, up)) * (1.0 - rainStrength);
}
// ── lightning ──
const vec3 BOLT_COLOR = vec3(0.72, 0.83, 1.00);
// A bolt lives for a few ticks and flickers while it does
float boltFlash() {
#ifdef WORLD_OVERWORLD
    if (lightningBoltPosition.w < 0.5 || LIGHTNING <= 0.0) return 0.0;
    float h = fract(sin(floor(frameTimeCounter * 21.0) * 12.9898) * 43758.5453);
    float d = length(lightningBoltPosition.xz) / 210.0;
    return (0.45 + 0.55 * h * h) * LIGHTNING / (1.0 + d * d);
#else
    return 0.0;
#endif
}
vec3 boltPosition() { return lightningBoltPosition.xyz + vec3(0.0, 90.0, 0.0); }

// ── rainbow ── how visible it is: the rain has passed, the ground is still wet, the sun is low
float rainbowAmount() {
#ifdef WORLD_OVERWORLD
    float up = dot(normalize(sunPosition), normalize(gbufferModelView[1].xyz));
    return RAINBOW * smoothstep(0.08, 0.45, wetness - rainStrength) * (1.0 - rainStrength) * smoothstep(0.02, 0.12, up) * smoothstep(0.66, 0.50, up);
#else
    return 0.0;
#endif
}
float dayAmount() { return smoothstep(-0.12, 0.16, dot(normalize(sunPosition), normalize(gbufferModelView[1].xyz))); }
#endif
