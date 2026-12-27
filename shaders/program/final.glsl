// Exposure, bloom, film curve, grade and finishing.
#define FULL_OUTPUT
#include "/lib/settings.glsl"
#include "/lib/uniforms.glsl"
#include "/lib/common.glsl"
#include "/lib/space.glsl"
#include "/lib/bloomtiles.glsl"
#include "/lib/weather.glsl"
uniform sampler2D colortex3;
#ifdef VSH
flat out float vExposure;
flat out vec3 vMood;
void main() {
    gl_Position = ftransform();
#ifdef WORLD_OVERWORLD
    vMood = vec3(dayAmount(), max(overcastBase(), rainStrength), duskAmount() * SUNSET_COLOR);
#else
    vMood = vec3(0.0);
#endif
    vExposure = exp2(texelFetch(colortex3, ivec2(viewWidth * 0.5, viewHeight * 0.5), 0).a + EXPOSURE);
}
#endif
#ifdef FSH
flat in float vExposure;
flat in vec3 vMood;    // x: daylight, y: overcast, z: dusk
uniform sampler2D colortex0, colortex10;
uniform sampler2D noisetex;
layout(location = 0) out vec4 outColor;

vec3 bloomSample(vec2 uv, int i) {
    vec3 t = bloomTile(i);
    return textureLod(colortex10, uv * t.z + t.xy, 0.0).rgb;
}

// Log-domain film curve with channel crosstalk: highlights lose colour on the
// way to white instead of clipping to a primary.
vec3 filmCurve(vec3 c) {
    const float k = 0.065;
    c = mix(c, vec3(dot(c, vec3(0.30, 0.52, 0.18))), k);
    const float lo = -8.3, hi = 4.6;
    vec3 x = sat((log2(max(c, vec3(1e-8))) - lo) / (hi - lo));
    // sigmoid through (pivot, pivotOut) — 3 pows instead of 6 (bit-exact)
    const float p = 0.470, po = 0.285;
    const float slope = 2.05 * CONTRAST;
    vec3 isHi = step(vec3(p), x);
    vec3 base = mix(x * (1.0 / p), (1.0 - x) * (1.0 / (1.0 - p)), isHi);
    vec3 expo = mix(vec3(slope * p / po), vec3(slope * (1.0 - p) / (1.0 - po)), isHi);
    vec3 pw = pow(max(base, vec3(1e-5)), expo);
    vec3 y = mix(po * pw, 1.0 - (1.0 - po) * pw, isHi);
    float l = dot(y, vec3(0.30, 0.52, 0.18));
    return sat(mix(vec3(l), y, 1.0 + k * 0.6));
}

