#ifndef LIB_MATERIALS
#define LIB_MATERIALS
// Material ids come from block.properties as 10000 + id.

const int MAT_WATER   = 1;
const int MAT_ICE     = 2;
const int MAT_GLASS   = 3;
const int MAT_SLIME   = 4;
const int MAT_PORTAL  = 5;
const int MAT_PLANT   = 10;  // short plants, wave from the root
const int MAT_PLANT_U = 11;  // upper half of tall plants
const int MAT_PLANT_L = 12;  // lower half of tall plants
const int MAT_LEAVES  = 13;
const int MAT_VINE    = 14;
const int MAT_CROP    = 15;
const int MAT_LILY    = 16;
const int MAT_SILVER  = 20;
const int MAT_GOLD    = 21;
const int MAT_COPPER  = 22;
const int MAT_DARKMET = 23;
const int MAT_POLISH  = 24;
const int MAT_OBSID   = 25;
const int MAT_GEM     = 26;
const int MAT_WOOD    = 27;
const int MAT_SOIL    = 28;
const int MAT_EVERGREEN = 18; // leaves that ignore the seasons, only in block.properties
const int MAT_SNOW    = 19;  // snow blocks and layers, only in block.properties
const int MAT_PASS    = 29;  // non-solid blocks that should not stop coloured light
const int MAT_LIGHT0  = 100; // 100 and up: light sources

// internal ids written by non-terrain programs
const int MAT_ENTITY   = 60;
const int MAT_HAND     = 61;
const int MAT_EMISSIVE = 62;

const int MAT_STAINED = 30;  // 30..45: stained glass, in the usual dye order

bool matIsGlass(int m) { return m == MAT_GLASS || (m >= 30 && m <= 45); }
vec3 glassTint(int m) {
    if (m == 31) return vec3(0.95, 0.58, 0.14);
    if (m == 32) return vec3(0.95, 0.33, 0.91);
    if (m == 33) return vec3(0.41, 0.76, 0.95);
    if (m == 34) return vec3(0.95, 0.95, 0.25);
    if (m == 35) return vec3(0.58, 0.95, 0.19);
    if (m == 36) return vec3(0.95, 0.63, 0.83);
    if (m == 37) return vec3(0.30, 0.30, 0.33);
    if (m == 38) return vec3(0.72, 0.72, 0.72);
    if (m == 39) return vec3(0.22, 0.66, 0.72);
    if (m == 40) return vec3(0.58, 0.22, 0.86);
    if (m == 41) return vec3(0.19, 0.28, 0.91);
    if (m == 42) return vec3(0.52, 0.30, 0.15);
    if (m == 43) return vec3(0.36, 0.52, 0.14);
    if (m == 44) return vec3(0.86, 0.14, 0.12);
    if (m == 45) return vec3(0.06, 0.06, 0.07);
    return vec3(0.92);
}
// Vanilla textures reflect more light and colour than real wood, soil and plants (linear albedo)
vec3 naturalAlbedo(vec3 lin, float own) {
    float g = sat((lin.g - max(lin.r, lin.b)) / max(lin.g, 1e-3) * 3.0);
    vec3 q = mix(lin, vec3(luma(lin)), 0.10 + 0.26 * g);
    return mix(lin, q * mix(vec3(0.82), vec3(0.80, 0.72, 0.62), g), own);
}
// Ice is nearly colourless, the blue comes with thickness
vec3 iceAlbedo(vec3 lin) { return mix(vec3(luma(lin)), lin, 0.17) * vec3(0.94, 1.00, 1.02); }
int matBase(int m) { return m == MAT_EVERGREEN ? MAT_LEAVES : m == MAT_SNOW ? MAT_SOIL : m; }
bool matIsFoliage(int m) { return m >= 10 && m <= 16; }

