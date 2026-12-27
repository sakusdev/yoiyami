#ifndef LIB_SEENDEPTH
#define LIB_SEENDEPTH
// Depth of what the eye looks at. Glass does not count: fog, focus and motion belong to the view behind it.
#ifdef RAINY_WINDOWS
uniform sampler2D colortex11;      // glass leaves a mark here, see gbuffers_translucent
float seenDepth(ivec2 p) {
    float d = texelFetch(depthtex0, p, 0).r, b = texelFetch(depthtex1, p, 0).r;
    if (b > d) {
        vec4 k = texelFetch(colortex11, p, 0);
        if (k.r > 0.98 && k.b > 0.98 && k.g < 0.02) d = b;
    }
    return d;
}
#else
float seenDepth(ivec2 p) { return texelFetch(depthtex0, p, 0).r; }
#endif
#endif
