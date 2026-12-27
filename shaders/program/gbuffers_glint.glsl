// Enchantment glint: added on top of the lit scene through colortex0.
#include "/lib/settings.glsl"
#include "/lib/uniforms.glsl"
#include "/lib/common.glsl"
#include "/lib/space.glsl"
#ifdef VSH
out vec2 texcoord;
out vec4 glcolor;
void main() {
    texcoord = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    glcolor = gl_Color;
    gl_Position = toRegion(gl_ProjectionMatrix * (gl_ModelViewMatrix * gl_Vertex));
}
#endif
#ifdef FSH
in vec2 texcoord;
in vec4 glcolor;
uniform sampler2D gtexture;
/* RENDERTARGETS: 0 */
layout(location = 0) out vec4 outScene;
void main() {
    if (offRegion()) discard;
    vec4 c = texture(gtexture, texcoord) * glcolor;
    if (c.a < 0.05) discard;
    vec3 g = toLinear(c.rgb);
    outScene = vec4(mix(vec3(luma(g)), g, 0.7) * 0.20, 0.0);
}
#endif
