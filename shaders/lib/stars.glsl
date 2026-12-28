#ifndef LIB_STARS
#define LIB_STARS

// One layer of stars on a cube-mapped grid. Each star is a tiny soft point no smaller
// than a pixel, so it neither flickers nor turns into a square.
vec3 starLayer(vec3 d, float scale, float density, float magPower, float seed) {
    vec3 a = abs(d);
    float f = maxOf(a);
    vec2 q = a.x == f ? d.yz / d.x : a.y == f ? d.xz / d.y : d.xy / d.z;
    q = q * scale + (a.x == f ? 11.0 : a.y == f ? 37.0 : 71.0) + sign(d.x + d.y * 2.0) * 13.0 + seed;
    vec2 id = floor(q), fr = fract(q) - 0.5;
    float h = hash12(id + 91.7 + seed);
    if (h < 1.0 - density) return vec3(0.0);
    vec2 r = hash22(id + seed);
    vec2 o = fr - (r - 0.5) * 0.62;
    float d2 = dot(o, o);
    float px = 2.0 / (gbufferProjection[1].y * viewSize.y) * scale;
    float maxSz = px * 0.86;
    if (d2 > 28.0 * maxSz * maxSz) return vec3(0.0);
    float mh = hash12(id + 17.3 + seed);
    float mag = magPower < 4.5 ? pow4(mh) : (magPower < 6.0 ? pow5(mh) : pow7(mh));
    float sz = px * (0.52 + 0.34 * mag);
    float twoSz2 = 2.0 * sz * sz;
    if (d2 > 14.0 * twoSz2) return vec3(0.0);
    float s = exp2(-d2 / twoSz2 * INV_LN2) * (0.04 + mag);
    float tw = 1.0 + 0.30 * sin(frameTimeCounter * (3.0 + r.x * 5.0) + r.y * 40.0) * (1.0 - sat(d.y * 1.6));
    vec3 tint = r.x < 0.18 ? vec3(1.0, 0.70, 0.46) : r.x < 0.5 ? vec3(1.0, 0.92, 0.82) : r.x < 0.85 ? vec3(0.86, 0.92, 1.0) : vec3(0.64, 0.78, 1.0);
    return tint * (s * tw);
}
vec3 starField(vec3 d, float density) { return starLayer(d, 62.0, density, 5.0, 0.0) + starLayer(d, 130.0, density * 2.2, 7.0, 5.0) * 0.40; }

// The band of our galaxy: patchy glow, dark dust lanes and a warm centre
vec3 milkyWay(vec3 q, out float dense) {
    const vec3 P = vec3(0.4985, 0.4176, 0.7597);
    const vec3 X = vec3(-0.83607473, 0.0, 0.54861557);
    const vec3 Y = vec3(0.22910186, -0.90865083, 0.34914481);
    float sinB = clamp(dot(q, P), -1.0, 1.0);
    if (abs(sinB) > 0.96) { dense = 0.0; return vec3(0.0); }
    float b = asin(sinB);
    float l = atan(dot(q, Y), dot(q, X));
    vec2 u = vec2(l, b);
    float n1 = textureLod(noisetex, u * vec2(0.16, 0.42) + 0.13, 0.0).r;
    float n2 = textureLod(noisetex, u * vec2(0.45, 0.95) + n1 * 0.12, 0.0).g;
    float n3 = textureLod(noisetex, u * vec2(1.35, 2.30) + n2 * 0.10, 0.0).r;
    float core = exp2(-sq(l * 0.95 - 0.35) * INV_LN2);
    float wide = b + (n1 - 0.5) * 0.16;
    float band = exp2(-sq(wide * mix(5.4, 3.4, core)) * INV_LN2);
    float cloud = band * (0.30 + 0.90 * smoothstep(0.30, 0.75, n2 * 0.6 + n3 * 0.4)) * (0.45 + 1.25 * core);
    float lane = smoothstep(0.42, 0.62, n2 * 0.55 + n1 * 0.45) * exp2(-sq((wide + 0.02) * 9.5) * INV_LN2);
    lane = max(lane, smoothstep(0.55, 0.70, n3 * 0.5 + n1 * 0.5) * band * 0.75);
    cloud *= 1.0 - 0.86 * lane;
    dense = cloud;
    return mix(vec3(0.62, 0.74, 1.0), vec3(1.0, 0.82, 0.62), core * 0.75) * cloud;
}

