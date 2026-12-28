#ifndef LIB_SETTINGS
#define LIB_SETTINGS

// ───────── 影 / Shadows ─────────
const int   shadowMapResolution = 1536;     // [1024 1536 2048 3072 4096 6144 8192]
const float shadowDistance      = 96.0;     // [64.0 80.0 96.0 112.0 128.0 160.0 192.0 224.0 256.0 320.0]
#define SHADOW_SAMPLES 6        // [4 6 8 12 16 24 32]
#define SHADOW_SOFTNESS 1.0      // [0.25 0.50 0.75 1.0 1.5 2.0 3.0]
//#define COLORED_SHADOWS
#define CONTACT_SHADOWS

// ───────── 間接光 / Indirect light ─────────
#define GI_QUALITY 1             // [0 1 2 3]
#define RAY_GI 0                 // [0 1 2 3]
#define GI_STRENGTH 1.0          // [0.0 0.25 0.50 0.75 1.0 1.25 1.5 2.0]
#define AO_STRENGTH 1.0          // [0.0 0.25 0.50 0.75 1.0 1.25 1.5]
#define COLORED_LIGHT
#define AUTO_LIGHTS
#define MOVING_LIGHTS
#define BLOCKLIGHT_RAYS 1        // [1 2 4]
//#define BLOCK_BOUNCE
#define BOUNCE_STRENGTH 1.0      // [0.0 0.25 0.50 0.75 1.0 1.25 1.5 2.0]
#define FLICKER
#define AIR_GLOW 1.0             // [0.0 0.25 0.50 0.75 1.0 1.5 2.0 3.0]

// ───────── 空と雲 / Sky and clouds ─────────
#define OVERCAST 0.0             // [0.0 0.15 0.30 0.45 0.55 0.65 0.75 0.85 1.0]
#define WEATHER_DRIFT
#define CLOUD_QUALITY 1          // [0 1 2 3]
#define CLOUD_COVERAGE 0.50      // [0.20 0.30 0.35 0.40 0.45 0.50 0.55 0.60 0.70 0.80]
#define CLOUD_ALTITUDE 420.0     // [260.0 320.0 380.0 420.0 500.0 600.0 800.0]
#define CLOUD_SPEED 1.0          // [0.0 0.25 0.5 1.0 2.0 4.0]
#define CLOUD_SHADOWS
#define SUNSET_COLOR 1.0         // [0.0 0.25 0.50 0.75 1.0 1.25 1.5 2.0]
#define MILKY_WAY 1.0            // [0.0 0.25 0.50 0.75 1.0 1.5 2.0 3.0]
#define STARS_BRIGHTNESS 1.0     // [0.0 0.5 1.0 1.5 2.0 3.0]
#define SNOW_COVER
#define LIGHTNING 1.0            // [0.0 0.5 1.0 1.5 2.0]
#define RAINBOW 1.0              // [0.0 0.5 1.0 1.5 2.0]

// ───────── 季節と自然 / Seasons and nature ─────────
#define SEASONS 1                // [0 1 2 3 4 5]
#define SEASON_LENGTH 8          // [1 2 4 8 12 16 24 32 48]
#define AURORA 1                 // [0 1 2]
#define AURORA_BRIGHTNESS 1.0    // [0.25 0.50 0.75 1.0 1.5 2.0 3.0]
#define FIREFLIES 1.0            // [0.0 0.5 1.0 1.5 2.0 3.0]
#define CLIMATE_AIR
#define SANDSTORM 1.0            // [0.0 0.5 1.0 1.5 2.0]
#define DIAMOND_DUST
#define FALLING_LEAVES
#define SNOW_TRACKS
//#define RAINY_WINDOWS

// ───────── 霧と光芒 / Fog and light shafts ─────────
#define VL_QUALITY 1             // [0 1 2 3]
#define FOG_DENSITY 1.0          // [0.0 0.25 0.50 0.75 1.0 1.25 1.5 2.0 3.0]
#define SHAFT_STRENGTH 1.0       // [0.0 0.25 0.50 0.75 1.0 1.5 2.0 3.0]
#define GROUND_MIST
#define BORDER_FOG

// ───────── 水 / Water ─────────
#define WATER_WAVE_HEIGHT 1.0    // [0.0 0.25 0.50 0.75 1.0 1.25 1.5 2.0]
#define WATER_CLARITY 1.0        // [0.25 0.50 0.75 1.0 1.5 2.0 3.0]
#define WATER_REFRACTION
#define WATER_CAUSTICS
#define SSR_QUALITY 1            // [0 1 2 3]
//#define RAY_REFLECTIONS
//#define WATER_RIPPLES
#define SHORE_WAVES

// ───────── ネザーとエンド / Nether and End ─────────
#define LAVA_DETAIL
#define HEAT_HAZE 1.0            // [0.0 0.5 1.0 1.5 2.0]
#define EMBERS 1.0               // [0.0 0.5 1.0 1.5 2.0]
#define BLACK_HOLE

