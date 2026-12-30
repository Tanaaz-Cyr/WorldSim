import Foundation
import simd
import CoreGraphics

// MARK: - GPU data types (must match the Metal source below)

struct CitySceneVertex {
    var pos: SIMD4<Float>       // xyz world position, w = 1
    var normal: SIMD4<Float>    // xyz normal, w = 0
    var color: SIMD4<Float>     // rgb colour, a = emissive extra (or < 0 for animated water)
}

/// Must match `CitySceneUniforms` in `CitySceneShaderSource`.
struct CitySceneUniforms {
    var viewProj: simd_float4x4
    var shadowVP: simd_float4x4
    var camPos: SIMD4<Float>
    var sunDir: SIMD4<Float>        // xyz = direction towards the sun, w = direct sunlight strength
    var sunColor: SIMD4<Float>      // rgb of direct sunlight
    var ambient: SIMD4<Float>       // rgb sky ambient light
    var groundAmbient: SIMD4<Float> // rgb ground bounce light
    var skyTop: SIMD4<Float>        // rgb zenith sky colour
    var skyHorizon: SIMD4<Float>    // rgb horizon sky colour
    var fogColor: SIMD4<Float>      // rgb distance haze
    var params: SIMD4<Float>        // x = time, y = aspect, z = fog start, w = fog end
    var params2: SIMD4<Float>       // xy = sun position in NDC, z = sun disc/glow visibility, w = star visibility
    var lightParams: SIMD4<Float>   // x = lamps/fires on (0…1), y = cloud, z = wetness, w = snow cover
    var shadowParams: SIMD4<Float>  // x = shadows enabled (0/1), y = shadow texel size, z = depth bias, w = unused
    var waterParams: SIMD4<Float>   // xy = outward direction (x, z), z = water start distance from centre, w = mode (1 river, 2 sea)
    var waterParams2: SIMD4<Float>  // xy = along-shore direction (x, z), z = river half width / sea shallow range, w = frozen (0/1)
}

enum CitySceneShaderSource {
    static let metal = """
#include <metal_stdlib>
using namespace metal;

struct CitySceneUniforms {
    float4x4 viewProj;
    float4x4 shadowVP;
    float4 camPos;
    float4 sunDir;
    float4 sunColor;
    float4 ambient;
    float4 groundAmbient;
    float4 skyTop;
    float4 skyHorizon;
    float4 fogColor;
    float4 params;
    float4 params2;
    float4 lightParams;
    float4 shadowParams;
    float4 waterParams;
    float4 waterParams2;
};

struct CityVIn {
    float4 pos;
    float4 normal;
    float4 color;
};

struct CityVOut {
    float4 position [[position]];
    float3 worldPos;
    float3 normal;
    float4 color;
};

struct CityShadowOut {
    float4 position [[position]];
};

vertex CityVOut citySceneVertex(uint vid [[vertex_id]],
                                constant CityVIn* verts [[buffer(0)]],
                                constant CitySceneUniforms& u [[buffer(1)]]) {
    CityVIn v = verts[vid];
    CityVOut o;
    o.position = u.viewProj * float4(v.pos.xyz, 1.0);
    o.worldPos = v.pos.xyz;
    o.normal = v.normal.xyz;
    o.color = v.color;
    return o;
}

vertex CityShadowOut cityShadowVertex(uint vid [[vertex_id]],
                                      constant CityVIn* verts [[buffer(0)]],
                                      constant CitySceneUniforms& u [[buffer(1)]]) {
    CityVIn v = verts[vid];
    CityShadowOut o;
    o.position = u.shadowVP * float4(v.pos.xyz, 1.0);
    return o;
}

float cityHash21(float2 p) {
    return fract(sin(dot(p, float2(127.1, 311.7))) * 43758.5453123);
}

float cityNoise2(float2 p) {
    float2 i = floor(p);
    float2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    float a = cityHash21(i);
    float b = cityHash21(i + float2(1.0, 0.0));
    float c = cityHash21(i + float2(0.0, 1.0));
    float d = cityHash21(i + float2(1.0, 1.0));
    return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float cityFbm(float2 p) {
    return cityNoise2(p) * 0.55 + cityNoise2(p * 2.13 + 7.1) * 0.30 + cityNoise2(p * 4.37 + 3.7) * 0.15;
}

float3 cityGrade(float3 c) {
    c = max(c, 0.0);
    // Filmic response with mild desaturation for a photographic rather than
    // saturated cartoon look.
    c *= 1.05;
    c = (c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14);
    float l = dot(c, float3(0.2126, 0.7152, 0.0722));
    c = mix(float3(l), c, 0.85);
    c = pow(c, float3(0.96));
    return clamp(c, 0.0, 1.0);
}

float3 cityFogTone(float3 lit, float3 worldPos, float3 camPos, constant CitySceneUniforms& u, float strength) {
    float3 c = 1.0 - exp(-lit * 1.35);
    float dist = length(worldPos - camPos);
    float t = clamp((dist - u.params.z) / max(u.params.w - u.params.z, 0.001), 0.0, 1.0);
    float fog = t * t * (3.0 - 2.0 * t) * strength;
    return cityGrade(mix(c, u.fogColor.rgb, fog));
}

float4 cityWaterColor(float3 worldPos, float3 baseColor, constant CitySceneUniforms& u) {
    float2 p = worldPos.xz;
    float t = u.params.x;
    float2 outV = u.waterParams.xy;
    float waterStart = u.waterParams.z;
    float mode = u.waterParams.w;              // 1 = river, 2 = sea
    float2 alongV = u.waterParams2.xy;
    float halfW = u.waterParams2.z;            // river half width / sea shallow range
    float frozen = u.waterParams2.w;
    float dOut = max(dot(p, outV) - waterStart, 0.0);     // distance into the water from the near shore/bank
    float sAlong = dot(p, alongV);
    float3 V = normalize(u.camPos.xyz - worldPos);
    float3 L = normalize(u.sunDir.xyz);
    float cloud = u.lightParams.y;
    float wet = u.lightParams.z;

    if (frozen > 0.5) {
        // Frozen sea / frozen river: pale blue-white pack ice with long pressure cracks,
        // wind-blown snow drifts and a brighter rim of snow where the ice meets the shore.
        float w1 = sin(sAlong * 1.9 + sin(dOut * 2.3) * 1.4 + 0.7);
        float w2 = sin(dOut * 2.1 + sin(sAlong * 1.3 + 0.5) * 1.6 + 2.1);
        float c1 = smoothstep(0.972, 0.996, abs(w1));
        float c2 = smoothstep(0.972, 0.996, abs(w2));
        float crack = max(c1 * 0.85, c2 * 0.75);
        float drift = clamp(sin(sAlong * 1.15 + dOut * 0.85 + t * 0.015) * 0.5 + 0.55, 0.0, 1.0);
        float3 iceC = mix(float3(0.54, 0.71, 0.82), float3(0.86, 0.91, 0.96), drift);
        float snowDrift = smoothstep(0.52, 0.85, sin(sAlong * 2.7 + dOut * 2.0 + 1.0) * 0.5 + 0.5);
        iceC = mix(iceC, float3(0.92, 0.95, 0.98), snowDrift * 0.55);
        iceC = mix(iceC, float3(0.19, 0.37, 0.50), crack * 0.85);
        float rim = smoothstep(0.16, 0.0, dOut) * 0.35;
        iceC = mix(iceC, float3(0.93, 0.96, 0.99), rim);
        float3 amb2 = mix(u.groundAmbient.rgb, u.ambient.rgb, 0.85);
        float3 lit2 = iceC * (amb2 + u.sunColor.rgb * (max(L.y, 0.0) * clamp(u.sunDir.w, 0.0, 2.0) * 0.9)) + iceC * 0.05;
        return float4(cityFogTone(lit2, worldPos, u.camPos.xyz, u, 1.0), 1.0);
    }

    // Animated wave normal: a few broad, smooth swell ripples plus finer cross-chop.
    // River ripples travel downstream along the valley.
    float2 wp;
    float flowT;
    if (mode < 1.5) {
        wp = float2(sAlong, dOut);
        flowT = t * 1.25;
    } else {
        wp = p;
        flowT = t * 0.85;
    }
    float k1 = dot(wp, float2(2.6, 4.4));
    float k2 = dot(wp, float2(-4.1, 5.7));
    float k3 = dot(wp, float2(7.3, -3.4));
    float k4 = dot(wp, float2(11.0, 9.0));
    float2 g;
    g.x = cos(k1 + flowT * 0.9) * 2.6 * 1.00 + cos(k2 - flowT * 1.2) * -4.1 * 0.55 + cos(k3 + flowT * 1.6) * 7.3 * 0.32 + cos(k4 - flowT * 2.1) * 11.0 * 0.18;
    g.y = cos(k1 + flowT * 0.9) * 4.4 * 1.00 + cos(k2 - flowT * 1.2) * 5.7 * 0.55 + cos(k3 + flowT * 1.6) * -3.4 * 0.32 + cos(k4 - flowT * 2.1) * 9.0 * 0.18;
    float waveAmp = (mode < 1.5) ? 0.070 : 0.060;
    float3 N = normalize(float3(-g.x * waveAmp, 1.0, -g.y * waveAmp));
    float ndv = max(dot(N, V), 0.0);
    float fresnel = 0.035 + 0.965 * pow(1.0 - ndv, 4.0);

    // Water body colour: deep centre, paler green shallows near the shore / river banks.
    float edgeDist = (mode < 1.5) ? min(dOut, max(halfW * 2.0 - dOut, 0.0)) : dOut;
    float shallow = exp(-edgeDist * ((mode < 1.5) ? 3.4 : 2.2));
    float3 deepC = (mode < 1.5) ? float3(0.035, 0.115, 0.105) : float3(0.020, 0.085, 0.175);
    float3 shalC = (mode < 1.5) ? float3(0.17, 0.27, 0.22) : float3(0.10, 0.32, 0.34);
    float3 wcol = mix(deepC, shalC, clamp(shallow, 0.0, 1.0));
    // Slow colour currents across the surface.
    wcol *= 0.92 + 0.16 * (sin(k1 * 0.7 - flowT * 0.5) * 0.5 + sin(k3 * 0.8 + flowT * 0.2) * 0.5 + 1.0) * 0.5;
    if (mode < 1.5) {
        wcol = mix(wcol, float3(0.18, 0.16, 0.10), wet * 0.45);   // muddy river after rain
    }
    float sunStrength = clamp(u.sunDir.w, 0.0, 2.0);
    float3 sunC = u.sunColor.rgb;

    // Sky reflection weighted by Fresnel: faint head-on, mirror-bright at grazing angles.
    float3 R = reflect(-V, N);
    float3 skyRef = mix(u.skyHorizon.rgb, u.skyTop.rgb, clamp(R.y * 1.6 - 0.10, 0.0, 1.0));
    float3 ambW = u.ambient.rgb * 1.55 + sunC * (sunStrength * max(L.y, 0.0) * 0.55);
    float3 water = wcol * ambW;
    float reflStrength = fresnel * (1.0 - 0.55 * cloud);
    water = mix(water, skyRef * (0.62 + 0.38 * (1.0 - cloud)), clamp(reflStrength, 0.0, 0.85));

    // Sun glitter: soft sheen plus restrained sparkle on the wave facets.
    float3 H = normalize(L + V);
    float ndh = max(dot(N, H), 0.0);
    float spec = pow(ndh, 90.0) * 0.55 + pow(ndh, 18.0) * 0.10;
    water += sunC * min(spec, 1.2) * sunStrength * (1.0 - 0.45 * cloud) * 0.55;

    // Thin soft foam line lapping at the shoreline / both river banks, plus a faint
    // second ripple line just off shore.
    float wobble = 0.020 * sin(sAlong * 9.0 + t * 1.1) + 0.010 * sin(sAlong * 17.0 - t * 1.7);
    float foamEdge = 0.050 + wobble;
    float foam = smoothstep(foamEdge, 0.0, edgeDist) * 0.62;
    float secondLine = smoothstep(0.020, 0.0, abs(edgeDist - (0.085 + wobble * 1.4))) * 0.22;
    foam = max(foam, secondLine);
    if (mode < 1.5) {
        float bank2 = max(halfW * 2.0 - dOut, 0.0);
        foam = max(foam, smoothstep(foamEdge, 0.0, bank2) * 0.62);
        foam = max(foam, smoothstep(0.020, 0.0, abs(bank2 - (0.085 + wobble * 1.4))) * 0.22);
    }
    float3 foamC = float3(0.88, 0.92, 0.94) * (u.ambient.rgb * 1.35 + sunC * (sunStrength * max(dot(N, L), 0.0) * 0.75 + 0.10));
    water = mix(water, foamC, clamp(foam, 0.0, 0.75));

    // Rain roughens the surface slightly.
    water *= (1.0 - 0.06 * wet);
    return float4(cityFogTone(water, worldPos, u.camPos.xyz, u, 1.0), 1.0);
}

fragment float4 citySceneFragment(CityVOut in [[stage_in]],
                                  constant CitySceneUniforms& u [[buffer(0)]],
                                  depth2d<float> shadowTex [[texture(0)]],
                                  sampler shadowSamp [[sampler(0)]]) {
    float emis = in.color.a;
    if (emis < 0.0) {
        return cityWaterColor(in.worldPos, in.color.rgb, u);
    }
    float3 n = normalize(in.normal);
    float3 L = normalize(u.sunDir.xyz);
    float sunStrength = clamp(u.sunDir.w, 0.0, 2.0);
    float ndl = max(dot(n, L), 0.0);
    float3 base = in.color.rgb;
    float wet = u.lightParams.z;
    float snow = u.lightParams.w;
    float lampOn = clamp(u.lightParams.x, 0.0, 1.0);

    // World-space micro-variation (weathering, surface grain, mottling) so
    // walls, roofs, paving and fields never read as flat cartoon fills.
    float3 wn = abs(n);
    float2 suv;
    if (wn.y > 0.55) {
        suv = in.worldPos.xz;
    } else if (wn.x > wn.z) {
        suv = float2(in.worldPos.z, in.worldPos.y);
    } else {
        suv = float2(in.worldPos.x, in.worldPos.y);
    }
    float grain = cityFbm(suv * 6.5);
    float fine = cityNoise2(suv * 27.0);
    base *= 0.90 + 0.16 * grain + 0.05 * (fine - 0.5);
    // Damp/grime splash near the ground on vertical faces grounds the buildings.
    float vertical = 1.0 - smoothstep(0.55, 0.92, wn.y);
    float splash = (1.0 - smoothstep(0.0, 0.11, in.worldPos.y)) * vertical;
    base *= mix(1.0, 0.74, splash * 0.7);

    if (n.y > 0.3) {
        // Rain darkens up-facing ground and roofs; snow settles on them.
        float up = smoothstep(0.25, 0.95, n.y);
        base = mix(base, base * 0.68, wet * 0.55 * up);
        base = mix(base, float3(0.82, 0.87, 0.94), snow * 0.80 * up);
    }

    // Hemisphere ambient light (sky from above, bounce from below), stronger on upward faces.
    float hemi = n.y * 0.5 + 0.5;
    float3 amb = mix(u.groundAmbient.rgb, u.ambient.rgb, hemi);
    amb *= (0.78 + 0.22 * hemi);

    // Sunlight with a single shadow map (PCF 3x3).
    float shadow = 1.0;
    if (u.shadowParams.x > 0.5 && ndl > 0.0) {
        float4 sp = u.shadowVP * float4(in.worldPos, 1.0);
        float3 ndc = sp.xyz / sp.w;
        float2 uv = ndc.xy * float2(0.5, -0.5) + 0.5;
        if (ndc.z > 0.0 && ndc.z < 1.0 && uv.x > 0.0 && uv.x < 1.0 && uv.y > 0.0 && uv.y < 1.0) {
            float ref = ndc.z - u.shadowParams.z;
            float texel = u.shadowParams.y;
            float sum = 0.0;
            for (int dy = -1; dy <= 1; ++dy) {
                for (int dx = -1; dx <= 1; ++dx) {
                    float2 off = float2(float(dx), float(dy)) * texel;
                    sum += shadowTex.sample_compare(shadowSamp, uv + off, ref, level(0.0));
                }
            }
            shadow = sum / 9.0;
        }
    }

    float3 lit = base * (amb + u.sunColor.rgb * (ndl * sunStrength * shadow));
    // Emissive lights (electric windows, neon, lamps, headlights, beacons) and fires.
    float glowGain = 0.22 + 1.65 * lampOn;
    lit += base * emis * glowGain;
    return float4(cityFogTone(lit, in.worldPos, u.camPos.xyz, u, 1.0), 1.0);
}

struct CharacterIn {
    float4 pos;
    float4 normal;
    float4 uvMat;
    float4 joints;
    float4 weights;
};

struct CharacterInstance {
    float4x4 model;
    float4 skinTint;
    float4 hairTint;
    float4 clothTint;
    float4 jointInfo;
};

struct CharacterVOut {
    float4 position [[position]];
    float3 worldPos;
    float3 normal;
    float2 uv;
    float4 tint;
};

struct CharacterShadowOut {
    float4 position [[position]];
};

struct CharacterSkinned {
    float3 pos;
    float3 normal;
};

inline CharacterSkinned characterSkin(CharacterIn v, constant float4x4* joints, uint base) {
    CharacterSkinned r;
    int j0 = int(v.joints.x + 0.5);
    int j1 = int(v.joints.y + 0.5);
    int j2 = int(v.joints.z + 0.5);
    int j3 = int(v.joints.w + 0.5);
    float w0 = v.weights.x;
    float w1 = v.weights.y;
    float w2 = v.weights.z;
    float w3 = v.weights.w;
    float4x4 m0 = joints[base + uint(j0)];
    float4x4 m1 = joints[base + uint(j1)];
    float4x4 m2 = joints[base + uint(j2)];
    float4x4 m3 = joints[base + uint(j3)];
    float4 p = (m0 * v.pos) * w0 + (m1 * v.pos) * w1 + (m2 * v.pos) * w2 + (m3 * v.pos) * w3;
    float3 n = (m0 * float4(v.normal.xyz, 0.0)).xyz * w0
             + (m1 * float4(v.normal.xyz, 0.0)).xyz * w1
             + (m2 * float4(v.normal.xyz, 0.0)).xyz * w2
             + (m3 * float4(v.normal.xyz, 0.0)).xyz * w3;
    r.pos = p.xyz;
    r.normal = n;
    return r;
}

vertex CharacterVOut characterVertex(uint vid [[vertex_id]],
                                     uint iid [[instance_id]],
                                     constant CharacterIn* verts [[buffer(0)]],
                                     constant CitySceneUniforms& u [[buffer(1)]],
                                     constant float4x4* joints [[buffer(2)]],
                                     constant CharacterInstance* insts [[buffer(3)]]) {
    CharacterIn v = verts[vid];
    CharacterInstance inst = insts[iid];
    uint base = uint(inst.jointInfo.x + 0.5);
    CharacterSkinned sk = characterSkin(v, joints, base);
    float4 world = inst.model * float4(sk.pos, 1.0);
    CharacterVOut o;
    o.position = u.viewProj * world;
    o.worldPos = world.xyz;
    float3 nn = (inst.model * float4(sk.normal, 0.0)).xyz;
    float len = length(nn);
    o.normal = len > 0.00001 ? nn / len : float3(0.0, 1.0, 0.0);
    o.uv = v.uvMat.xy;
    // Material category stored in uvMat.z: 0 skin/eyes/lips, 1 hair,
    // 2 cloth/boots/belt/car body, 3 untinted glass/light/tire/trim.
    float3 tc = v.uvMat.z < 0.5 ? inst.skinTint.rgb
              : (v.uvMat.z < 1.5 ? inst.hairTint.rgb
              : (v.uvMat.z < 2.5 ? inst.clothTint.rgb : float3(1.0, 1.0, 1.0)));
    o.tint = float4(tc, 1.0);
    return o;
}

vertex CharacterShadowOut characterShadowVertex(uint vid [[vertex_id]],
                                                uint iid [[instance_id]],
                                                constant CharacterIn* verts [[buffer(0)]],
                                                constant CitySceneUniforms& u [[buffer(1)]],
                                                constant float4x4* joints [[buffer(2)]],
                                                constant CharacterInstance* insts [[buffer(3)]]) {
    CharacterIn v = verts[vid];
    CharacterInstance inst = insts[iid];
    uint base = uint(inst.jointInfo.x + 0.5);
    CharacterSkinned sk = characterSkin(v, joints, base);
    float4 world = inst.model * float4(sk.pos, 1.0);
    CharacterShadowOut o;
    o.position = u.shadowVP * world;
    return o;
}

fragment float4 characterFragment(CharacterVOut in [[stage_in]],
                                  constant CitySceneUniforms& u [[buffer(0)]],
                                  depth2d<float> shadowTex [[texture(0)]],
                                  sampler shadowSamp [[sampler(0)]],
                                  texture2d<float> tex [[texture(1)]],
                                  sampler texSamp [[sampler(1)]]) {
    float4 sampled = tex.sample(texSamp, in.uv) * in.tint;
    float3 base = max(sampled.rgb, float3(0.0));
    float3 n = in.normal;
    float nl = length(n);
    if (nl < 0.0001) { n = float3(0.0, 1.0, 0.0); } else { n = n / nl; }
    float3 L = normalize(u.sunDir.xyz);
    float sunStrength = clamp(u.sunDir.w, 0.0, 2.0);
    float ndl = max(dot(n, L), 0.0);
    float wet = u.lightParams.z;
    float snow = u.lightParams.w;
    if (n.y > 0.3) {
        float up = smoothstep(0.25, 0.95, n.y);
        base = mix(base, base * 0.72, wet * 0.45 * up);
        base = mix(base, float3(0.82, 0.87, 0.94), snow * 0.55 * up);
    }
    float shadow = 1.0;
    if (u.shadowParams.x > 0.5 && ndl > 0.0) {
        float4 sp = u.shadowVP * float4(in.worldPos, 1.0);
        float3 ndc = sp.xyz / sp.w;
        float2 uv = ndc.xy * float2(0.5, -0.5) + 0.5;
        if (ndc.z > 0.0 && ndc.z < 1.0 && uv.x > 0.0 && uv.x < 1.0 && uv.y > 0.0 && uv.y < 1.0) {
            float ref = ndc.z - u.shadowParams.z;
            float texel = u.shadowParams.y;
            float sum = 0.0;
            for (int dy = -1; dy <= 1; ++dy) {
                for (int dx = -1; dx <= 1; ++dx) {
                    float2 off = float2(float(dx), float(dy)) * texel;
                    sum += shadowTex.sample_compare(shadowSamp, uv + off, ref, level(0.0));
                }
            }
            shadow = sum / 9.0;
        }
    }
    float hemi = n.y * 0.5 + 0.5;
    float3 amb = mix(u.groundAmbient.rgb, u.ambient.rgb, hemi) * (0.78 + 0.22 * hemi);
    float3 lit = base * (amb + u.sunColor.rgb * (ndl * sunStrength * shadow));
    // Soft fill and a faint sky rim so faces and clothes read clearly in shade.
    lit += base * 0.03;
    float3 V = normalize(u.camPos.xyz - in.worldPos);
    float rim = pow(1.0 - max(dot(n, V), 0.0), 3.0) * 0.08 * sunStrength;
    lit += base * float3(0.65, 0.78, 0.95) * rim;
    return float4(cityFogTone(lit, in.worldPos, u.camPos.xyz, u, 1.0), 1.0);
}

struct CitySkyOut {
    float4 position [[position]];
    float2 uv;
};

vertex CitySkyOut citySkyVertex(uint vid [[vertex_id]]) {
    float2 p[3] = { float2(-1.0, -1.0), float2(3.0, -1.0), float2(-1.0, 3.0) };
    CitySkyOut o;
    o.position = float4(p[vid], 1.0, 1.0);
    o.uv = p[vid] * 0.5 + 0.5;
    return o;
}

fragment float4 citySkyFragment(CitySkyOut in [[stage_in]],
                                constant CitySceneUniforms& u [[buffer(0)]]) {
    // Recover the elevation angle of this pixel's view ray from the camera pitch
    // (skyHorizon.w) and the fixed 48-degree vertical field of view, so the sky
    // colour at the true horizon equals the fog colour used for the far landscape.
    float pitch = u.skyHorizon.w;
    float tanHalfFov = 0.4452;
    float elev = -pitch + atan((in.uv.y * 2.0 - 1.0) * tanHalfFov);
    float g = clamp(elev / 0.62, 0.0, 1.0);
    float3 c = mix(u.skyHorizon.rgb, u.skyTop.rgb, smoothstep(0.0, 1.0, g));
    float aspect = max(u.params.y, 0.2);
    float2 p = in.uv * 2.0 - 1.0;
    float2 d2 = (p - u.params2.xy) * float2(aspect, 1.0);
    float d = length(d2);
    float vis = clamp(u.params2.z, 0.0, 1.0);
    float glow = (exp(-d * 2.6) * 0.50 + exp(-d * 15.0) * 1.4) * vis;
    c += u.sunColor.rgb * glow;
    float disc = smoothstep(0.032, 0.024, d) * vis;
    c = mix(c, float3(1.0, 0.97, 0.90) * (0.78 + 0.30 * clamp(u.sunDir.w, 0.0, 1.0)), disc);
    float starsV = clamp(u.params2.w, 0.0, 1.0);
    if (starsV > 0.01 && elev > 0.0) {
        float2 gs = floor(in.uv * float2(aspect * 150.0, 150.0));
        float h = fract(sin(dot(gs, float2(12.9898, 78.233))) * 43758.5453);
        float tw = 0.55 + 0.45 * sin(u.params.x * 1.6 + h * 43.0);
        float star = smoothstep(0.9960, 1.0, h) * tw;
        c += float3(0.88, 0.93, 1.0) * star * starsV * smoothstep(0.0, 0.25, elev);
    }
    return float4(cityGrade(clamp(c, 0.0, 1.0)), 1.0);
}
"""
}

// MARK: - Small math helpers

@inline(__always) func cityFract(_ x: Float) -> Float { x - floorf(x) }

@inline(__always) func cityHash(_ a: Float, _ b: Float) -> Float {
    let v = sinf(a * 127.1 + b * 311.7) * 43758.5453
    return v - floorf(v)
}

@inline(__always) func cityHash2(_ a: Int, _ b: Float, _ c: Float) -> Float {
    let v = sinf(Float(a) * 12.9898 + b * 78.233 + c * 37.719) * 43758.5453
    return v - floorf(v)
}

@inline(__always) func cityRGB(_ r: Float, _ g: Float, _ b: Float) -> SIMD3<Float> {
    SIMD3<Float>(r, g, b)
}

@inline(__always) func cityShade(_ c: SIMD3<Float>, _ f: Float) -> SIMD3<Float> {
    SIMD3<Float>(c.x * f, c.y * f, c.z * f)
}

@inline(__always) func cityMix(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ t: Float) -> SIMD3<Float> {
    a + (b - a) * clampf(t, 0, 1)
}

@inline(__always) func cityRotY(_ p: SIMD3<Float>, _ yaw: Float) -> SIMD3<Float> {
    let c = cosf(yaw), s = sinf(yaw)
    return SIMD3<Float>(p.x * c + p.z * s, p.y, -p.x * s + p.z * c)
}

@inline(__always) func cityRotX(_ p: SIMD3<Float>, _ a: Float) -> SIMD3<Float> {
    let c = cosf(a), s = sinf(a)
    return SIMD3<Float>(p.x, p.y * c - p.z * s, p.y * s + p.z * c)
}

@inline(__always) func cityRotZ(_ p: SIMD3<Float>, _ a: Float) -> SIMD3<Float> {
    let c = cosf(a), s = sinf(a)
    return SIMD3<Float>(p.x * c - p.y * s, p.x * s + p.y * c, p.z)
}

// MARK: - Mesh builder primitives (all geometry baked in world space)

struct CityMeshBuilder {
    var vertices: [CitySceneVertex] = []

    init(capacity: Int = 0) { if capacity > 0 { vertices.reserveCapacity(capacity) } }

    @inline(__always) mutating func v(_ p: SIMD3<Float>, _ n: SIMD3<Float>, _ c: SIMD4<Float>) {
        vertices.append(CitySceneVertex(pos: SIMD4<Float>(p.x, p.y, p.z, 1),
                                        normal: SIMD4<Float>(n.x, n.y, n.z, 0),
                                        color: c))
    }

    @inline(__always) static func col(_ c: SIMD3<Float>, _ emissive: Float = 0) -> SIMD4<Float> {
        SIMD4<Float>(c.x, c.y, c.z, emissive)
    }

    @inline(__always) static func orientedNormal(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>, hint: SIMD3<Float>) -> SIMD3<Float> {
        var n = simd_cross(b - a, c - a)
        let l = simd_length(n)
        if l < 0.000001 { return hint }
        n /= l
        return simd_dot(n, hint) < 0 ? -n : n
    }

    @inline(__always) mutating func tri(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>, _ n: SIMD3<Float>, _ col: SIMD4<Float>) {
        v(a, n, col); v(b, n, col); v(c, n, col)
    }

    @inline(__always) mutating func quad(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>, _ d: SIMD3<Float>, _ n: SIMD3<Float>, _ col: SIMD4<Float>) {
        v(a, n, col); v(b, n, col); v(c, n, col)
        v(a, n, col); v(c, n, col); v(d, n, col)
    }

    @inline(__always) mutating func smoothQuad(_ a: SIMD3<Float>, _ na: SIMD3<Float>, _ b: SIMD3<Float>, _ nb: SIMD3<Float>,
                                                _ c: SIMD3<Float>, _ nc: SIMD3<Float>, _ d: SIMD3<Float>, _ nd: SIMD3<Float>, _ col: SIMD4<Float>) {
        v(a, na, col); v(b, nb, col); v(c, nc, col)
        v(a, na, col); v(c, nc, col); v(d, nd, col)
    }

    /// Axis-aligned box with world-space centre (cx, cz) spanning y0…y1.
    mutating func box(cx: Float, cz: Float, y0: Float, y1: Float, w: Float, d: Float, side: SIMD3<Float>, top: SIMD3<Float>? = nil, bottom: Bool = false, emissive: Float = 0) {
        guard y1 > y0, w > 0, d > 0 else { return }
        let hw = w * 0.5, hd = d * 0.5
        let x0 = cx - hw, x1 = cx + hw, z0 = cz - hd, z1 = cz + hd
        let sc = SIMD4<Float>(side.x, side.y, side.z, emissive)
        let tp = top ?? side
        let tc = SIMD4<Float>(tp.x, tp.y, tp.z, emissive)
        let p000 = SIMD3<Float>(x0, y0, z0), p100 = SIMD3<Float>(x1, y0, z0), p110 = SIMD3<Float>(x1, y1, z0), p010 = SIMD3<Float>(x0, y1, z0)
        let p001 = SIMD3<Float>(x0, y0, z1), p101 = SIMD3<Float>(x1, y0, z1), p111 = SIMD3<Float>(x1, y1, z1), p011 = SIMD3<Float>(x0, y1, z1)
        quad(p001, p101, p111, p011, SIMD3<Float>(0, 0, 1), sc)
        quad(p100, p000, p010, p110, SIMD3<Float>(0, 0, -1), sc)
        quad(p101, p100, p110, p111, SIMD3<Float>(1, 0, 0), sc)
        quad(p000, p001, p011, p010, SIMD3<Float>(-1, 0, 0), sc)
        quad(p011, p111, p110, p010, SIMD3<Float>(0, 1, 0), tc)
        if bottom { quad(p000, p100, p101, p001, SIMD3<Float>(0, -1, 0), sc) }
    }

    /// Vertical tapered box (frustum): wider at the bottom, narrower on top.
    mutating func frustum(cx: Float, cz: Float, y0: Float, y1: Float, bottomW: Float, bottomD: Float, topW: Float, topD: Float, side: SIMD3<Float>, top: SIMD3<Float>? = nil, capTop: Bool = true, emissive: Float = 0) {
        guard y1 > y0 else { return }
        let bw = bottomW * 0.5, bd = bottomD * 0.5, tw = topW * 0.5, td = topD * 0.5
        let b0 = SIMD3<Float>(cx - bw, y0, cz - bd), b1 = SIMD3<Float>(cx + bw, y0, cz - bd)
        let b2 = SIMD3<Float>(cx + bw, y0, cz + bd), b3 = SIMD3<Float>(cx - bw, y0, cz + bd)
        let t0 = SIMD3<Float>(cx - tw, y1, cz - td), t1 = SIMD3<Float>(cx + tw, y1, cz - td)
        let t2 = SIMD3<Float>(cx + tw, y1, cz + td), t3 = SIMD3<Float>(cx - tw, y1, cz + td)
        let sc = SIMD4<Float>(side.x, side.y, side.z, emissive)
        let tp = top ?? side
        let tc = SIMD4<Float>(tp.x, tp.y, tp.z, emissive)
        quad(b3, b2, t2, t3, CityMeshBuilder.orientedNormal(b3, b2, t2, hint: SIMD3<Float>(0, 0.3, 1)), sc)
        quad(b1, b0, t0, t1, CityMeshBuilder.orientedNormal(b1, b0, t0, hint: SIMD3<Float>(0, 0.3, -1)), sc)
        quad(b2, b1, t1, t2, CityMeshBuilder.orientedNormal(b2, b1, t1, hint: SIMD3<Float>(1, 0.3, 0)), sc)
        quad(b0, b3, t3, t0, CityMeshBuilder.orientedNormal(b0, b3, t3, hint: SIMD3<Float>(-1, 0.3, 0)), sc)
        if capTop { quad(t3, t2, t1, t0, SIMD3<Float>(0, 1, 0), tc) }
    }

    /// Pitched (gable) roof over a w × d footprint.
    mutating func gable(cx: Float, cz: Float, baseY: Float, w: Float, d: Float, h: Float, ridgeAlongX: Bool, roof: SIMD3<Float>, gableColor: SIMD3<Float>? = nil, emissive: Float = 0) {
        let rc = SIMD4<Float>(roof.x, roof.y, roof.z, emissive)
        let gc = SIMD4<Float>((gableColor ?? roof).x, (gableColor ?? roof).y, (gableColor ?? roof).z, emissive)
        let ry = baseY + h
        let x0 = cx - w * 0.5, x1 = cx + w * 0.5, z0 = cz - d * 0.5, z1 = cz + d * 0.5
        if ridgeAlongX {
            let a = SIMD3<Float>(x0, baseY, z1), b = SIMD3<Float>(x1, baseY, z1)
            let r0 = SIMD3<Float>(x0, ry, cz), r1 = SIMD3<Float>(x1, ry, cz)
            quad(a, b, r1, r0, CityMeshBuilder.orientedNormal(a, b, r1, hint: SIMD3<Float>(0, 0.4, 1)), rc)
            let c0 = SIMD3<Float>(x1, baseY, z0), d0 = SIMD3<Float>(x0, baseY, z0)
            quad(c0, d0, r0, r1, CityMeshBuilder.orientedNormal(c0, d0, r0, hint: SIMD3<Float>(0, 0.4, -1)), rc)
            tri(d0, a, r0, SIMD3<Float>(-1, 0, 0), gc)
            tri(b, c0, r1, SIMD3<Float>(1, 0, 0), gc)
        } else {
            let a = SIMD3<Float>(x1, baseY, z1), b = SIMD3<Float>(x1, baseY, z0)
            let r0 = SIMD3<Float>(cx, ry, z1), r1 = SIMD3<Float>(cx, ry, z0)
            quad(a, b, r1, r0, CityMeshBuilder.orientedNormal(a, b, r1, hint: SIMD3<Float>(1, 0.4, 0)), rc)
            let c0 = SIMD3<Float>(x0, baseY, z0), d0 = SIMD3<Float>(x0, baseY, z1)
            quad(c0, d0, r0, r1, CityMeshBuilder.orientedNormal(c0, d0, r0, hint: SIMD3<Float>(-1, 0.4, 0)), rc)
            tri(d0, a, r0, SIMD3<Float>(0, 0, 1), gc)
            tri(b, c0, r1, SIMD3<Float>(0, 0, -1), gc)
        }
    }

    /// Hip roof / pyramid.
    mutating func pyramid(cx: Float, cz: Float, baseY: Float, w: Float, d: Float, h: Float, roof: SIMD3<Float>, emissive: Float = 0) {
        let x0 = cx - w * 0.5, x1 = cx + w * 0.5, z0 = cz - d * 0.5, z1 = cz + d * 0.5
        let apex = SIMD3<Float>(cx, baseY + h, cz)
        let c = SIMD4<Float>(roof.x, roof.y, roof.z, emissive)
        let a = SIMD3<Float>(x0, baseY, z1), b = SIMD3<Float>(x1, baseY, z1)
        tri(a, b, apex, CityMeshBuilder.orientedNormal(a, b, apex, hint: SIMD3<Float>(0, 0.4, 1)), c)
        let cc = SIMD3<Float>(x1, baseY, z0), dd = SIMD3<Float>(x0, baseY, z0)
        tri(cc, dd, apex, CityMeshBuilder.orientedNormal(cc, dd, apex, hint: SIMD3<Float>(0, 0.4, -1)), c)
        tri(b, cc, apex, CityMeshBuilder.orientedNormal(b, cc, apex, hint: SIMD3<Float>(1, 0.4, 0)), c)
        tri(dd, a, apex, CityMeshBuilder.orientedNormal(dd, a, apex, hint: SIMD3<Float>(-1, 0.4, 0)), c)
    }

    /// Vertical cylinder or cone (rTop = 0 gives a cone).
    mutating func cylinder(cx: Float, cz: Float, y0: Float, y1: Float, rBottom: Float, rTop: Float, segments: Int = 12, side: SIMD3<Float>, top: SIMD3<Float>? = nil, bottomCap: Bool = false, capTop: Bool = true, emissive: Float = 0) {
        guard y1 > y0, rBottom > 0 else { return }
        let seg = max(3, segments)
        let sc = SIMD4<Float>(side.x, side.y, side.z, emissive)
        let tp = top ?? side
        let tc = SIMD4<Float>(tp.x, tp.y, tp.z, emissive)
        let h = y1 - y0
        let slope = (rBottom - rTop) / max(h, 0.0001)
        for i in 0..<seg {
            let a0 = Float(i) / Float(seg) * Float.pi * 2
            let a1 = Float(i + 1) / Float(seg) * Float.pi * 2
            let c0 = cosf(a0), s0 = sinf(a0), c1 = cosf(a1), s1 = sinf(a1)
            let b0 = SIMD3<Float>(cx + c0 * rBottom, y0, cz + s0 * rBottom)
            let b1 = SIMD3<Float>(cx + c1 * rBottom, y0, cz + s1 * rBottom)
            let t0 = SIMD3<Float>(cx + c0 * rTop, y1, cz + s0 * rTop)
            let t1 = SIMD3<Float>(cx + c1 * rTop, y1, cz + s1 * rTop)
            let n0 = simd_normalize(SIMD3<Float>(c0, slope, s0))
            let n1 = simd_normalize(SIMD3<Float>(c1, slope, s1))
            smoothQuad(b0, n0, b1, n1, t1, n1, t0, n0, sc)
            if capTop && rTop > 0.0001 {
                tri(SIMD3<Float>(cx, y1, cz), t0, t1, SIMD3<Float>(0, 1, 0), tc)
            }
            if bottomCap {
                tri(SIMD3<Float>(cx, y0, cz), b1, b0, SIMD3<Float>(0, -1, 0), sc)
            }
        }
    }

    /// Arbitrary-direction tapered cylinder between two world-space points.
    /// Used for leaning tree trunks, branches and drooping palm fronds.
    mutating func taperedSegment(_ a: SIMD3<Float>, _ b: SIMD3<Float>, rA: Float, rB: Float, segments: Int = 6, side: SIMD3<Float>, capEnds: Bool = false, emissive: Float = 0) {
        let d = b - a
        let len = simd_length(d)
        guard len > 0.0001, rA > 0 || rB > 0 else { return }
        let dir = d / len
        let upRef = abs(dir.y) < 0.92 ? SIMD3<Float>(0, 1, 0) : SIMD3<Float>(1, 0, 0)
        let u = simd_normalize(simd_cross(dir, upRef))
        let v = simd_cross(dir, u)
        let seg = max(3, segments)
        let col = SIMD4<Float>(side.x, side.y, side.z, emissive)
        let slope = (rA - rB) / max(len, 0.0001)
        for i in 0..<seg {
            let a0 = Float(i) / Float(seg) * Float.pi * 2
            let a1 = Float(i + 1) / Float(seg) * Float.pi * 2
            let n0 = u * cosf(a0) + v * sinf(a0)
            let n1 = u * cosf(a1) + v * sinf(a1)
            let b0 = a + n0 * rA, b1 = a + n1 * rA
            let t0 = b + n0 * rB, t1 = b + n1 * rB
            let pn0 = simd_normalize(n0 + dir * slope)
            let pn1 = simd_normalize(n1 + dir * slope)
            smoothQuad(b0, pn0, b1, pn1, t1, pn1, t0, pn0, col)
            if capEnds && rB > 0.0001 { tri(b, t0, t1, dir, col) }
            if capEnds && rA > 0.0001 { tri(a, b1, b0, -dir, col) }
        }
    }

    /// Ellipsoid (smooth-shaded), used for heads, hair, foliage, domes, globes.
    mutating func sphere(cx: Float, cy: Float, cz: Float, rx: Float, ry: Float, rz: Float, segments: Int = 8, rings: Int = 5, color: SIMD3<Float>, emissive: Float = 0) {
        let seg = max(4, segments), rg = max(2, rings)
        guard rx > 0, ry > 0, rz > 0 else { return }
        let col = SIMD4<Float>(color.x, color.y, color.z, emissive)
        for j in 0..<rg {
            let lat0 = -Float.pi * 0.5 + Float(j) / Float(rg) * Float.pi
            let lat1 = -Float.pi * 0.5 + Float(j + 1) / Float(rg) * Float.pi
            let y0 = cy + sinf(lat0) * ry, y1 = cy + sinf(lat1) * ry
            let r0 = cosf(lat0), r1 = cosf(lat1)
            for i in 0..<seg {
                let a0 = Float(i) / Float(seg) * Float.pi * 2
                let a1 = Float(i + 1) / Float(seg) * Float.pi * 2
                let p00 = SIMD3<Float>(cx + rx * r0 * cosf(a0), y0, cz + rz * r0 * sinf(a0))
                let p10 = SIMD3<Float>(cx + rx * r0 * cosf(a1), y0, cz + rz * r0 * sinf(a1))
                let p01 = SIMD3<Float>(cx + rx * r1 * cosf(a0), y1, cz + rz * r1 * sinf(a0))
                let p11 = SIMD3<Float>(cx + rx * r1 * cosf(a1), y1, cz + rz * r1 * sinf(a1))
                let n00 = simd_normalize(SIMD3<Float>((p00.x - cx) / (rx * rx), (p00.y - cy) / (ry * ry), (p00.z - cz) / (rz * rz)))
                let n10 = simd_normalize(SIMD3<Float>((p10.x - cx) / (rx * rx), (p10.y - cy) / (ry * ry), (p10.z - cz) / (rz * rz)))
                let n01 = simd_normalize(SIMD3<Float>((p01.x - cx) / (rx * rx), (p01.y - cy) / (ry * ry), (p01.z - cz) / (rz * rz)))
                let n11 = simd_normalize(SIMD3<Float>((p11.x - cx) / (rx * rx), (p11.y - cy) / (ry * ry), (p11.z - cz) / (rz * rz)))
                smoothQuad(p00, n00, p10, n10, p11, n11, p01, n01, col)
            }
        }
    }

    /// Flat horizontal disc / ellipse facing up.
    mutating func disc(cx: Float, cz: Float, y: Float, rx: Float, rz: Float, segments: Int = 16, color: SIMD3<Float>, emissive: Float = 0) {
        let seg = max(3, segments)
        let col = SIMD4<Float>(color.x, color.y, color.z, emissive)
        let n = SIMD3<Float>(0, 1, 0)
        let center = SIMD3<Float>(cx, y, cz)
        for i in 0..<seg {
            let a0 = Float(i) / Float(seg) * Float.pi * 2
            let a1 = Float(i + 1) / Float(seg) * Float.pi * 2
            let p0 = SIMD3<Float>(cx + cosf(a0) * rx, y, cz + sinf(a0) * rz)
            let p1 = SIMD3<Float>(cx + cosf(a1) * rx, y, cz + sinf(a1) * rz)
            tri(center, p0, p1, n, col)
        }
    }
}

// MARK: - Local coordinate frame (character / vehicle parts)

/// Maps local part space to world space: local units are scaled by `scale`
/// and yawed about Y around `origin`.
struct CityPartFrame {
    var origin: SIMD3<Float>
    var yaw: Float
    var scale: Float

    @inline(__always) func world(_ p: SIMD3<Float>) -> SIMD3<Float> {
        let s = cityRotY(p, yaw) * scale
        return SIMD3<Float>(origin.x + s.x, origin.y + s.y, origin.z + s.z)
    }

    @inline(__always) func dir(_ d: SIMD3<Float>) -> SIMD3<Float> {
        cityRotY(d, yaw)
    }
}

/// Box in local frame space. Rotations (rotX/rotZ/rotY) happen about the local
/// origin before mapping through the frame — used for swinging limbs and wheels.
func cityAddBox(_ mb: inout CityMeshBuilder, frame: CityPartFrame, center: SIMD3<Float>, size: SIMD3<Float>, rotX: Float = 0, rotZ: Float = 0, rotY: Float = 0, color: SIMD3<Float>, top: SIMD3<Float>? = nil, emissive: Float = 0) {
    let hx = size.x * 0.5, hy = size.y * 0.5, hz = size.z * 0.5
    func pt(_ x: Float, _ y: Float, _ z: Float) -> SIMD3<Float> {
        var p = SIMD3<Float>(center.x + x, center.y + y, center.z + z)
        if rotX != 0 { p = cityRotX(p, rotX) }
        if rotZ != 0 { p = cityRotZ(p, rotZ) }
        if rotY != 0 { p = cityRotY(p, rotY) }
        return frame.world(p)
    }
    func nd(_ x: Float, _ y: Float, _ z: Float) -> SIMD3<Float> {
        var v = SIMD3<Float>(x, y, z)
        if rotX != 0 { v = cityRotX(v, rotX) }
        if rotZ != 0 { v = cityRotZ(v, rotZ) }
        if rotY != 0 { v = cityRotY(v, rotY) }
        return frame.dir(v)
    }
    let sc = SIMD4<Float>(color.x, color.y, color.z, emissive)
    let tp = top ?? color
    let tc = SIMD4<Float>(tp.x, tp.y, tp.z, emissive)
    mb.quad(pt(-hx, -hy, hz), pt(hx, -hy, hz), pt(hx, hy, hz), pt(-hx, hy, hz), nd(0, 0, 1), sc)
    mb.quad(pt(hx, -hy, -hz), pt(-hx, -hy, -hz), pt(-hx, hy, -hz), pt(hx, hy, -hz), nd(0, 0, -1), sc)
    mb.quad(pt(hx, -hy, hz), pt(hx, -hy, -hz), pt(hx, hy, -hz), pt(hx, hy, hz), nd(1, 0, 0), sc)
    mb.quad(pt(-hx, -hy, -hz), pt(-hx, -hy, hz), pt(-hx, hy, hz), pt(-hx, hy, -hz), nd(-1, 0, 0), sc)
    mb.quad(pt(-hx, hy, hz), pt(hx, hy, hz), pt(hx, hy, -hz), pt(-hx, hy, -hz), nd(0, 1, 0), tc)
    mb.quad(pt(-hx, -hy, -hz), pt(hx, -hy, -hz), pt(hx, -hy, hz), pt(-hx, -hy, hz), nd(0, -1, 0), sc)
}

/// Vertical tapered box in local frame (character torso).
func cityAddTapered(_ mb: inout CityMeshBuilder, frame: CityPartFrame, cx: Float = 0, cz: Float = 0, y0: Float, y1: Float, bottomW: Float, bottomD: Float, topW: Float, topD: Float, color: SIMD3<Float>, emissive: Float = 0) {
    guard y1 > y0 else { return }
    let bw = bottomW * 0.5, bd = bottomD * 0.5, tw = topW * 0.5, td = topD * 0.5
    let b0 = frame.world(SIMD3<Float>(cx - bw, y0, cz - bd)), b1 = frame.world(SIMD3<Float>(cx + bw, y0, cz - bd))
    let b2 = frame.world(SIMD3<Float>(cx + bw, y0, cz + bd)), b3 = frame.world(SIMD3<Float>(cx - bw, y0, cz + bd))
    let t0 = frame.world(SIMD3<Float>(cx - tw, y1, cz - td)), t1 = frame.world(SIMD3<Float>(cx + tw, y1, cz - td))
    let t2 = frame.world(SIMD3<Float>(cx + tw, y1, cz + td)), t3 = frame.world(SIMD3<Float>(cx - tw, y1, cz + td))
    let sc = SIMD4<Float>(color.x, color.y, color.z, emissive)
    mb.quad(b3, b2, t2, t3, frame.dir(SIMD3<Float>(0, 0.25, 1)), sc)
    mb.quad(b1, b0, t0, t1, frame.dir(SIMD3<Float>(0, 0.25, -1)), sc)
    mb.quad(b2, b1, t1, t2, frame.dir(SIMD3<Float>(1, 0.25, 0)), sc)
    mb.quad(b0, b3, t3, t0, frame.dir(SIMD3<Float>(-1, 0.25, 0)), sc)
    mb.quad(t3, t2, t1, t0, frame.dir(SIMD3<Float>(0, 1, 0)), sc)
}

/// Gable roof in local frame space.
func cityAddGable(_ mb: inout CityMeshBuilder, frame: CityPartFrame, cx: Float = 0, cz: Float = 0, baseY: Float, w: Float, d: Float, h: Float, ridgeAlongX: Bool, roof: SIMD3<Float>, gableColor: SIMD3<Float>? = nil, emissive: Float = 0) {
    let rc = SIMD4<Float>(roof.x, roof.y, roof.z, emissive)
    let gp = gableColor ?? roof
    let gc = SIMD4<Float>(gp.x, gp.y, gp.z, emissive)
    let ry = baseY + h
    let x0 = cx - w * 0.5, x1 = cx + w * 0.5, z0 = cz - d * 0.5, z1 = cz + d * 0.5
    if ridgeAlongX {
        let a = frame.world(SIMD3<Float>(x0, baseY, z1)), b = frame.world(SIMD3<Float>(x1, baseY, z1))
        let r0 = frame.world(SIMD3<Float>(x0, ry, cz)), r1 = frame.world(SIMD3<Float>(x1, ry, cz))
        mb.quad(a, b, r1, r0, frame.dir(SIMD3<Float>(0, 0.4, 1)), rc)
        let c0 = frame.world(SIMD3<Float>(x1, baseY, z0)), d0 = frame.world(SIMD3<Float>(x0, baseY, z0))
        mb.quad(c0, d0, r0, r1, frame.dir(SIMD3<Float>(0, 0.4, -1)), rc)
        mb.tri(d0, a, r0, frame.dir(SIMD3<Float>(-1, 0, 0)), gc)
        mb.tri(b, c0, r1, frame.dir(SIMD3<Float>(1, 0, 0)), gc)
    } else {
        let a = frame.world(SIMD3<Float>(x1, baseY, z1)), b = frame.world(SIMD3<Float>(x1, baseY, z0))
        let r0 = frame.world(SIMD3<Float>(cx, ry, z1)), r1 = frame.world(SIMD3<Float>(cx, ry, z0))
        mb.quad(a, b, r1, r0, frame.dir(SIMD3<Float>(1, 0.4, 0)), rc)
        let c0 = frame.world(SIMD3<Float>(x0, baseY, z0)), d0 = frame.world(SIMD3<Float>(x0, baseY, z1))
        mb.quad(c0, d0, r0, r1, frame.dir(SIMD3<Float>(-1, 0.4, 0)), rc)
        mb.tri(d0, a, r0, frame.dir(SIMD3<Float>(0, 0, 1)), gc)
        mb.tri(b, c0, r1, frame.dir(SIMD3<Float>(0, 0, -1)), gc)
    }
}

/// Cylinder / cone in local frame space; `axis` 0 = X, 1 = Y (vertical), 2 = Z.
func cityAddCylinder(_ mb: inout CityMeshBuilder, frame: CityPartFrame, center: SIMD3<Float>, radius: Float, radiusEnd: Float? = nil, length: Float, axis: Int = 1, segments: Int = 8, color: SIMD3<Float>, capColor: SIMD3<Float>? = nil, caps: Bool = true, emissive: Float = 0) {
    let seg = max(3, segments)
    let rA = radius, rB = radiusEnd ?? radius
    let half = length * 0.5
    let sc = SIMD4<Float>(color.x, color.y, color.z, emissive)
    let cp = capColor ?? color
    let cc = SIMD4<Float>(cp.x, cp.y, cp.z, emissive)
    func local(_ u: Float, _ v: Float, _ w: Float) -> SIMD3<Float> {
        switch axis {
        case 0: return SIMD3<Float>(w, u, v)
        case 2: return SIMD3<Float>(u, v, w)
        default: return SIMD3<Float>(u, w, v)
        }
    }
    // u, v are the two radial coordinates; w is along the axis.
    struct Ring { var pts: [SIMD3<Float>]; var nrm: [SIMD3<Float>] }
    var rings: [Ring] = []
    for end in 0..<2 {
        let w = end == 0 ? -half : half
        let r = end == 0 ? rA : rB
        let slope = (rA - rB) / max(length, 0.0001)
        var pts: [SIMD3<Float>] = []
        var nrm: [SIMD3<Float>] = []
        for i in 0..<seg {
            let a = Float(i) / Float(seg) * Float.pi * 2
            let ca = cosf(a), sa = sinf(a)
            pts.append(local(ca * r, sa * r, w))
            // normal: radial direction plus slope along the axis
            var n = local(ca, sa, 0)
            n += axisVector(axis) * slope
            nrm.append(simd_normalize(frame.dir(n)))
        }
        rings.append(Ring(pts: pts, nrm: nrm))
    }
    for i in 0..<seg {
        let j = (i + 1) % seg
        let a = frame.world(center + rings[0].pts[i]), b = frame.world(center + rings[0].pts[j])
        let c = frame.world(center + rings[1].pts[j]), d = frame.world(center + rings[1].pts[i])
        let nb = frame.world(center + rings[1].pts[i])
        _ = nb
        mb.smoothQuad(a, rings[0].nrm[i], b, rings[0].nrm[j], c, rings[1].nrm[j], d, rings[1].nrm[i], sc)
        if caps && rB > 0.0001 {
            let c1 = frame.world(center + local(0, 0, half))
            let t0 = frame.world(center + rings[1].pts[i]), t1 = frame.world(center + rings[1].pts[j])
            mb.tri(c1, t0, t1, frame.dir(axisVector(axis)), cc)
        }
        if caps && rA > 0.0001 {
            let c0 = frame.world(center + local(0, 0, -half))
            let b0 = frame.world(center + rings[0].pts[i]), b1 = frame.world(center + rings[0].pts[j])
            mb.tri(c0, b1, b0, frame.dir(-axisVector(axis)), cc)
        }
    }
}

@inline(__always) func axisVector(_ axis: Int) -> SIMD3<Float> {
    switch axis {
    case 0: return SIMD3<Float>(1, 0, 0)
    case 2: return SIMD3<Float>(0, 0, 1)
    default: return SIMD3<Float>(0, 1, 0)
    }
}

// MARK: - Colours

enum CityPalette {
    static let sand = cityRGB(0.74, 0.64, 0.48)
    static let sandDark = cityRGB(0.58, 0.48, 0.35)
    static let clayRoof = cityRGB(0.54, 0.32, 0.21)
    static let terracotta = cityRGB(0.57, 0.30, 0.20)
    static let thatch = cityRGB(0.58, 0.47, 0.27)
    static let thatchDark = cityRGB(0.43, 0.33, 0.18)
    static let canvas = cityRGB(0.73, 0.68, 0.56)
    static let hide = cityRGB(0.52, 0.41, 0.30)
    static let mudWall = cityRGB(0.56, 0.45, 0.32)
    static let wood = cityRGB(0.38, 0.27, 0.17)
    static let woodDark = cityRGB(0.23, 0.16, 0.10)
    static let woodLight = cityRGB(0.51, 0.39, 0.26)
    static let stone = cityRGB(0.63, 0.61, 0.56)
    static let stoneDark = cityRGB(0.41, 0.40, 0.37)
    static let stoneLight = cityRGB(0.74, 0.72, 0.66)
    static let plasterCream = cityRGB(0.82, 0.77, 0.65)
    static let plasterOchre = cityRGB(0.77, 0.63, 0.42)
    static let plasterRose = cityRGB(0.74, 0.58, 0.49)
    static let plasterBlue = cityRGB(0.57, 0.63, 0.66)
    static let plasterWhite = cityRGB(0.84, 0.83, 0.78)
    static let plasterGreen = cityRGB(0.58, 0.66, 0.55)
    static let roofRed = cityRGB(0.51, 0.25, 0.18)
    static let roofBrown = cityRGB(0.33, 0.23, 0.16)
    static let roofSlate = cityRGB(0.22, 0.24, 0.27)
    static let roofBlue = cityRGB(0.21, 0.27, 0.35)
    static let copperGreen = cityRGB(0.31, 0.48, 0.42)
    static let brick = cityRGB(0.50, 0.27, 0.20)
    static let brickDark = cityRGB(0.36, 0.20, 0.15)
    static let concrete = cityRGB(0.58, 0.58, 0.56)
    static let concreteLight = cityRGB(0.74, 0.74, 0.71)
    static let concreteDark = cityRGB(0.35, 0.37, 0.40)
    static let beige = cityRGB(0.72, 0.67, 0.56)
    static let glassBlue = cityRGB(0.27, 0.44, 0.60)
    static let glassTeal = cityRGB(0.24, 0.50, 0.54)
    static let glassLight = cityRGB(0.54, 0.70, 0.80)
    static let glassDark = cityRGB(0.14, 0.21, 0.31)
    static let glassWarm = cityRGB(0.84, 0.68, 0.42)
    static let steel = cityRGB(0.53, 0.55, 0.58)
    static let steelDark = cityRGB(0.30, 0.32, 0.35)
    static let asphalt = cityRGB(0.14, 0.15, 0.17)
    static let asphaltLight = cityRGB(0.22, 0.23, 0.26)
    static let white = cityRGB(0.86, 0.86, 0.83)
    static let black = cityRGB(0.06, 0.06, 0.07)
    static let gold = cityRGB(0.80, 0.66, 0.34)
    static let neon = cityRGB(0.50, 0.92, 1.0)
    static let beacon = cityRGB(0.88, 0.28, 0.22)
    static let water = cityRGB(0.055, 0.17, 0.28)
    static let grass = cityRGB(0.18, 0.34, 0.17)
    static let leafDark = cityRGB(0.14, 0.32, 0.15)
    static let leafMid = cityRGB(0.22, 0.44, 0.20)
    static let leafLight = cityRGB(0.30, 0.52, 0.24)
    static let grassGround = cityRGB(0.25, 0.33, 0.19)
    static let sandBeach = cityRGB(0.73, 0.67, 0.52)
    static let awnings: [SIMD3<Float>] = [
        cityRGB(0.66, 0.28, 0.24), cityRGB(0.74, 0.58, 0.26), cityRGB(0.24, 0.48, 0.52),
        cityRGB(0.32, 0.55, 0.36), cityRGB(0.52, 0.38, 0.62), cityRGB(0.68, 0.44, 0.26)
    ]
    static let skinTones: [SIMD3<Float>] = [
        cityRGB(0.97, 0.81, 0.70), cityRGB(0.90, 0.71, 0.57), cityRGB(0.80, 0.61, 0.46),
        cityRGB(0.64, 0.47, 0.34), cityRGB(0.49, 0.35, 0.26), cityRGB(0.98, 0.85, 0.76)
    ]
    static let hairTones: [SIMD3<Float>] = [
        cityRGB(0.14, 0.10, 0.08), cityRGB(0.30, 0.19, 0.11), cityRGB(0.52, 0.36, 0.18),
        cityRGB(0.68, 0.50, 0.26), cityRGB(0.42, 0.42, 0.44), cityRGB(0.82, 0.80, 0.76),
        cityRGB(0.48, 0.20, 0.12)
    ]
    static let shirtTones: [SIMD3<Float>] = [
        cityRGB(0.80, 0.30, 0.28), cityRGB(0.28, 0.46, 0.72), cityRGB(0.86, 0.80, 0.68),
        cityRGB(0.34, 0.62, 0.42), cityRGB(0.90, 0.72, 0.30), cityRGB(0.58, 0.42, 0.72),
        cityRGB(0.26, 0.60, 0.64), cityRGB(0.84, 0.52, 0.28), cityRGB(0.72, 0.24, 0.36),
        cityRGB(0.44, 0.44, 0.48), cityRGB(0.94, 0.94, 0.90), cityRGB(0.30, 0.36, 0.30)
    ]
    static let pantsTones: [SIMD3<Float>] = [
        cityRGB(0.20, 0.24, 0.34), cityRGB(0.26, 0.26, 0.28), cityRGB(0.42, 0.34, 0.24),
        cityRGB(0.30, 0.40, 0.56), cityRGB(0.50, 0.46, 0.36), cityRGB(0.32, 0.22, 0.18)
    ]
    static let carTones: [SIMD3<Float>] = [
        cityRGB(0.76, 0.24, 0.22), cityRGB(0.26, 0.46, 0.78), cityRGB(0.86, 0.87, 0.88),
        cityRGB(0.20, 0.22, 0.26), cityRGB(0.88, 0.72, 0.24), cityRGB(0.26, 0.58, 0.44),
        cityRGB(0.62, 0.64, 0.68), cityRGB(0.52, 0.30, 0.62)
    ]

    /// Period clothing palette for the fourteen city eras: natural dyes and
    /// real historical cloth colours (hides, linen, woad, madder, wool, tweed,
    /// dark Victorian cloth, muted 20th-century fabrics, modern denim/technical
    /// textiles) instead of bright cartoon colours.
    struct EraClothing {
        let shirts: [SIMD3<Float>]
        let pants: [SIMD3<Float>]
        let accents: [SIMD3<Float>]
    }
    static let eraClothes: [EraClothing] = [
        // 0 Stone Age — hides, furs, ochre and earth
        EraClothing(shirts: [cityRGB(0.38, 0.29, 0.20), cityRGB(0.48, 0.37, 0.25), cityRGB(0.28, 0.21, 0.15), cityRGB(0.30, 0.34, 0.23), cityRGB(0.44, 0.43, 0.38)],
                    pants: [cityRGB(0.28, 0.21, 0.15), cityRGB(0.38, 0.29, 0.20), cityRGB(0.34, 0.27, 0.20)],
                    accents: [cityRGB(0.32, 0.23, 0.15), cityRGB(0.70, 0.65, 0.54), cityRGB(0.20, 0.18, 0.16)]),
        // 1 Bronze Age — linen wraps, ochre, terracotta and faded blue
        EraClothing(shirts: [cityRGB(0.72, 0.67, 0.55), cityRGB(0.78, 0.74, 0.64), cityRGB(0.62, 0.48, 0.24), cityRGB(0.54, 0.30, 0.20), cityRGB(0.40, 0.45, 0.50)],
                    pants: [cityRGB(0.72, 0.67, 0.55), cityRGB(0.40, 0.31, 0.22), cityRGB(0.28, 0.21, 0.15)],
                    accents: [cityRGB(0.55, 0.40, 0.20), cityRGB(0.48, 0.20, 0.16), cityRGB(0.78, 0.74, 0.64)]),
        // 2 Iron Age — wool tunics, woad blue, madder, moss and undyed cloth
        EraClothing(shirts: [cityRGB(0.64, 0.60, 0.50), cityRGB(0.24, 0.32, 0.42), cityRGB(0.48, 0.20, 0.16), cityRGB(0.30, 0.38, 0.22), cityRGB(0.40, 0.31, 0.22), cityRGB(0.20, 0.20, 0.21)],
                    pants: [cityRGB(0.40, 0.31, 0.22), cityRGB(0.28, 0.21, 0.15), cityRGB(0.45, 0.45, 0.44), cityRGB(0.34, 0.38, 0.26)],
                    accents: [cityRGB(0.32, 0.23, 0.15), cityRGB(0.55, 0.40, 0.20), cityRGB(0.48, 0.20, 0.16)]),
        // 3 Classical Age — cream/white linen, madder, ochre, olive and faded blue
        EraClothing(shirts: [cityRGB(0.78, 0.74, 0.64), cityRGB(0.82, 0.82, 0.78), cityRGB(0.62, 0.48, 0.24), cityRGB(0.48, 0.20, 0.16), cityRGB(0.40, 0.45, 0.50), cityRGB(0.36, 0.40, 0.26)],
                    pants: [cityRGB(0.78, 0.74, 0.64), cityRGB(0.40, 0.31, 0.22), cityRGB(0.48, 0.20, 0.16)],
                    accents: [cityRGB(0.70, 0.58, 0.30), cityRGB(0.48, 0.20, 0.16), cityRGB(0.78, 0.74, 0.64)]),
        // 4 Early Medieval — undyed wool, brown, moss, madder, ochre
        EraClothing(shirts: [cityRGB(0.64, 0.60, 0.50), cityRGB(0.40, 0.31, 0.22), cityRGB(0.30, 0.38, 0.22), cityRGB(0.48, 0.20, 0.16), cityRGB(0.62, 0.48, 0.24), cityRGB(0.20, 0.20, 0.21)],
                    pants: [cityRGB(0.40, 0.31, 0.22), cityRGB(0.34, 0.38, 0.26), cityRGB(0.20, 0.20, 0.21), cityRGB(0.28, 0.21, 0.15)],
                    accents: [cityRGB(0.32, 0.23, 0.15), cityRGB(0.55, 0.40, 0.20), cityRGB(0.62, 0.48, 0.24)]),
        // 5 High Medieval — richer wool dyes, burgundy, forest, navy, ochre
        EraClothing(shirts: [cityRGB(0.38, 0.16, 0.15), cityRGB(0.20, 0.30, 0.20), cityRGB(0.17, 0.22, 0.32), cityRGB(0.62, 0.48, 0.24), cityRGB(0.78, 0.74, 0.64), cityRGB(0.40, 0.31, 0.22)],
                    pants: [cityRGB(0.40, 0.31, 0.22), cityRGB(0.20, 0.20, 0.21), cityRGB(0.17, 0.22, 0.32), cityRGB(0.28, 0.21, 0.15)],
                    accents: [cityRGB(0.70, 0.58, 0.30), cityRGB(0.32, 0.23, 0.15), cityRGB(0.78, 0.74, 0.64)]),
        // 6 Renaissance — deep velvets and damasks: burgundy, forest, navy, black
        EraClothing(shirts: [cityRGB(0.38, 0.16, 0.15), cityRGB(0.20, 0.30, 0.20), cityRGB(0.17, 0.22, 0.32), cityRGB(0.62, 0.48, 0.24), cityRGB(0.11, 0.11, 0.12), cityRGB(0.78, 0.74, 0.64)],
                    pants: [cityRGB(0.20, 0.20, 0.21), cityRGB(0.40, 0.31, 0.22), cityRGB(0.17, 0.22, 0.32), cityRGB(0.78, 0.74, 0.64)],
                    accents: [cityRGB(0.70, 0.58, 0.30), cityRGB(0.78, 0.74, 0.64), cityRGB(0.38, 0.16, 0.15)]),
        // 7 Age of Sail — navy, brown, cream, burgundy, grey, faded gold
        EraClothing(shirts: [cityRGB(0.17, 0.22, 0.32), cityRGB(0.40, 0.31, 0.22), cityRGB(0.78, 0.74, 0.64), cityRGB(0.38, 0.16, 0.15), cityRGB(0.45, 0.45, 0.44), cityRGB(0.58, 0.47, 0.25)],
                    pants: [cityRGB(0.40, 0.31, 0.22), cityRGB(0.78, 0.74, 0.64), cityRGB(0.20, 0.20, 0.21), cityRGB(0.17, 0.22, 0.32)],
                    accents: [cityRGB(0.78, 0.74, 0.64), cityRGB(0.70, 0.58, 0.30), cityRGB(0.32, 0.23, 0.15)]),
        // 8 Enlightenment — powder blue, cream, sage, burgundy, brown, slate
        EraClothing(shirts: [cityRGB(0.52, 0.60, 0.68), cityRGB(0.78, 0.74, 0.64), cityRGB(0.48, 0.55, 0.44), cityRGB(0.38, 0.16, 0.15), cityRGB(0.40, 0.31, 0.22), cityRGB(0.32, 0.36, 0.40)],
                    pants: [cityRGB(0.40, 0.31, 0.22), cityRGB(0.78, 0.74, 0.64), cityRGB(0.32, 0.36, 0.40), cityRGB(0.20, 0.20, 0.21)],
                    accents: [cityRGB(0.78, 0.74, 0.64), cityRGB(0.70, 0.58, 0.30), cityRGB(0.38, 0.16, 0.15)]),
        // 9 Industrial — dark woollens, tweed, rust and cream
        EraClothing(shirts: [cityRGB(0.20, 0.20, 0.21), cityRGB(0.40, 0.31, 0.22), cityRGB(0.17, 0.22, 0.32), cityRGB(0.45, 0.45, 0.44), cityRGB(0.38, 0.16, 0.15), cityRGB(0.36, 0.40, 0.26)],
                    pants: [cityRGB(0.20, 0.20, 0.21), cityRGB(0.40, 0.31, 0.22), cityRGB(0.45, 0.45, 0.44), cityRGB(0.17, 0.22, 0.32)],
                    accents: [cityRGB(0.52, 0.44, 0.32), cityRGB(0.78, 0.74, 0.64), cityRGB(0.55, 0.30, 0.17)]),
        // 10 Electric Age — earth browns, grey, navy, olive, cream
        EraClothing(shirts: [cityRGB(0.40, 0.31, 0.22), cityRGB(0.45, 0.45, 0.44), cityRGB(0.17, 0.22, 0.32), cityRGB(0.36, 0.40, 0.26), cityRGB(0.38, 0.16, 0.15), cityRGB(0.78, 0.74, 0.64)],
                    pants: [cityRGB(0.40, 0.31, 0.22), cityRGB(0.20, 0.20, 0.21), cityRGB(0.17, 0.22, 0.32), cityRGB(0.45, 0.45, 0.44)],
                    accents: [cityRGB(0.78, 0.74, 0.64), cityRGB(0.55, 0.30, 0.17), cityRGB(0.62, 0.48, 0.20)]),
        // 11 Atomic Age — beige, dusty blue, sage, rust, charcoal, cream
        EraClothing(shirts: [cityRGB(0.66, 0.60, 0.48), cityRGB(0.52, 0.60, 0.68), cityRGB(0.48, 0.55, 0.44), cityRGB(0.55, 0.30, 0.17), cityRGB(0.20, 0.20, 0.21), cityRGB(0.78, 0.74, 0.64)],
                    pants: [cityRGB(0.20, 0.20, 0.21), cityRGB(0.40, 0.31, 0.22), cityRGB(0.17, 0.22, 0.32), cityRGB(0.45, 0.45, 0.44)],
                    accents: [cityRGB(0.78, 0.74, 0.64), cityRGB(0.55, 0.30, 0.17), cityRGB(0.62, 0.48, 0.20)]),
        // 12 Information Age — denim, charcoal, grey, olive, burgundy, teal
        EraClothing(shirts: [cityRGB(0.26, 0.36, 0.50), cityRGB(0.11, 0.11, 0.12), cityRGB(0.45, 0.45, 0.44), cityRGB(0.82, 0.82, 0.78), cityRGB(0.36, 0.40, 0.26), cityRGB(0.38, 0.16, 0.15), cityRGB(0.17, 0.22, 0.32), cityRGB(0.66, 0.60, 0.48), cityRGB(0.20, 0.42, 0.44)],
                    pants: [cityRGB(0.20, 0.27, 0.38), cityRGB(0.11, 0.11, 0.12), cityRGB(0.45, 0.45, 0.44), cityRGB(0.56, 0.50, 0.36), cityRGB(0.17, 0.22, 0.32)],
                    accents: [cityRGB(0.82, 0.82, 0.78), cityRGB(0.45, 0.45, 0.44), cityRGB(0.20, 0.42, 0.44), cityRGB(0.55, 0.30, 0.17)]),
        // 13 Orbital Age — graphite, white, slate, sand, olive, dark teal
        EraClothing(shirts: [cityRGB(0.24, 0.25, 0.27), cityRGB(0.82, 0.82, 0.78), cityRGB(0.32, 0.36, 0.40), cityRGB(0.64, 0.58, 0.46), cityRGB(0.36, 0.40, 0.26), cityRGB(0.16, 0.34, 0.36)],
                    pants: [cityRGB(0.24, 0.25, 0.27), cityRGB(0.20, 0.20, 0.21), cityRGB(0.32, 0.36, 0.40), cityRGB(0.64, 0.58, 0.46)],
                    accents: [cityRGB(0.20, 0.42, 0.44), cityRGB(0.82, 0.82, 0.78), cityRGB(0.66, 0.50, 0.24)])
    ]
}

// MARK: - People

struct PersonLook {
    var skin: SIMD3<Float>
    var hair: SIMD3<Float>
    var shirt: SIMD3<Float>
    var pants: SIMD3<Float>
    var shoes: SIMD3<Float>
    var hat: SIMD3<Float>?
    // Tailoring chosen from the settlement's era/class:
    var era: Int = 0
    var style: Int = 0        // 0 tunic/robe, 1 tunic+trousers, 2 dress, 3 coat+breeches, 4 frock coat/suit, 5 modern jacket, 6 modern dress
    var hatKind: Int = 0      // 0 none, 1 hood/scarf/coif/veil, 2 flat cap, 3 wide brim (tricorn/straw), 4 tall/fedora/bowler, 5 modern cap, 6 headband/laurel
    var accent: SIMD3<Float> = cityRGB(0.45, 0.36, 0.25)
    var cloak: Bool = false
    var apron: Bool = false
    var stockings: SIMD3<Float>? = nil
    var bareLegs: Bool = false
    var shortSleeves: Bool = false
    var rolledSleeves: Bool = false
    var longHair: Bool = false
    var beard: Bool = false
    var skirtLen: Float = 0.34   // height (in body units) of the tunic/coat/skirt hem above the ground
}

private func cityLook(_ tone: Float, _ seed: Float, era rawEra: Int, settlement: SettlementClass, bucket: Int) -> PersonLook {
    let era = min(13, max(0, rawEra))
    let clothes = CityPalette.eraClothes[era]
    func pick(_ arr: [SIMD3<Float>], _ v: Float) -> SIMD3<Float> {
        arr[min(arr.count - 1, max(0, Int(v * Float(arr.count))))]
    }
    let s = cityFract(tone * 5.71 + seed * 0.13)
    let skin = CityPalette.skinTones[Int(s * Float(CityPalette.skinTones.count)) % CityPalette.skinTones.count]
    var hair = CityPalette.hairTones[Int(cityHash(tone, seed + 1.7) * Float(CityPalette.hairTones.count)) % CityPalette.hairTones.count]
    let shirt = pick(clothes.shirts, cityFract(tone * 9.3 + seed * 0.31))
    let pantsBase = pick(clothes.pants, cityHash(tone + 2.3, seed + 4.1))
    let accent = pick(clothes.accents, cityHash(tone + 6.1, seed + 3.7))
    let h1 = cityHash(tone * 1.9 + 0.2, seed * 1.3 + 5.5)
    let h2 = cityHash(tone * 4.3 + 1.1, seed * 2.7 + 7.9)
    let h3 = cityHash(tone * 8.1 + 0.6, seed * 0.9 + 2.2)
    let female = h1 > 0.5
    let rural = settlement != .city
    let wool = cityRGB(0.64, 0.60, 0.50)
    let cream = cityRGB(0.78, 0.74, 0.64)
    let leather = cityRGB(0.32, 0.23, 0.15)
    let darkLeather = cityRGB(0.20, 0.14, 0.10)
    let charcoal = cityRGB(0.20, 0.20, 0.21)
    let navy = cityRGB(0.17, 0.22, 0.32)
    let black = cityRGB(0.11, 0.11, 0.12)
    let white = cityRGB(0.82, 0.82, 0.78)
    let gold = cityRGB(0.70, 0.58, 0.30)

    var style = 1
    var hatKind = 0
    var hatCol: SIMD3<Float>? = nil
    var accentC = accent
    var pants = pantsBase
    var shoes = darkLeather
    var cloak = false
    var apron = false
    var stockings: SIMD3<Float>? = nil
    var bareLegs = false
    var shortSleeves = false
    var rolledSleeves = false
    var longHair = female
    var beard = !female && h2 > 0.70
    var skirtLen: Float = 0.34

    switch era {
    case 0: // Stone Age — hides and furs, bare limbs or wrapped legs, fur hoods
        style = female ? 2 : 0
        skirtLen = female ? 0.30 : 0.38
        bareLegs = true
        shortSleeves = true
        shoes = cityRGB(0.34, 0.25, 0.17)
        accentC = pick([leather, cityRGB(0.70, 0.65, 0.54), charcoal], h2)
        cloak = h2 > 0.62
        hatKind = ((rural && h3 > 0.50) || h2 > 0.78) ? 1 : 0
        hatCol = cityMix(shirt, cityRGB(0.36, 0.27, 0.19), 0.45)
        longHair = female || h3 > 0.58
        beard = !female && h2 > 0.62
    case 1: // Bronze Age — linen tunics and wraps, sandals, bronze ornaments
        style = female ? 2 : 0
        skirtLen = female ? 0.16 : 0.33
        bareLegs = !female || h2 > 0.55
        shortSleeves = true
        shoes = cityRGB(0.40, 0.29, 0.18)
        accentC = pick([cityRGB(0.55, 0.40, 0.20), cityRGB(0.48, 0.20, 0.16), cream], h2)
        cloak = h2 > 0.68
        hatKind = h3 > 0.72 ? 6 : 0
        hatCol = accentC
        longHair = female
        beard = !female && h2 > 0.60
    case 2: // Iron Age — wool tunics, trousers, cloaks and hoods
        style = female ? 2 : 1
        skirtLen = female ? 0.13 : 0.40
        shoes = darkLeather
        accentC = pick([leather, cityRGB(0.55, 0.40, 0.20), cityRGB(0.48, 0.20, 0.16)], h2)
        cloak = h2 > 0.48
        hatKind = ((rural && h3 > 0.35) || h3 > 0.72) ? 1 : 0
        hatCol = cityMix(shirt, cityRGB(0.36, 0.27, 0.19), 0.40)
        longHair = female
        beard = !female && h2 > 0.58
    case 3: // Classical — draped linen chitons/togas, sandals, laurel or headband
        style = female ? 2 : 0
        skirtLen = female ? 0.14 : 0.31
        bareLegs = true
        shortSleeves = !female || h2 > 0.50
        shoes = cityRGB(0.36, 0.26, 0.17)
        accentC = pick([gold, cityRGB(0.48, 0.20, 0.16), cream], h2)
        cloak = h2 > 0.55
        hatKind = h3 > 0.80 ? 6 : 0
        hatCol = h3 > 0.90 ? cityRGB(0.32, 0.42, 0.24) : gold
        longHair = female
        beard = !female && h2 > 0.55
    case 4: // Early Medieval — long wool tunics, hose, hoods and veils
        style = female ? 2 : 1
        skirtLen = female ? 0.10 : 0.34
        shoes = darkLeather
        accentC = pick([leather, cityRGB(0.55, 0.40, 0.20), cityRGB(0.62, 0.48, 0.24)], h2)
        cloak = h2 > 0.48
        if female && (rural || h3 > 0.30) {
            hatKind = 1; hatCol = cityMix(shirt, cream, 0.35)
        } else if h3 > 0.58 {
            hatKind = 1; hatCol = cityMix(shirt, cityRGB(0.36, 0.27, 0.19), 0.45)
        }
        stockings = cityMix(wool, cityRGB(0.40, 0.31, 0.22), 0.5)
        pants = pick([cityRGB(0.40, 0.31, 0.22), cityRGB(0.34, 0.38, 0.26), cityRGB(0.20, 0.20, 0.21)], h1)
        longHair = female
        beard = !female && h2 > 0.58
    case 5: // High Medieval — richer cotes/gowns, hoods, chaperons and kerchiefs
        style = female ? 2 : 1
        skirtLen = female ? 0.10 : 0.32
        shoes = darkLeather
        accentC = pick([gold, leather, cream], h2)
        cloak = h2 > 0.54
        if female && (rural || h3 > 0.32) {
            hatKind = 1; hatCol = cityMix(shirt, cream, 0.38)
        } else if h3 > 0.52 {
            hatKind = 1; hatCol = cityMix(shirt, cityRGB(0.36, 0.27, 0.19), 0.42)
        }
        stockings = cityMix(wool, cityRGB(0.40, 0.31, 0.22), 0.45)
        pants = pick([cityRGB(0.40, 0.31, 0.22), cityRGB(0.20, 0.20, 0.21), cityRGB(0.17, 0.22, 0.32)], h1)
        longHair = female
        beard = !female && h2 > 0.60
    case 6: // Renaissance — doublets, hose, flat caps; long gowns and coifs
        style = female ? 2 : 3
        skirtLen = female ? 0.09 : 0.42
        stockings = pick([cream, white, cityRGB(0.55, 0.50, 0.42)], h1)
        shoes = darkLeather
        accentC = pick([gold, cream, cityRGB(0.38, 0.16, 0.15)], h2)
        cloak = h2 > 0.55
        if female && (rural || h3 > 0.35) {
            hatKind = 1; hatCol = cityMix(shirt, cream, 0.30)
        } else if h3 > 0.38 {
            hatKind = 2
            hatCol = pick([black, cityRGB(0.38, 0.16, 0.15), cityRGB(0.20, 0.30, 0.20)], h2)
        }
        longHair = female
        beard = !female && h2 > 0.58
    case 7: // Age of Sail — long coats, waistcoats, breeches, stockings and tricorns
        style = female ? 2 : 3
        skirtLen = female ? 0.08 : 0.34
        stockings = pick([cream, white, cityRGB(0.55, 0.50, 0.42)], h1)
        shoes = darkLeather
        accentC = pick([cream, gold, leather], h2)
        cloak = h2 > 0.66
        apron = female && (rural || h2 > 0.45)
        if (!female || !rural) && h3 > 0.38 {
            hatKind = 3
            hatCol = pick([black, navy, cityRGB(0.40, 0.31, 0.22)], h2)
        } else if female && rural && h3 > 0.30 {
            hatKind = 1; hatCol = cityMix(shirt, cream, 0.35)
        }
        longHair = female
        beard = !female && h2 > 0.62
    case 8: // Enlightenment — frock coats, waistcoats, breeches, powdered hair, tricorns/top hats
        style = female ? 2 : 4
        skirtLen = female ? 0.08 : 0.31
        stockings = pick([cream, white], h1)
        shoes = black
        accentC = pick([cream, gold, cityRGB(0.38, 0.16, 0.15)], h2)
        cloak = h2 > 0.60
        apron = female && (rural || h2 > 0.60)
        if !female && h3 > 0.34 {
            hatKind = h3 > 0.72 ? 4 : 3
            hatCol = pick([black, navy, cityRGB(0.40, 0.31, 0.22)], h2)
        } else if female && rural && h3 > 0.35 {
            hatKind = 1; hatCol = cityMix(shirt, cream, 0.40)
        }
        if !female && !rural && h2 > 0.42 {
            hair = cityMix(hair, white, 0.72)   // powdered wig
        }
        longHair = female
        beard = false
    case 9: // Industrial — frock coats, waistcoats, trousers, bowlers/caps, shawls and aprons
        style = female ? 2 : 4
        skirtLen = female ? 0.075 : 0.38
        pants = pick([cityRGB(0.20, 0.20, 0.21), cityRGB(0.40, 0.31, 0.22), cityRGB(0.45, 0.45, 0.44), cityRGB(0.17, 0.22, 0.32)], h1)
        shoes = black
        accentC = pick([cityRGB(0.52, 0.44, 0.32), cream, cityRGB(0.55, 0.30, 0.17)], h2)
        cloak = (female && h2 > 0.50) || (!female && !rural && h2 > 0.60)
        apron = female && (rural ? h2 > 0.25 : h2 > 0.65)
        rolledSleeves = !female && (rural || h2 > 0.65)
        if !female && h3 > 0.38 {
            hatKind = (rural || h3 < 0.65) ? 2 : 4
            hatCol = pick([charcoal, cityRGB(0.40, 0.31, 0.22), black], h2)
        } else if female && rural && h3 > 0.45 {
            hatKind = 1; hatCol = cityMix(shirt, cream, 0.30)
        }
        longHair = female
        beard = !female && h2 > 0.68
    case 10: // Electric Age — overcoats, suits, fedoras/flat caps, long skirts, cardigans
        style = female ? 2 : 4
        skirtLen = female ? 0.085 : 0.33
        pants = pick([cityRGB(0.40, 0.31, 0.22), cityRGB(0.20, 0.20, 0.21), cityRGB(0.17, 0.22, 0.32), cityRGB(0.45, 0.45, 0.44)], h1)
        shoes = pick([darkLeather, black, cityRGB(0.30, 0.20, 0.14)], h2)
        accentC = pick([cream, cityRGB(0.55, 0.30, 0.17), cityRGB(0.62, 0.48, 0.20)], h2)
        cloak = h2 > 0.46
        apron = female && (rural ? h2 > 0.30 : h2 > 0.70)
        rolledSleeves = !female && rural && h2 > 0.70
        if !female && h3 > 0.32 {
            hatKind = (rural || h3 < 0.58) ? 2 : 4
            hatCol = pick([charcoal, cityRGB(0.40, 0.31, 0.22), black], h2)
        } else if female && h3 > 0.42 {
            hatKind = 1; hatCol = cityMix(shirt, cream, 0.25)
        }
        longHair = female
        beard = !female && h2 > 0.70
    case 11: // Atomic Age — 1950s suits and fedoras, dresses and cardigans, headscarves
        style = female ? 6 : 4
        skirtLen = female ? 0.14 : 0.44
        pants = pick([cityRGB(0.20, 0.20, 0.21), cityRGB(0.40, 0.31, 0.22), cityRGB(0.17, 0.22, 0.32), cityRGB(0.45, 0.45, 0.44)], h1)
        shoes = pick([black, darkLeather, cityRGB(0.55, 0.50, 0.42)], h2)
        accentC = pick([cream, cityRGB(0.55, 0.30, 0.17), cityRGB(0.62, 0.48, 0.20)], h2)
        cloak = h2 > 0.52
        apron = female && (rural ? h2 > 0.35 : h2 > 0.72)
        rolledSleeves = !female && rural && h2 > 0.65
        if !female && h3 > 0.34 {
            hatKind = (rural || h3 < 0.58) ? 2 : 4
            hatCol = pick([charcoal, cityRGB(0.40, 0.31, 0.22), black], h2)
        } else if female && rural && h3 > 0.42 {
            hatKind = 1; hatCol = cityMix(shirt, cream, 0.30)
        }
        longHair = female
        beard = !female && h2 > 0.72
    case 12: // Information Age — modern jackets/dresses, jeans, hoodies, sneakers, caps
        style = female ? 6 : 5
        skirtLen = female ? (h2 > 0.45 ? 0.24 : 0.32) : 0.47
        pants = pick([cityRGB(0.20, 0.27, 0.38), cityRGB(0.11, 0.11, 0.12), cityRGB(0.45, 0.45, 0.44), cityRGB(0.56, 0.50, 0.36), cityRGB(0.17, 0.22, 0.32)], h1)
        shoes = pick([black, cityRGB(0.30, 0.30, 0.32), cityRGB(0.55, 0.50, 0.42)], h2)
        accentC = pick([white, cityRGB(0.45, 0.45, 0.44), cityRGB(0.20, 0.42, 0.44), cityRGB(0.55, 0.30, 0.17)], h2)
        cloak = h2 > 0.62
        apron = female && rural && h2 > 0.72
        if h3 > 0.66 {
            hatKind = 5
            hatCol = pick([charcoal, navy, cityRGB(0.38, 0.16, 0.15), cityRGB(0.36, 0.40, 0.26)], h2)
        } else if h2 > 0.84 {
            hatKind = 1; hatCol = cityMix(shirt, charcoal, 0.35)   // hood
        }
        longHair = female || h3 > 0.78
        beard = !female && h2 > 0.62
    default: // 13 Orbital Age — sleek technical coats, modern utility wear
        style = female ? 6 : 5
        skirtLen = female ? 0.22 : 0.45
        pants = pick([cityRGB(0.24, 0.25, 0.27), cityRGB(0.20, 0.20, 0.21), cityRGB(0.32, 0.36, 0.40), cityRGB(0.64, 0.58, 0.46)], h1)
        shoes = pick([black, cityRGB(0.30, 0.32, 0.35), cityRGB(0.66, 0.66, 0.62)], h2)
        accentC = pick([cityRGB(0.20, 0.42, 0.44), white, cityRGB(0.66, 0.50, 0.24)], h2)
        cloak = h2 > 0.42
        if h3 > 0.72 {
            hatKind = 5
            hatCol = pick([charcoal, cityRGB(0.64, 0.58, 0.46), cityRGB(0.16, 0.34, 0.36)], h2)
        }
        longHair = female || h3 > 0.80
        beard = !female && h2 > 0.60
    }

    let hat: SIMD3<Float>? = hatKind == 0 ? nil : (hatCol ?? accentC)
    return PersonLook(skin: skin, hair: hair, shirt: shirt, pants: pants, shoes: shoes, hat: hat,
                      era: era, style: style, hatKind: hatKind, accent: accentC,
                      cloak: cloak, apron: apron, stockings: stockings, bareLegs: bareLegs,
                      shortSleeves: shortSleeves, rolledSleeves: rolledSleeves,
                      longHair: longHair, beard: beard, skirtLen: skirtLen)
}

/// Adds a walking (or idling, when `walkAmount` is small) human figure with
/// head, hair or hat, torso, swinging arms and legs, knees and shoes.
/// `height` is roughly the world height of the figure.
func cityAddPerson(_ mb: inout CityMeshBuilder, base: SIMD3<Float>, yaw: Float, height: Float, walkPhase: Float, walkAmount: Float, look: PersonLook) {
    let H = height
    let swing = sinf(walkPhase)
    let amt = clampf(walkAmount, 0, 1)
    let legC = look.bareLegs ? cityMix(look.skin, cityRGB(0.32, 0.22, 0.15), 0.10) : look.pants
    let shinC = look.stockings ?? legC
    let soleC: SIMD3<Float> = look.era >= 12 ? cityRGB(0.68, 0.68, 0.64) : cityShade(look.shoes, 0.66)
    let black = cityRGB(0.11, 0.11, 0.12)
    let cream = cityRGB(0.78, 0.74, 0.64)
    let white = cityRGB(0.82, 0.82, 0.78)

    // Legs: thighs, knees/shins, and layered shoes with a sole and upper.
    for sgn in [Float(-1), Float(1)] {
        let legSwing = swing * 0.60 * amt * sgn
        let hipWorld = base + cityRotY(SIMD3<Float>(sgn * 0.070 * H, 0.52 * H, 0), yaw)
        let hipFrame = CityPartFrame(origin: hipWorld, yaw: yaw, scale: H)
        cityAddBox(&mb, frame: hipFrame, center: SIMD3<Float>(0, -0.125, 0), size: SIMD3<Float>(0.084, 0.25, 0.096), rotX: legSwing, color: legC)
        let kneeWorld = hipFrame.world(cityRotX(SIMD3<Float>(0, -0.25, 0), legSwing))
        let kneeFrame = CityPartFrame(origin: kneeWorld, yaw: yaw, scale: H)
        let kneeBend = max(0, sinf(walkPhase + (sgn > 0 ? 0 : Float.pi))) * 0.75 * amt
        let shinSwing = legSwing + kneeBend
        cityAddBox(&mb, frame: kneeFrame, center: SIMD3<Float>(0, -0.115, 0), size: SIMD3<Float>(0.070, 0.23, 0.082), rotX: shinSwing, color: shinC)
        let ankleWorld = kneeFrame.world(cityRotX(SIMD3<Float>(0, -0.23, 0), shinSwing))
        let footFrame = CityPartFrame(origin: ankleWorld, yaw: yaw, scale: H)
        // Sole, upper and toe cap.
        cityAddBox(&mb, frame: footFrame, center: SIMD3<Float>(0, -0.032, 0.035), size: SIMD3<Float>(0.084, 0.018, 0.215), color: soleC)
        cityAddBox(&mb, frame: footFrame, center: SIMD3<Float>(0, -0.008, 0.032), size: SIMD3<Float>(0.078, 0.048, 0.195), color: look.shoes)
        cityAddBox(&mb, frame: footFrame, center: SIMD3<Float>(0, -0.012, 0.115), size: SIMD3<Float>(0.070, 0.036, 0.055), color: cityMix(look.shoes, black, 0.18))
    }

    // Upper body bobs gently with each step.
    let bob = (0.5 - 0.5 * abs(cosf(walkPhase))) * 0.022 * amt
    let body = CityPartFrame(origin: base, yaw: yaw, scale: H)
    cityAddBox(&mb, frame: body, center: SIMD3<Float>(0, 0.55 + bob, 0), size: SIMD3<Float>(0.198, 0.13, 0.126), color: legC)
    cityAddTapered(&mb, frame: body, y0: 0.56 + bob, y1: 0.90 + bob, bottomW: 0.192, bottomD: 0.116, topW: 0.258, topD: 0.136, color: look.shirt)
    cityAddBox(&mb, frame: body, center: SIMD3<Float>(0, 0.925 + bob, 0), size: SIMD3<Float>(0.068, 0.06, 0.07), color: look.skin)

    // Tailored lower garment: tunic, coat, jacket or dress skirt.
    let isDress = look.style == 2 || look.style == 6
    let isCoat = look.style == 3 || look.style == 4 || look.style == 5
    let hemY = look.skirtLen
    let waistY: Float = 0.66 + bob
    let longDress = isDress && hemY < 0.20
    let bottomW: Float = longDress ? 0.275 : (isDress ? 0.235 : (isCoat ? 0.225 : 0.228))
    let bottomD: Float = longDress ? 0.215 : (isDress ? 0.185 : (isCoat ? 0.150 : 0.150))
    if hemY < 0.64 {
        cityAddTapered(&mb, frame: body, y0: hemY + bob, y1: waistY,
                       bottomW: bottomW, bottomD: bottomD, topW: 0.198, topD: 0.124,
                       color: look.shirt)
        // Coat opening / dress front panel detail.
        if isCoat {
            let frontC = look.style == 5 ? cityShade(look.shirt, 0.80) : look.accent
            cityAddBox(&mb, frame: body, center: SIMD3<Float>(0, (hemY + 0.66 + bob) * 0.5 + bob * 0.5, 0.078),
                       size: SIMD3<Float>(0.040, max(0.05, 0.66 - hemY), 0.012), color: frontC)
        }
    }
    // Waist belt/sash or tailored waist seam.
    if look.style <= 4 {
        cityAddBox(&mb, frame: body, center: SIMD3<Float>(0, 0.635 + bob, 0), size: SIMD3<Float>(0.202, 0.030, 0.127), color: look.accent)
    } else if look.style == 6 {
        cityAddBox(&mb, frame: body, center: SIMD3<Float>(0, 0.650 + bob, 0), size: SIMD3<Float>(0.200, 0.026, 0.125), color: look.accent)
    }

    // Waistcoat / lapel front panel on coats and suit jackets.
    if isCoat {
        let wc = cityShade(look.accent, look.style == 5 ? 0.92 : 0.96)
        cityAddBox(&mb, frame: body, center: SIMD3<Float>(0, 0.745 + bob, 0.068), size: SIMD3<Float>(0.086, 0.175, 0.010), color: wc)
        for bi in 0..<3 {
            let by = 0.795 + bob - Float(bi) * 0.045
            cityAddBox(&mb, frame: body, center: SIMD3<Float>(0, by, 0.075), size: SIMD3<Float>(0.012, 0.012, 0.008), color: cityRGB(0.24, 0.22, 0.18))
        }
        // Collar / lapels.
        for sx in [Float(-1), Float(1)] {
            cityAddBox(&mb, frame: body, center: SIMD3<Float>(sx * 0.050, 0.862 + bob, 0.060), size: SIMD3<Float>(0.042, 0.060, 0.014),
                       color: cityShade(look.shirt, 0.86))
        }
    }

    // Apron over a dress/skirt (rural, working or historical dress).
    if look.apron && hemY < 0.64 {
        let apronC = cityMix(look.accent, cityRGB(0.78, 0.75, 0.66), 0.45)
        let aTop = waistY
        let aBottom = max(hemY + 0.015, 0.09)
        cityAddBox(&mb, frame: body, center: SIMD3<Float>(0, (aTop + aBottom) * 0.5 + bob * 0.5, bottomD * 0.44 + 0.022),
                   size: SIMD3<Float>(0.135, max(0.05, aTop - aBottom), 0.014), color: apronC)
    }

    // Cloak, shawl or overcoat back: a draped panel from shoulders downward.
    if look.cloak {
        let cloakC = look.style >= 5 ? cityShade(look.shirt, 0.84) : look.accent
        let cloakHem: Float = look.era >= 9 ? 0.30 : 0.24
        cityAddTapered(&mb, frame: body, cx: 0, cz: -0.048, y0: cloakHem + bob, y1: 0.90 + bob,
                       bottomW: 0.27, bottomD: 0.065, topW: 0.255, topD: 0.060, color: cloakC)
        cityAddBox(&mb, frame: body, center: SIMD3<Float>(0, 0.875 + bob, -0.010), size: SIMD3<Float>(0.280, 0.050, 0.155), color: cloakC)
    }

    // Neckline/collar or ruff.
    if look.era >= 4 && look.era <= 11 && !isDress {
        cityAddBox(&mb, frame: body, center: SIMD3<Float>(0, 0.892 + bob, 0), size: SIMD3<Float>(0.150, 0.026, 0.110), color: cityMix(look.accent, cream, 0.45))
        if look.era == 6 || look.era == 7 {
            // Linen collar/ruff.
            cityAddBox(&mb, frame: body, center: SIMD3<Float>(0, 0.900 + bob, 0.012), size: SIMD3<Float>(0.160, 0.024, 0.120), color: white)
        }
    }

    // Head, hair, face detail, beard and era headwear.
    let headCenter = body.world(SIMD3<Float>(0, 1.02 + bob, 0.006))
    mb.sphere(cx: headCenter.x, cy: headCenter.y, cz: headCenter.z, rx: 0.084 * H, ry: 0.106 * H, rz: 0.092 * H, segments: 8, rings: 5, color: look.skin)
    // Nose and brow shadow.
    cityAddBox(&mb, frame: body, center: SIMD3<Float>(0, 1.008 + bob, 0.094), size: SIMD3<Float>(0.020, 0.032, 0.028), color: cityShade(look.skin, 0.93))
    // Hair cap; hoods/scarves replace the visible hair with cloth.
    let hairCol = look.hatKind == 1 ? (look.hat ?? look.hair) : look.hair
    let hairCenter = body.world(SIMD3<Float>(0, 1.054 + bob, -0.016))
    mb.sphere(cx: hairCenter.x, cy: hairCenter.y, cz: hairCenter.z, rx: 0.090 * H, ry: 0.092 * H, rz: 0.092 * H, segments: 8, rings: 4, color: hairCol)
    if look.hatKind == 1, let hc = look.hat {
        // Hood, veil or headscarf draped over the back and neck, leaving the face clear.
        cityAddTapered(&mb, frame: body, cx: 0, cz: -0.046, y0: 0.86 + bob, y1: 1.06 + bob,
                       bottomW: 0.215, bottomD: 0.070, topW: 0.185, topD: 0.085, color: hc)
        cityAddBox(&mb, frame: body, center: SIMD3<Float>(0, 1.095 + bob, -0.010), size: SIMD3<Float>(0.180, 0.035, 0.185), color: hc)
    }
    if look.beard {
        cityAddTapered(&mb, frame: body, cx: 0, cz: 0.058, y0: 0.945 + bob, y1: 1.010 + bob,
                       bottomW: 0.060, bottomD: 0.045, topW: 0.080, topD: 0.050, color: look.hair)
    }
    if look.longHair {
        // Hair falling down the back and shoulders, with braids in early ages.
        cityAddTapered(&mb, frame: body, cx: 0, cz: -0.070, y0: 0.88 + bob, y1: 1.055 + bob,
                       bottomW: 0.125, bottomD: 0.050, topW: 0.165, topD: 0.070, color: hairCol)
        if look.era <= 5 {
            for sx in [Float(-1), Float(1)] {
                cityAddBox(&mb, frame: body, center: SIMD3<Float>(sx * 0.076, 0.925 + bob, 0.048),
                           size: SIMD3<Float>(0.026, 0.150, 0.030), color: hairCol)
            }
        }
    }
    if let hat = look.hat {
        switch look.hatKind {
        case 2: // flat cap (medieval/industrial/rural)
            cityAddCylinder(&mb, frame: body, center: SIMD3<Float>(0, 1.112 + bob, -0.006), radius: 0.098, length: 0.044, axis: 1, segments: 10, color: hat)
            cityAddBox(&mb, frame: body, center: SIMD3<Float>(0, 1.098 + bob, 0.072), size: SIMD3<Float>(0.145, 0.016, 0.085), color: cityShade(hat, 0.85))
        case 3: // wide brim: tricorn, bicorne or broad country hat
            cityAddCylinder(&mb, frame: body, center: SIMD3<Float>(0, 1.100 + bob, -0.004), radius: 0.150, length: 0.016, axis: 1, segments: 12, color: hat)
            cityAddCylinder(&mb, frame: body, center: SIMD3<Float>(0, 1.142 + bob, -0.004), radius: 0.082, radiusEnd: 0.072, length: 0.068, axis: 1, segments: 10, color: hat)
            cityAddCylinder(&mb, frame: body, center: SIMD3<Float>(0, 1.118 + bob, -0.004), radius: 0.085, length: 0.018, axis: 1, segments: 10, color: look.accent)
            // Turned-up side flaps suggest a tricorne/bicorne silhouette.
            for sx in [Float(-1), Float(1)] {
                cityAddBox(&mb, frame: body, center: SIMD3<Float>(sx * 0.110, 1.115 + bob, 0), size: SIMD3<Float>(0.020, 0.050, 0.180),
                           color: cityShade(hat, 0.88))
            }
        case 4: // tall hat, bowler or fedora
            let crownH: Float = look.era <= 8 ? 0.105 : (look.era == 9 ? 0.085 : 0.072)
            cityAddCylinder(&mb, frame: body, center: SIMD3<Float>(0, 1.098 + bob, -0.004), radius: 0.132, length: 0.014, axis: 1, segments: 12, color: hat)
            cityAddCylinder(&mb, frame: body, center: SIMD3<Float>(0, 1.105 + bob + crownH * 0.5, -0.004), radius: 0.080, radiusEnd: 0.074, length: crownH, axis: 1, segments: 10, color: hat)
            cityAddCylinder(&mb, frame: body, center: SIMD3<Float>(0, 1.112 + bob, -0.004), radius: 0.083, length: 0.018, axis: 1, segments: 10, color: look.accent)
            cityAddBox(&mb, frame: body, center: SIMD3<Float>(0, 1.118 + bob, 0.076), size: SIMD3<Float>(0.062, 0.042, 0.012), color: look.accent)
        case 5: // modern baseball cap / cap with visor
            cityAddCylinder(&mb, frame: body, center: SIMD3<Float>(0, 1.116 + bob, -0.004), radius: 0.095, radiusEnd: 0.080, length: 0.048, axis: 1, segments: 10, color: hat)
            cityAddBox(&mb, frame: body, center: SIMD3<Float>(0, 1.103 + bob, 0.092), size: SIMD3<Float>(0.145, 0.014, 0.095), color: cityShade(hat, 0.86))
        case 6: // headband or laurel wreath
            cityAddCylinder(&mb, frame: body, center: SIMD3<Float>(0, 1.064 + bob, -0.004), radius: 0.094, length: 0.018, axis: 1, segments: 10, color: hat)
        default:
            break
        }
    }

    // Arms (opposite swing to the legs), with era-appropriate sleeves and cuffs.
    for sgn in [Float(-1), Float(1)] {
        let armSwing = -swing * 0.55 * amt * sgn
        let shoulder = base + cityRotY(SIMD3<Float>(sgn * 0.145 * H, (0.875 + bob) * H, 0), yaw)
        let shFrame = CityPartFrame(origin: shoulder, yaw: yaw, scale: H)
        let upperC = look.shortSleeves ? (look.era <= 3 ? look.skin : look.shirt) : look.shirt
        cityAddBox(&mb, frame: shFrame, center: SIMD3<Float>(0, -0.095, 0), size: SIMD3<Float>(0.066, 0.20, 0.074), rotX: armSwing, color: upperC)
        let elbowWorld = shFrame.world(cityRotX(SIMD3<Float>(0, -0.18, 0), armSwing))
        let elFrame = CityPartFrame(origin: elbowWorld, yaw: yaw, scale: H)
        let foreAngle = armSwing - 0.28 - 0.32 * amt
        let foreC = (look.rolledSleeves || look.shortSleeves) ? look.skin : look.shirt
        cityAddBox(&mb, frame: elFrame, center: SIMD3<Float>(0, -0.075, 0), size: SIMD3<Float>(0.056, 0.17, 0.064), rotX: foreAngle, color: foreC)
        if !look.shortSleeves && !look.rolledSleeves && look.era >= 4 {
            // Cuff at the wrist in a contrasting trim.
            cityAddBox(&mb, frame: elFrame, center: SIMD3<Float>(0, -0.152, 0), size: SIMD3<Float>(0.060, 0.028, 0.068), rotX: foreAngle, color: look.accent)
        }
        let wrist = elFrame.world(cityRotX(SIMD3<Float>(0, -0.16, 0), foreAngle))
        mb.sphere(cx: wrist.x, cy: wrist.y, cz: wrist.z, rx: 0.033 * H, ry: 0.036 * H, rz: 0.033 * H, segments: 5, rings: 3, color: look.skin)
    }
}

// MARK: - Vehicles

/// Adds a road vehicle. `base` is on the ground at the centre of the car; the
/// car points along local +Z. `kind` 0 = sedan, 1 = van, 2 = bus.
func cityAddCar(_ mb: inout CityMeshBuilder, base: SIMD3<Float>, yaw: Float, kind: Int, body: SIMD3<Float>) {
    let f = CityPartFrame(origin: base, yaw: yaw, scale: 1)
    let glass = CityPalette.glassDark
    let tyre = CityPalette.black
    let hub = CityPalette.steel
    let lightC = cityRGB(1.0, 0.95, 0.76)
    let tailC = cityRGB(0.95, 0.18, 0.14)
    let L: Float = kind == 0 ? 0.19 : (kind == 1 ? 0.215 : 0.30)
    let W: Float = kind == 0 ? 0.092 : (kind == 1 ? 0.105 : 0.108)
    let wheelR: Float = kind == 0 ? 0.022 : (kind == 1 ? 0.024 : 0.026)
    let wheelZ: [Float] = kind == 2 ? [-L * 0.33, L * 0.33] : [-L * 0.30, L * 0.30]

    if kind == 0 {
        cityAddBox(&mb, frame: f, center: SIMD3<Float>(0, 0.050, 0), size: SIMD3<Float>(W, 0.046, L), color: body)
        cityAddBox(&mb, frame: f, center: SIMD3<Float>(0, 0.050, L * 0.46), size: SIMD3<Float>(W * 0.94, 0.036, L * 0.10), color: body)
        cityAddBox(&mb, frame: f, center: SIMD3<Float>(0, 0.088, -L * 0.04), size: SIMD3<Float>(W * 0.86, 0.040, L * 0.48), color: glass)
        cityAddBox(&mb, frame: f, center: SIMD3<Float>(0, 0.112, -L * 0.04), size: SIMD3<Float>(W * 0.82, 0.012, L * 0.40), color: body)
    } else if kind == 1 {
        cityAddBox(&mb, frame: f, center: SIMD3<Float>(0, 0.062, 0), size: SIMD3<Float>(W, 0.070, L), color: body)
        cityAddBox(&mb, frame: f, center: SIMD3<Float>(0, 0.125, -L * 0.08), size: SIMD3<Float>(W * 0.96, 0.072, L * 0.66), color: body)
        cityAddBox(&mb, frame: f, center: SIMD3<Float>(0, 0.125, L * 0.295), size: SIMD3<Float>(W * 0.88, 0.040, 0.008), color: glass)
        for sx in [Float(-1), Float(1)] {
            cityAddBox(&mb, frame: f, center: SIMD3<Float>(sx * W * 0.485, 0.128, L * 0.12), size: SIMD3<Float>(0.006, 0.032, L * 0.22), color: glass)
        }
    } else {
        cityAddBox(&mb, frame: f, center: SIMD3<Float>(0, 0.084, 0), size: SIMD3<Float>(W, 0.115, L), color: body)
        cityAddBox(&mb, frame: f, center: SIMD3<Float>(0, 0.148, -L * 0.12), size: SIMD3<Float>(W * 0.8, 0.016, L * 0.55), color: cityShade(body, 0.86))
        for sx in [Float(-1), Float(1)] {
            cityAddBox(&mb, frame: f, center: SIMD3<Float>(sx * W * 0.502, 0.104, 0), size: SIMD3<Float>(0.006, 0.040, L * 0.86), color: glass)
        }
        cityAddBox(&mb, frame: f, center: SIMD3<Float>(0, 0.104, L * 0.502), size: SIMD3<Float>(W * 0.88, 0.044, 0.008), color: glass)
    }
    for wz in wheelZ {
        for sx in [Float(-1), Float(1)] {
            let wc = SIMD3<Float>(sx * (W * 0.5 - 0.006), wheelR, wz)
            cityAddCylinder(&mb, frame: f, center: wc, radius: wheelR, length: 0.022, axis: 0, segments: 10, color: tyre, capColor: tyre, caps: true)
            cityAddCylinder(&mb, frame: f, center: wc, radius: wheelR * 0.48, length: 0.024, axis: 0, segments: 8, color: hub, capColor: hub, caps: true)
        }
    }
    let lightY: Float = kind == 0 ? 0.052 : (kind == 1 ? 0.062 : 0.06)
    for sx in [Float(-1), Float(1)] {
        cityAddBox(&mb, frame: f, center: SIMD3<Float>(sx * W * 0.30, lightY, L * 0.5 + 0.002), size: SIMD3<Float>(0.022, 0.014, 0.006), color: lightC, emissive: 1.1)
        cityAddBox(&mb, frame: f, center: SIMD3<Float>(sx * W * 0.30, lightY, -L * 0.5 - 0.002), size: SIMD3<Float>(0.020, 0.012, 0.006), color: tailC, emissive: 0.8)
    }
}

/// Aircraft built along local +Z (nose forward), origin at the fuselage centre.
func cityAddPlane(_ mb: inout CityMeshBuilder, base: SIMD3<Float>, yaw: Float, scale: Float, roll: Float, livery: SIMD3<Float>) {
    let f = CityPartFrame(origin: base, yaw: yaw, scale: scale)
    let white = CityPalette.white
    let grey = CityPalette.steel
    let glass = CityPalette.glassDark
    // Fuselage (main tube + tapered nose + tail).
    cityAddCylinder(&mb, frame: f, center: SIMD3<Float>(0, 0, 0), radius: 0.0145, length: 0.13, axis: 2, segments: 10, color: white)
    cityAddCylinder(&mb, frame: f, center: SIMD3<Float>(0, 0, 0.083), radius: 0.0145, radiusEnd: 0.004, length: 0.040, axis: 2, segments: 10, color: white)
    cityAddCylinder(&mb, frame: f, center: SIMD3<Float>(0, 0.004, -0.078), radius: 0.0145, radiusEnd: 0.0045, length: 0.040, axis: 2, segments: 10, color: white)
    // Wings (with colour accents), built as boxes rolled slightly for dihedral look.
    for sx in [Float(-1), Float(1)] {
        cityAddBox(&mb, frame: f, center: SIMD3<Float>(sx * 0.050, -0.002, -0.004), size: SIMD3<Float>(0.105, 0.006, 0.044), rotZ: sx * 0.05, color: white)
        cityAddBox(&mb, frame: f, center: SIMD3<Float>(sx * 0.098, 0.0005, -0.010), size: SIMD3<Float>(0.010, 0.012, 0.028), rotZ: sx * 0.05, color: livery)
        // Engines under the wings.
        cityAddCylinder(&mb, frame: f, center: SIMD3<Float>(sx * 0.052, -0.014, 0.004), radius: 0.0075, length: 0.036, axis: 2, segments: 8, color: grey)
    }
    // Horizontal stabiliser and vertical fin.
    cityAddBox(&mb, frame: f, center: SIMD3<Float>(0, 0.012, -0.092), size: SIMD3<Float>(0.074, 0.006, 0.024), color: white)
    cityAddBox(&mb, frame: f, center: SIMD3<Float>(0, 0.028, -0.086), size: SIMD3<Float>(0.007, 0.036, 0.034), color: livery)
    // Cockpit glazing and cabin stripe.
    cityAddBox(&mb, frame: f, center: SIMD3<Float>(0, 0.011, 0.052), size: SIMD3<Float>(0.018, 0.008, 0.026), color: glass)
    cityAddBox(&mb, frame: f, center: SIMD3<Float>(0, -0.011, 0.0), size: SIMD3<Float>(0.010, 0.006, 0.10), color: livery)
    // Landing gear (main struts and wheels + nose wheel); wheel bottoms at local y ≈ -0.034.
    let gearDark = cityRGB(0.08, 0.08, 0.09)
    for sx in [Float(-1), Float(1)] {
        cityAddBox(&mb, frame: f, center: SIMD3<Float>(sx * 0.028, -0.018, -0.006), size: SIMD3<Float>(0.004, 0.022, 0.006), color: grey)
        cityAddCylinder(&mb, frame: f, center: SIMD3<Float>(sx * 0.030, -0.027, -0.006), radius: 0.007, length: 0.012, axis: 0, segments: 8, color: gearDark, capColor: gearDark, caps: true)
    }
    cityAddBox(&mb, frame: f, center: SIMD3<Float>(0, -0.019, 0.046), size: SIMD3<Float>(0.004, 0.022, 0.005), color: grey)
    cityAddCylinder(&mb, frame: f, center: SIMD3<Float>(0, -0.028, 0.046), radius: 0.006, length: 0.010, axis: 0, segments: 8, color: gearDark, capColor: gearDark, caps: true)
    _ = roll
}

/// Fishing boat / trawler, bow along local +Z, origin at water level.
func cityAddBoat(_ mb: inout CityMeshBuilder, base: SIMD3<Float>, yaw: Float, size: Float, modern: Bool, hull: SIMD3<Float>, accent: SIMD3<Float>) {
    let f = CityPartFrame(origin: base, yaw: yaw, scale: size)
    let wood = cityRGB(0.46, 0.33, 0.20)
    let woodDark = cityRGB(0.28, 0.19, 0.12)
    let hullC = modern ? hull : wood
    // Hull: tapered boxes layered to suggest a curved bow and stern.
    cityAddBox(&mb, frame: f, center: SIMD3<Float>(0, 0.026, 0), size: SIMD3<Float>(0.070, 0.036, 0.175), color: hullC)
    cityAddBox(&mb, frame: f, center: SIMD3<Float>(0, 0.050, 0), size: SIMD3<Float>(0.088, 0.018, 0.205), color: modern ? CityPalette.white : woodDark)
    cityAddBox(&mb, frame: f, center: SIMD3<Float>(0, 0.036, 0.102), size: SIMD3<Float>(0.040, 0.044, 0.050), color: hullC)
    cityAddBox(&mb, frame: f, center: SIMD3<Float>(0, 0.040, -0.098), size: SIMD3<Float>(0.056, 0.040, 0.034), color: hullC)
    // Deck well.
    cityAddBox(&mb, frame: f, center: SIMD3<Float>(0, 0.060, -0.004), size: SIMD3<Float>(0.064, 0.004, 0.135), color: woodDark)
    if modern {
        // Wheelhouse and mast of a small trawler.
        cityAddBox(&mb, frame: f, center: SIMD3<Float>(0, 0.098, 0.026), size: SIMD3<Float>(0.060, 0.072, 0.062), color: CityPalette.white)
        cityAddBox(&mb, frame: f, center: SIMD3<Float>(0, 0.112, 0.058), size: SIMD3<Float>(0.050, 0.022, 0.006), color: CityPalette.glassDark)
        cityAddBox(&mb, frame: f, center: SIMD3<Float>(0, 0.138, 0.024), size: SIMD3<Float>(0.068, 0.010, 0.072), color: accent)
        cityAddCylinder(&mb, frame: f, center: SIMD3<Float>(0, 0.19, -0.030), radius: 0.004, length: 0.16, axis: 1, segments: 6, color: CityPalette.steel)
        cityAddBox(&mb, frame: f, center: SIMD3<Float>(0, 0.245, -0.022), size: SIMD3<Float>(0.035, 0.028, 0.004), color: accent)
        cityAddBox(&mb, frame: f, center: SIMD3<Float>(0, 0.072, -0.050), size: SIMD3<Float>(0.050, 0.030, 0.050), color: accent)
    } else {
        // Mast and a single square sail of a small fishing boat.
        cityAddCylinder(&mb, frame: f, center: SIMD3<Float>(0, 0.125, 0.010), radius: 0.004, length: 0.16, axis: 1, segments: 6, color: woodDark)
        cityAddBox(&mb, frame: f, center: SIMD3<Float>(0, 0.135, 0.014), size: SIMD3<Float>(0.105, 0.095, 0.003), color: CityPalette.canvas)
        cityAddBox(&mb, frame: f, center: SIMD3<Float>(0, 0.186, 0.012), size: SIMD3<Float>(0.05, 0.018, 0.004), color: accent)
        cityAddBox(&mb, frame: f, center: SIMD3<Float>(0, 0.085, -0.060), size: SIMD3<Float>(0.040, 0.022, 0.030), color: woodLightColor())
    }
}
@inline(__always) func woodLightColor() -> SIMD3<Float> { CityPalette.woodLight }

/// Railway engine + carriages, pointing along local +Z (front of the train).
func cityAddTrain(_ mb: inout CityMeshBuilder, base: SIMD3<Float>, yaw: Float, modern: Bool, livery: SIMD3<Float>) {
    let f = CityPartFrame(origin: base, yaw: yaw, scale: 1)
    let dark = cityRGB(0.12, 0.12, 0.14)
    let tyre = CityPalette.black
    let steel = CityPalette.steel
    let glass = CityPalette.glassDark
    if !modern {
        // Steam locomotive.
        cityAddBox(&mb, frame: f, center: SIMD3<Float>(0, 0.050, -0.045), size: SIMD3<Float>(0.075, 0.070, 0.085), color: dark)
        cityAddBox(&mb, frame: f, center: SIMD3<Float>(0, 0.072, -0.045), size: SIMD3<Float>(0.082, 0.012, 0.092), color: livery)
        cityAddCylinder(&mb, frame: f, center: SIMD3<Float>(0, 0.092, 0.026), radius: 0.032, length: 0.115, axis: 2, segments: 10, color: livery)
        cityAddCylinder(&mb, frame: f, center: SIMD3<Float>(0, 0.128, 0.050), radius: 0.013, length: 0.048, axis: 1, segments: 8, color: dark)
        cityAddCylinder(&mb, frame: f, center: SIMD3<Float>(0, 0.104, -0.008), radius: 0.014, length: 0.024, axis: 1, segments: 8, color: CityPalette.gold)
        for wz in [Float(-0.062), Float(0.0), Float(0.052)] {
            for sx in [Float(-1), Float(1)] {
                cityAddCylinder(&mb, frame: f, center: SIMD3<Float>(sx * 0.032, 0.030, wz), radius: 0.030, length: 0.016, axis: 0, segments: 12, color: livery, capColor: steel, caps: true)
            }
        }
        // Two wagons behind the engine.
        for k in 0..<2 {
            let z = -0.165 - Float(k) * 0.135
            cityAddBox(&mb, frame: f, center: SIMD3<Float>(0, 0.062, z), size: SIMD3<Float>(0.074, 0.066, 0.118), color: livery)
            cityAddBox(&mb, frame: f, center: SIMD3<Float>(0, 0.098, z), size: SIMD3<Float>(0.080, 0.010, 0.124), color: dark)
            for wz in [z - 0.036, z + 0.036] {
                for sx in [Float(-1), Float(1)] {
                    cityAddCylinder(&mb, frame: f, center: SIMD3<Float>(sx * 0.034, 0.024, wz), radius: 0.024, length: 0.014, axis: 0, segments: 10, color: tyre, capColor: steel, caps: true)
                }
            }
        }
    } else {
        // Modern electric / diesel express: streamlined power car + 2 coaches.
        let carLen: Float = 0.155
        for k in 0..<3 {
            let z = -Float(k) * (carLen + 0.008)
            let body = k == 0 ? livery : CityPalette.white
            cityAddBox(&mb, frame: f, center: SIMD3<Float>(0, 0.070, z), size: SIMD3<Float>(0.076, 0.086, carLen), color: body)
            cityAddBox(&mb, frame: f, center: SIMD3<Float>(0, 0.086, z), size: SIMD3<Float>(0.080, 0.030, carLen * 0.9), color: glass)
            cityAddBox(&mb, frame: f, center: SIMD3<Float>(0, 0.116, z), size: SIMD3<Float>(0.072, 0.012, carLen * 0.92), color: CityPalette.steelDark)
            if k == 0 {
                cityAddBox(&mb, frame: f, center: SIMD3<Float>(0, 0.054, z + carLen * 0.5 + 0.010), size: SIMD3<Float>(0.066, 0.050, 0.026), color: livery)
                cityAddBox(&mb, frame: f, center: SIMD3<Float>(0, 0.078, z + carLen * 0.5 + 0.016), size: SIMD3<Float>(0.058, 0.020, 0.008), color: glass)
                cityAddBox(&mb, frame: f, center: SIMD3<Float>(0, 0.052, z + carLen * 0.5 + 0.024), size: SIMD3<Float>(0.050, 0.012, 0.006), color: cityRGB(1.0, 0.95, 0.8), emissive: 1.0)
            }
            for wz in [z - carLen * 0.32, z + carLen * 0.32] {
                for sx in [Float(-1), Float(1)] {
                    cityAddCylinder(&mb, frame: f, center: SIMD3<Float>(sx * 0.033, 0.022, wz), radius: 0.022, length: 0.014, axis: 0, segments: 10, color: tyre, capColor: steel, caps: true)
                }
            }
        }
    }
}

// MARK: - Static 3D city builder

enum CitySceneBuilder {
    static let transitionDur: Double = 3.2

    static func bucket(for era: Int) -> Int {
        switch era {
        case 0...3: return 0
        case 4...5: return 1
        case 6...8: return 2
        case 9: return 3
        case 10...11: return 4
        default: return 5
        }
    }

    // MARK: Waterfront helpers

    struct WaterInfo {
        let outward: SIMD3<Float>
        let along: SIMD3<Float>
        let edgePoint: SIMD3<Float>
        let span: Float
        let shoreW: Float
    }

    /// Width of the shore strip between the city edge and the water.
    static func shoreWidth(_ layout: CityMapLayout, bucket wb: Int) -> Float {
        guard layout.waterKind > 0 else { return 0 }
        let base: Float = layout.waterKind == 1 ? 0.62 : 0.78
        return wb >= 3 ? base * 0.82 : base
    }

    /// Distance from the city centre to the first water (shore edge + shore strip).
    static func waterStart(_ layout: CityMapLayout, bucket wb: Int) -> Float {
        layout.waterKind > 0 ? layout.shoreDistance + shoreWidth(layout, bucket: wb) : 0
    }

    static func waterInfo(_ layout: CityMapLayout, bucket wb: Int) -> WaterInfo? {
        guard layout.waterKind > 0 else { return nil }
        let shoreW = shoreWidth(layout, bucket: wb)
        let edge = layout.shoreDistance
        let span = layout.shoreHalfSpan * 2
        switch layout.waterSide {
        case 0:
            return WaterInfo(outward: SIMD3<Float>(0, 0, 1), along: SIMD3<Float>(1, 0, 0), edgePoint: SIMD3<Float>(0, 0, edge), span: span, shoreW: shoreW)
        case 1:
            return WaterInfo(outward: SIMD3<Float>(1, 0, 0), along: SIMD3<Float>(0, 0, 1), edgePoint: SIMD3<Float>(edge, 0, 0), span: span, shoreW: shoreW)
        case 2:
            return WaterInfo(outward: SIMD3<Float>(0, 0, -1), along: SIMD3<Float>(1, 0, 0), edgePoint: SIMD3<Float>(0, 0, -edge), span: span, shoreW: shoreW)
        default:
            return WaterInfo(outward: SIMD3<Float>(-1, 0, 0), along: SIMD3<Float>(0, 0, 1), edgePoint: SIMD3<Float>(-edge, 0, 0), span: span, shoreW: shoreW)
        }
    }

    static func waterYaw(_ layout: CityMapLayout) -> Float {
        switch layout.waterSide {
        case 0: return 0
        case 1: return Float.pi * 0.5
        case 2: return Float.pi
        default: return -Float.pi * 0.5
        }
    }

    @inline(__always) static func wPoint(_ w: WaterInfo, u: Float, d: Float, y: Float = 0) -> SIMD3<Float> {
        w.edgePoint + w.along * u + w.outward * d + SIMD3<Float>(0, y, 0)
    }

    struct PierSpec {
        var u: Float
        var length: Float
    }

    /// Dock/harbour character derived from era, city size and the city's live
    /// trade activity. Older and less trading towns get a simple small landing;
    /// large modern trading cities get a full terminal with cranes, warehouses,
    /// tanks and container stacks.
    struct DockProfile {
        let era: Int
        let trade: Float
        let size: Float
        let isRiver: Bool
        let tier: Int          // 0 ancient landing, 1 medieval quay, 2 sail/stone harbour, 3 industrial dock, 4 modern terminal
        let hasDock: Bool
        let settlementClass: SettlementClass
        let pierCount: Int
        let pierLengthScale: Float
        let pierWidth: Float
        let warehouseCount: Int
        let craneCount: Int
        let hutCount: Int
        let rackCount: Int
        let bulkTanks: Int
        let containerRows: Int
    }

    /// Dock character derived from settlement size (population), era and the
    /// city's live trade volume. A village has only a tiny fishing jetty or no
    /// dock at all; a trading town gets a very small landing/wharf; a city gets
    /// a full harbour whose piers, cranes, warehouses and terminals grow with
    /// population and trade.
    static func dockProfile(layout: CityMapLayout, development: Double, trade rawTrade: Float, population: Double? = nil) -> DockProfile {
        let pop = max(0.0, population ?? layout.population)
        let cls = SettlementClass.classify(pop)
        let era = min(13, max(0, Int(floor(development))))
        let trade = clampf(rawTrade, 0, 1)
        let isRiver = layout.waterKind == 1
        let rawTier: Int = era <= 3 ? 0 : (era <= 5 ? 1 : (era <= 8 ? 2 : (era <= 9 ? 3 : 4)))
        let size: Float
        let hasDock: Bool
        let tier: Int
        var pierCount: Int
        var pierLengthScale: Float
        var pierWidth: Float
        var warehouseCount = 0
        var craneCount = 0
        var hutCount = 0
        var rackCount = 0
        var bulkTanks = 0
        var containerRows = 0
        switch cls {
        case .village:
            let t = clampf(Float(pop / 500.0), 0, 1)
            size = 0.08 + 0.16 * t
            hasDock = pop >= 140 && trade > 0.14
            tier = 0
            if hasDock {
                pierCount = 1
                pierLengthScale = 0.11 + 0.08 * trade + 0.05 * t
                pierWidth = 0.036 + 0.010 * trade + 0.004 * t
                warehouseCount = 0
                craneCount = 0
                hutCount = (pop > 300 && trade > 0.38) ? 1 : 0
                rackCount = trade > 0.30 ? 1 : 0
            } else {
                pierCount = 0; pierLengthScale = 0; pierWidth = 0
            }
        case .town:
            let t = clampf(Float((pop - 500.0) / 2500.0), 0, 1)
            size = 0.24 + 0.34 * t
            hasDock = trade > 0.10
            tier = min(rawTier, 1)
            if hasDock {
                pierCount = (pop > 1900 && trade > 0.62) ? 2 : 1
                // Very small trading landing: short narrow piers, at most one
                // little storehouse or hand crane on busy, later-era towns.
                pierLengthScale = 0.18 + 0.16 * trade + 0.10 * t + (tier >= 1 ? 0.035 : 0)
                pierWidth = 0.048 + 0.016 * trade + 0.008 * t + (tier >= 1 ? 0.005 : 0)
                warehouseCount = (tier >= 1 && trade > 0.52) ? 1 : ((trade > 0.80 && pop > 1500) ? 1 : 0)
                craneCount = (tier >= 1 && trade > 0.72 && pop > 1600) ? 1 : 0
                hutCount = trade < 0.45 ? 1 : 0
                rackCount = tier == 0 ? (trade > 0.30 ? 1 : 0) : 1
            } else {
                pierCount = 0; pierLengthScale = 0; pierWidth = 0
            }
        default:
            let popN = clampf(Float(log10(max(pop, 3000.0) / 3000.0) / 1.5), 0, 1)
            size = 0.60 + 0.40 * popN
            hasDock = true
            tier = rawTier
            let tradeScale = 0.82 + 0.35 * trade + 0.22 * size
            let popGrow = 0.72 + 0.60 * popN
            let lenBase: [Float] = [0.42, 0.58, 0.78, 1.02, 1.28]
            let widths: [Float] = [0.065, 0.085, 0.105, 0.155, 0.235]
            let high = trade > 0.62
            let mid = trade > 0.32
            let countBoost = (high ? 1 : 0) + (size > 0.70 && trade > 0.38 ? 1 : 0)
            pierCount = min(6, max(1, 1 + tier + countBoost))
            pierLengthScale = min(1.95, lenBase[tier] * tradeScale * popGrow)
            pierWidth = widths[tier] * (0.88 + 0.20 * trade) * (0.90 + 0.15 * popN)
            switch tier {
            case 0: warehouseCount = high ? 1 : 0
            case 1: warehouseCount = (mid ? 1 : 0) + (high ? 1 : 0)
            case 2: warehouseCount = min(4, 1 + (high ? 1 : 0) + (size > 0.65 ? 1 : 0) + (trade > 0.85 ? 1 : 0))
            default: warehouseCount = min(6, 1 + tier - 1 + (high ? 1 : 0) + (size > 0.65 ? 1 : 0))
            }
            switch tier {
            case 0: craneCount = 0
            case 1: craneCount = high ? 1 : 0
            case 2: craneCount = (mid ? 1 : 0) + (high ? 1 : 0) + (size > 0.72 ? 1 : 0)
            default: craneCount = min(6, 1 + (high ? 2 : 0) + (size > 0.65 ? 1 : 0))
            }
            switch tier {
            case 0: hutCount = trade < 0.50 ? 3 : 2
            case 1: hutCount = 2
            case 2: hutCount = trade < 0.55 ? 2 : 1
            default: hutCount = trade < 0.40 ? 1 : 0
            }
            rackCount = tier <= 1 ? 3 : (tier == 2 ? (trade < 0.60 ? 2 : 1) : 0)
            bulkTanks = tier >= 3 ? (trade > 0.34 ? (tier == 4 ? (high ? 3 : 2) : 1) : 0) : 0
            containerRows = tier >= 3 ? (trade > 0.28 ? (high ? 3 : (mid ? 2 : 1)) : 0) : 0
        }
        if isRiver && hasDock {
            // River barges need shorter low stages than ocean piers.
            pierCount = max(1, pierCount - 1)
            pierLengthScale *= (cls == .city ? 0.62 : 0.90)
            pierWidth *= (cls == .city ? 0.86 : 0.94)
            craneCount = min(craneCount, 2)
            bulkTanks = min(bulkTanks, 1)
            containerRows = min(containerRows, 1)
        }
        return DockProfile(era: era, trade: trade, size: size, isRiver: isRiver, tier: tier,
                           hasDock: hasDock, settlementClass: cls, pierCount: pierCount,
                           pierLengthScale: pierLengthScale, pierWidth: pierWidth,
                           warehouseCount: warehouseCount, craneCount: craneCount, hutCount: hutCount,
                           rackCount: rackCount, bulkTanks: bulkTanks, containerRows: containerRows)
    }

    static func pierSpecs(_ layout: CityMapLayout, winfo: WaterInfo, profile: DockProfile) -> [PierSpec] {
        let h = Float(layout.seed & 0xFFFF) / 65535.0
        let count = profile.pierCount
        guard count > 0 else { return [] }
        var out: [PierSpec] = []
        for i in 0..<count {
            let fi = Float(i)
            let base = (fi + 0.5) / Float(count) - 0.5
            let jitter = (cityHash(h + fi * 0.37, 7.3 + fi) - 0.5) * (0.08 / Float(count) + 0.03)
            let u = (base * 0.74 + jitter) * winfo.span
            var len = profile.pierLengthScale * (0.76 + 0.48 * cityHash(h + fi * 0.53, 13.7 + fi))
            if layout.waterKind == 1 { len = min(len, max(0.22, layout.riverWidth * 0.42)) }
            out.append(PierSpec(u: u, length: max(0.20, len)))
        }
        return out
    }

    // MARK: Entry point — static scene

    /// Fills an irregular closed polygon centred on the origin with upward
    /// triangles (used for the settled town ground following the city shape).
    static func addFootprintFill(_ mb: inout CityMeshBuilder, points: [SIMD2<Float>], y: Float, color: SIMD3<Float>) {
        guard points.count >= 3 else { return }
        let col = SIMD4<Float>(color.x, color.y, color.z, 0)
        let n = SIMD3<Float>(0, 1, 0)
        let center = SIMD3<Float>(0, y, 0)
        for i in 0..<points.count {
            let a = points[i], b = points[(i + 1) % points.count]
            mb.tri(center, SIMD3<Float>(a.x, y, a.y), SIMD3<Float>(b.x, y, b.y), n, col)
        }
    }

    // MARK: Uneven terrain (hills, slopes and rolling grassland)

    static func terrainExtent(_ layout: CityMapLayout) -> Float {
        max(layout.radius * 3.8 + 9.0, 22.0)
    }

    static func terrainHilliness(_ layout: CityMapLayout) -> Float {
        let biomeBoost: Float = layout.biome == .alpine ? 0.16 : (layout.biome == .desert ? -0.05 : 0.0)
        return clampf(layout.terrainElevation * 0.38 + layout.terrainRuggedness * 0.95 + biomeBoost, 0, 1.2)
    }

    private static func terrainOutward(_ layout: CityMapLayout) -> SIMD2<Float> {
        guard layout.waterKind > 0 else { return SIMD2<Float>(0, 1) }
        switch layout.waterSide {
        case 0: return SIMD2<Float>(0, 1)
        case 1: return SIMD2<Float>(1, 0)
        case 2: return SIMD2<Float>(0, -1)
        default: return SIMD2<Float>(-1, 0)
        }
    }

    /// Analytic rolling height before local building/farm pads are flattened.
    /// Always non-negative: valleys return to 0, hills rise gently in flat
    /// grassland and strongly in hilly/rugged/mountainous terrain.
    static func terrainRawHeight(x: Float, z: Float, layout: CityMapLayout) -> Float {
        let R = max(layout.radius, 1.0)
        let seed = Float(layout.seed & 0xFFFF) / 65535.0
        let s1 = seed * 41.3
        let inv = 1.0 / max(R * 1.10, 2.0)
        let f1 = inv * 1.15
        let f2 = inv * 2.45
        let f3 = inv * 5.2
        let wave = sinf(x * f1 + s1) * cosf(z * f1 * 0.88 - s1 * 1.7) * 0.62
            + sinf((x + z) * f2 + s1 * 2.1) * 0.26
            + sinf((x - z * 0.7) * f3 - s1 * 0.7) * 0.12
        let rolling = clampf(wave * 0.5 + 0.5, 0, 1)
        let hills = powf(rolling, 1.25)
        let hilliness = terrainHilliness(layout)
        let amp: Float = 0.045 + 0.58 * hilliness
        // Fine micro-undulation everywhere, so even flat grassland is not a plane.
        let micro = (sinf(x * f3 * 2.3 + z * 1.7 + s1 * 3.1) * 0.5 + 0.5) * (0.018 + 0.035 * hilliness)
        var h = hills * amp + micro
        if layout.terrainRuggedness > 0.25 {
            let ridge = sinf(x * inv * 0.55 + z * inv * 0.37 + s1 * 5.3) * 0.5 + 0.5
            h += smoothstepf(0.35, 0.95, ridge) * layout.terrainRuggedness * 0.24 * (0.35 + 0.65 * hills)
        }
        // Water, shore and far bank remain at the old flat waterline.
        if layout.waterKind > 0 {
            let out2 = terrainOutward(layout)
            let d = simd_dot(SIMD2<Float>(x, z), out2)
            let shoreLimit = layout.shoreDistance - 0.06
            if d > shoreLimit { return 0 }
            let inland = shoreLimit - d
            h *= smoothstepf(0.0, 0.90, inland)
        }
        // Fade to flat ground at the outer edge of the detailed terrain patch.
        let extent = terrainExtent(layout)
        let edge = max(abs(x), abs(z))
        let startFade = extent * 0.84
        if edge > startFade {
            let t = clampf((extent - edge) / max(extent - startFade, 0.001), 0, 1)
            h *= t * t * (3 - 2 * t)
        }
        return max(0, h)
    }

    /// Terrain height at (x, z), including flattened pads under buildings and
    /// farm fields so structures sit level on hillsides.
    static func terrainHeight(x: Float, z: Float, layout: CityMapLayout) -> Float {
        // Quick reject when far beyond the detailed patch.
        let extent = terrainExtent(layout)
        if abs(x) > extent || abs(z) > extent { return 0 }
        var h = terrainRawHeight(x: x, z: z, layout: layout)
        // Farm fields are levelled pads.
        if !layout.farms.isEmpty {
            let margin: Float = 0.22
            for f in layout.farms {
                let dx = x - f.x, dz = z - f.z
                let c = cosf(f.yaw), s = sinf(f.yaw)
                let lx = dx * c - dz * s
                let lz = dx * s + dz * c
                let ex = abs(lx) - f.halfW, ez = abs(lz) - f.halfD
                let edge = max(ex, ez)
                if edge < margin {
                    let pad = terrainRawHeight(x: f.x, z: f.z, layout: layout)
                    let t = clampf(1.0 - max(0, edge) / margin, 0, 1)
                    let w = t * t * (3 - 2 * t)
                    h += (pad - h) * w
                }
            }
        }
        // Building parcels (including the airfield) sit on level terraces.
        if !layout.blocks.isEmpty {
            let margin: Float = 0.34
            for b in layout.blocks {
                let dx = x - b.x, dz = z - b.z
                let c = cosf(b.yaw), s = sinf(b.yaw)
                let lx = dx * c - dz * s
                let lz = dx * s + dz * c
                let ex = abs(lx) - b.halfW, ez = abs(lz) - b.halfD
                let edge = max(ex, ez)
                if edge < margin {
                    let pad = terrainRawHeight(x: b.x, z: b.z, layout: layout)
                    let t = clampf(1.0 - max(0, edge) / margin, 0, 1)
                    let w = t * t * (3 - 2 * t)
                    h += (pad - h) * w
                }
            }
        }
        return max(0, h)
    }

    static func terrainNormal(x: Float, z: Float, layout: CityMapLayout) -> SIMD3<Float> {
        let e: Float = 0.08
        let hL = terrainHeight(x: x - e, z: z, layout: layout)
        let hR = terrainHeight(x: x + e, z: z, layout: layout)
        let hD = terrainHeight(x: x, z: z - e, layout: layout)
        let hU = terrainHeight(x: x, z: z + e, layout: layout)
        return simd_normalize(SIMD3<Float>(hL - hR, 2.0 * e, hD - hU))
    }

    /// Detailed rolling terrain mesh around the settlement, smoothly colouring
    /// the built-up ground and exposed slopes. Replaces the old flat plane.
    static func addTerrain(_ mb: inout CityMeshBuilder, layout: CityMapLayout, wb: Int, season: CitySeason, seasonStrength: Float) {
        let extent = terrainExtent(layout)
        let gridN = 132
        let step = 2.0 * extent / Float(gridN)
        let g = gridN + 1
        var heights = [Float](repeating: 0, count: g * g)
        for iz in 0...gridN {
            let z = -extent + Float(iz) * step
            for ix in 0...gridN {
                let x = -extent + Float(ix) * step
                heights[iz * g + ix] = terrainHeight(x: x, z: z, layout: layout)
            }
        }
        let groundBase = seasonalGround(biomeGround(layout.biome), biome: layout.biome, season: season, strength: seasonStrength)
        let patchC = seasonalGround(biomePatch(layout.biome), biome: layout.biome, season: season, strength: seasonStrength)
        let dirtC = seasonalGround(cityDiscColor(layout.biome, wb: wb), biome: layout.biome, season: season, strength: seasonStrength)
        let outerDirt = cityMix(groundBase, dirtC, 0.58)
        let exposedC = cityMix(cityRGB(0.34, 0.31, 0.27), patchC, 0.25)
        let se = layout.builtExtentFraction
        let outerScale = 1.16 * se
        let innerScale = 1.07 * se

        func normalAt(_ ix: Int, _ iz: Int) -> SIMD3<Float> {
            let xm = max(ix - 1, 0), xp = min(ix + 1, gridN)
            let zm = max(iz - 1, 0), zp = min(iz + 1, gridN)
            let hL = heights[iz * g + xm], hR = heights[iz * g + xp]
            let hD = heights[zm * g + ix], hU = heights[zp * g + ix]
            let dX = (hR - hL) / max(step * Float(xp - xm), 0.0001)
            let dZ = (hU - hD) / max(step * Float(zp - zm), 0.0001)
            return simd_normalize(SIMD3<Float>(-dX, 1, -dZ))
        }
        func colorAt(_ x: Float, _ z: Float, _ ny: Float) -> SIMD3<Float> {
            let pv = sinf(x * 0.37 + z * 0.21 + 1.3) * 0.5 + 0.5
            var c = cityMix(groundBase, patchC, 0.18 + 0.30 * pv)
            if layout.footprintContains(x, z, scale: outerScale) {
                if layout.footprintContains(x, z, scale: innerScale) {
                    c = cityMix(c, dirtC, 0.88)
                } else {
                    c = cityMix(c, outerDirt, 0.72)
                }
            }
            let slope = clampf(1.0 - ny, 0, 1)
            if slope > 0.015 {
                c = cityMix(c, exposedC, clampf(slope * 2.4, 0, 0.55))
            }
            let micro = cityHash(x * 0.61 + 4.2, z * 0.53 + 1.9)
            c = cityShade(c, 0.94 + 0.12 * micro)
            return c
        }
        var normals = [SIMD3<Float>](repeating: SIMD3<Float>(0, 1, 0), count: g * g)
        var colors = [SIMD3<Float>](repeating: groundBase, count: g * g)
        for iz in 0...gridN {
            let z = -extent + Float(iz) * step
            for ix in 0...gridN {
                let x = -extent + Float(ix) * step
                let ni = iz * g + ix
                let n = normalAt(ix, iz)
                normals[ni] = n
                colors[ni] = colorAt(x, z, n.y)
            }
        }
        for iz in 0..<gridN {
            let z0 = -extent + Float(iz) * step
            let z1 = z0 + step
            for ix in 0..<gridN {
                let x0 = -extent + Float(ix) * step
                let x1 = x0 + step
                let i00 = iz * g + ix
                let i10 = iz * g + (ix + 1)
                let i11 = (iz + 1) * g + (ix + 1)
                let i01 = (iz + 1) * g + ix
                let A = SIMD3<Float>(x0, heights[i00], z0)
                let B = SIMD3<Float>(x1, heights[i10], z0)
                let C = SIMD3<Float>(x1, heights[i11], z1)
                let D = SIMD3<Float>(x0, heights[i01], z1)
                let cA = SIMD4<Float>(colors[i00].x, colors[i00].y, colors[i00].z, 0)
                let cB = SIMD4<Float>(colors[i10].x, colors[i10].y, colors[i10].z, 0)
                let cC = SIMD4<Float>(colors[i11].x, colors[i11].y, colors[i11].z, 0)
                let cD = SIMD4<Float>(colors[i01].x, colors[i01].y, colors[i01].z, 0)
                // Upward-facing winding: D -> C -> B, D -> B -> A.
                mb.v(D, normals[i01], cD); mb.v(C, normals[i11], cC); mb.v(B, normals[i10], cB)
                mb.v(D, normals[i01], cD); mb.v(B, normals[i10], cB); mb.v(A, normals[i00], cA)
            }
        }
    }

    static func buildStatic(layout: CityMapLayout, development: Double, buckets: [UInt8], oldBuckets: [UInt8], changeTimes: [Double], now: Double, trade: Float = 0.35, season: CitySeason = .summer, seasonStrength: Float = 0.5, population: Double? = nil) -> [CitySceneVertex] {
        let wb = bucket(for: Int(floor(development)))
        var mb = CityMeshBuilder(capacity: 360_000)

        // Far countryside out to the haze (kept as a low base so the detailed
        // rolling terrain around the settlement sits above it).
        let groundBase = seasonalGround(biomeGround(layout.biome), biome: layout.biome, season: season, strength: seasonStrength)
        let groundHalf: Float = 260.0
        mb.box(cx: (layout.minX + layout.maxX) * 0.5, cz: (layout.minZ + layout.maxZ) * 0.5, y0: -0.14, y1: -0.004, w: groundHalf * 2, d: groundHalf * 2, side: groundBase, top: groundBase)

        // Detailed uneven terrain around the city: rolling grassland, hills and
        // slopes, with the settled ground and exposed rock tinted into the mesh.
        addTerrain(&mb, layout: layout, wb: wb, season: season, seasonStrength: seasonStrength)
        let padGroundC = seasonalGround(cityDiscColor(layout.biome, wb: wb), biome: layout.biome, season: season, strength: seasonStrength)

        // Streets, lanes and old village pathways.
        for s in layout.streets {
            addStreet(&mb, street: s, development: development, settlement: layout.settlementClass,
                      season: season, seasonStrength: seasonStrength, biome: layout.biome,
                      population: population ?? layout.population, layout: layout)
        }

        // Waterfront base, quay and fishing quarter.
        let winfo = waterInfo(layout, bucket: wb)
        if let winfo = winfo {
            addWaterfront(&mb, layout: layout, winfo: winfo, wb: wb, development: development, trade: trade, season: season, seasonStrength: seasonStrength, population: population)
        }

        // Countryside: forests, mountains, ice ridges, rocks and grass around the town.
        addEnvironment(&mb, layout: layout, winfo: winfo, wb: wb, season: season, seasonStrength: seasonStrength)

        // Farm fields around a village/town (progressively fewer as it grows).
        addFarms(&mb, layout: layout, development: development, season: season, seasonStrength: seasonStrength)

        // Buildings.
        var airportReady = false
        if let first = layout.airportBlocks.first, first < layout.blocks.count {
            airportReady = true
            for idx in layout.airportBlocks where idx < layout.blocks.count {
                if CityMapLayout.styleEra(for: layout.blocks[idx], development: development, foundingEra: layout.foundingEra) < 10 { airportReady = false; break }
            }
        }
        for (i, block) in layout.blocks.enumerated() {
            let se = CityMapLayout.styleEra(for: block, development: development, foundingEra: layout.foundingEra)
            let b = i < buckets.count ? Int(buckets[i]) : bucket(for: se)
            var h: Float = 1.0
            if i < changeTimes.count, changeTimes[i] > 0 {
                let t = Float((now - changeTimes[i]) / transitionDur)
                if t < 1.0 {
                    let c = max(0, 1.0 - max(0, t))
                    let e = 1.0 - c * c * c
                    h = 0.10 + 0.90 * e
                }
            }
            let stationHere = block.transport == 1 && layout.stationBlock == i && se >= 9
            let airportHere = block.transport == 2 && airportReady
            let start = mb.vertices.count
            let baseY: Float = terrainHeight(x: block.x, z: block.z, layout: layout) + 0.014
            // Level terrace / foundation pad under the parcel, anchoring buildings
            // into hillside terrain so nothing floats or gets buried on slopes.
            let padSide = cityMix(CityPalette.stoneDark, padGroundC, 0.42)
            mb.box(cx: 0, cz: 0, y0: baseY - 0.55, y1: baseY - 0.001,
                   w: block.halfW * 2 + 0.020, d: block.halfD * 2 + 0.020,
                   side: padSide, top: cityShade(padGroundC, 0.88))
            if stationHere {
                addStationLocal(&mb, layout: layout, block: block, se: se, h: h, baseY: baseY)
            } else if airportHere {
                addAirportLocal(&mb, block: block, h: h, baseY: baseY)
            } else if block.transport == 2 {
                // Open airfield land until the age of flight.
            } else {
                addBlock(&mb, block: block, cx: 0, cz: 0, hw: block.halfW, hd: block.halfD, baseY: baseY, b: b, se: se, h: h, trade: trade, season: season, seasonStrength: seasonStrength, settlement: layout.settlementClass)
            }
            if mb.vertices.count > start {
                transformRange(&mb, from: start, yaw: block.yaw, tx: block.x, tz: block.z)
            }
        }
        return mb.vertices
    }

    /// Rotates every vertex added since `start` around Y by `yaw` and moves it to
    /// (tx, tz). Lets all the axis-aligned building models be reused on parcels
    /// that sit at any angle to the streets.
    static func transformRange(_ mb: inout CityMeshBuilder, from start: Int, yaw: Float, tx: Float, tz: Float, ty: Float = 0) {
        let c = cosf(yaw), s = sinf(yaw)
        var i = start
        while i < mb.vertices.count {
            var v = mb.vertices[i]
            let px = v.pos.x, pz = v.pos.z
            v.pos = SIMD4<Float>(px * c + pz * s + tx, v.pos.y + ty, -px * s + pz * c + tz, 1)
            let nx = v.normal.x, nz = v.normal.z
            v.normal = SIMD4<Float>(nx * c + nz * s, v.normal.y, -nx * s + nz * c, 0)
            mb.vertices[i] = v
            i += 1
        }
    }

    // MARK: Streets — mud tracks, cobbles and asphalt

    /// How road-like a settlement's lanes should look: 0 = simple single-person
    /// footpath (small Stone Age village), 1 = full engineered road. Both
    /// population growth and era advancement move the value toward 1.
    static func pathRoadness(development: Double, settlement: SettlementClass, population: Double) -> Float {
        let eraP = clampf(Float((development - 0.5) / 8.5), 0, 1)
        let popP = clampf(Float((population - 120.0) / 680.0), 0, 1)
        let classP: Float = settlement == .village ? 0.0 : (settlement == .town ? 0.78 : 1.0)
        return clampf(max(max(eraP, popP), classP), 0, 1)
    }

    /// Visual width multiplier of a street's centreline, shared with the
    /// pedestrian agents so people actually walk on the drawn path/road.
    static func streetVisualWidthScale(_ street: CityStreet, development: Double,
                                       settlement: SettlementClass, population: Double) -> Float {
        let roadness = pathRoadness(development: development, settlement: settlement, population: population)
        if settlement == .village {
            return 0.32 + 0.52 * roadness
        }
        return settlement == .town ? 0.84 : 1.0
    }

    static func addStreet(_ mb: inout CityMeshBuilder, street: CityStreet, development: Double,
                          settlement: SettlementClass = .city, season: CitySeason = .summer, seasonStrength: Float = 0.5,
                          biome: Biome = .grassland, population: Double = 800,
                          layout: CityMapLayout? = nil) {
        let pts = street.points
        let n = pts.count
        guard n >= 2 else { return }
        let closed = street.closed
        let segs = closed ? n : n - 1
        let level = street.surfaceLevel(development: development)
        var normals = [SIMD2<Float>](repeating: SIMD2<Float>(0, 1), count: n)
        for i in 0..<n {
            var t = SIMD2<Float>(0, 1)
            if closed {
                let d = pts[(i + 1) % n] - pts[(i - 1 + n) % n]
                if simd_length(d) > 0.0001 { t = simd_normalize(d) }
            } else if i == 0 {
                let d = pts[1] - pts[0]
                if simd_length(d) > 0.0001 { t = simd_normalize(d) }
            } else if i == n - 1 {
                let d = pts[n - 1] - pts[n - 2]
                if simd_length(d) > 0.0001 { t = simd_normalize(d) }
            } else {
                let d = pts[i + 1] - pts[i - 1]
                if simd_length(d) > 0.0001 { t = simd_normalize(d) }
            }
            normals[i] = SIMD2<Float>(-t.y, t.x)
        }
        let topC: SIMD3<Float>
        let edgeC: SIMD3<Float>
        if level == 0 {
            // Mud: worn pale centre, darker churned edges.
            topC = street.kind >= 2 ? cityRGB(0.42, 0.35, 0.25) : cityRGB(0.39, 0.32, 0.23)
            edgeC = cityRGB(0.31, 0.26, 0.19)
        } else if level == 1 {
            topC = street.kind >= 2 ? cityRGB(0.50, 0.47, 0.42) : cityRGB(0.45, 0.42, 0.37)
            edgeC = cityRGB(0.34, 0.32, 0.29)
        } else {
            topC = street.kind >= 2 || street.kind == 4 ? cityRGB(0.17, 0.18, 0.20) : cityRGB(0.21, 0.22, 0.24)
            edgeC = cityRGB(0.40, 0.40, 0.38)
        }
        let yTop: Float = 0.012
        let yEdge: Float = 0.009
        let upN = SIMD3<Float>(0, 1, 0)
        let roadness = Self.pathRoadness(development: development, settlement: settlement, population: population)
        let settlementWidth: Float = settlement == .village ? (0.32 + 0.52 * roadness) : (settlement == .town ? 0.84 : 1.0)
        // Small Stone Age villages get simple single-person footpaths: a narrow
        // dusty trail blended into the verge, no ruts or road shoulders. As the
        // village grows or the era advances the path widens and gains a worn
        // centre/ruts, and once it is large enough (or reaches a cobbled/paved
        // era) it is drawn as a proper road.
        let pathway = settlement == .village && level == 0 && roadness < 0.80
        let pathness = pathway ? clampf(1.0 - roadness / 0.80, 0, 1) : 0
        func emitRibbon(widthScale: Float, y: Float, color: SIMD3<Float>, wobble: Bool, offset: Float = 0, varies: Bool = false) {
            let seedA = street.variant * 9.3 + Float(street.kind) * 1.7 + street.length * 0.37
            func vertexAt(_ i: Int, _ side: Float) -> (pos: SIMD3<Float>, normal: SIMD3<Float>) {
                var w = street.width * settlementWidth * widthScale * 0.5
                if wobble {
                    let h1 = cityHash(Float(i) * 0.61 + seedA, side * 1.9 + 0.7)
                    let h2 = cityHash(Float(i) * 1.13 - seedA, side * 2.7 + 3.1)
                    w *= 0.62 + 0.48 * h1 + 0.26 * h2
                }
                let off = offset * street.width * settlementWidth
                let p = pts[i] + normals[i] * (off + side * w)
                if let lay = layout {
                    let h = terrainHeight(x: p.x, z: p.y, layout: lay)
                    let nrm = terrainNormal(x: p.x, z: p.y, layout: lay)
                    return (SIMD3<Float>(p.x, h + y, p.y), nrm)
                }
                return (SIMD3<Float>(p.x, y, p.y), upN)
            }
            for s in 0..<segs {
                let i0 = s, i1 = (s + 1) % n
                let va = vertexAt(i0, -1), vb = vertexAt(i0, 1)
                let vc = vertexAt(i1, 1), vd = vertexAt(i1, -1)
                var cq = color
                if varies {
                    let hv = cityHash(seedA + Float(s) * 0.71, Float(street.kind) * 0.33 + 2.7)
                    let f = 0.88 + 0.22 * hv
                    cq = cityShade(color, f)
                }
                let col4 = SIMD4<Float>(cq.x, cq.y, cq.z, 0)
                mb.v(va.pos, va.normal, col4); mb.v(vb.pos, vb.normal, col4); mb.v(vc.pos, vc.normal, col4)
                mb.v(va.pos, va.normal, col4); mb.v(vc.pos, vc.normal, col4); mb.v(vd.pos, vd.normal, col4)
            }
        }
        if pathway {
            let groundC = seasonalGround(biomeGround(biome), biome: biome, season: season, strength: seasonStrength)
            // Light trodden-earth trail rather than a dark churned mud road.
            let baseEarth = level == 0 ? cityRGB(0.45, 0.39, 0.30) : cityRGB(0.43, 0.39, 0.33)
            let blend: Float = season == .winter
                ? (0.36 + 0.22 * seasonStrength)
                : (0.24 + 0.24 * pathness)
            let pathTop = cityMix(baseEarth, groundC, blend)
            let edgeStrength: Float = 0.16 + 0.24 * (1.0 - pathness)
            let pathEdge = cityMix(cityMix(pathTop, cityRGB(0.27, 0.23, 0.17), edgeStrength),
                                   groundC, season == .winter ? 0.28 : (0.08 + 0.16 * pathness))
            let vergeC = cityMix(groundC, pathEdge, 0.10 + 0.14 * (1.0 - pathness))
            // Soft irregular verge, the narrow earth trail (patchy along its length),
            // and only a faint trodden centre; wheel ruts fade in only once the
            // village grows into a lane/road.
            emitRibbon(widthScale: 1.45, y: yEdge - 0.0012, color: vergeC, wobble: true, varies: true)
            emitRibbon(widthScale: 1.08, y: yEdge, color: pathEdge, wobble: true, varies: true)
            emitRibbon(widthScale: 1.00, y: yTop, color: pathTop, wobble: true, varies: true)
            if roadness > 0.10 {
                let wear = 0.35 + 0.45 * roadness
                emitRibbon(widthScale: 0.42 + 0.12 * roadness, y: yTop + 0.0006,
                           color: cityMix(pathTop, cityShade(pathTop, 1.10), wear), wobble: true, varies: true)
            } else {
                emitRibbon(widthScale: 0.34, y: yTop + 0.0005,
                           color: cityMix(pathTop, cityShade(pathTop, 1.06), 0.35), wobble: true, varies: true)
            }
            if roadness > 0.35 {
                let rutC = cityMix(pathTop, cityShade(pathTop, 0.88), 0.5 + 0.5 * roadness)
                emitRibbon(widthScale: 0.09, y: yTop + 0.0004, color: rutC, wobble: true, offset: -0.24, varies: true)
                emitRibbon(widthScale: 0.09, y: yTop + 0.0004, color: rutC, wobble: true, offset: 0.24, varies: true)
            }
        } else if level == 0 {
            emitRibbon(widthScale: 1.34, y: yEdge, color: edgeC, wobble: true)
            emitRibbon(widthScale: 1.02, y: yTop, color: topC, wobble: true)
            if street.width * settlementWidth >= 0.15 {
                emitRibbon(widthScale: 0.34, y: yTop + 0.0008, color: cityShade(topC, 1.08), wobble: true)
            }
        } else {
            let shoulder: Float = level >= 2 ? (street.kind >= 2 || street.kind == 4 ? 1.42 : 1.30) : 1.26
            emitRibbon(widthScale: shoulder, y: yEdge, color: edgeC, wobble: settlement == .town)
            emitRibbon(widthScale: 1.0, y: yTop, color: topC, wobble: settlement == .town)
        }
        // Lane markings on paved main roads once motor traffic is close.
        if !pathway && level >= 2 && development >= 8.4 && (street.kind == 2 || street.kind == 4) && street.width * settlementWidth >= 0.14 {
            let markC = SIMD4<Float>(0.90, 0.88, 0.74, 0.05)
            let spacing: Float = 0.42, dash: Float = 0.17
            var dist: Float = 0.12
            let total = street.length
            while dist + dash < total - 0.08 {
                if street.kind == 4 && (dist < 0.28 || dist > total - 0.38) { dist += spacing; continue }
                let s0 = street.sample(dist / total), s1 = street.sample((dist + dash) / total)
                let n0 = SIMD2<Float>(-s0.tangent.y, s0.tangent.x), n1 = SIMD2<Float>(-s1.tangent.y, s1.tangent.x)
                let hw: Float = 0.011
                func markY(_ px: Float, _ pz: Float) -> Float {
                    (layout.map { terrainHeight(x: px, z: pz, layout: $0) } ?? 0) + yTop + 0.0014
                }
                let ax = s0.pos.x - n0.x * hw, az = s0.pos.y - n0.y * hw
                let bx = s0.pos.x + n0.x * hw, bz = s0.pos.y + n0.y * hw
                let cx = s1.pos.x + n1.x * hw, cz = s1.pos.y + n1.y * hw
                let dx = s1.pos.x - n1.x * hw, dz = s1.pos.y - n1.y * hw
                let a = SIMD3<Float>(ax, markY(ax, az), az)
                let b = SIMD3<Float>(bx, markY(bx, bz), bz)
                let c = SIMD3<Float>(cx, markY(cx, cz), cz)
                let d = SIMD3<Float>(dx, markY(dx, dz), dz)
                mb.quad(a, b, c, d, upN, markC)
                dist += spacing
            }
        }
        // Electric street lamps along the principal paved roads once electricity
        // has arrived. Their warm lamp heads are emissive and light up at night.
        if !pathway && level >= 2 && development >= 9.6 && (street.kind == 2 || street.kind == 4) {
            let total = street.length
            var dist: Float = 0.55
            var side: Float = 1
            while dist < total - 0.2 {
                let sp = street.sample(dist / total)
                let nn = SIMD2<Float>(-sp.tangent.y, sp.tangent.x)
                let px = sp.pos.x + nn.x * side * (street.width * settlementWidth * 0.5 + 0.075)
                let pz = sp.pos.y + nn.y * side * (street.width * settlementWidth * 0.5 + 0.075)
                let lampBase = (layout.map { terrainHeight(x: px, z: pz, layout: $0) } ?? 0) + 0.014
                mb.box(cx: px, cz: pz, y0: lampBase, y1: lampBase + 0.154, w: 0.014, d: 0.014, side: CityPalette.asphalt, top: CityPalette.asphalt)
                mb.box(cx: px, cz: pz, y0: lampBase + 0.154, y1: lampBase + 0.180, w: 0.034, d: 0.034, side: cityRGB(1.0, 0.86, 0.58), top: cityRGB(1.0, 0.90, 0.66), emissive: 1.15)
                dist += 1.55
                side = -side
            }
        }
    }

    // MARK: Block dispatch

    static func addBlock(_ mb: inout CityMeshBuilder, block: CityBlock, cx: Float, cz: Float, hw: Float, hd: Float, baseY: Float, b: Int, se: Int, h: Float, trade: Float = 0.35, season: CitySeason = .summer, seasonStrength: Float = 0.5, settlement: SettlementClass = .city) {
        switch block.kind {
        case .dwellings: addDwellings(&mb, block: block, cx: cx, cz: cz, hw: hw, hd: hd, baseY: baseY, b: b, se: se, h: h)
        case .market: addMarket(&mb, block: block, cx: cx, cz: cz, hw: hw, hd: hd, baseY: baseY, b: b, h: h, era: se, trade: trade)
        case .civic: addCivic(&mb, block: block, cx: cx, cz: cz, hw: hw, hd: hd, baseY: baseY, b: b, h: h)
        case .temple: addTemple(&mb, block: block, cx: cx, cz: cz, hw: hw, hd: hd, baseY: baseY, b: b, h: h)
        case .workshop: addWorkshop(&mb, block: block, cx: cx, cz: cz, hw: hw, hd: hd, baseY: baseY, b: b, h: h)
        case .park: addPark(&mb, block: block, cx: cx, cz: cz, hw: hw, hd: hd, baseY: baseY, h: h, season: season, seasonStrength: seasonStrength)
        case .plaza: addPlaza(&mb, block: block, cx: cx, cz: cz, hw: hw, hd: hd, baseY: baseY, h: h, season: season, seasonStrength: seasonStrength, settlement: settlement)
        case .landmark: addLandmark(&mb, block: block, cx: cx, cz: cz, hw: hw, hd: hd, baseY: baseY, b: b, h: h)
        }
    }

    // MARK: House shell helper

    static func addHouseShell(_ mb: inout CityMeshBuilder, cx: Float, cz: Float, hw: Float, hd: Float, baseY: Float, wallH: Float, wall: SIMD3<Float>, roofCol: SIMD3<Float>, roofType: Int, roofH: Float, ridgeAlongX: Bool, band: SIMD3<Float>? = nil, emissive: Float = 0) {
        let w = hw * 2, d = hd * 2
        let hv = cityHash(cx * 5.3 + Float(bitPattern: UInt32(truncatingIfNeeded: Int64(wallH * 1024))) * 0.017, cz * 3.7 + 1.9)
        // Weathered stone plinth/foundation, slightly proud of the wall so the
        // building looks grounded instead of sitting on the ground as a flat box.
        let plinthH = min(0.018, wallH * 0.22)
        let plinthC = cityMix(CityPalette.stoneDark, CityPalette.stone, 0.30 + 0.35 * hv)
        mb.box(cx: cx, cz: cz, y0: baseY, y1: baseY + plinthH, w: w + 0.020, d: d + 0.020, side: plinthC, top: plinthC)
        mb.box(cx: cx, cz: cz, y0: baseY + plinthH, y1: baseY + wallH, w: w, d: d, side: wall, emissive: emissive)
        // Thin damp/weathering band just above the plinth.
        mb.box(cx: cx, cz: cz, y0: baseY + plinthH, y1: baseY + plinthH + min(0.010, wallH * 0.12), w: w + 0.004, d: d + 0.004, side: cityShade(wall, 0.82), emissive: emissive)
        if let band = band {
            mb.box(cx: cx, cz: cz, y0: baseY + wallH * 0.42, y1: baseY + wallH * 0.54, w: w + 0.008, d: d + 0.008, side: band, top: band)
        }
        let roofC = cityShade(roofCol, 0.94 + 0.12 * hv)
        switch roofType {
        case 0:
            mb.box(cx: cx, cz: cz, y0: baseY + wallH, y1: baseY + wallH + 0.012, w: w + 0.030, d: d + 0.030, side: cityShade(wall, 0.74), top: roofC)
            if roofH > 0.01 {
                mb.box(cx: cx, cz: cz, y0: baseY + wallH + 0.012, y1: baseY + wallH + roofH + 0.03, w: w * 0.58, d: d * 0.58, side: cityShade(wall, 0.90), top: cityShade(roofC, 1.08))
            }
        case 1:
            let over: Float = 0.042
            // Eave shadow board and fascia under the overhanging roof.
            mb.box(cx: cx, cz: cz, y0: baseY + wallH - 0.009, y1: baseY + wallH + 0.003, w: w + over * 1.7, d: d + over * 1.7, side: cityShade(wall, 0.60), top: cityShade(roofC, 0.72))
            mb.gable(cx: cx, cz: cz, baseY: baseY + wallH + 0.002, w: w + over * 2, d: d + over * 2, h: roofH, ridgeAlongX: ridgeAlongX, roof: roofC, gableColor: cityShade(wall, 0.96))
            // Ridge cap tiles running along the ridge.
            let ridgeW: Float = ridgeAlongX ? w + over * 2 + 0.004 : 0.030
            let ridgeD: Float = ridgeAlongX ? 0.030 : d + over * 2 + 0.004
            mb.box(cx: cx, cz: cz, y0: baseY + wallH + roofH - 0.006, y1: baseY + wallH + roofH + 0.010, w: ridgeW, d: ridgeD, side: cityShade(roofC, 0.76), top: cityShade(roofC, 0.88))
        default:
            mb.box(cx: cx, cz: cz, y0: baseY + wallH - 0.006, y1: baseY + wallH + 0.010, w: w + 0.050, d: d + 0.050, side: cityShade(wall, 0.62), top: cityShade(roofC, 0.78))
            mb.pyramid(cx: cx, cz: cz, baseY: baseY + wallH + 0.004, w: w + 0.050, d: d + 0.050, h: roofH, roof: roofC)
        }
    }

    // MARK: Dwellings — huts, tents, cottages, townhouses, terraces, apartments, towers

    static func addDwellings(_ mb: inout CityMeshBuilder, block: CityBlock, cx: Float, cz: Float, hw: Float, hd: Float, baseY: Float, b: Int, se: Int, h: Float) {
        let v = block.variant, t = block.tint, r = block.richness
        let qw = hw * 0.42, qd = hd * 0.40
        let barkDark = cityRGB(0.24, 0.17, 0.11)
        let timber = cityRGB(0.22, 0.15, 0.09)

        // Asymmetric, jittered lot positions inside the parcel. The four quadrants
        // are not equally spaced, equally sized or mirror images.
        func lot(_ ix: Int, _ iz: Int, _ k: Int) -> (x: Float, z: Float) {
            let sx: Float = (ix == 0 ? -1 : 1) * (0.34 + 0.16 * cityHash(v + Float(k) * 1.7, t + 0.4))
            let sz: Float = (iz == 0 ? -1 : 1) * (0.30 + 0.16 * cityHash(v + Float(k) * 2.3, t + 1.1))
            let jx = (cityHash(v + Float(k) * 3.1, t + 2.7) - 0.5) * hw * 0.22
            let jz = (cityHash(v + Float(k) * 4.7, t + 3.9) - 0.5) * hd * 0.20
            return (cx + sx * hw + jx, cz + sz * hd + jz)
        }
        func addWindow(_ x: Float, _ z: Float, _ y: Float, _ w: Float, _ hh: Float, faceZ: Float, lit: Bool = false) {
            let fz = z + faceZ * 0.007
            // Dark glazing, with a soft warm glow rather than a flat bright panel.
            mb.box(cx: x, cz: fz, y0: y, y1: y + hh, w: w, d: 0.010,
                   side: lit ? cityMix(CityPalette.glassDark, CityPalette.glassWarm, 0.72) : CityPalette.glassDark,
                   emissive: lit ? 0.22 : 0)
            // Weathered stone/plaster surround: sill, lintel and jambs.
            let frameC = cityMix(CityPalette.stoneLight, CityPalette.plasterCream,
                                 cityHash(x * 3.1, z * 5.7 + y * 9.3))
            let tfz = fz + faceZ * 0.002
            mb.box(cx: x, cz: tfz, y0: y - 0.007, y1: y - 0.001, w: w * 1.24, d: 0.014,
                   side: cityShade(frameC, 0.90), top: cityShade(frameC, 1.04))
            mb.box(cx: x, cz: tfz, y0: y + hh, y1: y + hh + 0.007, w: w * 1.20, d: 0.014,
                   side: cityShade(frameC, 0.86))
            for sx in [Float(-1), Float(1)] {
                mb.box(cx: x + sx * (w * 0.5 + 0.004), cz: tfz, y0: y, y1: y + hh, w: 0.008, d: 0.014,
                       side: cityShade(frameC, 0.92))
            }
            // Timber mullions: centre vertical and a transom.
            let mull = cityMix(frameC, CityPalette.woodDark, 0.48)
            mb.box(cx: x, cz: fz + faceZ * 0.003, y0: y, y1: y + hh, w: 0.005, d: 0.012, side: mull)
            mb.box(cx: x, cz: fz + faceZ * 0.003, y0: y + hh * 0.52, y1: y + hh * 0.52 + 0.004, w: w * 0.96, d: 0.012, side: mull)
            // Wooden shutters on some windows (varied per house/opening).
            if cityHash(x * 7.3 + 1.1, z * 5.1 + y * 13.0) > 0.58 {
                let shC = cityMix(CityPalette.woodDark, CityPalette.wood, 0.42)
                for sx in [Float(-1), Float(1)] {
                    mb.box(cx: x + sx * (w * 0.5 + w * 0.22 + 0.006), cz: fz + faceZ * 0.002,
                           y0: y + 0.002, y1: y + hh - 0.002, w: w * 0.40, d: 0.008,
                           side: shC, top: cityShade(shC, 1.08))
                }
            }
        }
        func addDoor(_ x: Float, _ z: Float, wallH: Float, faceZ: Float, color: SIMD3<Float> = CityPalette.woodDark) {
            let dh = min(wallH * 0.55, 0.060 * h)
            let fz = z + faceZ * 0.007
            // Stone threshold step, slightly proud of the wall.
            mb.box(cx: x, cz: z + faceZ * 0.022, y0: baseY, y1: baseY + 0.012, w: 0.052, d: 0.036,
                   side: CityPalette.stoneDark, top: CityPalette.stone)
            // Planked timber door leaf.
            mb.box(cx: x, cz: fz, y0: baseY + 0.010, y1: baseY + dh, w: 0.036, d: 0.010, side: color)
            // Timber frame and lintel.
            let frameC = cityMix(CityPalette.wood, color, 0.35)
            for sx in [Float(-1), Float(1)] {
                mb.box(cx: x + sx * 0.021, cz: fz + faceZ * 0.001, y0: baseY + 0.010, y1: baseY + dh,
                       w: 0.007, d: 0.013, side: frameC)
            }
            mb.box(cx: x, cz: fz + faceZ * 0.001, y0: baseY + dh, y1: baseY + dh + 0.008,
                   w: 0.052, d: 0.014, side: frameC)
            // Iron handle and door planks.
            mb.box(cx: x + 0.010, cz: fz + faceZ * 0.006, y0: baseY + dh * 0.46,
                   y1: baseY + dh * 0.50, w: 0.006, d: 0.006, side: cityRGB(0.24, 0.22, 0.19))
            for px in [Float(-0.009), 0.009] {
                mb.box(cx: x + px, cz: fz + faceZ * 0.004, y0: baseY + 0.012, y1: baseY + dh - 0.003,
                       w: 0.002, d: 0.004, side: cityShade(color, 0.72))
            }
        }
        func addChimney(_ x: Float, _ z: Float, y: Float, hgt: Float, color: SIMD3<Float> = CityPalette.brickDark) {
            mb.box(cx: x, cz: z, y0: y, y1: y + hgt, w: 0.030, d: 0.030, side: color)
            mb.box(cx: x, cz: z, y0: y + hgt, y1: y + hgt + 0.008, w: 0.038, d: 0.038, side: CityPalette.stoneDark)
        }

        // Camp fire in the oldest shared yard (one warm light before electricity).
        if b == 0 && r < 0.62 {
            mb.disc(cx: 0, cz: 0, y: baseY + 0.003, rx: 0.060, rz: 0.060, segments: 10, color: cityRGB(0.20, 0.18, 0.16))
            mb.box(cx: 0, cz: 0, y0: baseY + 0.004, y1: baseY + 0.022, w: 0.095, d: 0.024, side: CityPalette.woodDark)
            mb.box(cx: 0, cz: 0, y0: baseY + 0.004, y1: baseY + 0.022, w: 0.024, d: 0.095, side: CityPalette.woodDark)
            mb.cylinder(cx: 0, cz: 0, y0: baseY + 0.020, y1: baseY + 0.050, rBottom: 0.036, rTop: 0.004, segments: 7, side: cityRGB(1.0, 0.55, 0.16), top: cityRGB(1.0, 0.74, 0.30), capTop: false, emissive: 1.5)
            mb.cylinder(cx: 0, cz: 0, y0: baseY + 0.024, y1: baseY + 0.060, rBottom: 0.020, rTop: 0.003, segments: 6, side: cityRGB(1.0, 0.78, 0.34), top: cityRGB(1.0, 0.88, 0.52), capTop: false, emissive: 1.7)
        }

        switch b {
        case 0:
            // Ancient quarters: mud-brick huts, hide tents and flat-roofed adobe houses.
            for iz in 0..<2 {
                for ix in 0..<2 {
                    let k = ix + iz * 2
                    let skip = cityHash(v + Float(k) * 0.77, t + 3.3)
                    if (r < 0.22 && k == 3) || (r < 0.34 && skip < 0.18) { continue }
                    let qv = cityHash(v + Float(k) * 1.91, t + 0.37)
                    let lp = lot(ix, iz, k)
                    let qx = lp.x, qz = lp.z
                    let ww = qw * (0.82 + 0.17 * qv), wd = qd * (0.80 + 0.19 * cityHash(v + Float(k) * 2.7, t + 1.4))
                    let hutProb: Float = 0.23 + 0.42 * (1.0 - r)
                    let tentProb: Float = hutProb + 0.16 + 0.20 * (1.0 - r)
                    if qv < hutProb {
                        // Round wattle-and-daub hut with a low stone plinth and thick conical thatch.
                        let rad = min(ww, wd) * (0.78 + 0.08 * cityHash(t + Float(k), v + 2.2))
                        let wallH = (0.072 + 0.045 * cityHash(t + Float(k), v + 2.2)) * h
                        let wall = cityMix(CityPalette.mudWall, CityPalette.sandDark, qv * 2.0)
                        mb.cylinder(cx: qx, cz: qz, y0: baseY, y1: baseY + 0.018 * h, rBottom: rad * 1.08, rTop: rad * 1.04, segments: 10, side: CityPalette.stoneDark, capTop: false)
                        mb.cylinder(cx: qx, cz: qz, y0: baseY + 0.014 * h, y1: baseY + 0.014 * h + wallH, rBottom: rad, rTop: rad * 0.90, segments: 10, side: wall, capTop: false)
                        let roofH = (0.085 + 0.045 * cityHash(t + 1.3, Float(k) + 4.1)) * h
                        let thatchC = cityMix(CityPalette.thatch, CityPalette.thatchDark, cityHash(t, Float(k) + 7.1))
                        mb.cylinder(cx: qx, cz: qz, y0: baseY + 0.014 * h + wallH - 0.008 * h, y1: baseY + 0.014 * h + wallH - 0.001 * h, rBottom: rad * 1.24, rTop: rad * 1.16, segments: 10, side: cityShade(thatchC, 0.84), capTop: false)
                        mb.cylinder(cx: qx, cz: qz, y0: baseY + 0.014 * h + wallH - 0.004 * h, y1: baseY + 0.014 * h + wallH + roofH, rBottom: rad * 1.20, rTop: rad * 0.08, segments: 10, side: thatchC, capTop: true)
                        mb.cylinder(cx: qx, cz: qz, y0: baseY + 0.014 * h + wallH + roofH - 0.010 * h, y1: baseY + 0.014 * h + wallH + roofH + 0.012 * h, rBottom: 0.015 * h, rTop: 0.010 * h, segments: 6, side: CityPalette.black, capTop: true)
                        let doorA = v * 5.0 + Float(k) * 1.37
                        mb.box(cx: qx + cosf(doorA) * rad * 0.96, cz: qz + sinf(doorA) * rad * 0.96, y0: baseY, y1: baseY + wallH * 0.64, w: rad * 0.42, d: rad * 0.20, side: CityPalette.woodDark)
                    } else if qv < tentProb {
                        // Hide or canvas tent on a ridge pole, with pegs and a dark doorway.
                        let th = (0.100 + 0.050 * cityHash(t + 3.1, Float(k) + 0.9)) * h
                        let tw = ww * (1.62 + 0.28 * cityHash(v + Float(k), t + 2.0))
                        let td = wd * (1.58 + 0.26 * cityHash(v + Float(k) * 2.0, t + 3.0))
                        let fabric = cityMix(CityPalette.canvas, CityPalette.hide, cityHash(v + 4.4, Float(k) + 2.1))
                        let ridgeX = qv > 0.43
                        mb.gable(cx: qx, cz: qz, baseY: baseY + 0.004, w: tw, d: td, h: th, ridgeAlongX: ridgeX, roof: fabric, gableColor: cityShade(fabric, 0.85))
                        mb.box(cx: qx, cz: qz, y0: baseY + 0.004, y1: baseY + 0.012, w: tw * 1.01, d: td * 1.01, side: CityPalette.woodDark)
                        mb.cylinder(cx: qx, cz: qz, y0: baseY + th * 0.92, y1: baseY + th + 0.038 * h, rBottom: 0.006, rTop: 0.003, segments: 5, side: CityPalette.woodDark, capTop: false)
                        mb.box(cx: qx, cz: qz + (ridgeX ? td * 0.5 : 0), y0: baseY + 0.006, y1: baseY + th * 0.46, w: tw * 0.20, d: ridgeX ? 0.012 : td * 0.20, side: CityPalette.black)
                        for sx in [Float(-1), Float(1)] {
                            mb.box(cx: qx + sx * tw * 0.44, cz: qz, y0: baseY, y1: baseY + 0.010, w: 0.010, d: 0.010, side: timber)
                        }
                    } else {
                        // Flat-roofed adobe / stone house with parapet, roof beams and a dark doorway.
                        let wallH = (0.072 + 0.052 * cityHash(t + Float(k) * 2.1, v + 5.3)) * h
                        let wall = cityMix(cityMix(CityPalette.sand, CityPalette.sandDark, qv), CityPalette.stone, cityHash(t, Float(k)) * 0.4)
                        addHouseShell(&mb, cx: qx, cz: qz, hw: ww, hd: wd, baseY: baseY, wallH: wallH, wall: wall, roofCol: cityMix(CityPalette.clayRoof, CityPalette.sandDark, 0.45), roofType: 0, roofH: 0.022 * h, ridgeAlongX: true)
                        // Low parapet around the terrace roof.
                        let roofY = baseY + wallH + 0.022 * h
                        mb.box(cx: qx, cz: qz - wd * 0.92, y0: roofY, y1: roofY + 0.022 * h, w: ww * 1.86, d: 0.018, side: cityShade(wall, 0.90))
                        mb.box(cx: qx, cz: qz + wd * 0.92, y0: roofY, y1: roofY + 0.022 * h, w: ww * 1.86, d: 0.018, side: cityShade(wall, 0.90))
                        // Protruding roof beam ends on the street face.
                        let face: Float = iz == 0 ? -1.0 : 1.0
                        for bI in 0..<3 {
                            let bx = qx + (Float(bI) - 1.0) * ww * 0.62 + (qv - 0.5) * ww * 0.15
                            mb.box(cx: bx, cz: qz + face * (wd + 0.012), y0: roofY - 0.010 * h, y1: roofY + 0.006 * h, w: 0.018, d: 0.032, side: CityPalette.woodDark)
                        }
                        addDoor(qx + (cityHash(t, v + Float(k)) - 0.5) * ww * 0.55, qz + face * (wd - 0.003), wallH: wallH, faceZ: face)
                        if r > 0.45 { addWindow(qx + ww * 0.45, qz + face * (wd - 0.003), baseY + wallH * 0.50, ww * 0.30, wallH * 0.26, faceZ: face) }
                    }
                }
            }

        case 1:
            // Medieval: thatched cottages and jettied timber-framed townhouses, with visible beams.
            for iz in 0..<2 {
                for ix in 0..<2 {
                    let k = ix + iz * 2
                    let skip = cityHash(v + Float(k) * 1.13, t + 4.7)
                    if (r < 0.42 && k == 3) || (r < 0.34 && skip < 0.20) { continue }
                    let qv = cityHash(v + Float(k) * 2.37, t + 1.71)
                    let lp = lot(ix, iz, k)
                    let qx = lp.x, qz = lp.z
                    let ww = qw * (0.84 + 0.14 * qv), wd = qd * (0.84 + 0.15 * cityHash(v + Float(k) * 1.3, t + 2.6))
                    let face: Float = iz == 0 ? -1.0 : 1.0
                    if (r < 0.44 || qv < 0.18) && (k < 3) {
                        // Crooked thatched cottage with low eaves, chimney and timbered front.
                        let wallH = (0.080 + 0.040 * qv) * h
                        let wallC = cityMix(CityPalette.plasterCream, CityPalette.stone, qv)
                        addHouseShell(&mb, cx: qx, cz: qz, hw: ww * 1.05, hd: wd * 1.02, baseY: baseY, wallH: wallH, wall: wallC,
                                      roofCol: cityMix(CityPalette.thatch, CityPalette.thatchDark, qv * 0.7), roofType: 1,
                                      roofH: (0.105 + 0.040 * qv) * h, ridgeAlongX: iz == 0)
                        // Horizontal timber and corner posts.
                        mb.box(cx: qx, cz: qz + face * (wd * 1.02 + 0.004), y0: baseY + wallH * 0.48, y1: baseY + wallH * 0.56, w: ww * 2.10, d: 0.010, side: timber)
                        for pc in [Float(-0.92), 0.06] {
                            mb.box(cx: qx + ww * pc, cz: qz + face * (wd * 1.02 + 0.004), y0: baseY, y1: baseY + wallH, w: 0.016, d: 0.010, side: timber)
                        }
                        addDoor(qx - ww * 0.25, qz + face * (wd * 1.02 - 0.004), wallH: wallH, faceZ: face)
                        if qv > 0.30 { addWindow(qx + ww * 0.72, qz + face * (wd * 1.02 - 0.004), baseY + wallH * 0.28, ww * 0.34, wallH * 0.28, faceZ: face) }
                        if qv > 0.40 { addChimney(qx + ww * 0.55, qz - face * wd * 0.30, y: baseY + wallH + 0.060 * h, hgt: 0.070 * h, color: CityPalette.stoneDark) }
                    } else {
                        // Two-storey timber-framed townhouse with jettied upper floor.
                        let wallH = (0.125 + 0.055 * qv) * h
                        let walls = [CityPalette.plasterCream, CityPalette.plasterOchre, CityPalette.plasterRose, CityPalette.plasterBlue, CityPalette.stoneLight]
                        let wall = walls[(Int(cityHash(t + Float(k), v) * 5.0) + k) % walls.count]
                        let roofs = [CityPalette.roofRed, CityPalette.roofBrown, CityPalette.roofSlate]
                        let roof = roofs[(Int(qv * 3.0) + k) % roofs.count]
                        let jettyY = baseY + wallH * 0.56
                        mb.box(cx: qx, cz: qz, y0: baseY, y1: jettyY, w: ww * 2, d: wd * 2, side: cityShade(wall, 0.90))
                        mb.box(cx: qx, cz: qz, y0: jettyY, y1: baseY + wallH, w: ww * 2.10, d: wd * 2.04, side: wall)
                        mb.box(cx: qx, cz: qz, y0: jettyY - 0.014 * h, y1: jettyY + 0.006 * h, w: ww * 2.12, d: wd * 2.08, side: timber, top: timber)
                        mb.gable(cx: qx, cz: qz, baseY: baseY + wallH, w: ww * 2.12, d: wd * 2.08, h: (0.085 + 0.040 * qv) * h, ridgeAlongX: iz == 1, roof: roof, gableColor: wall)
                        // Timber frame on the street face: corner posts, mid rail and diagonal braces.
                        let frontZ = qz + face * (wd * 1.02 + 0.004)
                        for pc in [Float(-0.96), 0.04, 0.96] {
                            mb.box(cx: qx + ww * pc, cz: frontZ, y0: baseY, y1: baseY + wallH, w: 0.018, d: 0.010, side: timber)
                        }
                        mb.box(cx: qx, cz: frontZ, y0: baseY + wallH * 0.30, y1: baseY + wallH * 0.36, w: ww * 2.02, d: 0.010, side: timber)
                        for pc in [Float(-0.50), 0.50] {
                            mb.box(cx: qx + ww * pc, cz: qz + face * (wd * 1.02 - 0.004), y0: baseY + wallH * 0.06, y1: baseY + wallH * 0.28, w: ww * 0.40, d: 0.010, side: timber)
                        }
                        addDoor(qx - ww * 0.32, qz + face * (wd * 1.02 - 0.004), wallH: wallH, faceZ: face)
                        addWindow(qx + ww * 0.42, qz + face * (wd * 1.02 - 0.004), baseY + wallH * 0.62, ww * 0.42, wallH * 0.24, faceZ: face, lit: qv > 0.5)
                        if qv > 0.43 { addChimney(qx + ww * 0.46, qz - face * wd * 0.25, y: baseY + wallH + 0.050 * h, hgt: 0.080 * h) }
                    }
                }
            }

        case 2:
            // Renaissance / Age of Sail / Enlightenment: taller townhouses with
            // cornices, rows of framed windows, doors and mixed gable/hip roofs.
            for iz in 0..<2 {
                for ix in 0..<2 {
                    let k = ix + iz * 2
                    let skip = cityHash(v + Float(k) * 1.51, t + 8.3)
                    if (r < 0.34 && k == 3) || (r < 0.28 && skip < 0.20) { continue }
                    let qv = cityHash(v + Float(k) * 3.11, t + 2.63)
                    let lp = lot(ix, iz, k)
                    let qx = lp.x, qz = lp.z
                    let ww = qw * (0.86 + 0.12 * qv), wd = qd * (0.84 + 0.16 * cityHash(v + Float(k) * 1.7, t + 4.1))
                    let wallH = (0.135 + 0.085 * qv) * h
                    let walls = [CityPalette.plasterOchre, CityPalette.plasterCream, CityPalette.plasterRose, CityPalette.brick, CityPalette.plasterBlue, CityPalette.stone]
                    let wall = walls[(Int(cityHash(t + Float(k) * 1.3, v + 0.7) * 6.0) + k) % walls.count]
                    let roofs = [CityPalette.roofRed, CityPalette.roofBlue, CityPalette.roofSlate, CityPalette.roofBrown, CityPalette.terracotta]
                    let roof = roofs[(Int(qv * 5.0) + k + iz) % roofs.count]
                    let roofType = qv > 0.58 ? 2 : 1
                    addHouseShell(&mb, cx: qx, cz: qz, hw: ww, hd: wd, baseY: baseY, wallH: wallH, wall: wall,
                                  roofCol: roof, roofType: roofType, roofH: (0.062 + 0.042 * qv) * h,
                                  ridgeAlongX: iz == 1, band: CityPalette.stoneLight)
                    let face: Float = iz == 0 ? -1.0 : 1.0
                    // Cornice under the eaves.
                    mb.box(cx: qx, cz: qz, y0: baseY + wallH - 0.012 * h, y1: baseY + wallH, w: ww * 2.06, d: wd * 2.06, side: cityShade(wall, 0.82), top: CityPalette.stoneLight)
                    for fl in 0..<2 {
                        let wy = baseY + wallH * (0.30 + 0.36 * Float(fl))
                        let cols = ww > qw * 0.90 ? 2 : 1
                        for cw in 0..<cols {
                            let wx = qx + (cols == 1 ? 0.0 : (cw == 0 ? -ww * 0.46 : ww * 0.44)) + (qv - 0.5) * ww * 0.08
                            addWindow(wx, qz + face * (wd - 0.003), wy, ww * (cols == 1 ? 0.56 : 0.34), wallH * 0.19,
                                      faceZ: face, lit: cityHash(v + Float(fl + cw), t + Float(k)) > 0.62)
                        }
                    }
                    addDoor(qx + (cityHash(t + 1.7, v + Float(k)) - 0.5) * ww * 0.7, qz + face * (wd - 0.003), wallH: wallH, faceZ: face)
                    if qv > 0.32 { addChimney(qx + ww * 0.50, qz - face * wd * 0.30, y: baseY + wallH + 0.050 * h, hgt: 0.090 * h, color: cityMix(CityPalette.brickDark, CityPalette.stoneDark, qv)) }
                    // A small dormer on some roofs.
                    if qv > 0.62 && roofType == 1 {
                        let dz = qz - face * wd * 0.15
                        mb.box(cx: qx - ww * 0.28, cz: dz, y0: baseY + wallH + 0.010 * h, y1: baseY + wallH + 0.060 * h, w: ww * 0.44, d: wd * 0.54, side: wall)
                        mb.gable(cx: qx - ww * 0.28, cz: dz, baseY: baseY + wallH + 0.060 * h, w: ww * 0.46, d: wd * 0.56, h: 0.032 * h, ridgeAlongX: true, roof: roof, gableColor: wall)
                        addWindow(qx - ww * 0.28, dz + (wd * 0.54) * 0.5, baseY + wallH + 0.020 * h, ww * 0.22, 0.022 * h, faceZ: 1.0)
                    }
                }
            }

        case 3:
            // Industrial age: staggered rows of individual brick terraced houses
            // with their own door, windows, roof pitch and chimney.
            for row in 0..<2 {
                let face: Float = row == 0 ? -1.0 : 1.0
                let rowDepth = hd * (row == 0 ? 0.29 : 0.26)
                let rz = cz + face * hd * (row == 0 ? 0.44 : 0.51) + (cityHash(v + Float(row) * 2.7, t + 3.1) - 0.5) * hd * 0.06
                let units = row == 0 ? (4 + (r > 0.55 ? 1 : 0)) : (4 + (r > 0.35 ? 1 : 0))
                let span = hw * (row == 0 ? 1.80 : 1.66)
                let startX = cx - span * 0.5 + (cityHash(v + Float(row) * 3.3, t + 1.9) - 0.5) * hw * 0.16
                let uw = span / Float(units)
                for u in 0..<units {
                    let uv = cityHash(v + Float(row * 13 + u) * 1.9, t + 2.3 + Float(row))
                    let ww = uw * (0.90 + 0.12 * uv)
                    let ux = startX + (Float(u) + 0.5) * uw + (uv - 0.5) * uw * 0.10
                    let wallH = (0.088 + 0.046 * uv) * h * (row == 0 ? 1.0 : 0.94)
                    let wall = cityMix(CityPalette.brick, uv > 0.55 ? CityPalette.brickDark : CityPalette.stone, uv * 0.32)
                    let unitD = rowDepth * 2 * (0.90 + 0.16 * cityHash(v + Float(u), t + Float(row) + 5.1))
                    mb.box(cx: ux, cz: rz + (uv - 0.5) * rowDepth * 0.10, y0: baseY, y1: baseY + wallH, w: ww, d: unitD, side: wall)
                    mb.box(cx: ux, cz: rz + (uv - 0.5) * rowDepth * 0.10, y0: baseY, y1: baseY + 0.016 * h, w: ww + 0.006, d: unitD + 0.008, side: CityPalette.stoneDark)
                    let roofC = uv > 0.56 ? CityPalette.roofSlate : cityMix(CityPalette.roofBrown, CityPalette.roofSlate, uv)
                    mb.gable(cx: ux, cz: rz + (uv - 0.5) * rowDepth * 0.10, baseY: baseY + wallH, w: ww * 1.01, d: unitD + 0.016,
                             h: (0.042 + 0.026 * uv) * h, ridgeAlongX: true, roof: roofC, gableColor: wall)
                    let frontZ = rz + face * (unitD * 0.5 + 0.004)
                    addDoor(ux + ww * 0.24 * (uv < 0.5 ? -1 : 1), frontZ - face * 0.004, wallH: wallH, faceZ: face)
                    addWindow(ux - ww * 0.20, frontZ - face * 0.004, baseY + wallH * 0.46, ww * 0.34, wallH * 0.24, faceZ: face, lit: uv > 0.58)
                    if wallH > 0.105 * h {
                        addWindow(ux - ww * 0.20, frontZ - face * 0.004, baseY + wallH * 0.76, ww * 0.32, wallH * 0.16, faceZ: face, lit: uv > 0.72)
                    }
                    if uv > 0.18 {
                        addChimney(ux + (uv - 0.5) * ww * 0.36, rz + (uv - 0.5) * rowDepth * 0.10 - face * rowDepth * 0.25,
                                   y: baseY + wallH + 0.055 * h, hgt: 0.072 * h, color: cityMix(CityPalette.brickDark, CityPalette.stoneDark, uv))
                    }
                }
            }

        case 4:
            // Electric / Atomic age: detached suburban houses or staggered apartment blocks.
            if r < 0.42 {
                for iz in 0..<2 {
                    for ix in 0..<2 {
                        let k = ix + iz * 2
                        let skip = cityHash(v + Float(k) * 1.23, t + 6.1)
                        if k == 3 && (skip < 0.55 || r < 0.30) { continue }
                        let qv = cityHash(v + Float(k) * 5.3, t + 0.81)
                        let lp = lot(ix, iz, k)
                        let qx = lp.x, qz = lp.z
                        let swapAxes = cityHash(v + Float(k) * 2.1, t + 3.7) > 0.58
                        let ww = (swapAxes ? qd : qw) * (0.82 + 0.16 * qv)
                        let wd = (swapAxes ? qw : qd) * (0.80 + 0.18 * cityHash(v + Float(k) * 1.8, t + 4.9))
                        let wallH = (0.095 + 0.055 * qv) * h
                        let walls = [CityPalette.beige, CityPalette.plasterCream, CityPalette.brick, CityPalette.plasterBlue, CityPalette.concreteLight, CityPalette.plasterWhite]
                        let wall = walls[(Int(cityHash(t + Float(k) * 2.0, v) * 6.0) + k) % walls.count]
                        let roofs = [CityPalette.roofRed, CityPalette.roofBrown, CityPalette.roofSlate, CityPalette.terracotta]
                        let roof = roofs[(Int(qv * 4.0) + k) % roofs.count]
                        let roofType = qv > 0.56 ? 2 : 1
                        addHouseShell(&mb, cx: qx, cz: qz, hw: ww, hd: wd, baseY: baseY, wallH: wallH, wall: wall,
                                      roofCol: roof, roofType: roofType, roofH: (0.048 + 0.036 * qv) * h,
                                      ridgeAlongX: !swapAxes, band: CityPalette.concreteLight)
                        let face: Float = iz == 0 ? -1.0 : 1.0
                        // Attached garage / carport on one side of some houses.
                        if qv > 0.42 {
                            let gx = qx + (cityHash(t + Float(k), v + 5.0) > 0.5 ? 1 : -1) * ww * 1.18
                            mb.box(cx: gx, cz: qz - face * wd * 0.12, y0: baseY, y1: baseY + wallH * 0.72, w: ww * 0.82, d: wd * 1.18, side: cityShade(wall, 0.90))
                            mb.box(cx: gx, cz: qz - face * wd * 0.12, y0: baseY + wallH * 0.72, y1: baseY + wallH * 0.78, w: ww * 0.88, d: wd * 1.24, side: roof)
                            mb.box(cx: gx, cz: qz + face * (wd * 0.47 + 0.004), y0: baseY + 0.018 * h, y1: baseY + wallH * 0.58, w: ww * 0.58, d: 0.010, side: CityPalette.glassLight)
                        }
                        // Porch slab and entrance.
                        let px = qx - ww * 0.46 + (qv - 0.5) * ww * 0.25
                        mb.box(cx: px, cz: qz + face * (wd + 0.026), y0: baseY, y1: baseY + 0.016 * h, w: ww * 0.42, d: 0.050, side: CityPalette.concreteLight)
                        addDoor(px, qz + face * (wd - 0.002), wallH: wallH, faceZ: face, color: cityMix(wall, CityPalette.woodDark, 0.45))
                        addWindow(qx + ww * 0.36, qz + face * (wd - 0.002), baseY + wallH * 0.32, ww * 0.56, wallH * 0.40, faceZ: face, lit: qv > 0.42)
                        if qv > 0.30 { addChimney(qx + ww * 0.40, qz - face * wd * 0.20, y: baseY + wallH + 0.035 * h, hgt: 0.095 * h, color: CityPalette.brickDark) }
                    }
                }
            } else {
                // Staggered reinforced-concrete apartment blocks with ribbon windows and balconies.
                let count = r > 0.64 ? 2 : 1
                for k in 0..<count {
                    let qv = cityHash(v + Float(k) * 6.1, t + 1.37)
                    let dir: Float = cityHash(v + Float(k) * 2.3, t + 4.7) > 0.5 ? 1 : -1
                    let sx = cx + (count == 1 ? (cityHash(v + 0.9, t + 2.0) - 0.5) * hw * 0.18 : dir * hw * (k == 0 ? 0.36 : 0.10))
                    let sz = cz + (count == 1 ? 0.0 : (k == 0 ? -1 : 1) * hd * 0.18) + (qv - 0.5) * hd * 0.08
                    let sw = count == 1 ? hw * 0.62 : hw * (k == 0 ? 0.27 : 0.36)
                    let sd = hd * (0.58 + 0.18 * cityHash(v + Float(k) * 1.7, t + 3.3))
                    let H = (0.20 + 0.20 * qv) * h * (k == 0 ? 1.0 : 0.82)
                    let walls = [CityPalette.concrete, CityPalette.beige, CityPalette.brick, CityPalette.plasterBlue, CityPalette.concreteLight]
                    let wall = walls[(Int(cityHash(t + Float(k), v + 4.4) * 5.0) + k) % walls.count]
                    mb.box(cx: sx, cz: sz, y0: baseY, y1: baseY + H, w: sw * 2, d: sd * 2, side: wall)
                    mb.box(cx: sx, cz: sz, y0: baseY, y1: baseY + 0.016 * h, w: sw * 2 + 0.01, d: sd * 2 + 0.01, side: CityPalette.concreteDark)
                    let floors = 4 + Int(qv * 4.0)
                    for fl in 1..<floors {
                        let y = baseY + H * Float(fl) / Float(floors)
                        let gcol = (k + fl) % 2 == 0 ? CityPalette.glassBlue : CityPalette.glassDark
                        let litBand = (fl % 2 == 0) && cityHash(t + Float(fl), v + Float(k)) > 0.35
                        mb.box(cx: sx, cz: sz, y0: y - H * 0.035, y1: y + H * 0.035, w: sw * 2 + 0.010, d: sd * 2 + 0.010,
                               side: litBand ? CityPalette.glassWarm : gcol, emissive: litBand ? 0.42 : 0)
                        // Projecting balconies on some floors, not every floor.
                        if fl % 2 == 1 && cityHash(t + Float(fl) * 1.7, v + Float(k) * 2.3) > 0.40 {
                            let bSide: Float = cityHash(v + Float(fl), t + Float(k)) > 0.5 ? 1 : -1
                            let bz = sz + bSide * (sd + 0.024)
                            mb.box(cx: sx - sw * 0.20, cz: bz, y0: y - H * 0.032, y1: y - H * 0.010, w: sw * 0.66, d: 0.040, side: CityPalette.concreteLight)
                            mb.box(cx: sx - sw * 0.20, cz: bz + bSide * 0.018, y0: y - H * 0.010, y1: y - H * 0.010 + 0.016 * h, w: sw * 0.66, d: 0.008, side: CityPalette.steel)
                        }
                    }
                    // Roof slab, stair housing, water tank and aerials.
                    mb.box(cx: sx, cz: sz, y0: baseY + H, y1: baseY + H + 0.016, w: sw * 2 + 0.014, d: sd * 2 + 0.014, side: CityPalette.concreteDark)
                    mb.box(cx: sx - sw * 0.28, cz: sz - sd * 0.32, y0: baseY + H + 0.016, y1: baseY + H + 0.060 * h, w: sw * 0.72, d: sd * 0.32, side: CityPalette.concrete, top: CityPalette.concreteDark)
                    mb.cylinder(cx: sx + sw * 0.52, cz: sz + sd * 0.42, y0: baseY + H + 0.016, y1: baseY + H + 0.105 * h, rBottom: 0.007, rTop: 0.003, segments: 5, side: CityPalette.steel, capTop: false)
                    mb.cylinder(cx: sx + sw * 0.18, cz: sz - sd * 0.45, y0: baseY + H + 0.016, y1: baseY + H + 0.085 * h, rBottom: 0.006, rTop: 0.003, segments: 5, side: CityPalette.steel, capTop: false)
                }
            }

        default:
            // Information / Orbital age: modern villas or asymmetrically staggered glass towers.
            if r < 0.32 {
                for iz in 0..<2 {
                    for ix in 0..<2 {
                        let k = ix + iz * 2
                        let skip = cityHash(v + Float(k) * 0.91, t + 5.7)
                        if k == 3 && skip < 0.62 { continue }
                        let qv = cityHash(v + Float(k) * 7.3, t + 1.11)
                        let lp = lot(ix, iz, k)
                        let qx = lp.x, qz = lp.z
                        let swapAxes = cityHash(v + Float(k) * 3.1, t + 2.9) > 0.55
                        let ww = (swapAxes ? qd : qw) * (0.82 + 0.16 * qv)
                        let wd = (swapAxes ? qw : qd) * (0.80 + 0.18 * cityHash(v + Float(k) * 1.4, t + 3.8))
                        let wallH = (0.095 + 0.070 * qv) * h
                        let walls = [CityPalette.plasterWhite, CityPalette.concreteLight, CityPalette.beige, CityPalette.plasterBlue]
                        let wall = walls[(Int(cityHash(t + Float(k), v) * 4.0) + k) % walls.count]
                        addHouseShell(&mb, cx: qx, cz: qz, hw: ww, hd: wd, baseY: baseY, wallH: wallH, wall: wall,
                                      roofCol: CityPalette.concreteDark, roofType: 0, roofH: 0.012 * h, ridgeAlongX: true)
                        let face: Float = iz == 0 ? -1.0 : 1.0
                        // Floor-to-ceiling glazing with mullions.
                        let gx = qx - ww * 0.18
                        mb.box(cx: gx, cz: qz + face * (wd + 0.004), y0: baseY + wallH * 0.16, y1: baseY + wallH * 0.86, w: ww * 1.25, d: 0.010, side: CityPalette.glassLight, emissive: 0.36)
                        for mi in 0..<3 {
                            mb.box(cx: gx + (Float(mi) - 1.0) * ww * 0.42, cz: qz + face * (wd + 0.007), y0: baseY + wallH * 0.16, y1: baseY + wallH * 0.86, w: 0.014, d: 0.012, side: CityPalette.steel)
                        }
                        // Cantilevered terrace canopy on one side.
                        let side: Float = cityHash(v + Float(k), t + 8.0) > 0.5 ? 1 : -1
                        mb.box(cx: qx + side * ww * 0.95, cz: qz + face * wd * 0.20, y0: baseY + wallH * 0.86, y1: baseY + wallH * 0.86 + 0.014 * h, w: ww * 0.95, d: wd * 1.15, side: CityPalette.concreteLight)
                        mb.box(cx: qx + side * ww * 1.30, cz: qz + face * wd * 0.20, y0: baseY, y1: baseY + wallH * 0.86, w: 0.022, d: 0.022, side: CityPalette.steel)
                        // Small terrace pool on the other side for richer blocks.
                        if qv > 0.38 {
                            let poolX = qx - side * ww * 1.02
                            mb.box(cx: poolX, cz: qz + face * wd * 0.55, y0: baseY, y1: baseY + 0.012 * h, w: ww * 0.78, d: wd * 0.62, side: CityPalette.concreteLight, top: CityPalette.concreteLight)
                            mb.disc(cx: poolX, cz: qz + face * wd * 0.55, y: baseY + 0.013 * h, rx: ww * 0.32, rz: wd * 0.25, segments: 12, color: cityRGB(0.18, 0.48, 0.62), emissive: -1)
                        }
                        addDoor(qx + ww * 0.50, qz + face * (wd - 0.002), wallH: wallH, faceZ: face, color: CityPalette.steelDark)
                        mb.box(cx: qx + ww * 0.42, cz: qz - face * wd * 0.35, y0: baseY + wallH + 0.012 * h, y1: baseY + wallH + 0.030 * h, w: ww * 0.52, d: wd * 0.44, side: CityPalette.concreteDark)
                    }
                }
            } else {
                // Glass towers: one to three towers placed off-axis, with different
                // heights, footprints, setbacks and crowns — never a symmetric row.
                let count = 1 + (r > 0.42 ? 1 : 0) + (r > 0.76 ? 1 : 0)
                let glasses = [CityPalette.glassBlue, CityPalette.glassTeal, CityPalette.glassLight, CityPalette.glassDark]
                for k in 0..<count {
                    let qv = cityHash(v + Float(k) * 8.7, t + 2.21)
                    let side: Float = cityHash(v + Float(k) * 2.7, t + 5.3) > 0.5 ? 1 : -1
                    let sx: Float
                    let sz: Float
                    if count == 1 {
                        sx = cx + (cityHash(v + 0.7, t + 1.3) - 0.5) * hw * 0.28
                        sz = cz + (cityHash(v + 1.9, t + 2.9) - 0.5) * hd * 0.24
                    } else {
                        sx = cx + (k == 0 ? -side : 1) * hw * (0.30 + 0.10 * cityHash(v + Float(k) * 1.1, t + 4.0))
                        sz = cz + (k == 0 ? -1 : 1) * hd * (0.16 + 0.12 * cityHash(v + Float(k) * 1.9, t + 6.2))
                    }
                    let sw = hw * (0.26 + 0.13 * cityHash(v + Float(k) * 1.3, t + 3.3)) * (count == 1 ? 1.24 : 1.0)
                    let sd = hd * (0.44 + 0.26 * cityHash(v + Float(k) * 2.9, t + 7.7))
                    let H = (0.28 + 0.46 * qv) * h * (count == 1 ? 1.10 : 1.0)
                    let glass = glasses[(Int(cityHash(t + Float(k) * 1.7, v) * 4.0) + k) % glasses.count]
                    let frame = (k + count) % 2 == 0 ? CityPalette.concreteLight : CityPalette.steel
                    // Podium.
                    mb.box(cx: sx, cz: sz, y0: baseY, y1: baseY + H * 0.12, w: sw * 2.12, d: sd * 2.06, side: CityPalette.concreteLight)
                    mb.box(cx: sx, cz: sz, y0: baseY + H * 0.05, y1: baseY + H * 0.10, w: sw * 2.14, d: sd * 2.08, side: CityPalette.glassLight)
                    // Main shaft with a crown setback and a smaller upper tier.
                    let top1 = baseY + H * 0.80
                    mb.box(cx: sx, cz: sz, y0: baseY + H * 0.12, y1: top1, w: sw * 2, d: sd * 2, side: glass, top: glass)
                    mb.box(cx: sx, cz: sz, y0: top1, y1: baseY + H * 0.93, w: sw * 1.50, d: sd * 1.55, side: glass, top: frame)
                    mb.box(cx: sx, cz: sz, y0: baseY + H * 0.93, y1: baseY + H, w: sw * 1.02, d: sd * 1.08, side: glass, top: frame)
                    // Floor spandrels.
                    var yb = baseY + H * 0.12 + 0.062
                    while yb < baseY + H * 0.79 {
                        mb.box(cx: sx, cz: sz, y0: yb, y1: yb + 0.013, w: sw * 2 + 0.008, d: sd * 2 + 0.008, side: frame)
                        yb += 0.066
                    }
                    // Lit window strips facing the front and back.
                    for face in [Float(-1), Float(1)] {
                        let zf = sz + face * (sd + 0.007)
                        mb.box(cx: sx - sw * 0.32, cz: zf, y0: baseY + H * 0.18, y1: baseY + H * 0.78, w: sw * 0.34, d: 0.008, side: CityPalette.glassWarm, top: CityPalette.glassWarm, emissive: 0.50)
                        mb.box(cx: sx + sw * 0.28, cz: zf, y0: baseY + H * 0.24, y1: baseY + H * 0.72, w: sw * 0.30, d: 0.008, side: (k % 2 == 0 ? CityPalette.glassLight : CityPalette.glassWarm), top: CityPalette.glassLight, emissive: 0.42)
                    }
                    // Crown, beacon and antenna.
                    let crownC = (k + count) % 3 == 0 ? CityPalette.gold : (k % 2 == 0 ? CityPalette.neon : CityPalette.beacon)
                    mb.box(cx: sx, cz: sz, y0: baseY + H, y1: baseY + H + 0.018, w: sw * 1.00, d: sd * 1.04, side: crownC, top: crownC, emissive: 1.25)
                    let antH = 0.035 + 0.070 * qv
                    mb.cylinder(cx: sx, cz: sz, y0: baseY + H + 0.018, y1: baseY + H + antH, rBottom: 0.007, rTop: 0.003, segments: 5, side: frame, capTop: true)
                    mb.box(cx: sx, cz: sz, y0: baseY + H + antH, y1: baseY + H + antH + 0.012, w: 0.022, d: 0.022, side: CityPalette.beacon, top: CityPalette.beacon, emissive: 1.6)
                }
            }
        }
    }

    // MARK: Market

    /// Market square whose level and architecture are determined by the city's
    /// trade activity and its era: a few open stalls for a poor isolated town,
    /// growing to a permanent hall with many stalls, colonnades, skylights,
    /// glass fronts and neon/solar roofs for busy modern trading cities.
    static func addMarket(_ mb: inout CityMeshBuilder, block: CityBlock, cx: Float, cz: Float, hw: Float, hd: Float, baseY: Float, b: Int, h: Float, era: Int, trade: Float) {
        _ = b
        let v = block.variant, tint = block.tint
        let activity = clampf(0.84 * clampf(trade, 0, 1) + 0.16 * clampf(block.richness, 0, 1), 0.02, 1.0)
        let eraG: Int = era <= 3 ? 0 : (era <= 5 ? 1 : (era <= 8 ? 2 : (era <= 9 ? 3 : (era <= 11 ? 4 : 5))))
        let high = activity > 0.62
        let mid = activity > 0.34

        // Paved / packed market floor.
        let floorTop: SIMD3<Float>
        switch eraG {
        case 0: floorTop = cityMix(CityPalette.sandDark, CityPalette.stone, 0.35 + 0.25 * v)
        case 1: floorTop = cityMix(CityPalette.stone, CityPalette.stoneLight, 0.25 + 0.35 * v)
        case 2: floorTop = CityPalette.stoneLight
        case 3: floorTop = cityMix(CityPalette.stoneDark, CityPalette.brickDark, 0.42)
        case 4: floorTop = CityPalette.concrete
        default: floorTop = CityPalette.concreteLight
        }
        mb.box(cx: cx, cz: cz, y0: baseY, y1: baseY + 0.008, w: hw * 2 * 0.95, d: hd * 2 * 0.93,
               side: CityPalette.stoneDark, top: floorTop)
        if eraG >= 2 {
            // Paving seams / slab joints on the square.
            for k in 0..<3 {
                let z = cz + (Float(k) - 1.0) * hd * 0.46
                mb.box(cx: cx, cz: z, y0: baseY + 0.008, y1: baseY + 0.010, w: hw * 1.72, d: 0.012,
                       side: cityShade(floorTop, 0.82))
            }
        }

        // Open-air stalls around the perimeter, jittered asymmetrically.
        let stallCount = min(8, max(2, 2 + Int((activity * 5.0 + block.richness * 1.4).rounded())))
        let slots: [(Float, Float)] = [
            (-0.70, 0.56), (0.64, 0.48), (-0.62, -0.50), (0.70, -0.46),
            (-0.02, 0.68), (0.16, -0.66), (-0.84, 0.02), (0.84, -0.04)
        ]
        for k in 0..<stallCount {
            let slot = slots[k % slots.count]
            let jx = (cityHash(v + Float(k) * 1.91, tint + 0.7) - 0.5) * 0.18
            let jz = (cityHash(v + Float(k) * 2.37, tint + 2.9) - 0.5) * 0.18
            let sx = cx + (slot.0 + jx) * hw * 0.86
            let sz = cz + (slot.1 + jz) * hd * 0.84
            let sw = hw * (0.32 + 0.10 * activity) * (0.86 + 0.24 * cityHash(v + Float(k) * 0.71, tint + 1.3))
            let sd = hd * (0.30 + 0.09 * activity) * (0.86 + 0.24 * cityHash(v + Float(k) * 1.13, tint + 4.1))
            let stallH = (0.046 + 0.024 * cityHash(v + Float(k) * 1.7, tint + 5.2)) * h * (0.85 + 0.25 * activity)
            let awning = CityPalette.awnings[(Int(tint * 6.0) + k) % CityPalette.awnings.count]
            switch eraG {
            case 0:
                // Woven cloth canopy on four wooden poles over a low counter.
                mb.box(cx: sx, cz: sz, y0: baseY + 0.008, y1: baseY + 0.008 + stallH * 0.48, w: sw * 0.82, d: sd * 0.80, side: CityPalette.wood, top: CityPalette.woodLight)
                mb.box(cx: sx, cz: sz, y0: baseY + 0.008 + stallH * 0.82, y1: baseY + 0.008 + stallH, w: sw, d: sd, side: awning, top: CityPalette.canvas)
                for pxx in [Float(-1), Float(1)] {
                    for pzz in [Float(-1), Float(1)] {
                        mb.box(cx: sx + pxx * sw * 0.42, cz: sz + pzz * sd * 0.40, y0: baseY + 0.008, y1: baseY + 0.008 + stallH * 0.88, w: 0.010, d: 0.010, side: CityPalette.woodDark)
                    }
                }
            case 1:
                // Wooden trestle stall with a striped cloth awning and a hanging sign.
                mb.box(cx: sx, cz: sz, y0: baseY + 0.008, y1: baseY + 0.008 + stallH * 0.55, w: sw * 0.86, d: sd * 0.80, side: CityPalette.woodLight)
                mb.box(cx: sx, cz: sz, y0: baseY + 0.008 + stallH * 0.88, y1: baseY + 0.008 + stallH, w: sw * 1.06, d: sd * 1.06, side: awning, top: cityMix(awning, CityPalette.canvas, 0.35))
                mb.box(cx: sx, cz: sz + sd * 0.48, y0: baseY + 0.008 + stallH * 0.62, y1: baseY + 0.008 + stallH * 0.78, w: sw * 0.36, d: 0.008, side: CityPalette.plasterCream)
                for pxx in [Float(-1), Float(1)] {
                    mb.box(cx: sx + pxx * sw * 0.46, cz: sz, y0: baseY + 0.008, y1: baseY + 0.008 + stallH, w: 0.012, d: 0.012, side: CityPalette.woodDark)
                }
            case 2:
                // Timber-and-canvas stall with striped valance.
                mb.box(cx: sx, cz: sz, y0: baseY + 0.008, y1: baseY + 0.008 + stallH * 0.52, w: sw * 0.84, d: sd * 0.78, side: CityPalette.wood)
                mb.box(cx: sx, cz: sz, y0: baseY + 0.008 + stallH * 0.84, y1: baseY + 0.008 + stallH, w: sw * 1.08, d: sd * 1.06, side: awning, top: cityMix(awning, CityPalette.canvas, 0.25))
                mb.box(cx: sx, cz: sz + sd * 0.53, y0: baseY + 0.008 + stallH * 0.74, y1: baseY + 0.008 + stallH * 0.86, w: sw * 1.06, d: 0.010, side: cityMix(awning, CityPalette.plasterWhite, 0.45))
                for pxx in [Float(-1), Float(1)] {
                    mb.box(cx: sx + pxx * sw * 0.48, cz: sz, y0: baseY + 0.008, y1: baseY + 0.008 + stallH * 0.90, w: 0.011, d: 0.011, side: CityPalette.woodDark)
                }
            case 3:
                // Iron-framed covered stall with a glazed or canvas roof.
                mb.box(cx: sx, cz: sz, y0: baseY + 0.008, y1: baseY + 0.008 + stallH * 0.55, w: sw * 0.86, d: sd * 0.80, side: CityPalette.woodLight)
                mb.box(cx: sx, cz: sz, y0: baseY + 0.008 + stallH * 0.86, y1: baseY + 0.008 + stallH, w: sw * 1.08, d: sd * 1.06, side: CityPalette.steelDark, top: awning)
                for pxx in [Float(-1), Float(1)] {
                    mb.box(cx: sx + pxx * sw * 0.48, cz: sz + sd * 0.44, y0: baseY + 0.008, y1: baseY + 0.008 + stallH * 0.92, w: 0.011, d: 0.011, side: CityPalette.steel)
                }
            default:
                // Modern glass-and-steel kiosk with an illuminated fascia.
                let kioskW = sw * 0.92, kioskD = sd * 0.86, kioskH = stallH * 1.18
                mb.box(cx: sx, cz: sz, y0: baseY + 0.008, y1: baseY + 0.008 + kioskH, w: kioskW, d: kioskD, side: eraG == 4 ? CityPalette.concreteLight : CityPalette.plasterWhite)
                mb.box(cx: sx, cz: sz, y0: baseY + 0.008 + kioskH * 0.26, y1: baseY + 0.008 + kioskH * 0.78, w: kioskW + 0.010, d: kioskD + 0.010, side: CityPalette.glassLight, emissive: 0.30)
                mb.box(cx: sx, cz: sz + sd * 0.45, y0: baseY + 0.008 + kioskH * 0.82, y1: baseY + 0.008 + kioskH * 0.95, w: kioskW * 0.90, d: 0.010, side: awning, emissive: 0.55)
                mb.box(cx: sx, cz: sz, y0: baseY + 0.008 + kioskH, y1: baseY + 0.008 + kioskH + 0.010, w: kioskW * 1.05, d: kioskD * 1.05, side: CityPalette.concreteDark, top: eraG >= 5 ? CityPalette.glassTeal : CityPalette.concreteLight)
            }
        }

        // Permanent market hall for towns with real trade (and a larger one as
        // trade grows). Its architecture follows the era.
        let hallOn = activity > 0.27
        if hallOn {
            let hs = 0.68 + 0.32 * activity
            let hwH = hw * 0.42 * hs, hdH = hd * 0.34 * hs
            let hx = cx - hw * 0.10, hz = cz - hd * 0.06
            switch eraG {
            case 0:
                // Classical colonnaded stone market hall on a stepped podium.
                let wallH = (0.105 + 0.035 * activity) * h
                mb.box(cx: hx, cz: hz, y0: baseY + 0.008, y1: baseY + 0.026, w: hwH * 2.16, d: hdH * 2.22, side: CityPalette.stoneDark, top: CityPalette.stone)
                mb.box(cx: hx, cz: hz - hdH * 0.24, y0: baseY + 0.026, y1: baseY + 0.026 + wallH, w: hwH * 2.0, d: hdH * 1.55, side: cityMix(CityPalette.sand, CityPalette.stoneLight, 0.45))
                mb.gable(cx: hx, cz: hz - hdH * 0.24, baseY: baseY + 0.026 + wallH, w: hwH * 2.06, d: hdH * 1.62, h: (0.070 + 0.030 * activity) * h, ridgeAlongX: true, roof: CityPalette.terracotta, gableColor: CityPalette.stoneLight)
                for ci in 0..<4 {
                    let px = hx + (Float(ci) - 1.5) / 1.5 * (hwH * 0.78)
                    let pz = hz + hdH * 0.56
                    mb.cylinder(cx: px, cz: pz, y0: baseY + 0.026, y1: baseY + 0.026 + wallH, rBottom: 0.022, rTop: 0.019, segments: 8, side: CityPalette.plasterWhite, top: CityPalette.plasterWhite)
                }
                mb.box(cx: hx, cz: hz + hdH * 0.56, y0: baseY + 0.026 + wallH - 0.012, y1: baseY + 0.026 + wallH + 0.014, w: hwH * 1.92, d: 0.070, side: CityPalette.stoneLight, top: CityPalette.plasterWhite)
                if high {
                    // Side stoa/awning for very busy classical markets.
                    mb.box(cx: hx + hwH * 1.12, cz: hz, y0: baseY + 0.008, y1: baseY + 0.020, w: hwH * 0.34, d: hdH * 1.80, side: CityPalette.stone, top: CityPalette.stoneLight)
                    for ci in 0..<3 {
                        let pz = hz + (Float(ci) - 1.0) * hdH * 0.62
                        mb.cylinder(cx: hx + hwH * 1.22, cz: pz, y0: baseY + 0.020, y1: baseY + 0.020 + wallH * 0.88, rBottom: 0.016, rTop: 0.014, segments: 6, side: CityPalette.plasterCream, top: CityPalette.plasterCream)
                    }
                }
            case 1:
                // Timber-framed medieval market hall with open front and bell turret.
                let wallH = (0.105 + 0.040 * activity) * h
                let wallC = cityMix(CityPalette.plasterCream, CityPalette.stoneLight, v * 0.45)
                mb.box(cx: hx, cz: hz, y0: baseY + 0.008, y1: baseY + 0.008 + wallH * 0.48, w: hwH * 1.95, d: hdH * 1.70, side: cityMix(CityPalette.stone, CityPalette.stoneDark, 0.4))
                mb.box(cx: hx, cz: hz, y0: baseY + 0.008 + wallH * 0.48, y1: baseY + 0.008 + wallH, w: hwH * 1.98, d: hdH * 1.68, side: wallC)
                mb.gable(cx: hx, cz: hz, baseY: baseY + 0.008 + wallH, w: hwH * 2.04, d: hdH * 1.76, h: (0.080 + 0.035 * activity) * h, ridgeAlongX: true, roof: CityMixRoof(v), gableColor: wallC)
                // Timber frame and open arcade posts on the front.
                for pc in [Float(-0.96), -0.34, 0.34, 0.96] {
                    mb.box(cx: hx + hwH * pc, cz: hz + hdH * 0.86, y0: baseY + 0.008, y1: baseY + 0.008 + wallH, w: 0.018, d: 0.018, side: cityRGB(0.22, 0.15, 0.09))
                }
                mb.box(cx: hx, cz: hz + hdH * 0.86, y0: baseY + 0.008 + wallH * 0.54, y1: baseY + 0.008 + wallH * 0.61, w: hwH * 1.99, d: 0.018, side: cityRGB(0.22, 0.15, 0.09))
                // Dark open market floor inside.
                mb.box(cx: hx, cz: hz + hdH * 0.10, y0: baseY + 0.008, y1: baseY + 0.008 + wallH * 0.52, w: hwH * 1.40, d: 0.010, side: CityPalette.black)
                if high {
                    let tw: Float = 0.036
                    mb.box(cx: hx, cz: hz - hdH * 0.30, y0: baseY + 0.008 + wallH, y1: baseY + 0.008 + wallH + 0.10 * h, w: tw * 2, d: tw * 2, side: wallC)
                    mb.pyramid(cx: hx, cz: hz - hdH * 0.30, baseY: baseY + 0.008 + wallH + 0.10 * h, w: tw * 2.5, d: tw * 2.5, h: 0.055 * h, roof: CityMixRoof(v))
                }
            case 2:
                // Stone/brick arcaded Renaissance market hall with cornice and cupola.
                let wallH = (0.115 + 0.045 * activity) * h
                let wallC = era == 6 ? CityPalette.plasterOchre : (era == 7 ? CityPalette.brick : CityPalette.stoneLight)
                let roofC = era == 6 ? CityPalette.roofRed : (era == 7 ? CityPalette.roofSlate : CityPalette.terracotta)
                mb.box(cx: hx, cz: hz, y0: baseY + 0.008, y1: baseY + 0.008 + wallH, w: hwH * 1.96, d: hdH * 1.68, side: wallC)
                mb.box(cx: hx, cz: hz, y0: baseY + 0.008 + wallH - 0.014, y1: baseY + 0.008 + wallH + 0.010, w: hwH * 2.03, d: hdH * 1.75, side: CityPalette.stoneLight, top: CityPalette.stoneLight)
                mb.gable(cx: hx, cz: hz, baseY: baseY + 0.008 + wallH + 0.010, w: hwH * 2.07, d: hdH * 1.78, h: (0.060 + 0.030 * activity) * h, ridgeAlongX: true, roof: roofC, gableColor: wallC)
                // Projecting arcade with columns and entablature across the front.
                let arcD = hdH * 1.02
                for ci in 0..<4 {
                    let px = hx + (Float(ci) - 1.5) / 1.5 * (hwH * 0.78)
                    mb.cylinder(cx: px, cz: hz + arcD, y0: baseY + 0.008, y1: baseY + 0.008 + wallH * 0.72, rBottom: 0.022, rTop: 0.019, segments: 8, side: CityPalette.stoneLight, top: CityPalette.stoneLight)
                }
                mb.box(cx: hx, cz: hz + arcD, y0: baseY + 0.008 + wallH * 0.72, y1: baseY + 0.008 + wallH * 0.80, w: hwH * 1.96, d: 0.085, side: CityPalette.stoneLight, top: CityPalette.plasterCream)
                // Tall arched openings on the front (dark recesses with pale surrounds).
                for ci in 0..<3 {
                    let px = hx + (Float(ci) - 1.0) * hwH * 0.54
                    mb.box(cx: px, cz: hz + arcD * 0.97, y0: baseY + 0.008, y1: baseY + 0.008 + wallH * 0.62, w: hwH * 0.30, d: 0.010, side: CityPalette.black)
                }
                if high {
                    let r = min(hwH, hdH) * 0.30
                    mb.cylinder(cx: hx, cz: hz, y0: baseY + 0.008 + wallH + 0.070 * h, y1: baseY + 0.008 + wallH + 0.105 * h, rBottom: r, rTop: r * 0.86, segments: 10, side: CityPalette.stoneLight, capTop: false)
                    mb.sphere(cx: hx, cy: baseY + 0.008 + wallH + 0.105 * h, cz: hz, rx: r * 0.92, ry: r * 0.72, rz: r * 0.92, segments: 10, rings: 5, color: CityPalette.copperGreen)
                    mb.cylinder(cx: hx, cz: hz, y0: baseY + 0.008 + wallH + 0.105 * h + r * 0.62, y1: baseY + 0.008 + wallH + 0.105 * h + r * 0.62 + 0.034 * h, rBottom: 0.006, rTop: 0.002, segments: 5, side: CityPalette.gold, capTop: false)
                }
            case 3:
                // Industrial covered market: brick hall with iron-and-glass roof and clock tower.
                let wallH = (0.120 + 0.050 * activity) * h
                let wallC = cityMix(CityPalette.brick, CityPalette.brickDark, v * 0.4)
                mb.box(cx: hx, cz: hz, y0: baseY + 0.008, y1: baseY + 0.008 + wallH, w: hwH * 1.98, d: hdH * 1.72, side: wallC)
                mb.box(cx: hx, cz: hz, y0: baseY + 0.008, y1: baseY + 0.022, w: hwH * 2.03, d: hdH * 1.78, side: CityPalette.stoneDark, top: CityPalette.stone)
                // Iron-and-glass ridge roof.
                let roofH = (0.070 + 0.035 * activity) * h
                mb.gable(cx: hx, cz: hz, baseY: baseY + 0.008 + wallH, w: hwH * 2.05, d: hdH * 1.80, h: roofH, ridgeAlongX: true, roof: CityPalette.roofSlate, gableColor: wallC)
                mb.box(cx: hx, cz: hz, y0: baseY + 0.008 + wallH + roofH * 0.30, y1: baseY + 0.008 + wallH + roofH * 0.72, w: hwH * 1.40, d: hdH * 0.42, side: CityPalette.glassLight, top: CityPalette.glassBlue, emissive: 0.10)
                for ri in 0..<5 {
                    let rx = hx - hwH * 0.80 + Float(ri) * hwH * 0.40
                    mb.box(cx: rx, cz: hz, y0: baseY + 0.008 + wallH + roofH * 0.22, y1: baseY + 0.008 + wallH + roofH * 0.82, w: 0.014, d: hdH * 1.80, side: CityPalette.steelDark)
                }
                // Brick pilasters and tall arched entrances.
                for pc in [Float(-0.94), -0.32, 0.32, 0.94] {
                    mb.box(cx: hx + hwH * pc, cz: hz + hdH * 0.88, y0: baseY + 0.022, y1: baseY + 0.008 + wallH, w: 0.030, d: 0.022, side: cityShade(wallC, 0.82))
                }
                for ci in 0..<3 {
                    let px = hx + (Float(ci) - 1.0) * hwH * 0.50
                    mb.box(cx: px, cz: hz + hdH * 0.87, y0: baseY + 0.022, y1: baseY + 0.008 + wallH * 0.52, w: hwH * 0.26, d: 0.010, side: CityPalette.black)
                }
                if high {
                    // Clock tower over the entrance.
                    let tw = min(hwH, hdH) * 0.40
                    let tx = hx + hwH * 0.72, tz = hz + hdH * 0.78
                    let tH = (0.25 + 0.06 * activity) * h
                    mb.box(cx: tx, cz: tz, y0: baseY + 0.008, y1: baseY + 0.008 + tH, w: tw * 2, d: tw * 2, side: wallC)
                    mb.box(cx: tx, cz: tz, y0: baseY + 0.008 + tH * 0.68, y1: baseY + 0.008 + tH * 0.72, w: tw * 2.06, d: tw * 2.06, side: CityPalette.stoneLight)
                    mb.box(cx: tx, cz: tz + tw + 0.004, y0: baseY + 0.008 + tH * 0.76, y1: baseY + 0.008 + tH * 0.76 + tw * 1.0, w: tw * 0.92, d: 0.010, side: CityPalette.plasterCream)
                    mb.box(cx: tx, cz: tz + tw + 0.006, y0: baseY + 0.008 + tH * 0.80, y1: baseY + 0.008 + tH * 0.80 + tw * 0.14, w: tw * 0.08, d: 0.008, side: CityPalette.black)
                    mb.pyramid(cx: tx, cz: tz, baseY: baseY + 0.008 + tH, w: tw * 2.2, d: tw * 2.2, h: 0.075 * h, roof: CityPalette.roofSlate)
                }
            case 4:
                // Modern concrete-and-glass market hall with wide canopy and sign.
                let wallH = (0.095 + 0.045 * activity) * h
                let wallC = era == 10 ? CityPalette.concreteLight : CityPalette.plasterWhite
                mb.box(cx: hx, cz: hz, y0: baseY + 0.008, y1: baseY + 0.008 + wallH, w: hwH * 1.92, d: hdH * 1.68, side: wallC)
                mb.box(cx: hx, cz: hz + hdH * 0.84, y0: baseY + 0.030, y1: baseY + 0.008 + wallH * 0.82, w: hwH * 1.62, d: 0.012, side: CityPalette.glassBlue, emissive: 0.30)
                for mi in 0..<4 {
                    mb.box(cx: hx + (Float(mi) - 1.5) / 1.5 * hwH * 0.78, cz: hz + hdH * 0.85, y0: baseY + 0.030, y1: baseY + 0.008 + wallH * 0.82, w: 0.016, d: 0.016, side: CityPalette.steel)
                }
                // Broad cantilevered canopy over the front.
                mb.box(cx: hx, cz: hz + hdH * 0.98, y0: baseY + 0.008 + wallH * 0.88, y1: baseY + 0.008 + wallH * 0.98, w: hwH * 2.22, d: hdH * 0.60, side: CityPalette.concreteLight, top: CityPalette.plasterWhite)
                mb.box(cx: hx, cz: hz + hdH * 1.23, y0: baseY + 0.008 + wallH * 0.86, y1: baseY + 0.008 + wallH * 0.94, w: hwH * 1.86, d: 0.010, side: CityPalette.neon, top: CityPalette.neon, emissive: 0.95)
                // Roof slab and solar / skylight panels.
                mb.box(cx: hx, cz: hz, y0: baseY + 0.008 + wallH, y1: baseY + 0.008 + wallH + 0.018, w: hwH * 2.04, d: hdH * 1.80, side: CityPalette.concreteDark, top: CityPalette.concrete)
                if high {
                    mb.box(cx: hx - hwH * 0.36, cz: hz - hdH * 0.20, y0: baseY + 0.008 + wallH + 0.018, y1: baseY + 0.008 + wallH + 0.036, w: hwH * 0.94, d: hdH * 1.10, side: cityRGB(0.10, 0.16, 0.26), top: cityRGB(0.10, 0.22, 0.40))
                    mb.box(cx: hx + hwH * 0.36, cz: hz - hdH * 0.20, y0: baseY + 0.008 + wallH + 0.018, y1: baseY + 0.008 + wallH + 0.036, w: hwH * 0.94, d: hdH * 1.10, side: cityRGB(0.10, 0.16, 0.26), top: cityRGB(0.10, 0.22, 0.40))
                }
                // Loading bays / service dock on one side.
                mb.box(cx: hx - hwH * 1.30, cz: hz, y0: baseY + 0.008, y1: baseY + 0.022, w: hwH * 0.62, d: hdH * 1.42, side: CityPalette.concrete, top: CityPalette.concreteDark)
            default:
                // Information / Orbital glass market arcade with luminous roof edge.
                let wallH = (0.090 + 0.045 * activity) * h
                let glassC = era >= 13 ? CityPalette.glassTeal : CityPalette.glassBlue
                // Steel columns and glazed walls.
                for pxx in [Float(-0.92), -0.30, 0.30, 0.92] {
                    for pzz in [Float(-0.76), 0.76] {
                        mb.box(cx: hx + hwH * pxx, cz: hz + hdH * pzz, y0: baseY + 0.008, y1: baseY + 0.008 + wallH, w: 0.018, d: 0.018, side: CityPalette.steel)
                    }
                }
                mb.box(cx: hx, cz: hz, y0: baseY + 0.008, y1: baseY + 0.008 + wallH, w: hwH * 1.84, d: hdH * 1.52, side: glassC, emissive: 0.24)
                mb.box(cx: hx, cz: hz, y0: baseY + 0.008 + wallH, y1: baseY + 0.008 + wallH + 0.030, w: hwH * 2.16, d: hdH * 1.94, side: CityPalette.plasterWhite, top: CityPalette.concreteLight)
                mb.box(cx: hx, cz: hz + hdH * 0.98, y0: baseY + 0.008 + wallH + 0.006, y1: baseY + 0.008 + wallH + 0.022, w: hwH * 1.94, d: 0.014, side: era >= 13 ? CityPalette.neon : CityPalette.glassLight, top: era >= 13 ? CityPalette.neon : CityPalette.glassLight, emissive: 1.0)
                if high {
                    // Glass roof lantern with solar strips.
                    mb.box(cx: hx, cz: hz, y0: baseY + 0.008 + wallH + 0.030, y1: baseY + 0.008 + wallH + 0.048, w: hwH * 1.46, d: hdH * 1.12, side: CityPalette.glassLight, top: CityPalette.glassTeal, emissive: 0.35)
                    for si in 0..<3 {
                        mb.box(cx: hx + (Float(si) - 1.0) * hwH * 0.40, cz: hz, y0: baseY + 0.008 + wallH + 0.048, y1: baseY + 0.008 + wallH + 0.052, w: hwH * 0.32, d: hdH * 0.96, side: cityRGB(0.10, 0.18, 0.32), top: cityRGB(0.10, 0.24, 0.46))
                    }
                }
            }
        }

        // Small square feature (well, fountain or planter), plus produce crates at busy stalls.
        if activity < 0.72 || eraG <= 2 {
            if eraG <= 1 {
                let wx = cx + hw * 0.08, wz = cz + hd * 0.10
                mb.cylinder(cx: wx, cz: wz, y0: baseY + 0.008, y1: baseY + 0.040, rBottom: 0.060, rTop: 0.054, segments: 10, side: CityPalette.stoneDark, top: CityPalette.stone)
                mb.cylinder(cx: wx, cz: wz, y0: baseY + 0.040, y1: baseY + 0.044, rBottom: 0.040, rTop: 0.040, segments: 10, side: CityPalette.water, top: CityPalette.water, emissive: -1)
                if eraG == 1 {
                    for sx in [Float(-1), Float(1)] {
                        mb.box(cx: wx + sx * 0.052, cz: wz, y0: baseY + 0.040, y1: baseY + 0.105, w: 0.012, d: 0.012, side: CityPalette.woodDark)
                    }
                    mb.gable(cx: wx, cz: wz, baseY: baseY + 0.105, w: 0.15, d: 0.14, h: 0.040, ridgeAlongX: true, roof: CityPalette.thatchDark, gableColor: CityPalette.woodDark)
                }
            } else if eraG >= 3 {
                let fx = cx + hw * 0.10, fz = cz + hd * 0.14
                mb.disc(cx: fx, cz: fz, y: baseY + 0.010, rx: hw * 0.22, rz: hd * 0.22, segments: 12, color: CityPalette.concreteDark)
                mb.cylinder(cx: fx, cz: fz, y0: baseY + 0.010, y1: baseY + 0.035, rBottom: 0.040, rTop: 0.034, segments: 8, side: CityPalette.concreteLight, top: CityPalette.concreteLight)
                mb.cylinder(cx: fx, cz: fz, y0: baseY + 0.035, y1: baseY + 0.085, rBottom: 0.012, rTop: 0.008, segments: 6, side: CityPalette.stone, top: CityPalette.stone)
            }
        }
        if activity > 0.55 {
            for k in 0..<3 {
                let cxr = cx + (cityHash(v + Float(k) * 1.3, tint + 3.7) - 0.5) * hw * 1.3
                let czr = cz + (cityHash(v + Float(k) * 2.1, tint + 7.1) - 0.5) * hd * 1.2
                mb.box(cx: cxr, cz: czr, y0: baseY + 0.008, y1: baseY + 0.040, w: 0.044, d: 0.044, side: CityPalette.woodLight, top: CityPalette.wood)
            }
        }
    }

    /// Small helper so medieval/renaissance market halls get varied roofs.
    private static func CityMixRoof(_ v: Float) -> SIMD3<Float> {
        let roofs = [CityPalette.roofRed, CityPalette.roofBrown, CityPalette.roofSlate]
        return roofs[Int(v * 3.0) % roofs.count]
    }

    // MARK: Civic buildings

    static func addCivic(_ mb: inout CityMeshBuilder, block: CityBlock, cx: Float, cz: Float, hw: Float, hd: Float, baseY: Float, b: Int, h: Float) {
        switch b {
        case 0:
            // Classical stone hall: stepped podium, colonnade, pediment.
            let wallH = 0.13 * h
            let hwH = hw * 0.80, hdH = hd * 0.46
            mb.box(cx: cx, cz: cz, y0: baseY, y1: baseY + 0.022, w: hwH * 2 + 0.06, d: hdH * 2 + 0.08, side: CityPalette.stoneDark, top: CityPalette.stone)
            mb.box(cx: cx, cz: cz - hd * 0.08, y0: baseY + 0.022, y1: baseY + 0.022 + wallH, w: hwH * 2, d: hdH * 2, side: CityPalette.stoneLight)
            mb.gable(cx: cx, cz: cz - hd * 0.08, baseY: baseY + 0.022 + wallH, w: hwH * 2 + 0.03, d: hdH * 2 + 0.03, h: 0.055 * h, ridgeAlongX: true, roof: CityPalette.terracotta, gableColor: CityPalette.stoneLight)
            for ci in 0..<5 {
                let px = cx + (Float(ci) - 2.0) / 2.0 * (hwH * 1.72)
                let pz = cz - hd * 0.08 + hdH + 0.035
                mb.cylinder(cx: px, cz: pz, y0: baseY + 0.022, y1: baseY + 0.022 + wallH, rBottom: 0.017, rTop: 0.015, segments: 8, side: CityPalette.plasterWhite, capTop: true)
            }
            // Broad steps in front.
            mb.box(cx: cx, cz: cz + hdH + hd * 0.08 + 0.05, y0: baseY, y1: baseY + 0.022, w: hwH * 1.9, d: 0.08, side: CityPalette.stone, top: CityPalette.stoneLight)
        case 1:
            // Medieval town hall with clock tower.
            let wallH = 0.15 * h
            let hwH = hw * 0.82, hdH = hd * 0.42
            mb.box(cx: cx, cz: cz - hd * 0.08, y0: baseY, y1: baseY + wallH, w: hwH * 2, d: hdH * 2, side: CityPalette.stoneLight)
            mb.gable(cx: cx, cz: cz - hd * 0.08, baseY: baseY + wallH, w: hwH * 2 + 0.02, d: hdH * 2 + 0.02, h: 0.07 * h, ridgeAlongX: true, roof: CityPalette.roofSlate, gableColor: CityPalette.stoneLight)
            let tw = hw * 0.30
            let tz = cz + hd * 0.22
            let towerH = (0.30 + 0.05 * block.richness) * h
            mb.box(cx: cx, cz: tz, y0: baseY, y1: baseY + towerH, w: tw * 2, d: tw * 2, side: CityPalette.stone, top: nil)
            mb.pyramid(cx: cx, cz: tz, baseY: baseY + towerH, w: tw * 2.2, d: tw * 2.2, h: 0.10 * h, roof: CityPalette.roofSlate)
            mb.box(cx: cx, cz: tz + tw + 0.004, y0: baseY + towerH * 0.68, y1: baseY + towerH * 0.68 + tw * 1.0, w: tw * 0.9, d: 0.012, side: CityPalette.plasterCream)
            mb.box(cx: cx, cz: tz + tw + 0.008, y0: baseY + towerH * 0.74, y1: baseY + towerH * 0.82, w: tw * 0.12, d: 0.010, side: CityPalette.black)
        case 2:
            // Domed Renaissance civic palace.
            let wallH = 0.16 * h
            let hwH = hw * 0.86, hdH = hd * 0.46
            mb.box(cx: cx, cz: cz - hd * 0.06, y0: baseY, y1: baseY + wallH, w: hwH * 2, d: hdH * 2, side: CityPalette.plasterOchre)
            mb.box(cx: cx, cz: cz - hd * 0.06, y0: baseY + wallH * 0.42, y1: baseY + wallH * 0.52, w: hwH * 2 + 0.008, d: hdH * 2 + 0.008, side: CityPalette.stoneLight, top: CityPalette.stoneLight)
            let r = min(hwH, hdH) * 0.62
            mb.cylinder(cx: cx, cz: cz - hd * 0.06, y0: baseY + wallH, y1: baseY + wallH + 0.055 * h, rBottom: r, rTop: r * 0.92, segments: 14, side: CityPalette.stoneLight, capTop: false)
            mb.sphere(cx: cx, cy: baseY + wallH + 0.055 * h, cz: cz - hd * 0.06, rx: r * 1.04, ry: r * 0.85, rz: r * 1.04, segments: 14, rings: 6, color: CityPalette.copperGreen)
            mb.cylinder(cx: cx, cz: cz - hd * 0.06, y0: baseY + wallH + 0.055 * h + r * 0.75, y1: baseY + wallH + 0.055 * h + r * 0.75 + 0.035 * h, rBottom: r * 0.22, rTop: 0.005, segments: 8, side: CityPalette.gold, capTop: false)
            for ci in 0..<4 {
                let px = cx + (Float(ci) - 1.5) / 1.5 * (hwH * 1.45)
                let pz = cz - hd * 0.06 + hdH + 0.03
                mb.cylinder(cx: px, cz: pz, y0: baseY, y1: baseY + wallH, rBottom: 0.016, rTop: 0.014, segments: 8, side: CityPalette.plasterCream, capTop: true)
            }
        case 3:
            // Industrial grand hall with a tall clock tower.
            let wallH = 0.15 * h
            let hwH = hw * 0.86, hdH = hd * 0.42
            mb.box(cx: cx, cz: cz - hd * 0.08, y0: baseY, y1: baseY + wallH, w: hwH * 2, d: hdH * 2, side: CityPalette.brick)
            mb.box(cx: cx, cz: cz - hd * 0.08, y0: baseY, y1: baseY + 0.022, w: hwH * 2 + 0.012, d: hdH * 2 + 0.012, side: CityPalette.stoneDark)
            mb.gable(cx: cx, cz: cz - hd * 0.08, baseY: baseY + wallH, w: hwH * 2 + 0.02, d: hdH * 2 + 0.02, h: 0.065 * h, ridgeAlongX: true, roof: CityPalette.roofSlate, gableColor: CityPalette.brick)
            let tw = hw * 0.32
            let tz = cz + hd * 0.22
            let towerH = (0.36 + 0.06 * block.richness) * h
            mb.box(cx: cx, cz: tz, y0: baseY, y1: baseY + towerH, w: tw * 2, d: tw * 2, side: CityPalette.brick)
            for bandY in [0.45, 0.70, 0.90] {
                mb.box(cx: cx, cz: tz, y0: baseY + towerH * Float(bandY), y1: baseY + towerH * Float(bandY) + 0.016, w: tw * 2 + 0.01, d: tw * 2 + 0.01, side: CityPalette.stoneLight)
            }
            mb.box(cx: cx, cz: tz + tw + 0.006, y0: baseY + towerH * 0.74, y1: baseY + towerH * 0.74 + tw * 1.05, w: tw * 0.95, d: 0.012, side: CityPalette.plasterCream)
            mb.box(cx: cx, cz: tz + tw + 0.010, y0: baseY + towerH * 0.80, y1: baseY + towerH * 0.80 + tw * 0.16, w: tw * 0.10, d: 0.010, side: CityPalette.black)
            mb.pyramid(cx: cx, cz: tz, baseY: baseY + towerH, w: tw * 2.25, d: tw * 2.25, h: 0.11 * h, roof: CityPalette.roofSlate)
            mb.cylinder(cx: cx, cz: tz, y0: baseY + towerH + 0.11 * h, y1: baseY + towerH + 0.17 * h, rBottom: 0.012, rTop: 0.002, segments: 6, side: CityPalette.gold, capTop: false)
        case 4:
            // Modern civic centre: wide glazed slab with white roof and tower.
            let wallH = 0.14 * h
            let hwH = hw * 0.88, hdH = hd * 0.44
            mb.box(cx: cx, cz: cz - hd * 0.06, y0: baseY, y1: baseY + wallH, w: hwH * 2, d: hdH * 2, side: CityPalette.concreteLight)
            mb.box(cx: cx, cz: cz - hd * 0.06, y0: baseY + wallH * 0.22, y1: baseY + wallH * 0.84, w: hwH * 2 + 0.010, d: hdH * 2 + 0.010, side: CityPalette.glassBlue)
            mb.box(cx: cx, cz: cz - hd * 0.06, y0: baseY + wallH, y1: baseY + wallH + 0.022, w: hwH * 2 + 0.05, d: hdH * 2 + 0.05, side: CityPalette.plasterWhite, top: CityPalette.plasterWhite)
            let tw = hw * 0.20
            mb.box(cx: cx, cz: cz - hd * 0.10, y0: baseY + wallH + 0.022, y1: baseY + wallH + 0.22 * h, w: tw * 2, d: tw * 2, side: CityPalette.glassDark)
            mb.box(cx: cx, cz: cz - hd * 0.10, y0: baseY + wallH + 0.22 * h, y1: baseY + wallH + 0.25 * h, w: tw * 2.2, d: tw * 2.2, side: CityPalette.neon, top: CityPalette.neon, emissive: 1.1)
            mb.cylinder(cx: cx, cz: cz - hd * 0.10, y0: baseY + wallH + 0.25 * h, y1: baseY + wallH + 0.33 * h, rBottom: 0.007, rTop: 0.002, segments: 5, side: CityPalette.steel, capTop: false)
            for ci in 0..<5 {
                let px = cx + (Float(ci) - 2.0) / 2.0 * (hwH * 1.80)
                let pz = cz - hd * 0.06 + hdH + 0.04
                mb.cylinder(cx: px, cz: pz, y0: baseY, y1: baseY + wallH * 0.86, rBottom: 0.015, rTop: 0.015, segments: 8, side: CityPalette.plasterWhite, capTop: false)
            }
        default:
            // Information-age glass civic tower with a luminous crown.
            let hwH = hw * 0.62, hdH = hd * 0.56
            let H = (0.46 + 0.10 * block.richness) * h
            mb.box(cx: cx, cz: cz - hd * 0.05, y0: baseY, y1: baseY + 0.10 * h, w: hw * 1.84, d: hd * 0.80, side: CityPalette.concreteLight)
            mb.box(cx: cx, cz: cz - hd * 0.05, y0: baseY + 0.035 * h, y1: baseY + 0.085 * h, w: hw * 1.84 + 0.010, d: hd * 0.80 + 0.010, side: CityPalette.glassTeal)
            mb.box(cx: cx, cz: cz, y0: baseY + 0.10 * h, y1: baseY + H * 0.84, w: hwH * 2, d: hdH * 2, side: CityPalette.glassBlue, top: CityPalette.glassBlue)
            mb.box(cx: cx, cz: cz, y0: baseY + H * 0.84, y1: baseY + H, w: hwH * 1.3, d: hdH * 1.3, side: CityPalette.glassLight, top: CityPalette.glassLight)
            var yb = baseY + 0.15 * h
            while yb < baseY + H * 0.82 {
                mb.box(cx: cx, cz: cz, y0: yb, y1: yb + 0.014, w: hwH * 2 + 0.008, d: hdH * 2 + 0.008, side: CityPalette.plasterWhite)
                yb += 0.07
            }
            mb.box(cx: cx, cz: cz, y0: baseY + H, y1: baseY + H + 0.022, w: hwH * 1.1, d: hdH * 1.1, side: CityPalette.neon, top: CityPalette.neon, emissive: 1.3)
            mb.cylinder(cx: cx, cz: cz, y0: baseY + H + 0.022, y1: baseY + H + 0.10, rBottom: 0.008, rTop: 0.002, segments: 5, side: CityPalette.steel, capTop: true)
        }
    }

    // MARK: Temples and places of worship

    static func addTemple(_ mb: inout CityMeshBuilder, block: CityBlock, cx: Float, cz: Float, hw: Float, hd: Float, baseY: Float, b: Int, h: Float) {
        switch b {
        case 0:
            // Stepped sandstone shrine.
            let steps = 3
            for s in 0..<steps {
                let f = 1.0 - Float(s) * 0.22
                let w = hw * 1.10 * f, d = hd * 1.10 * f
                let y0 = baseY + Float(s) * 0.048 * h
                let col = s % 2 == 0 ? CityPalette.sand : CityPalette.sandDark
                mb.box(cx: cx, cz: cz, y0: y0, y1: y0 + 0.050 * h, w: w * 2, d: d * 2, side: col, top: col)
            }
            let topY = baseY + Float(steps) * 0.048 * h
            mb.box(cx: cx, cz: cz, y0: topY, y1: topY + 0.055 * h, w: hw * 0.46, d: hd * 0.48, side: CityPalette.sandDark, top: CityPalette.sand)
            mb.cylinder(cx: cx, cz: cz, y0: topY + 0.055 * h, y1: topY + 0.055 * h + 0.055 * h, rBottom: 0.038, rTop: 0.004, segments: 8, side: CityPalette.gold, capTop: false)
            // Altar in front.
            mb.cylinder(cx: cx, cz: cz + hd * 0.62, y0: baseY, y1: baseY + 0.026, rBottom: 0.060, rTop: 0.055, segments: 10, side: CityPalette.stoneLight, top: CityPalette.stoneLight)
            mb.cylinder(cx: cx, cz: cz + hd * 0.62, y0: baseY + 0.026, y1: baseY + 0.050, rBottom: 0.028, rTop: 0.022, segments: 8, side: CityPalette.gold, top: CityPalette.gold)
        case 1:
            // Parish church with a spire.
            let wallH = 0.15 * h
            let hwN = hw * 0.62, hdN = hd * 0.44
            mb.box(cx: cx - hw * 0.10, cz: cz - hd * 0.06, y0: baseY, y1: baseY + wallH, w: hwN * 2, d: hdN * 2, side: CityPalette.stoneLight)
            mb.gable(cx: cx - hw * 0.10, cz: cz - hd * 0.06, baseY: baseY + wallH, w: hwN * 2 + 0.02, d: hdN * 2 + 0.02, h: 0.10 * h, ridgeAlongX: true, roof: CityPalette.roofSlate, gableColor: CityPalette.stoneLight)
            let tw = hw * 0.24
            let tx = cx + hw * 0.52, tz = cz + hd * 0.12
            let towerH = (0.30 + 0.06 * block.richness) * h
            mb.box(cx: tx, cz: tz, y0: baseY, y1: baseY + towerH, w: tw * 2, d: tw * 2, side: CityPalette.stoneLight)
            mb.pyramid(cx: tx, cz: tz, baseY: baseY + towerH, w: tw * 2.1, d: tw * 2.1, h: 0.16 * h, roof: CityPalette.roofSlate)
            mb.box(cx: tx, cz: tz + tw + 0.004, y0: baseY + towerH * 0.70, y1: baseY + towerH * 0.70 + tw * 0.8, w: tw * 0.6, d: 0.010, side: CityPalette.glassDark)
        case 2:
            // Domed basilica.
            let wallH = 0.15 * h
            let s = min(hw, hd) * 0.72
            mb.box(cx: cx, cz: cz, y0: baseY, y1: baseY + wallH, w: s * 2, d: s * 2, side: CityPalette.stoneLight)
            mb.box(cx: cx, cz: cz, y0: baseY + wallH * 0.45, y1: baseY + wallH * 0.56, w: s * 2 + 0.010, d: s * 2 + 0.010, side: CityPalette.plasterCream)
            mb.cylinder(cx: cx, cz: cz, y0: baseY + wallH, y1: baseY + wallH + 0.055 * h, rBottom: s * 0.62, rTop: s * 0.58, segments: 14, side: CityPalette.plasterCream, capTop: false)
            mb.sphere(cx: cx, cy: baseY + wallH + 0.055 * h, cz: cz, rx: s * 0.66, ry: s * 0.60, rz: s * 0.66, segments: 14, rings: 6, color: CityPalette.gold)
            mb.cylinder(cx: cx, cz: cz, y0: baseY + wallH + 0.055 * h + s * 0.52, y1: baseY + wallH + 0.055 * h + s * 0.52 + 0.04 * h, rBottom: 0.012, rTop: 0.004, segments: 6, side: CityPalette.gold, capTop: false)
            for ci in 0..<4 {
                let px = cx + (Float(ci) - 1.5) / 1.5 * (s * 0.78)
                mb.cylinder(cx: px, cz: cz + s + 0.025, y0: baseY, y1: baseY + wallH, rBottom: 0.014, rTop: 0.012, segments: 8, side: CityPalette.plasterWhite, capTop: true)
            }
        case 3:
            // Gothic revival church with a tall spire.
            let wallH = 0.17 * h
            let hwN = hw * 0.58, hdN = hd * 0.42
            mb.box(cx: cx - hw * 0.12, cz: cz - hd * 0.06, y0: baseY, y1: baseY + wallH, w: hwN * 2, d: hdN * 2, side: CityPalette.stone)
            mb.gable(cx: cx - hw * 0.12, cz: cz - hd * 0.06, baseY: baseY + wallH, w: hwN * 2 + 0.02, d: hdN * 2 + 0.02, h: 0.11 * h, ridgeAlongX: true, roof: CityPalette.roofSlate, gableColor: CityPalette.stone)
            let tw = hw * 0.26
            let tx = cx + hw * 0.50, tz = cz + hd * 0.12
            let towerH = (0.34 + 0.08 * block.richness) * h
            mb.box(cx: tx, cz: tz, y0: baseY, y1: baseY + towerH, w: tw * 2, d: tw * 2, side: CityPalette.stone)
            mb.pyramid(cx: tx, cz: tz, baseY: baseY + towerH, w: tw * 2.1, d: tw * 2.1, h: 0.22 * h, roof: CityPalette.roofSlate)
            mb.cylinder(cx: tx, cz: tz, y0: baseY + towerH + 0.21 * h, y1: baseY + towerH + 0.30 * h, rBottom: 0.010, rTop: 0.002, segments: 5, side: CityPalette.gold, capTop: false)
        default:
            // Modern sanctuary: tapered white shell with a glazed front and spire.
            let s = min(hw, hd)
            let H = 0.24 * h
            mb.frustum(cx: cx, cz: cz, y0: baseY, y1: baseY + H, bottomW: s * 1.85, bottomD: s * 1.80, topW: s * 1.05, topD: s * 1.05, side: CityPalette.plasterWhite, top: CityPalette.concreteLight)
            mb.box(cx: cx, cz: cz + s * 0.86, y0: baseY, y1: baseY + H * 0.78, w: s * 0.72, d: 0.016, side: CityPalette.glassTeal, top: CityPalette.glassTeal, emissive: 0.1)
            mb.pyramid(cx: cx, cz: cz, baseY: baseY + H, w: s * 1.0, d: s * 1.0, h: 0.10 * h, roof: CityPalette.glassBlue, emissive: 0.12)
            mb.cylinder(cx: cx, cz: cz, y0: baseY + H + 0.10 * h, y1: baseY + H + 0.24 * h, rBottom: 0.012, rTop: 0.002, segments: 6, side: CityPalette.gold, top: CityPalette.gold, capTop: false, emissive: 0.4)
        }
    }

    // MARK: Workshops and factories

    static func addWorkshop(_ mb: inout CityMeshBuilder, block: CityBlock, cx: Float, cz: Float, hw: Float, hd: Float, baseY: Float, b: Int, h: Float) {
        let v = block.variant, t = block.tint
        if b <= 2 {
            let wallH = (0.085 + 0.045 * v) * h
            let wall: SIMD3<Float> = b == 0 ? cityMix(CityPalette.mudWall, CityPalette.wood, v) : cityMix(CityPalette.wood, CityPalette.stone, v)
            let roof = b == 0 ? CityPalette.thatchDark : cityMix(CityPalette.roofRed, CityPalette.roofBrown, v)
            mb.box(cx: cx, cz: cz - hd * 0.04, y0: baseY, y1: baseY + wallH, w: hw * 1.36, d: hd * 1.20, side: wall)
            mb.gable(cx: cx, cz: cz - hd * 0.04, baseY: baseY + wallH, w: hw * 1.38, d: hd * 1.22, h: 0.05 * h, ridgeAlongX: true, roof: roof, gableColor: wall)
            // Open lean-to and crates.
            mb.box(cx: cx + hw * 0.50, cz: cz + hd * 0.34, y0: baseY, y1: baseY + wallH * 0.55, w: hw * 0.42, d: hd * 0.34, side: CityPalette.woodLight)
            for k in 0..<3 {
                mb.box(cx: cx - hw * 0.30 + Float(k) * 0.07, cz: cz + hd * 0.78, y0: baseY, y1: baseY + 0.034, w: 0.036, d: 0.036, side: cityMix(CityPalette.woodLight, CityPalette.wood, cityHash(t, Float(k))))
            }
            if b >= 1 {
                mb.box(cx: cx - hw * 0.48, cz: cz - hd * 0.42, y0: baseY + wallH, y1: baseY + wallH + 0.075 * h, w: 0.040, d: 0.040, side: CityPalette.stoneDark)
            }
        } else if b == 3 {
            // Industrial factory: long brick shed with saw-tooth roof and chimneys.
            let wallH = 0.14 * h
            let hwF = hw * 0.88, hdF = hd * 0.42
            let fz = cz - hd * 0.06
            mb.box(cx: cx, cz: fz, y0: baseY, y1: baseY + wallH, w: hwF * 2, d: hdF * 2, side: CityPalette.brick)
            mb.box(cx: cx, cz: fz, y0: baseY + wallH * 0.34, y1: baseY + wallH * 0.74, w: hwF * 2 + 0.010, d: hdF * 2 + 0.010, side: CityPalette.glassWarm, emissive: 0.08)
            let teeth = 4
            for k in 0..<teeth {
                let segW = hwF * 2 / Float(teeth)
                let tx = cx - hwF + segW * (Float(k) + 0.5)
                mb.gable(cx: tx, cz: fz, baseY: baseY + wallH, w: segW * 1.02, d: hdF * 2, h: 0.048 * h, ridgeAlongX: false, roof: CityPalette.roofSlate, gableColor: CityPalette.brick)
            }
            for sx in [Float(-1), Float(1)] {
                let chx = cx + sx * hwF * 0.72
                let chz = fz - hdF * 0.55
                let chH = (0.30 + 0.08 * v) * h
                mb.cylinder(cx: chx, cz: chz, y0: baseY, y1: baseY + chH, rBottom: 0.036, rTop: 0.026, segments: 10, side: CityPalette.brickDark, top: CityPalette.black, capTop: true)
                mb.cylinder(cx: chx, cz: chz, y0: baseY + chH * 0.86, y1: baseY + chH * 0.92, rBottom: 0.034, rTop: 0.032, segments: 10, side: CityPalette.stoneLight, capTop: false)
            }
        } else {
            // Modern factory / business park: wide flat-roofed shed with glass ribbons.
            let wallH = (0.085 + 0.035 * v) * h
            let hwF = hw * 0.90, hdF = hd * 0.68
            let wall = b == 4 ? CityPalette.concreteLight : CityPalette.plasterWhite
            mb.box(cx: cx, cz: cz, y0: baseY, y1: baseY + wallH, w: hwF * 2, d: hdF * 2, side: wall)
            mb.box(cx: cx, cz: cz, y0: baseY + wallH * 0.28, y1: baseY + wallH * 0.78, w: hwF * 2 + 0.010, d: hdF * 2 + 0.010, side: CityPalette.glassBlue)
            mb.box(cx: cx, cz: cz, y0: baseY + wallH, y1: baseY + wallH + 0.016, w: hwF * 2 + 0.03, d: hdF * 2 + 0.03, side: CityPalette.concreteDark)
            if b >= 5 {
                mb.box(cx: cx, cz: cz, y0: baseY + wallH + 0.016, y1: baseY + wallH + 0.040 * h, w: hwF * 1.2, d: hdF * 1.0, side: CityPalette.glassTeal, top: CityPalette.glassLight, emissive: 0.12)
            }
            for sx in [Float(-1), Float(1)] {
                mb.box(cx: cx + sx * hwF * 0.55, cz: cz - hdF * 0.35, y0: baseY + wallH + 0.016, y1: baseY + wallH + 0.062 * h, w: 0.06, d: 0.07, side: CityPalette.steel, top: CityPalette.steelDark)
            }
        }
    }

    // MARK: Parks

    static func addPark(_ mb: inout CityMeshBuilder, block: CityBlock, cx: Float, cz: Float, hw: Float, hd: Float, baseY: Float, h: Float, season: CitySeason = .summer, seasonStrength: Float = 0.5) {
        mb.box(cx: cx, cz: cz, y0: baseY, y1: baseY + 0.010, w: hw * 2 * 0.96, d: hd * 2 * 0.96, side: CityPalette.grass, top: CityPalette.grass)
        let v = block.variant, t = block.tint
        // Cross paths.
        mb.box(cx: cx, cz: cz, y0: baseY + 0.010, y1: baseY + 0.016, w: hw * 1.9, d: 0.055, side: cityRGB(0.55, 0.50, 0.40), top: cityRGB(0.60, 0.55, 0.44))
        mb.box(cx: cx, cz: cz, y0: baseY + 0.010, y1: baseY + 0.016, w: 0.055, d: hd * 1.9, side: cityRGB(0.55, 0.50, 0.40), top: cityRGB(0.60, 0.55, 0.44))
        // Pond.
        if t > 0.58 {
            let px = cx + hw * 0.34, pz = cz - hd * 0.30
            mb.disc(cx: px, cz: pz, y: baseY + 0.018, rx: hw * 0.44, rz: hd * 0.34, segments: 16, color: CityPalette.water, emissive: -1)
            mb.disc(cx: px - hw * 0.06, cz: pz - hd * 0.04, y: baseY + 0.0185, rx: hw * 0.20, rz: hd * 0.14, segments: 12, color: cityRGB(0.20, 0.46, 0.62), emissive: -1)
        }
        // Trees: mix of broadleaf and conifers.
        let count = 6 + Int(v * 5.0)
        for i in 0..<count {
            let fx = cityHash(v + Float(i) * 1.37, t + 0.7)
            let fz = cityHash(v + Float(i) * 2.11, t + 3.1)
            let tx = cx + (fx - 0.5) * hw * 1.70
            let tz = cz + (fz - 0.5) * hd * 1.70
            // Keep the path cross and pond clear.
            if abs(tx - cx) < 0.07 || abs(tz - cz) < 0.07 { continue }
            if t > 0.58 && (tx - cx) > -hw * 0.16 && (tz - cz) < hd * 0.10 { continue }
            let leafRoll = cityHash(v + Float(i) * 3.3, t + 5.9)
            let treeScale = (0.40 + 0.24 * cityHash(t + Float(i) * 1.7, v + 4.1)) * h
            let treeKind = leafRoll > 0.62 ? kConifer : kBroadleaf
            addEnvTree(&mb, x: tx, z: tz, kind: treeKind, scale: treeScale,
                       variant: cityHash(v + Float(i) * 2.7, t + 9.3), y: baseY + 0.010,
                       season: season, seasonStrength: seasonStrength)
        }
        // Benches along the paths.
        for k in 0..<2 {
            let bx = cx + (k == 0 ? -1 : 1) * hw * 0.52
            mb.box(cx: bx, cz: cz + 0.075, y0: baseY + 0.010, y1: baseY + 0.040, w: 0.060, d: 0.022, side: CityPalette.woodLight)
        }
    }

    // MARK: Plazas

    static func addPlaza(_ mb: inout CityMeshBuilder, block: CityBlock, cx: Float, cz: Float, hw: Float, hd: Float, baseY: Float, h: Float, season: CitySeason = .summer, seasonStrength: Float = 0.5, settlement: SettlementClass = .city) {
        let m = min(hw, hd)
        if settlement == .village {
            // Village green: a trodden earth-and-grass square with a simple stone
            // well under a little thatched hood and a broadleaf tree — no fountain,
            // statue or bright flower beds.
            let earth = cityRGB(0.36, 0.31, 0.23)
            let grass = seasonalGround(cityRGB(0.25, 0.33, 0.19), biome: .grassland, season: season, strength: seasonStrength)
            mb.box(cx: cx, cz: cz, y0: baseY, y1: baseY + 0.008, w: hw * 1.72, d: hd * 1.72,
                   side: cityShade(earth, 0.84), top: cityMix(earth, grass, 0.42))
            mb.disc(cx: cx, cz: cz, y: baseY + 0.009, rx: m * 0.58, rz: m * 0.54, segments: 18,
                    color: cityMix(earth, grass, 0.30))
            let r = min(0.050, m * 0.24)
            // Stone well curb, dark water, two timber posts and a little thatched roof.
            mb.cylinder(cx: cx, cz: cz, y0: baseY + 0.009, y1: baseY + 0.046, rBottom: r, rTop: r * 0.92,
                        segments: 12, side: CityPalette.stoneDark, top: CityPalette.stone, capTop: false)
            mb.disc(cx: cx, cz: cz, y: baseY + 0.040, rx: r * 0.72, rz: r * 0.72, segments: 12,
                    color: cityRGB(0.06, 0.09, 0.10))
            for sx in [Float(-1), Float(1)] {
                mb.box(cx: cx + sx * r * 0.74, cz: cz, y0: baseY + 0.010, y1: baseY + 0.112,
                       w: 0.010, d: 0.010, side: CityPalette.woodDark)
            }
            mb.box(cx: cx, cz: cz, y0: baseY + 0.112, y1: baseY + 0.121, w: r * 2.2, d: 0.038, side: CityPalette.wood)
            mb.gable(cx: cx, cz: cz, baseY: baseY + 0.121, w: r * 2.5, d: 0.070, h: 0.038,
                     ridgeAlongX: true, roof: CityPalette.thatch, gableColor: CityPalette.wood)
            // Two rough split-log benches.
            for k in 0..<2 {
                let bx = cx + (k == 0 ? -1 : 1) * hw * 0.52
                mb.box(cx: bx, cz: cz + hd * 0.46, y0: baseY + 0.008, y1: baseY + 0.034,
                       w: 0.070, d: 0.022, side: CityPalette.wood, top: CityPalette.woodLight)
            }
            addEnvTree(&mb, x: cx - hw * 0.46, z: cz - hd * 0.40, kind: kBroadleaf, scale: 0.46,
                       variant: block.tint, y: baseY + 0.009, season: season, seasonStrength: seasonStrength)
            return
        }
        // Paved square with tile bands.
        mb.box(cx: cx, cz: cz, y0: baseY, y1: baseY + 0.012, w: hw * 2 * 0.96, d: hd * 2 * 0.96, side: CityPalette.stoneDark, top: cityRGB(0.56, 0.53, 0.48))
        mb.disc(cx: cx, cz: cz, y: baseY + 0.013, rx: m * 0.62, rz: m * 0.62, segments: 20, color: cityRGB(0.66, 0.62, 0.55))
        if block.tint > 0.55 {
            // Statue on a stone pedestal.
            mb.box(cx: cx, cz: cz, y0: baseY + 0.012, y1: baseY + 0.070 * h, w: m * 0.44, d: m * 0.44, side: CityPalette.stoneLight, top: CityPalette.stoneLight)
            mb.frustum(cx: cx, cz: cz, y0: baseY + 0.070 * h, y1: baseY + 0.070 * h + 0.22 * h, bottomW: m * 0.20, bottomD: m * 0.20, topW: m * 0.10, topD: m * 0.10, side: CityPalette.gold, top: CityPalette.gold)
            mb.sphere(cx: cx, cy: baseY + 0.070 * h + 0.22 * h + 0.035, cz: cz, rx: 0.038, ry: 0.042, rz: 0.038, segments: 8, rings: 5, color: CityPalette.gold)
        } else {
            // Fountain: stone basin, water, jet.
            let r = m * 0.40
            mb.cylinder(cx: cx, cz: cz, y0: baseY + 0.012, y1: baseY + 0.050, rBottom: r, rTop: r, segments: 16, side: CityPalette.stone, top: CityPalette.stoneLight, capTop: true)
            mb.disc(cx: cx, cz: cz, y: baseY + 0.052, rx: r * 0.86, rz: r * 0.86, segments: 16, color: cityRGB(0.24, 0.52, 0.68), emissive: -1)
            mb.cylinder(cx: cx, cz: cz, y0: baseY + 0.052, y1: baseY + 0.052 + 0.095 * h, rBottom: 0.024, rTop: 0.014, segments: 8, side: CityPalette.stoneLight, top: CityPalette.stoneLight)
            mb.sphere(cx: cx, cy: baseY + 0.052 + 0.105 * h, cz: cz, rx: 0.028, ry: 0.036, rz: 0.028, segments: 7, rings: 5, color: cityRGB(0.72, 0.90, 1.0), emissive: 0.3)
        }
        // Flower beds and benches at the corners.
        for k in 0..<4 {
            let sx: Float = (k & 1) == 0 ? -1 : 1
            let sz: Float = (k & 2) == 0 ? -1 : 1
            let bx = cx + sx * hw * 0.68, bz = cz + sz * hd * 0.66
            mb.box(cx: bx, cz: bz, y0: baseY + 0.012, y1: baseY + 0.036, w: 0.085, d: 0.085, side: CityPalette.stoneDark, top: CityPalette.grass)
            let bloom = cityMix(CityPalette.leafMid, CityPalette.awnings[(Int(block.tint * 6.0) + k) % 6], 0.42)
            mb.sphere(cx: bx, cy: baseY + 0.050, cz: bz, rx: 0.034, ry: 0.022, rz: 0.034, segments: 6, rings: 4, color: bloom)
        }
    }

    // MARK: Landmark (city centre)

    static func addLandmark(_ mb: inout CityMeshBuilder, block: CityBlock, cx: Float, cz: Float, hw: Float, hd: Float, baseY: Float, b: Int, h: Float) {
        let v = block.variant, t = block.tint
        switch b {
        case 0:
            // Great ziggurat: four shrinking terraces with a shrine on top.
            let levels = 4
            for s in 0..<levels {
                let f = 1.70 - Float(s) * 0.355
                let y0 = baseY + Float(s) * 0.060 * h
                let col = s % 2 == 0 ? CityPalette.sand : CityPalette.sandDark
                mb.box(cx: cx, cz: cz, y0: y0, y1: y0 + 0.062 * h, w: hw * f, d: hd * f * 1.04, side: col, top: s == levels - 1 ? CityPalette.stoneLight : col)
            }
            let topY = baseY + Float(levels) * 0.060 * h
            mb.box(cx: cx, cz: cz, y0: topY, y1: topY + 0.070 * h, w: hw * 0.46, d: hd * 0.48, side: CityPalette.stoneLight, top: CityPalette.stoneLight)
            mb.cylinder(cx: cx, cz: cz, y0: topY + 0.070 * h, y1: topY + 0.070 * h + 0.070 * h, rBottom: 0.050, rTop: 0.004, segments: 8, side: CityPalette.gold, top: CityPalette.gold, capTop: false)
            // Grand stairway down the front.
            for st in 0..<5 {
                let ff = Float(st) / 4.0
                mb.box(cx: cx, cz: cz + hd * (0.96 - 0.10 * ff), y0: baseY + (0.060 * (1 - ff)) * h, y1: baseY + (0.060 * (1 - ff)) * h + 0.018, w: hw * 0.44, d: 0.09, side: CityPalette.sandDark, top: CityPalette.sand)
            }
        case 1:
            // Fortress-cathedral: keep, four corner towers, tall central spire.
            let keepH = 0.24 * h
            mb.box(cx: cx, cz: cz, y0: baseY, y1: baseY + keepH, w: hw * 1.05, d: hd * 1.05, side: CityPalette.stone, top: CityPalette.stoneDark)
            let tw = hw * 0.34
            for sx in [Float(-1), Float(1)] {
                for sz in [Float(-1), Float(1)] {
                    let tx = cx + sx * hw * 0.72, tz = cz + sz * hd * 0.72
                    let th = (0.30 + 0.05 * cityHash(v + sx, t + sz)) * h
                    mb.box(cx: tx, cz: tz, y0: baseY, y1: baseY + th, w: tw * 2, d: tw * 2, side: CityPalette.stone, top: CityPalette.stoneDark)
                    mb.pyramid(cx: tx, cz: tz, baseY: baseY + th, w: tw * 2.2, d: tw * 2.2, h: 0.085 * h, roof: CityPalette.roofSlate)
                }
            }
            let cw = hw * 0.40
            let spireH = 0.56 * h
            mb.box(cx: cx, cz: cz, y0: baseY + keepH - 0.02, y1: baseY + spireH, w: cw * 2, d: cw * 2, side: CityPalette.stoneLight)
            mb.box(cx: cx, cz: cz, y0: baseY + spireH, y1: baseY + spireH + 0.025, w: cw * 2.2, d: cw * 2.2, side: CityPalette.stoneDark)
            mb.pyramid(cx: cx, cz: cz, baseY: baseY + spireH + 0.025, w: cw * 2.0, d: cw * 2.0, h: 0.20 * h, roof: CityPalette.roofRed)
            mb.cylinder(cx: cx, cz: cz, y0: baseY + spireH + 0.225 * h, y1: baseY + spireH + 0.285 * h, rBottom: 0.008, rTop: 0.002, segments: 5, side: CityPalette.gold, capTop: false)
            // Gatehouse arch on the front.
            mb.box(cx: cx, cz: cz + hd * 0.60, y0: baseY, y1: baseY + 0.11 * h, w: hw * 0.34, d: hd * 0.24, side: CityPalette.stoneDark, top: CityPalette.stone)
            mb.box(cx: cx, cz: cz + hd * 0.74, y0: baseY, y1: baseY + 0.068 * h, w: hw * 0.14, d: 0.02, side: CityPalette.woodDark)
        case 2:
            // Grand palace with wings, central drum and dome.
            let wingH = 0.16 * h
            mb.box(cx: cx, cz: cz, y0: baseY, y1: baseY + wingH, w: hw * 1.80, d: hd * 0.80, side: CityPalette.plasterCream)
            mb.box(cx: cx, cz: cz, y0: baseY + wingH * 0.42, y1: baseY + wingH * 0.54, w: hw * 1.80 + 0.01, d: hd * 0.80 + 0.01, side: CityPalette.stoneLight, top: CityPalette.stoneLight)
            mb.gable(cx: cx, cz: cz, baseY: baseY + wingH, w: hw * 1.82, d: hd * 0.82, h: 0.050 * h, ridgeAlongX: true, roof: CityPalette.roofSlate, gableColor: CityPalette.plasterCream)
            let mainH = 0.24 * h
            mb.box(cx: cx, cz: cz - hd * 0.04, y0: baseY, y1: baseY + mainH, w: hw * 0.88, d: hd * 0.92, side: CityPalette.plasterOchre)
            let r = min(hw, hd) * 0.46
            mb.cylinder(cx: cx, cz: cz - hd * 0.04, y0: baseY + mainH, y1: baseY + mainH + 0.065 * h, rBottom: r, rTop: r * 0.93, segments: 16, side: CityPalette.plasterCream, capTop: false)
            mb.sphere(cx: cx, cy: baseY + mainH + 0.065 * h, cz: cz - hd * 0.04, rx: r * 1.06, ry: r * 0.95, rz: r * 1.06, segments: 16, rings: 7, color: CityPalette.copperGreen)
            mb.cylinder(cx: cx, cz: cz - hd * 0.04, y0: baseY + mainH + 0.065 * h + r * 0.86, y1: baseY + mainH + 0.065 * h + r * 0.86 + 0.07 * h, rBottom: r * 0.16, rTop: 0.004, segments: 8, side: CityPalette.gold, capTop: false)
            // Portico columns.
            for ci in 0..<6 {
                let px = cx + (Float(ci) - 2.5) / 2.5 * (hw * 0.72)
                let pz = cz - hd * 0.04 + hd * 0.46 + 0.035
                mb.cylinder(cx: px, cz: pz, y0: baseY, y1: baseY + mainH, rBottom: 0.016, rTop: 0.014, segments: 8, side: CityPalette.plasterWhite, capTop: true)
            }
            mb.box(cx: cx, cz: cz - hd * 0.04 + hd * 0.46 + 0.035, y0: baseY + mainH, y1: baseY + mainH + 0.030, w: hw * 0.86, d: 0.09, side: CityPalette.stoneLight, top: CityPalette.stoneLight)
        case 3:
            // Industrial city hall: hall + clock tower + spire.
            let hallH = 0.17 * h
            mb.box(cx: cx, cz: cz - hd * 0.10, y0: baseY, y1: baseY + hallH, w: hw * 1.78, d: hd * 0.80, side: CityPalette.brick)
            mb.box(cx: cx, cz: cz - hd * 0.10, y0: baseY, y1: baseY + 0.025, w: hw * 1.80, d: hd * 0.82, side: CityPalette.stoneDark)
            mb.gable(cx: cx, cz: cz - hd * 0.10, baseY: baseY + hallH, w: hw * 1.80, d: hd * 0.82, h: 0.060 * h, ridgeAlongX: true, roof: CityPalette.roofSlate, gableColor: CityPalette.brick)
            let tw = hw * 0.34
            let tz = cz + hd * 0.18
            let towerH = 0.44 * h
            mb.box(cx: cx, cz: tz, y0: baseY, y1: baseY + towerH, w: tw * 2, d: tw * 2, side: CityPalette.brick)
            mb.box(cx: cx, cz: tz, y0: baseY, y1: baseY + 0.035, w: tw * 2 + 0.012, d: tw * 2 + 0.012, side: CityPalette.stoneDark)
            for bandY in [0.36, 0.62, 0.84] {
                mb.box(cx: cx, cz: tz, y0: baseY + towerH * Float(bandY), y1: baseY + towerH * Float(bandY) + 0.020, w: tw * 2 + 0.012, d: tw * 2 + 0.012, side: CityPalette.stoneLight)
            }
            mb.box(cx: cx, cz: tz + tw + 0.006, y0: baseY + towerH * 0.68, y1: baseY + towerH * 0.68 + tw * 1.05, w: tw * 0.92, d: 0.012, side: CityPalette.plasterCream)
            mb.box(cx: cx, cz: tz + tw + 0.010, y0: baseY + towerH * 0.74, y1: baseY + towerH * 0.74 + tw * 0.16, w: tw * 0.10, d: 0.010, side: CityPalette.black)
            mb.pyramid(cx: cx, cz: tz, baseY: baseY + towerH, w: tw * 2.25, d: tw * 2.25, h: 0.14 * h, roof: CityPalette.roofSlate)
            mb.cylinder(cx: cx, cz: tz, y0: baseY + towerH + 0.13 * h, y1: baseY + towerH + 0.22 * h, rBottom: 0.014, rTop: 0.002, segments: 6, side: CityPalette.gold, capTop: false)
            // Corner pavilions.
            for sx in [Float(-1), Float(1)] {
                let px = cx + sx * hw * 0.78
                mb.box(cx: px, cz: cz - hd * 0.10, y0: baseY, y1: baseY + hallH + 0.03, w: hw * 0.32, d: hd * 0.55, side: CityPalette.brick, top: CityPalette.roofSlate)
                mb.pyramid(cx: px, cz: cz - hd * 0.10, baseY: baseY + hallH + 0.03, w: hw * 0.36, d: hd * 0.60, h: 0.065 * h, roof: CityPalette.roofSlate)
            }
        case 4:
            // Modern landmark: stepped glass-and-concrete high-rise with a beacon.
            let H = 0.52 * h
            mb.box(cx: cx, cz: cz, y0: baseY, y1: baseY + 0.10 * h, w: hw * 1.80, d: hd * 0.84, side: CityPalette.concreteLight)
            mb.box(cx: cx, cz: cz, y0: baseY + 0.032 * h, y1: baseY + 0.082 * h, w: hw * 1.80 + 0.010, d: hd * 0.84 + 0.010, side: CityPalette.glassBlue)
            let tiers: [(Float, Float)] = [(1.00, 0.62), (0.78, 0.62), (0.54, 1.0)]
            var y = baseY + 0.10 * h
            for (k, tr) in tiers.enumerated() {
                let segH = H * tr.0 * (k == 0 ? 0.50 : (k == 1 ? 0.30 : 0.20))
                let wF = hw * tr.1
                mb.box(cx: cx, cz: cz, y0: y, y1: y + segH, w: wF * 2, d: hd * tr.1 * 2, side: CityPalette.glassBlue, top: CityPalette.concreteLight)
                var yb = y + 0.055
                while yb < y + segH - 0.02 {
                    mb.box(cx: cx, cz: cz, y0: yb, y1: yb + 0.012, w: wF * 2 + 0.008, d: hd * tr.1 * 2 + 0.008, side: k % 2 == 0 ? CityPalette.concreteLight : CityPalette.steel)
                    yb += 0.070
                }
                y += segH
            }
            mb.box(cx: cx, cz: cz, y0: y, y1: y + 0.020, w: hw * 0.70, d: hd * 0.70, side: CityPalette.neon, top: CityPalette.neon, emissive: 1.3)
            mb.cylinder(cx: cx, cz: cz, y0: y + 0.020, y1: y + 0.150, rBottom: 0.007, rTop: 0.002, segments: 5, side: CityPalette.steel, capTop: true)
            mb.box(cx: cx, cz: cz, y0: y + 0.150, y1: y + 0.168, w: 0.028, d: 0.028, side: CityPalette.beacon, top: CityPalette.beacon, emissive: 1.8)
        default:
            // Orbital-age metropolis: a cluster of glass towers with a luminous crown.
            let specs: [(Float, Float, Float, Float)] = [
                (0.0, 0.0, 0.34, 0.98), (-0.56, 0.16, 0.30, 0.62), (0.54, 0.18, 0.28, 0.56),
                (-0.36, -0.42, 0.26, 0.72), (0.38, -0.40, 0.28, 0.66)
            ]
            let glasses = [CityPalette.glassBlue, CityPalette.glassTeal, CityPalette.glassLight, CityPalette.glassDark]
            for (k, sp) in specs.enumerated() {
                let (dx, dz, wf, hf) = sp
                let sx = cx + dx * hw, sz = cz + dz * hd
                let sw = hw * wf, sd = hd * wf * 1.08
                let H = hf * h * (0.92 + 0.10 * cityHash(v + Float(k) * 0.7, t + 1.9))
                let glass = glasses[(k + Int(t * 4.0)) % glasses.count]
                let baseTop = baseY + H * 0.60
                mb.box(cx: sx, cz: sz, y0: baseY, y1: baseTop, w: sw * 2, d: sd * 2, side: glass, top: glass)
                mb.box(cx: sx, cz: sz, y0: baseTop, y1: baseY + H * 0.84, w: sw * 1.55, d: sd * 1.55, side: glass, top: glass)
                mb.box(cx: sx, cz: sz, y0: baseY + H * 0.84, y1: baseY + H, w: sw * 1.05, d: sd * 1.05, side: CityPalette.concreteLight, top: CityPalette.glassLight)
                var yb = baseY + 0.075
                while yb < baseY + H * 0.98 {
                    let f: Float = yb < baseTop ? 1.0 : (yb < baseY + H * 0.84 ? 0.78 : 0.54)
                    mb.box(cx: sx, cz: sz, y0: yb, y1: yb + 0.014, w: sw * 2 * f + 0.008, d: sd * 2 * f + 0.008, side: k % 2 == 0 ? CityPalette.plasterWhite : CityPalette.steel)
                    yb += 0.072
                }
                let crownC: SIMD3<Float> = k == 0 ? CityPalette.neon : (k % 2 == 0 ? CityPalette.gold : CityPalette.beacon)
                mb.box(cx: sx, cz: sz, y0: baseY + H, y1: baseY + H + (k == 0 ? 0.032 : 0.018), w: sw * (k == 0 ? 1.15 : 0.85), d: sd * (k == 0 ? 1.15 : 0.85), side: crownC, top: crownC, emissive: 1.3)
                if k == 0 {
                    mb.cylinder(cx: sx, cz: sz, y0: baseY + H + 0.032, y1: baseY + H + 0.20, rBottom: 0.010, rTop: 0.002, segments: 6, side: CityPalette.steel, capTop: true)
                    mb.box(cx: sx, cz: sz, y0: baseY + H + 0.20, y1: baseY + H + 0.225, w: 0.036, d: 0.036, side: CityPalette.beacon, top: CityPalette.beacon, emissive: 1.9)
                    // Luminous ring around the crown.
                    mb.cylinder(cx: sx, cz: sz, y0: baseY + H * 0.90, y1: baseY + H * 0.90 + 0.018, rBottom: sw * 1.75, rTop: sw * 1.75, segments: 20, side: CityPalette.neon, top: CityPalette.neon, emissive: 0.9)
                }
            }
        }
    }

    // MARK: Railway station (local frame: X along the tracks, +Z toward the line)

    static func addStationLocal(_ mb: inout CityMeshBuilder, layout: CityMapLayout, block: CityBlock, se: Int, h: Float, baseY: Float) {
        let wb = bucket(for: se)
        let modern = wb >= 4
        let brickC = modern ? CityPalette.concrete : CityPalette.brick
        let trimC = modern ? CityPalette.concreteLight : CityPalette.stoneLight
        let trackZ = block.halfD + 0.20
        let trackHalf = layout.radius + 2.9
        let halfW = block.halfW, halfD = block.halfD

        // Station forecourt.
        mb.box(cx: 0, cz: 0, y0: baseY, y1: baseY + 0.006, w: halfW * 2 * 1.15, d: halfD * 2 * 1.12, side: CityPalette.stoneDark, top: cityRGB(0.56, 0.54, 0.50))

        // Ballast, sleepers and rails running across the countryside.
        mb.box(cx: 0, cz: trackZ, y0: 0.0, y1: 0.020, w: trackHalf * 2, d: 0.13, side: cityRGB(0.30, 0.27, 0.24), top: cityRGB(0.34, 0.31, 0.27))
        var sx = -trackHalf + 0.08
        while sx < trackHalf - 0.05 {
            mb.box(cx: sx, cz: trackZ, y0: 0.020, y1: 0.028, w: 0.038, d: 0.09, side: CityPalette.woodDark)
            sx += 0.075
        }
        for off in [Float(-0.028), Float(0.028)] {
            mb.box(cx: 0, cz: trackZ + off, y0: 0.028, y1: 0.038, w: trackHalf * 2, d: 0.012, side: CityPalette.steel, top: CityPalette.steel)
        }

        // Platform beside the tracks.
        let pzCenter = trackZ - 0.085, pDepth: Float = 0.075
        let pLen = halfW * 2.0
        mb.box(cx: 0, cz: pzCenter, y0: 0.0, y1: 0.068, w: pLen, d: pDepth, side: CityPalette.stoneDark, top: modern ? CityPalette.concreteLight : CityPalette.stone)
        mb.box(cx: 0, cz: pzCenter + pDepth * 0.44, y0: 0.068, y1: 0.071, w: pLen * 0.98, d: 0.014, side: CityPalette.gold, top: CityPalette.gold)

        // Canopy.
        let canopyY = baseY + 0.19 * h
        mb.box(cx: 0, cz: pzCenter - pDepth * 0.22, y0: canopyY, y1: canopyY + 0.014, w: pLen * 0.94, d: pDepth * 2.1, side: modern ? CityPalette.glassBlue : CityPalette.roofSlate, top: modern ? CityPalette.glassBlue : CityPalette.roofSlate)
        for k in 0..<5 {
            let px = -pLen * 0.42 + Float(k) * (pLen * 0.84 / 4.0)
            mb.cylinder(cx: px, cz: pzCenter - pDepth * 0.52, y0: 0.068, y1: canopyY, rBottom: 0.010, rTop: 0.010, segments: 6, side: CityPalette.steel, capTop: false)
        }

        // Station building.
        let bLen = halfW * 1.42
        let bDepth = halfD * 1.38
        let bz = -0.06 * halfD
        let wallH = (modern ? 0.115 : 0.14) * h
        let y0 = baseY + 0.006
        mb.box(cx: 0, cz: bz, y0: y0, y1: y0 + wallH, w: bLen, d: bDepth, side: brickC)
        mb.box(cx: 0, cz: bz, y0: y0, y1: y0 + 0.024, w: bLen + 0.012, d: bDepth + 0.012, side: CityPalette.stoneDark)
        mb.box(cx: 0, cz: bz, y0: y0 + wallH - 0.018, y1: y0 + wallH + 0.010, w: bLen + 0.020, d: bDepth + 0.020, side: trimC)
        mb.gable(cx: 0, cz: bz, baseY: y0 + wallH + 0.010, w: bLen + 0.02, d: bDepth + 0.02, h: 0.060 * h, ridgeAlongX: true, roof: modern ? CityPalette.steel : CityPalette.roofSlate, gableColor: brickC)
        // Glazed front facing the platform and entrance doors.
        let frontZ = bz + bDepth * 0.5 + 0.005
        mb.box(cx: 0, cz: frontZ, y0: y0 + wallH * 0.28, y1: y0 + wallH * 0.80, w: bLen * 0.84, d: 0.010, side: CityPalette.glassWarm, top: CityPalette.glassWarm, emissive: 0.10)
        mb.box(cx: 0, cz: frontZ + 0.004, y0: y0, y1: y0 + wallH * 0.54, w: bLen * 0.20, d: 0.012, side: CityPalette.woodDark)
        mb.box(cx: 0, cz: bz - bDepth * 0.5 - 0.005, y0: y0 + wallH * 0.32, y1: y0 + wallH * 0.76, w: bLen * 0.72, d: 0.010, side: CityPalette.glassDark)
        // Platform name board.
        mb.box(cx: -halfW * 0.34, cz: pzCenter - pDepth * 0.30, y0: canopyY - 0.040, y1: canopyY - 0.016, w: halfW * 0.56, d: 0.010, side: modern ? CityPalette.glassBlue : CityPalette.woodDark, top: CityPalette.plasterCream, emissive: 0.08)

        // Clock tower at one end of the hall.
        let tw = halfW * 0.48
        let tx = halfW * 0.56
        let towerH = (modern ? 0.30 : 0.37 + 0.05 * block.richness) * h
        mb.box(cx: tx, cz: bz, y0: y0, y1: y0 + towerH, w: tw, d: tw, side: brickC)
        mb.box(cx: tx, cz: bz, y0: y0 + towerH * 0.62, y1: y0 + towerH * 0.62 + 0.014, w: tw + 0.012, d: tw + 0.012, side: trimC)
        let faceZ = bz + tw * 0.5 + 0.005
        mb.box(cx: tx, cz: faceZ, y0: y0 + towerH * 0.70, y1: y0 + towerH * 0.70 + tw * 0.62, w: tw * 0.58, d: 0.010, side: CityPalette.plasterCream)
        mb.box(cx: tx, cz: faceZ + 0.004, y0: y0 + towerH * 0.70 + tw * 0.20, y1: y0 + towerH * 0.70 + tw * 0.44, w: tw * 0.10, d: 0.012, side: CityPalette.black)
        mb.pyramid(cx: tx, cz: bz, baseY: y0 + towerH, w: tw * 1.15, d: tw * 1.15, h: 0.11 * h, roof: modern ? CityPalette.steel : CityPalette.roofSlate)
        if modern {
            mb.box(cx: tx, cz: bz, y0: y0 + towerH + 0.11 * h, y1: y0 + towerH + 0.135 * h, w: tw * 0.8, d: tw * 0.8, side: CityPalette.neon, top: CityPalette.neon, emissive: 1.1)
        }
    }

    // MARK: Airport (local frame: Z along the runway, X across it)

    static func addAirportLocal(_ mb: inout CityMeshBuilder, block: CityBlock, h: Float, baseY: Float) {
        let halfW = block.halfW, halfD = block.halfD
        let len = halfD * 2
        let wid = halfW * 2
        let f = CityPartFrame(origin: SIMD3<Float>(0, 0, 0), yaw: 0, scale: 1)
        // Apron / airfield base.
        cityAddBox(&mb, frame: f, center: SIMD3<Float>(0, baseY + 0.008, 0), size: SIMD3<Float>(wid * 0.98, 0.016, len * 0.98), color: cityRGB(0.36, 0.37, 0.39))
        // Runway along local Z, offset to the -X side.
        let rwX: Float = -wid * 0.16
        let rwW: Float = wid * 0.42
        let rLen = len * 0.94
        cityAddBox(&mb, frame: f, center: SIMD3<Float>(rwX, baseY + 0.020, 0), size: SIMD3<Float>(rwW, 0.008, rLen), color: CityPalette.asphalt)
        // Centreline dashes and threshold bars.
        let mark = CityPalette.white
        var dz = -rLen * 0.455
        while dz < rLen * 0.45 {
            cityAddBox(&mb, frame: f, center: SIMD3<Float>(rwX, baseY + 0.0255, dz), size: SIMD3<Float>(0.016, 0.002, 0.115), color: mark, emissive: 0.05)
            dz += 0.21
        }
        for endZ in [-rLen * 0.48, rLen * 0.48] {
            for bI in 0..<4 {
                let bx = rwX - rwW * 0.32 + Float(bI) * rwW * 0.64 / 3.0
                cityAddBox(&mb, frame: f, center: SIMD3<Float>(bx, baseY + 0.0255, endZ), size: SIMD3<Float>(0.015, 0.002, 0.095), color: mark)
            }
        }
        // Taxiway and connectors.
        let txX = rwX + rwW * 0.5 + 0.075
        cityAddBox(&mb, frame: f, center: SIMD3<Float>(txX, baseY + 0.019, 0), size: SIMD3<Float>(0.065, 0.008, rLen * 0.9), color: CityPalette.asphaltLight)
        for zc in [-rLen * 0.32, rLen * 0.32, -rLen * 0.10, rLen * 0.14] {
            cityAddBox(&mb, frame: f, center: SIMD3<Float>((rwX + txX) * 0.5, baseY + 0.019, zc), size: SIMD3<Float>(abs(txX - rwX), 0.008, 0.05), color: CityPalette.asphaltLight)
        }
        // Apron.
        let apX = txX + 0.16
        let apW: Float = min(0.24, wid * 0.34)
        cityAddBox(&mb, frame: f, center: SIMD3<Float>(apX, baseY + 0.018, 0), size: SIMD3<Float>(apW, 0.008, rLen * 0.60), color: cityRGB(0.52, 0.53, 0.55))
        // Terminal along the +X edge.
        let termX = halfW - 0.14
        let termLen = rLen * 0.52
        cityAddBox(&mb, frame: f, center: SIMD3<Float>(termX, baseY + 0.014 + 0.085 * h, 0), size: SIMD3<Float>(0.15, 0.095 * h, termLen), color: CityPalette.concreteLight)
        cityAddBox(&mb, frame: f, center: SIMD3<Float>(termX, baseY + 0.014 + 0.085 * h, 0), size: SIMD3<Float>(0.156, 0.048 * h, termLen * 0.94), color: CityPalette.glassBlue, emissive: 0.08)
        cityAddBox(&mb, frame: f, center: SIMD3<Float>(termX, baseY + 0.014 + 0.138 * h, 0), size: SIMD3<Float>(0.172, 0.016, termLen * 1.03), color: CityPalette.plasterWhite)
        // Jet bridges reaching toward the apron.
        for jb in [-termLen * 0.24, termLen * 0.16] {
            cityAddBox(&mb, frame: f, center: SIMD3<Float>(termX - 0.115, baseY + 0.070, jb), size: SIMD3<Float>(0.10, 0.024, 0.042), color: CityPalette.steel)
        }
        // Control tower.
        let ctZ = -termLen * 0.72
        let ctX = halfW - 0.24
        cityAddCylinder(&mb, frame: f, center: SIMD3<Float>(ctX, baseY + 0.014 + 0.12 * h, ctZ), radius: 0.046, length: 0.24 * h, axis: 1, segments: 10, color: CityPalette.concreteLight)
        cityAddBox(&mb, frame: f, center: SIMD3<Float>(ctX, baseY + 0.014 + 0.262 * h, ctZ), size: SIMD3<Float>(0.125, 0.05 * h, 0.125), color: CityPalette.glassBlue, emissive: 0.12)
        cityAddBox(&mb, frame: f, center: SIMD3<Float>(ctX, baseY + 0.014 + 0.296 * h, ctZ), size: SIMD3<Float>(0.14, 0.014, 0.14), color: CityPalette.concreteDark)
        cityAddCylinder(&mb, frame: f, center: SIMD3<Float>(ctX, baseY + 0.014 + 0.335 * h, ctZ), radius: 0.008, length: 0.06, axis: 1, segments: 5, color: CityPalette.steel)
        cityAddBox(&mb, frame: f, center: SIMD3<Float>(ctX, baseY + 0.014 + 0.370 * h, ctZ), size: SIMD3<Float>(0.028, 0.028, 0.028), color: CityPalette.beacon, emissive: 1.8)
        // Hangars at the far end.
        for (hi, hz) in [rLen * 0.34, rLen * 0.43].enumerated() {
            let hx = halfW - 0.21
            cityAddBox(&mb, frame: f, center: SIMD3<Float>(hx, baseY + 0.014 + 0.045 * h, hz), size: SIMD3<Float>(0.19, 0.085 * h, 0.21), color: hi == 0 ? CityPalette.steel : CityPalette.concrete)
            cityAddGable(&mb, frame: f, cx: hx, cz: hz, baseY: baseY + 0.014 + 0.087 * h, w: 0.195, d: 0.215, h: 0.034 * h, ridgeAlongX: false, roof: CityPalette.steelDark, gableColor: CityPalette.steel)
            cityAddBox(&mb, frame: f, center: SIMD3<Float>(hx - 0.097, baseY + 0.014 + 0.040 * h, hz), size: SIMD3<Float>(0.008, 0.072 * h, 0.14), color: CityPalette.concreteDark)
        }
        // Parked and moving aircraft are animated in buildAgents (scheduled
        // landings and takeoffs instead of a plane circling the city).
        // Fuel tanks.
        for k in 0..<2 {
            cityAddCylinder(&mb, frame: f, center: SIMD3<Float>(halfW - 0.10, baseY + 0.014 + 0.045, -rLen * 0.36 - Float(k) * 0.10), radius: 0.040, length: 0.08, axis: 1, segments: 10, color: CityPalette.white)
        }
    }

    // MARK: Waterfront (fishing quarter)

    /// Waterfront, quay and docks. The dock type follows the era and grows with
    /// the city's size and trade: older/poor towns get a simple timber landing
    /// with a couple of small piers; busy medieval/sail towns get a stone quay,
    /// warehouses and hand cranes; industrial ports get long wharves, iron
    /// cranes, brick sheds and fuel tanks; modern trading cities get wide
    /// concrete piers for large ships, gantry cranes, container stacks, bulk
    /// tanks and distribution warehouses.
    static func addWaterfront(_ mb: inout CityMeshBuilder, layout: CityMapLayout, winfo w: WaterInfo, wb: Int, development: Double, trade: Float, season: CitySeason = .summer, seasonStrength: Float = 0.5, population: Double? = nil) {
        let dock = dockProfile(layout: layout, development: development, trade: trade, population: population)
        let ironC = cityRGB(0.16, 0.18, 0.20)
        let tier = dock.tier
        let river = layout.waterKind == 1
        let modern = tier >= 3
        let h = Float(layout.seed & 0xFFFF) / 65535.0
        let span = w.span
        let shoreW = w.shoreW
        let frozen = (layout.biome == .iceCap || layout.biome == .seaIce)
        let riverW = layout.riverWidth
        let horizontal = (layout.waterSide == 0 || layout.waterSide == 2)
        let waterY: Float = 0.0, waterTopY: Float = 0.0045
        if river {
            // A river runs along a long valley: the strip is bounded across (so
            // the opposite bank is always visible) but extends far along the
            // valley so it disappears into the haze rather than ending.
            let alongLen: Float = 4200.0
            let wc = wPoint(w, u: 0, d: shoreW + riverW * 0.5)
            if horizontal {
                mb.box(cx: wc.x, cz: wc.z, y0: waterY, y1: waterTopY, w: alongLen, d: riverW, side: CityPalette.water, top: CityPalette.water, emissive: -1)
            } else {
                mb.box(cx: wc.x, cz: wc.z, y0: waterY, y1: waterTopY, w: riverW, d: alongLen, side: CityPalette.water, top: CityPalette.water, emissive: -1)
            }
            // Explicit opposite bank: a raised strip of seasonal land beyond the
            // far edge of the river, with its own pale shore lip, so panning
            // across the river clearly shows the other shore and countryside.
            let farD = shoreW + riverW
            let bankC = seasonalGround(biomeGround(layout.biome), biome: layout.biome, season: season, strength: seasonStrength)
            let bankSide = cityShade(bankC, 0.78)
            let bankTop = cityMix(bankC, frozen ? cityRGB(0.82, 0.86, 0.90) : cityRGB(0.52, 0.48, 0.35), 0.24)
            let stripW: Float = 5.5
            let bc = wPoint(w, u: 0, d: farD + stripW * 0.5 + 0.02)
            if horizontal {
                mb.box(cx: bc.x, cz: bc.z, y0: 0.0, y1: 0.014, w: alongLen, d: stripW, side: bankSide, top: bankTop)
            } else {
                mb.box(cx: bc.x, cz: bc.z, y0: 0.0, y1: 0.014, w: stripW, d: alongLen, side: bankSide, top: bankTop)
            }
            let farLip = wPoint(w, u: 0, d: farD + 0.035)
            let farLipC = frozen ? cityRGB(0.86, 0.90, 0.94) : cityMix(bankTop, cityRGB(0.55, 0.50, 0.38), 0.55)
            if horizontal {
                mb.box(cx: farLip.x, cz: farLip.z, y0: 0.0, y1: 0.024, w: alongLen, d: 0.07, side: farLipC, top: farLipC)
            } else {
                mb.box(cx: farLip.x, cz: farLip.z, y0: 0.0, y1: 0.024, w: 0.07, d: alongLen, side: farLipC, top: farLipC)
            }
        } else {
            // Open sea: a very large plane extending from the shoreline out past
            // the visible fog/far plane in every direction, so when the camera
            // pans or zooms out the ocean looks unending (no visible edge).
            let depth: Float = 1900.0
            let alongLen: Float = 4200.0
            let wc = wPoint(w, u: 0, d: shoreW + depth * 0.5 - 0.01)
            if horizontal {
                mb.box(cx: wc.x, cz: wc.z, y0: waterY, y1: waterTopY, w: alongLen, d: depth, side: CityPalette.water, top: CityPalette.water, emissive: -1)
            } else {
                mb.box(cx: wc.x, cz: wc.z, y0: waterY, y1: waterTopY, w: depth, d: alongLen, side: CityPalette.water, top: CityPalette.water, emissive: -1)
            }
        }
        // Shore strip: mud/grass or beach in old ages, stone quay from the Age of
        // Sail onward, concrete terminal in modern times.
        let shoreCenter = wPoint(w, u: 0, d: shoreW * 0.5)
        var shoreC: SIMD3<Float>
        var shoreTop: SIMD3<Float>
        if frozen {
            shoreC = cityRGB(0.76, 0.82, 0.88)
            shoreTop = cityRGB(0.86, 0.90, 0.94)
        } else if tier >= 4 {
            shoreC = cityRGB(0.47, 0.48, 0.47)
            shoreTop = cityRGB(0.58, 0.59, 0.57)
        } else if tier == 3 {
            shoreC = cityRGB(0.43, 0.42, 0.39)
            shoreTop = cityRGB(0.52, 0.51, 0.47)
        } else if tier == 2 {
            shoreC = CityPalette.stoneDark
            shoreTop = cityMix(CityPalette.stone, CityPalette.stoneLight, 0.35)
        } else if river {
            shoreC = cityRGB(0.33, 0.36, 0.21)
            shoreTop = cityRGB(0.38, 0.40, 0.24)
        } else {
            shoreC = cityRGB(0.70, 0.64, 0.49)
            shoreTop = CityPalette.sandBeach
        }
        let shoreLen = span + 2.4
        if layout.waterSide == 0 || layout.waterSide == 2 {
            mb.box(cx: shoreCenter.x, cz: shoreCenter.z, y0: 0.0, y1: 0.020, w: shoreLen, d: shoreW, side: shoreC, top: shoreTop)
        } else {
            mb.box(cx: shoreCenter.x, cz: shoreCenter.z, y0: 0.0, y1: 0.020, w: shoreW, d: shoreLen, side: shoreC, top: shoreTop)
        }
        if tier >= 2 {
            // Paved slab lines / expansion joints along the quay.
            var u = -span * 0.5 + 0.3
            while u < span * 0.5 - 0.15 {
                let sp = wPoint(w, u: u, d: shoreW * 0.50)
                let seam = cityShade(shoreTop, tier >= 3 ? 0.86 : 0.80)
                if horizontal {
                    mb.box(cx: sp.x, cz: sp.z, y0: 0.020, y1: 0.0205, w: 0.018, d: shoreW * 0.92, side: seam)
                } else {
                    mb.box(cx: sp.x, cz: sp.z, y0: 0.020, y1: 0.0205, w: shoreW * 0.92, d: 0.018, side: seam)
                }
                u += tier >= 4 ? 0.58 : 0.44
            }
        }
        // Quay wall / wet lip at the water's edge.
        let lip = wPoint(w, u: 0, d: shoreW - 0.03)
        let lipC: SIMD3<Float>
        if tier >= 4 { lipC = cityRGB(0.40, 0.41, 0.41) }
        else if tier == 3 { lipC = CityPalette.stoneDark }
        else if tier == 2 { lipC = cityMix(CityPalette.stone, CityPalette.stoneDark, 0.55) }
        else { lipC = cityShade(shoreTop, 0.82) }
        let lipH: Float = tier >= 2 ? 0.032 + 0.008 * Float(tier) : 0.030
        if layout.waterSide == 0 || layout.waterSide == 2 {
            mb.box(cx: lip.x, cz: lip.z, y0: 0.0, y1: lipH, w: shoreLen, d: 0.06, side: lipC, top: lipC)
        } else {
            mb.box(cx: lip.x, cz: lip.z, y0: 0.0, y1: lipH, w: 0.06, d: shoreLen, side: lipC, top: lipC)
        }
        // Bollards along the quay (stone/sail age onward; more in industrial+).
        if tier >= 2 {
            let spacing: Float = tier >= 4 ? 0.34 : (tier == 3 ? 0.40 : 0.50)
            var u = -span * 0.5 + 0.24
            while u < span * 0.5 - 0.14 {
                let bp = wPoint(w, u: u, d: shoreW - 0.075)
                let bc = tier >= 4 ? CityPalette.steelDark : CityPalette.asphalt
                let bh: Float = tier >= 4 ? 0.040 : 0.030
                mb.cylinder(cx: bp.x, cz: bp.z, y0: 0.020, y1: 0.020 + bh, rBottom: 0.017, rTop: 0.014, segments: 7, side: bc, top: bc)
                if tier >= 4 {
                    mb.cylinder(cx: bp.x, cz: bp.z, y0: 0.020 + bh, y1: 0.020 + bh + 0.010, rBottom: 0.022, rTop: 0.020, segments: 7, side: CityPalette.steel, top: CityPalette.steel)
                }
                u += spacing
            }
        }
        // Quay lamps in the electric age and after.
        if tier >= 3 {
            var u = -span * 0.5 + 0.55
            while u < span * 0.5 - 0.25 {
                let lp = wPoint(w, u: u, d: shoreW - 0.16)
                let lf = CityPartFrame(origin: SIMD3<Float>(lp.x, 0.020, lp.z), yaw: waterYaw(layout), scale: 1)
                let poleH: Float = tier >= 4 ? 0.15 : 0.12
                cityAddCylinder(&mb, frame: lf, center: SIMD3<Float>(0, poleH * 0.5, 0), radius: 0.007, length: poleH, axis: 1, segments: 5, color: CityPalette.steelDark, caps: false)
                cityAddBox(&mb, frame: lf, center: SIMD3<Float>(0, poleH + 0.004, 0.030), size: SIMD3<Float>(0.040, 0.010, 0.018), color: CityPalette.steelDark)
                cityAddBox(&mb, frame: lf, center: SIMD3<Float>(0, poleH - 0.004, 0.030), size: SIMD3<Float>(0.030, 0.010, 0.014), color: cityRGB(1.0, 0.88, 0.58), emissive: 1.15)
                u += tier >= 4 ? 1.15 : 1.35
            }
        }
        let waterYawV = waterYaw(layout)
        if !frozen {
            // Piers / wharves / container berths.
            let piers = pierSpecs(layout, winfo: w, profile: dock)
            let pierYaw = waterYaw(layout)
            for (pi, pier) in piers.enumerated() {
                let pv = cityHash(h + Float(pi) * 0.61, 3.3)
                let timberDeck = dock.isRiver ? (tier <= 2 || pv > 0.30) : (tier <= 1 || (tier == 2 && pv > 0.55))
                let pierW = dock.pierWidth * (0.90 + 0.22 * pv)
                let dStart = shoreW - 0.05
                let dEnd = shoreW + pier.length
                let pc = wPoint(w, u: pier.u, d: (dStart + dEnd) * 0.5)
                let pf = CityPartFrame(origin: SIMD3<Float>(pc.x, 0.0, pc.z), yaw: pierYaw, scale: 1)
                let deckC: SIMD3<Float>
                if timberDeck { deckC = cityMix(CityPalette.woodLight, CityPalette.wood, pv * 0.55) }
                else if tier >= 4 { deckC = cityMix(cityRGB(0.50, 0.51, 0.50), cityRGB(0.60, 0.61, 0.59), pv) }
                else { deckC = cityMix(CityPalette.stone, CityPalette.concrete, 0.25 + 0.35 * pv) }
                let deckH: Float = timberDeck ? (dock.isRiver ? 0.016 : 0.020) : (tier >= 4 ? (dock.isRiver ? 0.024 : 0.032) : 0.024)
                let deckY: Float = dock.isRiver ? 0.034 : 0.044
                cityAddBox(&mb, frame: pf, center: SIMD3<Float>(0, deckY, 0), size: SIMD3<Float>(pierW, deckH, pier.length + 0.05), color: deckC, top: cityShade(deckC, 1.06))
                if timberDeck {
                    var pz = -pier.length * 0.5 + 0.03
                    while pz < pier.length * 0.5 {
                        cityAddBox(&mb, frame: pf, center: SIMD3<Float>(0, deckY + deckH * 0.52, pz), size: SIMD3<Float>(pierW * 1.02, 0.002, 0.006), color: cityShade(deckC, 0.78))
                        pz += 0.052
                    }
                } else if tier == 2 {
                    var pz = -pier.length * 0.5 + 0.05
                    while pz < pier.length * 0.5 {
                        cityAddBox(&mb, frame: pf, center: SIMD3<Float>(0, deckY + deckH * 0.52, pz), size: SIMD3<Float>(pierW * 1.01, 0.0015, 0.008), color: cityShade(deckC, 0.82))
                        pz += 0.11
                    }
                } else if tier >= 3 && !dock.isRiver {
                    // Curbs / edge lines and expansion joints on ocean concrete piers.
                    for sx in [Float(-1), Float(1)] {
                        cityAddBox(&mb, frame: pf, center: SIMD3<Float>(sx * pierW * 0.45, deckY + deckH * 0.58, 0), size: SIMD3<Float>(pierW * 0.08, 0.004, pier.length * 0.96), color: tier >= 4 ? CityPalette.white : CityPalette.stoneLight)
                    }
                    var pz = -pier.length * 0.5 + 0.09
                    while pz < pier.length * 0.5 {
                        cityAddBox(&mb, frame: pf, center: SIMD3<Float>(0, deckY + deckH * 0.52, pz), size: SIMD3<Float>(pierW * 0.94, 0.0015, 0.010), color: cityShade(deckC, 0.84))
                        pz += 0.16
                    }
                }
                if timberDeck {
                    // Timber trestle posts with cross-braces.
                    let fzs: [Float] = tier == 0 ? [-0.36, 0.0, 0.36] : [-0.42, -0.14, 0.14, 0.42]
                    for fz in fzs {
                        for sx in [Float(-1), Float(1)] {
                            cityAddCylinder(&mb, frame: pf, center: SIMD3<Float>(sx * pierW * 0.40, 0.020, fz * pier.length), radius: 0.013, length: 0.060, axis: 1, segments: 6, color: CityPalette.woodDark, caps: true)
                        }
                        if tier >= 1 {
                            cityAddBox(&mb, frame: pf, center: SIMD3<Float>(0, 0.032, fz * pier.length), size: SIMD3<Float>(pierW * 0.82, 0.007, 0.010), color: CityPalette.woodDark)
                        }
                    }
                } else {
                    // Stone/concrete piers and rubber fenders for large ships.
                    let fzs: [Float] = tier >= 4 ? [-0.40, -0.14, 0.14, 0.40] : [-0.36, 0.0, 0.36]
                    for fz in fzs {
                        for sx in [Float(-1), Float(1)] {
                            cityAddCylinder(&mb, frame: pf, center: SIMD3<Float>(sx * pierW * 0.38, 0.022, fz * pier.length), radius: tier >= 4 ? 0.020 : 0.014, length: 0.070, axis: 1, segments: 7, color: tier >= 4 ? CityPalette.concreteDark : CityPalette.stoneDark, caps: true)
                        }
                    }
                    if tier >= 3 && !dock.isRiver {
                        var fz = -pier.length * 0.44
                        while fz < pier.length * 0.44 {
                            for sx in [Float(-1), Float(1)] {
                                cityAddBox(&mb, frame: pf, center: SIMD3<Float>(sx * (pierW * 0.5 + 0.008), 0.036, fz), size: SIMD3<Float>(0.014, tier >= 4 ? 0.036 : 0.026, 0.040), color: CityPalette.asphalt)
                            }
                            fz += 0.15
                        }
                    } else if dock.isRiver {
                        // Low timber mooring piles for river barges along the landing edges.
                        var fz = -pier.length * 0.42
                        while fz < pier.length * 0.42 {
                            for sx in [Float(-1), Float(1)] {
                                cityAddCylinder(&mb, frame: pf, center: SIMD3<Float>(sx * (pierW * 0.5 + 0.012), 0.026, fz), radius: 0.009, length: 0.052, axis: 1, segments: 5, color: CityPalette.woodDark, caps: true)
                            }
                            fz += 0.18
                        }
                    }
                }
                // Lamp posts on the larger modern piers (fewer on river landings).
                if tier >= 3 && (!dock.isRiver || tier >= 4) {
                    let lamps = tier >= 4 ? 3 : 2
                    for li in 0..<lamps {
                        let lz = (-0.32 + 0.64 * Float(li) / Float(max(1, lamps - 1))) * pier.length
                        for sx in [Float(-1), Float(1)] {
                            cityAddCylinder(&mb, frame: pf, center: SIMD3<Float>(sx * pierW * 0.42, deckY + 0.055, lz), radius: 0.006, length: 0.085, axis: 1, segments: 5, color: CityPalette.steelDark, caps: false)
                            cityAddBox(&mb, frame: pf, center: SIMD3<Float>(sx * pierW * 0.42, deckY + 0.100, lz), size: SIMD3<Float>(0.020, 0.012, 0.014), color: cityRGB(1.0, 0.90, 0.62), emissive: 1.0)
                        }
                    }
                }
                _ = pi
            }

            // Sea ports get a stone breakwater arm with a beacon on one side of
            // the harbour; river ports instead get low landing steps and timber
            // mooring piles along the near bank (see below).
            if layout.waterKind == 2 && tier >= 2 && dock.hasDock {
                let sideSign: Float = cityHash(h + 4.1, 9.7) > 0.5 ? 1 : -1
                let bwU = sideSign * span * 0.43
                let bwLen: Float = 1.15 + 0.55 * Float(tier) + 0.35 * dock.trade
                let bp0 = wPoint(w, u: bwU, d: shoreW - 0.06)
                let bf = CityPartFrame(origin: SIMD3<Float>(bp0.x, 0.0, bp0.z), yaw: waterYawV, scale: 1)
                let bwW: Float = 0.15 + 0.028 * Float(tier)
                let bwH: Float = 0.075 + 0.014 * Float(tier)
                for k in 0..<4 {
                    let f = Float(k) / 4.0
                    let zc = (f + 0.5) * bwLen / 4.0
                    let curve = sinf(f * 2.2 + 0.4) * 0.16 * sideSign
                    cityAddBox(&mb, frame: bf, center: SIMD3<Float>(curve, bwH * 0.5 + 0.002, zc),
                               size: SIMD3<Float>(bwW, bwH, bwLen / 4.0 + 0.035),
                               color: k % 2 == 0 ? CityPalette.stoneDark : CityPalette.stone,
                               top: CityPalette.stoneLight)
                }
                let tipX = sinf(2.6) * 0.16 * sideSign
                let tipZ = bwLen + 0.030
                cityAddCylinder(&mb, frame: bf, center: SIMD3<Float>(tipX, bwH + 0.055, tipZ), radius: 0.030, radiusEnd: 0.022, length: 0.105, axis: 1, segments: 8, color: CityPalette.white, caps: true)
                cityAddCylinder(&mb, frame: bf, center: SIMD3<Float>(tipX, bwH + 0.122, tipZ), radius: 0.023, length: 0.026, axis: 1, segments: 8, color: cityRGB(1.0, 0.90, 0.56), emissive: 1.15)
            }
            if dock.isRiver && dock.hasDock {
                // Stone/timber river landing steps descending into the water, plus
                // low timber mooring piles for barges. Big river cities get steps
                // at both ends of the wharf; tiny village/town landings get one
                // small set and a short row of piles.
                let isCityDock = dock.settlementClass == .city
                let stepW: Float = isCityDock ? 0.34 : (dock.settlementClass == .town ? 0.25 : 0.19)
                let stepSides: [Float] = isCityDock ? [-1, 1] : [-1]
                for side in stepSides {
                    let lu = side * span * (isCityDock ? 0.33 : 0.18)
                    for st in 0..<(isCityDock ? 3 : 2) {
                        let stepD = shoreW + 0.015 + Float(st) * 0.036
                        let sp = wPoint(w, u: lu, d: stepD)
                        let sf = CityPartFrame(origin: SIMD3<Float>(sp.x, 0.0, sp.z), yaw: waterYawV, scale: 1)
                        cityAddBox(&mb, frame: sf, center: SIMD3<Float>(0, 0.034 - Float(st) * 0.007, 0),
                                   size: SIMD3<Float>(stepW, 0.015, 0.038),
                                   color: tier >= 3 ? CityPalette.concreteLight : CityPalette.woodLight,
                                   top: tier >= 3 ? CityPalette.concrete : CityPalette.wood)
                    }
                }
                let pileHalf: Float = isCityDock ? 0.30 : 0.12
                var mu = -span * pileHalf
                while mu <= span * pileHalf {
                    let mp = wPoint(w, u: mu, d: shoreW + 0.012)
                    mb.cylinder(cx: mp.x, cz: mp.z, y0: 0.0, y1: 0.055, rBottom: 0.013, rTop: 0.010, segments: 6, side: CityPalette.woodDark, top: CityPalette.wood)
                    mu += isCityDock ? 0.56 : 0.62
                }
            }

            // Fishing huts / boathouses along the shore (fewer or none in busy modern ports).
            for hi in 0..<dock.hutCount {
                let hu = ((Float(hi) + 0.5) / Float(max(1, dock.hutCount)) - 0.5) * span * 0.66
                let base = wPoint(w, u: hu + (cityHash(h, Float(hi) + 0.31) - 0.5) * 0.12, d: shoreW * 0.26)
                let hf = CityPartFrame(origin: SIMD3<Float>(base.x, 0.020, base.z), yaw: waterYawV, scale: 1)
                let hv = cityHash(h + Float(hi) * 0.73, 5.1)
                let wallC: SIMD3<Float>
                let roofC: SIMD3<Float>
                if tier >= 3 {
                    wallC = hv > 0.5 ? cityRGB(0.78, 0.78, 0.74) : CityPalette.woodLight
                    roofC = hv > 0.5 ? CityPalette.steelDark : CityPalette.roofSlate
                } else {
                    wallC = cityMix(CityPalette.woodLight, CityPalette.plasterCream, hv)
                    roofC = cityMix(CityPalette.thatch, CityPalette.thatchDark, hv * 0.6)
                }
                let wW: Float = (tier == 0 ? 0.14 : 0.16) + 0.04 * hv
                let wD: Float = 0.13 + 0.03 * hv
                let floorY: Float = tier >= 3 ? 0.020 : 0.062
                let wallH: Float = (tier >= 3 ? 0.085 : 0.080 + 0.02 * hv)
                if tier < 3 {
                    for sx in [Float(-1), Float(1)] {
                        for sz in [Float(-1), Float(1)] {
                            cityAddCylinder(&mb, frame: hf, center: SIMD3<Float>(sx * wW * 0.42, 0.028, sz * wD * 0.42), radius: 0.012, length: 0.056, axis: 1, segments: 6, color: CityPalette.woodDark)
                        }
                    }
                }
                cityAddBox(&mb, frame: hf, center: SIMD3<Float>(0, floorY - 0.008, 0), size: SIMD3<Float>(wW * 1.35, 0.016, wD * 1.35), color: tier >= 3 ? CityPalette.concrete : CityPalette.wood)
                cityAddBox(&mb, frame: hf, center: SIMD3<Float>(0, floorY + wallH * 0.5, 0), size: SIMD3<Float>(wW, wallH, wD), color: wallC)
                cityAddGable(&mb, frame: hf, cx: 0, cz: 0, baseY: floorY + wallH, w: wW + 0.035, d: wD + 0.035, h: 0.060, ridgeAlongX: hv > 0.5, roof: roofC, gableColor: cityShade(wallC, 0.88))
                cityAddBox(&mb, frame: hf, center: SIMD3<Float>(0, floorY + wallH * 0.34, wD * 0.5 + 0.004), size: SIMD3<Float>(wW * 0.30, wallH * 0.62, 0.010), color: CityPalette.woodDark)
                cityAddBox(&mb, frame: hf, center: SIMD3<Float>(-wW * 0.28, floorY + wallH * 0.58, wD * 0.5 + 0.004), size: SIMD3<Float>(wW * 0.20, wallH * 0.22, 0.008), color: CityPalette.glassWarm, emissive: 0.25)
                cityAddCylinder(&mb, frame: hf, center: SIMD3<Float>(wW * 0.72, floorY + 0.020, wD * 0.24), radius: 0.022, length: 0.042, axis: 1, segments: 8, color: CityPalette.wood)
                cityAddBox(&mb, frame: hf, center: SIMD3<Float>(-wW * 0.70, floorY + 0.016, wD * 0.26), size: SIMD3<Float>(0.052, 0.042, 0.052), color: CityPalette.woodLight)
            }
            // Drying racks with fishing nets on old shores.
            for ri in 0..<dock.rackCount {
                let rn = max(1, dock.rackCount)
                let ru = ((Float(ri) + 0.5) / Float(rn) - 0.5) * span * 0.56 + (cityHash(h, Float(ri) * 0.9 + 3.3) - 0.5) * 0.25
                let rp = wPoint(w, u: ru, d: shoreW * 0.76)
                let rf = CityPartFrame(origin: SIMD3<Float>(rp.x, 0.020, rp.z), yaw: waterYawV, scale: 1)
                let rw: Float = 0.24
                for sx in [Float(-1), Float(1)] {
                    cityAddBox(&mb, frame: rf, center: SIMD3<Float>(sx * rw * 0.5, 0.058, 0), size: SIMD3<Float>(0.012, 0.080, 0.012), color: CityPalette.woodDark)
                }
                cityAddBox(&mb, frame: rf, center: SIMD3<Float>(0, 0.098, 0), size: SIMD3<Float>(rw + 0.02, 0.010, 0.010), color: CityPalette.woodDark)
                for k in 0..<3 {
                    let nx = -rw * 0.32 + Float(k) * rw * 0.32
                    let netC = CityPalette.awnings[(ri + k) % CityPalette.awnings.count]
                    cityAddBox(&mb, frame: rf, center: SIMD3<Float>(nx, 0.067, 0.004), size: SIMD3<Float>(rw * 0.26, 0.048, 0.004), color: cityMix(netC, CityPalette.canvas, 0.55))
                }
            }

            // Dock cranes: simple wooden hoists -> iron cranes -> gantry cranes.
            if dock.craneCount > 0 {
                for ci in 0..<dock.craneCount {
                    let cn = max(1, dock.craneCount)
                    let cu = ((Float(ci) + 0.5) / Float(cn) - 0.5) * span * 0.62 + (cityHash(h + Float(ci) * 0.47, 4.2) - 0.5) * 0.26
                    let cp = wPoint(w, u: cu, d: shoreW - 0.12)
                    let cf = CityPartFrame(origin: SIMD3<Float>(cp.x, 0.020, cp.z), yaw: waterYawV, scale: 1)
                    let cv = cityHash(h + Float(ci) * 0.83, 8.1)
                    if tier == 1 || tier == 2 {
                        // Wooden hand/treadwheel crane with an angled jib and hanging hook.
                        let mastH: Float = (0.13 + 0.035 * cv) * (0.85 + 0.25 * dock.size)
                        let mastW: Float = tier == 2 ? 0.022 : 0.018
                        cityAddBox(&mb, frame: cf, center: SIMD3<Float>(0, mastH * 0.5, 0), size: SIMD3<Float>(mastW, mastH, mastW), color: CityPalette.woodDark)
                        cityAddBox(&mb, frame: cf, center: SIMD3<Float>(0, 0.014, 0), size: SIMD3<Float>(0.070, 0.028, 0.070), color: tier == 2 ? CityPalette.stoneDark : CityPalette.wood)
                        let boomLen: Float = (tier == 2 ? 0.24 : 0.18) * (0.85 + 0.25 * dock.size)
                        cityAddBox(&mb, frame: cf, center: SIMD3<Float>(0, mastH + 0.004, boomLen * 0.38), size: SIMD3<Float>(0.015, 0.015, boomLen), color: CityPalette.wood)
                        cityAddBox(&mb, frame: cf, center: SIMD3<Float>(0, mastH - 0.040, 0.035), size: SIMD3<Float>(0.011, 0.011, 0.115), rotX: 0.74, color: CityPalette.woodDark)
                        cityAddCylinder(&mb, frame: cf, center: SIMD3<Float>(0, mastH - 0.040, boomLen * 0.72), radius: 0.003, length: 0.070, axis: 1, segments: 4, color: CityPalette.black, caps: false)
                        cityAddBox(&mb, frame: cf, center: SIMD3<Float>(0, mastH - 0.077, boomLen * 0.72), size: SIMD3<Float>(0.017, 0.022, 0.010), color: CityPalette.steelDark)
                    } else if tier == 3 {
                        // Iron/steam dock crane: riveted tower, cab, long steel jib.
                        let mastH: Float = (0.17 + 0.05 * cv) * (0.85 + 0.25 * dock.size)
                        cityAddBox(&mb, frame: cf, center: SIMD3<Float>(0, 0.014, 0), size: SIMD3<Float>(0.085, 0.028, 0.085), color: CityPalette.stoneDark)
                        cityAddBox(&mb, frame: cf, center: SIMD3<Float>(0, mastH * 0.5 + 0.010, 0), size: SIMD3<Float>(0.034, mastH, 0.034), color: ironC)
                        cityAddBox(&mb, frame: cf, center: SIMD3<Float>(0, mastH * 0.86, 0), size: SIMD3<Float>(0.060, 0.045, 0.060), color: CityPalette.brickDark)
                        cityAddBox(&mb, frame: cf, center: SIMD3<Float>(0, mastH * 0.86, 0.032), size: SIMD3<Float>(0.042, 0.024, 0.010), color: CityPalette.glassWarm, emissive: 0.35)
                        let jibLen: Float = (0.27 + 0.05 * cv) * (0.85 + 0.25 * dock.size)
                        cityAddBox(&mb, frame: cf, center: SIMD3<Float>(0, mastH + 0.012, jibLen * 0.38), size: SIMD3<Float>(0.020, 0.020, jibLen), color: ironC)
                        cityAddBox(&mb, frame: cf, center: SIMD3<Float>(0, mastH - 0.032, 0.05), size: SIMD3<Float>(0.012, 0.012, 0.15), rotX: 0.62, color: ironC)
                        cityAddBox(&mb, frame: cf, center: SIMD3<Float>(0, mastH + 0.002, -0.055), size: SIMD3<Float>(0.046, 0.040, 0.050), color: CityPalette.steelDark)
                        cityAddCylinder(&mb, frame: cf, center: SIMD3<Float>(0, mastH - 0.040, jibLen * 0.72), radius: 0.003, length: 0.080, axis: 1, segments: 4, color: CityPalette.black, caps: false)
                        cityAddBox(&mb, frame: cf, center: SIMD3<Float>(0, mastH - 0.082, jibLen * 0.72), size: SIMD3<Float>(0.020, 0.020, 0.012), color: CityPalette.steelDark)
                    } else {
                        // Modern gantry container crane: portal legs, boom over water,
                        // trolley, spreader and warning beacon.
                        let gh: Float = (0.29 + 0.075 * cv) * (0.88 + 0.22 * dock.size)
                        let gw: Float = 0.19, gd: Float = 0.24
                        let colors = [cityRGB(0.82, 0.40, 0.12), cityRGB(0.86, 0.68, 0.16), cityRGB(0.16, 0.44, 0.62)]
                        let cc = colors[Int(cv * 3.0) % colors.count]
                        for sx in [Float(-1), Float(1)] {
                            for sz in [Float(-1), Float(1)] {
                                cityAddBox(&mb, frame: cf, center: SIMD3<Float>(sx * gw * 0.5, gh * 0.5, sz * gd * 0.5), size: SIMD3<Float>(0.022, gh, 0.022), color: cc)
                            }
                            cityAddBox(&mb, frame: cf, center: SIMD3<Float>(sx * gw * 0.5, gh * 0.55, 0), size: SIMD3<Float>(0.014, 0.014, gd), color: CityPalette.steelDark)
                        }
                        for sz in [Float(-1), Float(1)] {
                            cityAddBox(&mb, frame: cf, center: SIMD3<Float>(0, gh, sz * gd * 0.5), size: SIMD3<Float>(gw + 0.03, 0.026, 0.024), color: cc)
                        }
                        // Boom projecting over the water.
                        cityAddBox(&mb, frame: cf, center: SIMD3<Float>(0, gh + 0.030, 0.14), size: SIMD3<Float>(0.030, 0.026, 0.46), color: cc)
                        cityAddBox(&mb, frame: cf, center: SIMD3<Float>(0, gh - 0.020, -0.020), size: SIMD3<Float>(0.018, 0.018, 0.22), rotX: -0.55, color: cc)
                        // Trolley and spreader over the berth.
                        let tz: Float = 0.20 + 0.08 * cv
                        cityAddBox(&mb, frame: cf, center: SIMD3<Float>(0, gh + 0.012, tz), size: SIMD3<Float>(0.060, 0.036, 0.070), color: CityPalette.steelDark)
                        for sx in [Float(-1), Float(1)] {
                            cityAddCylinder(&mb, frame: cf, center: SIMD3<Float>(sx * 0.020, gh - 0.080, tz), radius: 0.0025, length: 0.160, axis: 1, segments: 4, color: CityPalette.black, caps: false)
                        }
                        cityAddBox(&mb, frame: cf, center: SIMD3<Float>(0, gh - 0.165, tz), size: SIMD3<Float>(0.10, 0.012, 0.026), color: cityRGB(0.86, 0.68, 0.16))
                        // Cab and roof beacon.
                        cityAddBox(&mb, frame: cf, center: SIMD3<Float>(gw * 0.30, gh * 0.82, 0.06), size: SIMD3<Float>(0.055, 0.050, 0.065), color: CityPalette.plasterWhite)
                        cityAddBox(&mb, frame: cf, center: SIMD3<Float>(gw * 0.30, gh * 0.82, 0.095), size: SIMD3<Float>(0.040, 0.024, 0.010), color: CityPalette.glassWarm, emissive: 0.4)
                        cityAddBox(&mb, frame: cf, center: SIMD3<Float>(0, gh + 0.050, -0.04), size: SIMD3<Float>(0.020, 0.020, 0.020), color: CityPalette.beacon, emissive: 1.5)
                    }
                }
            }

            // Harbour warehouses: style and size follow era, trade and city size.
            if dock.warehouseCount > 0 {
                let count = dock.warehouseCount
                for wi in 0..<count {
                    let wu = ((Float(wi) + 0.5) / Float(count) - 0.5) * span * 0.66 + (cityHash(h + Float(wi) * 0.5, 2.2) - 0.5) * 0.22
                    let wp = wPoint(w, u: wu, d: shoreW * 0.56)
                    let wf = CityPartFrame(origin: SIMD3<Float>(wp.x, 0.020, wp.z), yaw: waterYawV, scale: 1)
                    let wv = cityHash(h + Float(wi) * 0.79, 6.3)
                    let scaleF: Float = (0.82 + 0.28 * dock.trade) * (0.88 + 0.24 * dock.size) * (0.86 + 0.24 * wv)
                    let maxW: Float = max(0.20, span * 0.66 / Float(count) * 0.84)
                    let ww: Float = min(0.52, maxW) * (0.88 + 0.18 * wv)
                    let wd: Float = (tier >= 4 ? 0.18 : 0.15) * scaleF
                    switch tier {
                    case 0:
                        // Small timber storehouse with a thatched roof and crates.
                        let wh: Float = 0.070 * scaleF
                        cityAddBox(&mb, frame: wf, center: SIMD3<Float>(0, wh * 0.5, 0), size: SIMD3<Float>(ww, wh, wd), color: CityPalette.woodLight)
                        cityAddGable(&mb, frame: wf, cx: 0, cz: 0, baseY: wh, w: ww + 0.03, d: wd + 0.03, h: 0.042, ridgeAlongX: true, roof: cityMix(CityPalette.thatch, CityPalette.thatchDark, wv * 0.5), gableColor: CityPalette.wood)
                        cityAddBox(&mb, frame: wf, center: SIMD3<Float>(0, wh * 0.38, wd * 0.5 + 0.004), size: SIMD3<Float>(ww * 0.28, wh * 0.66, 0.010), color: CityPalette.woodDark)
                    case 1:
                        let wh: Float = (0.085 + 0.025 * wv) * scaleF
                        let wall = cityMix(CityPalette.stone, CityPalette.plasterCream, 0.25 + 0.4 * wv)
                        cityAddBox(&mb, frame: wf, center: SIMD3<Float>(0, wh * 0.5, 0), size: SIMD3<Float>(ww, wh, wd), color: wall)
                        cityAddGable(&mb, frame: wf, cx: 0, cz: 0, baseY: wh, w: ww + 0.03, d: wd + 0.03, h: 0.045, ridgeAlongX: true, roof: cityMix(CityPalette.roofRed, CityPalette.roofSlate, wv), gableColor: wall)
                        cityAddBox(&mb, frame: wf, center: SIMD3<Float>(0, wh * 0.38, wd * 0.5 + 0.004), size: SIMD3<Float>(ww * 0.30, wh * 0.68, 0.010), color: CityPalette.woodDark)
                        cityAddBox(&mb, frame: wf, center: SIMD3<Float>(0, wh * 0.72, wd * 0.5 + 0.004), size: SIMD3<Float>(ww * 0.16, 0.012, 0.012), color: CityPalette.woodDark)
                    case 2:
                        let wh: Float = (0.105 + 0.030 * wv) * scaleF
                        let wall = wv > 0.5 ? CityPalette.brick : CityPalette.stone
                        cityAddBox(&mb, frame: wf, center: SIMD3<Float>(0, wh * 0.5, 0), size: SIMD3<Float>(ww, wh, wd), color: wall)
                        cityAddBox(&mb, frame: wf, center: SIMD3<Float>(0, wh * 0.12, 0), size: SIMD3<Float>(ww + 0.008, wh * 0.24, wd + 0.008), color: CityPalette.stoneDark)
                        cityAddGable(&mb, frame: wf, cx: 0, cz: 0, baseY: wh, w: ww + 0.035, d: wd + 0.035, h: 0.060, ridgeAlongX: true, roof: wv > 0.5 ? CityPalette.roofSlate : CityPalette.roofRed, gableColor: wall)
                        // Arched loading door and hoist beam at the gable.
                        cityAddBox(&mb, frame: wf, center: SIMD3<Float>(0, wh * 0.38, wd * 0.5 + 0.004), size: SIMD3<Float>(ww * 0.30, wh * 0.66, 0.010), color: CityPalette.black)
                        cityAddBox(&mb, frame: wf, center: SIMD3<Float>(0, wh * 0.82, wd * 0.5 + 0.004), size: SIMD3<Float>(ww * 0.20, 0.014, 0.014), color: CityPalette.woodDark)
                        for wx in [Float(-0.30), 0.30] {
                            cityAddBox(&mb, frame: wf, center: SIMD3<Float>(ww * wx, wh * 0.58, wd * 0.5 + 0.004), size: SIMD3<Float>(ww * 0.12, wh * 0.20, 0.008), color: CityPalette.glassDark)
                        }
                    case 3:
                        let wh: Float = (0.115 + 0.030 * wv) * scaleF
                        let wall = cityMix(CityPalette.brick, CityPalette.brickDark, wv * 0.35)
                        cityAddBox(&mb, frame: wf, center: SIMD3<Float>(0, wh * 0.5, 0), size: SIMD3<Float>(ww, wh, wd), color: wall)
                        cityAddBox(&mb, frame: wf, center: SIMD3<Float>(0, 0.014, 0), size: SIMD3<Float>(ww + 0.01, 0.028, wd + 0.01), color: CityPalette.stoneDark)
                        cityAddGable(&mb, frame: wf, cx: 0, cz: 0, baseY: wh, w: ww + 0.03, d: wd + 0.04, h: 0.060, ridgeAlongX: true, roof: CityPalette.roofSlate, gableColor: wall)
                        // Saw-tooth roof lights / tall windows along the side and loading doors.
                        cityAddBox(&mb, frame: wf, center: SIMD3<Float>(0, wh + 0.032, 0), size: SIMD3<Float>(ww * 0.72, 0.018, wd * 0.50), color: CityPalette.glassLight, emissive: 0.10)
                        for wx in [Float(-0.32), 0.0, 0.32] {
                            cityAddBox(&mb, frame: wf, center: SIMD3<Float>(ww * wx, wh * 0.46, wd * 0.5 + 0.004), size: SIMD3<Float>(ww * 0.18, wh * 0.58, 0.010), color: CityPalette.black)
                        }
                        cityAddBox(&mb, frame: wf, center: SIMD3<Float>(0, wh + 0.072, -wd * 0.22), size: SIMD3<Float>(0.030, 0.065, 0.030), color: CityPalette.brickDark)
                    default:
                        // Modern distribution warehouse: wide flat roof, glazed office strip,
                        // rows of loading bays and rooftop plant.
                        let wh: Float = (0.105 + 0.035 * wv) * scaleF
                        let wall = wv > 0.5 ? CityPalette.concreteLight : CityPalette.plasterWhite
                        cityAddBox(&mb, frame: wf, center: SIMD3<Float>(0, wh * 0.5, 0), size: SIMD3<Float>(ww, wh, wd), color: wall)
                        cityAddBox(&mb, frame: wf, center: SIMD3<Float>(0, wh + 0.010, 0), size: SIMD3<Float>(ww + 0.02, 0.020, wd + 0.02), color: CityPalette.concreteDark, top: CityPalette.concrete)
                        cityAddBox(&mb, frame: wf, center: SIMD3<Float>(ww * 0.28, wh * 0.72, wd * 0.5 + 0.004), size: SIMD3<Float>(ww * 0.34, wh * 0.34, 0.010), color: CityPalette.glassLight, emissive: 0.28)
                        let bays = 3
                        for bi in 0..<bays {
                            let bx = ww * (-0.34 + 0.26 * Float(bi))
                            cityAddBox(&mb, frame: wf, center: SIMD3<Float>(bx, wh * 0.30, wd * 0.5 + 0.004), size: SIMD3<Float>(ww * 0.17, wh * 0.52, 0.010), color: CityPalette.steelDark)
                        }
                        cityAddBox(&mb, frame: wf, center: SIMD3<Float>(0, wh * 0.64, -wd * 0.5 - 0.004), size: SIMD3<Float>(ww * 0.86, 0.026, 0.012), color: CityPalette.glassBlue, emissive: 0.10)
                        // Rooftop solar / plant.
                        cityAddBox(&mb, frame: wf, center: SIMD3<Float>(-ww * 0.18, wh + 0.032, 0), size: SIMD3<Float>(ww * 0.42, 0.024, wd * 0.56), color: cityRGB(0.10, 0.16, 0.28), top: cityRGB(0.10, 0.24, 0.42))
                    }
                }
            }

            // Bulk liquid / fuel storage tanks in industrial and modern ports.
            if dock.bulkTanks > 0 {
                for ti in 0..<dock.bulkTanks {
                    let tn = max(1, dock.bulkTanks)
                    let sideSign: Float = ti % 2 == 0 ? -1 : 1
                    let tu = sideSign * (span * 0.46 - Float(ti / 2) * 0.34) + (cityHash(h + Float(ti) * 0.33, 6.7) - 0.5) * 0.12
                    let tp = wPoint(w, u: tu, d: shoreW * 0.46)
                    let tf = CityPartFrame(origin: SIMD3<Float>(tp.x, 0.020, tp.z), yaw: waterYawV, scale: 1)
                    let rad: Float = 0.075 + 0.030 * cityHash(h + Float(ti) * 0.71, 2.4)
                    let th: Float = 0.095 + 0.055 * cityHash(h + Float(ti) * 0.57, 9.3)
                    let tankC = ti % 3 == 0 ? CityPalette.steel : (ti % 3 == 1 ? CityPalette.plasterWhite : cityRGB(0.72, 0.72, 0.68))
                    cityAddCylinder(&mb, frame: tf, center: SIMD3<Float>(0, th * 0.5, 0), radius: rad, length: th, axis: 1, segments: 12, color: tankC, capColor: CityPalette.steelDark, caps: true)
                    cityAddCylinder(&mb, frame: tf, center: SIMD3<Float>(0, th + 0.012, 0), radius: rad * 0.96, radiusEnd: rad * 0.30, length: 0.022, axis: 1, segments: 12, color: CityPalette.steelDark, caps: false)
                    cityAddBox(&mb, frame: tf, center: SIMD3<Float>(rad + 0.010, th * 0.40, 0), size: SIMD3<Float>(0.018, th * 0.76, 0.020), color: CityPalette.asphalt)
                    _ = tn
                }
            }

            // Container stacks on the modern quay (coloured boxes, stacked unevenly).
            if dock.containerRows > 0 {
                let cols = [cityRGB(0.72, 0.22, 0.18), cityRGB(0.16, 0.38, 0.62), cityRGB(0.18, 0.50, 0.34), cityRGB(0.84, 0.52, 0.16), cityRGB(0.26, 0.50, 0.52), cityRGB(0.64, 0.64, 0.62)]
                let rows = dock.containerRows
                for ri in 0..<rows {
                    let rn = max(1, rows)
                    let rd = shoreW * (0.74 - Float(ri) * 0.11)
                    let blocksInRow = 4 + Int(cityHash(h + Float(ri) * 0.51, 3.1) * 3.0)
                    let rowSpan = span * 0.56
                    for bi in 0..<blocksInRow {
                        let bu = (Float(bi) + 0.5) / Float(blocksInRow) - 0.5
                        let buu = bu * rowSpan + (cityHash(h + Float(ri * 17 + bi) * 0.33, 5.7) - 0.5) * 0.06
                        let bp = wPoint(w, u: buu, d: rd)
                        let bf = CityPartFrame(origin: SIMD3<Float>(bp.x, 0.020, bp.z), yaw: waterYawV, scale: 1)
                        let stack = 1 + Int(cityHash(h + Float(ri * 23 + bi) * 0.77, 8.9) * 2.99)
                        let cc = cols[Int(cityHash(h + Float(ri * 31 + bi) * 0.19, 2.6) * 6.0) % cols.count]
                        for st in 0..<stack {
                            let cy = 0.036 + Float(st) * 0.055
                            cityAddBox(&mb, frame: bf, center: SIMD3<Float>(0, cy, 0), size: SIMD3<Float>(0.145, 0.050, 0.060), color: cityShade(cc, 0.86 + 0.14 * Float(st) / Float(max(1, stack))))
                            // Corrugation / door seam on the visible end.
                            cityAddBox(&mb, frame: bf, center: SIMD3<Float>(0.050, cy, 0.031), size: SIMD3<Float>(0.014, 0.040, 0.004), color: cityShade(cc, 0.72))
                        }
                    }
                }
            }
        }
        // Lighthouse on the rocky headland of sea coasts (river towns use their
        // landing steps / beacon instead, so the two waterfronts read differently).
        if layout.waterKind == 2 && tier >= 2 && dock.hasDock {
            let lu = -(span * 0.5 - 0.22)
            let lp = wPoint(w, u: lu, d: shoreW * 0.80)
            let lf = CityPartFrame(origin: SIMD3<Float>(lp.x, 0.020, lp.z), yaw: waterYawV, scale: 1)
            cityAddCylinder(&mb, frame: lf, center: SIMD3<Float>(0, 0.03, 0), radius: 0.085, length: 0.06, axis: 1, segments: 10, color: CityPalette.stoneDark)
            let lh: Float = 0.24
            cityAddCylinder(&mb, frame: lf, center: SIMD3<Float>(0, 0.06 + lh * 0.30, 0), radius: 0.056, radiusEnd: 0.047, length: lh * 0.60, axis: 1, segments: 12, color: CityPalette.white)
            cityAddCylinder(&mb, frame: lf, center: SIMD3<Float>(0, 0.06 + lh * 0.74, 0), radius: 0.047, radiusEnd: 0.040, length: lh * 0.28, axis: 1, segments: 12, color: cityRGB(0.78, 0.24, 0.20))
            cityAddCylinder(&mb, frame: lf, center: SIMD3<Float>(0, 0.06 + lh * 0.92, 0), radius: 0.055, length: 0.016, axis: 1, segments: 12, color: CityPalette.steelDark)
            cityAddCylinder(&mb, frame: lf, center: SIMD3<Float>(0, 0.06 + lh * 0.92 + 0.032, 0), radius: 0.034, length: 0.064, axis: 1, segments: 10, color: cityRGB(1.0, 0.92, 0.62), emissive: 1.2)
            cityAddCylinder(&mb, frame: lf, center: SIMD3<Float>(0, 0.06 + lh * 0.92 + 0.088, 0), radius: 0.046, radiusEnd: 0.006, length: 0.05, axis: 1, segments: 10, color: cityRGB(0.78, 0.24, 0.20))
        }
    }

    // MARK: Countryside — biome ground, forests, mountains, ice, rocks

    /// Seasonal tint of ground/grass/canopy colours: fresh green in spring,
    /// deep green in summer, gold/rust in autumn and frosty/olive in winter.
    /// Seasonal strength is high at high latitudes and weak near the equator.
    static func seasonalGround(_ base: SIMD3<Float>, biome: Biome, season: CitySeason, strength: Float) -> SIMD3<Float> {
        let s = clampf(strength, 0, 1)
        switch season {
        case .winter:
            let frost = (biome == .desert || biome == .savanna || biome == .grassland)
                ? cityRGB(0.62, 0.60, 0.48) : cityRGB(0.66, 0.69, 0.66)
            return cityMix(base, frost, 0.14 + 0.34 * s)
        case .spring:
            return cityMix(base, cityRGB(0.34, 0.52, 0.22), 0.12 + 0.12 * s)
        case .summer:
            return cityShade(base, 1.02 + 0.04 * s)
        case .autumn:
            return cityMix(base, cityRGB(0.58, 0.44, 0.20), 0.16 + 0.28 * s)
        }
    }

    /// Seasonal colour for foliage: light fresh green in spring, rich green in
    /// summer, orange/red/gold in autumn and brown/olive in winter (deciduous
    /// trees also drop their leaves in winter via a separate bare check).
    static func seasonalLeafColor(_ base: SIMD3<Float>, season: CitySeason, strength: Float, variant: Float) -> SIMD3<Float> {
        let s = clampf(strength, 0, 1)
        switch season {
        case .winter:
            return cityMix(base, cityRGB(0.40, 0.35, 0.23), 0.30 + 0.35 * s)
        case .spring:
            return cityMix(base, cityRGB(0.48, 0.68, 0.25), 0.26 + 0.24 * s)
        case .summer:
            return cityShade(base, 1.02 + 0.03 * s)
        case .autumn:
            let autumnCols = [cityRGB(0.76, 0.36, 0.10), cityRGB(0.80, 0.54, 0.12),
                              cityRGB(0.62, 0.21, 0.10), cityRGB(0.58, 0.42, 0.15)]
            let pick = autumnCols[Int(cityHash(variant * 3.7 + 1.3, 4.9) * 4.0) % 4]
            return cityMix(base, pick, 0.55 + 0.32 * s)
        }
    }

    static func biomeGround(_ biome: Biome) -> SIMD3<Float> {
        switch biome {
        case .ocean, .seaIce: return cityRGB(0.78, 0.84, 0.90)
        case .iceCap: return cityRGB(0.82, 0.87, 0.93)
        case .tundra: return cityRGB(0.44, 0.44, 0.36)
        case .borealForest: return cityRGB(0.21, 0.30, 0.20)
        case .temperateForest: return cityRGB(0.20, 0.33, 0.17)
        case .grassland: return cityRGB(0.28, 0.38, 0.20)
        case .savanna: return cityRGB(0.58, 0.52, 0.30)
        case .desert: return cityRGB(0.78, 0.68, 0.46)
        case .rainforest: return cityRGB(0.11, 0.28, 0.11)
        case .alpine: return cityRGB(0.38, 0.40, 0.36)
        }
    }

    static func cityDiscColor(_ biome: Biome, wb: Int) -> SIMD3<Float> {
        let earth: SIMD3<Float>
        if wb <= 1 { earth = cityRGB(0.39, 0.34, 0.25) }
        else if wb == 3 { earth = cityRGB(0.42, 0.41, 0.38) }
        else { earth = cityRGB(0.44, 0.44, 0.43) }
        switch biome {
        case .iceCap, .seaIce, .ocean: return cityMix(earth, cityRGB(0.74, 0.80, 0.86), 0.78)
        case .tundra: return cityMix(earth, cityRGB(0.48, 0.48, 0.44), 0.45)
        case .desert: return cityMix(earth, cityRGB(0.64, 0.55, 0.39), 0.55)
        case .savanna: return cityMix(earth, cityRGB(0.52, 0.47, 0.31), 0.35)
        case .alpine: return cityMix(earth, cityRGB(0.44, 0.44, 0.41), 0.45)
        case .borealForest, .temperateForest, .rainforest: return cityMix(earth, cityRGB(0.31, 0.29, 0.21), 0.20)
        default: return earth
        }
    }

    /// Low-contrast patch colour used to break up the ground of each biome.
    private static func biomePatch(_ biome: Biome) -> SIMD3<Float> {
        switch biome {
        case .ocean, .seaIce, .iceCap: return cityRGB(0.68, 0.80, 0.90)
        case .tundra: return cityRGB(0.60, 0.56, 0.48)
        case .borealForest: return cityRGB(0.27, 0.34, 0.20)
        case .temperateForest: return cityRGB(0.30, 0.40, 0.18)
        case .grassland: return cityRGB(0.36, 0.46, 0.22)
        case .savanna: return cityRGB(0.68, 0.60, 0.36)
        case .desert: return cityRGB(0.86, 0.76, 0.54)
        case .rainforest: return cityRGB(0.06, 0.22, 0.09)
        case .alpine: return cityRGB(0.46, 0.47, 0.44)
        }
    }

    /// Tree / rock kinds understood by `addEnvTree`.
    private static let kConifer = 0
    private static let kBroadleaf = 1
    private static let kPalm = 2
    private static let kAcacia = 3
    private static let kBush = 4
    private static let kDead = 5
    private static let kRock = 6

    static func addEnvTree(_ mb: inout CityMeshBuilder, x: Float, z: Float, kind: Int, scale sc: Float, variant v: Float, y: Float = 0, season: CitySeason = .summer, seasonStrength: Float = 0.5) {
        let s = sc
        let barkDark = cityRGB(0.22, 0.16, 0.10)
        let barkMid = cityRGB(0.33, 0.24, 0.15)
        let st = clampf(seasonStrength, 0, 1)
        let winter = season == .winter
        let spring = season == .spring
        let bareProb: Float = winter ? clampf((st - 0.22) / 0.78, 0, 1) * 0.78 : 0
        switch kind {
        case kConifer:
            // Evergreen: flared root collar, slightly leaning trunk, irregular
            // drooping bough tiers instead of a perfect stacked cone.
            let h0 = cityHash(v + 1.3, 4.7)
            let trunkH = (0.095 + 0.035 * h0) * s
            let leanX = (cityHash(v + 2.1, 7.3) - 0.5) * 0.032 * s
            let leanZ = (cityHash(v + 3.7, 9.1) - 0.5) * 0.032 * s
            mb.cylinder(cx: x, cz: z, y0: y, y1: y + 0.024 * s, rBottom: 0.040 * s, rTop: 0.026 * s, segments: 6, side: barkDark, capTop: false)
            mb.taperedSegment(SIMD3(x, y, z), SIMD3(x + leanX, y + trunkH * 1.15, z + leanZ),
                              rA: 0.026 * s, rB: 0.008 * s, segments: 6,
                              side: cityMix(barkDark, barkMid, 0.35))
            let baseRaw = cityMix(cityRGB(0.055, 0.19, 0.115), cityRGB(0.13, 0.29, 0.15), v)
            let baseA = winter ? cityMix(baseRaw, cityRGB(0.09, 0.21, 0.17), 0.32 * st) : baseRaw
            let winterSnow = winter ? clampf(st * 1.12, 0, 1) : 0
            let totalH = (0.33 + 0.10 * h0) * s
            let tiers = 7
            for k in 0..<tiers {
                let f = Float(k) / Float(tiers - 1)
                let y0 = y + trunkH * 0.52 + f * totalH * 0.78
                let tierH = (0.110 - 0.045 * f) * totalH
                let rBase = (0.150 * powf(1.0 - f * 0.90, 0.78) + 0.018) * s
                let ox = (cityHash(v + Float(k) * 1.37, 5.1 + f) - 0.5) * 0.042 * s * (1.0 - 0.35 * f)
                let oz = (cityHash(v + Float(k) * 2.11, 8.3 + f) - 0.5) * 0.042 * s * (1.0 - 0.35 * f)
                let shade = 0.84 + 0.28 * f + (cityHash(v + Float(k) * 0.73, 2.9) - 0.5) * 0.16
                let cxT = x + leanX * (0.45 + 0.55 * f) + ox
                let czT = z + leanZ * (0.45 + 0.55 * f) + oz
                mb.cylinder(cx: cxT, cz: czT, y0: y0, y1: y0 + tierH,
                            rBottom: rBase, rTop: rBase * 0.15, segments: 7 + (k % 2),
                            side: cityShade(baseA, shade), capTop: false)
                if winterSnow > 0.25, cityHash(v + Float(k) * 2.7, 6.1) < 0.30 + 0.62 * winterSnow {
                    let capD = 0.55 + 0.18 * winterSnow
                    mb.cylinder(cx: cxT, cz: czT, y0: y0 + tierH * capD, y1: y0 + tierH * 0.99,
                                rBottom: rBase * 0.62 * (1.0 - capD * 0.55), rTop: rBase * 0.10,
                                segments: 7 + (k % 2), side: cityRGB(0.86, 0.90, 0.95), capTop: false)
                }
            }
            mb.cylinder(cx: x + leanX, cz: z + leanZ,
                        y0: y + trunkH * 0.52 + totalH * 0.78,
                        y1: y + trunkH * 0.52 + totalH * 1.04,
                        rBottom: 0.032 * s, rTop: 0.002 * s, segments: 6,
                        side: cityShade(baseA, 1.15), capTop: false)

        case kBroadleaf:
            // Temperate / tropical broadleaf: leaning trunk with a few visible
            // limbs and an irregular crown of several overlapping leaf clusters.
            let h0 = cityHash(v + 0.7, 2.3)
            let trunkH = (0.10 + 0.055 * h0) * s
            let leanX = (cityHash(v + 4.1, 6.7) - 0.5) * 0.055 * s
            let leanZ = (cityHash(v + 1.9, 8.3) - 0.5) * 0.055 * s
            let top = SIMD3<Float>(x + leanX, y + trunkH, z + leanZ)
            mb.cylinder(cx: x, cz: z, y0: y, y1: y + 0.020 * s, rBottom: 0.046 * s, rTop: 0.028 * s, segments: 6, side: barkDark, capTop: false)
            mb.taperedSegment(SIMD3(x, y, z), top, rA: 0.033 * s, rB: 0.015 * s, segments: 6,
                              side: cityMix(barkDark, barkMid, 0.35 + 0.4 * h0))
            let leafBase = cityMix(cityRGB(0.12, 0.31, 0.13), cityRGB(0.28, 0.48, 0.18), v)
            let bare = winter && cityHash(v + 4.7, 8.9) < bareProb
            let clusters = 6 + Int(h0 * 2.999)
            for k in 0..<clusters {
                let f = Float(k)
                let ang = f * 2.39996 + v * 5.7 + (cityHash(v + f * 1.3, 3.7) - 0.5) * 0.45
                let elev = cityHash(v + f * 2.1, 6.1)
                let dist = (k == 0 ? 0.0 : (0.048 + 0.060 * cityHash(v + f * 0.9, 7.9))) * s
                let cxC = top.x + cosf(ang) * dist
                let czC = top.z + sinf(ang) * dist
                let cyC = y + trunkH + (0.040 + 0.070 * elev) * s
                let rr = (0.076 + 0.046 * cityHash(v + f * 3.1, 9.2)) * s * (k == 0 ? 1.16 : 1.0)
                let branchStart = SIMD3(x + leanX * 0.62, y + trunkH * 0.70, z + leanZ * 0.62)
                let branchEnd = SIMD3(cxC, cyC - rr * 0.12, czC)
                if k != 0 {
                    mb.taperedSegment(branchStart, branchEnd, rA: 0.015 * s, rB: 0.0045 * s, segments: 5,
                                      side: cityMix(barkDark, barkMid, 0.55))
                }
                if bare { continue }
                let baseLeaf = cityMix(leafBase, cityRGB(0.20, 0.40, 0.14), cityHash(v + f * 1.7, 5.3))
                let col = cityShade(seasonalLeafColor(baseLeaf, season: season, strength: seasonStrength, variant: v + f * 0.37),
                                    0.84 + 0.32 * cityHash(v + f * 2.3, 8.1))
                let flat = 0.72 + 0.28 * cityHash(v + f * 0.7, 4.4)
                let stretch = 0.88 + 0.28 * cityHash(v + f * 2.7, 1.9)
                mb.sphere(cx: cxC, cy: cyC, cz: czC, rx: rr * stretch, ry: rr * flat, rz: rr * (1.88 - stretch),
                          segments: 6, rings: 4, color: col)
                if spring && k > 0 && cityHash(v + f * 3.3, 5.5) > 0.52 {
                    let blossomC = cityHash(v + f * 1.9, 2.3) > 0.5 ? cityRGB(0.94, 0.78, 0.84) : cityRGB(0.96, 0.94, 0.86)
                    mb.sphere(cx: cxC + rr * 0.34, cy: cyC + rr * 0.28, cz: czC - rr * 0.16,
                              rx: rr * 0.34, ry: rr * 0.28, rz: rr * 0.32, segments: 5, rings: 3, color: blossomC)
                }
            }

        case kPalm:
            // Tropical palm: curved segmented trunk, drooping fronds radiating in
            // an irregular crown and a small coconut cluster.
            let h0 = cityHash(v + 2.7, 4.1)
            let trunkH = (0.20 + 0.075 * h0) * s
            let leanDir = v * 6.2832
            let leanAmt = (0.045 + 0.055 * h0) * s
            var prev = SIMD3<Float>(x, y, z)
            let trunkSegs = 5
            for k in 1...trunkSegs {
                let t = Float(k) / Float(trunkSegs)
                let bend = t * t * leanAmt
                let np = SIMD3<Float>(x + cosf(leanDir) * bend, y + trunkH * t, z + sinf(leanDir) * bend)
                let r0 = (0.025 - 0.013 * Float(k - 1) / Float(trunkSegs)) * s
                let r1 = (0.025 - 0.013 * t) * s
                let bark = cityShade(cityRGB(0.40, 0.31, 0.20), 0.84 + 0.28 * cityHash(v + Float(k) * 1.4, 2.2))
                mb.taperedSegment(prev, np, rA: r0, rB: r1, segments: 6, side: bark, capEnds: true)
                prev = np
            }
            let crown = prev
            let leafRaw = cityMix(cityRGB(0.10, 0.37, 0.14), cityRGB(0.24, 0.52, 0.20), v)
            let leafA = seasonalLeafColor(leafRaw, season: season, strength: seasonStrength * 0.55, variant: v)
            let fronds = 8
            for k in 0..<fronds {
                let ang = Float(k) / Float(fronds) * 6.2832 + (cityHash(v + Float(k) * 1.1, 7.7) - 0.5) * 0.55
                let len = (0.16 + 0.075 * cityHash(v + Float(k) * 2.3, 3.9)) * s
                let droop = (0.070 + 0.050 * cityHash(v + Float(k) * 0.7, 9.4)) * s
                let lift = (0.032 + 0.022 * cityHash(v + Float(k) * 1.9, 5.2)) * s
                let dir = SIMD2<Float>(cosf(ang), sinf(ang))
                let p0 = crown + SIMD3<Float>(0, 0.004 * s, 0)
                let p1 = p0 + SIMD3<Float>(dir.x * len * 0.55, lift, dir.y * len * 0.55)
                let p2 = p0 + SIMD3<Float>(dir.x * len, lift - droop, dir.y * len)
                let col = cityShade(leafA, 0.86 + 0.28 * cityHash(v + Float(k) * 2.9, 1.7))
                mb.taperedSegment(p0, p1, rA: 0.015 * s, rB: 0.009 * s, segments: 5, side: col)
                mb.taperedSegment(p1, p2, rA: 0.009 * s, rB: 0.0015 * s, segments: 5, side: cityShade(col, 1.06))
            }
            mb.sphere(cx: crown.x, cy: crown.y + 0.004 * s, cz: crown.z, rx: 0.034 * s, ry: 0.028 * s, rz: 0.034 * s,
                      segments: 6, rings: 4, color: cityRGB(0.26, 0.38, 0.14))
            for k in 0..<3 {
                let a = Float(k) * 2.1 + v * 3.0
                mb.sphere(cx: crown.x + cosf(a) * 0.022 * s, cy: crown.y - 0.010 * s, cz: crown.z + sinf(a) * 0.022 * s,
                          rx: 0.018 * s, ry: 0.016 * s, rz: 0.018 * s, segments: 5, rings: 3,
                          color: cityRGB(0.34, 0.25, 0.13))
            }

        case kAcacia:
            // Savanna acacia: forked trunk and a layered, irregular umbrella canopy.
            let h0 = cityHash(v + 3.3, 5.9)
            let trunkH = (0.095 + 0.045 * h0) * s
            let leanX = (cityHash(v + 1.7, 7.1) - 0.5) * 0.045 * s
            let top = SIMD3<Float>(x + leanX, y + trunkH, z)
            mb.cylinder(cx: x, cz: z, y0: y, y1: y + 0.020 * s, rBottom: 0.036 * s, rTop: 0.022 * s, segments: 6, side: barkDark, capTop: false)
            mb.taperedSegment(SIMD3(x, y, z), top, rA: 0.026 * s, rB: 0.014 * s, segments: 6,
                              side: cityMix(barkDark, barkMid, 0.45))
            let leafRaw = cityMix(cityRGB(0.20, 0.33, 0.13), cityRGB(0.35, 0.44, 0.16), v)
            let leaf = seasonalLeafColor(leafRaw, season: season, strength: seasonStrength, variant: v)
            let bare = winter && cityHash(v + 5.3, 7.1) < bareProb
            let lobes = 5
            for k in 0..<lobes {
                let f = Float(k)
                let ang = f * 2.39996 + v * 4.3
                let dist = (k == 0 ? 0.0 : (0.055 + 0.055 * cityHash(v + f * 1.5, 6.4))) * s
                let cxC = top.x + cosf(ang) * dist
                let czC = top.z + sinf(ang) * dist * 0.85
                let cyC = y + trunkH + (0.022 + 0.026 * cityHash(v + f * 2.1, 8.7)) * s
                if k != 0 {
                    let start = SIMD3(x + leanX * 0.6, y + trunkH * 0.72, z)
                    mb.taperedSegment(start, SIMD3(cxC, cyC - 0.010 * s, czC), rA: 0.012 * s, rB: 0.004 * s,
                                      segments: 5, side: cityMix(barkDark, barkMid, 0.55))
                }
                if bare { continue }
                let rr = (0.10 + 0.04 * cityHash(v + f * 2.9, 1.5)) * s
                let col = cityShade(leaf, 0.86 + 0.26 * cityHash(v + f * 1.1, 4.8))
                mb.sphere(cx: cxC, cy: cyC, cz: czC, rx: rr, ry: (0.032 + 0.018 * cityHash(v + f * 0.6, 3.2)) * s,
                          rz: rr * (0.78 + 0.25 * cityHash(v + f * 2.3, 7.6)), segments: 7, rings: 4, color: col)
            }

        case kBush:
            // Bush: a few uneven leaf mounds at ground level.
            let r = (0.046 + 0.032 * v) * s
            let leaf = seasonalLeafColor(cityMix(cityRGB(0.17, 0.29, 0.12), cityRGB(0.30, 0.37, 0.15), v),
                                         season: season, strength: seasonStrength * 0.8, variant: v)
            let n = 4
            for k in 0..<n {
                let f = Float(k)
                let ang = f * 2.39996 + v * 3.1
                let d = k == 0 ? 0.0 : r * (0.55 + 0.25 * cityHash(v + f, 2.7))
                let rr = r * (k == 0 ? 1.0 : (0.55 + 0.25 * cityHash(v + f * 1.7, 5.4)))
                mb.sphere(cx: x + cosf(ang) * d, cy: y + rr * 0.55, cz: z + sinf(ang) * d,
                          rx: rr * (0.9 + 0.25 * cityHash(v + f, 7.2)), ry: rr * 0.70, rz: rr,
                          segments: 6, rings: 4,
                          color: cityShade(leaf, 0.84 + 0.30 * cityHash(v + f * 2.2, 3.8)))
            }

        case kDead:
            // Dead tree: leaning snag with a couple of twisted limbs.
            let h0 = cityHash(v + 0.9, 6.4)
            let hgt = (0.10 + 0.07 * v) * s
            let leanX = (h0 - 0.5) * 0.05 * s
            let top = SIMD3<Float>(x + leanX, y + hgt, z)
            let wood = cityRGB(0.30, 0.27, 0.23)
            mb.taperedSegment(SIMD3(x, y, z), top, rA: 0.024 * s, rB: 0.006 * s, segments: 5, side: wood)
            for k in 0..<3 {
                let f = Float(k)
                let start = SIMD3(x + leanX * (0.45 + 0.2 * f), y + hgt * (0.48 + 0.15 * f), z)
                let ang = f * 2.2 + v * 5.0
                let len = (0.065 + 0.035 * cityHash(v + f, 4.2)) * s
                let end = start + SIMD3(cosf(ang) * len, 0.040 * s * (0.5 + cityHash(v + f * 1.3, 7.8)), sinf(ang) * len)
                mb.taperedSegment(start, end, rA: 0.009 * s, rB: 0.002 * s, segments: 4, side: cityShade(wood, 0.92))
            }

        default:
            let r = (0.07 + 0.10 * v) * s
            let rockC = cityMix(cityRGB(0.38, 0.37, 0.35), cityRGB(0.52, 0.49, 0.44), v)
            mb.sphere(cx: x, cy: y + r * 0.35, cz: z, rx: r, ry: r * 0.62, rz: r * 0.85, segments: 6, rings: 4, color: rockC)
            mb.sphere(cx: x + r * 0.55, cy: y + r * 0.22, cz: z + r * 0.25, rx: r * 0.55, ry: r * 0.42, rz: r * 0.5, segments: 5, rings: 3, color: cityShade(rockC, 0.88))
        }
    }

    static func addMountain(_ mb: inout CityMeshBuilder, x: Float, z: Float, radius rad: Float, height hgt: Float, variant v: Float, snow: Bool, snowAmount: Float = 1.0, baseY: Float = 0) {
        let rockA = cityMix(cityRGB(0.35, 0.35, 0.34), cityRGB(0.47, 0.42, 0.36), v)
        let rockB = cityShade(rockA, 0.82)
        let rockC = cityShade(rockA, 1.12)
        // Main peak and two shoulder ridges for an irregular skyline.
        mb.cylinder(cx: x, cz: z, y0: baseY, y1: baseY + hgt, rBottom: rad, rTop: 0.01, segments: 9, side: rockA, top: rockB, capTop: false)
        mb.cylinder(cx: x - rad * 0.52, cz: z + rad * 0.28, y0: baseY, y1: baseY + hgt * 0.62, rBottom: rad * 0.68, rTop: 0.01, segments: 7, side: rockB, capTop: false)
        mb.cylinder(cx: x + rad * 0.50, cz: z - rad * 0.24, y0: baseY, y1: baseY + hgt * 0.74, rBottom: rad * 0.60, rTop: 0.01, segments: 7, side: rockC, capTop: false)
        if snow {
            let capH = hgt * (0.17 + 0.21 * clampf(snowAmount, 0, 1))
            mb.cylinder(cx: x, cz: z, y0: baseY + hgt - capH, y1: baseY + hgt + 0.02, rBottom: rad * 0.31, rTop: 0.01, segments: 9, side: cityRGB(0.89, 0.93, 0.97), top: cityRGB(0.94, 0.96, 1.0), capTop: false)
            mb.cylinder(cx: x + rad * 0.50, cz: z - rad * 0.24, y0: baseY + hgt * 0.74 - hgt * 0.07, y1: baseY + hgt * 0.74 + 0.01, rBottom: rad * 0.20, rTop: 0.01, segments: 7, side: cityRGB(0.88, 0.92, 0.96), capTop: false)
        }
    }

    // MARK: Farms and crops

    /// Visual style of a specific crop so clicked settlements always draw the
    /// same crops (wheat is a golden grain field, flax shows blue flowers,
    /// olives/figs are orchards, dates are palms, grapes are trellised vines...).
    struct CropLook {
        let style: Int      // 0 grain, 1 pulse/vegetable, 2 flower, 3 orchard, 4 palm, 5 tall stalk, 6 broad leaf, 7 root, 8 vine
        let row: SIMD3<Float>
        let accent: SIMD3<Float>
        let height: Float
        let hardy: Bool
    }

    static func cropLook(_ name: String) -> CropLook {
        switch name {
        case "Wheat":
            return CropLook(style: 0, row: cityRGB(0.78, 0.66, 0.27), accent: cityRGB(0.88, 0.78, 0.40), height: 0.085, hardy: true)
        case "Barley":
            return CropLook(style: 0, row: cityRGB(0.82, 0.74, 0.44), accent: cityRGB(0.90, 0.84, 0.58), height: 0.080, hardy: true)
        case "Oats":
            return CropLook(style: 0, row: cityRGB(0.70, 0.64, 0.36), accent: cityRGB(0.80, 0.75, 0.48), height: 0.085, hardy: true)
        case "Rye":
            return CropLook(style: 0, row: cityRGB(0.58, 0.62, 0.30), accent: cityRGB(0.66, 0.70, 0.38), height: 0.095, hardy: true)
        case "Millet":
            return CropLook(style: 0, row: cityRGB(0.68, 0.60, 0.30), accent: cityRGB(0.78, 0.68, 0.36), height: 0.075, hardy: false)
        case "Sorghum":
            return CropLook(style: 0, row: cityRGB(0.56, 0.34, 0.18), accent: cityRGB(0.68, 0.30, 0.16), height: 0.110, hardy: false)
        case "Rice":
            return CropLook(style: 0, row: cityRGB(0.52, 0.64, 0.28), accent: cityRGB(0.72, 0.74, 0.38), height: 0.070, hardy: false)
        case "Maize":
            return CropLook(style: 5, row: cityRGB(0.36, 0.52, 0.20), accent: cityRGB(0.84, 0.72, 0.30), height: 0.150, hardy: false)
        case "Lentils":
            return CropLook(style: 1, row: cityRGB(0.38, 0.50, 0.24), accent: cityRGB(0.52, 0.40, 0.26), height: 0.050, hardy: false)
        case "Peas":
            return CropLook(style: 1, row: cityRGB(0.34, 0.52, 0.22), accent: cityRGB(0.56, 0.68, 0.32), height: 0.055, hardy: false)
        case "Chickpeas":
            return CropLook(style: 1, row: cityRGB(0.46, 0.52, 0.26), accent: cityRGB(0.60, 0.56, 0.34), height: 0.050, hardy: false)
        case "Soybeans":
            return CropLook(style: 1, row: cityRGB(0.34, 0.50, 0.20), accent: cityRGB(0.50, 0.62, 0.28), height: 0.055, hardy: false)
        case "Flax":
            return CropLook(style: 2, row: cityRGB(0.42, 0.54, 0.36), accent: cityRGB(0.45, 0.58, 0.84), height: 0.075, hardy: false)
        case "Olives":
            return CropLook(style: 3, row: cityRGB(0.36, 0.44, 0.28), accent: cityRGB(0.24, 0.30, 0.20), height: 0.130, hardy: false)
        case "Grapes":
            return CropLook(style: 8, row: cityRGB(0.30, 0.46, 0.22), accent: cityRGB(0.30, 0.20, 0.36), height: 0.110, hardy: false)
        case "Dates":
            return CropLook(style: 4, row: cityRGB(0.26, 0.44, 0.20), accent: cityRGB(0.42, 0.30, 0.18), height: 0.180, hardy: false)
        case "Figs":
            return CropLook(style: 3, row: cityRGB(0.32, 0.48, 0.24), accent: cityRGB(0.40, 0.28, 0.38), height: 0.120, hardy: false)
        case "Turnips":
            return CropLook(style: 7, row: cityRGB(0.38, 0.54, 0.24), accent: cityRGB(0.82, 0.76, 0.64), height: 0.050, hardy: true)
        case "Potatoes":
            return CropLook(style: 7, row: cityRGB(0.34, 0.50, 0.24), accent: cityRGB(0.88, 0.86, 0.78), height: 0.045, hardy: true)
        case "Bananas":
            return CropLook(style: 6, row: cityRGB(0.30, 0.56, 0.20), accent: cityRGB(0.44, 0.66, 0.24), height: 0.170, hardy: false)
        case "Taro":
            return CropLook(style: 6, row: cityRGB(0.28, 0.52, 0.24), accent: cityRGB(0.38, 0.62, 0.26), height: 0.085, hardy: false)
        case "Sugarcane":
            return CropLook(style: 5, row: cityRGB(0.48, 0.58, 0.26), accent: cityRGB(0.64, 0.68, 0.36), height: 0.190, hardy: false)
        case "Vegetables":
            return CropLook(style: 1, row: cityRGB(0.36, 0.52, 0.22), accent: cityRGB(0.50, 0.62, 0.26), height: 0.055, hardy: false)
        default:
            return CropLook(style: 0, row: cityRGB(0.62, 0.58, 0.32), accent: cityRGB(0.74, 0.66, 0.36), height: 0.070, hardy: false)
        }
    }

    /// Draws the farm plots around a village or town: tilled fields with crop
    /// rows matched to each city's specific crops, seasonal growth (sprouts in
    /// spring, tall/golden in summer, stubble in autumn, frosted fallow or hardy
    /// shoots in winter), boundary fences or hedges and a small shed on some
    /// plots. The number of farms is driven by population so they disappear
    /// progressively as a village grows into a town and then a city.
    static func addFarms(_ mb: inout CityMeshBuilder, layout: CityMapLayout, development: Double,
                         season: CitySeason = .summer, seasonStrength: Float = 0.5) {
        guard !layout.farms.isEmpty else { return }
        let biome = layout.biome
        let crops = layout.crops
        let s = clampf(seasonStrength, 0, 1)
        let wood = cityRGB(0.42, 0.34, 0.23)
        let woodDark = cityShade(wood, 0.78)
        for f in layout.farms {
            let cropName = crops.isEmpty ? "Wheat" : crops[f.crop % crops.count]
            let look = cropLook(cropName)
            let hw = f.halfW, hd = f.halfD
            let v = f.variant
            let start = mb.vertices.count

            // Seasonal crop colour and growth stage.
            var rowCol = look.row
            var accCol = look.accent
            var rowH = look.height
            var fallow = false
            switch season {
            case .winter:
                if look.hardy {
                    rowCol = cityMix(rowCol, cityRGB(0.44, 0.42, 0.26), 0.45 + 0.25 * s)
                    accCol = cityMix(accCol, cityRGB(0.72, 0.74, 0.72), 0.28 + 0.32 * s)
                    rowH *= 0.42
                } else {
                    fallow = true
                    rowCol = cityMix(cityRGB(0.44, 0.37, 0.26), cityRGB(0.76, 0.79, 0.80), 0.15 + 0.35 * s)
                    accCol = cityShade(rowCol, 0.82)
                    rowH = 0.014
                }
            case .spring:
                rowCol = cityMix(rowCol, cityRGB(0.40, 0.58, 0.24), 0.30 + 0.22 * s)
                accCol = cityMix(accCol, cityRGB(0.50, 0.66, 0.30), 0.25 + 0.20 * s)
                rowH *= 0.62
            case .summer:
                rowCol = cityShade(rowCol, 1.02)
            case .autumn:
                if look.style == 0 || look.style == 1 || look.style == 7 {
                    rowCol = cityMix(rowCol, cityRGB(0.74, 0.60, 0.28), 0.28)
                    accCol = cityMix(accCol, cityRGB(0.86, 0.74, 0.40), 0.22)
                } else {
                    rowCol = cityMix(rowCol, cityRGB(0.58, 0.48, 0.24), 0.18)
                }
                rowH *= 0.88
            }

            // Tilled earth pad and raised border around the plot.
            let earth0 = seasonalGround(cityRGB(0.36, 0.29, 0.20), biome: biome, season: season, strength: s)
            let earth = season == .winter
                ? cityMix(earth0, cityRGB(0.80, 0.83, 0.85), 0.14 + 0.28 * s)
                : earth0
            let border = cityShade(earth, 0.78)
            let soil = cityShade(earth, 0.94)
            let edgeW = hw * 2 + 0.05, edgeD = hd * 2 + 0.05
            mb.box(cx: 0, cz: 0, y0: -0.40, y1: 0.0048, w: edgeW, d: edgeD, side: border, top: border)
            mb.box(cx: 0, cz: 0, y0: 0.0048, y1: 0.0060, w: hw * 2, d: hd * 2, side: cityShade(earth, 0.90), top: earth)

            // Optional small field shed in a corner of the plot.
            let hasShed = v > 0.60
            let shedX = hw - 0.105
            let shedZ = -hd + 0.105
            if hasShed {
                let wallC = cityRGB(0.55, 0.46, 0.34)
                let shedRoof = cityRGB(0.40, 0.28, 0.20)
                mb.box(cx: shedX, cz: shedZ, y0: 0.0060, y1: 0.0060 + 0.075, w: 0.145, d: 0.115,
                       side: cityShade(wallC, 0.88), top: wallC)
                mb.gable(cx: shedX, cz: shedZ, baseY: 0.0060 + 0.075, w: 0.165, d: 0.135, h: 0.055,
                         ridgeAlongX: true, roof: shedRoof, gableColor: wallC)
                mb.box(cx: shedX, cz: shedZ + 0.059, y0: 0.0060, y1: 0.0060 + 0.052, w: 0.040, d: 0.010,
                       side: cityRGB(0.24, 0.17, 0.12), top: cityRGB(0.24, 0.17, 0.12))
            }

            // Crop rows across the field.
            let margin: Float = 0.07
            let rowSpacing: Float = (look.style == 3 || look.style == 4 || look.style == 8) ? 0.165 : 0.072
            let usableD = max(0.08, hd * 2 - margin * 2)
            let rowCount = max(2, Int(usableD / rowSpacing))
            let rowStep = usableD / Float(rowCount)
            let xMin = -hw + margin
            let xMaxFull = hw - margin

            for r in 0..<rowCount {
                let z = -hd + margin + (Float(r) + 0.5) * rowStep
                // Keep the last rows clear where the shed stands.
                let xMax = (hasShed && z < -hd + 0.20) ? (hw - 0.225) : xMaxFull
                let usableW = max(0.06, xMax - xMin)
                if usableW <= 0.07 { continue }
                let xMid = (xMin + xMax) * 0.5
                let ro = Float(r)
                // Dark furrow bed under the crop row.
                mb.box(cx: xMid, cz: z, y0: 0.0060, y1: 0.0066, w: usableW, d: rowStep * 0.80,
                       side: cityShade(soil, 0.82), top: cityShade(soil, 0.90))

                switch look.style {
                case 0: // grain: patchy golden/seasonal strips with seed heads
                    let segs = max(3, Int(usableW / 0.15))
                    let segW = usableW / Float(segs)
                    for sg in 0..<segs {
                        let cx = xMin + (Float(sg) + 0.5) * segW
                        let hh = rowH * (0.76 + 0.36 * cityHash(v * 7.1 + ro * 0.31, Float(sg) * 0.57 + 2.1))
                        let c = cityMix(rowCol, accCol, cityHash(v * 3.3 + Float(sg) * 0.7, ro * 0.41))
                        mb.box(cx: cx, cz: z, y0: 0.0066, y1: 0.0066 + hh, w: segW * 0.92, d: rowStep * 0.52,
                               side: cityShade(c, 0.86), top: c)
                    }
                    if !fallow && season != .winter {
                        let headH = rowH * 0.16
                        mb.box(cx: xMid, cz: z, y0: 0.0066 + rowH, y1: 0.0066 + rowH + headH,
                               w: usableW * 0.96, d: rowStep * 0.30, side: accCol, top: cityShade(accCol, 1.04))
                    }

                case 1, 7: // pulses/vegetables and roots: leafy clumps in rows
                    let clumps = max(2, Int(usableW / 0.088))
                    for k in 0..<clumps {
                        let cx = xMin + (Float(k) + 0.5) * usableW / Float(clumps)
                            + (cityHash(v * 11.3 + ro * 0.7, Float(k) * 0.9) - 0.5) * 0.022
                        let hh = rowH * (0.78 + 0.42 * cityHash(v * 5.9 + Float(k) * 0.33, ro * 0.57))
                        let c = cityMix(rowCol, accCol, look.style == 1 ? 0.18 : 0.08)
                        mb.cylinder(cx: cx, cz: z, y0: 0.0066, y1: 0.0066 + hh,
                                    rBottom: rowStep * 0.36, rTop: rowStep * 0.20, segments: 5,
                                    side: cityShade(c, 0.84), top: c, capTop: true)
                        if look.style == 7 && !fallow && season != .winter {
                            // Pale root crown showing at the soil line.
                            mb.cylinder(cx: cx, cz: z, y0: 0.0066, y1: 0.0066 + hh * 0.34,
                                        rBottom: rowStep * 0.16, rTop: rowStep * 0.11, segments: 5,
                                        side: accCol, top: accCol, capTop: true)
                        }
                    }

                case 2: // flax: green stalks topped with blue flowers
                    mb.box(cx: xMid, cz: z, y0: 0.0066, y1: 0.0066 + rowH * 0.68, w: usableW * 0.96,
                           d: rowStep * 0.48, side: cityShade(rowCol, 0.86), top: rowCol)
                    if season == .summer || season == .spring {
                        let segs = max(3, Int(usableW / 0.12))
                        let segW = usableW / Float(segs)
                        for sg in 0..<segs {
                            if cityHash(v * 9.1 + ro * 0.6, Float(sg) * 0.8) < 0.15 { continue }
                            let cx = xMin + (Float(sg) + 0.5) * segW
                            mb.box(cx: cx, cz: z, y0: 0.0066 + rowH * 0.66, y1: 0.0066 + rowH,
                                   w: segW * 0.72, d: rowStep * 0.30, side: accCol, top: cityShade(accCol, 1.08))
                        }
                    }

                case 3: // orchard: olives / figs as small rounded trees on mown strips
                    let trees = max(2, Int(usableW / 0.19))
                    for k in 0..<trees {
                        let cx = xMin + (Float(k) + 0.5) * usableW / Float(trees)
                            + (cityHash(v * 13.7 + ro, Float(k) * 1.7) - 0.5) * 0.035
                        let hh = rowH * (0.78 + 0.36 * cityHash(v * 4.7 + Float(k) * 0.6, ro * 0.8))
                        let trunkC = cityRGB(0.34, 0.27, 0.18)
                        mb.cylinder(cx: cx, cz: z, y0: 0.0066, y1: 0.0066 + hh * 0.54,
                                    rBottom: 0.016, rTop: 0.011, segments: 5, side: trunkC, capTop: false)
                        let crownR = 0.052 + 0.024 * cityHash(v * 6.3 + Float(k) * 0.9, ro * 0.4)
                        let leafBase = cityMix(rowCol, look.accent, 0.12)
                        let crownC = seasonalLeafColor(leafBase, season: season, strength: s,
                                                       variant: v + Float(k) * 0.13 + ro * 0.07)
                        mb.sphere(cx: cx, cy: 0.0066 + hh * 0.72, cz: z,
                                  rx: crownR, ry: crownR * 0.82, rz: crownR, segments: 6, rings: 3,
                                  color: crownC)
                        if !fallow && (season == .summer || season == .autumn) {
                            // A hint of fruit beneath the canopy.
                            mb.sphere(cx: cx + crownR * 0.35, cy: 0.0066 + hh * 0.58, cz: z + crownR * 0.25,
                                      rx: crownR * 0.34, ry: crownR * 0.34, rz: crownR * 0.34,
                                      segments: 5, rings: 2, color: look.accent)
                        }
                    }

                case 4: // dates: palms with feathery drooping fronds
                    let palms = max(2, Int(usableW / 0.22))
                    for k in 0..<palms {
                        let cx = xMin + (Float(k) + 0.5) * usableW / Float(palms)
                            + (cityHash(v * 12.1 + ro, Float(k) * 1.1) - 0.5) * 0.03
                        let hh = rowH * (0.82 + 0.30 * cityHash(v * 3.9 + Float(k) * 0.7, ro * 0.6))
                        let trunkC = cityRGB(0.44, 0.34, 0.22)
                        mb.cylinder(cx: cx, cz: z, y0: 0.0066, y1: 0.0066 + hh * 0.86,
                                    rBottom: 0.023, rTop: 0.014, segments: 5, side: trunkC, capTop: false)
                        let topY = 0.0066 + hh * 0.86
                        let frondC = seasonalLeafColor(rowCol, season: season, strength: s,
                                                       variant: v + Float(k) * 0.17)
                        mb.sphere(cx: cx, cy: topY + 0.012, cz: z, rx: 0.055, ry: 0.030, rz: 0.055,
                                  segments: 6, rings: 3, color: cityShade(frondC, 0.86))
                        for fr in 0..<6 {
                            let ang = Float(fr) / 6.0 * 6.2832 + cityHash(v * 8.7 + Float(k), ro) * 2.0
                            let len: Float = 0.075 + 0.045 * cityHash(Float(fr) * 1.3, v * 5.1 + ro)
                            let tip = SIMD3<Float>(cx + cosf(ang) * len, topY - 0.006, z + sinf(ang) * len)
                            mb.taperedSegment(SIMD3<Float>(cx, topY + 0.010, z), tip,
                                              rA: 0.012, rB: 0.003, segments: 4, side: frondC)
                        }
                    }

                case 5: // maize / sugarcane: tall leafy stalks with tassels
                    let stalks = max(3, Int(usableW / 0.078))
                    for k in 0..<stalks {
                        let cx = xMin + (Float(k) + 0.5) * usableW / Float(stalks)
                            + (cityHash(v * 10.9 + ro, Float(k) * 0.8) - 0.5) * 0.016
                        let hh = rowH * (0.74 + 0.46 * cityHash(v * 5.3 + Float(k) * 0.4, ro * 0.7))
                        let y0: Float = 0.0066
                        mb.box(cx: cx, cz: z, y0: y0, y1: y0 + hh, w: 0.014, d: 0.014,
                               side: cityShade(rowCol, 0.80), top: rowCol)
                        mb.box(cx: cx, cz: z, y0: y0 + hh * 0.54, y1: y0 + hh * 0.80, w: 0.048, d: 0.018,
                               side: cityShade(rowCol, 0.94), top: cityShade(rowCol, 1.05))
                        if !fallow && season != .winter {
                            mb.box(cx: cx, cz: z, y0: y0 + hh * 0.92, y1: y0 + hh * 1.14, w: 0.018, d: 0.018,
                                   side: accCol, top: accCol)
                        }
                    }

                case 6: // bananas / taro: clumps of broad arching leaves
                    let plants = max(2, Int(usableW / 0.13))
                    for k in 0..<plants {
                        let cx = xMin + (Float(k) + 0.5) * usableW / Float(plants)
                            + (cityHash(v * 9.7 + ro, Float(k) * 1.3) - 0.5) * 0.025
                        let hh = rowH * (0.70 + 0.42 * cityHash(v * 6.1 + Float(k) * 0.5, ro * 0.9))
                        let y0: Float = 0.0066
                        mb.cylinder(cx: cx, cz: z, y0: y0, y1: y0 + hh * 0.30,
                                    rBottom: 0.019, rTop: 0.013, segments: 5,
                                    side: cityShade(rowCol, 0.78), capTop: false)
                        let leafC = seasonalLeafColor(cityMix(rowCol, accCol, 0.2), season: season,
                                                      strength: s, variant: v + Float(k) * 0.11 + ro * 0.05)
                        for lf in 0..<5 {
                            let ang = Float(lf) / 5.0 * 6.2832 + cityHash(v * 7.3 + Float(k), ro) * 1.8
                            let reach: Float = 0.050 + 0.035 * cityHash(Float(lf) * 1.7, v * 4.3 + ro)
                            let tipY = y0 + hh * (0.68 + 0.22 * cityHash(Float(lf) * 0.9, v * 2.9))
                            let tip = SIMD3<Float>(cx + cosf(ang) * reach, tipY, z + sinf(ang) * reach)
                            mb.taperedSegment(SIMD3<Float>(cx, y0 + hh * 0.26, z), tip,
                                              rA: 0.015, rB: 0.030, segments: 4,
                                              side: cityShade(leafC, 0.92 + 0.10 * Float(lf % 2)))
                        }
                    }

                default: // 8: grapes on posts and wires
                    let postN = max(2, Int(usableW / 0.15) + 1)
                    for k in 0..<postN {
                        let cx = xMin + Float(k) * usableW / Float(max(1, postN - 1))
                        mb.box(cx: cx, cz: z, y0: 0.0066, y1: 0.0066 + 0.105, w: 0.015, d: 0.015,
                               side: woodDark, top: wood)
                    }
                    let vineH = min(rowH, 0.105)
                    if season == .winter {
                        // Pruned bare vines along the wires.
                        mb.box(cx: xMid, cz: z, y0: 0.0066 + vineH * 0.72, y1: 0.0066 + vineH * 0.82,
                               w: usableW * 0.94, d: 0.018, side: cityShade(rowCol, 0.60),
                               top: cityShade(rowCol, 0.60))
                    } else {
                        let leafC = seasonalLeafColor(rowCol, season: season, strength: s, variant: v + ro * 0.09)
                        mb.box(cx: xMid, cz: z, y0: 0.0066 + vineH * 0.44, y1: 0.0066 + vineH,
                               w: usableW * 0.96, d: 0.040, side: cityShade(leafC, 0.84), top: leafC)
                        if season == .summer || season == .autumn {
                            let clusters = max(2, Int(usableW / 0.14))
                            for g in 0..<clusters {
                                let cx = xMin + (Float(g) + 0.5) * usableW / Float(clusters)
                                mb.box(cx: cx, cz: z + 0.014, y0: 0.0066 + vineH * 0.26,
                                       y1: 0.0066 + vineH * 0.58, w: 0.020, d: 0.018,
                                       side: accCol, top: cityShade(accCol, 1.08))
                            }
                        }
                    }
                }
            }

            // Boundary: post-and-rail fence or clipped hedge depending on the plot.
            if f.fence {
                let postH: Float = 0.074
                let nx = max(2, Int(edgeW / 0.17) + 1)
                for i in 0..<nx {
                    let x = -edgeW * 0.5 + Float(i) * edgeW / Float(nx - 1)
                    for sz in [-edgeD * 0.5, edgeD * 0.5] {
                        mb.box(cx: x, cz: sz, y0: 0.0040, y1: 0.0040 + postH, w: 0.024, d: 0.024,
                               side: woodDark, top: wood)
                    }
                }
                let nz = max(2, Int(edgeD / 0.17) + 1)
                for i in 0..<nz {
                    let z = -edgeD * 0.5 + Float(i) * edgeD / Float(nz - 1)
                    for sx in [-edgeW * 0.5, edgeW * 0.5] {
                        mb.box(cx: sx, cz: z, y0: 0.0040, y1: 0.0040 + postH, w: 0.024, d: 0.024,
                               side: woodDark, top: wood)
                    }
                }
                for railY in [Float(0.030), 0.056] {
                    for sz in [-edgeD * 0.5, edgeD * 0.5] {
                        mb.box(cx: 0, cz: sz, y0: 0.0040 + railY, y1: 0.0040 + railY + 0.013,
                               w: edgeW, d: 0.012, side: wood, top: wood)
                    }
                    for sx in [-edgeW * 0.5, edgeW * 0.5] {
                        mb.box(cx: sx, cz: 0, y0: 0.0040 + railY, y1: 0.0040 + railY + 0.013,
                               w: 0.012, d: edgeD, side: wood, top: wood)
                    }
                }
            } else {
                let hedgeBase = seasonalLeafColor(cityRGB(0.24, 0.38, 0.18), season: season,
                                                  strength: s, variant: v)
                let segX = max(2, Int(edgeW / 0.13))
                let segZ = max(2, Int(edgeD / 0.13))
                for i in 0..<segX {
                    let x = -edgeW * 0.5 + (Float(i) + 0.5) * edgeW / Float(segX)
                    let hh = 0.042 + 0.026 * cityHash(v * 5.1 + Float(i) * 0.7, 1.3)
                    let c = cityShade(hedgeBase, 0.92 + 0.14 * cityHash(Float(i) * 0.9, v * 2.3))
                    for sz in [-edgeD * 0.5, edgeD * 0.5] {
                        mb.box(cx: x, cz: sz, y0: 0.0040, y1: 0.0040 + hh,
                               w: edgeW / Float(segX) * 1.04, d: 0.055,
                               side: cityShade(c, 0.82), top: c)
                    }
                }
                for i in 0..<segZ {
                    let z = -edgeD * 0.5 + (Float(i) + 0.5) * edgeD / Float(segZ)
                    let hh = 0.042 + 0.026 * cityHash(v * 6.7 + Float(i) * 0.8, 2.9)
                    let c = cityShade(hedgeBase, 0.90 + 0.14 * cityHash(Float(i) * 1.1, v * 3.7))
                    for sx in [-edgeW * 0.5, edgeW * 0.5] {
                        mb.box(cx: sx, cz: z, y0: 0.0040, y1: 0.0040 + hh,
                               w: 0.055, d: edgeD / Float(segZ) * 1.04,
                               side: cityShade(c, 0.80), top: c)
                    }
                }
            }

            if mb.vertices.count > start {
                let fy = terrainHeight(x: f.x, z: f.z, layout: layout)
                transformRange(&mb, from: start, yaw: f.yaw, tx: f.x, tz: f.z, ty: fy)
            }
        }
    }

    static func addEnvironment(_ mb: inout CityMeshBuilder, layout: CityMapLayout, winfo: WaterInfo?, wb: Int, season: CitySeason = .summer, seasonStrength: Float = 0.5) {
        let biome = layout.biome
        let R = layout.radius
        var rng = SplitMix64(seed: layout.seed ^ 0x454E_5649_524F_4E31)   // "ENVIRON1"
        func rnd() -> Float { rng.nextFloat() }
        let minX = layout.minX, maxX = layout.maxX, minZ = layout.minZ, maxZ = layout.maxZ
        let ground = seasonalGround(biomeGround(biome), biome: biome, season: season, strength: seasonStrength)
        let patch = seasonalGround(biomePatch(biome), biome: biome, season: season, strength: seasonStrength)
        let frozen = (biome == .iceCap || biome == .seaIce)
        let waterStartD = waterStart(layout, bucket: wb)
        let out2: SIMD2<Float> = {
            guard layout.waterKind > 0 else { return SIMD2<Float>(0, 1) }
            switch layout.waterSide {
            case 0: return SIMD2<Float>(0, 1)
            case 1: return SIMD2<Float>(1, 0)
            case 2: return SIMD2<Float>(0, -1)
            default: return SIMD2<Float>(-1, 0)
            }
        }()
        let riverW = layout.riverWidth
        var airX: Float = 0, airZ: Float = 0, airR: Float = 0
        if let ai = layout.airportBlocks.first, ai < layout.blocks.count {
            let b = layout.blocks[ai]
            airX = b.x; airZ = b.z
            airR = max(b.halfW, b.halfD) * 1.25 + 0.25
        }
        func isWaterZone(_ x: Float, _ z: Float) -> Bool {
            guard layout.waterKind > 0 else { return false }
            let d = simd_dot(SIMD2<Float>(x, z), out2)
            if layout.waterKind == 2 { return d > waterStartD - 0.12 }
            return d > waterStartD - 0.12 && d < waterStartD + riverW + 0.12
        }
        func isFarBank(_ x: Float, _ z: Float) -> Bool {
            guard layout.waterKind == 1 else { return false }
            return simd_dot(SIMD2<Float>(x, z), out2) >= waterStartD + riverW + 0.12
        }
        func blocked(_ x: Float, _ z: Float) -> Bool {
            if airR > 0 && simd_distance(SIMD2<Float>(x, z), SIMD2<Float>(airX, airZ)) < airR { return true }
            if layout.nearFarm(x, z, margin: 0.28) { return true }
            return false
        }

        // Subtle ground colour patches (dune ripples, grass patches, forest floor, ice drifts...).
        let patchCount = 30
        for _ in 0..<patchCount {
            let x = minX + 0.2 + rnd() * (maxX - minX - 0.4)
            let z = minZ + 0.2 + rnd() * (maxZ - minZ - 0.4)
            if isWaterZone(x, z) || blocked(x, z) || layout.footprintContains(x, z, scale: 1.14 * layout.builtExtentFraction) { continue }
            let mixAmt = 0.35 + 0.55 * rnd()
            let c = cityMix(ground, patch, mixAmt)
            let f = 0.94 + 0.12 * rnd()
            let patchY = terrainHeight(x: x, z: z, layout: layout) + 0.004
            mb.disc(cx: x, cz: z, y: patchY, rx: 0.35 + 0.65 * rnd(), rz: 0.28 + 0.50 * rnd(), segments: 12, color: cityShade(c, f))
        }

        // Place one countryside object (kind: 0 conifer, 1 broadleaf, 2 palm, 3 acacia, 4 bush, 5 dead, 6 rock, 7 ice ridge, 8 grass tuft).
        func place(_ kind: Int, _ x: Float, _ z: Float, _ sc: Float, _ v: Float, y: Float = 0) {
            let gy = terrainHeight(x: x, z: z, layout: layout) + y
            switch kind {
            case 7:
                let r = (0.12 + 0.22 * v) * sc
                let hh = (0.16 + 0.46 * v) * sc
                mb.cylinder(cx: x, cz: z, y0: gy, y1: gy + hh, rBottom: r, rTop: 0.004, segments: 6, side: cityRGB(0.78, 0.87, 0.95), top: cityRGB(0.92, 0.96, 1.0), capTop: false)
            case 8:
                let r = (0.028 + 0.020 * v) * sc
                let hh = (0.040 + 0.035 * v) * sc
                let c = seasonalLeafColor(cityMix(cityRGB(0.24, 0.42, 0.17), cityRGB(0.44, 0.58, 0.24), v), season: season, strength: seasonStrength, variant: v)
                mb.cylinder(cx: x, cz: z, y0: gy, y1: gy + hh, rBottom: r, rTop: 0.004, segments: 5, side: c, capTop: false)
                mb.cylinder(cx: x + r * 0.9, cz: z + r * 0.4, y0: gy, y1: gy + hh * 0.8, rBottom: r * 0.8, rTop: 0.003, segments: 5, side: cityShade(c, 0.9), capTop: false)
            case 9:
                // Distant forest canopy clump: a low rounded crown seen from afar.
                let r = (0.50 + 0.60 * v) * sc
                let leaf = cityMix(outerA, outerB, v)
                mb.sphere(cx: x, cy: gy + r * 0.24, cz: z, rx: r, ry: r * 0.36, rz: r * (0.82 + 0.30 * v), segments: 7, rings: 3, color: leaf)
            case 13:
                // Large soft patch of ground variation (meadow, dune, tundra, forest floor).
                let c = cityMix(ground, patch, 0.30 + 0.50 * v)
                mb.disc(cx: x, cz: z, y: gy + 0.006, rx: (0.6 + 1.0 * v) * sc, rz: (0.4 + 0.55 * v) * sc, segments: 10, color: c)
            case 14:
                // Distant ice floe / snow drift.
                let r = (0.45 + 0.65 * v) * sc
                let iceC = cityMix(cityRGB(0.70, 0.82, 0.92), cityRGB(0.90, 0.95, 0.99), v)
                mb.sphere(cx: x, cy: gy + r * 0.10, cz: z, rx: r, ry: r * 0.16, rz: r * (0.65 + 0.35 * v), segments: 7, rings: 3, color: iceC)
            case 15:
                // Distant rocky hill / outcrop.
                let r = (0.40 + 0.60 * v) * sc
                let rockC = cityMix(cityRGB(0.36, 0.36, 0.35), cityRGB(0.50, 0.46, 0.40), v)
                mb.sphere(cx: x, cy: gy + r * 0.28, cz: z, rx: r, ry: r * 0.62, rz: r * 0.85, segments: 6, rings: 3, color: rockC)
            default:
                addEnvTree(&mb, x: x, z: z, kind: kind, scale: sc, variant: v, y: gy, season: season, seasonStrength: seasonStrength)
            }
        }

        // Terrain mountains beside the city: placed just outside the built-up
        // footprint in the direction of the nearby high/alpine cells, so they
        // rise clearly behind the town skyline. Snow caps follow the season and
        // the city's latitude/hemisphere.
        if !layout.mountains.isEmpty {
            for (mi, m) in layout.mountains.enumerated() {
                let baseDist = layout.radius + m.radius * 0.80 + 0.42 + Float(mi) * 0.42
                var placedMtn = false
                for off in [Float(0), 0.26, -0.26, 0.5, -0.5] {
                    let ca = cosf(off), sa = sinf(off)
                    let dx = m.dirX * ca - m.dirZ * sa
                    let dz = m.dirX * sa + m.dirZ * ca
                    let mx = dx * baseDist, mz = dz * baseDist
                    if blocked(mx, mz) || isWaterZone(mx, mz) { continue }
                    let hgt = (1.15 + 1.55 * m.elevation + (m.permanentSnow ? 0.22 : 0.0)) * (0.88 + 0.24 * rnd())
                    let rad = m.radius * (1.05 + 0.20 * rnd())
                    let snowAmt: Float
                    if m.permanentSnow { snowAmt = 0.86 }
                    else if season == .winter { snowAmt = 0.92 }
                    else if season == .summer { snowAmt = 0.20 }
                    else { snowAmt = 0.48 }
                    let snowCap = m.permanentSnow || season == .winter || (m.elevation > 0.72 && season != .summer)
                    let mBase = terrainHeight(x: mx, z: mz, layout: layout)
                    addMountain(&mb, x: mx, z: mz, radius: rad, height: hgt, variant: rnd(), snow: snowCap, snowAmount: snowAmt, baseY: mBase)
                    placedMtn = true
                    break
                }
                _ = placedMtn
            }
        }

        func scatter(_ count: Int, _ kinds: [(Int, Float)], scLo: Float, scHi: Float, farBankOnly: Bool = false, attempts: Int = 5) {
            let totalW = kinds.reduce(Float(0)) { $0 + $1.1 }
            var placed = 0
            var tries = 0
            while placed < count && tries < count * attempts {
                tries += 1
                let x = minX + 0.22 + rnd() * (maxX - minX - 0.44)
                let z = minZ + 0.22 + rnd() * (maxZ - minZ - 0.44)
                if farBankOnly {
                    let d = simd_dot(SIMD2<Float>(x, z), out2)
                    if layout.waterKind != 1 || d < waterStartD + riverW + 0.16 || d > waterStartD + riverW + 2.7 { continue }
                } else {
                    if layout.footprintContains(x, z, scale: 1.10 * layout.builtExtentFraction) { continue }
                    if isFarBank(x, z) { continue }
                }
                if isWaterZone(x, z) || blocked(x, z) { continue }
                let pick = rnd() * totalW
                var acc: Float = 0
                var kind = kinds[0].0
                for (kk, w) in kinds {
                    acc += w
                    if pick <= acc { kind = kk; break }
                }
                let sc = scLo + (scHi - scLo) * rnd()
                place(kind, x, z, sc, rnd())
                placed += 1
            }
        }

        // Distant countryside continuing past the map bounds out to the haze, so the
        // land reads as one continuous landscape in every direction.
        let outerLeafA: SIMD3<Float>
        let outerLeafB: SIMD3<Float>
        switch biome {
        case .borealForest: outerLeafA = cityRGB(0.07, 0.20, 0.13); outerLeafB = cityRGB(0.14, 0.30, 0.16)
        case .rainforest: outerLeafA = cityRGB(0.06, 0.24, 0.08); outerLeafB = cityRGB(0.16, 0.38, 0.12)
        case .savanna: outerLeafA = cityRGB(0.24, 0.32, 0.14); outerLeafB = cityRGB(0.38, 0.42, 0.18)
        case .temperateForest: outerLeafA = cityRGB(0.13, 0.30, 0.14); outerLeafB = cityRGB(0.28, 0.44, 0.18)
        default: outerLeafA = cityRGB(0.16, 0.34, 0.16); outerLeafB = cityRGB(0.30, 0.46, 0.20)
        }
        let outerA = seasonalLeafColor(outerLeafA, season: season, strength: seasonStrength, variant: 0.2)
        let outerB = seasonalLeafColor(outerLeafB, season: season, strength: seasonStrength, variant: 0.8)
        let outerR = R * 3.3 + 9.0
        func scatterOuter(_ count: Int, _ kinds: [(Int, Float)], scLo: Float, scHi: Float, rMin: Float) {
            let totalW = kinds.reduce(Float(0)) { $0 + $1.1 }
            var placed = 0
            var tries = 0
            while placed < count && tries < count * 5 {
                tries += 1
                let rr = rMin + rnd() * (outerR - rMin)
                let ang = rnd() * 6.2832
                let x = cosf(ang) * rr, z = sinf(ang) * rr
                if isWaterZone(x, z) || blocked(x, z) { continue }
                if layout.waterKind == 1 && isFarBank(x, z) && cityHash(rr, x) < 0.2 { continue }
                let pick = rnd() * totalW
                var acc: Float = 0
                var kind = kinds[0].0
                for (kk, w) in kinds {
                    acc += w
                    if pick <= acc { kind = kk; break }
                }
                let sc = scLo + (scHi - scLo) * rnd()
                place(kind, x, z, sc, rnd(), y: 0.002)
                placed += 1
            }
        }
        let outerMin = (biome == .alpine ? R + 4.7 : R + 3.1)

        // Biome-specific countryside.
        switch biome {
        case .borealForest:
            scatter(175, [(kConifer, 0.90), (kBush, 0.10)], scLo: 0.95, scHi: 1.65)
            scatter(14, [(kRock, 1.0)], scLo: 0.7, scHi: 1.2)
        case .temperateForest:
            scatter(145, [(kBroadleaf, 0.76), (kConifer, 0.24)], scLo: 0.90, scHi: 1.50)
            scatter(26, [(kBush, 1.0)], scLo: 0.8, scHi: 1.3)
            scatter(8, [(kRock, 1.0)], scLo: 0.7, scHi: 1.1)
        case .rainforest:
            scatter(122, [(kBroadleaf, 0.50), (kPalm, 0.38), (kBush, 0.12)], scLo: 1.10, scHi: 1.75)
            scatter(34, [(kBush, 0.7), (kPalm, 0.3)], scLo: 0.8, scHi: 1.25)
            scatter(6, [(kRock, 1.0)], scLo: 0.6, scHi: 1.0)
        case .grassland:
            // Open grassy plain: tufts and scattered lone trees and bushes.
            scatter(70, [(8, 1.0)], scLo: 0.8, scHi: 1.5)
            scatter(14, [(kBroadleaf, 0.72), (kBush, 0.28)], scLo: 0.8, scHi: 1.2)
            scatter(6, [(kRock, 1.0)], scLo: 0.6, scHi: 1.0)
        case .savanna:
            scatter(34, [(8, 1.0)], scLo: 0.9, scHi: 1.6)
            scatter(28, [(kAcacia, 0.78), (kBush, 0.22)], scLo: 0.9, scHi: 1.35)
            scatter(10, [(kRock, 1.0)], scLo: 0.7, scHi: 1.2)
        case .desert:
            scatter(10, [(kPalm, 0.6), (kRock, 0.4)], scLo: 0.85, scHi: 1.25)
            scatter(26, [(kRock, 0.75), (kDead, 0.25)], scLo: 0.7, scHi: 1.5)
        case .tundra:
            scatter(38, [(kConifer, 0.70), (kBush, 0.30)], scLo: 0.50, scHi: 0.95)
            scatter(24, [(kRock, 1.0)], scLo: 0.7, scHi: 1.4)
        case .alpine:
            // Ring of snow-capped peaks around the highland town.
            let outAng = atan2f(out2.x, out2.y)
            var peaks = 0
            var tries = 0
            while peaks < 10 && tries < 140 {
                tries += 1
                let ang = rnd() * 6.2832
                if layout.waterKind > 0 {
                    var diff = ang - outAng
                    while diff > Float.pi { diff -= 6.2832 }
                    while diff < -Float.pi { diff += 6.2832 }
                    if abs(diff) < 1.15 { continue }
                }
                let dist = R + 1.45 + rnd() * 1.35
                let x = cosf(ang) * dist, z = sinf(ang) * dist
                let rad = 0.72 + 0.72 * rnd()
                let hgt = 1.05 + 1.65 * rnd()
                if x - rad < minX + 0.1 || x + rad > maxX - 0.1 || z - rad < minZ + 0.1 || z + rad > maxZ - 0.1 { continue }
                if blocked(x, z) { continue }
                let mBase = terrainHeight(x: x, z: z, layout: layout)
                addMountain(&mb, x: x, z: z, radius: rad, height: hgt, variant: rnd(), snow: true, baseY: mBase)
                peaks += 1
            }
            scatter(48, [(kConifer, 0.86), (kBush, 0.14)], scLo: 0.50, scHi: 0.95)
            scatter(26, [(kRock, 1.0)], scLo: 0.7, scHi: 1.5)
        case .iceCap, .seaIce:
            scatter(28, [(7, 1.0)], scLo: 0.8, scHi: 1.7)
            scatter(12, [(kRock, 1.0)], scLo: 0.7, scHi: 1.2)
        default:
            // Open ocean cell (rare): a few palms on the island, or nothing.
            scatter(8, [(kPalm, 0.6), (kBush, 0.4)], scLo: 0.8, scHi: 1.2)
        }

        // The far bank of a river carries the same countryside as the town side.
        if layout.waterKind == 1 {
            let kinds: [(Int, Float)]
            switch biome {
            case .borealForest: kinds = [(kConifer, 0.9), (kBush, 0.1)]
            case .temperateForest: kinds = [(kBroadleaf, 0.76), (kConifer, 0.24)]
            case .rainforest: kinds = [(kBroadleaf, 0.5), (kPalm, 0.4), (kBush, 0.1)]
            case .grassland: kinds = [(kBroadleaf, 0.6), (kBush, 0.4)]
            case .savanna: kinds = [(kAcacia, 0.7), (kBush, 0.3)]
            case .desert: kinds = [(kPalm, 0.7), (kRock, 0.3)]
            case .tundra: kinds = [(kConifer, 0.8), (kBush, 0.2)]
            case .iceCap, .seaIce: kinds = [(7, 1.0)]
            default: kinds = [(kConifer, 0.7), (kBush, 0.3)]
            }
            scatter(54, kinds, scLo: 0.75, scHi: 1.35, farBankOnly: true, attempts: 8)
        }

        // Distant landscape out to the haze in every direction.
        switch biome {
        case .borealForest:
            scatterOuter(100, [(9, 1.0)], scLo: 0.9, scHi: 1.55, rMin: outerMin)
            scatterOuter(28, [(kConifer, 1.0)], scLo: 1.5, scHi: 2.3, rMin: outerMin)
        case .temperateForest:
            scatterOuter(96, [(9, 1.0)], scLo: 0.9, scHi: 1.55, rMin: outerMin)
            scatterOuter(24, [(kBroadleaf, 0.7), (kConifer, 0.3)], scLo: 1.4, scHi: 2.1, rMin: outerMin)
        case .rainforest:
            scatterOuter(100, [(9, 1.0)], scLo: 1.0, scHi: 1.7, rMin: outerMin)
            scatterOuter(26, [(kPalm, 0.5), (kBroadleaf, 0.5)], scLo: 1.5, scHi: 2.2, rMin: outerMin)
        case .grassland:
            scatterOuter(64, [(13, 1.0)], scLo: 0.9, scHi: 1.7, rMin: outerMin)
            scatterOuter(22, [(9, 0.6), (13, 0.4)], scLo: 0.55, scHi: 1.0, rMin: outerMin)
            scatterOuter(10, [(kBroadleaf, 1.0)], scLo: 1.3, scHi: 1.9, rMin: outerMin)
        case .savanna:
            scatterOuter(64, [(13, 1.0)], scLo: 0.9, scHi: 1.7, rMin: outerMin)
            scatterOuter(24, [(9, 1.0)], scLo: 0.5, scHi: 0.95, rMin: outerMin)
            scatterOuter(16, [(kAcacia, 1.0)], scLo: 1.4, scHi: 2.1, rMin: outerMin)
        case .desert:
            scatterOuter(76, [(13, 1.0)], scLo: 1.0, scHi: 1.9, rMin: outerMin)
            scatterOuter(18, [(kRock, 1.0)], scLo: 1.3, scHi: 2.1, rMin: outerMin)
        case .tundra:
            scatterOuter(54, [(13, 1.0)], scLo: 0.9, scHi: 1.7, rMin: outerMin)
            scatterOuter(22, [(kConifer, 1.0)], scLo: 1.1, scHi: 1.7, rMin: outerMin)
            scatterOuter(14, [(kRock, 1.0)], scLo: 1.2, scHi: 1.9, rMin: outerMin)
        case .alpine:
            // A distant range of bigger snow peaks behind the town's ring of mountains.
            let outAng = atan2f(out2.x, out2.y)
            var placedM = 0
            var triesM = 0
            while placedM < 14 && triesM < 110 {
                triesM += 1
                let ang = rnd() * 6.2832
                if layout.waterKind > 0 {
                    var diff = ang - outAng
                    while diff > Float.pi { diff -= 6.2832 }
                    while diff < -Float.pi { diff += 6.2832 }
                    if abs(diff) < 0.95 { continue }
                }
                let dist = R * (1.85 + 0.95 * rnd())
                let x = cosf(ang) * dist, z = sinf(ang) * dist
                if blocked(x, z) { continue }
                let rad = 1.4 + 1.4 * rnd()
                let hgt = 1.9 + 2.7 * rnd()
                let mBase = terrainHeight(x: x, z: z, layout: layout)
                addMountain(&mb, x: x, z: z, radius: rad, height: hgt, variant: rnd(), snow: true, baseY: mBase)
                placedM += 1
            }
            scatterOuter(54, [(13, 1.0), (15, 0.4)], scLo: 0.9, scHi: 1.6, rMin: outerMin)
            scatterOuter(26, [(kConifer, 1.0)], scLo: 1.1, scHi: 1.8, rMin: outerMin)
        case .iceCap, .seaIce:
            scatterOuter(64, [(14, 1.0)], scLo: 0.9, scHi: 1.7, rMin: outerMin)
            scatterOuter(24, [(7, 1.0)], scLo: 1.8, scHi: 3.2, rMin: outerMin)
        default:
            scatterOuter(22, [(13, 1.0)], scLo: 0.9, scHi: 1.5, rMin: outerMin)
        }
    }

    // MARK: Moving agents — people, cars, loiterers, boats, trains, aircraft

    static func buildAgents(layout: CityMapLayout, development: Double, foundingEra: Int, population: Double, crime: Double, orderliness: Double, carsAllowed: Bool, time: Float, trade: Float = 0.35, movers: ((CityMover) -> Void)? = nil) -> [CitySceneVertex] {
        let wb = bucket(for: Int(floor(development)))
        let eraIndex = min(13, max(foundingEra, Int(floor(development))))
        let dock = dockProfile(layout: layout, development: development, trade: trade, population: population)
        var mb = CityMeshBuilder(capacity: 44_000)
        let chaos = Float(clampd(1.0 - orderliness, 0.0, 1.0))
        let streets = layout.streets
        guard !streets.isEmpty else { return [] }
        let R = layout.radius

        // Fishing harbour: moored and drifting boats (when the city has open water).
        let frozenWater = (layout.biome == .iceCap || layout.biome == .seaIce)
        if let w = waterInfo(layout, bucket: wb), !frozenWater {
            let modern = dock.tier >= 3
            let river = layout.waterKind == 1
            let piers = pierSpecs(layout, winfo: w, profile: dock)
            let fy = atan2f(w.outward.x, w.outward.z)
            let h0 = Float(layout.seed & 0xFFFF) / 65535.0
            let classBoatScale: Float = dock.settlementClass == .village ? 0.68 : (dock.settlementClass == .town ? 0.82 : 1.0)
            let mooredSlots = dock.settlementClass == .city ? 2 : 1
            for (pi, pier) in piers.enumerated() {
                for slot in 0..<mooredSlots {
                    let pv = cityHash(h0 + Float(pi) * 0.61, Float(slot) * 2.3 + 1.1)
                    let berth: Float = movers == nil ? 0.085 * (1.0 + 0.3 * pv) : dock.pierWidth * (0.45 + 0.11 * cityHash(h0 + Float(pi) * 0.61, 3.3)) + (modern ? 0.082 : 0.058) * classBoatScale
                    let u = pier.u + (slot == 0 ? -berth : berth)
                    let d = w.shoreW + pier.length * (slot == 0 ? 0.56 : 0.90)
                    let bob = sinf(time * 1.5 + pv * 6.28 + Float(pi)) * 0.004
                    let pt = wPoint(w, u: u, d: d, y: 0.003 + bob)
                    let yaw = fy + (pv - 0.5) * 0.16
                    let accent = CityPalette.awnings[(pi + slot) % CityPalette.awnings.count]
                    let hull: SIMD3<Float> = river
                        ? (modern ? cityRGB(0.40, 0.42, 0.40) : CityPalette.wood)
                        : (modern ? (slot == 0 ? cityRGB(0.86, 0.87, 0.86) : cityRGB(0.22, 0.40, 0.62)) : CityPalette.wood)
                    let sz: Float = (river
                        ? (modern ? 1.05 + 0.24 * pv : 0.94 + 0.18 * pv)
                        : (modern ? 1.55 + 0.4 * pv : 1.15 + 0.25 * pv)) * classBoatScale
                    if let movers { movers(.boat(base: pt, yaw: yaw, size: sz, modern: modern, era: eraIndex, river: river, moored: true, hull: hull, accent: accent)) } else { cityAddBoat(&mb, base: pt, yaw: yaw, size: sz, modern: modern, hull: hull, accent: accent) }
                }
            }
            let drifting: Int
            if !dock.hasDock {
                drifting = 0
            } else if dock.settlementClass == .village {
                drifting = 1
            } else if dock.settlementClass == .town {
                drifting = river ? 1 : 2
            } else {
                drifting = river ? 2 : 3
            }
            for di in 0..<drifting {
                let dv = cityHash(h0 + Float(di) * 0.47, 9.1)
                let dir: Float = dv > 0.5 ? 1 : -1
                var frac = dv + time * (river ? 0.0028 : 0.0045) * dir
                frac = frac - floorf(frac)
                let u = (frac - 0.5) * (w.span * (river ? 0.52 : 0.62))
                let d = river
                    ? w.shoreW + min(layout.riverWidth * 0.42, 0.55 + 0.55 * cityHash(h0 + Float(di) * 0.83, 4.7))
                    : w.shoreW + 1.15 + 0.85 * cityHash(h0 + Float(di) * 0.83, 4.7)
                let bob = sinf(time * 1.3 + dv * 6.28) * 0.005
                let dpt = wPoint(w, u: u, d: d, y: 0.003 + bob)
                let fwd = w.along * dir
                let yaw = atan2f(fwd.x, fwd.z)
                let accent = CityPalette.awnings[(di + 2) % CityPalette.awnings.count]
                let hull: SIMD3<Float> = river
                    ? (modern ? cityRGB(0.38, 0.40, 0.38) : CityPalette.wood)
                    : (modern ? cityRGB(0.22, 0.40, 0.62) : CityPalette.wood)
                let sz: Float = river ? (modern ? 1.05 : 0.95) : (modern ? 1.7 : 1.25)
                if let movers { movers(.boat(base: dpt, yaw: yaw, size: sz, modern: modern, era: eraIndex, river: river, moored: false, hull: hull, accent: accent)) } else { cityAddBoat(&mb, base: dpt, yaw: yaw, size: sz, modern: modern, hull: hull, accent: accent) }
            }
        }

        // Railway: a train running along the station's line once the age of railways has arrived.
        if let sb = layout.stationBlock, sb < layout.blocks.count {
            let sbBlock = layout.blocks[sb]
            let sbEra = CityMapLayout.styleEra(for: sbBlock, development: development, foundingEra: layout.foundingEra)
            if sbEra >= 9 {
                let trackZ = sbBlock.halfD + 0.20
                let trackHalf = R + 2.9
                let loopLen = trackHalf * 2
                let th = cityFract(Float(layout.seed % 997) / 997.0 + 0.13)
                let trainSpeed: Float = 0.62
                let period = loopLen / trainSpeed
                var phase = th + time / period
                phase = phase - floorf(phase)
                let s = -trackHalf + phase * loopLen
                let local = cityRotY(SIMD3<Float>(s, 0, trackZ), sbBlock.yaw)
                let yaw = Float.pi * 0.5 - sbBlock.yaw
                let modern = wb >= 4
                let liveries: [SIMD3<Float>] = [cityRGB(0.16, 0.28, 0.20), cityRGB(0.46, 0.16, 0.14), cityRGB(0.18, 0.26, 0.44), CityPalette.gold]
                let livery = liveries[Int(th * 4.0) % 4]
                let trainY = terrainHeight(x: sbBlock.x + local.x, z: sbBlock.z + local.z, layout: layout) + 0.036
                let trainBase = SIMD3<Float>(sbBlock.x + local.x, trainY, sbBlock.z + local.z)
                if let movers { movers(.train(base: trainBase, yaw: yaw, modern: modern, livery: livery)) } else { cityAddTrain(&mb, base: trainBase, yaw: yaw, modern: modern, livery: livery) }
            }
        }

        // Airport: scheduled landings and takeoffs of several different planes.
        // No plane circles the city: each aircraft parks at its gate, taxis out,
        // rolls and climbs away on takeoff; later it approaches on the extended
        // runway centreline, touches down, rolls out, taxis back to its gate and
        // parks until its next cycle. Planes have different sizes, liveries,
        // gates and periods, so takeoffs and landings overlap in time.
        if let first = layout.airportBlocks.first, first < layout.blocks.count {
            var ready = true
            for idx in layout.airportBlocks where idx < layout.blocks.count {
                if CityMapLayout.styleEra(for: layout.blocks[idx], development: development, foundingEra: layout.foundingEra) < 10 { ready = false; break }
            }
            if ready {
                let blk = layout.blocks[first]
                let halfW = blk.halfW, halfD = blk.halfD
                let len = halfD * 2, wid = halfW * 2
                let rwX = -wid * 0.16
                let rLen = len * 0.94
                let halfRun = rLen * 0.48
                let txX = rwX + wid * 0.42 * 0.5 + 0.075
                let apX = txX + 0.16
                let surfaceY: Float = 0.038
                let blockYaw = blk.yaw
                let airportGround = terrainHeight(x: blk.x, z: blk.z, layout: layout)

                func samplePoly(_ pts: [SIMD2<Float>], _ u: Float) -> SIMD2<Float> {
                    guard pts.count >= 2 else { return pts.first ?? SIMD2<Float>(0, 0) }
                    let uc = min(max(u, 0), 1)
                    var total: Float = 0
                    for i in 1..<pts.count { total += simd_distance(pts[i - 1], pts[i]) }
                    guard total > 0.00001 else { return pts[0] }
                    var target = uc * total
                    for i in 1..<pts.count {
                        let d = simd_distance(pts[i - 1], pts[i])
                        if target <= d || i == pts.count - 1 {
                            let t = d > 0.00001 ? min(max(target / d, 0), 1) : 0
                            return pts[i - 1] + (pts[i] - pts[i - 1]) * t
                        }
                        target -= d
                    }
                    return pts.last ?? SIMD2<Float>(0, 0)
                }
                func smooth01(_ x: Float) -> Float {
                    let tt = min(max(x, 0), 1)
                    return tt * tt * (3 - 2 * tt)
                }
                func pathState(_ pts: [SIMD2<Float>], _ u: Float) -> (p: SIMD2<Float>, yaw: Float) {
                    let uc = min(max(u, 0), 1)
                    let p = samplePoly(pts, uc)
                    let a = samplePoly(pts, max(0, uc - 0.006))
                    let b = samplePoly(pts, min(1, uc + 0.006))
                    let d = b - a
                    let yaw: Float = simd_length(d) > 0.00001 ? atan2f(d.x, d.y) : 0
                    return (p, yaw)
                }
                func emitPlane(lx: Float, ly: Float, lz: Float, localYaw: Float, pitch: Float = 0, scale: Float, livery: SIMD3<Float>) {
                    let wp = cityRotY(SIMD3<Float>(lx, ly, lz), blockYaw) + SIMD3<Float>(blk.x, airportGround, blk.z)
                    if let movers { movers(.plane(base: wp, yaw: blockYaw + localYaw, pitch: pitch, scale: scale, livery: livery)) } else { cityAddPlane(&mb, base: wp, yaw: blockYaw + localYaw, scale: scale, roll: 0, livery: livery) }
                }
                struct PlaneSpec {
                    let scale: Float
                    let period: Float
                    let offset: Float
                    let gateZ: Float
                    let livery: SIMD3<Float>
                }
                let specs: [PlaneSpec] = [
                    PlaneSpec(scale: 1.72, period: 27, offset: 0, gateZ: -halfRun * 0.50, livery: CityPalette.roofRed),
                    PlaneSpec(scale: 2.05, period: 33, offset: 8.5, gateZ: -halfRun * 0.16, livery: CityPalette.roofBlue),
                    PlaneSpec(scale: 1.58, period: 38, offset: 18, gateZ: halfRun * 0.18, livery: CityPalette.copperGreen),
                    PlaneSpec(scale: 1.90, period: 43, offset: 29, gateZ: halfRun * 0.50, livery: CityPalette.gold)
                ]
                for (pi, spec) in specs.enumerated() {
                    let gateZ = min(halfRun * 0.58, max(-halfRun * 0.58, spec.gateZ)) + (pi % 2 == 0 ? -0.02 : 0.02)
                    let rawT = fmodf(time + spec.offset, spec.period)
                    let t = rawT < 0 ? rawT + spec.period : rawT
                    let p = t / spec.period
                    let groundBase = surfaceY + 0.034 * spec.scale
                    let taxiOutPath: [SIMD2<Float>] = [
                        SIMD2(apX, gateZ),
                        SIMD2(apX, gateZ - 0.14),
                        SIMD2(txX, gateZ - 0.14),
                        SIMD2(txX, -halfRun * 0.90),
                        SIMD2(rwX, -halfRun * 0.90),
                        SIMD2(rwX, -halfRun * 0.76)
                    ]
                    let taxiInPath: [SIMD2<Float>] = [
                        SIMD2(rwX, -halfRun * 0.55),
                        SIMD2(txX, -halfRun * 0.55),
                        SIMD2(txX, gateZ - 0.14),
                        SIMD2(apX, gateZ - 0.14),
                        SIMD2(apX, gateZ)
                    ]
                    if p < 0.10 {
                        // Parked at the gate.
                        emitPlane(lx: apX, ly: groundBase, lz: gateZ, localYaw: Float.pi, scale: spec.scale, livery: spec.livery)
                    } else if p < 0.26 {
                        // Taxi out to the runway hold point.
                        let u = (p - 0.10) / 0.16
                        let st = pathState(taxiOutPath, smooth01(u))
                        emitPlane(lx: st.p.x, ly: groundBase, lz: st.p.y, localYaw: st.yaw, scale: spec.scale, livery: spec.livery)
                    } else if p < 0.38 {
                        // Takeoff roll along the runway, rotate and climb away.
                        let u = (p - 0.26) / 0.12
                        let z = -halfRun * 0.76 + halfRun * 4.05 * powf(u, 1.25)
                        let liftStart = halfRun * 0.05
                        let alt = z > liftStart ? min(1.65, (z - liftStart) * 0.48) : 0
                        if z < halfRun * 2.70 {
                            emitPlane(lx: rwX, ly: groundBase + alt, lz: z, localYaw: 0, pitch: 0.24 * smooth01((z - liftStart + 0.15) / 0.5), scale: spec.scale, livery: spec.livery)
                        }
                    } else if p < 0.58 {
                        // Climbed away beyond the visible airfield.
                    } else if p < 0.76 {
                        // Approach from far down the extended centreline and touchdown.
                        let u = (p - 0.58) / 0.18
                        let us = smooth01(u)
                        let z = halfRun * 2.70 - (halfRun * 2.70 - halfRun * 0.78) * us
                        let alt = 0.68 * powf(max(0, 1 - u), 1.35)
                        emitPlane(lx: rwX, ly: groundBase + alt, lz: z, localYaw: Float.pi, pitch: 0.07 * min(1, alt * 8), scale: spec.scale, livery: spec.livery)
                    } else if p < 0.86 {
                        // Landing roll-out along the runway.
                        let u = (p - 0.76) / 0.10
                        let s = smooth01(u)
                        let z = halfRun * 0.78 - (halfRun * 0.78 + halfRun * 0.55) * s
                        emitPlane(lx: rwX, ly: groundBase, lz: z, localYaw: Float.pi, scale: spec.scale, livery: spec.livery)
                    } else {
                        // Taxi back to the gate and park.
                        let u = (p - 0.86) / 0.14
                        let st = pathState(taxiInPath, smooth01(u))
                        emitPlane(lx: st.p.x, ly: groundBase, lz: st.p.y, localYaw: st.yaw, scale: spec.scale, livery: spec.livery)
                    }
                }
            }
        }

        return mb.vertices
    }
}