vec3 celestials(vec3 dir) {
#if defined WORLD_NETHER
    return vec3(0.0);
#elif defined WORLD_END
    return starField(dir, 0.05) * 0.16 * STARS_BRIGHTNESS;
#else
    vec3 sunD = sunDirScene(), moonD = moonDirScene();
    float clear = 1.0 - rainStrength;
    if (clear <= 0.0) return vec3(0.0);
    vec3 res = vec3(0.0);
    float hz = smoothstep(-0.02, 0.10, dir.y);

    // stars turn with the sky; the axis follows sunPathRotation
    float night = smoothstep(-0.03, -0.20, sunD.y);
    float full = abs(float(moonPhase) - 4.0) / 4.0;
    float moonGlare = full * smoothstep(-0.05, 0.30, moonD.y);        // a full moon washes out faint stars
    if (night > 0.0 && dir.y > -0.03) {
        float r = radians(sunPathRotation);
        vec3 ax = vec3(0.0, sin(r), cos(r));
        float an = -sunAngle * TAU;
        float ca = cos(an), sa = sin(an);
        vec3 q = dir * ca + cross(ax, dir) * sa + ax * dot(ax, dir) * (1.0 - ca);
        float dense = 0.0;
        vec3 mw = vec3(0.0);
        if (MILKY_WAY > 0.0 || STARS_BRIGHTNESS > 0.0) {
            mw = milkyWay(q, dense) * MILKY_WAY;
        }
        vec3 s = vec3(0.0);
        if (STARS_BRIGHTNESS > 0.0) {
            s = starField(q, 0.040);
            s += starLayer(q, 250.0, 0.05 + 0.42 * sat(dense), 4.0, 9.0) * (0.08 + 0.26 * sat(dense));
        }
        s += mw * 0.062;
        // the sky just above the horizon is never quite black
        s += vec3(0.42, 0.62, 0.52) * 0.0022 * exp(-max(dir.y, 0.0) * 7.0);
        res += s * 0.80 * night * hz * STARS_BRIGHTNESS * clear * mix(0.80, 1.0, sat(NIGHT_BRIGHTNESS * 0.5)) * mix(1.0, 0.55, moonGlare);
    }

    // sun disc with limb darkening
    float cs = dot(dir, sunD);
    const float sr = 0.99982;
    if (cs > sr && dir.y > -0.02) {
        float x = sat((cs - sr) / (1.0 - sr));
        float limb = 0.35 + 0.65 * sqrt(x);
        res += (skyTexel(0) + 0.02) * (sunAngle < 0.5 ? 1.0 : 0.0) * 34.0 * limb * smoothstep(0.0, 0.06, x) * clear * hz;
    }

    // moon: a lit sphere, phase from the game, with light scattered around it
    float cm = dot(dir, moonD);
    if (dir.y > -0.03 && night > 0.0) {
        float th = fastAcos(clamp(cm, -1.0, 1.0));
        vec3 glow = vec3(0.80, 0.90, 1.0) * (0.040 * exp2(-th * (42.0 * INV_LN2)) + 0.0085 * exp2(-th * (11.0 * INV_LN2)) + 0.0018 * exp2(-th * (3.2 * INV_LN2)));
        glow += vec3(1.0, 0.74, 0.52) * (0.0040 * exp2(-sq((th - 0.075) * 60.0) * INV_LN2));
        res += glow * ((0.12 + 0.88 * full) * night * clear * hz * NIGHT_BRIGHTNESS);
    }
    const float mr = 0.99968;
    if (cm > mr && dir.y > -0.02) {
        vec3 tx = normalize(cross(vec3(0.0, 0.0, 1.0), moonD)), ty = cross(moonD, tx);
        vec2 q = vec2(dot(dir, tx), dot(dir, ty)) / sqrt(1.0 - mr * mr);
        float rr = dot(q, q);
        if (rr < 1.0) {
            vec3 n = vec3(q, sqrt(1.0 - rr));
            float ph = float(moonPhase) / 8.0 * TAU;
            vec3 l = vec3(sin(ph), 0.0, cos(ph));
            float lit = smoothstep(-0.05, 0.22, dot(n, l));
            float mare = textureLod(noisetex, q * 0.085 + 0.31, 0.0).r * 0.65 + textureLod(noisetex, q * 0.24 + 0.11, 0.0).g * 0.35;
            float alb = mix(0.42, 1.0, smoothstep(0.34, 0.60, mare));
            res += vec3(0.86, 0.93, 1.0) * (lit * alb * 0.55 + 0.004) * smoothstep(1.0, 0.90, rr) * clear * hz;
        }
    }
    return res;
#endif
}

#endif
