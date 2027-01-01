import Foundation

/// Metal shader source, compiled at launch. Keeping the source embedded makes
/// the command-line build and the packaged .app bundle behave identically.
enum ShaderSource {
    static let metal = """
#include <metal_stdlib>
using namespace metal;

struct FrameUniforms {
    float4x4 viewProj;
    float4 camPos;
    float4 camRight;
    float4 camUp;
    float4 camForward;
    float4 sunDir;
    float4 selection;       // xyz = unit direction, w = selected
    float4 params;          // x = time, y = overlay mode, z = aspect, w = tanHalfFov
    float4 params2;         // x = camera distance, y = planet radius (NDC), z = overlay strength, w = zoom scale (distance / default 4.05)
    float4 params3;         // x = mean temp C, y = forcing W/m2
    float4 storm0;          // lon deg, lat deg, radius deg, intensity
    float4 storm1;
    float4 storm2;
    float4 storm3;
    float4 planetCenterNDC; // xy = centre, z = radius, w = 1
    float4 lapse;           // x = days run together (0..1), y = cyclone clock, z = lightning clock, w = solar declination
};

// Where the light comes from for a point of the globe. When days pass faster than the eye can follow, this is the
// light of a whole day: from the sun's side of the sky at noon, as strong as the average from midnight to midnight.
float3 lightOn(float3 n, constant FrameUniforms& U) {
    float3 sun = normalize(U.sunDir.xyz);
    if (U.lapse.x <= 0.0) return sun;
    float sl = clamp(n.y, -0.999, 0.999), cl = sqrt(1.0 - sl * sl), sd = sin(U.lapse.w), cd = cos(U.lapse.w), k = -sl * sd / (cl * cd);
    float h = acos(clamp(k, -1.0, 1.0)), day = (h * sl * sd + cl * cd * sin(h)) * 0.3183099;
    float level = k >= 1.0 ? max(sl * sd + cl * cd, -0.35) : day * 1.35;
    float3 north = float3(-sl * n.x / cl, cl, -sl * n.z / cl);
    return mix(sun, n * level + north * clamp((U.lapse.w - asin(sl)) * 3.0, -1.0, 1.0) * 0.55, U.lapse.x);
}

struct PlanetOut {
    float4 pos [[position]];
    float3 worldPos;
    float3 normal;
};

// ---------------------------------------------------------------------------
// Utility noise
// ---------------------------------------------------------------------------

float hash11(float p) {
    p = fract(p * 0.1031);
    p *= p + 33.33;
    p *= p + p;
    return fract(p);
}

float hash21(float2 p) {
    float3 p3 = fract(float3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

float hash31(float3 p3) {
    p3 = fract(p3 * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

float noise2(float2 p) {
    float2 i = floor(p);
    float2 f = fract(p);
    float2 u = f * f * (3.0 - 2.0 * f);
    float a = hash21(i);
    float b = hash21(i + float2(1.0, 0.0));
    float c = hash21(i + float2(0.0, 1.0));
    float d = hash21(i + float2(1.0, 1.0));
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float noise3(float3 p) {
    float3 i = floor(p);
    float3 f = fract(p);
    float3 u = f * f * (3.0 - 2.0 * f);
    float n000 = hash31(i);
    float n100 = hash31(i + float3(1.0, 0.0, 0.0));
    float n010 = hash31(i + float3(0.0, 1.0, 0.0));
    float n110 = hash31(i + float3(1.0, 1.0, 0.0));
    float n001 = hash31(i + float3(0.0, 0.0, 1.0));
    float n101 = hash31(i + float3(1.0, 0.0, 1.0));
    float n011 = hash31(i + float3(0.0, 1.0, 1.0));
    float n111 = hash31(i + float3(1.0, 1.0, 1.0));
    float x00 = mix(n000, n100, u.x);
    float x10 = mix(n010, n110, u.x);
    float x01 = mix(n001, n101, u.x);
    float x11 = mix(n011, n111, u.x);
    return mix(mix(x00, x10, u.y), mix(x01, x11, u.y), u.z);
}

// Returns roughly 0..1
float fbm2(float2 p) {
    float v = 0.0;
    float a = 0.5;
    float2 q = p;
    for (int i = 0; i < 4; i++) {
        v += a * noise2(q);
        q = q * 2.03 + float2(13.7, 7.1);
        a *= 0.5;
    }
    return v / 0.9375;
}

// Returns roughly 0..1
float fbm3(float3 p, int octaves) {
    float v = 0.0;
    float a = 0.5;
    float norm = 0.0;
    float3 q = p;
    for (int i = 0; i < 5; i++) {
        if (i >= octaves) break;
        v += a * noise3(q);
        norm += a;
        q = q * 2.03 + float3(11.3, 5.9, 17.1);
        a *= 0.5;
    }
    return v / norm;
}

float3 aces(float3 x) {
    x *= 1.10;
    return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), 0.0, 1.0);
}

// Hardware-filtered lookup into the precomputed 128³ value-noise lattice
// (see SpaceResources.makeNoiseLattice). floor() gives the lattice cell, the same
// cubic warp is applied to the fractional part, and the GPU's trilinear filter
// interpolates the eight corners — reproducing noise3(p) with one texture fetch
// instead of eight hash31 evaluations.
constexpr sampler latticeSampler(coord::normalized, filter::linear, mip_filter::none, address::repeat);

float noise3T(float3 p, texture3d<float> lat) {
    float3 i = floor(p);
    float3 f = fract(p);
    float3 u = f * f * (3.0 - 2.0 * f);
    return lat.sample(latticeSampler, (i + u + 0.5) * (1.0 / 128.0)).r;
}

float fbm3T(float3 p, int octaves, texture3d<float> lat) {
    float v = 0.0;
    float a = 0.5;
    float norm = 0.0;
    float3 q = p;
    for (int i = 0; i < 5; i++) {
        if (i >= octaves) break;
        v += a * noise3T(q, lat);
        norm += a;
        q = q * 2.03 + float3(11.3, 5.9, 17.1);
        a *= 0.5;
    }
    return v / norm;
}

float2 sphereUV(float3 n) {
    float lat = asin(clamp(n.y, -1.0, 1.0));
    float lon = atan2(n.x, n.z);
    return float2(lon * 0.15915494 + 0.5, 0.5 - lat * 0.31830989);
}

float3 thermalColor(float tC) {
    // Temperature scale: blue at -15 C and below, red at +35 C and above.
    float x = clamp((tC + 15.0) / 50.0, 0.0, 1.0) * 7.0;
    int i = min(int(floor(x)), 6);
    float f = x - float(i);
    float3 cols[8] = {
        float3(0.04, 0.14, 0.78),
        float3(0.05, 0.42, 0.96),
        float3(0.10, 0.72, 0.95),
        float3(0.22, 0.86, 0.52),
        float3(0.96, 0.90, 0.26),
        float3(1.00, 0.54, 0.12),
        float3(0.95, 0.18, 0.12),
        float3(0.86, 0.04, 0.08)
    };
    return mix(cols[i], cols[i + 1], f);
}

// ---------------------------------------------------------------------------
// Space background
// ---------------------------------------------------------------------------

struct BgOut {
    float4 pos [[position]];
    float2 ndc;
};

vertex BgOut backgroundVertex(uint vid [[vertex_id]]) {
    float2 pos = float2(vid == 1 ? 3.0 : -1.0, vid == 2 ? 3.0 : -1.0);
    BgOut o;
    o.pos = float4(pos, 0.999, 1.0);
    o.ndc = pos;
    return o;
}

// One-off bake of the static deep-space backdrop (base gradient, galactic band,
// nebula and dust) into an equirectangular texture. The per-frame background
// pass samples this texture instead of re-evaluating twelve 3-D fbm octaves
// for every screen pixel; the result is the same image at a fraction of the cost.
fragment float4 spaceBakeFragment(BgOut in [[stage_in]]) {
    float2 ndc = in.ndc;
    float u = ndc.x * 0.5 + 0.5;
    float v = 0.5 - ndc.y * 0.5;
    float lon = (u - 0.5) * 6.28318530718;
    float lat = (0.5 - v) * 3.14159265359;
    float cl = cos(lat);
    float3 dir = normalize(float3(cl * sin(lon), sin(lat), cl * cos(lon)));

    // Deep space base.
    float3 col = mix(float3(0.0025, 0.0045, 0.011), float3(0.008, 0.015, 0.036), smoothstep(-0.7, 0.9, dir.y * 0.7 + dir.x * 0.3));

    // Faint galactic band and coloured nebula clouds.
    float3 mwAxis = normalize(float3(0.42, 0.76, -0.49));
    float band = exp(-pow(dot(dir, mwAxis) / 0.24, 2.0));
    float bandWide = exp(-pow(dot(dir, mwAxis) / 0.50, 2.0));
    float nebA = fbm3(dir * 2.3 + float3(4.1, 1.3, 7.7), 5);
    float nebB = fbm3(dir * 5.4 + float3(9.0, 3.0, 1.0), 4);
    float dust = fbm3(dir * 9.0 + float3(1.0, 8.0, 4.0), 3);
    float cloudA = smoothstep(0.36, 0.78, nebA);
    col += mix(float3(0.012, 0.028, 0.075), float3(0.060, 0.026, 0.100), smoothstep(0.3, 0.7, nebB)) * cloudA * (0.28 + 0.95 * bandWide);
    col += float3(0.10, 0.13, 0.22) * band * pow(smoothstep(0.35, 0.85, nebA), 2.0) * 0.32;
    col *= 1.0 - 0.38 * band * smoothstep(0.45, 0.75, dust);
    return float4(col, 1.0);
}

// One-off bake of the star-field cell table (RGBA8, 1024×512): R = cell random,
// G/B = star centre inside the cell, A = brightness. Evaluating the shader's own
// hash21 here keeps the star positions and sizes bit-for-bit identical to the
// procedural version while letting the per-frame pass use one cell lookup.
fragment float4 starTableBakeFragment(BgOut in [[stage_in]]) {
    float2 uv = in.ndc * 0.5 + 0.5;
    float2 cell = floor(float2(uv.x * 1024.0, (1.0 - uv.y) * 512.0));
    float rnd = hash21(cell);
    float cx = hash21(cell + 1.7);
    float cy = hash21(cell + 5.3);
    float mag = pow(hash21(cell + 9.1), 2.6);
    return float4(rnd, cx, cy, mag);
}

fragment float4 backgroundFragment(BgOut in [[stage_in]],
                                   constant FrameUniforms& U [[buffer(0)]],
                                   texture2d<float> spaceTex [[texture(0)]],
                                   texture2d<float> starTable [[texture(1)]]) {
    constexpr sampler spaceSampler(coord::normalized, filter::linear, mip_filter::none, address::repeat);
    constexpr sampler cellSampler(coord::normalized, filter::nearest, mip_filter::none, address::repeat);
    float2 ndc = in.ndc;
    float aspect = U.params.z;
    float tanHalf = U.params.w;
    float t = U.params.x;
    float3 dir = normalize(U.camForward.xyz + ndc.x * aspect * tanHalf * U.camRight.xyz + ndc.y * tanHalf * U.camUp.xyz);

    // Deep space base, nebula, galactic band and dust come from the baked backdrop.
    float u = atan2(dir.x, dir.z) * 0.15915494 + 0.5;
    float v = 0.5 - asin(clamp(dir.y, -1.0, 1.0)) * 0.31830989;
    float3 col = spaceTex.sample(spaceSampler, float2(u, v)).rgb;

    // Star field in three magnitude layers. Each star cell's random values
    // (cell random, centre, brightness) come from the precomputed star table;
    // empty cells are skipped before any further work, since most of the sky is
    // empty space. The few visible stars still hash their own colour.
    float vStar = 1.0 - v;
    float3 starCol = float3(0.0);
    float2 starTableScale = float2(1.0 / 1024.0, 1.0 / 512.0);
    for (int layer = 0; layer < 3; layer++) {
        float density = float(130 + layer * 150);
        float2 suv = float2(u * density * 2.0 + float(layer) * 13.7, vStar * density + float(layer) * 7.3);
        float2 cell = floor(suv);
        float4 sr = starTable.sample(cellSampler, (cell + float(layer) * 37.0 + 0.5) * starTableScale);
        float rnd = sr.r;
        float has = step(0.74 - float(layer) * 0.035, rnd);
        if (has < 0.5) continue;
        float2 f = fract(suv);
        float2 center = float2(0.28) + 0.44 * sr.gb;
        float dist = length(f - center);
        float mag = sr.a;
        float radius = mix(0.035, 0.105, mag);
        float star = smoothstep(radius, 0.0, dist);
        float twinkle = 0.78 + 0.22 * sin(t * (1.2 + rnd * 3.2) + rnd * 41.0);
        float3 sc = mix(float3(0.68, 0.80, 1.0), float3(1.0, 0.83, 0.64), hash21(cell + 3.3));
        sc = mix(sc, float3(0.55, 0.95, 1.0), step(0.90, hash21(cell + 12.7)) * 0.6);
        starCol += sc * star * (0.35 + 1.55 * mag) * twinkle * (1.0 - 0.22 * float(layer));
    }
    // Bright rare stars with tiny soft halos.
    {
        float density = 42.0;
        float2 suv = float2(u * density * 2.0 + 3.1, vStar * density + 9.4);
        float2 cell = floor(suv);
        float rnd = hash21(cell + 23.1);
        if (rnd >= 0.88) {
            float2 f = fract(suv);
            float2 center = float2(0.3) + 0.4 * float2(hash21(cell + 2.7), hash21(cell + 6.3));
            float dist = length(f - center);
            float core = smoothstep(0.055, 0.0, dist);
            float halo = exp(-dist * 26.0) * 0.35;
            float tw = 0.75 + 0.25 * sin(t * (2.0 + rnd * 2.0) + rnd * 17.0);
            starCol += mix(float3(0.75, 0.86, 1.0), float3(1.0, 0.86, 0.70), hash21(cell + 4.9)) * (core + halo) * 1.6 * tw;
        }
    }
    col += starCol * 0.95;

    // Sun glare when the sun lies in front of the camera.
    float3 sunW = normalize(U.sunDir.xyz);
    float4 sp = U.viewProj * float4(sunW * 200.0, 1.0);
    if (sp.w > 0.0) {
        float2 sunNDC = sp.xy / sp.w;
        float sd = length((ndc - sunNDC) * float2(aspect, 1.0));
        float sunVis = smoothstep(-0.25, 0.25, dot(U.camForward.xyz, sunW)) * (1.0 - U.lapse.x);
        col += float3(1.0, 0.70, 0.42) * (exp(-sd * 3.2) * 0.09 + exp(-sd * 9.0) * 0.18 + exp(-sd * 48.0) * 0.85) * sunVis * sunVis;
        col += float3(1.0, 0.94, 0.84) * exp(-sd * 240.0) * 7.0 * sunVis;
    }

    // Atmospheric halo hugging the planet limb.
    float2 pc = U.planetCenterNDC.xy;
    float R = U.planetCenterNDC.z;
    // Work in aspect-corrected screen space (uniform in y-NDC units) so the
    // atmosphere forms a true circle around the planet.
    float2 delta = (ndc - pc) * float2(aspect, 1.0);
    float d = length(delta);
    float outside = max(d - R * 0.994, 0.0);
    float glowTight = exp(-outside / 0.014);
    float glowWide = exp(-outside / 0.060);
    float2 ln = d > 0.0001 ? delta / d : float2(0.0);
    float3 limbN = normalize(ln.x * U.camRight.xyz + ln.y * U.camUp.xyz);
    float sunA = dot(limbN, sunW);
    float dayF = mix(smoothstep(-0.32, 0.55, sunA), 0.62, U.lapse.x);
    float term = exp(-pow((sunA - 0.02) / 0.16, 2.0)) * (1.0 - U.lapse.x);
    float3 haloCol = mix(float3(0.14, 0.34, 0.92), float3(1.0, 0.50, 0.24), clamp(term * 0.60, 0.0, 1.0));
    float hInt = (0.08 + 0.92 * dayF) * (glowTight * 0.46 + glowWide * 0.115) + term * glowWide * 0.085;
    col += haloCol * hInt * 0.85 * U.params3.x;

    // Gentle vignette.
    float vig = 1.0 - 0.26 * dot(ndc * 0.72, ndc * 0.72);
    col *= vig;
    return float4(aces(col), 1.0);
}

// ---------------------------------------------------------------------------
// Sphere passes
// ---------------------------------------------------------------------------

vertex PlanetOut planetVertex(const device float3* normals [[buffer(0)]],
                              constant float4& shell [[buffer(1)]],
                              constant FrameUniforms& U [[buffer(2)]],
                              uint vid [[vertex_id]]) {
    float3 n = normals[vid];
    PlanetOut o;
    o.normal = n;
    o.worldPos = n * shell.x;
    o.pos = U.viewProj * float4(o.worldPos, 1.0);
    return o;
}

// Sunlit ground as a camera in orbit would show it: soft highlights and the
// display's brightness curve, so dark forest stays green instead of going black.
float3 daylightFilm(float3 x) {
    x = 1.0 - exp(-max(x, 0.0) * 1.25);
    x = pow(x, float3(1.0 / 2.2));
    return mix(x, x * x * (3.0 - 2.0 * x), 0.30);
}

// True colours of the land by biome, seen from orbit: two tones each, mixed in patches.
constant float3 coverA[11] = {
    float3(0.0452, 0.0802, 0.0319),   // sea, unused
    float3(0.7529, 0.8070, 0.8550),   // sea ice
    float3(0.7758, 0.8228, 0.8714),   // ice cap
    float3(0.1620, 0.1683, 0.0887),   // tundra: moss and lichen, bare stony ground
    float3(0.0144, 0.0423, 0.0232),   // boreal forest: blue-green conifers
    float3(0.0194, 0.0648, 0.0144),   // temperate forest: deep green broadleaf
    float3(0.2232, 0.3325, 0.0976),   // grassland: light green
    float3(0.3419, 0.3231, 0.0887),   // savanna: yellow-green grass and scattered trees
    float3(0.7305, 0.5520, 0.3140),   // desert: sand, red earth, pale dunes
    float3(0.0052, 0.0369, 0.0080),   // rainforest: the darkest green
    float3(0.1620, 0.1441, 0.1022),   // alpine: scree and thin turf
};
constant float3 coverB[11] = {
    float3(0.0452, 0.0802, 0.0319),
    float3(0.8308, 0.8714, 0.9047),
    float3(0.8714, 0.9047, 0.9301),
    float3(0.2542, 0.2232, 0.1384),
    float3(0.0296, 0.0723, 0.0343),
    float3(0.0452, 0.1119, 0.0252),
    float3(0.3231, 0.4233, 0.1500),
    float3(0.4793, 0.4233, 0.1384),
    float3(0.6038, 0.3813, 0.1946),
    float3(0.0144, 0.0685, 0.0130),
    float3(0.2462, 0.2159, 0.1559),
};

fragment float4 globeFragment(PlanetOut in [[stage_in]],
                              constant FrameUniforms& U [[buffer(0)]],
                              texture2d<float> surfaceTex [[texture(0)]],
                              texture2d<float> heightTex [[texture(1)]],
                              texture2d<float> weatherTex [[texture(2)]],
                              texture2d<float> fieldsTex [[texture(3)]],
                              texture2d<float> politicalTex [[texture(4)]],
                              texture3d<float> noiseLattice [[texture(5)]],
                              texture2d<float> ecologyTex [[texture(6)]],
                              texture2d<uint> coverTex [[texture(7)]],
                              texture2d<float> groundTex [[texture(8)]],
                              texture2d<float> snowTex [[texture(9)]],
                              texture2d<float> riverTex [[texture(10)]],
                              texture2d<float> meltTex [[texture(11)]]) {
    constexpr sampler texSampler(coord::normalized, filter::linear, mip_filter::none, address::repeat);
    float3 n = normalize(in.normal);
    float3 V = normalize(U.camPos.xyz - in.worldPos);
    float3 sunW = lightOn(n, U);
    float lat = asin(clamp(n.y, -1.0, 1.0));
    float lon = atan2(n.x, n.z);
    float cosLat = max(cos(lat), 0.08);
    float2 uv = float2(lon * 0.15915494 + 0.5, 0.5 - lat * 0.31830989);

    // Tangent frame.
    float3 east = normalize(float3(cos(lon), 0.0, -sin(lon)));
    float3 north = normalize(float3(-sin(lat) * sin(lon), cos(lat), -sin(lat) * cos(lon)));

    float zoomScale = clamp(U.params2.w, 0.20, 3.0);
    float closeUp = clamp((1.0 - zoomScale) / 0.66, 0.0, 1.0);

    // Close up, the texture lookup is gently warped by 3D noise so coastlines,
    // rivers and biome edges gain organic sub-texel shape instead of texel steps.
    float2 surfUV = uv;
    if (closeUp > 0.01) {
        float wN = noise3T(n * 150.0 + float3(7.1, 2.3, 5.7), noiseLattice) - 0.5;
        float wE = noise3T(n * 150.0 + float3(1.9, 8.7, 3.3), noiseLattice) - 0.5;
        surfUV = uv + float2(wE, wN) * (0.00055 * closeUp);
    }

    // Albedo + ocean mask.
    float4 surf = surfaceTex.sample(texSampler, surfUV);
    float water = surf.a;
    float land = 1.0 - smoothstep(0.08, 0.35, water);
    float3 albedo = surf.rgb;

    // Fine procedural grain so the surface stays crisp at any zoom level. When
    // the camera zooms in to town scale, patchy vegetation/soil variation, finer
    // octaves and a close-up relief bump keep forests, fields, dunes and coasts
    // detailed.
    // Ocean pixels only take the cheap one-octave macro grain; land pixels take a
    // two-octave micro layer and the macro layer (keeps the globe pass light).
    float micro = 0.0;
    float macro = 0.0;
    if (land > 0.001) {
        micro = fbm3T(n * 96.0 + float3(2.3, 5.1, 9.7), 2, noiseLattice) - 0.5;
        macro = fbm3T(n * 27.0 + float3(8.1, 1.9, 4.3), 1, noiseLattice) - 0.5;
    } else {
        macro = noise3T(n * 27.0 + float3(8.1, 1.9, 4.3), noiseLattice) - 0.5;
    }
    float patch = 0.0;
    float micro2 = 0.0;
    float micro3 = 0.0;
    if (closeUp > 0.01) {
        patch = fbm3T(n * 58.0 + float3(3.3, 7.7, 2.1), 3, noiseLattice) - 0.5;
        micro2 = fbm3T(n * 210.0 + float3(4.7, 1.3, 8.9), 2, noiseLattice) - 0.5;
        micro3 = noise3T(n * 470.0 + float3(9.1, 3.7, 2.3), noiseLattice) - 0.5;
    }
    // The land wears the colours of its living biomes. The 256x128 biome map is
    // read through a noise warp, so borders wander and interlock like real
    // vegetation, and they move when the climate turns forest to steppe or sand.
    float woods = 0.0;
    if (land > 0.001) {
        float4 eco = ecologyTex.sample(texSampler, uv);
        float2 ground = groundTex.sample(texSampler, surfUV).rg;
        float2 grid = float2(coverTex.get_width(), coverTex.get_height());
        float3 wq = n * 34.0;
        float2 wob = float2(fbm3T(wq + float3(5.2, 1.3, 8.4), 4, noiseLattice), fbm3T(wq + float3(2.8, 9.1, 3.7), 4, noiseLattice)) - 0.5;
        wob.x /= cosLat;
        float2 gp = uv * grid - 0.5 + wob * 3.2;
        float2 g0 = floor(gp), gf = smoothstep(0.12, 0.88, gp - g0);
        float tone = clamp(0.5 + macro * 1.5 + micro * 1.1, 0.0, 1.0);
        float damp = clamp(eco.g + macro * 0.25, 0.0, 1.0);
        float3 cover = float3(0.0);
        for (int k = 0; k < 4; k++) {
            int2 o = int2(k & 1, k >> 1);
            int cx = (int(g0.x) + o.x + int(grid.x) * 2) % int(grid.x), cy = clamp(int(g0.y) + o.y, 0, int(grid.y) - 1);
            uint id = min(coverTex.read(uint2(cx, cy)).r, 10u);
            float3 c = mix(coverA[id], coverB[id], tone);
            // Rain shows inside a biome too: damp grass is greener, dry grass is straw.
            if (id == 6u) c = mix(c * float3(1.12, 1.00, 0.96), c * float3(0.84, 0.98, 0.84), smoothstep(0.28, 0.60, damp));
            else if (id == 7u) {
                c = mix(c * float3(1.08, 0.99, 0.94), c * float3(0.84, 0.97, 0.86), smoothstep(0.32, 0.60, damp));
                c = mix(c, float3(0.055, 0.085, 0.026), 0.55 * smoothstep(0.06, 0.24, micro));      // groves of trees
            }
            float share = (o.x == 1 ? gf.x : 1.0 - gf.x) * (o.y == 1 ? gf.y : 1.0 - gf.y);
            cover += c * share;
            if (id == 4u || id == 5u) woods += share;
        }
        albedo = mix(albedo, mix(cover * (ground.g * 2.0), surf.rgb, ground.r), land);
    }
    albedo *= 1.0 + land * (0.26 * micro + 0.20 * macro + closeUp * (0.30 * patch + 0.18 * micro2 + 0.12 * micro3))
              + (1.0 - land) * (0.16 * macro + closeUp * (0.16 * micro2 + 0.07 * micro3));
    // Close-up hue variation: lush green growth on damp patches, drier ground on others.
    float lush = clamp(patch * 1.8 + 0.45, 0.0, 1.0) * land * closeUp;
    albedo = mix(albedo, albedo * float3(0.84, 1.06, 0.82), 0.38 * lush);
    albedo = mix(albedo, albedo * float3(1.08, 0.98, 0.84), 0.22 * land * closeUp * (1.0 - lush));
    // A touch of vibrance so the sea and its reefs read clearly from orbit.
    float albLuma = dot(albedo, float3(0.2126, 0.7152, 0.0722));
    albedo = max(mix(float3(albLuma), albedo, 1.16) * 1.06, 0.0) + (1.0 - land) * float3(0.003, 0.012, 0.036);

    // Snow lies as deep as it has fallen and not yet thawed, by height: valleys clear first, peaks last. It goes in
    // patches, and forest stands dark above it. The thaw then comes down the rivers, which spread over their banks.
    if (land > 0.001) {
        float2 drift = float2(macro / cosLat, micro) * 0.006;
        float4 s4 = snowTex.sample(texSampler, uv + drift);
        float up = clamp(heightTex.sample(texSampler, surfUV).r, 0.0, 1.0) * 3.0;
        float root = up < 1.0 ? mix(s4.x, s4.y, up) : up < 2.0 ? mix(s4.y, s4.z, up - 1.0) : mix(s4.z, s4.w, up - 2.0);
        float deep = root * root * 400.0 * clamp(1.0 + macro * 2.2 + micro * 1.8 + patch * 1.2, 0.15, 2.2);
        float thaw = meltTex.sample(texSampler, uv).r, bank = riverTex.sample(texSampler, surfUV).r;
        float channel = smoothstep(0.62, 0.85, bank);
        float white = smoothstep(2.0, 34.0, deep) * (1.0 - 0.45 * woods * (0.75 + micro)) * (1.0 - 0.40 * channel);
        albedo = mix(albedo, float3(0.80, 0.85, 0.90) * (1.0 + 0.16 * micro + 0.10 * macro), white * land);
        float edge = 0.86 - 0.66 * thaw, wet = smoothstep(edge - 0.10, edge + 0.08, bank + (macro + micro) * 0.10) * smoothstep(0.04, 0.22, thaw);
        albedo = mix(albedo, mix(float3(0.022, 0.110, 0.180), float3(0.045, 0.205, 0.330), thaw), wet * land * 0.92);
    }

    // Bump mapping from the high resolution height field. Open water has no
    // relief, so the four height taps are skipped for ocean pixels.
    float3 nb = n;
    if (land > 0.0001) {
        float2 texel = 1.0 / float2(heightTex.get_width(), heightTex.get_height());
        float hE = heightTex.sample(texSampler, surfUV + float2(texel.x, 0.0)).r;
        float hW = heightTex.sample(texSampler, surfUV - float2(texel.x, 0.0)).r;
        float hN = heightTex.sample(texSampler, surfUV + float2(0.0, -texel.y)).r;
        float hS = heightTex.sample(texSampler, surfUV + float2(0.0, texel.y)).r;
        float dU = (hE - hW) * 20.0;
        float dV = (hN - hS) * 20.0;
        nb = normalize(n - (east * (dU / cosLat) + north * dV) * (0.46 * land));
        if (closeUp > 0.01) {
            // Sub-texel relief at town scale: slope of a fine 3D noise along the
            // tangent plane adds crags, dunes and rolling ground to the shading.
            float3 qb = n * 210.0 + float3(4.7, 1.3, 8.9);
            float eps = 0.0032;
            float h0 = fbm3T(qb, 2, noiseLattice);
            float hE2 = fbm3T((n + east * eps) * 210.0 + float3(4.7, 1.3, 8.9), 2, noiseLattice);
            float hN2 = fbm3T((n + north * eps) * 210.0 + float3(4.7, 1.3, 8.9), 2, noiseLattice);
            float dU2 = (hE2 - h0) / eps;
            float dV2 = (hN2 - h0) / eps;
            nb = normalize(nb - (east * (dU2 / cosLat) + north * dV2) * (0.0011 * land * closeUp));
        }
    }

    // Dynamic fields.
    float4 w = weatherTex.sample(texSampler, uv);
    float cloudHere = w.r;
    float rain = w.g;
    float storm = w.b;
    float snow = w.a;
    float4 fld = fieldsTex.sample(texSampler, uv);
    float tempC = fld.r * 120.0 - 60.0;

    float sunE = dot(sunW, east);
    float sunN = dot(sunW, north);
    float shadowSample = weatherTex.sample(texSampler, uv + float2(sunE, -sunN) * 0.0075).r;
    float cloudShadow = smoothstep(0.18, 0.85, shadowSample);

    float ndlGeo = dot(n, sunW);
    float dayGeo = smoothstep(-0.14, 0.24, ndlGeo);
    float mode = U.params.y;
    float time = U.params.x;

    float3 emission = float3(0.0);
    float overlayAmount = 0.0;

    // Political layer: coloured territory wash plus a slim border on the rim cells.
    // The five-tap border detection only runs for the Political layer; the other
    // layers need just the single ownership sample for the subtle territorial tint.
    float4 pol = politicalTex.sample(texSampler, uv);
    float territoryBorder = 0.0;
    if (mode > 3.5) {
        float2 pTexel = 1.0 / float2(politicalTex.get_width(), politicalTex.get_height());
        float4 polE = politicalTex.sample(texSampler, uv + float2(pTexel.x, 0.0));
        float4 polW = politicalTex.sample(texSampler, uv - float2(pTexel.x, 0.0));
        float4 polN = politicalTex.sample(texSampler, uv + float2(0.0, -pTexel.y));
        float4 polS = politicalTex.sample(texSampler, uv - float2(0.0, pTexel.y));
        float alphaEdge = max(max(abs(pol.a - polE.a), abs(pol.a - polW.a)), max(abs(pol.a - polN.a), abs(pol.a - polS.a)));
        float colorEdge = 0.25 * (length(pol.rgb - polE.rgb) + length(pol.rgb - polW.rgb) + length(pol.rgb - polN.rgb) + length(pol.rgb - polS.rgb));
        territoryBorder = smoothstep(0.16, 0.50, max(alphaEdge, colorEdge * 1.35));
    }
    float territoryAny = pol.a;

    if (mode < 3.5) {
        // Subtle territorial tint in weather, temperature, rain and wind views.
        albedo = mix(albedo, albedo * 0.72 + pol.rgb * 0.46, (mode < 0.5 ? 0.05 : 0.42) * pol.a);   // the natural view keeps the land's true colours
    }

    if (mode > 0.5 && mode < 1.5) {
        // Temperature overlay: a luminous scientific heat map.
        float3 tc = thermalColor(tempC);
        albedo = mix(albedo * 0.55, tc, 0.86);
        emission += tc * (0.28 + 0.10 * dayGeo);
        overlayAmount = 0.55;
        cloudShadow *= 0.3;
    } else if (mode > 1.5 && mode < 2.5) {
        // Precipitation overlay.
        float rAmt = smoothstep(0.06, 0.55, rain + storm * 0.32);
        albedo = mix(albedo, albedo * 0.62 + float3(0.015, 0.04, 0.10), 0.42);
        albedo = mix(albedo, float3(0.10, 0.36, 0.95), rAmt * 0.62);
        // Rain streaks sliding across rainy areas.
        float streakPhase = (lon * 90.0 * cosLat + lat * 42.0) - time * 7.0;
        float streak = pow(max(0.0, sin(streakPhase + sin(lon * 23.0 + lat * 17.0) * 2.0)), 16.0);
        float dash = smoothstep(0.35, 0.8, noise2(float2(lon * 38.0, lat * 30.0 - time * 1.7)));
        albedo += float3(0.45, 0.72, 1.0) * streak * dash * rAmt * 0.45;
        emission += float3(0.12, 0.42, 1.0) * rAmt * (0.13 + 0.10 * dayGeo);
        // Glowing storm cores.
        emission += float3(0.55, 0.30, 1.0) * storm * 0.20;
        overlayAmount = 0.35;
    } else if (mode > 2.5 && mode < 3.5) {
        // Wind streamlines overlay.
        float wu = (fld.g * 2.0 - 1.0) * 60.0;
        float wv = (fld.b * 2.0 - 1.0) * 60.0;
        float sp = length(float2(wu, wv));
        albedo = mix(albedo, albedo * 0.55 + float3(0.025, 0.045, 0.065), 0.45);
        float2 wdir = normalize(float2(wu, -wv) + float2(1e-4, 0.0));
        float2 wuv = float2(uv.x * 2.0, uv.y);
        float2 perp = float2(-wdir.y, wdir.x);
        float phase = dot(wuv * 170.0, wdir) - time * (2.4 + sp * 0.13);
        float lane = noise2(float2(dot(wuv * 24.0, perp), dot(wuv * 4.0, wdir) - time * 0.8));
        float streak = pow(max(0.0, sin(phase + lane * 5.0)), 8.0);
        float dash = smoothstep(0.30, 0.72, noise2(float2(dot(wuv * 9.0, perp) + 3.1, dot(wuv * 3.0, wdir) - time * 1.1)));
        float sMask = streak * dash * smoothstep(1.5, 11.0, sp);
        float3 wc = mix(float3(0.25, 0.82, 1.0), float3(1.0, 0.80, 0.38), smoothstep(16.0, 42.0, sp));
        albedo = mix(albedo, wc, sMask * 0.72);
        emission += wc * sMask * (0.12 + 0.22 * dayGeo);
        overlayAmount = 0.50;
    } else if (mode > 3.5) {
        // Political overlay: nation colours washed over readable terrain with a slim rim.
        // Close up the wash is lighter, so terrain, rivers and fields stay visible
        // around each town while the nation's colour still tints the land.
        float lum = dot(albedo, float3(0.2126, 0.7152, 0.0722));
        float3 tinted = pol.rgb * (0.34 + 0.92 * lum);
        albedo = mix(albedo * (0.58 + 0.18 * closeUp), tinted, (0.80 - 0.26 * closeUp) * pol.a);
        float3 borderCol = mix(pol.rgb * 1.18 + 0.08, float3(1.0, 0.96, 0.86), 0.42);
        albedo = mix(albedo, borderCol, territoryBorder * 0.62 * territoryAny);
        // A gentle self-illumination keeps nation colours readable on the night side.
        emission += pol.rgb * 0.17 * pol.a;
        emission += borderCol * territoryBorder * 0.16 * territoryAny;
        overlayAmount = 0.55;
        cloudShadow *= 0.35;
    }

    // Lighting.
    float ndl = dot(nb, sunW);
    float sunUp = smoothstep(-0.02, 0.42, ndlGeo);
    float3 sunTint = mix(float3(1.0, 0.42, 0.20), float3(1.0, 0.97, 0.90), sunUp);
    float diff = max(ndl, 0.0);
    float wrapDiff = max((ndl + 0.10) / 1.10, 0.0);
    float dayLight = mix(diff, wrapDiff, 0.30) * 1.42;
    float dayF = smoothstep(-0.12, 0.22, ndlGeo);

    float3 lit = albedo * sunTint * dayLight;
    float shade = 1.0 - cloudShadow * 0.38 * dayF;
    lit *= shade;

    float3 ambient = albedo * mix(float3(0.032, 0.052, 0.092), float3(0.080, 0.12, 0.19), 0.5 + 0.5 * n.y) * 1.10;

    // Ocean specular glint.
    float3 H = normalize(sunW + V);
    float nh = max(dot(nb, H), 0.0);
    float oceanSpec = smoothstep(0.38, 0.86, water) * (1.0 - overlayAmount);
    float spec = (pow(nh, 220.0) * 0.42 + pow(nh, 26.0) * 0.022) * oceanSpec * dayF * (1.0 - cloudShadow * 0.85) * (1.0 - U.lapse.x);
    float3 specCol = sunTint * spec;

    // Soft glow of air on the sunlit limb.
    float fres = pow(1.0 - max(dot(n, V), 0.0), 3.0);
    float sunSide = smoothstep(-0.35, 0.45, ndlGeo);
    float term = exp(-pow((ndlGeo - 0.02) / 0.18, 2.0)) * (1.0 - U.lapse.x);
    float3 rimCol = mix(float3(0.07, 0.24, 0.80), float3(1.0, 0.46, 0.22), clamp(term * 0.9, 0.0, 1.0));
    float3 rim = rimCol * fres * (0.10 + 0.95 * sunSide) * 0.95;

    // City lights on the night side. The seven noise octaves behind the light
    // mask are only evaluated where the night factor is non-zero (the dark side).
    float night = 1.0 - smoothstep(-0.20, 0.06, ndlGeo);
    float3 lightsCol = float3(0.0);
    if (night > 0.0001) {
        float cityLow = fbm3T(n * 27.0 + float3(3.1, 7.3, 1.7), 3, noiseLattice);
        float cityHigh = fbm3T(n * 112.0 + float3(11.0, 2.0, 5.0), 3, noiseLattice);
        float cityFine = noise3(n * 320.0 + float3(1.7, 8.3, 4.1));
        float cityMask = smoothstep(0.58, 0.84, cityLow) * smoothstep(0.52, 0.78, cityHigh) * (0.35 + 0.65 * smoothstep(0.35, 0.75, cityFine));
        cityMask *= land * (1.0 - smoothstep(0.46, 0.66, abs(n.y)));
        cityMask *= 1.0 - smoothstep(0.45, 0.7, rain + snow * 0.5);
        lightsCol = float3(1.0, 0.66, 0.30) * cityMask * night * (1.0 - 0.72 * cloudHere) * 0.95 * (1.0 - overlayAmount * 0.7);
    }

    // The heat map is a chart, not a photograph: its scale colours stay as designed.
    if (mode > 0.5 && mode < 1.5) return float4(aces(lit + ambient * (1.0 - 0.25 * cloudShadow * dayF) + specCol + rim + lightsCol + emission), 1.0);
    // The ground goes through the film curve; air glow, city lights and overlay
    // light are laid over it like light in front of the lens.
    float3 ground = daylightFilm(lit + ambient * mix(0.12, 0.60, dayF) * (1.0 - 0.25 * cloudShadow * dayF) + specCol);
    float3 glow = aces(rim + lightsCol + emission);

    return float4(ground + glow * (1.0 - ground), 1.0);
}

fragment float4 cloudFragment(PlanetOut in [[stage_in]],
                              constant FrameUniforms& U [[buffer(0)]],
                              texture2d<float> weatherTex [[texture(0)]],
                              texture3d<float> noiseLattice [[texture(1)]]) {
    constexpr sampler texSampler(coord::normalized, filter::linear, mip_filter::none, address::repeat);
    float3 n = normalize(in.normal);
    float3 V = normalize(U.camPos.xyz - in.worldPos);
    float time = U.params3.y;
    float mode = U.params.y;
    float lat = asin(clamp(n.y, -1.0, 1.0));
    float lon = atan2(n.x, n.z);
    float latDeg = lat * 57.29578;
    float lonDeg = lon * 57.29578;
    float2 uv = float2(lon * 0.15915494 + 0.5, 0.5 - lat * 0.31830989);
    // Suppress high-frequency detail at grazing angles to avoid limb aliasing.
    float detailAA = smoothstep(0.035, 0.30, clamp(dot(n, V), 0.0, 1.0));

    float4 w = weatherTex.sample(texSampler, uv);
    float cloudBase = w.r;

    // Seamless 3D detail drifting slowly across the sphere.
    float3 drift = float3(time * 0.010, time * 0.003, -time * 0.007);

    // Early out: with no cyclone within reach the detail noise can raise the
    // coverage only by 0.04 (0.08 * 0.5), so below 0.25 base cover the cloud
    // layer is completely transparent. Skipping the nine noise octaves here
    // leaves clear-sky pixels untouched and saves most of the pass's work.
    float4 storms[4] = { U.storm0, U.storm1, U.storm2, U.storm3 };
    bool stormNearby = false;
    for (int s = 0; s < 4; s++) {
        float4 st = storms[s];
        if (st.w < 0.01) continue;
        float dLon0 = lonDeg - st.x;
        dLon0 = dLon0 - 360.0 * floor(dLon0 / 360.0 + 0.5);
        float2 q0 = float2(dLon0 * cos(st.y * 0.0174533), latDeg - st.y) / st.z;
        if (dot(q0, q0) <= 4.84) { stormNearby = true; break; }
    }
    if (!stormNearby && cloudBase < 0.25) {
        return float4(0.0);
    }

    float d1 = fbm3T(n * 5.6 + drift, 3, noiseLattice) - 0.5;
    float d2 = fbm3T(n * 16.5 - drift * 1.7 + float3(3.1, 1.7, 5.3), 2, noiseLattice) - 0.5;
    float d3 = (fbm3T(n * 37.0 + drift * 2.3 + float3(7.7, 2.1, 9.3), 1, noiseLattice) - 0.5) * detailAA;
    // Finer billows when zoomed in to town scale.
    float cloudZoom = clamp((1.0 - clamp(U.params2.w, 0.20, 3.0)) / 0.66, 0.0, 1.0);
    float d4 = 0.0;
    if (cloudZoom > 0.01) {
        d4 = (fbm3T(n * 84.0 + drift * 3.1 + float3(5.5, 8.1, 3.9), 2, noiseLattice) - 0.5) * detailAA * cloudZoom;
    }
    float detail = 0.52 + 1.45 * d1 + 0.95 * d2 + 0.55 * d3 + 0.95 * d4;
    float cover = smoothstep(0.30, 0.98, cloudBase + 0.08 * d1);
    float density = cover * (-0.05 + 1.05 * clamp(detail, 0.0, 1.45));
    density += 0.12 * smoothstep(0.08, 0.40, d1 + 0.35 * d3) * smoothstep(0.12, 0.50, cover);

    float spinT = U.lapse.y, flashT = U.lapse.z;
    // Procedural cyclones.
    float lightning = 0.0;
    float stormPresence = 0.0;
    for (int s = 0; s < 4; s++) {
        float4 st = storms[s];
        float inten = st.w;
        if (inten < 0.01) continue;
        float dLon = lonDeg - st.x;
        dLon = dLon - 360.0 * floor(dLon / 360.0 + 0.5);
        float2 q = float2(dLon * cos(st.y * 0.0174533), latDeg - st.y) / st.z;
        float r = length(q);
        if (r > 2.2) continue;
        float rot = st.y >= 0.0 ? 1.0 : -1.0;
        float theta = atan2(q.y, q.x);

        // Differential rotation twists billowy noise into a cyclonic vortex.
        float spin = spinT * (0.45 + 0.40 * inten) * rot;
        float twist = theta + spin * (0.35 + 0.65 / (r + 0.50)) + rot * 0.75 * log(r + 0.25);
        float2 p = float2(cos(twist), sin(twist)) * (r * 3.0) + float2(st.x * 0.07, st.y * 0.11);
        float n1 = mix(0.5, fbm2(p * 1.6 + float2(0.0, spinT * 0.025)), detailAA);
        float n2 = mix(0.5, fbm2(p * 4.2 - float2(spinT * 0.04, 0.0)), detailAA);

        float eye = smoothstep(0.075, 0.205, r);
        float env = 1.0 - smoothstep(0.95, 2.15, r);
        float shield = exp(-r * r / 0.72);
        float core = exp(-r * r / 0.34);

        // Broad spiral rainbands wrapped around the central dense overcast.
        float bandPhase = 2.0 * theta - rot * (3.3 * log(r + 0.28) + spinT * 0.95) + st.x * 0.05;
        float band = 0.5 + 0.5 * sin(bandPhase + (n1 - 0.5) * 4.5);
        band = smoothstep(0.25, 0.80, band);
        float outer = exp(-pow((r - 0.95) / 0.62, 2.0));
        float sRho = inten * env * eye * (
            0.92 * shield * (0.82 + 0.35 * (n1 - 0.5) + 0.18 * (n2 - 0.5))
            + 0.38 * core
            + 0.62 * band * outer * (0.45 + 0.65 * n1)
            + 0.10);
        density = max(density, sRho * 1.12);
        stormPresence = max(stormPresence, inten * env);

        // Localised lightning flashes: a bright core and soft blue glow inside a
        // rainband, rather than scattered pixels across the whole shield.
        float tq = floor(flashT * 5.0 + float(s) * 3.7);
        float flashSeed = hash11(tq * 1.731 + float(s) * 19.3 + 4.2);
        float flash = step(0.72, flashSeed);
        float a1 = hash11(tq * 3.17 + float(s) * 7.1 + 1.3) * 6.2831853;
        float rr = 0.24 + 0.34 * hash11(tq * 5.3 + float(s) * 2.9 + 8.1);
        float2 strike = float2(cos(a1), sin(a1)) * rr;
        float2 dq = q - strike;
        float d2 = dot(dq, dq);
        float glow = exp(-d2 / 0.005) + 0.36 * exp(-d2 / 0.045);
        float flicker = 0.55 + 0.45 * sin(flashT * 43.0 + float(s) * 2.0);
        lightning += flash * flicker * glow * inten * 1.5;
    }

    float alpha = smoothstep(0.34, 0.88, density);
    if (mode > 3.5) alpha *= 0.24;
    else if (mode > 2.5) alpha *= 0.36;
    else if (mode > 0.5 && mode < 1.5) alpha *= 0.60;
    else if (mode > 1.5 && mode < 2.5) alpha *= 0.82;
    alpha *= smoothstep(0.0, 0.07, dot(n, V));
    alpha = clamp(alpha, 0.0, 0.97);

    // Lighting.
    float3 sunW = lightOn(n, U);
    float ndl = dot(n, sunW);
    float day = smoothstep(-0.13, 0.22, ndl);
    float3 sunTint = mix(float3(1.0, 0.50, 0.26), float3(1.0, 0.985, 0.94), smoothstep(-0.02, 0.34, ndl));
    float thick = clamp(density, 0.0, 1.3);
    float3 dayCol = sunTint * (1.10 + 0.30 * clamp(d1, -0.35, 0.35) + 0.26 * clamp(d2 + 0.5 * d3, -0.4, 0.4)) * (0.93 + 0.10 * (1.0 - thick));
    float cloudLight = 0.44 + 0.56 * smoothstep(-0.10, 0.55, ndl);
    float3 nightCol = float3(0.028, 0.048, 0.092) * (0.65 + 0.55 * detail);
    float3 col = mix(nightCol, dayCol * cloudLight, day);
    col += float3(1.0, 0.42, 0.20) * exp(-pow(ndl / 0.15, 2.0)) * (1.0 - U.lapse.x) * 0.34 * (0.35 + 0.65 * alpha);

    // Cloud top self-shadowing: slightly darker in thick cores, bright rims.
    col *= 1.0 - 0.09 * smoothstep(0.55, 1.0, density) * (1.0 - 0.5 * d1);

    float outAlpha = clamp(max(alpha, min(lightning * 1.6, 1.0)), 0.0, 1.0);
    float3 boltCol = float3(0.60, 0.80, 1.0) * lightning * (0.75 + 1.8 * (1.0 - day)) * 4.2;
    float3 outCol = col + boltCol / max(outAlpha, 0.25);
    return float4(aces(outCol), outAlpha);
}

// ---------------------------------------------------------------------------
// Resource deposits (billboard icons from the resource atlas)
// ---------------------------------------------------------------------------

struct ResourceInstance {
    float4 centerSize;  // xyz = world position, w = half size
    float4 info;        // x = atlas index, y = concentration, z = preview flag
    float4 halo;        // rgb = halo colour, w = halo strength
};

struct ResourceOut {
    float4 pos [[position]];
    float2 uv;
    float2 local;       // 0..1 inside the icon cell, top-left origin
    float4 info;
    float4 halo;
};

vertex ResourceOut resourceVertex(uint vid [[vertex_id]],
                                  uint iid [[instance_id]],
                                  const device ResourceInstance* insts [[buffer(0)]],
                                  constant FrameUniforms& U [[buffer(1)]]) {
    float2 corners[6] = {
        float2(-1.0, -1.0), float2(1.0, -1.0), float2(-1.0, 1.0),
        float2(1.0, -1.0), float2(1.0, 1.0), float2(-1.0, 1.0)
    };
    float2 c = corners[vid];
    ResourceInstance inst = insts[iid];
    float3 center = inst.centerSize.xyz;
    float halfSize = inst.centerSize.w;
    float3 wp = center + (U.camRight.xyz * c.x + U.camUp.xyz * c.y) * halfSize;

    ResourceOut o;
    o.pos = U.viewProj * float4(wp, 1.0);
    float2 cellUV = float2(c.x * 0.5 + 0.5, 0.5 - c.y * 0.5);
    int idx = int(inst.info.x + 0.5);
    // Resource icons use a 6 x 8 atlas (48 types); city and war markers share
    // a 6 x 3 atlas (info.w = 1 for city markers, 2 for war markers).
    float rows = inst.info.w < 0.5 ? 8.0 : 3.0;
    int colI = idx % 6;
    int rowI = idx / 6;
    o.uv = float2((float(colI) + cellUV.x) / 6.0, (float(rowI) + cellUV.y) / rows);
    o.local = cellUV;
    o.info = inst.info;
    o.halo = inst.halo;
    return o;
}

fragment float4 resourceFragment(ResourceOut in [[stage_in]],
                                 constant FrameUniforms& U [[buffer(0)]],
                                 texture2d<float> atlasTex [[texture(0)]]) {
    constexpr sampler atlasSampler(coord::normalized, filter::linear, mip_filter::none, address::clamp_to_edge);
    float4 tex = atlasTex.sample(atlasSampler, in.uv);
    float2 d = in.local - 0.5;
    float r = length(d) * 2.0;
    float conc = in.info.y;
    float preview = in.info.z;
    float3 haloRGB = in.halo.xyz * in.halo.w;

    // Soft concentration halo; richer deposits glow more strongly.
    float glow = exp(-pow(r / 0.72, 2.0)) * (0.14 + 0.48 * conc);
    float3 iconRGB = tex.rgb;
    float warMarker = 0.0;
    if (in.info.w > 0.5 && in.info.w < 1.5) {
        // City markers: neutral icon tinted with the owning nation's colour.
        float lum = dot(tex.rgb, float3(0.30, 0.59, 0.11));
        iconRGB = in.halo.xyz * (0.62 + 0.78 * lum) * 1.18;
    } else if (in.info.w > 1.5) {
        // War markers: crossed swords in their own steel and gold colours, with a
        // pulsing red halo so a fight in progress stands out on the globe.
        warMarker = 1.0;
    }
    float3 rgb = iconRGB * (1.0 + 0.15 * conc) + haloRGB * glow * (warMarker > 0.5 ? 1.7 : 1.25);
    float alpha = max(tex.a, clamp(glow * 0.82, 0.0, 1.0));

    // Placement preview: animated targeting ring around the growing icon.
    if (preview > 0.5) {
        float time = U.params.x;
        float ang = atan2(d.y, d.x);
        float ringR = 0.82 + 0.03 * sin(time * 6.0);
        float ring = smoothstep(0.065, 0.0, abs(r - ringR)) * (0.62 + 0.38 * sin(ang * 6.0 + time * 4.0));
        rgb = mix(rgb, float3(0.80, 0.97, 1.0), ring);
        alpha = max(alpha, ring);
    }
    return float4(rgb, clamp(alpha, 0.0, 1.0));
}

fragment float4 markerFragment(PlanetOut in [[stage_in]],
                               constant FrameUniforms& U [[buffer(0)]]) {
    if (U.selection.w < 0.5) discard_fragment();
    float3 n = normalize(in.normal);
    // The pin keeps a steady screen size: its angular radius shrinks as the
    // camera zooms in (params2.w = camera distance / default distance).
    float pinScale = clamp(U.params2.w, 0.20, 3.0);
    float ang = acos(clamp(dot(n, normalize(U.selection.xyz)), -1.0, 1.0)) / pinScale;
    float t = U.params.x;
    float ringR = 0.028 + 0.003 * sin(t * 3.2);
    float ring = smoothstep(0.009, 0.0, abs(ang - ringR));
    float inner = smoothstep(0.004, 0.0, abs(ang - 0.013));
    float glow = exp(-pow(ang / 0.042, 2.0)) * 0.32;
    float dotCore = smoothstep(0.009, 0.004, ang);
    float pulsePhase = fract(t * 0.55);
    float pulse = smoothstep(0.006, 0.0, abs(ang - (0.030 + 0.040 * pulsePhase))) * (1.0 - pulsePhase) * 0.7;
    float a = (ring * 0.95 + inner * 0.55 + glow + dotCore * 1.3 + pulse) * U.selection.w;
    float3 col = mix(float3(0.28, 0.86, 1.0), float3(1.0, 1.0, 1.0), dotCore);
    return float4(aces(col * a * 1.55), 1.0);
}

"""
}