// ───────── 質感 / Materials ─────────
#define AUTO_PBR
#define LABPBR
#define AUTO_RELIEF
//#define PARALLAX
#define PARALLAX_DEPTH 1.0       // [0.25 0.50 0.75 1.0 1.25 1.5 2.0]
#define SMOOTH_TEXTURES
#define SOFT_EDGES
#define WET_SHORES
#define ORGANIC_PLANTS
#define RELIEF_STRENGTH 1.0      // [0.25 0.50 0.75 1.0 1.25 1.5 2.0]
#define NATURAL_ALBEDO
#define SURFACE_VARIATION
#define NORMAL_STRENGTH 1.0      // [0.25 0.50 0.75 1.0 1.25 1.5 2.0]
#define EMISSION_STRENGTH 1.0    // [0.25 0.50 0.75 1.0 1.5 2.0 3.0]
#define RAIN_PUDDLES
#define OPAQUE_REFLECTIONS
#define WAVING_PLANTS
#define SOFT_PARTICLES

// ───────── 明るさ / Brightness ─────────
#define NIGHT_BRIGHTNESS 1.0     // [0.25 0.50 0.75 1.0 1.5 2.0 3.0 4.0 6.0]
#define CAVE_BRIGHTNESS 1.0      // [0.0 0.5 1.0 2.0 4.0 8.0 16.0 32.0]
#define BLOCKLIGHT_BRIGHTNESS 1.0 // [0.50 0.75 1.0 1.25 1.5 2.0]
#define SHADOW_LIFT 1.0          // [0.0 0.25 0.50 0.75 1.0 1.25 1.5]
#define EXPOSURE 0.0             // [-2.0 -1.5 -1.0 -0.75 -0.5 -0.25 0.0 0.25 0.5 0.75 1.0 1.5 2.0]
#define AUTO_EXPOSURE

// ───────── 色 / Colour grading ─────────
#define LOOK 0                   // [0 1 2 3 4 5]
#define SATURATION 0.65          // [0.0 0.20 0.40 0.50 0.60 0.65 0.70 0.75 0.80 0.85 0.90 1.0 1.1 1.2 1.4]
#define CONTRAST 1.05            // [0.80 0.90 1.0 1.05 1.10 1.15 1.2 1.3 1.4]
#define SPLIT_TONE 1.0           // [0.0 0.25 0.5 0.75 1.0 1.5 2.0]
#define NIGHT_DESATURATION 1.0   // [0.0 0.25 0.5 0.75 1.0]

// ───────── カメラ / Camera ─────────
//#define PHOTO_MODE
#define RENDER_SCALE 67          // [50 60 67 75 85 100]
#define TAA
#define SHARPENING 0.4           // [0.0 0.2 0.3 0.4 0.5 0.6 0.8 1.0]
#define BLOOM_STRENGTH 1.0       // [0.0 0.25 0.50 0.75 1.0 1.5 2.0 3.0]
#define VIGNETTE 1.0             // [0.0 0.25 0.50 0.75 1.0 1.5 2.0]
#define FILM_GRAIN 1.0           // [0.0 0.5 1.0 1.5 2.0 3.0]
//#define LENS_EFFECTS
#define LETTERBOX 0              // [0 185 200 235 239]
//#define DOF
#define DOF_STRENGTH 1.0         // [0.25 0.5 0.75 1.0 1.5 2.0 3.0]
#define FOCUS_DISTANCE 0.0       // [0.0 0.5 0.75 1.0 1.5 2.0 2.5 3.0 4.0 5.0 6.0 8.0 10.0 12.0 15.0 20.0 25.0 30.0 40.0 50.0 70.0 100.0 150.0 200.0 300.0 500.0]
#define APERTURE_BLADES 0        // [0 5 6 7 8 9]
//#define MOTION_BLUR
#define SHUTTER 0.5              // [0.25 0.5 0.75 1.0 1.5 2.0]
//#define LONG_EXPOSURE
#define GUIDE 0                  // [0 1 2 3]

// ───────── 太陽の軌道 / Celestial ─────────
const float sunPathRotation = -35.0; // [-60.0 -50.0 -45.0 -40.0 -35.0 -30.0 -25.0 -20.0 -10.0 0.0 10.0 20.0 25.0 30.0 35.0 40.0 45.0 50.0 60.0]

// ───────── 固定値 / Fixed directives (not options) ─────────
const float shadowDistanceRenderMul  = 1.0;
const float entityShadowDistanceMul  = 0.25;
const float shadowIntervalSize       = 2.0;
const bool  shadowHardwareFiltering  = false;
const bool  shadowtex0Nearest        = true;
const bool  shadowtex1Nearest        = true;
const bool  shadowcolor0Nearest      = true;
const float voxelDistance            = 64.0;
const float wetnessHalflife          = 250.0;
const float drynessHalflife          = 120.0;
const float eyeBrightnessHalflife    = 6.0;
const float centerDepthHalflife      = 1.0;
const float ambientOcclusionLevel    = 1.0;

