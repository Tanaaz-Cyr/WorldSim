#include <metal_stdlib>
using namespace metal;

// WorldSim city renderer. World unit = 40 m; "M" below converts to metres.
constant float M = 40.0;
constant float PI = 3.14159265;

struct U {
    float4x4 viewProj;
    float4x4 invViewProj;
    float4x4 shadowVP[3];
    float4 camPos;
    float4 sunDir;       // w = direct strength
    float4 sunColor;     // linear radiance
    float4 skyAmb;       // linear sky irradiance
    float4 gndAmb;
    float4 skyTop;       // w = star visibility
    float4 skyHorizon;   // w = sun disc visibility
    float4 params;       // time, exposure, fog density, wind
    float4 light;        // lamps, cloud, wet, snow
    float4 shadowP;      // enabled, texel, map origin x, map origin z
    float4 water;        // outward xz, water level, mode
    float4 water2;       // along xz, half width, frozen
    float4 gmap;         // 1/size, sidewalk width, paved level, biome
    float4 screen;       // w, h, near, grow (0…1)
    float4 grassTint;    // linear multiplier, w = autumn/dry amount
    float4 leafTint;     // linear multiplier, w = 0 winter-bare … 1 full
    float4 lapse;        // clouds: 1 / how far they are drawn out, drift xy; w = 1 while waves and leaves can be seen to move
    float4 wind;         // direction the clouds go
};

struct LayerInfo { float4 a; float4 avg; };   // a: tile metres, roughness bias, normal strength, metal

struct VIn { float4 pos; float4 normal; float4 color; float4 uv; };
struct VOut {
    float4 position [[position]];
    float3 wp;
    float3 n;
    float4 color;
    float4 uv;
    float code [[flat]];
};

