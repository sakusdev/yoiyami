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
flat out float vLogExp, vEyeSky, vDay;
flat out vec3 vExpTint;
flat out vec4 vGrade;  // x: milkAmt, y: satBase, z: bloomK, w: halThresh
void main() {
    vEyeSky = smoothstep(0.25, 0.80, float(eyeBrightnessSmooth.y) * (1.0 / 240.0));
    gl_Position = ftransform();
#ifdef WORLD_OVERWORLD
    vec3 mood = vec3(dayAmount(), max(overcastBase(), rainStrength), duskAmount() * SUNSET_COLOR);
#else
    vec3 mood = vec3(0.0);
#endif
    vLogExp = texelFetch(colortex3, ivec2(viewWidth * 0.5, viewHeight * 0.5), 0).a + EXPOSURE;
    float exposure = exp2(vLogExp);
    vDay = mood.x;
    vec3 coldTint = mix(vec3(1.0), vec3(0.945, 1.000, 1.075), mood.x * (0.35 + 0.65 * mood.y) * (1.0 - 0.8 * sat(mood.z)));
    vExpTint = exposure * coldTint;
    float bk = (0.055 + 0.05 * rainStrength + (isEyeInWater == 1 ? 0.10 : 0.0)) * BLOOM_STRENGTH;
#ifdef WORLD_NETHER
    bk += 0.04 * BLOOM_STRENGTH;
#endif
    vGrade = vec4(0.105 * mood.x * mood.y, SATURATION * (1.0 + 0.30 * mood.z), min(bk, 0.6), 1.2 / exposure);
}
#endif
#ifdef FSH
flat in float vLogExp, vEyeSky, vDay;
flat in vec3 vExpTint;
flat in vec4 vGrade;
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

// Ready-made grades on top of the settings above. Works on display values.
vec3 look(vec3 c) {
#if LOOK == 0
    return c;
#else
    float y = luma(c);
  #if LOOK == 1        // Nordic film: cold, thin colour, blacks that never quite close
    c = mix(vec3(y), c, 0.66);
    c *= mix(vec3(0.86, 0.98, 1.10), vec3(0.96, 1.00, 1.02), smoothstep(0.05, 0.75, y));
    c = c * 0.93 + vec3(0.020, 0.028, 0.035);
  #elif LOOK == 2      // old film: faded, warm lights, greenish shadows
    c = mix(vec3(y), c, 0.86);
    c = mix(c, c * c * (3.0 - 2.0 * c), 0.25);
    c *= mix(vec3(0.93, 1.00, 0.90), vec3(1.09, 1.01, 0.84), smoothstep(0.05, 0.70, y));
    c = c * 0.88 + vec3(0.048, 0.043, 0.036);
  #elif LOOK == 3      // bleach bypass: hard contrast, silver over thin colour
    vec3 o = mix(2.0 * c * y, 1.0 - 2.0 * (1.0 - c) * (1.0 - y), step(0.5, y));
    c = mix(mix(vec3(y), c, 0.55), o, 0.62);
    c *= vec3(0.985, 1.000, 1.010);
  #elif LOOK == 4      // golden hour: amber lights over blue shadows
    c = mix(vec3(y), c, 1.12);
    c *= mix(vec3(0.88, 0.97, 1.13), vec3(1.10, 1.00, 0.82), smoothstep(0.06, 0.55, y));
  #else                // black and white, as through an orange filter
    y = dot(c, vec3(0.44, 0.46, 0.10));
    y = mix(y, y * y * (3.0 - 2.0 * y), 0.45);
    c = vec3(y) * vec3(1.006, 1.000, 0.990);
  #endif
    return max(c, vec3(0.0));
#endif
}
#if LOOK == 2
const float LOOK_GRAIN = 1.9;
#elif LOOK == 5
const float LOOK_GRAIN = 1.5;
#else
const float LOOK_GRAIN = 1.0;
#endif

