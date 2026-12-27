#ifndef LIB_SKYMAP
#define LIB_SKYMAP
// colortex7 (512x512): lower half = clear sky, upper half = sky with clouds.
// The first texels of row 0 carry light colours shared by every other pass.

uniform sampler2D colortex7;

const vec2 SKYMAP_REGION = vec2(512.0, 256.0);

vec2 skyDirToUV(vec3 d, float region) {
    float u = atan(d.z, d.x) / TAU + 0.5;
    float e = asin(clamp(d.y, -1.0, 1.0));
    float v = 0.5 + 0.5 * sign(e) * sqrt(abs(e) / (0.5 * PI));
    vec2 uv = clamp(vec2(u, v), 2.0 / SKYMAP_REGION, 1.0 - 2.0 / SKYMAP_REGION);
    return vec2(uv.x, (uv.y + region) * 0.5);
}
vec3 skyUVToDir(vec2 uv) { // uv inside one region
    float a = (uv.x - 0.5) * TAU;
    float s = uv.y * 2.0 - 1.0;
    float e = sign(s) * s * s * 0.5 * PI;
    return vec3(cos(a) * cos(e), sin(e), sin(a) * cos(e));
}

// The sky maps refresh a quarter of their area per frame, in 16x16 blocks. Blocks matter:
// a per-pixel checkerboard leaves one live pixel in every 2x2 quad, so a GPU saves nothing.
bool skyBlockIdle(ivec2 px) { return (((px.x >> 4) & 1) | (((px.y >> 4) & 1) << 1)) != (frameCounter & 3); }

vec3 skyClear(vec3 d)  { return textureLod(colortex7, skyDirToUV(d, 0.0), 0.0).rgb; }
vec3 skyCloudy(vec3 d) { return textureLod(colortex7, skyDirToUV(d, 1.0), 0.0).rgb; }

vec3 skyTexel(int i) { return texelFetch(colortex7, ivec2(i, 0), 0).rgb; }

struct LightEnv {
    vec3 direct;            // illuminance of the active sun / moon at the camera
    vec3 cloud;             // the same for the cloud layer
    vec3 px, nx, py, ny, pz, nz; // ambient radiance per axis
};
LightEnv fetchLightEnv() {
    LightEnv e;
    e.direct = skyTexel(0);
    e.cloud = skyTexel(7);
    e.px = skyTexel(1); e.nx = skyTexel(2);
    e.py = skyTexel(3); e.ny = skyTexel(4);
    e.pz = skyTexel(5); e.nz = skyTexel(6);
    return e;
}
vec3 ambientFrom(LightEnv e, vec3 n) {
    vec3 w = n * n;
    return (n.x > 0.0 ? e.px : e.nx) * w.x + (n.y > 0.0 ? e.py : e.ny) * w.y + (n.z > 0.0 ? e.pz : e.nz) * w.z;
}

vec3 sunDirScene()   { return normalize(mat3(gbufferModelViewInverse) * sunPosition); }
vec3 moonDirScene()  { return normalize(mat3(gbufferModelViewInverse) * moonPosition); }
// Direction of the light that reaches the clouds
vec3 cloudLightDir() {
    vec3 s = sunDirScene();
    return s.y > -0.10 ? normalize(vec3(s.x, max(s.y, 0.015), s.z)) : normalize(mat3(gbufferModelViewInverse) * moonPosition);
}
vec3 lightDirScene() {
    return normalize(mat3(gbufferModelViewInverse) * shadowLightPosition);
}

#endif