/*
const int colortex0Format  = RGBA16F;
const int colortex1Format  = RGBA8;
const int colortex2Format  = RGBA16;
const int colortex3Format  = RGBA16F;
const int colortex4Format  = R11F_G11F_B10F;
const int colortex5Format  = RGBA16F;
const int colortex6Format  = RG16F;
const int colortex7Format  = RGBA16F;
const int colortex8Format  = RGBA16F;
const int colortex9Format  = RGBA16F;
const int colortex10Format = R11F_G11F_B10F;
const int colortex11Format = RGBA8;
const int colortex12Format = R11F_G11F_B10F;
const int shadowcolor0Format = RGBA8;
const bool colortex3Clear = false;
const bool colortex4Clear = false;
const bool colortex5Clear = false;
const bool colortex6Clear = false;
const bool colortex7Clear = false;
const bool colortex9Clear = false;
const bool colortex10Clear = false;
const vec4 colortex0ClearColor = vec4(0.0, 0.0, 0.0, 1.0);
const vec4 colortex1ClearColor = vec4(0.0, 0.0, 0.0, 0.0);
const vec4 colortex2ClearColor = vec4(0.5, 0.5, 0.0, 0.0);
const vec4 colortex11ClearColor = vec4(0.0, 0.0, 0.0, 0.0);
const vec4 shadowcolor0ClearColor = vec4(1.0, 1.0, 1.0, 1.0);
*/

// Iris only lists a switch that is referenced by a bare #ifdef somewhere.
#ifdef COLORED_SHADOWS
#endif
#ifdef CONTACT_SHADOWS
#endif
#ifdef COLORED_LIGHT
#endif
#ifdef AUTO_LIGHTS
#endif
#ifdef MOVING_LIGHTS
#endif
#ifdef SNOW_TRACKS
#endif
#ifdef CLIMATE_AIR
#endif
#ifdef DIAMOND_DUST
#endif
#ifdef FALLING_LEAVES
#endif
#ifdef RAINY_WINDOWS
#endif
#ifdef BLOCK_BOUNCE
#endif
#ifdef FLICKER
#endif
#ifdef PHOTO_MODE
#endif
#ifdef CLOUD_SHADOWS
#endif
#ifdef GROUND_MIST
#endif
#ifdef BORDER_FOG
#endif
#ifdef WATER_REFRACTION
#endif
#ifdef WATER_CAUSTICS
#endif
#ifdef AUTO_PBR
#endif
#ifdef LABPBR
#endif
#ifdef AUTO_RELIEF
#endif
#ifdef PARALLAX
#endif
#ifdef SMOOTH_TEXTURES
#endif
#ifdef SOFT_EDGES
#endif
#ifdef WET_SHORES
#endif
#ifdef ORGANIC_PLANTS
#endif
#ifdef WEATHER_DRIFT
#endif
#ifdef NATURAL_ALBEDO
#endif
#ifdef SURFACE_VARIATION
#endif
#ifdef LENS_EFFECTS
#endif
#ifdef RAIN_PUDDLES
#endif
#ifdef OPAQUE_REFLECTIONS
#endif
#ifdef WAVING_PLANTS
#endif
#ifdef SOFT_PARTICLES
#endif
#ifdef AUTO_EXPOSURE
#endif
#ifdef TAA
#endif
#ifdef DOF
#endif
#ifdef SNOW_COVER
#endif
#ifdef WATER_RIPPLES
#endif
#ifdef SHORE_WAVES
#endif
#ifdef LAVA_DETAIL
#endif
#ifdef BLACK_HOLE
#endif
#ifdef MOTION_BLUR
#endif
#ifdef LONG_EXPOSURE
#endif
#ifdef RAY_REFLECTIONS
#endif

// Coloured block light needs compute shaders and custom images. It falls back silently.
#ifdef COLORED_LIGHT
  #if defined IRIS_FEATURE_COMPUTE_SHADERS && defined IRIS_FEATURE_CUSTOM_IMAGES
    #define VOXEL_LIGHT
  #endif
#endif
// Rays through the same block map, for light and reflections from outside the picture
#ifdef VOXEL_LIGHT
  #if RAY_GI > 0 && GI_QUALITY > 0
    #define VOXEL_GI
  #endif
  #if defined RAY_REFLECTIONS && SSR_QUALITY > 0
    #define VOXEL_REFLECTIONS
  #endif
  #if defined VOXEL_GI || defined VOXEL_REFLECTIONS
    #define RAY_FACES
  #endif
  #ifdef MOVING_LIGHTS
    #define LIVE_LIGHTS
  #endif
  #if defined SNOW_TRACKS && defined WORLD_OVERWORLD
    #define FOOTPRINTS
  #endif
#endif

#endif
