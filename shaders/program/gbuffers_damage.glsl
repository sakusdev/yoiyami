// Block breaking cracks: multiplies the stored albedo.
#include "/lib/settings.glsl"
#include "/lib/uniforms.glsl"
#include "/lib/common.glsl"
#include "/lib/space.glsl"
#ifdef VSH
out vec2 texcoord;
void main() {
    texcoord = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    gl_Position = toRegion(gl_ProjectionMatrix * (gl_ModelViewMatrix * gl_Vertex));
}
#endif
#ifdef FSH
in vec2 texcoord;
uniform sampler2D gtexture;
/* RENDERTARGETS: 1 */
layout(location = 0) out vec4 outAlbedo;
void main() {
    vec4 c = texture(gtexture, texcoord);
    if (c.a < 0.1) discard;
    outAlbedo = vec4(c.rgb, 0.0);
}
#endif
