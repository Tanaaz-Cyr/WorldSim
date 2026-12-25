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

float3 cityFogTone(float3 lit, float3 worldPos, float3 camPos, constant CitySceneUniforms& u, float strength) {
    float3 c = 1.0 - exp(-lit * 1.35);
    float dist = length(worldPos - camPos);
    float t = clamp((dist - u.params.z) / max(u.params.w - u.params.z, 0.001), 0.0, 1.0);
    float fog = t * t * (3.0 - 2.0 * t) * strength;
    return mix(c, u.fogColor.rgb, fog);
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
    return float4(clamp(c, 0.0, 1.0), 1.0);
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
    static let sand = cityRGB(0.80, 0.68, 0.48)
    static let sandDark = cityRGB(0.66, 0.53, 0.37)
    static let clayRoof = cityRGB(0.64, 0.38, 0.24)
    static let terracotta = cityRGB(0.68, 0.34, 0.22)
    static let thatch = cityRGB(0.70, 0.56, 0.28)
    static let thatchDark = cityRGB(0.56, 0.43, 0.20)
    static let canvas = cityRGB(0.82, 0.76, 0.62)
    static let hide = cityRGB(0.60, 0.46, 0.32)
    static let mudWall = cityRGB(0.62, 0.48, 0.32)
    static let wood = cityRGB(0.42, 0.29, 0.18)
    static let woodDark = cityRGB(0.26, 0.17, 0.11)
    static let woodLight = cityRGB(0.58, 0.43, 0.28)
    static let stone = cityRGB(0.72, 0.70, 0.65)
    static let stoneDark = cityRGB(0.47, 0.46, 0.43)
    static let stoneLight = cityRGB(0.84, 0.82, 0.77)
    static let plasterCream = cityRGB(0.89, 0.84, 0.71)
    static let plasterOchre = cityRGB(0.85, 0.68, 0.42)
    static let plasterRose = cityRGB(0.82, 0.62, 0.54)
    static let plasterBlue = cityRGB(0.62, 0.72, 0.78)
    static let plasterWhite = cityRGB(0.92, 0.92, 0.88)
    static let plasterGreen = cityRGB(0.64, 0.74, 0.60)
    static let roofRed = cityRGB(0.62, 0.25, 0.18)
    static let roofBrown = cityRGB(0.36, 0.22, 0.15)
    static let roofSlate = cityRGB(0.26, 0.28, 0.33)
    static let roofBlue = cityRGB(0.24, 0.34, 0.48)
    static let copperGreen = cityRGB(0.34, 0.56, 0.48)
    static let brick = cityRGB(0.58, 0.27, 0.20)
    static let brickDark = cityRGB(0.42, 0.20, 0.16)
    static let concrete = cityRGB(0.62, 0.62, 0.60)
    static let concreteLight = cityRGB(0.80, 0.80, 0.77)
    static let concreteDark = cityRGB(0.38, 0.40, 0.43)
    static let beige = cityRGB(0.78, 0.72, 0.60)
    static let glassBlue = cityRGB(0.30, 0.52, 0.72)
    static let glassTeal = cityRGB(0.24, 0.60, 0.64)
    static let glassLight = cityRGB(0.58, 0.80, 0.93)
    static let glassDark = cityRGB(0.15, 0.26, 0.40)
    static let glassWarm = cityRGB(0.88, 0.72, 0.44)
    static let steel = cityRGB(0.56, 0.59, 0.63)
    static let steelDark = cityRGB(0.32, 0.35, 0.39)
    static let asphalt = cityRGB(0.14, 0.15, 0.17)
    static let asphaltLight = cityRGB(0.22, 0.23, 0.26)
    static let white = cityRGB(0.93, 0.93, 0.91)
    static let black = cityRGB(0.06, 0.06, 0.07)
    static let gold = cityRGB(0.95, 0.78, 0.36)
    static let neon = cityRGB(0.50, 0.92, 1.0)
    static let beacon = cityRGB(1.0, 0.32, 0.24)
    static let water = cityRGB(0.055, 0.17, 0.28)
    static let grass = cityRGB(0.18, 0.34, 0.17)
    static let leafDark = cityRGB(0.14, 0.32, 0.15)
    static let leafMid = cityRGB(0.22, 0.44, 0.20)
    static let leafLight = cityRGB(0.30, 0.52, 0.24)
    static let grassGround = cityRGB(0.25, 0.33, 0.19)
    static let sandBeach = cityRGB(0.80, 0.74, 0.58)
    static let awnings: [SIMD3<Float>] = [
        cityRGB(0.80, 0.30, 0.26), cityRGB(0.92, 0.70, 0.26), cityRGB(0.26, 0.62, 0.68),
        cityRGB(0.36, 0.70, 0.40), cityRGB(0.66, 0.46, 0.82), cityRGB(0.86, 0.52, 0.28)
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
}

// MARK: - People

struct PersonLook {
    var skin: SIMD3<Float>
    var hair: SIMD3<Float>
    var shirt: SIMD3<Float>
    var pants: SIMD3<Float>
    var shoes: SIMD3<Float>
    var hat: SIMD3<Float>?
}

private func cityLook(_ tone: Float, _ seed: Float, bucket: Int) -> PersonLook {
    let s = cityFract(tone * 5.71 + seed * 0.13)
    let skin = CityPalette.skinTones[Int(s * Float(CityPalette.skinTones.count)) % CityPalette.skinTones.count]
    let hair = CityPalette.hairTones[Int(cityHash(tone, seed + 1.7) * Float(CityPalette.hairTones.count)) % CityPalette.hairTones.count]
    var shirt = CityPalette.shirtTones[Int(cityFract(tone * 9.3 + seed * 0.31) * Float(CityPalette.shirtTones.count)) % CityPalette.shirtTones.count]
    if bucket <= 2 {
        // Earlier ages: mostly linen, wool and earthy dyes.
        let muted = cityMix(shirt, cityRGB(0.72, 0.64, 0.52), 0.55)
        shirt = muted
    } else if bucket == 3 {
        shirt = cityMix(shirt, cityRGB(0.36, 0.34, 0.32), 0.35)
    }
    let pants = CityPalette.pantsTones[Int(cityHash(tone + 2.3, seed + 4.1) * Float(CityPalette.pantsTones.count)) % CityPalette.pantsTones.count]
    let shoes = cityRGB(0.10, 0.08, 0.07)
    var hat: SIMD3<Float>? = nil
    let hatRoll = cityHash(tone + 5.1, seed + 9.7)
    if hatRoll > 0.72 {
        if bucket <= 2 {
            hat = cityMix(CityPalette.canvas, CityPalette.woodDark, 0.4)
        } else if bucket == 3 {
            hat = cityRGB(0.16, 0.16, 0.18)
        } else {
            hat = CityPalette.shirtTones[Int(cityHash(tone + 7.7, seed + 3.3) * Float(CityPalette.shirtTones.count)) % CityPalette.shirtTones.count]
        }
    }
    return PersonLook(skin: skin, hair: hair, shirt: shirt, pants: pants, shoes: shoes, hat: hat)
}

/// Adds a walking (or idling, when `walkAmount` is small) human figure with
/// head, hair or hat, torso, swinging arms and legs, knees and shoes.
/// `height` is roughly the world height of the figure.
func cityAddPerson(_ mb: inout CityMeshBuilder, base: SIMD3<Float>, yaw: Float, height: Float, walkPhase: Float, walkAmount: Float, look: PersonLook) {
    let H = height
    let swing = sinf(walkPhase)
    let amt = clampf(walkAmount, 0, 1)

    // Legs.
    for sgn in [Float(-1), Float(1)] {
        let legSwing = swing * 0.60 * amt * sgn
        let hipWorld = base + cityRotY(SIMD3<Float>(sgn * 0.072 * H, 0.52 * H, 0), yaw)
        let hipFrame = CityPartFrame(origin: hipWorld, yaw: yaw, scale: H)
        cityAddBox(&mb, frame: hipFrame, center: SIMD3<Float>(0, -0.125, 0), size: SIMD3<Float>(0.088, 0.25, 0.10), rotX: legSwing, color: look.pants)
        let kneeWorld = hipFrame.world(cityRotX(SIMD3<Float>(0, -0.25, 0), legSwing))
        let kneeFrame = CityPartFrame(origin: kneeWorld, yaw: yaw, scale: H)
        let kneeBend = max(0, sinf(walkPhase + (sgn > 0 ? 0 : Float.pi))) * 0.75 * amt
        let shinSwing = legSwing + kneeBend
        cityAddBox(&mb, frame: kneeFrame, center: SIMD3<Float>(0, -0.115, 0), size: SIMD3<Float>(0.074, 0.23, 0.085), rotX: shinSwing, color: look.pants)
        let ankleWorld = kneeFrame.world(cityRotX(SIMD3<Float>(0, -0.23, 0), shinSwing))
        let footFrame = CityPartFrame(origin: ankleWorld, yaw: yaw, scale: H)
        cityAddBox(&mb, frame: footFrame, center: SIMD3<Float>(0, -0.008, 0.035), size: SIMD3<Float>(0.085, 0.06, 0.21), color: look.shoes)
    }

    // Upper body bobs gently with each step.
    let bob = (0.5 - 0.5 * abs(cosf(walkPhase))) * 0.022 * amt
    let body = CityPartFrame(origin: base, yaw: yaw, scale: H)
    cityAddBox(&mb, frame: body, center: SIMD3<Float>(0, 0.55 + bob, 0), size: SIMD3<Float>(0.205, 0.13, 0.13), color: look.pants)
    cityAddTapered(&mb, frame: body, y0: 0.56 + bob, y1: 0.90 + bob, bottomW: 0.195, bottomD: 0.118, topW: 0.265, topD: 0.14, color: look.shirt)
    cityAddBox(&mb, frame: body, center: SIMD3<Float>(0, 0.925 + bob, 0), size: SIMD3<Float>(0.068, 0.06, 0.07), color: look.skin)

    // Head, hair and optional hat.
    let headCenter = body.world(SIMD3<Float>(0, 1.02 + bob, 0.006))
    mb.sphere(cx: headCenter.x, cy: headCenter.y, cz: headCenter.z, rx: 0.086 * H, ry: 0.108 * H, rz: 0.094 * H, segments: 7, rings: 4, color: look.skin)
    let hairCenter = body.world(SIMD3<Float>(0, 1.052 + bob, -0.016))
    mb.sphere(cx: hairCenter.x, cy: hairCenter.y, cz: hairCenter.z, rx: 0.091 * H, ry: 0.094 * H, rz: 0.094 * H, segments: 7, rings: 3, color: look.hair)
    if let hat = look.hat {
        let hatCenter = body.world(SIMD3<Float>(0, 1.095 + bob, -0.004))
        mb.cylinder(cx: hatCenter.x, cz: hatCenter.z, y0: hatCenter.y - 0.012 * H, y1: hatCenter.y + 0.05 * H, rBottom: 0.108 * H, rTop: 0.07 * H, segments: 8, side: hat, top: hat, capTop: true)
    }

    // Arms (opposite swing to the legs).
    for sgn in [Float(-1), Float(1)] {
        let armSwing = -swing * 0.55 * amt * sgn
        let shoulder = base + cityRotY(SIMD3<Float>(sgn * 0.145 * H, (0.875 + bob) * H, 0), yaw)
        let shFrame = CityPartFrame(origin: shoulder, yaw: yaw, scale: H)
        cityAddBox(&mb, frame: shFrame, center: SIMD3<Float>(0, -0.095, 0), size: SIMD3<Float>(0.068, 0.20, 0.075), rotX: armSwing, color: look.shirt)
        let elbowWorld = shFrame.world(cityRotX(SIMD3<Float>(0, -0.18, 0), armSwing))
        let elFrame = CityPartFrame(origin: elbowWorld, yaw: yaw, scale: H)
        let foreAngle = armSwing - 0.28 - 0.32 * amt
        cityAddBox(&mb, frame: elFrame, center: SIMD3<Float>(0, -0.075, 0), size: SIMD3<Float>(0.058, 0.17, 0.065), rotX: foreAngle, color: look.shirt)
        let wrist = elFrame.world(cityRotX(SIMD3<Float>(0, -0.16, 0), foreAngle))
        mb.sphere(cx: wrist.x, cy: wrist.y, cz: wrist.z, rx: 0.034 * H, ry: 0.036 * H, rz: 0.034 * H, segments: 5, rings: 3, color: look.skin)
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

    static func pierSpecs(_ layout: CityMapLayout, winfo: WaterInfo) -> [PierSpec] {
        let h = Float(layout.seed & 0xFFFF) / 65535.0
        let count = 2 + Int(cityHash(h, 3.17) * 2.999)
        var out: [PierSpec] = []
        for i in 0..<count {
            let fi = Float(i)
            let base = (fi + 0.5) / Float(count) - 0.5
            let jitter = (cityHash(h + fi * 0.37, 7.3 + fi) - 0.5) * 0.09
            let u = (base * 0.72 + jitter) * winfo.span
            var len = 0.46 + 0.38 * cityHash(h + fi * 0.53, 13.7 + fi)
            if layout.waterKind == 1 { len = min(len, max(0.25, layout.riverWidth * 0.42)) }
            out.append(PierSpec(u: u, length: len))
        }
        return out
    }

    // MARK: Entry point — static scene

    static func buildStatic(layout: CityMapLayout, development: Double, buckets: [UInt8], oldBuckets: [UInt8], changeTimes: [Double], now: Double) -> [CitySceneVertex] {
        let wb = bucket(for: Int(floor(development)))
        var mb = CityMeshBuilder(capacity: 170_000)

        // Surrounding countryside ground (grass, forest floor, sand, rock, ice...) stretching
        // out to the horizon, so the city sits in a continuous landscape rather than on a
        // floating tile with empty sky around it.
        let groundBase = biomeGround(layout.biome)
        let groundHalf: Float = 260.0
        mb.box(cx: (layout.minX + layout.maxX) * 0.5, cz: (layout.minZ + layout.maxZ) * 0.5, y0: -0.10, y1: 0.0, w: groundHalf * 2, d: groundHalf * 2, side: groundBase, top: groundBase)

        // The settled ground of the town: packed earth in old times, paving later,
        // tinted by the surrounding land (trampled snow, sand, rock...).
        let R = layout.radius
        let dirtC = cityDiscColor(layout.biome, wb: wb)
        mb.disc(cx: 0, cz: 0, y: 0.0022, rx: R * 1.15, rz: R * 1.15, segments: 48, color: cityMix(groundBase, dirtC, 0.58))
        mb.disc(cx: 0, cz: 0, y: 0.0038, rx: R * 1.07, rz: R * 1.07, segments: 48, color: dirtC)

        // Streets and muddy lanes.
        for s in layout.streets { addStreet(&mb, street: s, development: development) }

        // Waterfront base, quay and fishing quarter.
        let winfo = waterInfo(layout, bucket: wb)
        if let winfo = winfo {
            addWaterfront(&mb, layout: layout, winfo: winfo, wb: wb)
        }

        // Countryside: forests, mountains, ice ridges, rocks and grass around the town.
        addEnvironment(&mb, layout: layout, winfo: winfo, wb: wb)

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
            let baseY: Float = 0.014
            if stationHere {
                addStationLocal(&mb, layout: layout, block: block, se: se, h: h, baseY: baseY)
            } else if airportHere {
                addAirportLocal(&mb, block: block, h: h, baseY: baseY)
            } else if block.transport == 2 {
                // Open airfield land until the age of flight.
            } else {
                addBlock(&mb, block: block, cx: 0, cz: 0, hw: block.halfW, hd: block.halfD, baseY: baseY, b: b, se: se, h: h)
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
    static func transformRange(_ mb: inout CityMeshBuilder, from start: Int, yaw: Float, tx: Float, tz: Float) {
        let c = cosf(yaw), s = sinf(yaw)
        var i = start
        while i < mb.vertices.count {
            var v = mb.vertices[i]
            let px = v.pos.x, pz = v.pos.z
            v.pos = SIMD4<Float>(px * c + pz * s + tx, v.pos.y, -px * s + pz * c + tz, 1)
            let nx = v.normal.x, nz = v.normal.z
            v.normal = SIMD4<Float>(nx * c + nz * s, v.normal.y, -nx * s + nz * c, 0)
            mb.vertices[i] = v
            i += 1
        }
    }

    // MARK: Streets — mud tracks, cobbles and asphalt

    static func addStreet(_ mb: inout CityMeshBuilder, street: CityStreet, development: Double) {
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
        func emitRibbon(widthScale: Float, y: Float, color: SIMD3<Float>, wobble: Bool) {
            let col = SIMD4<Float>(color.x, color.y, color.z, 0)
            let seedA = street.variant * 9.3 + Float(street.kind) * 1.7 + street.length * 0.37
            func vertexPos(_ i: Int, _ side: Float) -> SIMD3<Float> {
                var w = street.width * widthScale * 0.5
                if wobble {
                    let h1 = cityHash(Float(i) * 0.61 + seedA, side * 1.9 + 0.7)
                    let h2 = cityHash(Float(i) * 1.13 - seedA, side * 2.7 + 3.1)
                    w *= 0.68 + 0.42 * h1 + 0.22 * h2
                }
                let p = pts[i] + normals[i] * (side * w)
                return SIMD3<Float>(p.x, y, p.y)
            }
            for s in 0..<segs {
                let i0 = s, i1 = (s + 1) % n
                let a = vertexPos(i0, -1), b = vertexPos(i0, 1), c = vertexPos(i1, 1), d = vertexPos(i1, -1)
                mb.quad(a, b, c, d, upN, col)
            }
        }
        if level == 0 {
            emitRibbon(widthScale: 1.34, y: yEdge, color: edgeC, wobble: true)
            emitRibbon(widthScale: 1.02, y: yTop, color: topC, wobble: true)
            if street.width >= 0.15 {
                emitRibbon(widthScale: 0.34, y: yTop + 0.0008, color: cityShade(topC, 1.08), wobble: true)
            }
        } else {
            let shoulder: Float = level >= 2 ? (street.kind >= 2 || street.kind == 4 ? 1.42 : 1.30) : 1.26
            emitRibbon(widthScale: shoulder, y: yEdge, color: edgeC, wobble: false)
            emitRibbon(widthScale: 1.0, y: yTop, color: topC, wobble: false)
        }
        // Lane markings on paved main roads once motor traffic is close.
        if level >= 2 && development >= 8.4 && (street.kind == 2 || street.kind == 4) && street.width >= 0.14 {
            let markC = SIMD4<Float>(0.90, 0.88, 0.74, 0.05)
            let spacing: Float = 0.42, dash: Float = 0.17
            var dist: Float = 0.12
            let total = street.length
            while dist + dash < total - 0.08 {
                if street.kind == 4 && (dist < 0.28 || dist > total - 0.38) { dist += spacing; continue }
                let s0 = street.sample(dist / total), s1 = street.sample((dist + dash) / total)
                let n0 = SIMD2<Float>(-s0.tangent.y, s0.tangent.x), n1 = SIMD2<Float>(-s1.tangent.y, s1.tangent.x)
                let hw: Float = 0.011
                let yy = yTop + 0.0014
                let a = SIMD3<Float>(s0.pos.x - n0.x * hw, yy, s0.pos.y - n0.y * hw)
                let b = SIMD3<Float>(s0.pos.x + n0.x * hw, yy, s0.pos.y + n0.y * hw)
                let c = SIMD3<Float>(s1.pos.x + n1.x * hw, yy, s1.pos.y + n1.y * hw)
                let d = SIMD3<Float>(s1.pos.x - n1.x * hw, yy, s1.pos.y - n1.y * hw)
                mb.quad(a, b, c, d, upN, markC)
                dist += spacing
            }
        }
        // Electric street lamps along the principal paved roads once electricity
        // has arrived. Their warm lamp heads are emissive and light up at night.
        if level >= 2 && development >= 9.6 && (street.kind == 2 || street.kind == 4) {
            let total = street.length
            var dist: Float = 0.55
            var side: Float = 1
            while dist < total - 0.2 {
                let sp = street.sample(dist / total)
                let nn = SIMD2<Float>(-sp.tangent.y, sp.tangent.x)
                let px = sp.pos.x + nn.x * side * (street.width * 0.5 + 0.075)
                let pz = sp.pos.y + nn.y * side * (street.width * 0.5 + 0.075)
                mb.box(cx: px, cz: pz, y0: 0.014, y1: 0.168, w: 0.014, d: 0.014, side: CityPalette.asphalt, top: CityPalette.asphalt)
                mb.box(cx: px, cz: pz, y0: 0.168, y1: 0.194, w: 0.034, d: 0.034, side: cityRGB(1.0, 0.86, 0.58), top: cityRGB(1.0, 0.90, 0.66), emissive: 1.15)
                dist += 1.55
                side = -side
            }
        }
    }

    // MARK: Block dispatch

    static func addBlock(_ mb: inout CityMeshBuilder, block: CityBlock, cx: Float, cz: Float, hw: Float, hd: Float, baseY: Float, b: Int, se: Int, h: Float) {
        switch block.kind {
        case .dwellings: addDwellings(&mb, block: block, cx: cx, cz: cz, hw: hw, hd: hd, baseY: baseY, b: b, se: se, h: h)
        case .market: addMarket(&mb, block: block, cx: cx, cz: cz, hw: hw, hd: hd, baseY: baseY, b: b, h: h)
        case .civic: addCivic(&mb, block: block, cx: cx, cz: cz, hw: hw, hd: hd, baseY: baseY, b: b, h: h)
        case .temple: addTemple(&mb, block: block, cx: cx, cz: cz, hw: hw, hd: hd, baseY: baseY, b: b, h: h)
        case .workshop: addWorkshop(&mb, block: block, cx: cx, cz: cz, hw: hw, hd: hd, baseY: baseY, b: b, h: h)
        case .park: addPark(&mb, block: block, cx: cx, cz: cz, hw: hw, hd: hd, baseY: baseY, h: h)
        case .plaza: addPlaza(&mb, block: block, cx: cx, cz: cz, hw: hw, hd: hd, baseY: baseY, h: h)
        case .landmark: addLandmark(&mb, block: block, cx: cx, cz: cz, hw: hw, hd: hd, baseY: baseY, b: b, h: h)
        }
        _ = se
    }

    // MARK: House shell helper

    static func addHouseShell(_ mb: inout CityMeshBuilder, cx: Float, cz: Float, hw: Float, hd: Float, baseY: Float, wallH: Float, wall: SIMD3<Float>, roofCol: SIMD3<Float>, roofType: Int, roofH: Float, ridgeAlongX: Bool, band: SIMD3<Float>? = nil, emissive: Float = 0) {
        let w = hw * 2, d = hd * 2
        mb.box(cx: cx, cz: cz, y0: baseY, y1: baseY + wallH, w: w, d: d, side: wall, emissive: emissive)
        if let band = band {
            mb.box(cx: cx, cz: cz, y0: baseY + wallH * 0.42, y1: baseY + wallH * 0.54, w: w + 0.008, d: d + 0.008, side: band, top: band)
        }
        switch roofType {
        case 0:
            mb.box(cx: cx, cz: cz, y0: baseY + wallH, y1: baseY + wallH + 0.014, w: w * 1.05, d: d * 1.05, side: cityShade(wall, 0.84), top: roofCol)
            if roofH > 0.01 {
                mb.box(cx: cx, cz: cz, y0: baseY + wallH + 0.014, y1: baseY + wallH + roofH + 0.03, w: w * 0.58, d: d * 0.58, side: cityShade(wall, 0.92), top: cityShade(roofCol, 1.10))
            }
        case 1:
            mb.gable(cx: cx, cz: cz, baseY: baseY + wallH, w: w + 0.02, d: d + 0.02, h: roofH, ridgeAlongX: ridgeAlongX, roof: roofCol, gableColor: wall)
        default:
            mb.pyramid(cx: cx, cz: cz, baseY: baseY + wallH, w: w + 0.02, d: d + 0.02, h: roofH, roof: roofCol)
        }
    }

    // MARK: Dwellings — huts, tents, cottages, townhouses, terraces, apartments, towers

    static func addDwellings(_ mb: inout CityMeshBuilder, block: CityBlock, cx: Float, cz: Float, hw: Float, hd: Float, baseY: Float, b: Int, se: Int, h: Float) {
        let v = block.variant, t = block.tint, r = block.richness
        let qw = hw * 0.42, qd = hd * 0.40
        let oxs: [Float] = [-0.48, 0.48]
        let ozs: [Float] = [-0.46, 0.46]

        // In the oldest camping grounds a fire burns in the shared yard: the one
        // light source after dark before electricity.
        if b == 0 && r < 0.62 {
            mb.disc(cx: 0, cz: 0, y: baseY + 0.003, rx: 0.060, rz: 0.060, segments: 10, color: cityRGB(0.20, 0.18, 0.16))
            mb.box(cx: 0, cz: 0, y0: baseY + 0.004, y1: baseY + 0.022, w: 0.095, d: 0.024, side: CityPalette.woodDark)
            mb.box(cx: 0, cz: 0, y0: baseY + 0.004, y1: baseY + 0.022, w: 0.024, d: 0.095, side: CityPalette.woodDark)
            mb.cylinder(cx: 0, cz: 0, y0: baseY + 0.020, y1: baseY + 0.050, rBottom: 0.036, rTop: 0.004, segments: 7, side: cityRGB(1.0, 0.55, 0.16), top: cityRGB(1.0, 0.74, 0.30), capTop: false, emissive: 1.5)
            mb.cylinder(cx: 0, cz: 0, y0: baseY + 0.024, y1: baseY + 0.060, rBottom: 0.020, rTop: 0.003, segments: 6, side: cityRGB(1.0, 0.78, 0.34), top: cityRGB(1.0, 0.88, 0.52), capTop: false, emissive: 1.7)
        }

        switch b {
        case 0:
            // Ancient quarters: mud huts, nomad tents and flat-roofed adobe houses.
            for iz in 0..<2 {
                for ix in 0..<2 {
                    let k = ix + iz * 2
                    if r < 0.22 && k == 3 { continue }
                    let qv = cityHash(v + Float(k) * 1.91, t + 0.37)
                    let qx = cx + oxs[ix] * hw, qz = cz + ozs[iz] * hd
                    let ww = qw * (0.86 + 0.10 * qv), wd = qd * (0.84 + 0.12 * qv)
                    // Poorer outskirts are mostly huts and tents; richer central
                    // quarters mix in flat-roofed houses.
                    let hutProb: Float = 0.24 + 0.44 * (1.0 - r)
                    let tentProb: Float = hutProb + 0.14 + 0.22 * (1.0 - r)
                    if qv < hutProb {
                        // Round mud hut with a thatched cone roof.
                        let rad = min(ww, wd) * 0.80
                        let wallH = (0.078 + 0.045 * cityHash(t + Float(k), v + 2.2)) * h
                        let wall = cityMix(CityPalette.mudWall, CityPalette.sandDark, qv * 2.0)
                        mb.cylinder(cx: qx, cz: qz, y0: baseY, y1: baseY + wallH, rBottom: rad, rTop: rad * 0.90, segments: 10, side: wall, capTop: false)
                        let roofH = (0.075 + 0.045 * cityHash(t + 1.3, Float(k) + 4.1)) * h
                        mb.cylinder(cx: qx, cz: qz, y0: baseY + wallH - 0.004, y1: baseY + wallH + roofH, rBottom: rad * 1.20, rTop: 0.004, segments: 10, side: cityMix(CityPalette.thatch, CityPalette.thatchDark, cityHash(t, Float(k) + 7.1)), capTop: false)
                        mb.box(cx: qx, cz: qz + rad * 0.94, y0: baseY, y1: baseY + wallH * 0.62, w: rad * 0.44, d: rad * 0.22, side: CityPalette.woodDark)
                    } else if qv < tentProb {
                        // Tent of hides or canvas on a ridge pole.
                        let th = (0.115 + 0.035 * cityHash(t + 3.1, Float(k) + 0.9)) * h
                        let tw = ww * 1.78, td = wd * 1.86
                        let fabric = cityMix(CityPalette.canvas, CityPalette.hide, cityHash(v + 4.4, Float(k) + 2.1))
                        let ridgeX = qv > 0.43
                        mb.gable(cx: qx, cz: qz, baseY: baseY + 0.004, w: tw, d: td, h: th, ridgeAlongX: ridgeX, roof: fabric, gableColor: cityShade(fabric, 0.85))
                        mb.box(cx: qx, cz: qz, y0: baseY + 0.004, y1: baseY + 0.012, w: tw * 1.01, d: td * 1.01, side: CityPalette.woodDark)
                        mb.cylinder(cx: qx, cz: qz, y0: baseY + th * 0.96, y1: baseY + th + 0.032 * h, rBottom: 0.006, rTop: 0.004, segments: 5, side: CityPalette.woodDark, capTop: false)
                    } else {
                        // Flat-roofed adobe / stone house.
                        let wallH = (0.075 + 0.055 * cityHash(t + Float(k) * 2.1, v + 5.3)) * h
                        let wall = cityMix(cityMix(CityPalette.sand, CityPalette.sandDark, qv), CityPalette.stone, cityHash(t, Float(k)) * 0.4)
                        addHouseShell(&mb, cx: qx, cz: qz, hw: ww, hd: wd, baseY: baseY, wallH: wallH, wall: wall, roofCol: cityMix(CityPalette.clayRoof, CityPalette.sandDark, 0.45), roofType: 0, roofH: 0.026 * h, ridgeAlongX: true, band: CityPalette.woodDark)
                    }
                }
            }

        case 1:
            // Medieval: thatched cottages and timber-framed townhouses.
            for iz in 0..<2 {
                for ix in 0..<2 {
                    let k = ix + iz * 2
                    if r < 0.42 && k == 3 { continue }
                    let qv = cityHash(v + Float(k) * 2.37, t + 1.71)
                    let qx = cx + oxs[ix] * hw, qz = cz + ozs[iz] * hd
                    let ww = qw * (0.88 + 0.08 * qv), wd = qd * (0.88 + 0.08 * qv)
                    if (r < 0.42 || qv < 0.16) && (k < 3) {
                        // Thatched cottage (with steeper straw roofs on the poor edge of town).
                        let wallH = (0.085 + 0.04 * qv) * h
                        addHouseShell(&mb, cx: qx, cz: qz, hw: ww * 1.05, hd: wd * 1.02, baseY: baseY, wallH: wallH, wall: cityMix(CityPalette.plasterCream, CityPalette.stone, qv), roofCol: cityMix(CityPalette.thatch, CityPalette.thatchDark, qv * 0.7), roofType: 1, roofH: (0.095 + 0.03 * qv) * h, ridgeAlongX: iz == 0, band: CityPalette.woodDark)
                    } else {
                        let wallH = (0.125 + 0.055 * qv) * h
                        let walls = [CityPalette.plasterCream, CityPalette.plasterOchre, CityPalette.plasterRose, CityPalette.plasterBlue, CityPalette.stoneLight]
                        let wall = walls[(Int(cityHash(t + Float(k), v) * 5.0) + k) % walls.count]
                        let roofs = [CityPalette.roofRed, CityPalette.roofBrown, CityPalette.roofSlate]
                        let roof = roofs[(Int(qv * 3.0) + k) % roofs.count]
                        addHouseShell(&mb, cx: qx, cz: qz, hw: ww, hd: wd, baseY: baseY, wallH: wallH, wall: wall, roofCol: roof, roofType: 1, roofH: (0.070 + 0.035 * qv) * h, ridgeAlongX: iz == 1, band: CityPalette.woodDark)
                        if qv > 0.45 {
                            mb.box(cx: qx + ww * 0.45, cz: qz - wd * 0.28, y0: baseY + wallH, y1: baseY + wallH + 0.075 * h, w: 0.034, d: 0.034, side: CityPalette.brickDark)
                        }
                    }
                }
            }

        case 2:
            // Renaissance / Age of Sail / Enlightenment townhouses.
            for iz in 0..<2 {
                for ix in 0..<2 {
                    let k = ix + iz * 2
                    if r < 0.35 && k == 3 { continue }
                    let qv = cityHash(v + Float(k) * 3.11, t + 2.63)
                    let qx = cx + oxs[ix] * hw, qz = cz + ozs[iz] * hd
                    let ww = qw * (0.90 + 0.07 * qv), wd = qd * (0.90 + 0.07 * qv)
                    let wallH = (0.13 + 0.075 * qv) * h
                    let walls = [CityPalette.plasterOchre, CityPalette.plasterCream, CityPalette.plasterRose, CityPalette.brick, CityPalette.plasterBlue, CityPalette.stone]
                    let wall = walls[(Int(cityHash(t + Float(k) * 1.3, v + 0.7) * 6.0) + k) % walls.count]
                    let roofs = [CityPalette.roofRed, CityPalette.roofBlue, CityPalette.roofSlate, CityPalette.roofBrown, CityPalette.terracotta]
                    let roof = roofs[(Int(qv * 5.0) + k + iz) % roofs.count]
                    let rt = qv > 0.62 ? 2 : 1
                    addHouseShell(&mb, cx: qx, cz: qz, hw: ww, hd: wd, baseY: baseY, wallH: wallH, wall: wall, roofCol: roof, roofType: rt, roofH: (0.065 + 0.035 * qv) * h, ridgeAlongX: iz == 1, band: CityPalette.stoneLight)
                    let face: Float = iz == 0 ? -1.0 : 1.0
                    for fl in 0..<2 {
                        let wy = baseY + wallH * (0.30 + 0.38 * Float(fl))
                        mb.box(cx: qx, cz: qz + face * (wd + 0.004), y0: wy, y1: wy + wallH * 0.16, w: ww * 1.15, d: 0.010, side: CityPalette.glassDark)
                    }
                }
            }

        case 3:
            // Industrial brick terraces with slate roofs and chimney stacks.
            let rowW = hw * 1.84
            for row in 0..<2 {
                let rowHalfD = hd * 0.33
                let rz = cz + (row == 0 ? -1 : 1) * hd * 0.46
                let rv = cityHash(v + Float(row) * 4.7, t + 2.9)
                let wallH = (0.095 + 0.040 * rv) * h
                let wall = cityMix(CityPalette.brick, CityPalette.brickDark, rv * 0.7)
                let roof = row % 2 == 0 ? CityPalette.roofSlate : cityMix(CityPalette.roofBrown, CityPalette.roofSlate, 0.5)
                mb.box(cx: cx, cz: rz, y0: baseY, y1: baseY + wallH, w: rowW, d: rowHalfD * 2, side: wall)
                mb.box(cx: cx, cz: rz, y0: baseY, y1: baseY + 0.016, w: rowW + 0.01, d: rowHalfD * 2 + 0.01, side: CityPalette.stoneDark)
                mb.gable(cx: cx, cz: rz, baseY: baseY + wallH, w: rowW + 0.02, d: rowHalfD * 2 + 0.02, h: 0.052 * h, ridgeAlongX: true, roof: roof, gableColor: wall)
                for ch in 0..<2 {
                    let chx = cx + (ch == 0 ? -1 : 1) * rowW * 0.30
                    mb.box(cx: chx, cz: rz + rowHalfD * 0.28, y0: baseY + wallH + 0.02 * h, y1: baseY + wallH + 0.085 * h, w: 0.030, d: 0.030, side: CityPalette.brickDark)
                }
                // Windows along the street face.
                let face: Float = row == 0 ? -1.0 : 1.0
                let winC = CityPalette.glassBlue
                for wI in 0..<6 {
                    let wx = cx - rowW * 0.40 + Float(wI) * (rowW * 0.80 / 5.0)
                    let wy = baseY + wallH * 0.34
                    mb.box(cx: wx, cz: rz + face * (rowHalfD + 0.004), y0: wy, y1: wy + wallH * 0.30, w: 0.034, d: 0.010, side: winC)
                    if wallH > 0.11 {
                        mb.box(cx: wx, cz: rz + face * (rowHalfD + 0.004), y0: baseY + wallH * 0.72, y1: baseY + wallH * 0.72 + wallH * 0.16, w: 0.030, d: 0.010, side: winC)
                    }
                }
            }

        case 4:
            // Electric / Atomic age: suburbs or apartment slabs.
            if r < 0.40 {
                for iz in 0..<2 {
                    for ix in 0..<2 {
                        let k = ix + iz * 2
                        let qv = cityHash(v + Float(k) * 5.3, t + 0.81)
                        let qx = cx + oxs[ix] * hw, qz = cz + ozs[iz] * hd
                        let ww = qw * (0.86 + 0.10 * qv), wd = qd * (0.86 + 0.10 * qv)
                        let wallH = (0.105 + 0.055 * qv) * h
                        let walls = [CityPalette.beige, CityPalette.plasterCream, CityPalette.brick, CityPalette.plasterBlue, CityPalette.concreteLight, CityPalette.plasterWhite]
                        let wall = walls[(Int(cityHash(t + Float(k) * 2.0, v) * 6.0) + k) % walls.count]
                        let roofs = [CityPalette.roofRed, CityPalette.roofBrown, CityPalette.roofSlate, CityPalette.terracotta]
                        let roof = roofs[(Int(qv * 4.0) + k) % roofs.count]
                        let rt = qv > 0.55 ? 2 : 1
                        addHouseShell(&mb, cx: qx, cz: qz, hw: ww, hd: wd, baseY: baseY, wallH: wallH, wall: wall, roofCol: roof, roofType: rt, roofH: (0.050 + 0.035 * qv) * h, ridgeAlongX: iz == 1, band: CityPalette.concreteLight)
                        let face: Float = iz == 0 ? -1.0 : 1.0
                        mb.box(cx: qx, cz: qz + face * (wd + 0.004), y0: baseY + wallH * 0.30, y1: baseY + wallH * 0.72, w: ww * 1.05, d: 0.010, side: CityPalette.glassBlue)
                    }
                }
            } else {
                // Reinforced-concrete apartment slabs with ribbon windows.
                let count = r > 0.68 ? 2 : 2
                for k in 0..<count {
                    let qv = cityHash(v + Float(k) * 6.1, t + 1.37)
                    let sx = cx + (count == 2 ? (k == 0 ? -1 : 1) : 0) * hw * 0.45
                    let sw = hw * 0.38, sd = hd * 0.76
                    let H = (0.22 + 0.17 * qv) * h
                    let walls = [CityPalette.concrete, CityPalette.beige, CityPalette.brick, CityPalette.plasterBlue, CityPalette.concreteLight]
                    let wall = walls[(Int(cityHash(t + Float(k), v + 4.4) * 5.0) + k) % walls.count]
                    mb.box(cx: sx, cz: cz, y0: baseY, y1: baseY + H, w: sw * 2, d: sd * 2, side: wall)
                    let floors = 4 + Int(qv * 3.0)
                    for fl in 1..<floors {
                        let y = baseY + H * Float(fl) / Float(floors)
                        let gcol = (k + fl) % 2 == 0 ? CityPalette.glassBlue : CityPalette.glassDark
                        let litBand = (fl % 2 == 0) && cityHash(t + Float(fl), v + Float(k)) > 0.35
                        mb.box(cx: sx, cz: cz, y0: y - H * 0.035, y1: y + H * 0.035, w: sw * 2 + 0.010, d: sd * 2 + 0.010,
                               side: litBand ? CityPalette.glassWarm : gcol, emissive: litBand ? 0.42 : 0)
                    }
                    // A few lit window strips on the front and back (electric lighting at night).
                    let frontZ2 = sd + 0.007
                    for fl in 1..<floors where (fl + k) % 2 == 0 {
                        let y = baseY + H * Float(fl) / Float(floors)
                        mb.box(cx: sx, cz: cz + frontZ2, y0: y - H * 0.018, y1: y + H * 0.018, w: sw * 0.9, d: 0.008, side: CityPalette.glassWarm, top: CityPalette.glassWarm, emissive: 0.55)
                        mb.box(cx: sx, cz: cz - frontZ2, y0: y - H * 0.018, y1: y + H * 0.018, w: sw * 0.6, d: 0.008, side: CityPalette.glassWarm, top: CityPalette.glassWarm, emissive: 0.40)
                    }
                    // Roof slab, water tank and TV aerial.
                    mb.box(cx: sx, cz: cz, y0: baseY + H, y1: baseY + H + 0.016, w: sw * 2 + 0.014, d: sd * 2 + 0.014, side: CityPalette.concreteDark)
                    mb.box(cx: sx, cz: cz - sd * 0.35, y0: baseY + H + 0.016, y1: baseY + H + 0.060 * h, w: sw * 0.8, d: sd * 0.34, side: CityPalette.concrete, top: CityPalette.concreteDark)
                    mb.cylinder(cx: sx + sw * 0.5, cz: cz + sd * 0.45, y0: baseY + H + 0.016, y1: baseY + H + 0.11 * h, rBottom: 0.006, rTop: 0.003, segments: 5, side: CityPalette.steel, capTop: false)
                }
            }

        default:
            // Information / Orbital age: villas or glass skyscrapers.
            if r < 0.32 {
                for iz in 0..<2 {
                    for ix in 0..<2 {
                        let k = ix + iz * 2
                        let qv = cityHash(v + Float(k) * 7.3, t + 1.11)
                        let qx = cx + oxs[ix] * hw, qz = cz + ozs[iz] * hd
                        let ww = qw * (0.86 + 0.10 * qv), wd = qd * (0.86 + 0.10 * qv)
                        let wallH = (0.105 + 0.06 * qv) * h
                        let walls = [CityPalette.plasterWhite, CityPalette.concreteLight, CityPalette.beige, CityPalette.plasterBlue]
                        let wall = walls[(Int(cityHash(t + Float(k), v) * 4.0) + k) % walls.count]
                        addHouseShell(&mb, cx: qx, cz: qz, hw: ww, hd: wd, baseY: baseY, wallH: wallH, wall: wall, roofCol: CityPalette.concreteDark, roofType: 0, roofH: 0.014 * h, ridgeAlongX: true)
                        let face: Float = iz == 0 ? -1.0 : 1.0
                        mb.box(cx: qx, cz: qz + face * (wd + 0.004), y0: baseY + wallH * 0.28, y1: baseY + wallH * 0.78, w: ww * 1.10, d: 0.010, side: CityPalette.glassLight, emissive: 0.38)
                        mb.box(cx: qx, cz: qz + face * (wd + 0.004), y0: baseY + wallH * 0.88, y1: baseY + wallH * 0.88 + 0.032 * h, w: ww * 1.05, d: 0.010, side: CityPalette.glassTeal)
                    }
                }
            } else {
                let count = r > 0.70 ? 3 : 2
                let halfW = (count == 3 ? hw * 0.29 : hw * 0.38)
                let spacing = hw * 0.64
                let glasses = [CityPalette.glassBlue, CityPalette.glassTeal, CityPalette.glassLight, CityPalette.glassDark]
                for k in 0..<count {
                    let qv = cityHash(v + Float(k) * 8.7, t + 2.21)
                    let sx = cx + (Float(k) - Float(count - 1) * 0.5) * spacing
                    let sw = halfW, sd = hd * 0.72
                    let H = (0.34 + 0.36 * qv) * h
                    let glass = glasses[(Int(cityHash(t + Float(k) * 1.7, v) * 4.0) + k) % glasses.count]
                    let frame = (k + count) % 2 == 0 ? CityPalette.concreteLight : CityPalette.steel
                    // Podium.
                    mb.box(cx: sx, cz: cz, y0: baseY, y1: baseY + H * 0.12, w: sw * 2.10, d: sd * 2.06, side: CityPalette.concreteLight)
                    // Main shaft with a crown setback.
                    let top1 = baseY + H * 0.84
                    mb.box(cx: sx, cz: cz, y0: baseY + H * 0.12, y1: top1, w: sw * 2, d: sd * 2, side: glass, top: glass)
                    mb.box(cx: sx, cz: cz, y0: top1, y1: baseY + H, w: sw * 1.45, d: sd * 1.45, side: glass, top: frame)
                    // Floor spandrels.
                    var yb = baseY + H * 0.12 + 0.062
                    while yb < baseY + H * 0.82 {
                        mb.box(cx: sx, cz: cz, y0: yb, y1: yb + 0.013, w: sw * 2 + 0.008, d: sd * 2 + 0.008, side: frame)
                        yb += 0.066
                    }
                    // Lit window strips on the front and back faces (glass towers glow at night).
                    for face in [Float(-1), Float(1)] {
                        let zf = cz + face * (sd + 0.007)
                        mb.box(cx: sx - sw * 0.32, cz: zf, y0: baseY + H * 0.18, y1: baseY + H * 0.80, w: sw * 0.34, d: 0.008, side: CityPalette.glassWarm, top: CityPalette.glassWarm, emissive: 0.50)
                        mb.box(cx: sx + sw * 0.28, cz: zf, y0: baseY + H * 0.24, y1: baseY + H * 0.74, w: sw * 0.30, d: 0.008, side: (k % 2 == 0 ? CityPalette.glassLight : CityPalette.glassWarm), top: CityPalette.glassLight, emissive: 0.42)
                    }
                    // Crown, beacon and antenna.
                    let crownC = (k + count) % 3 == 0 ? CityPalette.gold : (k % 2 == 0 ? CityPalette.neon : CityPalette.beacon)
                    mb.box(cx: sx, cz: cz, y0: baseY + H, y1: baseY + H + 0.018, w: sw * 1.15, d: sd * 1.15, side: crownC, top: crownC, emissive: 1.25)
                    mb.cylinder(cx: sx, cz: cz, y0: baseY + H + 0.018, y1: baseY + H + (0.045 + 0.05 * qv), rBottom: 0.007, rTop: 0.003, segments: 5, side: frame, capTop: true)
                    mb.box(cx: sx, cz: cz, y0: baseY + H + (0.045 + 0.05 * qv), y1: baseY + H + (0.058 + 0.05 * qv), w: 0.022, d: 0.022, side: CityPalette.beacon, top: CityPalette.beacon, emissive: 1.6)
                }
            }
        }
    }

    // MARK: Market

    static func addMarket(_ mb: inout CityMeshBuilder, block: CityBlock, cx: Float, cz: Float, hw: Float, hd: Float, baseY: Float, b: Int, h: Float) {
        if b <= 1 || (b == 2 && block.variant <= 0.45) {
            mb.box(cx: cx, cz: cz, y0: baseY, y1: baseY + 0.008, w: hw * 2 * 0.94, d: hd * 2 * 0.92, side: CityPalette.stoneDark, top: cityShade(CityPalette.stone, 0.84))
            let colsS = 3, rowsS = 2
            let cw = (hw * 2 * 0.78) / Float(colsS), ch = (hd * 2 * 0.70) / Float(rowsS)
            for j in 0..<rowsS {
                for i in 0..<colsS {
                    let k = i + j * colsS
                    let sx = cx + (Float(i) + 0.5 - Float(colsS) * 0.5) * cw
                    let sz = cz + (Float(j) + 0.5 - Float(rowsS) * 0.5) * ch
                    let tintC = CityPalette.awnings[(Int(block.tint * 6.0) + k) % 6]
                    let sw = cw * 0.64, sd = ch * 0.58
                    let stallH = (0.048 + 0.022 * cityHash(block.variant + Float(k), 4.2)) * h
                    mb.box(cx: sx, cz: sz, y0: baseY + 0.008, y1: baseY + 0.008 + stallH * 0.55, w: sw * 0.82, d: sd * 0.82, side: CityPalette.wood)
                    mb.box(cx: sx, cz: sz, y0: baseY + 0.008 + stallH * 0.55, y1: baseY + 0.008 + stallH, w: sw, d: sd, side: tintC, top: CityPalette.canvas)
                    mb.box(cx: sx, cz: sz, y0: baseY + 0.008 + stallH, y1: baseY + 0.008 + stallH + 0.012 * h, w: sw * 1.10, d: sd * 1.10, side: CityPalette.canvas, top: tintC)
                    mb.box(cx: sx - sw * 0.25, cz: sz + sd * 1.0, y0: baseY + 0.008, y1: baseY + 0.040, w: 0.036, d: 0.036, side: cityMix(CityPalette.woodLight, CityPalette.wood, 0.5))
                }
            }
        } else {
            let wallC: SIMD3<Float>
            let roofC: SIMD3<Float>
            if b == 2 { wallC = CityPalette.plasterOchre; roofC = CityPalette.roofRed }
            else if b == 3 { wallC = CityPalette.brick; roofC = CityPalette.roofSlate }
            else if b == 4 { wallC = CityPalette.concreteLight; roofC = CityPalette.glassBlue }
            else { wallC = CityPalette.glassTeal; roofC = CityPalette.glassLight }
            let wallH = (b >= 4 ? 0.095 + 0.04 * block.richness : 0.12 + 0.05 * block.richness) * h
            let hwm = hw * 0.86, hdm = hd * 0.76
            mb.box(cx: cx, cz: cz, y0: baseY, y1: baseY + wallH, w: hwm * 2, d: hdm * 2, side: wallC)
            if b >= 4 {
                mb.gable(cx: cx, cz: cz, baseY: baseY + wallH, w: hwm * 2 + 0.02, d: hdm * 2 + 0.02, h: 0.055 * h, ridgeAlongX: true, roof: roofC, gableColor: CityPalette.concreteLight, emissive: 0.12)
                mb.box(cx: cx, cz: cz + hdm + 0.005, y0: baseY + wallH * 0.25, y1: baseY + wallH * 0.82, w: hwm * 1.7, d: 0.010, side: CityPalette.glassDark)
            } else {
                mb.gable(cx: cx, cz: cz, baseY: baseY + wallH, w: hwm * 2 + 0.02, d: hdm * 2 + 0.02, h: 0.065 * h, ridgeAlongX: true, roof: roofC, gableColor: wallC)
                mb.box(cx: cx, cz: cz + hdm + 0.036, y0: baseY + wallH * 0.62, y1: baseY + wallH * 0.70, w: hwm * 1.8, d: 0.072, side: CityPalette.awnings[Int(block.tint * 6.0) % 6])
            }
        }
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

    static func addPark(_ mb: inout CityMeshBuilder, block: CityBlock, cx: Float, cz: Float, hw: Float, hd: Float, baseY: Float, h: Float) {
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
            let th = (0.030 + 0.035 * cityHash(t + Float(i), v + 1.3)) * h
            let trunkH = th
            mb.cylinder(cx: tx, cz: tz, y0: baseY + 0.010, y1: baseY + 0.010 + trunkH, rBottom: 0.012, rTop: 0.008, segments: 6, side: CityPalette.wood, capTop: false)
            let leafRoll = cityHash(v + Float(i) * 3.3, t + 5.9)
            let leafC = leafRoll < 0.34 ? CityPalette.leafDark : (leafRoll < 0.68 ? CityPalette.leafMid : CityPalette.leafLight)
            if leafRoll > 0.62 {
                // Conifer.
                let coneH = (0.095 + 0.055 * leafRoll) * h
                mb.cylinder(cx: tx, cz: tz, y0: baseY + 0.010 + trunkH * 0.75, y1: baseY + 0.010 + trunkH * 0.75 + coneH, rBottom: 0.050 + 0.024 * leafRoll, rTop: 0.003, segments: 9, side: leafC, capTop: false)
            } else {
                let rad = 0.045 + 0.030 * leafRoll
                let c = SIMD3<Float>(tx, baseY + 0.010 + trunkH + rad * 0.45, tz)
                mb.sphere(cx: c.x, cy: c.y, cz: c.z, rx: rad, ry: rad * 1.05, rz: rad, segments: 8, rings: 5, color: leafC)
            }
        }
        // Benches along the paths.
        for k in 0..<2 {
            let bx = cx + (k == 0 ? -1 : 1) * hw * 0.52
            mb.box(cx: bx, cz: cz + 0.075, y0: baseY + 0.010, y1: baseY + 0.040, w: 0.060, d: 0.022, side: CityPalette.woodLight)
        }
    }

    // MARK: Plazas

    static func addPlaza(_ mb: inout CityMeshBuilder, block: CityBlock, cx: Float, cz: Float, hw: Float, hd: Float, baseY: Float, h: Float) {
        let m = min(hw, hd)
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
            mb.sphere(cx: bx, cy: baseY + 0.050, cz: bz, rx: 0.036, ry: 0.024, rz: 0.036, segments: 6, rings: 4, color: CityPalette.awnings[(Int(block.tint * 6.0) + k) % 6])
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
        // A parked airliner on the apron.
        let parkBase = SIMD3<Float>(apX - 0.01, baseY + 0.020, 0.10)
        cityAddPlane(&mb, base: parkBase, yaw: Float.pi * 0.5, scale: 1.7, roll: 0, livery: CityPalette.roofBlue)
        // Fuel tanks.
        for k in 0..<2 {
            cityAddCylinder(&mb, frame: f, center: SIMD3<Float>(halfW - 0.10, baseY + 0.014 + 0.045, -rLen * 0.36 - Float(k) * 0.10), radius: 0.040, length: 0.08, axis: 1, segments: 10, color: CityPalette.white)
        }
    }

    // MARK: Waterfront (fishing quarter)

    static func addWaterfront(_ mb: inout CityMeshBuilder, layout: CityMapLayout, winfo w: WaterInfo, wb: Int) {
        let river = layout.waterKind == 1
        let modern = wb >= 3
        let h = Float(layout.seed & 0xFFFF) / 65535.0
        let span = w.span
        let shoreW = w.shoreW
        let frozen = (layout.biome == .iceCap || layout.biome == .seaIce)
        let riverW = layout.riverWidth
        let horizontal = (layout.waterSide == 0 || layout.waterSide == 2)
        // Water plane: an open sea to the horizon, or a river strip with a far bank beyond it.
        let waterY: Float = 0.0, waterTopY: Float = 0.0045
        if river {
            let alongLen: Float = 560.0
            let wc = wPoint(w, u: 0, d: shoreW + riverW * 0.5)
            if horizontal {
                mb.box(cx: wc.x, cz: wc.z, y0: waterY, y1: waterTopY, w: alongLen, d: riverW, side: CityPalette.water, top: CityPalette.water, emissive: -1)
            } else {
                mb.box(cx: wc.x, cz: wc.z, y0: waterY, y1: waterTopY, w: riverW, d: alongLen, side: CityPalette.water, top: CityPalette.water, emissive: -1)
            }
        } else {
            let depth: Float = 240.0
            let alongLen: Float = 560.0
            let wc = wPoint(w, u: 0, d: shoreW + depth * 0.5)
            if horizontal {
                mb.box(cx: wc.x, cz: wc.z, y0: waterY, y1: waterTopY, w: alongLen, d: depth, side: CityPalette.water, top: CityPalette.water, emissive: -1)
            } else {
                mb.box(cx: wc.x, cz: wc.z, y0: waterY, y1: waterTopY, w: depth, d: alongLen, side: CityPalette.water, top: CityPalette.water, emissive: -1)
            }
        }
        // Shore strip between the city edge and the water.
        let shoreCenter = wPoint(w, u: 0, d: shoreW * 0.5)
        var shoreC: SIMD3<Float>
        var shoreTop: SIMD3<Float>
        if frozen {
            shoreC = cityRGB(0.76, 0.82, 0.88)
            shoreTop = cityRGB(0.86, 0.90, 0.94)
        } else if modern {
            shoreC = cityRGB(0.52, 0.52, 0.50)
            shoreTop = cityRGB(0.60, 0.60, 0.57)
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
        // Quay wall / wet sand lip at the water's edge.
        let lip = wPoint(w, u: 0, d: shoreW - 0.03)
        let lipC = modern ? CityPalette.stoneDark : cityShade(shoreTop, 0.82)
        if layout.waterSide == 0 || layout.waterSide == 2 {
            mb.box(cx: lip.x, cz: lip.z, y0: 0.0, y1: 0.030, w: shoreLen, d: 0.06, side: lipC, top: lipC)
        } else {
            mb.box(cx: lip.x, cz: lip.z, y0: 0.0, y1: 0.030, w: 0.06, d: shoreLen, side: lipC, top: lipC)
        }
        if modern {
            // Bollards along the quay.
            var u = -span * 0.5 + 0.2
            while u < span * 0.5 - 0.1 {
                let bp = wPoint(w, u: u, d: shoreW - 0.07)
                mb.cylinder(cx: bp.x, cz: bp.z, y0: 0.020, y1: 0.046, rBottom: 0.014, rTop: 0.012, segments: 6, side: CityPalette.asphalt, top: CityPalette.asphalt)
                u += 0.42
            }
        }
        let waterYawV = waterYaw(layout)
        // Piers, fishing huts, nets and harbour warehouses (not on frozen water).
        if !frozen {
        let piers = pierSpecs(layout, winfo: w)
        let pierYaw = waterYaw(layout)
        for (pi, pier) in piers.enumerated() {
            let deckC = modern ? cityRGB(0.56, 0.56, 0.54) : CityPalette.woodLight
            let pierW: Float = modern ? 0.11 : 0.085
            let dStart = shoreW - 0.05
            let dEnd = shoreW + pier.length
            let pc = wPoint(w, u: pier.u, d: (dStart + dEnd) * 0.5)
            let pf = CityPartFrame(origin: SIMD3<Float>(pc.x, 0.0, pc.z), yaw: pierYaw, scale: 1)
            cityAddBox(&mb, frame: pf, center: SIMD3<Float>(0, 0.044, 0), size: SIMD3<Float>(pierW, 0.020, pier.length + 0.05), color: deckC)
            // Plank seams on timber piers.
            if !modern {
                var pz = -pier.length * 0.5 + 0.03
                while pz < pier.length * 0.5 {
                    cityAddBox(&mb, frame: pf, center: SIMD3<Float>(0, 0.0545, pz), size: SIMD3<Float>(pierW * 1.02, 0.002, 0.006), color: CityPalette.wood)
                    pz += 0.055
                }
            }
            // Support posts.
            let fzs: [Float] = [-0.38, 0.0, 0.38]
            for fz in fzs {
                for sx in [Float(-1), Float(1)] {
                    cityAddCylinder(&mb, frame: pf, center: SIMD3<Float>(sx * pierW * 0.40, 0.018, fz * pier.length), radius: modern ? 0.011 : 0.012, length: 0.075, axis: 1, segments: 6, color: modern ? CityPalette.concreteDark : CityPalette.woodDark)
                }
            }
            _ = pi
        }
        // Fishing huts / boathouses along the shore.
        let hutCount = modern ? 3 : 3
        for hi in 0..<hutCount {
            let hu = ((Float(hi) + 0.5) / Float(hutCount) - 0.5) * span * 0.74
            let base = wPoint(w, u: hu + (cityHash(h, Float(hi) + 0.31) - 0.5) * 0.12, d: shoreW * 0.42)
            let hf = CityPartFrame(origin: SIMD3<Float>(base.x, 0.020, base.z), yaw: waterYawV, scale: 1)
            let hv = cityHash(h + Float(hi) * 0.73, 5.1)
            let wallC: SIMD3<Float>
            let roofC: SIMD3<Float>
            if modern {
                wallC = hv > 0.5 ? cityRGB(0.78, 0.78, 0.74) : CityPalette.woodLight
                roofC = hv > 0.5 ? CityPalette.steelDark : CityPalette.roofSlate
            } else {
                wallC = cityMix(CityPalette.woodLight, CityPalette.plasterCream, hv)
                roofC = cityMix(CityPalette.thatch, CityPalette.thatchDark, hv * 0.6)
            }
            let wW: Float = 0.17 + 0.04 * hv
            let wD: Float = 0.15 + 0.03 * hv
            let floorY: Float = modern ? 0.020 : 0.062
            let wallH: Float = (modern ? 0.09 : 0.085 + 0.02 * hv)
            if !modern {
                // Stilts.
                for sx in [Float(-1), Float(1)] {
                    for sz in [Float(-1), Float(1)] {
                        cityAddCylinder(&mb, frame: hf, center: SIMD3<Float>(sx * wW * 0.42, 0.028, sz * wD * 0.42), radius: 0.012, length: 0.056, axis: 1, segments: 6, color: CityPalette.woodDark)
                    }
                }
            }
            cityAddBox(&mb, frame: hf, center: SIMD3<Float>(0, floorY - 0.008, 0), size: SIMD3<Float>(wW * 1.35, 0.016, wD * 1.35), color: modern ? CityPalette.concrete : CityPalette.wood)
            cityAddBox(&mb, frame: hf, center: SIMD3<Float>(0, floorY + wallH * 0.5, 0), size: SIMD3<Float>(wW, wallH, wD), color: wallC)
            cityAddGable(&mb, frame: hf, cx: 0, cz: 0, baseY: floorY + wallH, w: wW + 0.035, d: wD + 0.035, h: 0.060, ridgeAlongX: hv > 0.5, roof: roofC, gableColor: cityShade(wallC, 0.88))
            // Door and small window towards the water (+Z local).
            cityAddBox(&mb, frame: hf, center: SIMD3<Float>(0, floorY + wallH * 0.34, wD * 0.5 + 0.004), size: SIMD3<Float>(wW * 0.30, wallH * 0.62, 0.010), color: CityPalette.woodDark)
            cityAddBox(&mb, frame: hf, center: SIMD3<Float>(-wW * 0.28, floorY + wallH * 0.58, wD * 0.5 + 0.004), size: SIMD3<Float>(wW * 0.20, wallH * 0.22, 0.008), color: CityPalette.glassWarm, emissive: 0.25)
            // Barrels and a crate beside the hut.
            cityAddCylinder(&mb, frame: hf, center: SIMD3<Float>(wW * 0.72, floorY + 0.020, wD * 0.24), radius: 0.022, length: 0.042, axis: 1, segments: 8, color: CityPalette.wood)
            cityAddBox(&mb, frame: hf, center: SIMD3<Float>(-wW * 0.70, floorY + 0.016, wD * 0.26), size: SIMD3<Float>(0.052, 0.042, 0.052), color: CityPalette.woodLight)
        }
        // Drying racks with fishing nets on the shore.
        for ri in 0..<3 {
            let ru = ((Float(ri) + 0.5) / 3.0 - 0.5) * span * 0.60 + (cityHash(h, Float(ri) * 0.9 + 3.3) - 0.5) * 0.25
            let rp = wPoint(w, u: ru, d: shoreW * 0.72)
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
        // Harbour warehouses in the industrial and modern ages.
        if modern {
            for wi in 0..<2 {
                let wu = (wi == 0 ? -1 : 1) * span * 0.24 + (cityHash(h + Float(wi) * 0.5, 2.2) - 0.5) * 0.2
                let wp = wPoint(w, u: wu, d: shoreW * 0.50)
                let wf = CityPartFrame(origin: SIMD3<Float>(wp.x, 0.020, wp.z), yaw: waterYawV, scale: 1)
                let wh: Float = 0.085 + 0.03 * h
                cityAddBox(&mb, frame: wf, center: SIMD3<Float>(0, wh * 0.5 + 0.004, 0), size: SIMD3<Float>(0.46, wh, 0.17), color: wi == 0 ? CityPalette.brick : CityPalette.concrete)
                cityAddGable(&mb, frame: wf, cx: 0, cz: 0, baseY: wh + 0.004, w: 0.48, d: 0.19, h: 0.036, ridgeAlongX: true, roof: CityPalette.steelDark, gableColor: wi == 0 ? CityPalette.brick : CityPalette.concrete)
                cityAddBox(&mb, frame: wf, center: SIMD3<Float>(0, wh * 0.62, 0.088), size: SIMD3<Float>(0.40, wh * 0.22, 0.006), color: CityPalette.glassWarm, emissive: 0.08)
            }
        }
        }
        // Lighthouse on rocky headland for sea coasts (and larger river towns).
        if layout.waterKind == 2 || layout.radius >= 4.4 {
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

    static func addEnvTree(_ mb: inout CityMeshBuilder, x: Float, z: Float, kind: Int, scale sc: Float, variant v: Float, y: Float = 0) {
        let s = sc
        switch kind {
        case kConifer:
            // Evergreen: a stacked, tapering dark conifer.
            let trunkH: Float = 0.075 * s
            mb.cylinder(cx: x, cz: z, y0: y, y1: y + trunkH, rBottom: 0.022 * s, rTop: 0.012 * s, segments: 6, side: cityRGB(0.27, 0.20, 0.13), capTop: false)
            let baseCol = cityMix(cityRGB(0.07, 0.23, 0.14), cityRGB(0.16, 0.33, 0.17), v)
            let tiers: [(Float, Float, Float)] = [(0.0, 0.145, 0.19), (0.080, 0.118, 0.17), (0.155, 0.088, 0.15), (0.225, 0.058, 0.13)]
            for (k, t) in tiers.enumerated() {
                let y0 = y + trunkH * 0.55 + t.0 * s
                let y1 = y0 + t.2 * s
                let c = cityShade(baseCol, 0.90 + 0.07 * Float(k) + (v - 0.5) * 0.22)
                mb.cylinder(cx: x, cz: z, y0: y0, y1: y1, rBottom: t.1 * s, rTop: 0.003, segments: 8, side: c, capTop: false)
            }
        case kBroadleaf:
            // Temperate / tropical broadleaf: trunk with a clustered rounded crown.
            let trunkH: Float = (0.10 + 0.06 * v) * s
            mb.cylinder(cx: x, cz: z, y0: y, y1: y + trunkH, rBottom: 0.026 * s, rTop: 0.016 * s, segments: 6, side: cityRGB(0.30, 0.21, 0.13), capTop: false)
            let leaf = cityMix(cityRGB(0.13, 0.33, 0.14), cityRGB(0.30, 0.50, 0.18), v)
            let r = (0.105 + 0.050 * v) * s
            let cy = y + trunkH + r * 0.55
            mb.sphere(cx: x, cy: cy, cz: z, rx: r, ry: r * 0.92, rz: r, segments: 8, rings: 5, color: leaf)
            mb.sphere(cx: x + r * 0.64, cy: cy - r * 0.22, cz: z + r * 0.18, rx: r * 0.68, ry: r * 0.62, rz: r * 0.68, segments: 7, rings: 4, color: cityShade(leaf, 0.87))
            mb.sphere(cx: x - r * 0.56, cy: cy - r * 0.16, cz: z - r * 0.32, rx: r * 0.64, ry: r * 0.58, rz: r * 0.64, segments: 7, rings: 4, color: cityShade(leaf, 1.10))
        case kPalm:
            // Tropical palm: leaning trunk, crossed drooping fronds, coconut cluster.
            let trunkH: Float = (0.18 + 0.08 * v) * s
            let lean = (v - 0.5) * 0.09 * s
            mb.cylinder(cx: x, cz: z, y0: y, y1: y + trunkH * 0.55, rBottom: 0.024 * s, rTop: 0.018 * s, segments: 6, side: cityRGB(0.42, 0.32, 0.20), capTop: false)
            mb.cylinder(cx: x + lean * 0.45, cz: z, y0: y + trunkH * 0.55, y1: y + trunkH, rBottom: 0.018 * s, rTop: 0.012 * s, segments: 6, side: cityRGB(0.47, 0.36, 0.22), capTop: false)
            let cx = x + lean
            let cy = y + trunkH + 0.006
            let leafC = cityMix(cityRGB(0.11, 0.40, 0.16), cityRGB(0.24, 0.54, 0.20), v)
            let L = 0.18 * s
            mb.sphere(cx: cx, cy: cy - 0.012 * s, cz: z, rx: L, ry: 0.030 * s, rz: L * 0.27, segments: 7, rings: 4, color: leafC)
            mb.sphere(cx: cx, cy: cy - 0.012 * s, cz: z, rx: L * 0.27, ry: 0.030 * s, rz: L, segments: 7, rings: 4, color: cityShade(leafC, 1.08))
            mb.sphere(cx: cx, cy: cy + 0.010 * s, cz: z, rx: 0.034 * s, ry: 0.028 * s, rz: 0.034 * s, color: CityPalette.leafMid)
            mb.sphere(cx: cx + 0.028 * s, cy: cy - 0.022 * s, cz: z + 0.012 * s, rx: 0.026 * s, ry: 0.024 * s, rz: 0.026 * s, color: cityRGB(0.36, 0.26, 0.14))
        case kAcacia:
            // Savanna acacia: slender trunk with a flat umbrella canopy.
            let trunkH: Float = (0.095 + 0.04 * v) * s
            mb.cylinder(cx: x, cz: z, y0: y, y1: y + trunkH, rBottom: 0.022 * s, rTop: 0.014 * s, segments: 6, side: cityRGB(0.33, 0.24, 0.15), capTop: false)
            mb.cylinder(cx: x + 0.04 * s, cz: z, y0: y + trunkH * 0.6, y1: y + trunkH * 0.95, rBottom: 0.011 * s, rTop: 0.008 * s, segments: 5, side: cityRGB(0.33, 0.24, 0.15), capTop: false)
            let leaf = cityMix(cityRGB(0.22, 0.35, 0.14), cityRGB(0.36, 0.45, 0.16), v)
            mb.sphere(cx: x, cy: y + trunkH + 0.034 * s, cz: z, rx: 0.20 * s, ry: 0.058 * s, rz: 0.17 * s, segments: 9, rings: 4, color: leaf)
            mb.sphere(cx: x + 0.10 * s, cy: y + trunkH + 0.008 * s, cz: z + 0.05 * s, rx: 0.11 * s, ry: 0.045 * s, rz: 0.10 * s, segments: 7, rings: 4, color: cityShade(leaf, 0.92))
        case kBush:
            let r = (0.045 + 0.035 * v) * s
            let leaf = cityMix(cityRGB(0.19, 0.30, 0.13), cityRGB(0.32, 0.38, 0.16), v)
            mb.sphere(cx: x, cy: y + r * 0.55, cz: z, rx: r, ry: r * 0.72, rz: r, segments: 7, rings: 4, color: leaf)
            mb.sphere(cx: x + r * 0.6, cy: y + r * 0.42, cz: z - r * 0.2, rx: r * 0.7, ry: r * 0.55, rz: r * 0.7, segments: 6, rings: 4, color: cityShade(leaf, 0.9))
        case kDead:
            let hgt = (0.10 + 0.06 * v) * s
            mb.cylinder(cx: x, cz: z, y0: y, y1: y + hgt, rBottom: 0.022 * s, rTop: 0.008 * s, segments: 5, side: cityRGB(0.30, 0.27, 0.24), capTop: false)
            mb.cylinder(cx: x + 0.03 * s, cz: z, y0: y + hgt * 0.5, y1: y + hgt * 0.85, rBottom: 0.008 * s, rTop: 0.003 * s, segments: 4, side: cityRGB(0.30, 0.27, 0.24), capTop: false)
        default:
            let r = (0.07 + 0.10 * v) * s
            let rockC = cityMix(cityRGB(0.38, 0.37, 0.35), cityRGB(0.52, 0.49, 0.44), v)
            mb.sphere(cx: x, cy: y + r * 0.35, cz: z, rx: r, ry: r * 0.62, rz: r * 0.85, segments: 6, rings: 4, color: rockC)
            mb.sphere(cx: x + r * 0.55, cy: y + r * 0.22, cz: z + r * 0.25, rx: r * 0.55, ry: r * 0.42, rz: r * 0.5, segments: 5, rings: 3, color: cityShade(rockC, 0.88))
        }
    }

    static func addMountain(_ mb: inout CityMeshBuilder, x: Float, z: Float, radius rad: Float, height hgt: Float, variant v: Float, snow: Bool) {
        let rockA = cityMix(cityRGB(0.35, 0.35, 0.34), cityRGB(0.47, 0.42, 0.36), v)
        let rockB = cityShade(rockA, 0.82)
        let rockC = cityShade(rockA, 1.12)
        // Main peak and two shoulder ridges for an irregular skyline.
        mb.cylinder(cx: x, cz: z, y0: 0.0, y1: hgt, rBottom: rad, rTop: 0.01, segments: 9, side: rockA, top: rockB, capTop: false)
        mb.cylinder(cx: x - rad * 0.52, cz: z + rad * 0.28, y0: 0.0, y1: hgt * 0.62, rBottom: rad * 0.68, rTop: 0.01, segments: 7, side: rockB, capTop: false)
        mb.cylinder(cx: x + rad * 0.50, cz: z - rad * 0.24, y0: 0.0, y1: hgt * 0.74, rBottom: rad * 0.60, rTop: 0.01, segments: 7, side: rockC, capTop: false)
        if snow {
            let capH = hgt * 0.30
            mb.cylinder(cx: x, cz: z, y0: hgt - capH, y1: hgt + 0.02, rBottom: rad * 0.31, rTop: 0.01, segments: 9, side: cityRGB(0.89, 0.93, 0.97), top: cityRGB(0.94, 0.96, 1.0), capTop: false)
            mb.cylinder(cx: x + rad * 0.50, cz: z - rad * 0.24, y0: hgt * 0.74 - hgt * 0.07, y1: hgt * 0.74 + 0.01, rBottom: rad * 0.20, rTop: 0.01, segments: 7, side: cityRGB(0.88, 0.92, 0.96), capTop: false)
        }
    }

    static func addEnvironment(_ mb: inout CityMeshBuilder, layout: CityMapLayout, winfo: WaterInfo?, wb: Int) {
        let biome = layout.biome
        let R = layout.radius
        var rng = SplitMix64(seed: layout.seed ^ 0x454E_5649_524F_4E31)   // "ENVIRON1"
        func rnd() -> Float { rng.nextFloat() }
        let minX = layout.minX, maxX = layout.maxX, minZ = layout.minZ, maxZ = layout.maxZ
        let ground = biomeGround(biome)
        let patch = biomePatch(biome)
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
            return false
        }

        // Subtle ground colour patches (dune ripples, grass patches, forest floor, ice drifts...).
        let patchCount = 30
        for _ in 0..<patchCount {
            let x = minX + 0.2 + rnd() * (maxX - minX - 0.4)
            let z = minZ + 0.2 + rnd() * (maxZ - minZ - 0.4)
            if isWaterZone(x, z) || blocked(x, z) || simd_length(SIMD2<Float>(x, z)) < R * 1.03 { continue }
            let mixAmt = 0.35 + 0.55 * rnd()
            let c = cityMix(ground, patch, mixAmt)
            let f = 0.94 + 0.12 * rnd()
            mb.disc(cx: x, cz: z, y: 0.0016, rx: 0.35 + 0.65 * rnd(), rz: 0.28 + 0.50 * rnd(), segments: 12, color: cityShade(c, f))
        }

        // Place one countryside object (kind: 0 conifer, 1 broadleaf, 2 palm, 3 acacia, 4 bush, 5 dead, 6 rock, 7 ice ridge, 8 grass tuft).
        func place(_ kind: Int, _ x: Float, _ z: Float, _ sc: Float, _ v: Float, y: Float = 0) {
            switch kind {
            case 7:
                let r = (0.12 + 0.22 * v) * sc
                let hh = (0.16 + 0.46 * v) * sc
                mb.cylinder(cx: x, cz: z, y0: y, y1: y + hh, rBottom: r, rTop: 0.004, segments: 6, side: cityRGB(0.78, 0.87, 0.95), top: cityRGB(0.92, 0.96, 1.0), capTop: false)
            case 8:
                let r = (0.028 + 0.020 * v) * sc
                let hh = (0.040 + 0.035 * v) * sc
                let c = cityMix(cityRGB(0.24, 0.42, 0.17), cityRGB(0.44, 0.58, 0.24), v)
                mb.cylinder(cx: x, cz: z, y0: y, y1: y + hh, rBottom: r, rTop: 0.004, segments: 5, side: c, capTop: false)
                mb.cylinder(cx: x + r * 0.9, cz: z + r * 0.4, y0: y, y1: y + hh * 0.8, rBottom: r * 0.8, rTop: 0.003, segments: 5, side: cityShade(c, 0.9), capTop: false)
            case 9:
                // Distant forest canopy clump: a low rounded crown seen from afar.
                let r = (0.50 + 0.60 * v) * sc
                let leaf = cityMix(outerLeafA, outerLeafB, v)
                mb.sphere(cx: x, cy: y + r * 0.24, cz: z, rx: r, ry: r * 0.36, rz: r * (0.82 + 0.30 * v), segments: 7, rings: 3, color: leaf)
            case 13:
                // Large soft patch of ground variation (meadow, dune, tundra, forest floor).
                let c = cityMix(ground, patch, 0.30 + 0.50 * v)
                mb.disc(cx: x, cz: z, y: y + 0.006, rx: (0.6 + 1.0 * v) * sc, rz: (0.4 + 0.55 * v) * sc, segments: 10, color: c)
            case 14:
                // Distant ice floe / snow drift.
                let r = (0.45 + 0.65 * v) * sc
                let iceC = cityMix(cityRGB(0.70, 0.82, 0.92), cityRGB(0.90, 0.95, 0.99), v)
                mb.sphere(cx: x, cy: y + r * 0.10, cz: z, rx: r, ry: r * 0.16, rz: r * (0.65 + 0.35 * v), segments: 7, rings: 3, color: iceC)
            case 15:
                // Distant rocky hill / outcrop.
                let r = (0.40 + 0.60 * v) * sc
                let rockC = cityMix(cityRGB(0.36, 0.36, 0.35), cityRGB(0.50, 0.46, 0.40), v)
                mb.sphere(cx: x, cy: y + r * 0.28, cz: z, rx: r, ry: r * 0.62, rz: r * 0.85, segments: 6, rings: 3, color: rockC)
            default:
                addEnvTree(&mb, x: x, z: z, kind: kind, scale: sc, variant: v, y: y)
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
                    if simd_length(SIMD2<Float>(x, z)) < R * 1.09 { continue }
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
                addMountain(&mb, x: x, z: z, radius: rad, height: hgt, variant: rnd(), snow: true)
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
                addMountain(&mb, x: x, z: z, radius: rad, height: hgt, variant: rnd(), snow: true)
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

    static func buildAgents(layout: CityMapLayout, development: Double, foundingEra: Int, population: Double, crime: Double, orderliness: Double, carsAllowed: Bool, time: Float) -> [CitySceneVertex] {
        let wb = bucket(for: Int(floor(development)))
        var mb = CityMeshBuilder(capacity: 44_000)
        let chaos = Float(clampd(1.0 - orderliness, 0.0, 1.0))
        let streets = layout.streets
        guard !streets.isEmpty else { return [] }
        let R = layout.radius

        // Pedestrians.
        let pedBase = min(layout.pedestrians.count, max(6, Int(population / 78.0) + 5))
        let pedCount = carsAllowed ? max(5, Int(Double(pedBase) * 0.62)) : pedBase
        for i in 0..<min(pedCount, layout.pedestrians.count) {
            let sp = layout.pedestrians[i]
            guard sp.streetIndex >= 0, sp.streetIndex < streets.count else { continue }
            let st = streets[sp.streetIndex]
            let dir: Float = sp.dir >= 0 ? 1 : -1
            let pace = 1.0 + chaos * (sp.sway - 0.5) * 0.8
            let frac = sp.phase + dir * (time * sp.speed * pace / max(st.length, 0.01))
            let samp = st.sample(frac)
            let level = st.surfaceLevel(development: development)
            let halfW = st.width * 0.5
            let rw = halfW * 2
            // On old mud paths people walk loosely on the track itself; once the
            // street is paved they keep to the edge/sidewalk, more tidily when
            // disciplined and wandering all over the road when not.
            let steady: Float
            if level == 0 {
                steady = -dir * halfW * 0.30 + (sp.lane - 0.5) * rw * 0.30
            } else {
                steady = -dir * (halfW + 0.026) + (sp.lane - 0.5) * rw * 0.10
            }
            let wanderAmp: Float = chaos * rw * (level == 0 ? 0.22 : (0.55 + 0.55 * sp.sway))
            let wander = wanderAmp * sinf(time * (1.3 + 1.7 * sp.sway) + sp.phase * 41.0)
            let lateral = steady + wander
            let nx = -samp.tangent.y, nz = samp.tangent.x
            let x = samp.pos.x + nx * lateral
            let z = samp.pos.y + nz * lateral
            let yaw = atan2f(samp.tangent.x * dir, samp.tangent.y * dir)
            let gy: Float = abs(lateral) > halfW + 0.008 ? 0.016 : 0.013
            let height = 0.074 * (0.93 + 0.14 * cityHash(sp.tone, 3.1 + sp.phase))
            let speedW = sp.speed * pace
            let walkPhase = time * (2 * Float.pi) * (speedW / max(1.30 * height, 0.001)) + sp.phase * 6.2832
            let look = cityLook(sp.tone, sp.phase * 17.0, bucket: wb)
            cityAddPerson(&mb, base: SIMD3<Float>(x, gy, z), yaw: yaw, height: height, walkPhase: walkPhase, walkAmount: 0.95, look: look)
        }

        // Road traffic: only once the era allows motor cars, and only on paved streets.
        if carsAllowed {
            let carCount = min(layout.cars.count, max(4, Int(population / 330.0) + 3), 26)
            for i in 0..<carCount {
                let sp = layout.cars[i]
                guard sp.streetIndex >= 0, sp.streetIndex < streets.count else { continue }
                let st = streets[sp.streetIndex]
                if st.surfaceLevel(development: development) < 2 { continue }
                let dir: Float = sp.dir >= 0 ? 1 : -1
                let frac = sp.phase + dir * (time * sp.speed * (1.0 + chaos * (sp.sway - 0.5) * 0.5) / max(st.length, 0.01))
                let samp = st.sample(frac)
                let halfW = st.width * 0.5
                let lane = -dir * halfW * 0.44 + (sp.lane - 0.5) * halfW * 0.10 + chaos * halfW * 0.22 * sinf(time * 1.6 + sp.phase * 30)
                let nx = -samp.tangent.y, nz = samp.tangent.x
                let x = samp.pos.x + nx * lane
                let z = samp.pos.y + nz * lane
                let yaw = atan2f(samp.tangent.x * dir, samp.tangent.y * dir)
                let kind = sp.tone < 0.56 ? 0 : (sp.tone < 0.82 ? 1 : 2)
                let body = CityPalette.carTones[Int(sp.tone * 8.0 + sp.phase * 3.0) % CityPalette.carTones.count]
                cityAddCar(&mb, base: SIMD3<Float>(x, 0.013, z), yaw: yaw, kind: kind, body: body)
            }
        }

        // Loiterers gather around markets, squares and the landmark when crime is high.
        let loiterCount = min(layout.loiterers.count, max(0, Int((crime - 0.015) * 95.0)))
        if loiterCount > 0 {
            for i in 0..<loiterCount {
                let sp = layout.loiterers[i]
                let ai = sp.anchor >= 0 && sp.anchor < layout.blocks.count ? sp.anchor : 0
                let blk = layout.blocks[ai]
                let rad = (0.11 + 0.10 * sp.sway) * (0.8 + 0.2 * sp.dir) + (blk.kind == .market ? 0.06 : 0)
                let ang = time * (0.22 + 0.34 * sp.sway) + sp.phase * 19.0
                let lx = cosf(ang) * rad, lz = sinf(ang * 1.31) * rad * 0.85
                let dx = -sinf(ang) * rad, dz = cosf(ang * 1.31) * rad * 0.85 * 1.31
                let off = cityRotY(SIMD3<Float>(lx, 0, lz), blk.yaw)
                let fwd = cityRotY(SIMD3<Float>(dx, 0, dz), blk.yaw)
                let yaw = atan2f(fwd.x, fwd.z)
                let h1 = cityFract(sp.tone * 7.31 + sp.phase * 13.7)
                var look = cityLook(sp.tone, sp.phase * 5.0 + 2.0, bucket: wb)
                let dark = cityRGB(0.16 + 0.12 * h1, 0.15 + 0.10 * h1, 0.17 + 0.10 * h1)
                look.shirt = dark
                look.pants = cityMix(CityPalette.pantsTones[Int(h1 * 6.0) % 6], CityPalette.black, 0.35)
                look.hat = h1 > 0.45 ? dark : nil
                let height = 0.072 * (0.92 + 0.14 * h1)
                let walkPhase = time * 5.4 + sp.phase * 6.2832
                cityAddPerson(&mb, base: SIMD3<Float>(blk.x + off.x, 0.018, blk.z + off.z), yaw: yaw, height: height, walkPhase: walkPhase, walkAmount: 0.32, look: look)
            }
        }

        // Fishing harbour: moored and drifting boats (when the city has open water).
        let frozenWater = (layout.biome == .iceCap || layout.biome == .seaIce)
        if let w = waterInfo(layout, bucket: wb), !frozenWater {
            let modern = wb >= 3
            let piers = pierSpecs(layout, winfo: w)
            let fy = atan2f(w.outward.x, w.outward.z)
            let h0 = Float(layout.seed & 0xFFFF) / 65535.0
            for (pi, pier) in piers.enumerated() {
                for slot in 0..<2 {
                    let pv = cityHash(h0 + Float(pi) * 0.61, Float(slot) * 2.3 + 1.1)
                    let u = pier.u + (slot == 0 ? -0.085 : 0.085) * (1.0 + 0.3 * pv)
                    let d = w.shoreW + pier.length * (slot == 0 ? 0.56 : 0.90)
                    let bob = sinf(time * 1.5 + pv * 6.28 + Float(pi)) * 0.004
                    let pt = wPoint(w, u: u, d: d, y: 0.003 + bob)
                    let yaw = fy + (pv - 0.5) * 0.16
                    let accent = CityPalette.awnings[(pi + slot) % CityPalette.awnings.count]
                    let hull: SIMD3<Float> = modern ? (slot == 0 ? cityRGB(0.86, 0.87, 0.86) : cityRGB(0.22, 0.40, 0.62)) : CityPalette.wood
                    let sz: Float = modern ? 1.55 + 0.4 * pv : 1.15 + 0.25 * pv
                    cityAddBoat(&mb, base: pt, yaw: yaw, size: sz, modern: modern, hull: hull, accent: accent)
                }
            }
            for di in 0..<3 {
                let dv = cityHash(h0 + Float(di) * 0.47, 9.1)
                let dir: Float = dv > 0.5 ? 1 : -1
                var frac = dv + time * 0.0045 * dir
                frac = frac - floorf(frac)
                let u = (frac - 0.5) * (w.span * 0.62)
                let d = w.shoreW + 1.15 + 0.85 * cityHash(h0 + Float(di) * 0.83, 4.7)
                let bob = sinf(time * 1.3 + dv * 6.28) * 0.005
                let dpt = wPoint(w, u: u, d: d, y: 0.003 + bob)
                let fwd = w.along * dir
                let yaw = atan2f(fwd.x, fwd.z)
                let accent = CityPalette.awnings[(di + 2) % CityPalette.awnings.count]
                let hull: SIMD3<Float> = modern ? cityRGB(0.22, 0.40, 0.62) : CityPalette.wood
                let sz: Float = modern ? 1.7 : 1.25
                cityAddBoat(&mb, base: dpt, yaw: yaw, size: sz, modern: modern, hull: hull, accent: accent)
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
                cityAddTrain(&mb, base: SIMD3<Float>(sbBlock.x + local.x, 0.036, sbBlock.z + local.z), yaw: yaw, modern: modern, livery: livery)
            }
        }

        // Airport: an airliner circling the city once the age of flight has arrived.
        if let first = layout.airportBlocks.first, first < layout.blocks.count {
            var ready = true
            for idx in layout.airportBlocks where idx < layout.blocks.count {
                if CityMapLayout.styleEra(for: layout.blocks[idx], development: development, foundingEra: layout.foundingEra) < 10 { ready = false; break }
            }
            if ready {
                let circleR = R * 1.02 + 1.3
                let ang = time * 0.26 + 0.6
                let px = cosf(ang) * circleR
                let pz = sinf(ang) * circleR
                let py: Float = 0.46 + 0.03 * sinf(time * 0.55)
                let fx = -sinf(ang), fz = cosf(ang)
                let yaw = atan2f(fx, fz)
                let liveries: [SIMD3<Float>] = [CityPalette.roofRed, CityPalette.roofBlue, CityPalette.copperGreen, CityPalette.gold]
                let livery = liveries[Int(cityFract(Float(layout.seed % 991) / 991.0) * 4.0) % 4]
                cityAddPlane(&mb, base: SIMD3<Float>(px, py, pz), yaw: yaw, scale: 2.2, roll: 0.0, livery: livery)
            }
        }

        return mb.vertices
    }
}
