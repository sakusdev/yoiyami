#ifndef LIB_SSR
#define LIB_SSR
// Screen-space ray march against a depth buffer. Returns hit uv (xy) and confidence (z).

// The ray left the picture while still in front of terrain: it most likely
// continues into the same kind of terrain, so reuse the last thing seen.
vec3 ssrTail(sampler2D depthTex, vec3 viewPos, vec3 rayDir) {
    if (rayDir.z >= -0.02) return vec3(0.0);
    vec2 p = viewToScreen(viewPos + rayDir * far * 8.0).xy;
    if (p.x > 0.0 && p.y > 0.0 && p.x < 1.0 && p.y < 1.0) return vec3(0.0);
    p = clamp(p, pixelSize * 2.0, 1.0 - pixelSize * 2.0);
    float z = textureLod(depthTex, rt(p), 0.0).r;
    return z < 1.0 && linearDepth(z) > -viewPos.z ? vec3(p, 0.92) : vec3(0.0);
}

vec3 traceSSR(sampler2D depthTex, vec3 viewPos, vec3 rayDir, float dither, int steps) {
#if SSR_QUALITY == 0
    return vec3(0.0);
#else
    float maxLen = rayDir.z > 0.0 ? min(-viewPos.z - near * 2.0, far) / max(rayDir.z, 1e-3) : far * 1.4;
    maxLen = min(maxLen, far * 1.4);
    vec3 s0 = viewToScreen(viewPos);
    vec3 s1 = viewToScreen(viewPos + rayDir * maxLen);
    vec3 d = s1 - s0;
    // clip to the screen
    vec2 lim = (step(vec2(0.0), d.xy) - s0.xy) / (sign(d.xy) * max(abs(d.xy), vec2(1e-6)));
    float tEnd = min(1.0, min(lim.x, lim.y));
    d *= tEnd;

    float prevT = 0.0;
    float invSteps = 1.0 / float(steps);
    float minStep = 1.2 / max(length(d.xy * viewSize), 1.0);
    for (int i = 0; i < steps; i++) {
        float t = (float(i) + dither) * invSteps;
        t = mix(t, t * t, 0.72);
        t = max(t, (float(i) + 0.6) * minStep);
        if (t > 1.0) break;
        vec3 p = s0 + d * t;
        float z = textureLod(depthTex, rt(p.xy), 0.0).r;
        if (z < p.z && z > 0.56) {
            // refine between the last two samples
            float a = prevT, b = t, zb = z;
            for (int k = 0; k < 5; k++) {
                float m = 0.5 * (a + b);
                vec3 q = s0 + d * m;
                float zm = textureLod(depthTex, rt(q.xy), 0.0).r;
                if (zm < q.z) { b = m; zb = zm; } else a = m;
            }
            p = s0 + d * b;
            float lr = linearDepth(p.z), ls = linearDepth(zb);
            float thick = max(0.6, lr * 0.05) + (t - prevT) * maxLen * tEnd * 0.15;
            if (zb < 1.0 && lr - ls < thick) {
                return vec3(p.xy, smoothstep(0.0, 0.05, p.y));
            }
        }
        prevT = t;
    }
  #ifndef VOXEL_REFLECTIONS
    if (tEnd < 1.0) return ssrTail(depthTex, viewPos, rayDir);
  #endif
    return vec3(0.0);
#endif
}

#if defined PHOTO_MODE
const int SSR_STEPS = 96;
#elif SSR_QUALITY == 1
const int SSR_STEPS = 14;
#elif SSR_QUALITY == 2
const int SSR_STEPS = 24;
#else
const int SSR_STEPS = 44;
#endif

#endif
