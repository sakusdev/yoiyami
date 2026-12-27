// Vanilla sky, sun, moon and clouds are replaced entirely.
#ifdef VSH
void main() { gl_Position = vec4(-10.0, -10.0, -10.0, 1.0); }
#endif
#ifdef FSH
/* RENDERTARGETS: 0 */
layout(location = 0) out vec4 outScene;
void main() { discard; outScene = vec4(0.0); }
#endif
