// Sky with clouds into the upper half (used by reflections), plus shared light colours.
#include "/lib/settings.glsl"
#include "/lib/uniforms.glsl"
#include "/lib/common.glsl"
#include "/lib/atmosphere.glsl"
#include "/lib/skymap.glsl"
#include "/lib/weather.glsl"
#ifdef WORLD_OVERWORLD
uniform sampler2D noisetex;
#include "/lib/aurora.glsl"
#endif
#ifdef VSH
flat out float vAurora;
flat out vec3 vCloud, vDirect, vPX, vNX, vPY, vNY, vPZ, vNZ;
flat out vec3 vCloudLightDir;
flat out vec4 vCloudP; // xy: wind, z: covThresh, w: oc

void main() {
    gl_Position = ftransform();
    vec3 sunD = sunDirScene(), moonD = moonDirScene();
    vCloudLightDir = cloudLightDir();
    float oc = overcastBase();
    float covC = mix(CLOUD_COVERAGE * (1.0 - 0.34 * oc), 0.95, rainStrength);
    vCloudP = vec4(vec2(0.86, 0.35) * frameTimeCounter * 5.0 * CLOUD_SPEED, 0.86 - covC * 0.80, oc);

    vAurora = 0.0;
#if defined WORLD_NETHER
    vDirect = vec3(0.0); vCloud = vec3(0.0);
    vec3 a = skyClear(vec3(0.0, 0.0, 1.0));
    // seas of lava far below light the undersides and walls of everything
    vec3 glow = vec3(0.0850, 0.0330, 0.0110);
    vPX = vNX = vPZ = vNZ = a * 3.6 + 0.0100 + glow * 0.45;
    vPY = a * 3.2 + 0.0085; vNY = a * vec3(3.4, 2.6, 2.2) + 0.0046 + glow;
#elif defined WORLD_END
    vDirect = vec3(0.80, 0.74, 0.76) * 0.40; vCloud = vDirect;
    vec3 a = vec3(0.0330, 0.0310, 0.0480);
    vPX = vNX = vPZ = vNZ = a; vPY = a * 1.5; vNY = a * 0.6;
#else
    vec3 sunC  = SUN_ILLUMINANCE  * atmTransmittance(atmOrigin(), sunD)  * smoothstep(-0.015, 0.055, sunD.y);
    float phase = 0.35 + 0.65 * abs(float(moonPhase) - 4.0) / 4.0;
    vec3 moonC = MOON_ILLUMINANCE * NIGHT_BRIGHTNESS * phase * atmTransmittance(atmOrigin(), moonD) * smoothstep(-0.015, 0.10, moonD.y);
    float dusk = duskAmount() * SUNSET_COLOR;
    sunC = max(mix(vec3(luma(sunC)), sunC, 1.0 + 0.10 * dusk), vec3(0.0));
    vec3 hi = atmOrigin() + vec3(0.0, 2600.0, 0.0);
    vec3 cs = SUN_ILLUMINANCE * atmTransmittance(hi, normalize(vec3(sunD.x, max(sunD.y, 0.004), sunD.z))) * smoothstep(-0.10, 0.02, sunD.y);
    // light bounced around the thick evening air keeps clouds salmon rather than blood red
    cs = max(cs, cs.r * mix(vec3(1.0, 0.62, 0.48), vec3(1.0, 0.335, 0.155), sat(dusk)));
    vCloud = (sunD.y > -0.10 ? cs : moonC) * (1.0 - 0.965 * rainStrength) * mix(1.0, 0.34, oc);
    vDirect = (sunAngle < 0.5 ? sunC : moonC) * (1.0 - 0.965 * rainStrength) * mix(1.0, 0.34, oc);

    // cosine-weighted sky irradiance / PI on the six axes
    vPX = vNX = vPY = vNY = vPZ = vNZ = vec3(0.0);
    for (int i = 0; i < 40; i++) {
        float y = (float(i) + 0.5) / 40.0;
        float r = sqrt(1.0 - y * y);
        float p = float(i) * 2.39996323;
        vec3 d = vec3(cos(p) * r, y, sin(p) * r);
        vec3 L = min(skyClear(d), vec3(4.0));
        vPX += L * max(d.x, 0.0); vNX += L * max(-d.x, 0.0);
        vPZ += L * max(d.z, 0.0); vNZ += L * max(-d.z, 0.0);
        vPY += L * d.y;
    }
    float w = 2.0 / 40.0 * 1.45 / skyDeepen();   // the sky model leaves out most of the multiple scattering
    vPX *= w; vNX *= w; vPY *= w; vPZ *= w; vNZ *= w;
    vec3 ground = vec3(0.115, 0.108, 0.092) * (vPY + vDirect * max(sunAngle < 0.5 ? sunD.y : moonD.y, 0.0) / PI);
    vPX += ground * 0.5; vNX += ground * 0.5; vPZ += ground * 0.5; vNZ += ground * 0.5;
    vNY = ground;
    // an aurora lights the ground a little, snow shows it best
    vAurora = auroraStrength(texelFetch(colortex7, ivec2(9, 0), 0).y);
    if (vAurora > 0.0) {
        vec3 c = AURORA_LOW * vAurora * 0.015;
        vPY += c * 1.5; vNZ += c * 1.5; vPX += c; vNX += c; vPZ += c * 0.6;
    }
    // lightning lights the cloud base, and that lights everything
    float fl = boltFlash();
    if (fl > 0.0) {
        vec3 c = BOLT_COLOR * fl * 0.85, d = normalize(boltPosition());
        vPX += c * (0.45 + 0.55 * max(d.x, 0.0)); vNX += c * (0.45 + 0.55 * max(-d.x, 0.0));
        vPZ += c * (0.45 + 0.55 * max(d.z, 0.0)); vNZ += c * (0.45 + 0.55 * max(-d.z, 0.0));
        vPY += c; vNY += c * 0.12;
        vCloud += c * 3.0;
    }
#endif
}
#endif

