#ifndef LIB_SPACE
#define LIB_SPACE

// With RENDER_SCALE below 100 everything up to the temporal filter is drawn into the
// lower left part of the buffers, `viewSize` pixels large, and composite3 rebuilds the
// full picture from the jittered frames. "uv" always means 0..1 across the picture;
// rt() turns it into a texture coordinate of the screen buffers.
vec2 outSize = vec2(viewWidth, viewHeight);
#if RENDER_SCALE < 100 && !defined FULL_OUTPUT
  #define SCALED
vec2 viewSize = max(floor(outSize * (float(RENDER_SCALE) * 0.005)) * 2.0, vec2(16.0));
#else
vec2 viewSize = outSize;
#endif
vec2 pixelSize = 1.0 / viewSize;
vec2 texScale  = viewSize / outSize;

vec2 rt(vec2 uv) {
#ifdef SCALED
    return clamp(uv, pixelSize * 0.5, 1.0 - pixelSize * 0.5) * texScale;
#else
    return uv;
#endif
}
vec2 rtHalf(vec2 uv) { // the same for buffers of half size
#ifdef SCALED
    return clamp(uv, pixelSize, 1.0 - pixelSize) * texScale;
#else
    return uv;
#endif
}
#ifdef FSH
bool offRegion() {
#ifdef SCALED
    return any(greaterThanEqual(gl_FragCoord.xy, viewSize));
#else
    return false;
#endif
}
#endif

const vec2 HALTON_8[8] = vec2[8](
    vec2(0.50000000, 0.33333333),
    vec2(0.25000000, 0.66666667),
    vec2(0.75000000, 0.11111111),
    vec2(0.12500000, 0.44444444),
    vec2(0.62500000, 0.77777778),
    vec2(0.37500000, 0.22222222),
    vec2(0.87500000, 0.55555556),
    vec2(0.06250000, 0.88888889)
);

// Sub-pixel jitter in NDC units
vec2 getJitter() {
#if defined TAA && defined SCALED
    // more output pixels than input pixels: a longer sequence visits all of them
    return (fract(vec2(0.7548777, 0.5698403) * float((frameCounter & 31) + 1)) - 0.5) * 2.0 * pixelSize;
#elif defined TAA && (defined PHOTO_MODE || defined LONG_EXPOSURE)
    return (fract(vec2(0.7548777, 0.5698403) * float((frameCounter & 63) + 1)) - 0.5) * 2.0 * pixelSize;
#elif defined TAA
    return (HALTON_8[frameCounter & 7] - 0.5) * 2.0 * pixelSize;
#else
    return vec2(0.0);
#endif
}

// clip position of scene geometry -> jittered, inside the drawn region
vec4 toRegion(vec4 p) {
    p.xy += getJitter() * p.w;
#ifdef SCALED
    p.xy = (p.xy + p.w) * texScale - p.w;
#endif
    return p;
}
// the same for screen passes
vec4 regionQuad(vec4 p) {
#ifdef SCALED
    p.xy = (p.xy + p.w) * texScale - p.w;
#endif
    return p;
}

vec3 projectDivide(mat4 m, vec3 p) { vec4 h = m * vec4(p, 1.0); return h.xyz / h.w; }

bool isHand(float depth) { return depth < 0.56; }
float fixHandDepth(float depth) { return isHand(depth) ? (depth * 2.0 - 1.0) / 0.125 * 0.5 + 0.5 : depth; }

vec3 screenToViewNoHand(vec2 uv, float depth, vec2 jitter) {
    vec3 ndc = vec3(uv, depth) * 2.0 - 1.0;
    ndc.xy -= jitter;
    return projectDivide(gbufferProjectionInverse, ndc);
}
vec3 screenToView(vec2 uv, float depth) {
    vec3 ndc = vec3(uv, fixHandDepth(depth)) * 2.0 - 1.0;
    ndc.xy -= getJitter();
    return projectDivide(gbufferProjectionInverse, ndc);
}
vec3 viewToScreen(vec3 v) {
    vec3 ndc = projectDivide(gbufferProjection, v);
    ndc.xy += getJitter();
    return ndc * 0.5 + 0.5;
}
// "scene" space: world axes, origin at the camera
vec3 viewToScene(vec3 v) { return mat3(gbufferModelViewInverse) * v + gbufferModelViewInverse[3].xyz; }
vec3 sceneToView(vec3 s) { return mat3(gbufferModelView) * s + gbufferModelView[3].xyz; }
vec3 dirToScene(vec3 v)  { return mat3(gbufferModelViewInverse) * v; }
vec3 dirToView(vec3 s)   { return mat3(gbufferModelView) * s; }

// Previous frame UV of a scene position (un-jittered)
vec3 reprojectScene(vec3 scene, bool sky) {
    vec3 p = sky ? scene : scene + (cameraPosition - previousCameraPosition);
    p = mat3(gbufferPreviousModelView) * p + gbufferPreviousModelView[3].xyz * (sky ? 0.0 : 1.0);
    vec4 c = gbufferPreviousProjection * vec4(p, 1.0);
    return vec3(c.xy / c.w * 0.5 + 0.5, -p.z);
}

// Terrain drawn by the Distant Horizons mod, which has its own depth buffer and projection
#ifdef DISTANT_HORIZONS
uniform mat4 dhProjection, dhProjectionInverse;
uniform int dhRenderDistance;
float farView = max(far, float(dhRenderDistance));
vec3 dhToView(vec2 uv, float depth) {
    vec3 ndc = vec3(uv, depth) * 2.0 - 1.0;
    ndc.xy -= getJitter();
    return projectDivide(dhProjectionInverse, ndc);
}
float dhLinear(float d) {
    float z = d * 2.0 - 1.0;
    return -(dhProjectionInverse[2].z * z + dhProjectionInverse[3].z) / (dhProjectionInverse[2].w * z + dhProjectionInverse[3].w);
}
#else
float farView = far;
#endif

float linearDepth(float d) { // positive view distance along -Z
    float z = fixHandDepth(d) * 2.0 - 1.0;
    return -(gbufferProjectionInverse[2].z * z + gbufferProjectionInverse[3].z) / (gbufferProjectionInverse[2].w * z + gbufferProjectionInverse[3].w);
}

#endif