void main() {
    ivec2 px = ivec2(gl_FragCoord.xy);
    vec2 uv = gl_FragCoord.xy * pixelSize;
    vec3 orig = texelFetch(colortex0, px, 0).rgb;
    vec3 c = orig;

#if defined TAA
    // contrast-limited sharpening
    if (SHARPENING > 0.0) {
        ivec2 lim = ivec2(viewSize) - 1;
        vec3 n = texelFetch(colortex0, min(px + ivec2(0, 1), lim), 0).rgb;
        vec3 s = texelFetch(colortex0, max(px - ivec2(0, 1), ivec2(0)), 0).rgb;
        vec3 e = texelFetch(colortex0, min(px + ivec2(1, 0), lim), 0).rgb;
        vec3 w = texelFetch(colortex0, max(px - ivec2(1, 0), ivec2(0)), 0).rgb;
        float ln = luma(n), ls = luma(s), le = luma(e), lw = luma(w), lc = luma(c);
        float mn = min(lc, min(min(ln, ls), min(le, lw))), mx = max(lc, max(max(ln, ls), max(le, lw)));
        float amt = sqrt(sat(min(mn, 2.0 * lc + 0.02 - mx) / max(mx, 1e-5))) * -0.20 * SHARPENING * (RENDER_SCALE < 100 ? 1.25 : 1.0);
        c = max((c + (n + s + e + w) * amt) / (1.0 + 4.0 * amt), vec3(0.0));
    }
#endif

#ifdef LENS_EFFECTS
    // slight colour fringing toward the corners, as in a real lens (reuses orig instead of 2 center fetches)
    vec2 du = uv - 0.5;
    vec2 fr = du * dot(du, du) * 0.0042;
    c.r += textureLod(colortex0, uv - fr, 0.0).r - orig.r;
    c.b += textureLod(colortex0, uv + fr, 0.0).b - orig.b;
    c = max(c, vec3(0.0));
#endif

    if (BLOOM_STRENGTH > 0.0) {
        vec3 b0 = bloomSample(uv, 0), b1 = bloomSample(uv, 1);
        vec3 b = b0 * 0.30 + b1 * 0.24 + bloomSample(uv, 2) * 0.18 + bloomSample(uv, 3) * 0.13 + bloomSample(uv, 4) * 0.09 + bloomSample(uv, 5) * 0.06;
        float k = (0.055 + 0.05 * rainStrength + (isEyeInWater == 1 ? 0.10 : 0.0)) * BLOOM_STRENGTH;
#ifdef WORLD_NETHER
        k += 0.04 * BLOOM_STRENGTH;
#endif
        c = mix(c, b, min(k, 0.6));
  #ifdef LENS_EFFECTS
        // halation: strong light scatters back through the red layer of the film (reuses b0, b1)
        vec3 h = (b0 + b1) * 0.5;
        c += max(h - 1.2 / vExposure, vec3(0.0)) * vec3(0.050, 0.014, 0.004) * BLOOM_STRENGTH;
  #endif
    }

    c *= vExposure;
    c *= mix(vec3(1.0), vec3(0.945, 1.000, 1.075), vMood.x * (0.35 + 0.65 * vMood.y) * (1.0 - 0.8 * sat(vMood.z)));   // cold daylight

    // rod vision: colours drain toward blue-grey where it is really dark
    float l = luma(c);
    float rod = (1.0 - smoothstep(0.004, 0.11, l)) * NIGHT_DESATURATION;
    c = mix(c, l * vec3(0.80, 1.00, 1.24), rod * 0.62);

    // vignette before the curve, so it behaves like a lens
    vec2 vc = (uv - 0.5) * vec2(mix(1.0, aspectRatio, 0.35), 1.0);
    c *= exp2(-dot(vc, vc) * 2.0 * VIGNETTE);

    c = filmCurve(c * 0.86);

    // grade in display space
    // milky blacks of a damp grey day; nights keep theirs
    c = mix(c, vec3(0.125, 0.140, 0.158), 0.105 * vMood.x * vMood.y);
    float y = luma(c);
    float satu = SATURATION * (1.0 + 0.30 * vMood.z) * mix(1.0, 0.90, smoothstep(0.55, 1.0, y));
    c = max(mix(vec3(y), c, satu), vec3(0.0));
    vec3 shTint = vec3(0.955, 1.000, 1.060), hiTint = vec3(1.028, 1.002, 0.955);
    vec3 tint = mix(shTint, hiTint, smoothstep(0.08, 0.72, y));
    c *= mix(vec3(1.0), tint, SPLIT_TONE);

    // grain: strongest in the mid shadows
    if (FILM_GRAIN > 0.0) {
        float g = texelFetch(noisetex, (px + ivec2(frameCounter * 73, frameCounter * 151)) & 255, 0).b - 0.5;
        c += g * 0.020 * FILM_GRAIN * (0.35 + 0.65 * smoothstep(0.0, 0.22, y)) * (1.0 - 0.75 * smoothstep(0.35, 1.0, y));
    }
    c += (hash12(gl_FragCoord.xy + float(frameCounter & 63) * 1.7) - 0.5) / 255.0;

#if LETTERBOX > 0
    float barH = 0.5 * (1.0 - aspectRatio / (float(LETTERBOX) / 100.0));
    if (barH > 0.0 && (uv.y < barH || uv.y > 1.0 - barH)) c = vec3(0.0);
#endif
#if GUIDE > 0
    // composition guides, meant to be switched off before taking the picture
    {
        vec2 g = uv, hpx = 0.75 * pixelSize;
  #if LETTERBOX > 0
        if (barH > 0.0) g.y = (g.y - barH) / (1.0 - 2.0 * barH);
  #endif
        float ln = 0.0;
  #if GUIDE == 1
        vec2 e = min(abs(g - 1.0 / 3.0), abs(g - 2.0 / 3.0));
        ln = max(step(e.x, hpx.x), step(e.y, hpx.y));
  #elif GUIDE == 2
        vec2 e = min(abs(g - 0.381966), abs(g - 0.618034));
        ln = max(step(e.x, hpx.x), step(e.y, hpx.y));
  #else
        vec2 e = abs(g - 0.5);
        ln = max(step(e.x, hpx.x), step(e.y, hpx.y));
        ln = max(ln, max(step(abs(e.x - 0.45), hpx.x) * step(e.y, 0.45), step(abs(e.y - 0.45), hpx.y) * step(e.x, 0.45)));
  #endif
        if (g.y >= 0.0 && g.y <= 1.0) c = mix(c, vec3(luma(c) > 0.5 ? 0.0 : 1.0), ln * 0.35);
    }
#endif
    outColor = vec4(sat(c), 1.0);
}
#endif
