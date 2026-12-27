// Bloom pyramid packed into one half resolution buffer: six tiles, separable blur.
#define FULL_OUTPUT
#include "/lib/settings.glsl"
#include "/lib/uniforms.glsl"
#include "/lib/common.glsl"
#include "/lib/space.glsl"
#include "/lib/bloomtiles.glsl"
#ifdef BLOOM_H
uniform sampler2D colortex0;
const bool colortex0MipmapEnabled = true;
#else
uniform sampler2D colortex10;
#endif
#ifdef VSH
void main() { gl_Position = ftransform(); }
#endif
#ifdef FSH
/* RENDERTARGETS: 10 */
layout(location = 0) out vec4 outBloom;

void main() {
    outBloom = vec4(0.0, 0.0, 0.0, 1.0);
    if (BLOOM_STRENGTH <= 0.0) return;
    vec2 hs = floor(viewSize * 0.5);
    vec2 uv = gl_FragCoord.xy / hs;
    // All 6 bloom tiles live within y <= 0.52 + 5/hs.y; skip empty top half immediately
    if (uv.y > 0.52 + 6.0 / hs.y || uv.x < 0.02 - 6.0 / hs.x) return;

    for (int i = 0; i < 6; i++) {
        vec3 t = bloomTile(i);
        vec2 q = (uv - t.xy) / t.z;
        vec2 pad = 5.0 / (hs * t.z);
        if (q.x < -pad.x || q.y < -pad.y || q.x > 1.0 + pad.x || q.y > 1.0 + pad.y) continue;
#ifdef BLOOM_H
        // Precomputed normalized Gaussian weights for exp(-k^2 / 9.5), k = 0..5 (zero exp calls)
        const float W[6] = float[6](0.1850646, 0.1665744, 0.1214682, 0.0717607, 0.0343463, 0.0133181);
        float stepX = 1.0 / (hs.x * t.z);
        float lod = float(i) + 2.0;
        vec3 acc = min(textureLod(colortex0, clamp(q, 0.001, 0.999), lod).rgb, vec3(300.0)) * W[0];
        for (int k = 1; k <= 5; k++) {
            float dx = float(k) * stepX;
            vec3 a = min(textureLod(colortex0, clamp(q + vec2(dx, 0.0), 0.001, 0.999), lod).rgb, vec3(300.0));
            vec3 b = min(textureLod(colortex0, clamp(q - vec2(dx, 0.0), 0.001, 0.999), lod).rgb, vec3(300.0));
            acc += (a + b) * W[k];
        }
#else
        // Exact 7-tap bilinear-paired vertical Gaussian (equivalent to 11 discrete taps, zero exp calls)
        const float OFF[3] = float[3](1.4217022, 3.3236951, 5.0000000);
        const float W[3]   = float[3](0.2880426, 0.1061070, 0.0133181);
        float stepY = 1.0 / (hs.y * t.z);
        vec3 acc = textureLod(colortex10, clamp(q, -pad, 1.0 + pad) * t.z + t.xy, 0.0).rgb * 0.1850646;
        for (int k = 0; k < 3; k++) {
            float dy = OFF[k] * stepY;
            vec2 s1 = clamp(q + vec2(0.0,  dy), -pad, 1.0 + pad) * t.z + t.xy;
            vec2 s2 = clamp(q + vec2(0.0, -dy), -pad, 1.0 + pad) * t.z + t.xy;
            acc += (textureLod(colortex10, s1, 0.0).rgb + textureLod(colortex10, s2, 0.0).rgb) * W[k];
        }
#endif
        outBloom.rgb = any(isnan(acc)) ? vec3(0.0) : acc;
        return;
    }
}
#endif
