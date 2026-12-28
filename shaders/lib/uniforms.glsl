#ifndef LIB_UNIFORMS
#define LIB_UNIFORMS

uniform mat4 gbufferModelView, gbufferModelViewInverse, gbufferPreviousModelView;
uniform mat4 gbufferProjection, gbufferProjectionInverse, gbufferPreviousProjection;
uniform mat4 shadowModelView, shadowProjection;

uniform vec3 cameraPosition, previousCameraPosition;
uniform vec3 sunPosition, moonPosition, shadowLightPosition;
uniform vec3 fogColor, skyColor;

uniform float viewWidth, viewHeight, aspectRatio;
uniform float near, far;
uniform float frameTimeCounter, frameTime;
uniform float rainStrength, wetness;
uniform float sunAngle;
uniform float eyeAltitude;
uniform float nightVision, blindness, darknessFactor, darknessLightFactor;
uniform float centerDepthSmooth;

uniform int frameCounter;
uniform int isEyeInWater;
uniform int moonPhase;
uniform int worldTime, worldDay;
uniform int heldBlockLightValue, heldBlockLightValue2;
uniform int heldItemId, heldItemId2;
uniform ivec2 eyeBrightness, eyeBrightnessSmooth;
uniform int biome_precipitation;        // 0 none, 1 rain, 2 snow
uniform float temperature;              // of the biome: 0 snowy, 0.25 taiga, 0.8 plains, 2 desert
uniform float rainfall;                 // of the biome: 0 desert, 0.4 plains, 0.9 jungle
uniform vec4 lightningBoltPosition;     // relative to the camera, w = 1 while a bolt exists
uniform vec3 relativeEyePosition;       // camera minus eye

#endif
