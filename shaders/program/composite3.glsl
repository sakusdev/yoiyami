// Temporal anti-aliasing and upscaling. colortex3 keeps the history; its alpha also carries
// slow camera state: exposure everywhere, focus in texel (0,0), "frames without moving" in (1,0).
#include "/lib/settings.glsl"
#include "/lib/uniforms.glsl"
#include "/lib/common.glsl"
#include "/lib/space.glsl"
uniform sampler2D colortex0, colortex3;
uniform sampler2D depthtex0, depthtex1;
#include "/lib/seendepth.glsl"
#ifdef DISTANT_HORIZONS
uniform sampler2D dhDepthTex0;
#endif
const bool colortex0MipmapEnabled = true;
#ifdef VSH
flat out float vExposure, vFocus, vStill;
void main() {
    gl_Position = ftransform();
    // log-average luminance weighted toward the centre of the frame
    float sum = 0.0, ws = 0.0;
    float lod = max(log2(viewSize.y / 9.0), 0.0);
    for (int y = 0; y < 7; y++) for (int x = 0; x < 9; x++) {
        vec2 p = (vec2(x, y) + 0.5) / vec2(9.0, 7.0);
        float w = exp(-dot((p - 0.5) * vec2(1.5, 1.7), (p - 0.5) * vec2(1.5, 1.7)) * 2.2);
#ifdef SCALED
        p = (0.07 + 0.86 * p) * texScale;       // keep the wide mips away from the unused area
#endif
        float l = luma(textureLod(colortex0, p, lod).rgb);
        if (l == l) { sum += log2(clamp(l, 2e-5, 60.0)) * w; ws += w; }
    }
    float avg = sum / max(ws, 1e-4);
    // the eye only adapts part of the way: nights stay dark
    float ev;
#ifdef AUTO_EXPOSURE
    ev = clamp(-(avg - log2(0.84)) * 0.50, -2.6, 2.05);
#else
    ev = 0.0;
#endif
#ifdef WORLD_NETHER
    ev = min(ev, 2.0);
#endif
    float prev = texelFetch(colortex3, ivec2(outSize * 0.5), 0).a;
    float rate = ev > prev ? 0.55 : 1.5;  // slower to open up in the dark
    float k = 1.0 - exp(-frameTime * rate);
    vExposure = (prev == 0.0 || prev != prev) ? ev + 1e-4 : mix(prev, ev, k);

    // autofocus, stored as 1 / distance
    float zf = 1.0 / max(linearDepth(max(seenDepth(ivec2(viewSize * 0.5)), 0.57)), 0.6);
    float pf = texelFetch(colortex3, ivec2(0, 0), 0).a;
    vFocus = pf <= 0.0 || pf != pf ? zf : mix(pf, zf, 1.0 - exp(-frameTime * 6.0));

    // has the camera moved at all?
    vec3 dm = abs(gbufferModelView[0].xyz - gbufferPreviousModelView[0].xyz) + abs(gbufferModelView[1].xyz - gbufferPreviousModelView[1].xyz) + abs(gbufferModelView[2].xyz - gbufferPreviousModelView[2].xyz);
    vec3 dc = abs(cameraPosition - previousCameraPosition);
    bool still = maxOf(dm) < 2e-5 && maxOf(dc) < 2e-4 && abs(gbufferProjection[1].y - gbufferPreviousProjection[1].y) < 1e-5;
    float ps = texelFetch(colortex3, ivec2(1, 0), 0).a;
    vStill = still && ps == ps ? min(ps + 1.0, 2000.0) : 0.0;
}
#endif
#ifdef FSH
flat in float vExposure, vFocus, vStill;
/* RENDERTARGETS: 0,3 */
layout(location = 0) out vec4 outScene;
layout(location = 1) out vec4 outHist;

vec3 toYCoCg(vec3 c) { return vec3(dot(c, vec3(0.25, 0.5, 0.25)), dot(c, vec3(0.5, 0.0, -0.5)), dot(c, vec3(-0.25, 0.5, -0.25))); }
vec3 fromYCoCg(vec3 c) { return vec3(c.x + c.y - c.z, c.x + c.z, c.x - c.y - c.z); }
vec3 squash(vec3 c, float e)   { c *= e; return c / (1.0 + maxOf(c)); }
vec3 unsquash(vec3 c, float e) { return c / max(1.0 - maxOf(c), 1e-3) / e; }

vec3 historyCubic(vec2 uv) {
    vec2 ps = 1.0 / outSize;
    vec2 p = uv * outSize, c = floor(p - 0.5) + 0.5, f = p - c, f2 = f * f, f3 = f2 * f;
    vec2 w0 = -0.5 * f3 + f2 - 0.5 * f, w1 = 1.5 * f3 - 2.5 * f2 + 1.0, w3 = 0.5 * f3 - 0.5 * f2;
    vec2 w2 = 1.0 - w0 - w1 - w3, w12 = w1 + w2;
    vec2 t0 = (c - 1.0) * ps, t3 = (c + 2.0) * ps, t12 = (c + w2 / w12) * ps;
    vec4 r = vec4(textureLod(colortex3, vec2(t12.x, t0.y), 0.0).rgb, 1.0) * (w12.x * w0.y);
    r += vec4(textureLod(colortex3, vec2(t0.x, t12.y), 0.0).rgb, 1.0) * (w0.x * w12.y);
    r += vec4(textureLod(colortex3, t12, 0.0).rgb, 1.0) * (w12.x * w12.y);
    r += vec4(textureLod(colortex3, vec2(t3.x, t12.y), 0.0).rgb, 1.0) * (w3.x * w12.y);
    r += vec4(textureLod(colortex3, vec2(t12.x, t3.y), 0.0).rgb, 1.0) * (w12.x * w3.y);
    return max(r.rgb / r.a, vec3(0.0));
}
vec3 fetchScene(ivec2 q) {
    vec3 c = max(texelFetch(colortex0, q, 0).rgb, vec3(0.0));
    return any(isnan(c)) || any(isinf(c)) ? vec3(0.0) : c;
}

