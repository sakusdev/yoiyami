// Enchantment glint: added on top of the lit scene through colortex0.
#include "/lib/settings.glsl"
#include "/lib/uniforms.glsl"
#include "/lib/common.glsl"
#include "/lib/space.glsl"
#include "/lib/skymap.glsl"
#ifdef VSH
flat out float vDay;
out vec2 texcoord;
out vec4 glcolor;
void main() {
    texcoord = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    glcolor = gl_Color;
#ifdef WORLD_NETHER
    vDay = 0.06;
#else
    vDay = luma(skyTexel(3)) * sq(float(eyeBrightnessSmooth.y) * (1.0 / 240.0));
#endif
    gl_Position = toRegion(gl_ProjectionMatrix * (gl_ModelViewMatrix * gl_Vertex));
}
#endif
#ifdef FSH
in vec2 texcoord;
in vec4 glcolor;
flat in float vDay;
uniform sampler2D gtexture;
/* RENDERTARGETS: 0 */
layout(location = 0) out vec4 outScene;
void main() {
    if (offRegion()) discard;
    vec4 c = texture(gtexture, texcoord) * glcolor;
    if (c.a < 0.05) discard;
    vec3 g = toLinear(c.rgb);
    // the blend is source squared plus destination
    outScene = vec4(sqrt(max(mix(vec3(luma(g)), g, 0.8) * (0.035 + 0.75 * vDay), vec3(0.0))), 0.0);
}
#endif