// Glowing blocks that are not in block.properties, such as those of other mods: 32 colours at two strengths.
// The strongest colour has the highest number, so the most telling face of a block wins.
const int MAT_AUTO0 = 130;   // 130..193
vec3 hueColor(float h) { return sat(abs(fract(h + vec3(0.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0) - 1.0); }
int autoLightId(vec3 c, float level) {
    float mx = maxOf(c), d = mx - minOf(c), s = d / max(mx, 1e-4);
    int i = 0;
    if (s > 0.22 || (s > 0.05 && c.b > c.r)) {                // a cool white is told from a warm one early
        float h = c.r == mx ? (c.g - c.b) / d : c.g == mx ? 2.0 + (c.b - c.r) / d : 4.0 + (c.r - c.g) / d;
        h = fract(h / 6.0 + 1.0);
        i = s < 0.55 ? 1 + int(h * 15.0 + 0.5) % 15 : 16 + int(h * 16.0 + 0.5) % 16;
    }
    return MAT_AUTO0 + i + (level > 9.5 ? 32 : 0);
}

// Light source colours (linear), index = material - 100
vec3 lightSourceColor(int m) {
    if (m == 100) return vec3(1.00, 0.46, 0.16); // torch
    if (m == 101) return vec3(0.16, 0.62, 0.90); // soul fire
    if (m == 102) return vec3(1.00, 0.10, 0.04); // redstone
    if (m == 103) return vec3(1.00, 0.58, 0.24); // glowstone, shroomlight
    if (m == 104) return vec3(0.50, 0.82, 1.00); // sea lantern, conduit
    if (m == 105) return vec3(1.00, 0.30, 0.06); // lava
    if (m == 106) return vec3(1.00, 0.40, 0.11); // fire, campfire
    if (m == 107) return vec3(1.00, 0.52, 0.20); // lantern, jack o'lantern
    if (m == 108) return vec3(0.92, 0.84, 1.00); // end rod, beacon
    if (m == 109) return vec3(1.00, 0.66, 0.26); // ochre froglight
    if (m == 110) return vec3(0.52, 1.00, 0.48); // verdant froglight
    if (m == 111) return vec3(0.96, 0.54, 1.00); // pearlescent froglight
    if (m == 112) return vec3(0.62, 0.38, 1.00); // amethyst
    if (m == 113) return vec3(0.46, 0.14, 1.00); // crying obsidian, respawn anchor
    if (m == 114) return vec3(1.00, 0.56, 0.26); // redstone lamp, copper bulb
    if (m == 115) return vec3(1.00, 0.38, 0.10); // lit furnaces
    if (m == 116) return vec3(1.00, 0.48, 0.18); // candles
    if (m == 117) return vec3(1.00, 0.24, 0.05); // magma
    if (m == 118) return vec3(1.00, 0.62, 0.22); // glow berries
    if (m == 119) return vec3(0.34, 0.72, 0.58); // glow lichen
    if (m == 120) return vec3(0.08, 0.62, 0.72); // sculk
    if (m == 121) return vec3(0.42, 1.00, 0.52); // copper torch and lantern
    if (m == 122) return vec3(0.60, 0.30, 1.00); // enchanting table, brewing
    if (m == 124) return vec3(0.42, 0.62, 1.00); // the window into the End
    if (m == 123) return vec3(0.52, 0.20, 1.00); // nether portal
    if (m >= MAT_AUTO0) {                        // found by itself, see autoLightId
        int i = (m - MAT_AUTO0) & 31;
        if (i == 0) return vec3(1.00, 0.88, 0.74);
        vec3 c = hueColor(i < 16 ? float(i - 1) / 15.0 : float(i - 16) / 16.0);
        return mix(vec3(1.0), c, i < 16 ? 0.46 : 0.78);
    }
    return vec3(1.00, 0.52, 0.22);
}
// Relative strength of the voxel light a source emits
float lightSourcePower(int m) {
    if (m >= MAT_AUTO0) return m >= MAT_AUTO0 + 32 ? 1.0 : 0.45;
    if (m == 102 || m == 112 || m == 119 || m == 120 || m == 122) return 0.35;
    if (m == 116 || m == 117 || m == 113 || m == 123) return 0.5;
    if (m == 105 || m == 103 || m == 104) return 1.3;
    return 1.0;
}

// How far the light of a creature or a dropped lamp reaches, as a light level
float liveLightLevel(int m) {
    if (m == 100 || m == 103 || m == 104 || m == 106 || m == 107 || m == 105) return 13.5;
    if (m == 101 || m == 108 || m == 113 || m == 109 || m == 111) return 11.0;
    if (m == 117) return 9.0;
    return 7.0;
}

struct Material {
    float smoothness;
    float f0;       // 0..0.9 dielectric reflectance, 1.0 = metal (albedo tinted)
    float emission;
    float sss;
    float porosity; // how readily rain soaks in
};

// Derives plausible values from the vanilla texture when no PBR pack is present
Material autoMaterial(int m, vec3 albedo) {
    Material o = Material(0.18, 0.04, 0.0, 0.0, 0.85);
    float l = luma(albedo);
    float c = maxOf(albedo) - minOf(albedo);
    if (matIsFoliage(m)) { o.sss = m == MAT_LEAVES ? 0.75 : 0.9; o.smoothness = 0.28; }
#ifdef AUTO_PBR
    else if (m == MAT_SILVER)  { o.smoothness = 0.62 + 0.24 * smoothstep(0.35, 0.85, l); o.f0 = 1.0; }
    else if (m == MAT_GOLD)    { o.smoothness = 0.70 + 0.20 * smoothstep(0.25, 0.80, l); o.f0 = 1.0; }
    else if (m == MAT_COPPER)  { o.smoothness = 0.52 + 0.22 * smoothstep(0.15, 0.50, l); o.f0 = 1.0; }
    else if (m == MAT_DARKMET) { o.smoothness = 0.60 + 0.20 * smoothstep(0.02, 0.12, l); o.f0 = 1.0; }
    else if (m == MAT_POLISH)  { o.smoothness = 0.62 + 0.20 * smoothstep(0.10, 0.70, l); o.f0 = 0.05; }
    else if (m == MAT_OBSID)   { o.smoothness = 0.80; o.f0 = 0.06; }
    else if (m == MAT_GEM)     { o.smoothness = 0.78 + 0.12 * l; o.f0 = 0.14; }
    else if (m == MAT_ICE)     { o.smoothness = 0.86; o.f0 = 0.03; o.sss = 0.4; }
    else if (m == MAT_WOOD)    { o.smoothness = 0.26 + 0.24 * smoothstep(0.05, 0.40, l); }
    else if (m == MAT_SOIL)    { o.smoothness = 0.08; }
#endif
    if (m >= MAT_LIGHT0) {
        float e = smoothstep(0.10, 0.75, l) + c * 0.35;
        if (m == 105 || m == 106) e = 0.35 + 1.1 * l;
        else if (m == 102 || m == 113 || m == 117 || m == 112) e = smoothstep(0.06, 0.5, maxOf(albedo)) * smoothstep(0.15, 0.45, c) * 0.8;
        else if (m == 115 || m == 122) e = smoothstep(0.25, 0.6, albedo.r) * smoothstep(0.12, 0.4, c);
        else if (m == 119 || m == 120) e = smoothstep(0.25, 0.7, l) * 0.35;
        else if (m == 100 || m == 101 || m == 116 || m == 118 || m == 121) e = smoothstep(0.30, 0.70, maxOf(albedo)) * smoothstep(0.18, 0.62, l);
        o.emission = sat(e);
    }
    return o;
}

bool isMetal(float f0) { return f0 > 0.899; }
// Reflectance of a metal: measured values for iron, gold, aluminium, chrome, copper,
// lead, platinum and silver, otherwise the albedo itself
vec3 metalF0(float f0, vec3 albedo) {
    int k = int(f0 * 255.0 + 0.5);
    vec3 c;
    if (k == 230) c = vec3(0.560, 0.570, 0.580);
    else if (k == 231) c = vec3(1.000, 0.710, 0.290);
    else if (k == 232) c = vec3(0.910, 0.920, 0.920);
    else if (k == 233) c = vec3(0.550, 0.556, 0.554);
    else if (k == 234) c = vec3(0.950, 0.640, 0.540);
    else if (k == 235) c = vec3(0.630, 0.626, 0.641);
    else if (k == 236) c = vec3(0.670, 0.637, 0.585);
    else if (k == 237) c = vec3(0.970, 0.960, 0.915);
    else return albedo;
    return c * mix(vec3(1.0), clamp(albedo * 1.6 + 0.2, vec3(0.0), vec3(1.0)), 0.6);   // keep dirt and wear
}

// labPBR 1.3 decoding. Returns false when the resource pack has no specular map here.
bool labMaterial(vec4 s, inout Material o) {
    if (dot(s, vec4(1.0)) < 0.002) return false;
    o.smoothness = s.r;
    float g = s.g * 255.0;
    o.f0 = g > 229.5 ? s.g : max(s.g, 0.02);        // 230-237: named metals, 238+: tinted by albedo
    o.porosity = s.b * 255.0 < 64.5 ? s.b * 255.0 / 64.0 : 0.25;
    o.sss = max(o.sss, s.b * 255.0 > 64.5 ? (s.b * 255.0 - 65.0) / 190.0 : 0.0);
    float a = s.a * 255.0;
    if (a < 254.5) o.emission = a / 254.0;
    return true;
}

#endif