void main() {
    ivec2 px = ivec2(gl_FragCoord.xy);
    vec2 uv = gl_FragCoord.xy / outSize;
    float ex = exp2(vExposure);
    ivec2 lim = ivec2(viewSize) - 1;

    // `ic`: the drawn pixel this output pixel falls into, `conf`: how close its sample was
    vec2 halfJitter = getJitter() * 0.5;
#ifdef SCALED
    vec2 ip = (uv + halfJitter) * viewSize;
    ivec2 ic = clamp(ivec2(floor(ip)), ivec2(0), lim);
#else
    ivec2 ic = px;
#endif
    vec3 cur = fetchScene(ic);
    vec3 cs = squash(cur, ex);
    vec3 cCenter = toYCoCg(cs);
    vec3 res = cur;

    // statistics of the neighbourhood, and the closest depth for edges
    vec3 m1 = cCenter, m2 = cCenter * cCenter;
    float zc = seenDepth(ic);
    vec2 zo = vec2(0.0);
#ifdef SCALED
    vec2 d0 = vec2(ic) + 0.5 - ip;
    float aw = exp2(-dot(d0, d0) * (2.6 * INV_LN2));
    vec3 acc = cs * aw;
    vec2 d0s = d0 / texScale;
    float conf = exp2(-dot(d0s, d0s) * (1.4 * INV_LN2));
#endif
    for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
        if (x == 0 && y == 0) continue;
        ivec2 q = clamp(ic + ivec2(x, y), ivec2(0), lim);
        vec3 sc = squash(fetchScene(q), ex);
#ifdef SCALED
        vec2 dq = vec2(q) + 0.5 - ip;
        float wq = exp2(-dot(dq, dq) * (2.6 * INV_LN2));
        acc += sc * wq; aw += wq;
#endif
        vec3 c = toYCoCg(sc);
        m1 += c; m2 += c * c;
        float z = seenDepth(q);
        if (z < zc) { zc = z; zo = vec2(q - ic); }
    }
#ifdef SCALED
    cs = acc / aw;
    cCenter = toYCoCg(cs);
    cur = unsquash(cs, ex);
    res = cur;
#endif
#ifdef TAA
    m1 *= (1.0 / 9.0); m2 *= (1.0 / 9.0);
    vec3 sd = sqrt(max(m2 - m1 * m1, vec3(0.0)));

    vec2 prevUV = uv;
    if (!isHand(zc)) {
        vec2 cu = (vec2(ic) + 0.5 + zo) * pixelSize;
        vec3 s;
        bool sky = zc >= 1.0;
  #ifdef DISTANT_HORIZONS
        if (sky) {
            float dd = texelFetch(dhDepthTex0, ic, 0).r;
            if (dd < 1.0) { s = dhToView(cu, dd); sky = false; }
            else s = screenToView(cu, 1.0);
        } else {
            s = screenToView(cu, zc);
        }
  #else
        s = screenToView(cu, zc);
  #endif
        s = viewToScene(s);
        prevUV = uv + (reprojectScene(sky ? normalize(s) * farView * 16.0 : s, sky).xy - (cu - halfJitter));
    }
  #ifdef LONG_EXPOSURE
    if (vStill > 1.5) {
        // shutter stays open: a plain average, so water smooths out and lights draw trails
        vec3 h = texelFetch(colortex3, px, 0).rgb;
        float a = 1.0 / min(vStill, 600.0);
    #ifdef SCALED
        a = min(a * 2.2 * conf, 1.0);
    #endif
        res = any(isnan(h)) ? cur : mix(h, min(cur, vec3(200.0)), a);
    } else
  #endif
    if (prevUV.x > 0.0 && prevUV.y > 0.0 && prevUV.x < 1.0 && prevUV.y < 1.0) {
        vec3 h = toYCoCg(squash(historyCubic(prevUV), ex));
        vec3 ext = sd * 1.25 + 0.0012;
        vec3 d = h - m1;
        float k = maxOf(abs(d / ext));
        if (k > 1.0) h = m1 + d / k;
        float move = length((prevUV - uv) * outSize);
  #ifdef PHOTO_MODE
        float a = mix(0.028, 0.14, sat(move * 0.30));     // a still camera keeps gathering samples
  #else
        float a = mix(0.065, 0.16, sat(move * 0.12));
  #endif
  #ifdef SCALED
        a *= mix(0.35, 1.75, conf);
  #endif
        res = unsquash(max(fromYCoCg(mix(h, cCenter, a)), vec3(0.0)), ex);
        if (any(isnan(res))) res = cur;
    }
#endif
    outScene = vec4(res, 1.0);
    float keep = vExposure;
    if (px.y == 0 && px.x == 0) keep = vFocus;
    if (px.y == 0 && px.x == 1) keep = vStill;
    outHist = vec4(min(res, vec3(6.0e4)), keep);
}
#endif