// ---------------------------------------------------------------- noise
float h21(float2 p) { float3 q = fract(float3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float2 h22(float2 p) { float3 q = fract(float3(p.xyx) * float3(0.1031, 0.1030, 0.0973)); q += dot(q, q.yzx + 33.33); return fract((q.xx + q.yz) * q.zy); }
float vnoise(float2 p) {
    float2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
    return mix(mix(h21(i), h21(i + float2(1, 0)), f.x), mix(h21(i + float2(0, 1)), h21(i + 1.0), f.x), f.y);
}
float fbm(float2 p, int oct) { float a = 0.5, s = 0.0; for (int i = 0; i < oct; ++i) { s += a * vnoise(p); p = float2(p.x * 1.6 - p.y * 1.2, p.x * 1.2 + p.y * 1.6) + 11.3; a *= 0.5; } return s; }
float lum(float3 c) { return dot(c, float3(0.2126, 0.7152, 0.0722)); }

// ---------------------------------------------------------------- sky
float3 skyBase(float3 d, constant U& u) {
    float y = max(d.y, 0.0);
    float3 c = mix(u.skyHorizon.rgb, u.skyTop.rgb, 1.0 - exp(-y * 3.6));
    float s = max(dot(d, u.sunDir.xyz), 0.0);
    float low = 1.0 - saturate(u.sunDir.y * 2.2);
    c += u.sunColor.rgb * u.skyHorizon.w * (pow(s, 6.0) * 0.035 * (0.4 + low) + pow(s, 48.0) * 0.10 + pow(s, 700.0) * 0.5);
    return c;
}
float cloudDensity(float2 p, float cover) {
    float n = fbm(p, 5);
    return smoothstep(1.0 - cover, 1.0 - cover + 0.32, n * 1.28 + 0.06);
}
float3 skyColor(float3 d, constant U& u, bool detail) {
    float3 c = skyBase(d, u);
    if (d.y > 0.015) {
        float cover = 0.24 + 0.72 * u.light.y;
        float2 p = d.xz / (d.y + 0.12) * 1.15; p += u.wind.xy * (dot(p, u.wind.xy) * (u.lapse.x - 1.0)) - u.lapse.yz;      // fast clouds draw out into streaks
        float den = cloudDensity(p, cover);
        if (den > 0.002) {
            float2 toSun = normalize(u.sunDir.xz + 1e-4) * 0.16;
            float shade = detail ? cloudDensity(p + toSun, cover) : den;
            float3 lit = u.sunColor.rgb * u.sunDir.w * 0.30 + u.skyAmb.rgb * 0.95;
            float3 dark = u.skyAmb.rgb * mix(0.72, 0.42, u.light.z);
            float3 cc = mix(lit, dark, saturate(shade * 0.75 + u.light.y * 0.35));
            float s = pow(max(dot(d, u.sunDir.xyz), 0.0), 10.0);
            cc += u.sunColor.rgb * u.skyHorizon.w * s * (1.0 - den) * 0.55;
            c = mix(c, cc, den * smoothstep(0.015, 0.16, d.y) * 0.94);
        }
    }
    return c;
}
float3 skyEnv(float3 r, float rough, constant U& u) {
    float3 up = skyColor(normalize(float3(r.x, abs(r.y) + rough * 0.25 + 0.01, r.z)), u, false);
    // The skyline around the viewer: rooftops and streets seen in reflections.
    float az = atan2(r.z, r.x);
    float sk = 0.05 + 0.13 * vnoise(float2(az * 9.0, 3.0)) + 0.06 * vnoise(float2(az * 31.0, 9.0));
    float3 town = u.gndAmb.rgb * 0.75 + u.sunColor.rgb * u.sunDir.w * 0.045;
    float e = 0.02 + rough * 0.5;
    return mix(town, up, smoothstep(sk - e, sk + e, r.y));
}

// ---------------------------------------------------------------- shadows
float shadowAt(float3 wp, float3 n, constant U& u, depth2d_array<float> sm, sampler ss) {
    if (u.shadowP.x < 0.5) return 0.0;
    for (int c = 0; c < 3; ++c) {
        // Size of one shadow texel in world units, read back from the matrix.
        float3 row = float3(u.shadowVP[c][0][0], u.shadowVP[c][1][0], u.shadowVP[c][2][0]); float tw = 2.0 * u.shadowP.y / length(row);
        float slope = saturate(1.0 - dot(n, u.sunDir.xyz));
        float4 sp = u.shadowVP[c] * float4(wp + n * tw * (0.8 + 1.4 * slope) + u.sunDir.xyz * tw * 0.9, 1.0);
        float2 uv = sp.xy * float2(0.5, -0.5) + 0.5;
        if (all(uv > 0.006) && all(uv < 0.994) && sp.z < 1.0) {
            float s = 0.0, t = u.shadowP.y * 1.15, ref = max(sp.z, 0.0);
            for (int y = -1; y <= 1; ++y) for (int x = -1; x <= 1; ++x)
                s += sm.sample_compare(ss, uv + float2(x, y) * t, c, ref);
            return s / 9.0;
        }
    }
    return 1.0;
}

// ---------------------------------------------------------------- shading
struct Surf { float3 alb; float3 n; float rough; float metal; float ao; float3 emis; float sun; float3 trans; float coat; };
Surf makeSurf(float3 alb, float3 n, float rough) { Surf s; s.alb = alb; s.n = n; s.rough = rough; s.metal = 0; s.ao = 1; s.emis = 0; s.sun = 1; s.trans = 0; s.coat = 0; return s; }

float3 envBRDF(float3 f0, float rough, float ndv) {
    float4 c0 = float4(-1, -0.0275, -0.572, 0.022), c1 = float4(1, 0.0425, 1.04, -0.04);
    float4 r = rough * c0 + c1; float a = min(r.x * r.x, exp2(-9.28 * ndv)) * r.x + r.y;
    float2 ab = float2(-1.04, 1.04) * a + r.zw; return f0 * ab.x + ab.y;
}
float ggx(float ndh, float ndl, float ndv, float rough) {
    float a = max(rough * rough, 0.002), a2 = a * a, d = ndh * ndh * (a2 - 1.0) + 1.0;
    float k = (rough + 1.0) * (rough + 1.0) * 0.125;
    return a2 / (d * d) * 0.25 / ((ndl * (1.0 - k) + k) * (ndv * (1.0 - k) + k));
}
float lampField(float3 wp, constant U& u, texture2d<float> gm) {
    constexpr sampler s(filter::linear, address::clamp_to_zero);
    return gm.sample(s, (wp.xz - u.shadowP.zw) * u.gmap.x, level(0)).a;
}
float3 shade(Surf s, float3 wp, float3 V, float shadow, float ssao, constant U& u, texture2d<float> gm) {
    float3 L = u.sunDir.xyz, H = normalize(L + V);
    float ndl = saturate(dot(s.n, L)), ndv = max(dot(s.n, V), 0.02), ndh = saturate(dot(s.n, H)), vdh = saturate(dot(V, H));
    float3 f0 = mix(float3(0.04), s.alb, s.metal), dif = s.alb * (1.0 - s.metal);
    float3 F = f0 + (1.0 - f0) * pow(1.0 - vdh, 5.0);
    float3 sun = u.sunColor.rgb * (u.sunDir.w * shadow * s.sun);
    float3 c = (dif * (1.0 - F) + F * min(ggx(ndh, ndl, ndv, s.rough), 60.0)) * sun * ndl;
    c += s.trans * sun * saturate(dot(-s.n, L) * 0.7 + 0.3) * 0.75;
    float ao = min(s.ao, ssao), h = s.n.y * 0.5 + 0.5;
    float3 amb = mix(u.gndAmb.rgb, u.skyAmb.rgb, h);
    // Sunlight bounced off the street and neighbouring walls.
    amb += u.sunColor.rgb * u.sunDir.w * saturate(L.y) * (1.0 - h * 0.7) * 0.045;
    c += (dif + s.trans * 0.5) * amb * ao;
    float3 R = reflect(-V, s.n);
    c += (u.gmap.z > 0.5 && s.rough > 0.72 ? u.skyAmb.rgb : skyEnv(R, s.rough, u)) * envBRDF(f0, s.rough, ndv) * ao * mix(0.35, 1.0, saturate(shadow + 0.45));
    if (s.coat > 0) {
        float fr = 0.04 + 0.96 * pow(1.0 - ndv, 5.0);
        c = c * (1.0 - fr * s.coat) + s.coat * (skyEnv(R, 0.03, u) * fr * ao + sun * min(ggx(ndh, ndl, ndv, 0.12), 80.0) * 0.05 * ndl);
    }
    if (u.light.x > 0.01) {
        float l = lampField(wp, u, gm) * u.light.x;
        float hy = exp(-max(wp.y * M - 7.0, 0.0) * 0.085);
        c += dif * float3(1.0, 0.66, 0.36) * l * hy * (0.35 + 0.65 * saturate(s.n.y * 0.7 + 0.45)) * 1.25 * ao;
    }
    return c + s.emis;
}
float3 fogged(float3 c, float3 wp, constant U& u) {
    float3 d = wp - u.camPos.xyz; float L = length(d); d /= max(L, 1e-5);
    float hgt = exp(-max(min(wp.y, u.camPos.y), 0.0) * 0.10);
    float f = 1.0 - exp(-L * u.params.z * hgt);
    float s = pow(max(dot(d, u.sunDir.xyz), 0.0), 8.0);
    float3 fc = u.skyHorizon.rgb * 0.94 + u.sunColor.rgb * u.skyHorizon.w * s * 0.05;
    return mix(c, fc, saturate(f));
}

// ---------------------------------------------------------------- scanned surfaces
struct Tex { float3 alb; float3 nt; float rough; };
Tex layerTex(int layer, float2 uvm, constant LayerInfo* li, texture2d_array<float> ta, texture2d_array<float> tn, sampler s) {
    LayerInfo L = li[layer]; float2 uv = uvm / L.a.x;
    float3 a = ta.sample(s, uv, layer).rgb; float3 n = tn.sample(s, uv, layer).rgb;
    Tex t; t.alb = mix(a / max(L.avg.rgb, 0.02), float3(lum(a) / max(lum(L.avg.rgb), 0.02)), 0.5); t.nt = float3((n.xy * 2.0 - 1.0) * L.a.z, 1.0); t.rough = saturate(n.z + L.a.y); return t;
}
// Second, rotated and larger sample hides the repeat over big areas.
Tex groundTex(int layer, float2 uvm, constant LayerInfo* li, texture2d_array<float> ta, texture2d_array<float> tn, sampler s) {
    Tex a = layerTex(layer, uvm, li, ta, tn, s);
    Tex b = layerTex(layer, float2(uvm.x * 0.32 - uvm.y * 0.23, uvm.x * 0.23 + uvm.y * 0.32) + 7.7, li, ta, tn, s);
    float k = smoothstep(0.30, 0.70, vnoise(uvm * 0.13));
    a.alb = mix(a.alb, b.alb, k * 0.75); a.nt = mix(a.nt, b.nt, k * 0.6); a.rough = mix(a.rough, b.rough, k);
    a.alb = mix(a.alb, float3(1), smoothstep(0.25, 1.6, length(fwidth(uvm))) * 0.85); return a;   // no visible repeat from the air
}
void planar(float3 wp, float3 g, thread float2& uv, thread float3& T, thread float3& B) {
    if (abs(g.y) > 0.985) { T = float3(1, 0, 0); B = float3(0, 0, -1); }
    else { T = normalize(cross(float3(0, 1, 0), g)); B = cross(g, T); }
    uv = float2(dot(wp, T), -dot(wp, B)) * M;
}

// ---------------------------------------------------------------- facades
struct Win { float hw, y0, y1, depth, frame; int nx, ny; float trim; bool glassWall; };
Win windowStyle(int st, float bay, float fl) {
    Win w; w.depth = 0.20; w.frame = 0.06; w.nx = 2; w.ny = 2; w.trim = 0.14; w.glassWall = false;
    w.hw = min(0.62, bay * 0.30); w.y0 = 0.85; w.y1 = fl - 0.55;
    if (st == 1) { w.hw = bay * 0.5; w.y0 = 0.95; w.y1 = fl - 0.45; w.nx = 2; w.ny = 1; w.trim = 0; w.depth = 0.12; w.frame = 0.05; }
    else if (st == 2) { w.hw = bay * 0.5; w.y0 = 0.0; w.y1 = fl - 0.75; w.nx = 1; w.ny = 1; w.trim = 0; w.depth = 0.05; w.frame = 0.05; w.glassWall = true; }
    else if (st == 3) { w.hw = bay * 0.5 - 0.22; w.y0 = 0.45; w.y1 = fl - 0.95; w.nx = 2; w.ny = 1; w.trim = 0.0; w.depth = 0.28; w.frame = 0.07; }
    else if (st == 4) { w.hw = min(0.42, bay * 0.22); w.y0 = 0.95; w.y1 = fl - 0.65; w.nx = 2; w.ny = 3; w.trim = 0.10; w.depth = 0.24; }
    else if (st == 5) { w.hw = bay * 0.38; w.y0 = 0.9; w.y1 = fl - 0.5; w.nx = 6; w.ny = 5; w.trim = 0.12; w.frame = 0.035; w.depth = 0.26; }
    else if (st == 7) { w.hw = min(0.95, bay * 0.36); w.y0 = 0.12; w.y1 = fl - 0.5; w.nx = 2; w.ny = 1; w.trim = 0.0; w.depth = 0.22; }
    return w;
}
float boxCov(float2 q, float2 a, float2 b, float2 px) {
    float2 lo = smoothstep(a - px, a + px, q), hi = 1.0 - smoothstep(b - px, b + px, q);
    return lo.x * lo.y * hi.x * hi.y;
}
Surf facadeSurf(VOut in, float3 N, float3 V, int style, int wall, constant U& u, constant LayerInfo* li,
                texture2d_array<float> ta, texture2d_array<float> tn, sampler s) {
    float2 m = in.uv.xy; float bay = max(in.uv.z, 0.4), fl = max(abs(in.uv.w), 1.5); bool raw = in.uv.w < 0;      // raw: still being built, holes where windows will be
    float seed = in.color.a;
    float3 T = normalize(cross(float3(0, 1, 0), N)), B = float3(0, 1, 0);
    Tex wt = layerTex(wall, m, li, ta, tn, s);
    float grime = fbm(m * float2(0.5, 0.16) + seed * 37.0, 4);
    float3 tint = in.color.rgb;
    bool w0glass = style == 2;
    float3 wallC = tint * wt.alb * mix(0.74, 1.06, grime);
    wallC *= mix(0.72, 1.0, smoothstep(0.0, 1.3, m.y));               // splash zone at the pavement
    if (w0glass) { wallC = tint * mix(0.9, 1.05, grime); wt.nt = float3(0, 0, 1); wt.rough = 0.35; }
    Surf o = makeSurf(wallC, normalize(T * wt.nt.x + B * wt.nt.y + N * wt.nt.z), wt.rough);
    if (style == 6) return o;
    Win w = windowStyle(style, bay, fl);
    float2 px = max(fwidth(m), 0.0005);
    float2 cell = floor(m / float2(bay, fl)); float2 f = m - cell * float2(bay, fl); f.x -= bay * 0.5;
    float3 r3 = float3(h21(cell + seed * 91.7), h21(cell * 1.7 + seed * 53.1 + 5.0), h21(cell * 2.3 + seed * 17.9 + 9.0));
    float2 lo = float2(-w.hw, w.y0), hi = float2(w.hw, w.y1);
    float open = boxCov(f, lo, hi, px * 0.7);
    if (raw) { float3 vr = float3(dot(V, T), dot(V, B), max(dot(V, N), 0.06)); float2 qi = f - vr.xy / vr.z * 0.32; float hole = boxCov(qi, lo, hi, px * 0.7); o.alb = mix(o.alb, mix(wallC * 0.55, wallC * 0.10, hole), open); o.ao = mix(1.0, mix(0.6, 0.25, hole), open); return o; }
    float3 trimC = mix(tint, float3(0.62, 0.59, 0.53), 0.75) * mix(0.85, 1.05, grime);
    if (w.trim > 0) {
        float tr = boxCov(f, lo - float2(w.trim, w.trim), hi + float2(w.trim, w.trim * 1.4), px * 0.7);
        o.alb = mix(o.alb, trimC, tr); o.n = normalize(mix(o.n, N, tr * 0.6));
        // Weather streaks under the sills.
        float str = boxCov(f, float2(lo.x, lo.y - 0.9), float2(hi.x, lo.y - w.trim), float2(0.15, 0.3));
        o.alb *= 1.0 - 0.20 * str * vnoise(float2(m.x * 7.0, cell.y * 3.0));
    }
    float farK = saturate(((w.glassWall ? px.y / fl : max(px.x / bay, px.y / fl)) - 0.20) * 4.0);
    if (open < 0.004 && farK <= 0.0) {
        // Contact shadow around the reveal, from the wall side.
        return o;
    }
    float3 vt = float3(dot(V, T), dot(V, B), max(dot(V, N), 0.06));
    float2 q = f - vt.xy / vt.z * w.depth;                            // point on the glass plane
    if (w.glassWall) q = f;
    float inG = boxCov(q, lo, hi, px * 0.7);
    // Reveal (jamb / sill / head) where the ray meets the side of the opening.
    float3 rev = trimC * 0.62;
    float3 rn = q.x < lo.x ? T : q.x > hi.x ? -T : q.y < lo.y ? B : -B;
    // Sun on the glass plane, shadowed by the opening itself.
    float3 lt = float3(dot(u.sunDir.xyz, T), dot(u.sunDir.xyz, B), dot(u.sunDir.xyz, N));
    float2 sq = q + lt.xy / max(lt.z, 0.08) * w.depth;
    float sunIn = lt.z > 0 ? boxCov(sq, lo, hi, float2(0.02)) : 0.0;
    // Frames and glazing bars.
    float2 g = (q - lo) / (hi - lo);
    float2 sz = hi - lo; float2 pane = sz / float2(w.nx, w.ny);
    float2 pd = abs(fract(g * float2(w.nx, w.ny) + 0.5) - 0.5) * pane;
    float bar = w.frame * 0.5;
    float2 fr2 = smoothstep(float2(bar) + px, float2(max(bar - px.x, 0.0), max(bar - px.y, 0.0)), pd);
    fr2 *= min(1.0, w.frame / (px * 1.6));      // thin bars fade instead of thickening with distance
    float2 ed = min(q - lo, hi - q);
    float frame = saturate(max(max(fr2.x * (w.nx > 1 ? 1 : 0), fr2.y * (w.ny > 1 ? 1 : 0)), smoothstep(w.frame + px.x, w.frame - px.x, min(ed.x, ed.y)) * min(1.0, w.frame / (px.x * 0.8))));
    float3 frameC = seed < 0.35 ? float3(0.55, 0.54, 0.50) : seed < 0.7 ? float3(0.05, 0.05, 0.055) : float3(0.16, 0.09, 0.05);
    if (w.glassWall) frameC = seed < 0.5 ? float3(0.09, 0.095, 0.10) : float3(0.42, 0.43, 0.44);
    // Room behind the glass.
    float3 d = normalize(float3(-vt.x, -vt.y, -vt.z));
    float3 p = float3(q, 0.0); float D = 4.5;
    float3 inv = 1.0 / (d + select(float3(1e-4), float3(-1e-4), d < 0));
    float tx = ((d.x > 0 ? bay * 0.5 : -bay * 0.5) - p.x) * inv.x;
    float ty = ((d.y > 0 ? fl - 0.3 : 0.05) - p.y) * inv.y;
    float tz = -D * inv.z; float th = min(min(tx, ty), tz);
    float3 hp = p + d * th;
    float3 roomTint = mix(float3(0.55, 0.50, 0.42), float3(0.42, 0.47, 0.50), r3.x) * (0.55 + 0.5 * r3.y);
    float3 room = th == tz ? roomTint * (0.75 + 0.25 * step(0.35, fract(hp.x * 0.7 + r3.z))) : (th == ty ? (d.y > 0 ? float3(0.75) : float3(0.16, 0.11, 0.07)) : roomTint * 0.8);
    if (th == tz && hp.y < 1.1) room *= 0.45 + 0.4 * h21(floor(float2(hp.x * 1.6, 3.0) + cell));     // furniture silhouettes
    bool lit = r3.z < mix(0.04, style == 3 ? 0.92 : (style == 1 || style == 2 ? 0.40 : 0.52), u.light.x);
    float3 lampC = mix(float3(1.0, 0.62, 0.30), float3(1.0, 0.86, 0.66), style == 1 || style == 2 ? 0.9 : r3.y * 0.7);
    float fall = 1.0 / (1.0 + length(hp - float3(0, fl - 0.5, -2.0)) * 0.35);
    float3 dayIn = (u.skyAmb.rgb * 0.34 + u.sunColor.rgb * u.sunDir.w * 0.03) * exp(hp.z * 0.42);
    float3 inside = room * dayIn + (lit ? room * lampC * fall * mix(0.35, 1.5, u.light.x) : 0.0);
    // Curtains and blinds just behind the pane.
    if (style != 3 && !w.glassWall) {
        float cw = r3.x < 0.55 ? (0.12 + 0.30 * r3.y) : 0.0;
        float cur = max(smoothstep(cw, cw - 0.02, g.x), smoothstep(1.0 - cw, 1.02 - cw, g.x));
        float fold = 0.75 + 0.25 * sin(q.x * 55.0 + r3.z * 9.0) * saturate(1.2 - px.x * 30.0);
        float blind = r3.z > 0.72 ? step(1.0 - r3.y * 0.75, g.y) : 0.0;
        float3 cc = mix(float3(0.62, 0.58, 0.50), float3(0.45, 0.30, 0.24), step(0.8, r3.y));
        inside = mix(inside, cc * fold * (u.skyAmb.rgb * 0.40 + u.sunColor.rgb * u.sunDir.w * sunIn * 0.12 + (lit ? lampC * u.light.x * 0.55 : 0.0)), max(cur, blind) * 0.92);
    } else if (w.glassWall) {
        float bl = r3.z > 0.60 ? step(1.0 - r3.y * 0.6, g.y) : 0.0;
        inside = mix(inside, float3(0.5) * (u.skyAmb.rgb * 0.4 + (lit ? lampC * u.light.x * 0.4 : 0.0)), bl * 0.7);
    }
    // Panes are never perfectly flat, which breaks up the reflections.
    float2 wob = (float2(vnoise(cell * 3.1 + seed), vnoise(cell * 5.3 + seed + 9.0)) - 0.5) * 0.022 + (float2(vnoise(q * 1.3 + cell * 7.0), vnoise(q * 1.3 + cell * 11.0 + 5.0)) - 0.5) * 0.012;
    float3 gn = normalize(N + T * wob.x + B * wob.y);
    float ndv = max(dot(gn, V), 0.02), fr = 0.05 + 0.95 * pow(1.0 - ndv, 5.0);
    float3 glassT = float3(0.80, 0.86, 0.84);
    float3 coatC = seed < 0.35 ? float3(0.50, 0.74, 1.0) : seed < 0.6 ? float3(0.52, 0.80, 0.82) : seed < 0.85 ? float3(0.72, 0.80, 0.88) : float3(0.95, 0.74, 0.52);
    if (w.glassWall) { fr = mix(fr, 1.0, 0.34); glassT = coatC * 0.6; }
    else if (style == 1) { fr = mix(fr, 1.0, 0.14); glassT = float3(0.62, 0.70, 0.72); }
    float3 R = reflect(-V, gn);
    float3 refl = skyEnv(R, 0.02, u); if (w.glassWall) refl = (refl + skyBase(normalize(float3(R.x, abs(R.y) + 0.25, R.z)), u) * 0.45) * mix(coatC, float3(1), pow(1.0 - ndv, 3.0));
    float sp = pow(saturate(dot(R, u.sunDir.xyz)), 1800.0) * 40.0 * sunIn;
    float3 glass = inside * glassT * (1.0 - fr) + refl * fr + u.sunColor.rgb * u.sunDir.w * sp * fr;
    // Compose: wall → reveal → frame → glass.
    float gv = open * inG * (1.0 - frame);
    float3 baseC = mix(o.alb, mix(rev, frameC, inG * frame), open);
    o.alb = baseC * (1.0 - gv);
    float3 on = mix(o.n, mix(rn, N, inG), open); o.n = normalize(on + N * 0.001);
    o.rough = mix(o.rough, 0.45, open * frame);
    o.emis = glass * gv;
    o.sun = mix(1.0, sunIn, open);
    o.ao = mix(1.0, mix(0.45, 0.7, inG), open);
    if (style == 3) {   // sign band over the shop
        float sign = boxCov(f, float2(-bay * 0.5 + 0.02, fl - 0.80), float2(bay * 0.5 - 0.02, fl - 0.22), px);
        float sh = floor(seed * 7.0);
        float3 sc = sh < 1 ? float3(0.30, 0.03, 0.03) : sh < 2 ? float3(0.02, 0.09, 0.16) : sh < 3 ? float3(0.02, 0.10, 0.05) : sh < 4 ? float3(0.03) : sh < 5 ? float3(0.45, 0.30, 0.06) : float3(0.42, 0.40, 0.36);
        o.alb = mix(o.alb, sc, sign);
        float let = step(0.45, vnoise(float2(m.x * 4.2, seed * 50.0))) * boxCov(f, float2(-bay * 0.30, fl - 0.62), float2(bay * 0.30, fl - 0.40), px) * step(0.5, fract(m.x * 3.3 + 0.2 * step(0.5, vnoise(m * 9.0))));
        o.alb = mix(o.alb, float3(0.8, 0.77, 0.68), let * sign * 0.8);
        o.emis += float3(1.0, 0.85, 0.6) * let * sign * u.light.x * 1.2;
    }
    if (farK > 0.0) {   // sub-pixel windows: converge on the average facade
        float cov = saturate((hi.x - lo.x) * (hi.y - lo.y) / (bay * fl));
        float3 avgE = (skyEnv(reflect(-V, N), 0.35, u) * (w.glassWall ? 0.55 * coatC : float3(0.14)) + float3(0.02) + lampC * u.light.x * 0.16) * cov;
        o.alb = mix(o.alb, mix(wallC, wallC * 0.25, cov), farK); o.emis = mix(o.emis, avgE, farK); o.n = normalize(mix(o.n, N, farK));
        o.sun = mix(o.sun, 1.0, farK); o.ao = mix(o.ao, 0.9, farK);
    }
    return o;
}

// ---------------------------------------------------------------- ground
// Sand, shingle, mud and wet rock along the water's edge; `in.uv.x` is the distance out from the bank in metres.
void shoreSurf(thread Surf& o, thread float3& nt, VOut in, float2 m, float n1, float n2, int biome, constant U& u, constant LayerInfo* li, texture2d_array<float> ta, texture2d_array<float> tn, sampler s) {
    float d = -in.uv.x; if (in.uv.w < 0.5 || d > 46.0) return;
    bool sea = u.water.w > 1.5, icy = biome <= 2; float broad = fbm(m * 0.026 + 70.0, 3);
    float reach = sea ? 5.0 + 26.0 * smoothstep(0.30, 0.72, broad) : 1.6 + 11.0 * smoothstep(0.36, 0.74, broad);
    float b = 1.0 - smoothstep(reach * 0.72, reach + 1.6, d + (n1 - 0.5) * 9.0 + (n2 - 0.5) * 1.6); if (b < 0.004) return;
    float up = (in.wp.y - u.water.z) * M, damp = 1.0 - smoothstep(0.10, 0.62, up + (n1 - 0.5) * 0.5);
    float stony = smoothstep(0.52, 0.62, fbm(m * 0.055 + 12.0, 3) + (n2 - 0.5) * 0.12 + (sea ? 0.0 : 0.03));
    Tex A = groundTex(icy ? 31 : sea ? 30 : 28, m, li, ta, tn, s), G = groundTex(33, m, li, ta, tn, s);
    float3 fine = icy ? float3(0.72, 0.80, 0.90) : sea ? (biome == 3 || biome == 4 || biome == 10 ? float3(0.25, 0.225, 0.19) : float3(0.42, 0.345, 0.235)) : float3(0.185, 0.138, 0.088);
    float3 alb = mix(fine * A.alb, float3(0.25, 0.235, 0.21) * G.alb, stony);
    // A dark line of weed and drift left by the last high water.
    float wrack = smoothstep(0.10, 0.0, abs(up - 0.62 - (n1 - 0.5) * 0.35)) * smoothstep(0.42, 0.62, fbm(m * 1.3, 3)); if (!icy) alb = mix(alb, float3(0.060, 0.050, 0.030), wrack * 0.75);
    o.alb = mix(o.alb, alb * mix(1.0, 0.46, damp), b); nt = mix(nt, mix(A.nt, G.nt, stony), b); o.rough = mix(o.rough, mix(0.95, 0.30, damp), b);
}
Surf groundSurf(VOut in, float3 N, constant U& u, constant LayerInfo* li, texture2d_array<float> ta, texture2d_array<float> tn,
                texture2d<float> gm, sampler s) {
    constexpr sampler gs(filter::linear, address::clamp_to_edge);
    float2 guv = (in.wp.xz - u.shadowP.zw) * u.gmap.x;
    float4 g = gm.sample(gs, guv, level(0));
    bool inside = all(guv > 0.002) && all(guv < 0.998);
    float2 m = in.wp.xz * M; float px = max(length(fwidth(m)), 0.002);
    float sd = inside ? g.r * M : 1000.0;                 // metres from the road edge
    float parcel = inside ? g.b * M : 1000.0;             // metres from the nearest building plot
    float lvl = g.g;
    // A battlefield fills the screen with ground, so its noise layers are shared instead of drawn one by one.
    bool field = u.gmap.z > 0.5; float broad = 0.0, mid = 0.0, fine = 0.0;
    if (field) { broad = fbm(m * 0.011 + 40.0, 3) * 1.07; mid = fbm(m * 0.055 + 17.0, 3) * 1.07; fine = fbm(m * 0.60 + 3.0, 2) * 1.16; }
    float n1 = field ? mid * 0.72 + fine * 0.28 : fbm(m * 0.09, 4), n2 = vnoise(m * 0.9);
    int biome = int(u.gmap.w + 0.5);
    // Open land.
    int la = 25, lb = 27; float3 ca = float3(0.078, 0.096, 0.034), cb = float3(0.115, 0.095, 0.050);
    if (biome == 8) { la = 30; lb = 29; ca = float3(0.43, 0.30, 0.175); cb = float3(0.36, 0.25, 0.15); }
    else if (biome == 7) { la = 26; lb = 29; ca = float3(0.27, 0.215, 0.115); cb = float3(0.34, 0.24, 0.13); }
    else if (biome == 3 || biome == 10) { la = 26; lb = 33; ca = float3(0.17, 0.17, 0.085); cb = float3(0.24, 0.23, 0.20); }
    else if (biome == 1 || biome == 2 || biome == 0) { la = 31; lb = 31; ca = float3(0.80, 0.85, 0.92); cb = float3(0.72, 0.80, 0.90); }
    else if (biome == 9) { ca = float3(0.055, 0.115, 0.030); cb = float3(0.10, 0.075, 0.04); }
    Tex A = groundTex(la, m, li, ta, tn, s), Bt = groundTex(lb, m, li, ta, tn, s);
    A.alb = mix(float3(lum(A.alb)), A.alb, 0.62); float k = smoothstep(0.46, 0.66, n1 + (n2 - 0.5) * 0.16);
    float3 grass = ca * u.grassTint.rgb * mix(0.78, 1.22, field ? broad : fbm(m * 0.021 + 3.0, 3));
    Surf o = makeSurf(mix(grass * A.alb, cb * Bt.alb, k), N, mix(A.rough, Bt.rough, k)); float3 nt = mix(A.nt, Bt.nt, k);
    float slope = 1.0 - N.y;
    if (slope > 0.10) { Tex R = groundTex(32, m, li, ta, tn, s); float r = smoothstep(0.12, 0.30, slope + (n2 - 0.5) * 0.06); o.alb = mix(o.alb, float3(0.24, 0.22, 0.19) * R.alb, r); nt = mix(nt, R.nt, r); }
    if (u.gmap.z < 0.5 && u.water.w > 0.5) shoreSurf(o, nt, in, m, n1, n2, biome, u, li, ta, tn, s);
    if (inside && u.gmap.z < 0.5) {
        float wob = (n2 - 0.5) * 1.2 + (vnoise(m * 0.25) - 0.5) * 2.5;
        // Trodden earth or paving around the buildings.
        float paved = smoothstep(1.3, 1.9, lvl);
        float yard = 1.0 - smoothstep(0.0, mix(7.0, 5.0, paved), parcel + wob);
        Tex D = groundTex(28, m, li, ta, tn, s);
        o.alb = mix(o.alb, float3(0.20, 0.145, 0.09) * D.alb, yard * (1.0 - paved) * 0.92); nt = mix(nt, D.nt, yard * (1.0 - paved));
        Tex P = layerTex(14, m, li, ta, tn, s);
        float pv = (1.0 - smoothstep(4.2, 4.2 + px, parcel)) * paved;
        o.alb = mix(o.alb, float3(0.30, 0.285, 0.26) * P.alb * mix(0.8, 1.06, n1), pv); nt = mix(nt, P.nt, pv); o.rough = mix(o.rough, P.rough, pv);
        float sw = u.gmap.y;
        if (sd < sw + 6.0) {
            float level0 = 1.0 - smoothstep(0.35, 0.65, lvl);
            // Mud lanes with soft edges and wheel ruts.
            Tex Mu = groundTex(28, m * 0.9 + 3.0, li, ta, tn, s);
            float mud = (1.0 - smoothstep(-0.6, 1.0, sd + wob * 0.55)) * level0;
            o.alb = mix(o.alb, float3(0.23, 0.165, 0.105) * Mu.alb * mix(0.8, 1.1, n1), mud); nt = mix(nt, Mu.nt, mud);
            float hard = 1.0 - level0;
            float side = (1.0 - smoothstep(sw - px, sw + px, sd)) * hard * smoothstep(1.3, 1.7, lvl);
            Tex S = layerTex(13, m, li, ta, tn, s);
            o.alb = mix(o.alb, float3(0.34, 0.325, 0.30) * S.alb * mix(0.78, 1.05, fbm(m * 0.35, 3)), side); nt = mix(nt, S.nt, side); o.rough = mix(o.rough, S.rough, side);
            float road = (1.0 - smoothstep(-px, px, sd + (lvl < 1.5 ? wob * 0.12 : 0.0))) * hard;
            bool asp = lvl > 1.5;
            Tex Rd = asp ? layerTex(11, m, li, ta, tn, s) : layerTex(12, m, li, ta, tn, s);
            float3 rc = (asp ? float3(0.070, 0.070, 0.073) : float3(0.23, 0.215, 0.19)) * Rd.alb * mix(0.82, 1.16, fbm(m * 0.16 + 5.0, 4));
            if (asp) {
                rc *= mix(1.0, 0.72, smoothstep(0.55, 0.62, vnoise(m * 0.07 + 31.0)) * 0.55);       // repair patches
                float crack = smoothstep(0.018, 0.0, abs(fbm(m * 0.42, 4) - 0.47)); rc *= 1.0 - crack * 0.45;
                float gut = smoothstep(-0.55, -0.05, sd); rc *= 1.0 - gut * 0.35;                 // gutter
                float line = boxCov(float2(sd, 0), float2(-0.42, -1), float2(-0.33, 1), float2(px));
                rc = mix(rc, float3(0.40, 0.33, 0.12) * (0.7 + 0.4 * n2), 0.75 * line * step(0.30, n2) * step(1.9, lvl));
            }
            o.alb = mix(o.alb, rc, road); nt = mix(nt, Rd.nt, road); o.rough = mix(o.rough, asp ? 0.86 : Rd.rough, road);
        }
    }
    if (u.gmap.z > 0.5) {
        // Open country is never one even green: hollows stay lush, rises are thin and dry, and feet, hooves and wheels wear it down.
        o.alb *= mix(0.50, 0.96, smoothstep(0.28, 0.62, broad * 0.55 + mid * 0.45)) * mix(0.74, 1.14, smoothstep(0.25, 0.65, fine)) * mix(0.80, 1.14, smoothstep(0.30, 0.62, vnoise(m * 4.3 + 8.0) * 0.92));
        if (biome == 8) { float rp = sin((m.x * 0.8 + m.y * 0.45 + fbm(m * 0.13, 3) * 7.0) * 2.1); o.alb *= 0.66 + 0.07 * rp * smoothstep(0.4, 0.6, mid); nt.x += rp * 0.12; }
        if (biome > 2 && biome != 8) o.alb = mix(o.alb, o.alb * float3(1.30, 1.08, 0.72), smoothstep(0.50, 0.68, mid) * 0.65);
        float lane = fbm(float2(m.x * 0.035, m.y * 0.42) + 60.0, 2) * 1.16, worn = smoothstep(0.50, 0.66, lane * 0.7 + mid * 0.3) * (1.0 - smoothstep(1.9, 3.6, abs(in.wp.z))) * (1.0 - smoothstep(5.0, 7.5, abs(in.wp.x)));
        Tex D = groundTex(28, m, li, ta, tn, s);
        { Tex T = D; float3 tc = biome <= 2 ? float3(0.55, 0.58, 0.64) : biome == 8 ? float3(0.36, 0.25, 0.15) : float3(0.150, 0.112, 0.072); o.alb = mix(o.alb, tc * T.alb, worn * 0.62); nt = mix(nt, T.nt, worn * 0.7); }
        // Turf churned to mud where the armies meet, and a beach along the sea.
        float2 q = in.wp.xz * float2(0.30, 0.42); float churn = (1.0 - smoothstep(0.35, 1.25, length(q))) * smoothstep(0.40, 0.72, mid * 0.75 + fine * 0.28 + (n2 - 0.5) * 0.10);
        bool icy = biome <= 2; float3 mc = icy ? float3(0.50, 0.53, 0.58) : biome == 8 ? float3(0.34, 0.23, 0.135) : float3(0.165, 0.118, 0.074);
        o.alb = mix(o.alb, mc * D.alb * mix(0.60, 1.25, smoothstep(0.28, 0.66, fine * 0.6 + broad * 0.4)), churn * 0.80); nt = mix(nt, D.nt * float3(1.4, 1.4, 1), churn);
        if (u.water.w > 1.5) {
            shoreSurf(o, nt, in, m, n1, n2, biome, u, li, ta, tn, s);
        }
    }
    o.n = normalize(float3(nt.x, 0, -nt.y) + N * nt.z);
    return o;
}

// ---------------------------------------------------------------- water
float waveH(float2 p, float t) {
    float h = 0; float a = 1.0; float2 d = float2(0.8, 0.6); float f = 0.28;
    for (int i = 0; i < 6; ++i) { h += a * (1.0 - abs(sin(dot(p, d) * f + t * sqrt(f) * 1.7 + vnoise(p * f * 0.35 + float(i)) * 5.0))); d = float2(d.x * -0.42 - d.y * 0.91, d.x * 0.91 - d.y * 0.42); f *= 1.83; a *= 0.50; }
    return h;
}
float3 waterShade(VOut in, float3 V, float shadow, constant U& u) {
    float2 m = in.wp.xz * M; float t = u.params.x; float dist = length(in.wp - u.camPos.xyz) * M;
    float river = u.water.w < 1.5 ? 1.0 : 0.0;
    bool banked = in.uv.w > 0.5; float2 fm = river > 0.5 && banked ? float2(in.uv.y - t * 0.9, in.uv.z) : m;      // a river's ripples follow its bends
    float e = 0.05 + dist * 0.0016, amp = mix(0.055, 0.03, river) / (1.0 + dist * 0.004) * mix(0.12, 1.0, u.lapse.w);
    float h0 = waveH(fm, t), hx = waveH(fm + float2(e, 0), t), hz = waveH(fm + float2(0, e), t);
    float3 N = normalize(float3(-(hx - h0) / e * amp, 1.0, -(hz - h0) / e * amp));
    float edge = banked ? max(in.uv.x, 0.0) : 5.0;
    if (u.water2.w > 0.5) {
        float cr = smoothstep(0.03, 0.0, abs(fbm(m * 0.05, 4) - 0.48));
        Surf s = makeSurf(mix(float3(0.78, 0.86, 0.94), float3(0.18, 0.36, 0.46), cr * 0.7) * mix(0.85, 1.05, fbm(m * 0.2, 3)), float3(0, 1, 0), 0.35);
        float3 L = u.sunDir.xyz; return s.alb * (u.skyAmb.rgb + u.sunColor.rgb * u.sunDir.w * saturate(L.y) * shadow);
    }
    float ndv = max(dot(N, V), 0.02), fr = 0.02 + 0.98 * pow(1.0 - ndv, 5.0);
    float3 deep = mix(float3(0.006, 0.035, 0.060), float3(0.030, 0.045, 0.028), river), shal = mix(float3(0.05, 0.16, 0.16), float3(0.10, 0.10, 0.055), river);
    float3 body = mix(shal, deep, 1.0 - exp(-edge * 0.12)) * (u.skyAmb.rgb * 1.2 + u.sunColor.rgb * u.sunDir.w * saturate(u.sunDir.y) * shadow * 0.8);
    // The bed shows through where it is shallow.
    float3 bed = river > 0.5 ? float3(0.105, 0.085, 0.052) : float3(0.20, 0.185, 0.125); body = mix(body, bed * (u.skyAmb.rgb + u.sunColor.rgb * u.sunDir.w * saturate(u.sunDir.y) * shadow * 0.8), 0.62 * exp(-edge * (river > 0.5 ? 0.55 : 0.30)));
    float3 R = reflect(-V, N); R.y = abs(R.y);
    float3 c = mix(body, skyEnv(R, 0.06, u), fr);
    float3 H = normalize(u.sunDir.xyz + V);
    c += u.sunColor.rgb * u.sunDir.w * shadow * min(ggx(saturate(dot(N, H)), saturate(dot(N, u.sunDir.xyz)), ndv, 0.13), 60.0) * 0.03;
    float foam = smoothstep(2.2, 0.0, edge + sin(t * 0.6 + m.x * 0.3 + m.y * 0.2) * 0.7) * smoothstep(0.35, 0.75, fbm(m * 1.6 + t * 0.12, 4) + 0.12);
    return mix(c, float3(0.72) * (u.skyAmb.rgb + u.sunColor.rgb * u.sunDir.w * saturate(u.sunDir.y) * shadow), foam * mix(0.75, 0.16, river));
}

// ---------------------------------------------------------------- static geometry
float3 grown(float4 pos, constant U& u) {
    float3 p = pos.xyz; if (pos.w > 500.0) p.y = mix(pos.w - 1000.0, p.y, u.screen.w); return p;
}
vertex VOut sceneVS(uint vid [[vertex_id]], const device VIn* v [[buffer(0)]], constant U& u [[buffer(1)]]) {
    VIn i = v[vid]; VOut o; o.wp = grown(i.pos, u); o.position = u.viewProj * float4(o.wp, 1);
    o.n = i.normal.xyz; o.code = i.normal.w; o.color = i.color; o.uv = i.uv; return o;
}
struct DOut { float4 position [[position]]; };
vertex DOut sceneDepthVS(uint vid [[vertex_id]], const device VIn* v [[buffer(0)]], constant U& u [[buffer(1)]], constant int& casc [[buffer(4)]]) {
    DOut o; float4 p = float4(grown(v[vid].pos, u), 1); o.position = casc < 0 ? u.viewProj * p : u.shadowVP[casc] * p;
    return o;
}
// Vehicles, lamps and street furniture: one mesh, many copies.
struct PropInst { float4 posScale; float4 rot; float4 color; };
float3 propTilt(float3 p, PropInst I) { float s = I.rot.z, c = sqrt(1 - s * s); return float3(p.x, p.y * c + p.z * s, p.z * c - p.y * s); }
float3 propPos(float3 p, PropInst I) { p = propTilt(p, I); return float3(p.x * I.rot.x + p.z * I.rot.y, p.y, -p.x * I.rot.y + p.z * I.rot.x) * I.posScale.w + I.posScale.xyz; }
vertex VOut propVS(uint vid [[vertex_id]], uint iid [[instance_id]], const device VIn* v [[buffer(0)]], constant U& u [[buffer(1)]], const device PropInst* in [[buffer(3)]]) {
    VIn i = v[vid]; PropInst I = in[iid]; VOut o; o.wp = propPos(i.pos.xyz, I); o.position = u.viewProj * float4(o.wp, 1);
    float3 n = propTilt(i.normal.xyz, I); o.n = float3(n.x * I.rot.x + n.z * I.rot.y, n.y, -n.x * I.rot.y + n.z * I.rot.x); o.code = i.normal.w;
    o.color = i.color.a < -1.5 ? float4(I.color.rgb, 0) : i.color; o.uv = float4(i.pos.xyz * I.posScale.w, 1.0 + i.uv.z);
    // The same sculpture cut in stone (-3) or cast in bronze (-4): the paint only leaves a little light and dark.
    if (I.color.a < -2.5) { bool cast = I.color.a < -3.5; float l = sqrt(dot(i.color.rgb, float3(0.3, 0.55, 0.15))); o.color = float4(I.color.rgb * (cast ? 0.75 + 0.4 * l : 0.72 + 0.45 * l), 0); o.code = cast ? 69.0 : 9.0; }
    else if (I.color.a > 0.5 && i.color.a > -1.5 && i.normal.w == 68.0 && I.rot.w > 0.5) o.color.rgb *= 0.78;
    return o;
}
vertex DOut propDepthVS(uint vid [[vertex_id]], uint iid [[instance_id]], const device VIn* v [[buffer(0)]], constant U& u [[buffer(1)]], const device PropInst* in [[buffer(3)]], constant int& casc [[buffer(4)]]) {
    DOut o; float4 p = float4(propPos(v[vid].pos.xyz, in[iid]), 1); o.position = casc < 0 ? u.viewProj * p : u.shadowVP[casc] * p; return o;
}
// Cars and aircraft of `vehicles.bin`: twelve bytes a corner, its look and its moving part looked up in tables.
struct FV { packed_ushort3 p; uchar look, part; packed_char3 n; uchar spare; };
float3 fleetPos(FV v, const device PropInst* in, uint iid, constant float4* parts, float4 place, float t, thread float3& n) {
    PropInst I = in[iid]; float3 p = place.xyz + float3(v.p) * place.w; n = float3(v.n) / 127.0; float4 q = parts[v.part];
    if (q.x == 1.0) { if (I.rot.w > 1.5) p = float3(0, 2, 0); }                     // wheels drawn up in flight
    else if (q.x == 2.0) { if (I.rot.w > 0.5) { float a = t * 31.0, s = sin(a), c = cos(a); p.xy = q.yz + float2((p.x - q.y) * c - (p.y - q.z) * s, (p.x - q.y) * s + (p.y - q.z) * c); n.xy = float2(n.x * c - n.y * s, n.x * s + n.y * c); } }      // airscrews and fans
    else if (q.x == 3.0) { float a = fmod((I.posScale.x * I.rot.y + I.posScale.z * I.rot.x) / (I.posScale.w * q.z), 6.2831853), s = sin(a), c = cos(a); float2 d = p.yz - q.zw; p.yz = q.zw + float2(d.x * c - d.y * s, d.x * s + d.y * c); n.yz = float2(n.y * c - n.z * s, n.y * s + n.z * c); }      // wheels roll with the road
    return p;
}
vertex VOut fleetVS(uint vid [[vertex_id]], uint iid [[instance_id]], const device FV* v [[buffer(0)]], constant U& u [[buffer(1)]], constant float4* looks [[buffer(2)]], const device PropInst* in [[buffer(3)]], constant float4* parts [[buffer(5)]], constant float4& place [[buffer(6)]]) {
    FV i = v[vid]; PropInst I = in[iid]; VOut o; float3 n, p = fleetPos(i, in, iid, parts, place, u.params.x, n); o.wp = propPos(p, I); o.position = u.viewProj * float4(o.wp, 1);
    n = propTilt(n, I); o.n = float3(n.x * I.rot.x + n.z * I.rot.y, n.y, -n.x * I.rot.y + n.z * I.rot.x); float4 c = looks[i.look * 2]; o.code = looks[i.look * 2 + 1].x; o.color = c.a < -1.5 ? float4(I.color.rgb, 0) : c; o.uv = float4(p * I.posScale.w, 1.0); return o;
}
vertex DOut fleetDepthVS(uint vid [[vertex_id]], uint iid [[instance_id]], const device FV* v [[buffer(0)]], constant U& u [[buffer(1)]], const device PropInst* in [[buffer(3)]], constant int& casc [[buffer(4)]], constant float4* parts [[buffer(5)]], constant float4& place [[buffer(6)]]) {
    DOut o; float3 n; float4 p = float4(propPos(fleetPos(v[vid], in, iid, parts, place, u.params.x, n), in[iid]), 1); o.position = casc < 0 ? u.viewProj * p : u.shadowVP[casc] * p; return o;
}
// Weapons, armour, engines of war, ships and aircraft: metres in their own frame, placed by a full matrix.
struct ItemInst { float4x4 m; float4 color; float4 misc; };          // misc: charred, flutter, phase
float3 itemPos(float3 p, ItemInst I, float t) { if (I.misc.y > 0) { float k = p.z * I.misc.y; p.x += sin(p.z * 3.4 - t * 7.0 + I.misc.z + p.y * 0.8) * 0.13 * k; p.y -= p.z * p.z * 0.05; } return p; }
vertex VOut itemVS(uint vid [[vertex_id]], uint iid [[instance_id]], const device VIn* v [[buffer(0)]], constant U& u [[buffer(1)]], const device ItemInst* in [[buffer(3)]]) {
    VIn i = v[vid]; ItemInst I = in[iid]; VOut o; float3 p = itemPos(i.pos.xyz, I, u.params.x); o.wp = (I.m * float4(p, 1)).xyz; o.position = u.viewProj * float4(o.wp, 1);
    float3 n = i.normal.xyz; if (I.misc.y > 0) n = normalize(n + float3(0, 0, -n.x) * cos(p.z * 3.4 - u.params.x * 7.0 + I.misc.z + p.y * 0.8) * 0.42 * I.misc.y);
    o.n = normalize((I.m * float4(n, 0)).xyz); o.code = i.normal.w + (I.misc.w > 0 ? 131072.0 * I.misc.w : 0.0); o.color = i.color.a < -1.5 ? float4(I.color.rgb, 0) : i.color; o.color = mix(o.color, float4(0.018, 0.016, 0.015, 0), I.misc.x); o.uv = float4(i.pos.xyz / M, 1.0 + i.uv.z); return o;
}
vertex DOut itemDepthVS(uint vid [[vertex_id]], uint iid [[instance_id]], const device VIn* v [[buffer(0)]], constant U& u [[buffer(1)]], const device ItemInst* in [[buffer(3)]], constant int& casc [[buffer(4)]]) {
    DOut o; float4 p = in[iid].m * float4(itemPos(v[vid].pos.xyz, in[iid], u.params.x), 1); o.position = casc < 0 ? u.viewProj * p : u.shadowVP[casc] * p; return o;
}
float aoAt(float4 pos, constant U& u, texture2d<float> ao) {
    constexpr sampler s(filter::linear, address::clamp_to_edge); return ao.sample(s, pos.xy / u.screen.xy).r;
}
void weather(thread Surf& s, float3 wp, float up, constant U& u) {
    float2 m = wp.xz * M;
    if (u.light.z > 0.01) {
        float w = u.light.z * smoothstep(0.2, 0.9, up);
        float pud = smoothstep(0.52, 0.62, fbm(m * 0.22, 4)) * smoothstep(0.97, 0.995, up) * u.light.z;
        s.alb *= 1.0 - 0.45 * w; s.rough = mix(s.rough, 0.28, w * 0.7); s.rough = mix(s.rough, 0.04, pud);
        float rp = sin(u.params.x * 9.0 + h21(floor(m * 3.0)) * 50.0) * 0.03 * u.lapse.w; s.n = normalize(mix(s.n, normalize(float3(rp, 1, -rp)), pud));
    }
    if (u.light.w > 0.01) {
        float c = smoothstep(0.80 - u.light.w * 0.55, 0.98, up + (fbm(m * 0.5, 3) - 0.5) * 0.30 - (1.0 - u.light.w) * 0.25);
        s.alb = mix(s.alb, float3(0.56, 0.59, 0.645), c * saturate(u.light.w * 1.15)); s.rough = mix(s.rough, 0.75, c); s.metal *= 1.0 - c; s.coat *= 1.0 - c;
    }
}
float3 bumpN(float3 N, float3 wp, float2 uv, float2 t);
/// The fine relief of skin: small uneven cushions with creases between them. Which way it slopes (xy) and how deep the crease is (z).
float3 creases(float2 p) {
    float2 i = floor(p), f = p - i; float a = 9.0, b = 9.0; float2 da = 0, db = 0;
    for (int y = -1; y <= 1; ++y) for (int x = -1; x <= 1; ++x) { float2 c = float2(x, y), h = i + c; h = fract(sin(float2(dot(h, float2(127.1, 311.7)), dot(h, float2(269.5, 183.3)))) * 43758.545); float2 d = c + 0.15 + 0.7 * h - f; float l = dot(d, d); if (l < a) { b = a; db = da; a = l; da = d; } else if (l < b) { b = l; db = d; } }
    float e = sqrt(b) - sqrt(a), k = 1.0 - smoothstep(0.0, 0.30, e); return float3(normalize(db - da + 1e-5) * k, k);
}
fragment float4 sceneFS(VOut in [[stage_in]], bool front [[front_facing]], constant U& u [[buffer(0)]], constant LayerInfo* li [[buffer(1)]],
                        texture2d_array<float> ta [[texture(0)]], texture2d_array<float> tn [[texture(1)]],
                        depth2d_array<float> sm [[texture(2)]], texture2d<float> gm [[texture(3)]], texture2d<float> aoT [[texture(4)]],
                        sampler s [[sampler(0)]], sampler ss [[sampler(1)]]) {
    float3 V = normalize(u.camPos.xyz - in.wp);
    int code = int(in.code + 0.5), mat = code & 127, style = (code >> 7) & 15, wall = (code >> 11) & 63;
    float3 N = normalize(in.n);
    float3 G = normalize(cross(dfdx(in.wp), dfdy(in.wp))); if (dot(G, N) < 0) G = -G;
    float shadow = shadowAt(in.wp, N, u, sm, ss);
    if (mat == 67) return float4(fogged(waterShade(in, V, shadow, u), in.wp, u), 1);
    Surf o;
    if (mat == 70) o = groundSurf(in, N, u, li, ta, tn, gm, s);
    else if (mat == 66) o = facadeSurf(in, N, V, style, wall, u, li, ta, tn, s);
    else if (mat < 64) {
        // Things that move carry their texture with them; boards run along their sides.
        bool prop = in.uv.w > 0.9; float3 lp = prop ? in.uv.xyz : in.wp, Gl = prop ? normalize(cross(dfdx(lp), dfdy(lp))) : G;
        float2 uv; float3 T, B; planar(lp, Gl, uv, T, B); if (prop && (in.uv.w > 2.5 || (in.uv.w > 1.5 && abs(Gl.x) > 0.5))) uv = uv.yx;
        Tex t = layerTex(mat, uv, li, ta, tn, s);
        float w = fbm(uv * 0.35, 3);
        o = makeSurf(in.color.rgb * t.alb * mix(0.80, 1.10, w), prop ? bumpN(N, in.wp, uv, t.nt.xy) : normalize(T * t.nt.x + B * t.nt.y + N * t.nt.z), t.rough);
        o.metal = li[mat].a.w; o.emis = in.color.rgb * max(in.color.a, 0.0) * u.light.x * 1.5;
    } else {
        o = makeSurf(in.color.rgb, N, 0.55);
        if (mat == 64) { o.alb = in.color.rgb * 0.18; o.rough = 0.05; o.coat = 1; o.emis = in.color.rgb * max(in.color.a, 0.0) * u.light.x * 1.2; }
        else if (mat == 65) { o.emis = in.color.rgb * in.color.a * (0.10 + 2.6 * u.light.x); }
        else if (mat == 69) { o.metal = 0.9; o.rough = 0.35; }
        else if (mat == 71) { float2 m = in.wp.xz * M; float wear = smoothstep(0.30, 0.55, fbm(m * 1.7, 4)); o.alb = mix(float3(0.075), in.color.rgb, wear); o.rough = 0.7; }
        else if (mat == 72) { float2 uv; float3 T, B; planar(in.wp, G, uv, T, B); float f = fbm(uv * 5.0, 4); o.alb *= 0.35 + 1.3 * f; o.rough = 0.85; o.trans = o.alb * 0.4; o.n = normalize(N + (float3(vnoise(uv * 9.0), vnoise(uv * 9.0 + 7.0), vnoise(uv * 9.0 + 13.0)) - 0.5) * 1.1); }
        else if (mat == 74) { float2 m = in.wp.xz * M; float t = u.params.x * 0.6; o.rough = 0.17; o.alb *= 0.7 + 0.6 * fbm(m * 0.35, 3); o.n = normalize(float3(vnoise(m * 2.3 + t) - 0.5, 14.0, vnoise(m * 2.3 + 40.0 - t) - 0.5)); }      // shallow muddy water
        else if (mat == 75) {      // the coat of an animal: hair lying back along the body, darker along the spine, dusty below
            float3 q = in.uv.xyz * M; float px = length(fwidth(q)), fine = saturate(1.3 - px * 90.0), mid = saturate(1.3 - px * 14.0); float a = q.y * 1.0 + q.x * 0.8;
            float hair = fbm(float2(q.z * 75.0 + a * 40.0, a * 150.0 - q.z * 12.0), 3) - 0.45, tuft = fbm(float2(q.z * 21.0 + q.x * 9.0 + 3.0, a * 27.0), 4) - 0.45, patch = fbm(q.zy * 2.3 + q.x * 1.7 + 11.0, 3) - 0.45;
            o.alb *= clamp(1.0 + 0.9 * hair * fine + 0.45 * tuft * mid + 0.55 * patch, 0.35, 1.7) * mix(1.12, 0.80, saturate(N.y * 0.6 + 0.3)); o.alb = mix(o.alb, float3(0.150, 0.112, 0.074), smoothstep(0.45, 0.0, q.y + patch * 0.4) * 0.22 * step(0.0, q.y));
            o.n = normalize(N + float3(hair * 0.45 * fine + tuft * 0.3 * mid, tuft * 0.2 * mid, hair * 0.35 * fine)); o.rough = 0.72; o.emis = o.alb * pow(1.0 - saturate(dot(N, V)), 3.0) * u.skyAmb.rgb * 0.45;
        }
        else if (mat == 73) { o.rough = 0.38; o.metal = 0.25; o.coat = 1; }
        else if (mat == 68) { float2 uv; float3 T, B; planar(in.wp, G, uv, T, B); o.alb *= mix(0.85, 1.08, fbm(uv * 1.3, 3)); o.rough = 0.6; }
    }
    if ((code >> 17) > 0) {      // vehicles in the field: blotched paint, dust on the flanks and caked mud lower down
        int k = code >> 17; float3 q = in.uv.xyz * M; q.y += k > 2 ? 1.5 : 0.0; float f = fbm(q.xz * 1.3 + q.y * 1.7, 4), g = fbm(q.zy * 3.1 + q.x * 2.3 + 9.0, 4);
        if (mat == 68) { if (k == 2 || k == 4) o.alb = mix(o.alb, o.alb * float3(0.50, 0.45, 0.42), smoothstep(0.49, 0.53, fbm(q.xz * 0.55 + q.y * 0.8 + 4.0, 3)) * 0.85); o.alb *= 0.72 + 0.56 * g; o.rough = 0.62 + 0.25 * f;
            // Welded plates, rows of bolts, chipped edges and streaks of rust and dust.
            float3 Q = in.uv.xyz * M, gl = normalize(cross(dfdx(Q), dfdy(Q)) + 1e-9); float2 e = abs(gl.y) > 0.62 ? Q.xz : abs(gl.x) > 0.55 ? Q.zy : Q.xy; float2 w = max(fwidth(e), 1e-4); float vis = saturate(1.6 - max(w.x, w.y) * 55.0);
            if (vis > 0.01) {
                float2 cell = float2(1.24, 0.58), c = (fract(e / cell + float2(0.31, 0.17)) - 0.5) * cell, d = cell * 0.5 - abs(c); float l = min(d.x, d.y), seam = 1.0 - smoothstep(0.006, 0.010 + w.x, l), lip = (1.0 - smoothstep(0.012, 0.034, l)) * (1.0 - seam);
                float2 b = float2(fract(e.x / 0.155) - 0.5, fract(e.y / 0.145) - 0.5) * float2(0.155, 0.145); float bolt = (abs(d.y - 0.045) < 0.02 ? 1.0 - smoothstep(0.013, 0.016 + w.x, length(float2(b.x, d.y - 0.045))) : 0.0) + (abs(d.x - 0.045) < 0.02 ? 1.0 - smoothstep(0.013, 0.016 + w.x, length(float2(d.x - 0.045, b.y))) : 0.0);
                float chip = smoothstep(0.60, 0.70, fbm(e * 9.0 + 3.0, 3) + lip * 0.16), run = smoothstep(0.55, 0.85, vnoise(float2(e.x * 13.0, e.y * 0.9))) * 0.30 * step(abs(gl.y), 0.62);
                o.alb *= 1.0 - vis * (0.62 * seam + 0.35 * saturate(bolt) * step(b.y, 0.0) + run); o.alb = mix(o.alb, float3(0.10, 0.058, 0.036), chip * vis * 0.75); o.alb += o.alb * lip * vis * 0.28; o.rough = mix(o.rough, 0.5, chip * vis);
            } }
        float mud = smoothstep(1.7, 0.25, q.y + (f - 0.5) * 1.6) * 0.72 + 0.12 * smoothstep(0.4, 0.7, g); o.alb = mix(o.alb, float3(0.150, 0.112, 0.074) * (0.7 + 0.6 * g), mud); o.rough = mix(o.rough, 0.95, mud); o.metal *= 1.0 - mud;
    }
    else if (u.gmap.z > 0.5 && mat != 70 && in.uv.w > 0.9) {      // arms and gear that have been used: dull metal, stains and dust
        float3 q = in.uv.xyz * M; float g = fbm(q.xy * 7.0 + q.z * 5.0, 4), h = fbm(q.zy * 19.0 + q.x * 11.0 + 5.0, 3), k = smoothstep(0.32, 0.64, g) * 0.68;
        o.rough = clamp(o.rough + 0.10 + 0.30 * (g - 0.35) + 0.15 * h, 0.12, 1.0); o.alb = mix(o.alb, float3(0.120, 0.090, 0.060) * (0.6 + 0.9 * h), k); o.metal *= 1.0 - k * 0.8; o.alb *= 0.80 + 0.36 * h;
    }
    if (mat != 66 || in.n.y > 0.4) weather(o, in.wp, N.y, u);
    return float4(fogged(shade(o, in.wp, V, shadow, aoAt(in.position, u, aoT), u, gm), in.wp, u), 1);
}

// ---------------------------------------------------------------- people
struct PV { packed_float3 p; packed_float3 n; packed_float2 uv; uint j; uint w; uint m; };
struct PInst { float4x4 model; float4 skin; float4 hair; float4 cloth; float4 cloth2; float4 anim; float4 cover; float4 legs; float4 age; };
// Hair goes grey strand by strand, then white.
float3 greyed(float3 c, float fine, float2 uv, float4 age) { float k = saturate(age.x * 1.7 - 0.7 * vnoise(uv * float2(520.0, 40.0) + age.z)); return mix(c, float3(0.70, 0.69, 0.665) * clamp(pow(max(fine, 0.002), 0.22) * 1.05, 0.42, 0.95), k); }
struct POut { float4 position [[position]]; float3 wp; float3 n; float2 uv; float3 lp; uint m [[flat]]; uint i [[flat]]; };
float3x4 boneAt(const device packed_float4* pal, uint f, uint b, uint nb) {
    uint k = (f * nb + b) * 3; return float3x4(float4(pal[k]), float4(pal[k + 1]), float4(pal[k + 2]));
}
void skinIt(PV v, PInst I, const device packed_float4* pal, uint nb, thread float3& p, thread float3& n) {
    float3 P = float3(v.p), Nn = float3(v.n); p = 0; n = 0; float4 w = unpack_unorm4x8_to_float(v.w);
    uint f0 = uint(I.anim.x), f1 = uint(I.anim.y);
    for (int k = 0; k < 4; ++k) {
        if (w[k] < 0.002) continue; uint b = (v.j >> (8 * k)) & 255;
        float3x4 A = boneAt(pal, f0, b, nb), B = boneAt(pal, f1, b, nb); float t = I.anim.z;
        float4 r0 = mix(A[0], B[0], t), r1 = mix(A[1], B[1], t), r2 = mix(A[2], B[2], t);
        p += w[k] * float3(dot(r0, float4(P, 1)), dot(r1, float4(P, 1)), dot(r2, float4(P, 1)));
        n += w[k] * float3(dot(r0.xyz, Nn), dot(r1.xyz, Nn), dot(r2.xyz, Nn));
    }
}
/// Hose, stockings and bare legs: what the scan wears as loose trousers is drawn in to the leg (legs = knee x, knee z, ankle x, knee height).
void hose(thread PV& v, PInst I) {
    if (I.legs.w <= 0.0 || v.m != 0) return; float K = I.legs.w; float3 p = float3(v.p); if (p.y < 0.065 || p.y > K * 1.42 || abs(p.x) > 0.34) return;
    float t = saturate((p.y - 0.08) / (K - 0.08)), k = K / 0.5; float2 c = float2(mix(I.legs.z, I.legs.x, t) * (p.x < 0.0 ? -1.0 : 1.0), I.legs.y - 0.040 * k * (1.0 - t)), d = p.xz - c; float r = length(d);
    float want = p.y < K ? 0.036 + 0.022 * smoothstep(0.05, 0.62, t) - 0.006 * smoothstep(0.70, 1.0, t) : 0.052 + 0.10 * (p.y - K); want *= k; float s = smoothstep(0.065, 0.10, p.y) * (1.0 - smoothstep(K * 1.15, K * 1.42, p.y));
    if (r > want) { p.xz = c + d / r * mix(r, want + (r - want) * 0.10, s); v.p = packed_float3(p); }
}
/// Where a scanned neck ends and the bare body begins: how far a point is above the cut. Long hair, which hangs further out, is no part of it.
bool neckAt(float3 p, PInst I, thread float& up) {
    up = p.y - floor(I.age.w) * 0.001 - (fract(I.age.w) * 2.0 - 1.0) * p.z; if (I.age.w <= 1.0) return false; if (I.cover.w > -9.5) return true;
    float k = floor((5.0 - I.cover.w) / 10.0); return length(float2(p.x, p.z - I.cover.w - k * 10.0)) < k * 0.001;
}
/// Parts of the scan well inside period clothes are not drawn at all.
bool unseen(PV v, PInst I, float spare) { float up; if (v.m == 1 && neckAt(float3(v.p), I, up) && up < -spare) return true; return (v.m == 0 && I.cover.x > 0.0 && v.p[1] > I.cover.x + 0.06 && abs(v.p[0]) < I.cover.y - 0.04) || (v.m == 2 && I.cover.z > 0.0 && I.cover.z < 0.5 && v.p[1] > I.cover.z + 0.05); }
vertex POut personVS(uint vid [[vertex_id]], uint iid [[instance_id]], const device PV* v [[buffer(0)]], constant U& u [[buffer(1)]],
                     const device packed_float4* pal [[buffer(2)]], const device PInst* in [[buffer(3)]], constant uint& nb [[buffer(5)]]) {
    PV i = v[vid]; PInst I = in[iid]; float3 p, n; hose(i, I); skinIt(i, I, pal, nb, p, n);
    POut o; float4 w = I.model * float4(p, 1); o.wp = w.xyz; o.position = u.viewProj * w; o.n = (I.model * float4(n, 0)).xyz; o.uv = float2(i.uv); o.m = i.m; o.i = iid; o.lp = float3(i.p); if (unseen(i, I, 0.012)) o.position = float4(NAN); return o;
}
struct PDOut { float4 position [[position]]; float2 uv; };
vertex PDOut personDepthVS(uint vid [[vertex_id]], uint iid [[instance_id]], const device PV* v [[buffer(0)]], constant U& u [[buffer(1)]],
                          const device packed_float4* pal [[buffer(2)]], const device PInst* in [[buffer(3)]], constant int& casc [[buffer(4)]], constant uint& nb [[buffer(5)]]) {
    PV i = v[vid]; PInst I = in[iid]; float3 p, n; hose(i, I); skinIt(i, I, pal, nb, p, n);
    PDOut o; float4 w = I.model * float4(p, 1); o.position = casc < 0 ? u.viewProj * w : u.shadowVP[casc] * w; o.uv = float2(i.uv); if (unseen(i, I, casc < 0 ? 0.012 : 0.0)) o.position = float4(NAN); return o;
}
float3 bumpN(float3 N, float3 wp, float2 uv, float2 t) {
    float3 dx = dfdx(wp), dy = dfdy(wp); float2 ux = dfdx(uv), uy = dfdy(uv);
    float3 a = cross(dy, N), b = cross(N, dx); float3 T = a * ux.x + b * uy.x, B = a * ux.y + b * uy.y;
    float k = rsqrt(max(max(dot(T, T), dot(B, B)), 1e-20)); return normalize(T * k * t.x - B * k * t.y + N);
}
fragment float4 personFS(POut in [[stage_in]], bool front [[front_facing]], constant U& u [[buffer(0)]], constant LayerInfo* li [[buffer(1)]], const device PInst* inst [[buffer(3)]],
                         texture2d<float> body [[texture(5)]], texture2d<float> bodyN [[texture(6)]], texture2d<float> head [[texture(7)]], texture2d<float> headN [[texture(8)]], texture2d<float> hair [[texture(9)]], texture2d<float> bareT [[texture(12)]],
                         texture2d_array<float> ta [[texture(0)]], texture2d_array<float> tn [[texture(1)]],
                         depth2d_array<float> sm [[texture(2)]], texture2d<float> gm [[texture(3)]], texture2d<float> aoT [[texture(4)]],
                         sampler s [[sampler(0)]], sampler ss [[sampler(1)]]) {
    PInst I = inst[in.i]; float3 V = normalize(u.camPos.xyz - in.wp), N = normalize(in.n); if (in.m == 2 && !front) N = -N;
    float3 L = u.sunDir.xyz; float alpha = 1.0, skinK = 0.0; Surf o;
    float dist = length(u.camPos.xyz - in.wp) * M;
    // What is under period clothes, a hat or a hood is not there to poke through.
    if (in.m == 0 && I.cover.x > 0.0 && in.lp.y > I.cover.x && abs(in.lp.x) < I.cover.y) discard_fragment();
    if (I.cover.z > 0.0 && ((in.m == 2 && in.lp.y > I.cover.z) || (in.m == 1 && I.cover.z > 0.5 && in.lp.y > I.cover.z + 0.035) || (in.m == 1 && in.lp.z < I.cover.w))) discard_fragment();
    float neckUp; bool onNeck = in.m == 1 && neckAt(in.lp, I, neckUp); if (onNeck && neckUp < 0.0) discard_fragment();      // below this the neck belongs to the bare body
    if (in.m >= 40) {      // beards: 40 the body of hair, 41 the tufts that stand out of it
        bool tuft = in.m == 41; float thick = tuft ? 1.0 : saturate(length(in.n) / max(length(I.model[0].xyz), 1e-6)), near = 1.0 - smoothstep(1.5, 9.0, dist); if (dot(N, V) < 0.0 && tuft) N = normalize(N - 2.0 * dot(N, V) * V * 0.6);
        // Hairs lie side by side: fine across, long down.
        float2 q = tuft ? float2(in.uv.x * 91.0, in.uv.y * 2.0) : float2((in.uv.x - 0.5) * 620.0 + fbm(in.uv * 60.0, 2) * 5.0, in.uv.y * 95.0); float h = vnoise(q) * 0.55 + vnoise(q * float2(2.3, 1.4) + 5.0) * 0.45, own = tuft ? fract(in.uv.x * 57.3) : vnoise(q * 0.31 + 3.0);
        alpha = tuft ? 1.0 : smoothstep(0.16, 0.62, thick + (h - 0.5) * 0.55); if (alpha < 0.03) discard_fragment();
        float3 c = I.cloth.rgb * (tuft ? mix(0.75, 1.30, in.uv.y) * (0.70 + 0.75 * own) : mix(1.0, 0.45 + 1.1 * h, 0.35 + 0.65 * near)); c.r *= 1.0 + 0.25 * own;      // often redder than the hair of the head
        float grey = saturate(I.age.x * 1.9 - 0.75 * own); c = mix(c, float3(0.56, 0.545, 0.52) * (0.55 + 0.6 * (tuft ? 0.5 + 0.4 * in.uv.y : h)), grey);
        if (!tuft) N = normalize(N + (float3(h, vnoise(q + 7.0), vnoise(q + 13.0)) - 0.5) * 0.55 * near);
        o = makeSurf(c, N, 0.58); o.trans = c * 0.25;
    } else if (in.m >= 4) {      // period clothes: cloth, fur, straw and felt
        uint slot = in.m - 4; if (dot(N, V) < 0.0) N = -N;
        float4 c = slot == 0 ? I.cloth : slot == 1 ? I.cloth2 : slot == 2 ? I.skin : slot == 4 ? float4(I.hair.rgb * 0.22, 0.0) : slot == 5 ? I.age : slot == 6 ? I.cover : slot == 7 ? I.legs : I.hair; int kind = int(c.w + 0.5); float seed = I.cloth.r * 91.0 + I.cloth2.g * 57.0;
        float near = 1.0 - smoothstep(9.0, 26.0, dist), w1 = fbm(in.uv * float2(9.0, 3.2) + seed, 3), w2 = fbm(in.uv * float2(26.0, 9.0) + seed, 2);
        float3 col = c.rgb; float rough = 0.86;
        if (kind == 9) {      // bare skin: uneven in colour, redder where it is thin, with pores and fine lines close by
            skinK = 1.0; float2 q = float2(in.lp.x + in.lp.z * 0.6, in.lp.y + in.lp.z * 0.4); float blot = fbm(q * 11.0 + seed, 4), fine = fbm(float2(q.x * 0.8 - q.y * 0.6, q.x * 0.6 + q.y * 0.8) * 46.0, 3), fade = 1.0 - smoothstep(4.0, 16.0, dist);
            bool own = in.uv.x >= 0.0; float3 m = own ? bareT.sample(s, in.uv).rgb : float3(0.7071); m = m * m * 2.0; col *= mix(float3(1), m, 0.85) * (0.94 + 0.12 * blot); col *= 1.0 + (fine - 0.5) * 0.08 * fade;
            if (!own) col = mix(col, col * float3(1.10, 0.90, 0.86), smoothstep(0.45, 0.75, fbm(q * 6.0 + seed + 9.0, 3)) * 0.6);
            // Pores and the small hills that the map shows: darker spots lie deeper.
            float h0 = lum(m), dx = own ? lum(pow(bareT.sample(s, in.uv + float2(0.0007, 0)).rgb, 2.0)) * 2.0 - h0 : 0.0, dy = own ? lum(pow(bareT.sample(s, in.uv + float2(0, 0.0007)).rgb, 2.0)) * 2.0 - h0 : 0.0, sharp = 0.0; float3 cr = 0;
            if (own && fade > 0.0) { float2 g = in.uv * 1150.0 + (float2(vnoise(in.uv * 60.0), vnoise(in.uv * 60.0 + 7.0)) - 0.5) * 2.0; sharp = saturate(1.5 - length(fwidth(g)) * 1.6); if (sharp > 0.0) cr = creases(g) * sharp; }
            col *= 1.0 - 0.05 * cr.z; rough = 0.47 + 0.12 * blot + 0.10 * cr.z; N = bumpN(N, in.wp, in.uv, cr.xy * 0.11 - float2(dx, dy) * 1.6 * fade);
        }
        else if (kind == 1) col *= mix(0.55, 1.0, smoothstep(0.35, 0.45, abs(fract(in.uv.x * 14.0) - 0.5)));                       // stripes
        else if (kind == 2) { float2 q = abs(fract(in.uv * 9.0) - 0.5); float a = step(0.30, q.x), b = step(0.30, q.y); col *= 0.55 + 0.28 * a + 0.28 * b; col = mix(col, col.bgr * 1.2, 0.35 * step(0.46, max(q.x, q.y))); }   // checks
        if (kind != 9) N = bumpN(N, in.wp, in.uv, float2(w1 - 0.45, w2 - 0.38) * (kind == 0 || kind == 1 || kind == 2 ? 0.55 : 0.12));
        if (kind == 3) {      // fur and hide
            float2 q = in.uv * float2(230.0, 46.0); q.x += fbm(in.uv * 16.0, 2) * 6.0; float h = vnoise(q) * 0.6 + vnoise(q * 2.3) * 0.4, big = fbm(in.uv * 7.0 + seed, 3); col *= mix(1.0, 0.35 + 1.25 * h, 0.35 + 0.65 * near) * (0.55 + 0.95 * big); N = normalize(N + (float3(h, vnoise(q + 7.0), vnoise(q + 13.0)) - 0.5) * 0.7 * near); rough = 0.95;
        } else if (kind == 5) { float2 q = in.uv * float2(60.0, 210.0); col *= mix(1.0, 0.62 + 0.62 * vnoise(q) , 0.3 + 0.7 * near) * (0.9 + 0.2 * w1); rough = 0.75; }      // straw
        else if (kind == 6) { col *= 0.88 + 0.24 * vnoise(in.uv * 300.0); rough = 0.92; }                                              // felt
        else if (kind == 4) {      // umbrella cloth, wet and stretched tight: beads of water run down it
            float2 q = in.uv * float2(120.0, 210.0); float b = near * u.light.z * smoothstep(0.66, 0.80, vnoise(q)); N = normalize(N + (float3(vnoise(q + 0.4), vnoise(q + 9.4), vnoise(q + 17.4)) - 0.5) * 0.9 * b); col *= 0.92 + 0.16 * w1; rough = mix(0.48, 0.16, b);
        } else if (kind == 10) { rough = 0.30; col *= 0.80 + 0.40 * vnoise(in.uv * float2(300.0, 9.0)); }      // polished wood and metal
        else if (kind == 7) { rough = 0.42; if (slot == 0) { float side = smoothstep(0.118, 0.124, abs(in.lp.x) + 0.018 * sin(in.lp.y * 7.0)); col = mix(col, I.cloth2.rgb, side); float seam = 1.0 - smoothstep(0.0015, 0.0035, abs(abs(in.lp.x) + 0.018 * sin(in.lp.y * 7.0) - 0.121)); col = mix(col, I.skin.rgb, seam * 0.8 * near); col *= 0.94 + 0.12 * vnoise(in.uv * 260.0); } }                                                                                          // technical fabric
        else if (kind != 9) {
            float3 f = ta.sample(s, in.uv * 3.4, 36).rgb / max(li[36].avg.rgb, 0.02); col *= mix(float3(1), f, 0.75) * (0.80 + 0.42 * w1);
            if (dist < 25.0) { float2 w = tn.sample(s, in.uv * 17.0, 36).xy * 2.0 - 1.0; N = normalize(mix(N, bumpN(N, in.wp, in.uv, w * 0.35), near)); }
            // Hems pick up the dust of the street.
            col = mix(col, float3(0.13, 0.10, 0.07), 0.45 * smoothstep(0.34, 0.03, in.lp.y + (w1 - 0.5) * 0.25));
        }
        o = makeSurf(col, N, rough); o.trans = col * (kind == 4 ? 0.45 : 0.10); if (kind == 8) { o.emis = c.rgb * (0.25 + 1.4 * u.light.x); o.rough = 0.3; }
        o.emis += col * pow(1.0 - saturate(dot(N, V)), 4.0) * u.skyAmb.rgb * (kind == 3 ? 0.55 : (kind == 9 ? 0.0 : 0.30));
    } else if (in.m == 2) {
        float4 h = hair.sample(s, in.uv); alpha = saturate((h.a - 0.42) / max(fwidth(h.a), 0.0001) + 0.5); if (alpha < 0.02) discard_fragment();
        o = makeSurf(greyed(min(h.rgb * I.hair.rgb, 0.62), lum(h.rgb), in.uv, I.age), N, 0.55); o.trans = o.alb * 0.35 * saturate(1.0 - lum(o.alb) * 3.0);
    } else if (in.m == 0) {
        float3 a = body.sample(s, in.uv).rgb; float3 nn = bodyN.sample(s, in.uv).rgb; skinK = smoothstep(0.35, 0.65, nn.z);
        if (I.cover.x > 0.0 && (int(I.cloth.w * 0.5) & 8) != 0 && abs(in.lp.x) > 0.40 && max(a.g, a.b) > a.r * 0.92) { a = float3(1.42, 0.92, 0.70) * I.skin.w; skinK = 1.0; }      // no surgeon's gloves
        if (I.cover.x > 0.0 && (int(I.cloth.w * 0.5) & 16) != 0 && abs(in.lp.x) > 0.25 && in.lp.y > 0.12 && skinK < 0.5) discard_fragment();      // no shirt cuffs on bare arms; the legs stay
        float3 cl = a;
        float3 dyeC = in.lp.y > I.cloth2.w ? I.cloth.rgb : I.cloth2.rgb; int bits = (I.cover.x > 0.0 || I.cover.x < -0.001) ? int(I.cloth.w * 0.5) : 0; bool leg = in.lp.y <= I.cloth2.w; float strength = dyeC.r < 0.0 ? 0.0 : I.cloth.w - 2.0 * float(bits); bool bare = (bits & (leg ? 2 : 1)) != 0, drawnOn = leg && (bits & 4) != 0; if (drawnOn) skinK = 0.0;      // hose over legs that were scanned bare
        if (strength > 0.001) {
            // Re-dye the cloth, and weave it in period fabric.
            float y = lum(a); float3 dye = dyeC;
            float2 fuv = in.uv * 5.5; float3 f = ta.sample(s, fuv, 36).rgb / max(li[36].avg.rgb, 0.02);
            float fold = clamp(pow(max(y, 0.004) / max(I.anim.w, 0.02), 0.55), 0.45, u.gmap.z > 0.5 ? 1.08 : 1.5); if (drawnOn) fold = 0.95; else if (I.cover.x > 0.0 && !bare && abs(in.lp.x) > I.cover.y - 0.03) fold = mix(0.9, fold, 0.2);      // the scan's own cuff, whatever its pattern
            cl = bare ? mix(a * I.skin.rgb, dye * mix(1.0, fold, 0.22), 1.0 - skinK) : mix(a, dye * fold * f, strength); if (bare) { a = cl / max(I.skin.rgb, 0.01); nn.xy = mix(float2(0.5), nn.xy, skinK > 0.5 ? 1.0 : 0.12); skinK = 1.0; }
        }
        if ((I.cover.x > 0.0 || I.cover.x < -0.001) && in.lp.y < 0.085) { cl = float3(0.055, 0.036, 0.024) * (0.6 + 0.9 * smoothstep(0.02, 0.35, lum(a))); skinK = 0.0; }      // plain leather shoes
        float3 N2 = bumpN(N, in.wp, in.uv, (nn.xy * 2.0 - 1.0) * 1.15);
        o = makeSurf(mix(cl, a * I.skin.rgb, skinK), N2, mix(0.80, 0.46, skinK));
        if (dist < 25.0) { float2 w = tn.sample(s, in.uv * 34.0, 36).xy * 2.0 - 1.0; o.n = normalize(mix(bumpN(N2, in.wp, in.uv, w * 0.35), o.n, max(skinK, smoothstep(8.0, 25.0, dist)))); }
        if (u.gmap.z > 0.5) {      // days in the field: muddy boots and hems, dust and sweat on the rest
            int bi = int(u.gmap.w + 0.5); float3 dirt = bi <= 2 ? float3(0.30, 0.30, 0.31) : bi == 8 ? float3(0.30, 0.215, 0.13) : float3(0.105, 0.078, 0.050);
            float g = fbm(in.uv * 15.0 + I.cloth.r * 91.0 + I.skin.g * 7.0, 4), low = smoothstep(0.72, 0.08, in.lp.y + (g - 0.45) * 0.7), grime = saturate(low * 0.80 + smoothstep(0.36, 0.66, g) * 0.62) * (1.0 - skinK * 0.45);
            o.alb = mix(float3(lum(o.alb)), o.alb, 0.80) * 0.88; o.alb = mix(o.alb, dirt * (0.65 + 0.8 * g), grime); o.rough = mix(o.rough, 0.93, grime * 0.8);
        }
        // Fuzz along the silhouette of cloth.
        o.emis = o.alb * pow(1.0 - saturate(dot(N, V)), 4.0) * u.skyAmb.rgb * 0.30 * (1.0 - skinK);
    } else {
        float3 a = head.sample(s, in.uv).rgb; float2 nn = headN.sample(s, in.uv).xy * 2.0 - 1.0; skinK = 1.0;
        if (in.m == 3) { o = makeSurf(a, N, 0.10); o.coat = 0.8; skinK = 0.0; }
        else {
            // Brows, stubble and scalp keep their own colour; skin takes the person's tone.
            float y = lum(a) / max(I.skin.w, 0.02); float isSkin = smoothstep(0.10, 0.42, y); skinK = isSkin; if (I.age.w > 1.0 && neckUp < 0.0 && isSkin > 0.25 && I.cover.w < -9.5) discard_fragment();      // a flap of the scan's collar
            // The folds of the face deepen, the skin crinkles, thins and spots.
            float old = I.age.y * isSkin; float3 N2 = bumpN(N, in.wp, in.uv, nn * (1.25 + 2.1 * old));
            if (old > 0.02 && dist < 12.0) {
                float2 q = in.uv * float2(70.0, 190.0) + fbm(in.uv * 40.0, 2) * 3.0; float c0 = abs(vnoise(q) - 0.5), cx = abs(vnoise(q + float2(0.25, 0)) - 0.5), cy = abs(vnoise(q + float2(0, 0.25)) - 0.5), vis = saturate(1.4 - length(fwidth(q)) * 0.9);
                N2 = bumpN(N2, in.wp, in.uv, float2(c0 - cx, c0 - cy) * 1.5 * old * vis); a *= 1.0 - old * (0.16 * vis * smoothstep(0.10, 0.0, c0) + 0.42 * saturate(length(nn) * 1.4 - 0.12));
                a *= 1.0 - 0.28 * old * smoothstep(0.70, 0.80, fbm(in.uv * 46.0 + I.age.z, 3)); a = mix(a, float3(lum(a)) * float3(1.12, 0.98, 0.90), 0.22 * old);
            }
            if (dist < 6.0) {   // pores
                float2 q = in.uv * 900.0; float vis = saturate(1.3 - length(fwidth(q)) * 1.1); float e0 = vnoise(q), ex = vnoise(q + float2(0.6, 0)), ey = vnoise(q + float2(0, 0.6));
                N2 = bumpN(N2, in.wp, in.uv, float2(e0 - ex, e0 - ey) * 0.30 * vis * isSkin);
                a *= 1.0 + (e0 - 0.5) * 0.06 * isSkin * vis;
            }
            // Hair on the face is never brighter than the skin around it.
            float3 hairC = a * mix(float3(1), I.hair.rgb, 0.7); hairC *= min(1.0, 0.55 * I.skin.w * lum(I.skin.rgb) / max(lum(hairC), 0.0005));
            hairC = greyed(hairC, lum(a) * 0.5, in.uv, float4(I.age.x * 0.8, I.age.yzw));
            float3 skinC = mix(hairC, a * I.skin.rgb, isSkin);
            if (onNeck) { float k = 1.0 - smoothstep(0.0, 0.050 + 0.02 * fbm(in.uv * 30.0, 2), neckUp); skinC = mix(skinC, I.cloth.rgb * (0.97 + 0.06 * vnoise(in.uv * 300.0)), k); isSkin = mix(isSkin, 1.0, k); skinK = isSkin; }      // the neck takes the colour of the bare body below it
            o = makeSurf(skinC, N2, mix(0.62, 0.42, isSkin));
        }
    }
    float shadow = shadowAt(in.wp, N, u, sm, ss);
    weather(o, in.wp, N.y * 0.80, u);
    float3 c = shade(o, in.wp, V, shadow, aoAt(in.position, u, aoT), u, gm);
    if (skinK > 0.01) {
        // Light scattering under the skin: soft red terminator and glowing thin edges.
        float nl = dot(N, L), wrap = saturate((nl + 0.35) / 1.35) - saturate(nl);
        float3 sun = u.sunColor.rgb * u.sunDir.w;
        c += o.alb * sun * wrap * float3(0.62, 0.17, 0.09) * mix(0.25, 1.0, shadow) * skinK;
        c += o.alb * u.skyAmb.rgb * float3(0.10, 0.035, 0.02) * skinK;
    }
    return float4(fogged(c, in.wp, u), alpha);
}

// ---------------------------------------------------------------- trees
struct TV { packed_float3 p; packed_float3 n; packed_float2 uv; uint m; float ao; packed_float2 c; };
struct TInst { float4 posScale; float4 rot; };          // rot: cos, sin, tint, lean seed
// What a crop instance says about itself (see CityCrops.swift): how tall or leafy it is, what it lacks, how ripe it is.
struct CropNow { float size; uint lacks; float ripe; bool flower; bool leafy; };
CropNow cropNow(float w) { uint k = uint(w) >> 6; CropNow c; c.size = float(uint(w) & 63) / 32.0; c.lacks = k & 3; c.ripe = float((k >> 2) & 7) / 7.0; c.flower = (k & 32) != 0; c.leafy = (k & 64) != 0; return c; }
bool cropGone(uint m, float w, uint vid) {
    if (m < 7) return false; CropNow c = cropNow(w); if (m == 13) return !c.flower; if (m == 11 || m == 12) return c.lacks > 0;
    return m == 8 && (c.lacks > 1 || (c.leafy && c.size > 0.0 && fract(float(vid / 4) * 0.618 + w) > c.size));
}
struct TOut { float4 position [[position]]; float3 wp; float3 n; float2 uv; float3 tint; float ao; uint m [[flat]]; };
float3 treePos(TV v, TInst I, constant U& u, thread float3& n) {
    float3 p = float3(v.p), q = float3(v.n);
    if (I.rot.w >= 1.0) { CropNow k = cropNow(I.rot.w); if (k.size > 0.0 && !k.leafy) { float2 c = float2(v.c); p.xz = c + (p.xz - c) * min(1.0, 0.18 + 0.82 * k.size); p.y *= k.size; } }      // young plants, each on its own root
    float t = u.params.x, h = p.y; float sway = sin(t * 0.9 + I.posScale.x * 9.0 + fract(I.rot.w) * 6.0) * 0.012 * h * u.params.w;
    float fl = v.m >= 2 ? sin(t * 3.1 + dot(p, float3(7, 5, 9)) + fract(I.rot.w) * 20.0) * 0.010 * u.params.w : 0.0;
    p.x += sway + fl; p.z += sway * 0.6 + fl * 0.7;
    float c = I.rot.x, s = I.rot.y;
    n = float3(q.x * c + q.z * s, q.y, -q.x * s + q.z * c);
    return float3(p.x * c + p.z * s, p.y, -p.x * s + p.z * c) * I.posScale.w + I.posScale.xyz;
}
vertex TOut treeVS(uint vid [[vertex_id]], uint iid [[instance_id]], const device TV* v [[buffer(0)]], constant U& u [[buffer(1)]], const device TInst* in [[buffer(3)]]) {
    TV i = v[vid]; TInst I = in[iid]; TOut o; o.wp = treePos(i, I, u, o.n); o.position = u.viewProj * float4(o.wp, 1); o.uv = float2(i.uv); o.m = i.m; o.ao = i.ao;
    o.tint = i.m >= 2 ? u.leafTint.rgb * mix(float3(0.80, 0.86, 0.72), float3(1.22, 1.12, 1.05), I.rot.z > 1.0 ? fract(I.rot.w) : I.rot.z) : float3(1);
    if (i.m == 3) o.tint = mix(o.tint, float3(1), 0.75) * float3(0.62, 0.62, 0.66);
    if (i.m == 6) o.tint *= float3(0.70, 0.62, 0.72);
    if (i.m >= 7) { uint c = uint(I.rot.z); o.tint = float3(c >> 16, (c >> 8) & 255, c & 255) / 255.0;      // crops carry their own colour
        if (i.m >= 9) { uint q = uint(i.uv[0]); float3 k = float3(q >> 16, (q >> 8) & 255, q & 255) / 255.0; k *= k; o.tint = i.m == 9 ? k * o.tint * 5.0 : i.m == 11 ? k * o.tint * 1.15 : (i.m == 12 ? mix(float3(0.17, 0.27, 0.05), k, cropNow(I.rot.w).ripe) : k) * (0.85 + 0.3 * fract(I.rot.w)); } }
    if (cropGone(i.m, I.rot.w, vid)) o.position = float4(0, 0, -1, 0);
    if (i.m == 2 && fract(float(vid / 4) * 0.618 + I.rot.w) > u.leafTint.w) o.position = float4(0, 0, -1, 0);
    return o;
}
uint leafLayer(uint m) { return m == 7 ? 4 : m == 8 ? 3 : m - 2; }
struct TDOut { float4 position [[position]]; float2 uv; uint m [[flat]]; };
vertex TDOut treeDepthVS(uint vid [[vertex_id]], uint iid [[instance_id]], const device TV* v [[buffer(0)]], constant U& u [[buffer(1)]], const device TInst* in [[buffer(3)]], constant int& casc [[buffer(4)]]) {
    TV i = v[vid]; float3 n; float4 w = float4(treePos(i, in[iid], u, n), 1); TDOut o; o.position = casc < 0 ? u.viewProj * w : u.shadowVP[casc] * w; o.uv = float2(i.uv); o.m = i.m; if (cropGone(i.m, in[iid].rot.w, vid)) { o.position = float4(0, 0, -1, 0); return o; }
    if (i.m == 2 && fract(float(vid / 4) * 0.618 + in[iid].rot.w) > u.leafTint.w) o.position = float4(0, 0, -1, 0);
    return o;
}
fragment void treeDepthFS(TDOut in [[stage_in]], texture2d_array<float> leaf [[texture(10)]], sampler s [[sampler(0)]]) {
    if (in.m >= 2 && in.m < 9 && leaf.sample(s, in.uv, leafLayer(in.m)).a < 0.40) discard_fragment();
}
fragment float4 treeFS(TOut in [[stage_in]], bool front [[front_facing]], constant U& u [[buffer(0)]], constant LayerInfo* li [[buffer(1)]],
                       texture2d_array<float> ta [[texture(0)]], texture2d_array<float> tn [[texture(1)]], depth2d_array<float> sm [[texture(2)]],
                       texture2d<float> gm [[texture(3)]], texture2d<float> aoT [[texture(4)]], texture2d_array<float> leaf [[texture(10)]],
                       sampler s [[sampler(0)]], sampler ss [[sampler(1)]]) {
    float3 V = normalize(u.camPos.xyz - in.wp), N = normalize(in.n); Surf o; float alpha = 1;
    if (in.m < 2) {
        int l = in.m == 0 ? 23 : 24; float3 a = ta.sample(s, in.uv, l).rgb; float2 n = tn.sample(s, in.uv, l).xy * 2.0 - 1.0;
        o = makeSurf(a * 0.8, bumpN(N, in.wp, in.uv, n), 0.9);
    } else if (in.m >= 9) {      // crops built leaf by leaf: a pale midrib, light glowing through the blade
        o = makeSurf(in.tint, N, 0.68);
        if (in.m == 9) { float3 q = in.wp * M; o.alb *= mix(1.30, 0.70, smoothstep(0.01, 0.07, abs(in.uv.y - 0.5))) * (0.72 + 0.56 * fbm(q.xz * 9.0 + q.y * 7.0, 3)); o.trans = o.alb * float3(0.75, 0.85, 0.25); }
    } else {
        float4 t = leaf.sample(s, in.uv, leafLayer(in.m));
        float lod = leaf.calculate_clamped_lod(s, in.uv); alpha = saturate((t.a * (1.0 + lod * 0.22) - 0.45) / max(fwidth(t.a), 0.0001) + 0.5); if (alpha < 0.02) discard_fragment();
        float3 lc = in.m >= 7 ? float3(lum(t.rgb) * 1.9 + 0.18) : t.rgb; if (in.m == 2 || in.m == 5) lc = mix(float3(lum(lc)), lc, 0.80) * float3(0.40, 0.42, 0.40); if (u.gmap.z > 0.5 && in.m == 6) lc = mix(float3(lum(lc)), lc, 0.75) * float3(0.70, 0.76, 0.56) * u.grassTint.rgb; else if (u.gmap.z > 0.5) lc *= float3(0.80, 0.74, 0.62); o = makeSurf(lc * in.tint, N, 0.62); o.trans = o.alb * float3(0.70, 0.85, 0.30);
    }
    o.ao = in.ao; weather(o, in.wp, N.y * 0.75, u);
    float shadow = shadowAt(in.wp, N, u, sm, ss);
    return float4(fogged(shade(o, in.wp, V, shadow, aoAt(in.position, u, aoT), u, gm), in.wp, u), alpha);
}

// ---------------------------------------------------------------- sky, occlusion, post
struct FOut { float4 position [[position]]; float2 uv; };
vertex FOut fullVS(uint vid [[vertex_id]]) { float2 p = float2(vid == 1 ? 3 : -1, vid == 2 ? 3 : -1); FOut o; o.position = float4(p, 0, 1); o.uv = float2(p.x, -p.y) * 0.5 + 0.5; return o; }
float3 rayAt(float2 uv, constant U& u) { float4 p = u.invViewProj * float4(uv.x * 2 - 1, 1 - uv.y * 2, 0.5, 1); return normalize(p.xyz / p.w - u.camPos.xyz); }
fragment float4 skyFS(FOut in [[stage_in]], constant U& u [[buffer(0)]]) {
    float3 d = rayAt(in.uv, u); float3 c = skyColor(d, u, true);
    float s = dot(d, u.sunDir.xyz); c += u.sunColor.rgb * u.skyHorizon.w * smoothstep(0.99986, 0.99995, s) * 14.0;
    if (u.skyTop.w > 0.01 && d.y > 0) {
        float2 p = d.xz / (d.y + 0.35) * 190.0; float h = h21(floor(p)); float2 f = fract(p) - h22(floor(p));
        c += float3(0.8, 0.88, 1.0) * step(0.985, h) * smoothstep(0.10, 0.0, length(f)) * u.skyTop.w * smoothstep(0.0, 0.3, d.y) * (0.6 + 0.4 * sin(u.params.x * 2.0 + h * 900.0)) * 0.5;
    }
    if (d.y < 0) c = fogged(u.gndAmb.rgb * 0.3, u.camPos.xyz + d * min(-u.camPos.y / min(d.y, -1e-4), 400.0), u);
    return float4(c, 1);
}
float3 posAt(float2 uv, float z, constant U& u) { float4 p = u.invViewProj * float4(uv.x * 2 - 1, 1 - uv.y * 2, z, 1); return p.xyz / p.w; }
fragment float aoFS(FOut in [[stage_in]], constant U& u [[buffer(0)]], depth2d<float> dt [[texture(0)]]) {
    constexpr sampler s(filter::nearest, address::clamp_to_edge);
    float z = dt.sample(s, in.uv); if (z <= 1e-7) return 1.0;
    float2 px = 1.0 / float2(dt.get_width(), dt.get_height());
    float3 P = posAt(in.uv, z, u);
    float3 r = posAt(in.uv + float2(px.x, 0), dt.sample(s, in.uv + float2(px.x, 0)), u) - P, l = P - posAt(in.uv - float2(px.x, 0), dt.sample(s, in.uv - float2(px.x, 0)), u);
    float3 d = posAt(in.uv + float2(0, px.y), dt.sample(s, in.uv + float2(0, px.y)), u) - P, t = P - posAt(in.uv - float2(0, px.y), dt.sample(s, in.uv - float2(0, px.y)), u);
    float3 dx = dot(r, r) < dot(l, l) ? r : l, dy = dot(d, d) < dot(t, t) ? d : t; float3 N = normalize(cross(dy, dx)); float dist = length(P - u.camPos.xyz); if (dot(N, u.camPos.xyz - P) < 0) N = -N;
    float occ = 0; float a0 = 6.2831 * fract(52.9829189 * fract(dot(floor(in.position.xy), float2(0.06711056, 0.00583715))));
    // Two radii: contact creases and the broad darkening between buildings.
    for (int k = 0; k < 2; ++k) {
        float R = min(k == 0 ? 0.022 : 0.16, dist * 0.22), sr = clamp(R / dist * 1.1, 2.5 * px.y, 0.25), sum = 0;
        for (int i = 0; i < 9; ++i) {
            float a = a0 + float(i) * 2.39996 + float(k), rr = sqrt((float(i) + 0.6) / 9.0) * sr; float2 q = in.uv + float2(cos(a) * rr * px.x / px.y, sin(a) * rr);
            float zz = dt.sample(s, q); if (zz <= 1e-7) continue; float3 v = posAt(q, zz, u) - P; float L2 = dot(v, v);
            sum += max(dot(v, N) - 0.0006 * dist, 0.0) / (sqrt(L2) + 1e-5) * saturate(1.0 - L2 / (R * R * 2.0));
        }
        occ += sum / 9.0 * (k == 0 ? 1.3 : 1.5);
    }
    return max(1.0 - occ * 0.82, 0.22);
}
fragment float aoBlurFS(FOut in [[stage_in]], constant U& u [[buffer(0)]], texture2d<float> a [[texture(0)]], depth2d<float> dt [[texture(1)]]) {
    constexpr sampler s(filter::nearest, address::clamp_to_edge); float2 px = 1.0 / float2(a.get_width(), a.get_height()); float z = dt.sample(s, in.uv), sum = 0, w = 0;
    for (int y = -2; y <= 2; ++y) for (int x = -2; x <= 2; ++x) { float2 q = in.uv + float2(x, y) * px; float k = exp(-abs(dt.sample(s, q) - z) / max(z, 1e-6) * 60.0) + 1e-4; sum += a.sample(s, q).r * k; w += k; }
    return pow(sum / w, 1.35);
}
fragment float4 bloomDownFS(FOut in [[stage_in]], texture2d<float> t [[texture(0)]], constant float4& p [[buffer(0)]]) {
    constexpr sampler s(filter::linear, address::clamp_to_edge); float2 px = 1.0 / float2(t.get_width(), t.get_height()); float3 c = 0;
    float2 o[5] = { {0, 0}, {-1, -1}, {1, -1}, {-1, 1}, {1, 1} }; float W = 0;
    for (int i = 0; i < 5; ++i) { float3 q = min(t.sample(s, in.uv + o[i] * px).rgb, 60.0); float w = (i == 0 ? 2.0 : 1.0) * (p.x > 0 ? 1.0 / (1.0 + lum(q) * p.y) : 1.0); c += q * w; W += w; }
    c /= W; if (p.x > 0) c *= smoothstep(0.7, 2.2, lum(c) * p.y); return float4(c, 1);
}
fragment float4 bloomUpFS(FOut in [[stage_in]], texture2d<float> t [[texture(0)]]) {
    constexpr sampler s(filter::linear, address::clamp_to_edge); float2 px = 1.0 / float2(t.get_width(), t.get_height()); float3 c = 0;
    for (int y = -1; y <= 1; ++y) for (int x = -1; x <= 1; ++x) c += t.sample(s, in.uv + float2(x, y) * px).rgb * (x == 0 ? 2.0 : 1.0) * (y == 0 ? 2.0 : 1.0); return float4(c / 16.0, 1);
}
float3 aces(float3 c) {
    const float3x3 A = float3x3(float3(0.59719, 0.07600, 0.02840), float3(0.35458, 0.90834, 0.13383), float3(0.04823, 0.01566, 0.83777));
    const float3x3 B = float3x3(float3(1.60475, -0.10208, -0.00327), float3(-0.53108, 1.10813, -0.07276), float3(-0.07367, -0.00605, 1.07602));
    c = A * c; c = (c * (c + 0.0245786) - 0.000090537) / (c * (0.983729 * c + 0.4329510) + 0.238081); return saturate(B * c);
}
// What the eye keeps of a world that runs too fast for it: each picture is laid over the fading last ones.
fragment float4 persistFS(FOut in [[stage_in]], texture2d<float> now [[texture(0)]], texture2d<float> past [[texture(1)]], constant float4& k [[buffer(0)]]) {
    constexpr sampler s(filter::nearest, address::clamp_to_edge); float3 c = min(now.sample(s, in.uv).rgb, 60.0), b = past.sample(s, in.uv).rgb; return float4(k.x >= 1.0 || any(isnan(b)) ? c : any(isnan(c)) ? b : mix(b, c, k.x), 1);
}
// The far distance of a battlefield goes soft; whatever is nearer than the point looked at stays sharp. p: focus distance, near plane, strength in pixels.
fragment float4 lensDownFS(FOut in [[stage_in]], texture2d<float> t [[texture(0)]], depth2d<float> dt [[texture(1)]], constant float4& p [[buffer(0)]]) {
    constexpr sampler s(filter::linear, address::clamp_to_edge), n(filter::nearest, address::clamp_to_edge);
    float z = dt.sample(n, in.uv), d = z > 1e-7 ? p.y / z : 1e4, k = max((d - p.x) / d - 0.17, 0.0) / 0.83;
    return float4(min(t.sample(s, in.uv).rgb, 40.0), k * p.z);
}
fragment float4 lensBlurFS(FOut in [[stage_in]], texture2d<float> t [[texture(0)]]) {
    constexpr sampler s(filter::linear, address::clamp_to_edge); float2 px = 1.0 / float2(t.get_width(), t.get_height()); float4 c = t.sample(s, in.uv); float R = abs(c.a);
    if (R < 0.3) return float4(c.rgb, R);
    float a0 = 6.2831 * fract(52.9829189 * fract(dot(floor(in.position.xy), float2(0.06711056, 0.00583715)))); float3 sum = c.rgb; float W = 1.0;
    for (int i = 0; i < 20; ++i) {
        float r = sqrt((float(i) + 0.6) / 20.0) * R, a = a0 + float(i) * 2.39996; float4 q = t.sample(s, in.uv + float2(cos(a), sin(a)) * r * px);
        float size = q.a > c.a ? min(abs(q.a), R * 1.5) : abs(q.a), w = smoothstep(r - 1.0, r + 0.4, size) + 0.02; sum += q.rgb * w; W += w;      // what is sharp does not bleed into the blur
    }
    return float4(sum / W, R);
}
fragment float4 finalLensFS(FOut in [[stage_in]], constant U& u [[buffer(0)]], texture2d<float> t [[texture(0)]], texture2d<float> bl [[texture(1)]], texture2d<float> soft [[texture(2)]]) {
    constexpr sampler s(filter::linear, address::clamp_to_edge); float3 c = t.sample(s, in.uv).rgb;
    float4 d = soft.sample(s, in.uv); c = mix(c, d.rgb, smoothstep(0.35, 1.5, d.a));
    c = (c + bl.sample(s, in.uv).rgb * 0.22) * u.params.y; float2 q = in.uv - 0.5; c *= 1.0 - dot(q, q) * 0.52;
    c = aces(c * 1.35); float l = lum(c); c = mix(float3(l), c, 0.95);
    c = select(1.055 * pow(c, 1.0 / 2.4) - 0.055, c * 12.92, c < 0.0031308);
    return float4(c + (h21(in.position.xy + fract(u.params.x) * 91.0) - 0.5) * (1.6 + 3.0 * (1.0 - l)) / 255.0, 1);
}
fragment float4 finalFS(FOut in [[stage_in]], constant U& u [[buffer(0)]], texture2d<float> t [[texture(0)]], texture2d<float> bl [[texture(1)]]) {
    constexpr sampler s(filter::linear, address::clamp_to_edge); float2 px = 1.0 / u.screen.xy; float3 c = t.sample(s, in.uv).rgb;
    float3 n = (t.sample(s, in.uv + float2(px.x, 0)).rgb + t.sample(s, in.uv - float2(px.x, 0)).rgb + t.sample(s, in.uv + float2(0, px.y)).rgb + t.sample(s, in.uv - float2(0, px.y)).rgb) * 0.25;
    c = max(c + clamp((c - n), -0.25 * c, 0.25 * c) * 0.45, 0.0);
    c = (c + bl.sample(s, in.uv).rgb * 0.16) * u.params.y;
    float2 q = in.uv - 0.5; c *= 1.0 - dot(q, q) * 0.36;
    c = aces(c * 1.35); float l = lum(c); c = mix(float3(l), c, 1.06);
    c = select(1.055 * pow(c, 1.0 / 2.4) - 0.055, c * 12.92, c < 0.0031308);
    return float4(c + (h21(in.position.xy) - 0.5) / 255.0, 1);
}

// ---------------------------------------------------------------- smoke, fire and marks on the ground
struct Sprite { float4 pos; float4 color; float4 misc; float4 axis; };      // size in pos.w; misc: kind, age 0…1, turn, seed
struct SOut { float4 position [[position]]; float3 wp; float2 uv; float4 color; float4 misc [[flat]]; float size [[flat]]; };
vertex SOut spriteVS(uint vid [[vertex_id]], uint iid [[instance_id]], constant U& u [[buffer(1)]], const device Sprite* sp [[buffer(3)]]) {
    const float2 q[6] = { {-1, -1}, {1, -1}, {1, 1}, {-1, -1}, {1, 1}, {-1, 1} }; Sprite S = sp[iid]; float2 c = q[vid]; SOut o; int kind = int(S.misc.x + 0.5);
    float3 P = S.pos.xyz, F = normalize(u.camPos.xyz - P); float lift = 0;
    if (kind < 2) { float3 N = S.axis.xyz, T = normalize(cross(N, float3(0.03, 0, 1))), B = cross(N, T); o.wp = P + (T * c.x + B * c.y) * S.pos.w; lift = 0.0022; }
    else if (kind >= 7) { float L = length(S.axis.xyz); float3 A = S.axis.xyz / max(L, 1e-6), W = normalize(cross(A, F)); float w = max(S.pos.w, length(u.camPos.xyz - P) * 0.00055); o.wp = P + A * (c.y * L * 0.5) + W * c.x * w; }
    else { float3 R = normalize(cross(float3(0, 1, 0), F)), Up = cross(F, R); float s = sin(S.misc.z), k = cos(S.misc.z); float2 r = float2(c.x * k - c.y * s, c.x * s + c.y * k); o.wp = P + (R * r.x + Up * r.y) * S.pos.w; }
    o.position = u.viewProj * float4(o.wp, 1); o.position.z *= 1.0 + lift; o.uv = c; o.color = S.color; o.misc = S.misc; o.size = S.pos.w; return o;
}
fragment float4 spriteFS(SOut in [[stage_in]], constant U& u [[buffer(0)]], depth2d<float> dt [[texture(11)]], texture2d<float> gm [[texture(3)]]) {
    constexpr sampler s(filter::nearest, address::clamp_to_edge); int kind = int(in.misc.x + 0.5); float age = in.misc.y, seed = in.misc.w; float2 p = in.uv; float r = length(p);
    if (kind == 0) { float w = fwidth(r) * 1.2, e = smoothstep(0.86 - w, 0.86, r) * (1.0 - smoothstep(0.97 - w, 0.97, r)) + 0.07 * (1.0 - smoothstep(0.86 - w, 0.86, r)); float3 c = in.color.rgb * (u.skyAmb.rgb + u.sunColor.rgb * u.sunDir.w * 0.35 + 0.10); return float4(c, 1) * (e * in.color.a * mix(0.18, 1.0, smoothstep(0.25, 1.3, length(u.camPos.xyz - in.wp)))); }
    if (kind >= 7) { float a = (1.0 - p.x * p.x) * (kind == 8 ? smoothstep(1.0, 0.7, abs(p.y)) : 1.0) * (1.0 - age * age); return float4(in.color.rgb * a * in.color.a, 0); }
    float n = fbm(p * 1.7 + seed * 37.0 + float2(0, age * 0.6), 4);
    if (kind == 1) { float a = smoothstep(1.0, 0.35, r + (n - 0.5) * 0.9) * smoothstep(1.0, 0.8, r) * in.color.a * smoothstep(1.0, 0.85, age); return float4(in.color.rgb * (u.skyAmb.rgb + u.sunColor.rgb * u.sunDir.w * saturate(u.sunDir.y) * 0.8), 1) * a; }
    float soft = 1.0; { float z = dt.sample(s, in.position.xy / u.screen.xy); float far = z > 1e-7 ? u.screen.z / z : 1e4, here = u.screen.z / max(in.position.z, 1e-7); soft = saturate((far - here) / max(in.size * 0.6, 0.004)); }
    if (kind == 6) { float a = max(0.0, 1.0 - r * (0.8 + 0.5 * n)); return float4(in.color.rgb * a * a * a * soft, 0); }
    if (kind == 5) { float a = smoothstep(1.0, 0.15, r + (n - 0.45) * 1.5) * smoothstep(1.0, 0.75, r) * (1.0 - age * age) * soft; float3 c = mix(in.color.rgb, in.color.rgb * float3(1.0, 0.35, 0.10), smoothstep(0.1, 0.9, age + r * 0.5)); return float4(c * a, a * 0.35 * age); }
    float d = smoothstep(1.0, 0.05, r + (n - 0.42) * 1.35) * smoothstep(1.0, 0.75, r), a = d * in.color.a * soft * smoothstep(0.0, 0.06, age) * pow(1.0 - age, 1.3); if (a < 0.003) discard_fragment();
    // Lit like a cloud: a rounded front, brighter towards the sun.
    float3 V = normalize(u.camPos.xyz - in.wp), R = normalize(cross(float3(0, 1, 0), V)), Up = cross(V, R); float2 g = p * (0.7 + (n - 0.5)); float sn = sin(in.misc.z), cs = cos(in.misc.z); g = float2(g.x * cs - g.y * sn, g.x * sn + g.y * cs); float3 N = normalize(R * g.x + Up * g.y + V * sqrt(max(0.05, 1.0 - dot(g, g))));
    float wrap = saturate(dot(N, u.sunDir.xyz) * 0.6 + 0.4), through = pow(saturate(dot(-V, u.sunDir.xyz)), 6.0) * (1.0 - d * 0.7);
    float3 light = mix(u.gndAmb.rgb, u.skyAmb.rgb, N.y * 0.5 + 0.5) + u.sunColor.rgb * u.sunDir.w * (wrap * 0.62 + through * 0.6); if (u.light.x > 0.01) light += float3(1.0, 0.62, 0.32) * lampField(in.wp, u, gm) * u.light.x * 0.5;
    return float4(fogged(in.color.rgb * light * mix(0.72, 1.08, n), in.wp, u), 1) * a;
}

// ---------------------------------------------------------------- compute
struct Seg { float4 ab; float4 p; };                     // p: half width, level, -, -
struct Rect { float4 c; float4 r; };                      // centre xz, half sizes; cos, sin
struct GP { float4 origin; uint4 n; };                    // origin xz, texel size; segs, rects, lamps
kernel void groundMapCS(uint2 gid [[thread_position_in_grid]], texture2d<float, access::write> o [[texture(0)]], constant GP& g [[buffer(0)]],
                        const device Seg* sg [[buffer(1)]], const device Rect* rc [[buffer(2)]], const device float4* lp [[buffer(3)]]) {
    uint2 id = gid + uint2(uint(g.origin.w), g.n.w); float2 p = g.origin.xy + (float2(id) + 0.5) * g.origin.z; float sd = 1e3, lv = 0, best = 1e3;
    for (uint i = 0; i < g.n.x; ++i) {
        float2 a = sg[i].ab.xy, b = sg[i].ab.zw, d = b - a; float t = saturate(dot(p - a, d) / max(dot(d, d), 1e-9));
        float q = length(p - a - d * t) - sg[i].p.x; if (q - sg[i].p.y * 0.004 < best) { best = q - sg[i].p.y * 0.004; lv = sg[i].p.y; }
        float k = 0.035, h = saturate(0.5 + 0.5 * (sd - q) / k); sd = mix(sd, q, h) - k * h * (1 - h);
    }
    float pd = 1e3;
    for (uint i = 0; i < g.n.y; ++i) { float2 d = p - rc[i].c.xy; d = abs(float2(d.x * rc[i].r.x - d.y * rc[i].r.y, d.x * rc[i].r.y + d.y * rc[i].r.x)) - rc[i].c.zw; pd = min(pd, length(max(d, 0.0)) + min(max(d.x, d.y), 0.0)); }
    float L = 0;
    for (uint i = 0; i < g.n.z; ++i) { float d = length(p - lp[i].xy) * 40.0; L += lp[i].z / (1.0 + d * d * 0.028) * smoothstep(34.0, 14.0, d); }
    o.write(float4(sd, lv, pd, min(L, 4.0)), id);
}

// BC7 mode 6 encoder: one colour line per 4×4 block, 4-bit weights.
constant int W4[16] = { 0, 4, 9, 13, 17, 21, 26, 30, 34, 38, 43, 47, 51, 55, 60, 64 };
kernel void bc7CS(uint2 id [[thread_position_in_grid]], texture2d<float, access::read> t [[texture(0)]], device uint4* out [[buffer(0)]], constant uint& stride [[buffer(1)]]) {
    float4 px[16]; float4 mean = 0; uint2 sz = uint2(t.get_width(), t.get_height());
    for (uint i = 0; i < 16; ++i) { px[i] = t.read(min(id * 4 + uint2(i & 3, i >> 2), sz - 1)) * 255.0; mean += px[i]; } mean /= 16.0;
    float4 ax = float4(0.5, 0.6, 0.4, 0.3);
    for (int k = 0; k < 6; ++k) { float4 n = 0; for (int i = 0; i < 16; ++i) { float4 d = px[i] - mean; n += d * dot(d, ax); } float l = length(n); if (l < 1e-3) break; ax = n / l; }
    ax = normalize(ax); float lo = 1e9, hi = -1e9; for (int i = 0; i < 16; ++i) { float d = dot(px[i] - mean, ax); lo = min(lo, d); hi = max(hi, d); }
    float4 A = clamp(mean + ax * lo, 0.0, 255.0), B = clamp(mean + ax * hi, 0.0, 255.0);
    uint4 a7 = uint4(clamp(A * 0.5, 0.0, 127.0)), b7 = uint4(clamp(B * 0.5, 0.0, 127.0)); uint pa = 1, pb = 1;
    float4 Aq = float4(a7 * 2 + pa), Bq = float4(b7 * 2 + pb); float4 d = Bq - Aq; float dd = max(dot(d, d), 1e-3); uint ix[16];
    for (int i = 0; i < 16; ++i) { float w = saturate(dot(px[i] - Aq, d) / dd) * 64.0; uint b = 0; float e = 1e9; for (uint k = 0; k < 16; ++k) { float q = abs(w - float(W4[k])); if (q < e) { e = q; b = k; } } ix[i] = b; }
    if (ix[0] >= 8) { uint4 q = a7; a7 = b7; b7 = q; for (int i = 0; i < 16; ++i) ix[i] = 15 - ix[i]; }
    uint w[4] = { 0, 0, 0, 0 }; uint pos = 0;
    #define PUT(v, n) { uint _v = (v); w[pos >> 5] |= _v << (pos & 31); if ((pos & 31) + (n) > 32) w[(pos >> 5) + 1] |= _v >> (32 - (pos & 31)); pos += (n); }
    PUT(64u, 7u); PUT(a7.r, 7u); PUT(b7.r, 7u); PUT(a7.g, 7u); PUT(b7.g, 7u); PUT(a7.b, 7u); PUT(b7.b, 7u); PUT(a7.a, 7u); PUT(b7.a, 7u); PUT(pa, 1u); PUT(pb, 1u); PUT(ix[0], 3u);
    for (int i = 1; i < 16; ++i) PUT(ix[i], 4u);
    out[id.y * stride + id.x] = uint4(w[0], w[1], w[2], w[3]);
}