void main() {
    ivec2 px = ivec2(gl_FragCoord.xy);
    vec2 uv = gl_FragCoord.xy * pixelSize;
    vec3 orig = texelFetch(colortex0, px, 0).rgb;
    vec3 c = orig;
    float origLuma = -1.0;
    float around = -1.0;                 // how bright this part of the picture is, blurred

#if defined TAA
    // contrast-limited sharpening
    if (SHARPENING > 0.0) {
        ivec2 lim = ivec2(viewSize) - 1;
        vec3 n = texelFetch(colortex0, min(px + ivec2(0, 1), lim), 0).rgb;
        vec3 s = texelFetch(colortex0, max(px - ivec2(0, 1), ivec2(0)), 0).rgb;
        vec3 e = texelFetch(colortex0, min(px + ivec2(1, 0), lim), 0).rgb;
        vec3 w = texelFetch(colortex0, max(px - ivec2(1, 0), ivec2(0)), 0).rgb;
        float ln = luma(n), ls = luma(s), le = luma(e), lw = luma(w), lc = luma(c);
        origLuma = lc;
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
        vec3 b3 = bloomSample(uv, 3), b4 = bloomSample(uv, 4), b5 = bloomSample(uv, 5);
        vec3 b = b0 * 0.30 + b1 * 0.24 + bloomSample(uv, 2) * 0.18 + b3 * 0.13 + b4 * 0.09 + b5 * 0.06;
#ifdef WORLD_OVERWORLD
        if (SHADOW_LIFT > 0.0 && vDay > 0.0) around = luma(b3 * 0.40 + b4 * 0.40 + b5 * 0.20);
#endif
        c = mix(c, b, vGrade.z);
  #ifdef LENS_EFFECTS
        // halation: strong light scatters back through the red layer of the film (reuses b0, b1)
        vec3 h = (b0 + b1) * 0.5;
        c += max(h - vGrade.w, vec3(0.0)) * vec3(0.050, 0.014, 0.004) * BLOOM_STRENGTH;
  #endif
    }

#ifdef WORLD_OVERWORLD
    // The eye adapts to each part of a bright day on its own: shade opens up, glaring clouds calm down.
    // Works on real brightness, so caves and nights stay as dark as they are.
    if (SHADOW_LIFT > 0.0 && vDay > 0.0) {
        float own = origLuma >= 0.0 ? origLuma : luma(orig);
        if (around < 0.0) around = own;
        float open = max(smoothstep(0.010, 0.060, around), vEyeSky) * vDay;
        if (open > 0.0) {
            float base = 0.5 * log2(max(around, 2e-4) * max(own, 2e-4)) + vLogExp;
            float up = clamp((-1.25 - base) * 0.48, 0.0, 1.75), down = clamp((base - 0.7) * 0.16, 0.0, 0.5);
            c *= exp2((up - down) * open * SHADOW_LIFT);
        }
    }
#endif
    c *= vExpTint;

    // rod vision: colours drain toward blue-grey where it is really dark
    float l = luma(c);
    float rod = (1.0 - smoothstep(0.004, 0.13, l)) * NIGHT_DESATURATION;
    if (rod > 0.0) {
        float warm = sat((c.r - c.b) / max(maxOf(c), 1e-6) - 0.45);                  // the last glow of a fire is brown, not blood red
        c = mix(c, l * mix(vec3(0.80, 1.00, 1.24), vec3(1.16, 0.98, 0.74), sat(warm * 2.0)), rod * mix(0.62, 0.70, warm));
    }

    // vignette before the curve, so it behaves like a lens
    vec2 vc = (uv - 0.5) * vec2(mix(1.0, aspectRatio, 0.35), 1.0);
    c *= exp2(-dot(vc, vc) * 2.0 * VIGNETTE);

    c = filmCurve(c * 0.86);

    // grade in display space
    // milky blacks of a damp grey day; nights keep theirs
    if (vGrade.x > 0.0) c = mix(c, vec3(0.125, 0.140, 0.158), vGrade.x);
    float y = luma(c);
    float satu = vGrade.y * mix(1.0, 0.90, smoothstep(0.55, 1.0, y));
    c = max(mix(vec3(y), c, satu), vec3(0.0));
    vec3 shTint = vec3(0.955, 1.000, 1.060), hiTint = vec3(1.028, 1.002, 0.955);
    vec3 tint = mix(shTint, hiTint, smoothstep(0.08, 0.72, y));
    c *= mix(vec3(1.0), tint, SPLIT_TONE);
    c = look(c);

    // grain: strongest in the mid shadows
    if (FILM_GRAIN > 0.0) {
        float g = texelFetch(noisetex, (px + ivec2(frameCounter * 73, frameCounter * 151)) & 255, 0).b - 0.5;
        c += g * 0.020 * LOOK_GRAIN * FILM_GRAIN * (0.35 + 0.65 * smoothstep(0.0, 0.22, y)) * (1.0 - 0.75 * smoothstep(0.35, 1.0, y));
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