#ifdef FSH
flat in float vAurora;
flat in vec3 vCloud, vDirect, vPX, vNX, vPY, vNY, vPZ, vNZ;
flat in vec3 vCloudLightDir;
flat in vec4 vCloudP;
#ifndef WORLD_OVERWORLD
uniform sampler2D noisetex;
#endif
#include "/lib/clouds.glsl"
/* RENDERTARGETS: 7 */
layout(location = 0) out vec4 outSky;

void main() {
    ivec2 px = ivec2(gl_FragCoord.xy);
    if (px.y == 0 && px.x < 8) {
        vec3 c = px.x == 0 ? vDirect : px.x == 1 ? vPX : px.x == 2 ? vNX : px.x == 3 ? vPY : px.x == 4 ? vNY : px.x == 5 ? vPZ : px.x == 6 ? vNZ : vCloud;
        outSky = vec4(c, 1.0);
        return;
    }
    if (px.y < 256) { outSky = texelFetch(colortex7, px, 0); return; }

    vec4 prev = texelFetch(colortex7, px, 0);
    bool empty = dot(prev.rgb, vec3(1.0)) <= 0.0;
    // a quarter per frame with matched blend weight (1 - 0.92^4 = 0.2836)
    if (!empty && skyBlockIdle(px)) {
        outSky = prev;
        return;
    }

    vec3 dir = skyUVToDir((vec2(px.x, px.y - 256) + 0.5) / SKYMAP_REGION);
    vec3 L = skyClear(dir);
#ifdef WORLD_OVERWORLD
    if (vAurora > 0.0) L += aurora(dir, vAurora, ignT(vec2(px), frameCounter), 9);
#endif
#if CLOUD_QUALITY > 0 && defined WORLD_OVERWORLD
    if (dir.y > 0.01) {
        LightEnv env = LightEnv(vDirect, vCloud, vPX, vNX, vPY, vNY, vPZ, vNZ);
        CloudParams cp = CloudParams(vCloudP.xy, vCloudP.z, vCloudP.w, frameTimeCounter * 1.2 * CLOUD_SPEED);
        vec4 ci = highCloudsFast(dir, vCloudLightDir, env, cp);
        L = L * ci.a + ci.rgb;
        float md;
        vec4 c = cloudMarchFast(dir, ignT(vec2(px), frameCounter), 9, 3, 9000.0, vCloudLightDir, env, false, cp, md);
        L = L * c.a + c.rgb;
    }
#endif
    float k = empty ? 1.0 : 0.2836;
    outSky = vec4(mix(prev.rgb, max(L, vec3(0.0)), k), 1.0);
}
#endif
