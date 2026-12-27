#ifndef LIB_COMMON
#define LIB_COMMON

const float PI      = 3.14159265359;
const float TAU     = 6.28318530718;
const float INV_LN2 = 1.44269504089;

float sat(float x) { return clamp(x, 0.0, 1.0); }
vec2  sat(vec2 x)  { return clamp(x, 0.0, 1.0); }
vec3  sat(vec3 x)  { return clamp(x, 0.0, 1.0); }

float sq(float x) { return x * x; }
vec3  sq(vec3 x)  { return x * x; }
float pow4(float x) { x *= x; return x * x; }
float pow5(float x) { float y = x * x; return y * y * x; }
float pow6(float x) { float y = x * x; return y * y * y; }
float pow7(float x) { float y = x * x; return y * y * y * x; }

// Fast acos (max error < 6.8e-5 rad)
float fastAcos(float x) {
    float ax = abs(x);
    float r = sqrt(max(1.0 - ax, 0.0)) * (1.5707288 + ax * (-0.2121144 + ax * (0.0742610 - ax * 0.0187293)));
    return x < 0.0 ? PI - r : r;
}
vec2 fastAcos(vec2 x) {
    vec2 ax = abs(x);
    vec2 r = sqrt(max(1.0 - ax, vec2(0.0))) * (1.5707288 + ax * (-0.2121144 + ax * (0.0742610 - ax * 0.0187293)));
    return mix(r, PI - r, lessThan(x, vec2(0.0)));
}

float maxOf(vec3 v) { return max(v.x, max(v.y, v.z)); }
float minOf(vec3 v) { return min(v.x, min(v.y, v.z)); }
float luma(vec3 c)  { return dot(c, vec3(0.2126, 0.7152, 0.0722)); }

vec3 toLinear(vec3 c) { return c * (c * (c * 0.305306011 + 0.682171111) + 0.012522878); }
vec3 toSRGB(vec3 c)   { return mix(1.055 * pow(max(c, vec3(1e-6)), vec3(1.0 / 2.4)) - 0.055, c * 12.92, vec3(lessThan(c, vec3(0.0031308)))); }

float remap(float x, float a, float b, float c, float d) { return c + (x - a) / (b - a) * (d - c); }
float linstep(float a, float b, float x) { return sat((x - a) / (b - a)); }

// ── noise ──
float ign(vec2 p) { return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715)))); }
float ignT(vec2 p, int frame) { return ign(p + 5.588238 * float(frame & 63)); }
float hash12(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
vec2  hash22(vec2 p) { vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973)); q += dot(q, q.yzx + 33.33); return fract((q.xx + q.yz) * q.zy); }
vec3  hash33(vec3 p) { p = fract(p * vec3(0.1031, 0.1030, 0.0973)); p += dot(p, p.yxz + 33.33); return fract((p.xxy + p.yxx) * p.zyx); }

// Golden-angle rotation matrix (2.39996323 rad) to step Vogel spirals without per-tap trig
const mat2 GOLDEN_ROT = mat2(-0.73736888, 0.67549029, -0.67549029, -0.73736888);
vec2 vogelStart(float rot) { float a = rot * TAU; return vec2(cos(a), sin(a)); }

vec2 vogel(int i, float n, float rot) {
    float r = sqrt((float(i) + 0.5) / n);
    float a = float(i) * 2.39996323 + rot * TAU;
    return r * vec2(cos(a), sin(a));
}

// ── encoding ──
vec2 octWrap(vec2 v) { return (1.0 - abs(v.yx)) * vec2(v.x >= 0.0 ? 1.0 : -1.0, v.y >= 0.0 ? 1.0 : -1.0); }
vec2 encodeNormal(vec3 n) {
    n /= abs(n.x) + abs(n.y) + abs(n.z);
    n.xy = n.z >= 0.0 ? n.xy : octWrap(n.xy);
    return n.xy * 0.5 + 0.5;
}
vec3 decodeNormal(vec2 e) {
    e = e * 2.0 - 1.0;
    vec3 n = vec3(e, 1.0 - abs(e.x) - abs(e.y));
    float t = max(-n.z, 0.0);
    n.xy += vec2(n.x >= 0.0 ? -t : t, n.y >= 0.0 ? -t : t);
    return normalize(n);
}
float pack2x8(vec2 v) { v = floor(sat(v) * 255.0 + 0.5); return (v.x + v.y * 256.0) / 65535.0; }
vec2 unpack2x8(float f) { float v = floor(f * 65535.0 + 0.5); float y = floor(v / 256.0); return vec2(v - y * 256.0, y) / 255.0; }

// ── phase functions ──
float phaseHG(float c, float g) { float g2 = g * g; return (1.0 - g2) / (4.0 * PI * pow(max(1.0 + g2 - 2.0 * g * c, 1e-4), 1.5)); }
float phaseRayleigh(float c) { return 3.0 / (16.0 * PI) * (1.0 + c * c); }

mat3 tbnFrom(vec3 t, vec3 n, float handed) { return mat3(t, cross(t, n) * handed, n); }

#endif
