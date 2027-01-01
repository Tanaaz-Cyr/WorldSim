import Foundation
import simd

// MARK: - Mesh toolkit for the realistic city (authored in metres; 1 world unit = 40 m)

let cityMetre: Float = 1.0 / 40.0

struct CityVertex {
    var pos: SIMD4<Float>       // world xyz; w > 500 marks a growing building (base height + 1000)
    var normal: SIMD4<Float>    // xyz, w = material code
    var color: SIMD4<Float>     // linear rgb, a = emissive or facade seed
    var uv: SIMD4<Float>        // facade metres u, v; bay, floor height
}

/// Material codes understood by `sceneFS`.
enum Mat {
    static let brick = 0, redBrick = 1, oldBrick = 2, castle = 3, sandstone = 4, plasterWorn = 5, plasterWorn2 = 6, clay = 7
    static let stucco = 8, concrete = 9, panels = 10, asphalt = 11, cobble = 12, pavers = 13, paving = 14, clayTiles = 15
    static let greyTiles = 16, slate = 17, thatch = 18, iron = 19, weathered = 20, planks = 21, timber = 22, bark = 23
    static let grass = 25, forest = 27, mud = 28, dry = 29, sand = 30, snow = 31, rock = 32, gravel = 33, marble = 34
    static let metalPlate = 35, linen = 36, soil = 37, concreteWorn = 38, beige = 39, denim = 40, cobble2 = 41
    static let glass = 64, emissive = 65, facade = 66, water = 67, paint = 68, metal = 69, ground = 70, line = 71, foliage = 72, car = 73, paddy = 74, coat = 75
    static func facade(_ style: Int, _ wall: Int) -> Int { facade | style << 7 | wall << 11 }
}

@inline(__always) func rgb(_ r: Float, _ g: Float, _ b: Float) -> SIMD3<Float> { SIMD3(r, g, b) }

/// Builds geometry in a local metre frame that is placed anywhere in the city.
struct CityForge {
    var out: [CityVertex] = []
    private var origin = SIMD3<Float>(0, 0, 0)
    private var c: Float = 1, s: Float = 0
    private var w: Float = 1

    mutating func place(x: Float, y: Float, z: Float, yaw: Float, growing: Bool = false) {
        origin = SIMD3(x, y, z); c = cosf(yaw); s = sinf(yaw); w = growing ? 1000 + y : 1
    }
    @inline(__always) func world(_ p: SIMD3<Float>) -> SIMD3<Float> {
        SIMD3((p.x * c + p.z * s) * cityMetre, p.y * cityMetre, (-p.x * s + p.z * c) * cityMetre) + origin
    }
    @inline(__always) mutating func v(_ p: SIMD3<Float>, _ n: SIMD3<Float>, _ mat: Int, _ col: SIMD4<Float>, _ uv: SIMD4<Float> = .zero) {
        let q = world(p)
        out.append(CityVertex(pos: SIMD4(q, w), normal: SIMD4(n.x * c + n.z * s, n.y, -n.x * s + n.z * c, Float(mat)), color: col, uv: uv))
    }
    mutating func quad(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ cc: SIMD3<Float>, _ d: SIMD3<Float>, _ mat: Int, _ col: SIMD3<Float>, hint: SIMD3<Float>? = nil, e: Float = 0) {
        var n = simd_cross(b - a, d - a); if simd_length_squared(n) < 1e-12 { n = simd_cross(cc - b, d - b) }
        if simd_length_squared(n) < 1e-12 { return }
        n = simd_normalize(n); if let h = hint, simd_dot(h, n) < 0 { n = -n }
        let k = SIMD4(col, e)
        v(a, n, mat, k); v(b, n, mat, k); v(cc, n, mat, k); v(a, n, mat, k); v(cc, n, mat, k); v(d, n, mat, k)
    }
    mutating func tri(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ cc: SIMD3<Float>, _ mat: Int, _ col: SIMD3<Float>, hint: SIMD3<Float>? = nil) {
        var n = simd_cross(b - a, cc - a); if simd_length_squared(n) < 1e-12 { return }
        n = simd_normalize(n); if let h = hint, simd_dot(h, n) < 0 { n = -n }
        let k = SIMD4(col, 0); v(a, n, mat, k); v(b, n, mat, k); v(cc, n, mat, k)
    }
    mutating func box(_ x0: Float, _ x1: Float, _ y0: Float, _ y1: Float, _ z0: Float, _ z1: Float, _ mat: Int, _ col: SIMD3<Float>,
                      top: Int? = nil, topCol: SIMD3<Float>? = nil, e: Float = 0, bottom: Bool = false) {
        func p(_ x: Float, _ y: Float, _ z: Float) -> SIMD3<Float> { SIMD3(x, y, z) }
        quad(p(x0, y0, z1), p(x1, y0, z1), p(x1, y1, z1), p(x0, y1, z1), mat, col, hint: p(0, 0, 1), e: e)
        quad(p(x1, y0, z0), p(x0, y0, z0), p(x0, y1, z0), p(x1, y1, z0), mat, col, hint: p(0, 0, -1), e: e)
        quad(p(x1, y0, z1), p(x1, y0, z0), p(x1, y1, z0), p(x1, y1, z1), mat, col, hint: p(1, 0, 0), e: e)
        quad(p(x0, y0, z0), p(x0, y0, z1), p(x0, y1, z1), p(x0, y1, z0), mat, col, hint: p(-1, 0, 0), e: e)
        quad(p(x0, y1, z1), p(x1, y1, z1), p(x1, y1, z0), p(x0, y1, z0), top ?? mat, topCol ?? col, hint: p(0, 1, 0), e: e)
        if bottom { quad(p(x0, y0, z1), p(x1, y0, z1), p(x1, y0, z0), p(x0, y0, z0), mat, col, hint: p(0, -1, 0), e: e) }
    }
    /// A beam of square section between two points.
    mutating func beam(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ t: Float, _ mat: Int, _ col: SIMD3<Float>) {
        let d = simd_normalize(b - a), up: SIMD3<Float> = abs(d.y) > 0.9 ? SIMD3(1, 0, 0) : SIMD3(0, 1, 0)
        let u = simd_normalize(simd_cross(up, d)) * t * 0.5, w = simd_normalize(simd_cross(d, u)) * t * 0.5
        let k = [u + w, u - w, -u - w, -u + w]
        for i in 0..<4 { let p = k[i], q = k[(i + 1) % 4]; quad(a + p, a + q, b + q, b + p, mat, col, hint: p + q) }
        quad(b + k[0], b + k[1], b + k[2], b + k[3], mat, col, hint: d)
    }
    mutating func cylinder(_ x: Float, _ z: Float, _ y0: Float, _ y1: Float, _ r0: Float, _ r1: Float, _ n: Int, _ mat: Int, _ col: SIMD3<Float>,
                           cap: Int? = nil, capCol: SIMD3<Float>? = nil, e: Float = 0, closed: Bool = true) {
        let slope = (r0 - r1) / max(y1 - y0, 0.001), k = SIMD4(col, e)
        for i in 0..<n {
            let a0 = Float(i) / Float(n) * 2 * .pi, a1 = Float(i + 1) / Float(n) * 2 * .pi
            let d0 = SIMD3(cosf(a0), 0, sinf(a0)), d1 = SIMD3(cosf(a1), 0, sinf(a1)), o = SIMD3<Float>(x, 0, z)
            let n0 = simd_normalize(d0 + SIMD3(0, slope, 0)), n1 = simd_normalize(d1 + SIMD3(0, slope, 0)), Y0 = SIMD3<Float>(0, y0, 0), Y1 = SIMD3<Float>(0, y1, 0)
            let a = o + d0 * r0 + Y0, b = o + d1 * r0 + Y0, cc = o + d1 * r1 + Y1, d = o + d0 * r1 + Y1
            v(a, n0, mat, k); v(b, n1, mat, k); v(cc, n1, mat, k); v(a, n0, mat, k); v(cc, n1, mat, k); v(d, n0, mat, k)
            if closed, r1 > 0.02 { tri(d, cc, o + Y1, cap ?? mat, capCol ?? col, hint: SIMD3(0, 1, 0)) }
        }
    }
    /// Dome or full ball (from polar angle `a0`…`a1`, 0 = top).
    mutating func dome(_ x: Float, _ y: Float, _ z: Float, _ r: SIMD3<Float>, _ a0: Float, _ a1: Float, _ seg: Int, _ rings: Int, _ mat: Int, _ col: SIMD3<Float>, e: Float = 0) {
        let k = SIMD4(col, e), o = SIMD3(x, y, z)
        func d(_ i: Int, _ j: Int) -> SIMD3<Float> {
            let p = a0 + (a1 - a0) * Float(j) / Float(rings), a = Float(i) / Float(seg) * 2 * .pi
            return SIMD3(sinf(p) * cosf(a), cosf(p), sinf(p) * sinf(a))
        }
        for j in 0..<rings { for i in 0..<seg {
            let q = [d(i, j), d(i + 1, j), d(i + 1, j + 1), d(i, j), d(i + 1, j + 1), d(i, j + 1)]
            for p in q { v(o + p * r, simd_normalize(p / r), mat, k) }
        } }
    }
    /// A wall from a to b (plan x, z); the outside is on the right of the direction of travel.
    mutating func wall(_ a: SIMD2<Float>, _ b: SIMD2<Float>, _ y0: Float, _ y1: Float, _ style: Int, _ layer: Int, _ tint: SIMD3<Float>, _ seed: Float,
                       bay: Float = 3, floor fl: Float = 3.2, v0: Float = 0) {
        let L = simd_distance(a, b); guard L > 0.05, y1 > y0 else { return }
        let t = (b - a) / L, n = SIMD3(-t.y, 0, t.x), m = Mat.facade(style, layer), k = SIMD4(tint, seed)
        let by = L / max(1, (L / bay).rounded()), h = y1 - y0
        func p(_ q: SIMD2<Float>, _ y: Float) -> SIMD3<Float> { SIMD3(q.x, y, q.y) }
        let A = SIMD4<Float>(0, v0, by, fl), B = SIMD4<Float>(L, v0, by, fl), C = SIMD4<Float>(L, v0 + h, by, fl), D = SIMD4<Float>(0, v0 + h, by, fl)
        v(p(a, y0), n, m, k, A); v(p(b, y0), n, m, k, B); v(p(b, y1), n, m, k, C); v(p(a, y0), n, m, k, A); v(p(b, y1), n, m, k, C); v(p(a, y1), n, m, k, D)
    }
    /// Four walls: front (+z), right, back, left.
    mutating func walls(_ w: Float, _ d: Float, _ y0: Float, _ y1: Float, _ styles: [Int], _ layer: Int, _ tint: SIMD3<Float>, _ seed: Float,
                        bay: Float = 3, floor fl: Float = 3.2, v0: Float = 0, cx: Float = 0, cz: Float = 0) {
        let q = [SIMD2(cx - w / 2, cz + d / 2), SIMD2(cx + w / 2, cz + d / 2), SIMD2(cx + w / 2, cz - d / 2), SIMD2(cx - w / 2, cz - d / 2)]
        for i in 0..<4 { wall(q[i], q[(i + 1) % 4], y0, y1, styles[i % styles.count], layer, tint, seed, bay: bay, floor: fl, v0: v0) }
    }
    /// Horizontal moulding or parapet that runs round a rectangular building.
    mutating func band(_ w: Float, _ d: Float, _ y0: Float, _ y1: Float, _ proj: Float, _ mat: Int, _ col: SIMD3<Float>, cx: Float = 0, cz: Float = 0, thick: Float = 0.3) {
        let X = w / 2 + proj, Z = d / 2 + proj, t = proj + thick
        box(cx - X, cx + X, y0, y1, cz + Z - t, cz + Z, mat, col, bottom: true); box(cx - X, cx + X, y0, y1, cz - Z, cz - Z + t, mat, col, bottom: true)
        box(cx + X - t, cx + X, y0, y1, cz - Z + t, cz + Z - t, mat, col, bottom: true); box(cx - X, cx - X + t, y0, y1, cz - Z + t, cz + Z - t, mat, col, bottom: true)
    }
    /// Pitched roof with eaves; ridge along x or z; gable ends get the wall material.
    mutating func gable(_ w: Float, _ d: Float, _ y: Float, _ h: Float, over: Float, alongX: Bool, _ mat: Int, _ col: SIMD3<Float>, wall: Int, wallCol: SIMD3<Float>, seed: Float, cx: Float = 0, cz: Float = 0) {
        let L = (alongX ? w : d) / 2, S = (alongX ? d : w) / 2
        func p(_ l: Float, _ y: Float, _ s: Float) -> SIMD3<Float> { alongX ? SIMD3(cx + l, y, cz + s) : SIMD3(cx + s, y, cz - l) }
        let e = L + over * 0.6, k = h / S, y0 = y - over * k, S1 = S + over, t: Float = 0.22
        for sg in [Float(1), -1] {
            quad(p(-e, y0 + t, sg * S1), p(e, y0 + t, sg * S1), p(e, y + h + t, 0), p(-e, y + h + t, 0), mat, col, hint: p(0, 1, sg) - p(0, 0, 0))
            quad(p(-e, y0, sg * S1), p(e, y0, sg * S1), p(e, y + h, 0), p(-e, y + h, 0), Mat.planks, rgb(0.10, 0.07, 0.045), hint: p(0, -1, 0) - p(0, 0, 0))
            quad(p(-e, y0, sg * S1), p(e, y0, sg * S1), p(e, y0 + t, sg * S1), p(-e, y0 + t, sg * S1), Mat.planks, rgb(0.13, 0.09, 0.06), hint: p(0, 0, sg) - p(0, 0, 0))
            for en in [-e, e] { quad(p(en, y0, sg * S1), p(en, y0 + t, sg * S1), p(en, y + h + t, 0), p(en, y + h, 0), Mat.planks, rgb(0.13, 0.09, 0.06), hint: p(en, 0, 0) - p(0, 0, 0)) }
        }
        for en in [-L, L] { tri(p(en, y, -S), p(en, y, S), p(en, y + h, 0), wall, wallCol, hint: p(en, 0, 0) - p(0, 0, 0)) }
    }
    /// Hipped roof (or a mansard's upper slope when `topW` > 0).
    mutating func hip(_ w: Float, _ d: Float, _ y: Float, _ h: Float, over: Float, _ mat: Int, _ col: SIMD3<Float>, inset: Float? = nil, cx: Float = 0, cz: Float = 0, flat: Int = Mat.slate, flatCol: SIMD3<Float>? = nil) {
        let W = w / 2 + over, D = d / 2 + over, i = inset ?? min(W, D), tw = max(W - i, 0), td = max(D - i, 0)
        let b = [SIMD3(cx - W, y, cz + D), SIMD3(cx + W, y, cz + D), SIMD3(cx + W, y, cz - D), SIMD3(cx - W, y, cz - D)]
        let t = [SIMD3(cx - tw, y + h, cz + td), SIMD3(cx + tw, y + h, cz + td), SIMD3(cx + tw, y + h, cz - td), SIMD3(cx - tw, y + h, cz - td)]
        let out = [SIMD3<Float>(0, 1, 1), SIMD3<Float>(1, 1, 0), SIMD3<Float>(0, 1, -1), SIMD3<Float>(-1, 1, 0)]
        for k in 0..<4 { quad(b[k], b[(k + 1) % 4], t[(k + 1) % 4], t[k], mat, col, hint: out[k]) }
        if tw > 0.05, td > 0.05 { quad(t[0], t[1], t[2], t[3], flat, flatCol ?? col, hint: SIMD3(0, 1, 0)) }
        if over > 0.02 { quad(b[0], b[1], b[2], b[3], Mat.planks, rgb(0.12, 0.09, 0.06), hint: SIMD3(0, -1, 0)) }
    }
    /// Smooth skin over a row of closed cross-sections.
    mutating func loft(_ rings: [[SIMD3<Float>]], _ mat: (Int, Int) -> (Int, SIMD3<Float>), caps: Bool = true) {
        let n = rings[0].count, m = rings.count
        func nrm(_ i: Int, _ j: Int) -> SIMD3<Float> {
            let a = rings[max(i - 1, 0)][j], b = rings[min(i + 1, m - 1)][j], p = rings[i][(j + n - 1) % n], q = rings[i][(j + 1) % n]
            let c = simd_cross(q - p, b - a); return simd_length_squared(c) > 1e-14 ? simd_normalize(c) : SIMD3(0, 1, 0)
        }
        var mid = SIMD3<Float>.zero; for p in rings[m / 2] { mid += p / Float(n) }
        let flip: Float = simd_dot(nrm(m / 2, 0), rings[m / 2][0] - mid) < 0 ? -1 : 1
        for i in 0..<(m - 1) { for j in 0..<n {
            let k = (j + 1) % n, (mt, cl) = mat(i, j), col = SIMD4(cl, 0)
            for (a, b) in [(i, j), (i, k), (i + 1, k), (i, j), (i + 1, k), (i + 1, j)] { v(rings[a][b], nrm(a, b) * flip, mt, col) }
        } }
        if caps { for i in [0, m - 1] {
            var ctr = SIMD3<Float>.zero; for p in rings[i] { ctr += p / Float(n) }
            let hint = rings[i][0] - rings[i == 0 ? 1 : m - 2][0]
            for j in 0..<n { let (mt, cl) = mat(min(i, m - 2), j); tri(rings[i][j], rings[i][(j + 1) % n], ctr, mt, cl, hint: SIMD3(0, 0, hint.z)) }
        } }
    }
}

// MARK: - Trees

struct CityTreeVertex { var px, py, pz, nx, ny, nz, u, v: Float; var m: UInt32; var ao: Float; var cx: Float = 0, cz: Float = 0 }
struct CityTreeMesh { var vertices: [CityTreeVertex] = []; var indices: [UInt32] = [] }

enum CityTreeKind: Int, CaseIterable { case broadA, broadB, broadC, firA, firB, palm, acacia, bush, grass,
    wheat, barley, oats, millet, sorghum, rice, flax, maize, cane, banana, taro, vine, olive, fig, datePalm, peas, beans, potato, turnip, cabbage }

struct CityTreeBuilder {
    var mesh = CityTreeMesh(), rng: SplitMix64
    init(seed: UInt64) { rng = SplitMix64(seed: seed) }
    mutating func r(_ a: Float, _ b: Float) -> Float { a + (b - a) * rng.nextFloat() }

    mutating func tube(_ pts: [(SIMD3<Float>, Float)], sides: Int, mat: UInt32) {
        while mesh.vertices.count % 4 != 0 { mesh.vertices.append(CityTreeVertex(px: 0, py: 0, pz: 0, nx: 0, ny: 1, nz: 0, u: 0, v: 0, m: 0, ao: 1)) }
        let base = UInt32(mesh.vertices.count); var len: Float = 0
        for (i, q) in pts.enumerated() {
            if i > 0 { len += simd_distance(q.0, pts[i - 1].0) }
            let d = simd_normalize(pts[min(i + 1, pts.count - 1)].0 - pts[max(i - 1, 0)].0)
            let a = simd_normalize(simd_cross(d, abs(d.x) < 0.9 ? SIMD3(1, 0, 0) : SIMD3(0, 0, 1))), b = simd_cross(d, a)
            for s in 0...sides {
                let t = Float(s) / Float(sides) * 2 * .pi, n = a * cosf(t) + b * sinf(t), p = q.0 + n * q.1
                mesh.vertices.append(CityTreeVertex(px: p.x, py: p.y, pz: p.z, nx: n.x, ny: n.y, nz: n.z, u: Float(s) / Float(sides) * max(1, (q.1 * 6).rounded()), v: len * 0.8, m: mat, ao: min(1, 0.55 + q.0.y * 0.1)))
            }
        }
        let w = UInt32(sides + 1)
        for i in 0..<UInt32(pts.count - 1) { for s in 0..<UInt32(sides) {
            let a = base + i * w + s; mesh.indices += [a, a + 1, a + w + 1, a, a + w + 1, a + w]
        } }
    }
    /// A foliage card whose stem sits at `p` and grows along `dir`.
    mutating func card(_ p: SIMD3<Float>, _ dir: SIMD3<Float>, _ side: SIMD3<Float>, _ len: Float, _ wid: Float, normal: SIMD3<Float>, mat: UInt32, ao: (Float, Float), sag: Float = 0) {
        while mesh.vertices.count % 4 != 0 { mesh.vertices.append(mesh.vertices[mesh.vertices.count - 1]) }
        let b = UInt32(mesh.vertices.count), tip = p + dir * len + SIMD3(0, -sag, 0)
        for (q, u, v, a) in [(p - side * wid / 2, Float(0), Float(1), ao.0), (p + side * wid / 2, 1, 1, ao.0), (tip + side * wid / 2, 1, 0, ao.1), (tip - side * wid / 2, 0, 0, ao.1)] {
            mesh.vertices.append(CityTreeVertex(px: q.x, py: q.y, pz: q.z, nx: normal.x, ny: normal.y, nz: normal.z, u: u, v: v, m: mat, ao: a))
        }
        mesh.indices += [b, b + 1, b + 2, b, b + 2, b + 3]
    }
    mutating func sphereDir() -> SIMD3<Float> { let y = r(-1, 1), a = r(0, 2 * .pi), q = sqrtf(1 - y * y); return SIMD3(q * cosf(a), y, q * sinf(a)) }

    mutating func crown(clumps: [(SIMD3<Float>, SIMD3<Float>)], center: SIMD3<Float>, cards: Int, size: Float, mat: UInt32, rooted: Bool = false) {
        for k in 0..<cards {
            let cl = clumps[k % clumps.count], d = sphereDir(), rad = powf(r(0.15, 1), 0.45)
            let p = cl.0 + d * cl.1 * rad * 0.82
            let grow = simd_normalize(d + SIMD3(0, 0.35, 0) + sphereDir() * 0.55)
            let side = simd_normalize(simd_cross(grow, sphereDir()))
            let n = simd_normalize(simd_normalize(p - center) * 0.75 + d * 0.65 + SIMD3(0, 0.25, 0))
            let ao = (0.30 + 0.60 * rad) * (0.68 + 0.32 * (d.y * 0.5 + 0.5)), s = size * r(0.8, 1.2)
            card(p - grow * s * 0.4, grow, side, s, s, normal: n, mat: mat, ao: (ao * 0.8, min(1, ao * 1.1)))
            if rooted { for i in (mesh.vertices.count - 4)..<mesh.vertices.count { mesh.vertices[i].cx = cl.0.x; mesh.vertices[i].cz = cl.0.z } }
        }
    }

    static func make(_ kind: CityTreeKind, lod: Int) -> CityTreeMesh {
        var b = CityTreeBuilder(seed: UInt64(kind.rawValue) &* 977 &+ 41)
        switch kind {
        case .broadA, .broadB, .broadC:
            let i = Float(kind.rawValue), trunk: Float = 2.6 + 0.4 * i, H: Float = 9.5 + 1.2 * i, R: Float = 3.5 - 0.35 * i
            let ctr = SIMD3<Float>(0, trunk + (H - trunk) * 0.48, 0)
            var clumps: [(SIMD3<Float>, SIMD3<Float>)] = [(ctr + SIMD3(0, 0.6, 0), SIMD3(R * 0.62, (H - trunk) * 0.42, R * 0.62))]
            var top = SIMD3<Float>(b.r(-0.2, 0.2), trunk, b.r(-0.2, 0.2))
            b.tube([(SIMD3(0, -0.4, 0), 0.30), (SIMD3(0, 0.25, 0), 0.21), (top, 0.16), (top + SIMD3(0.1, 2.4, -0.1), 0.09), (top + SIMD3(0, 4.4, 0), 0.03)], sides: lod == 0 ? 9 : 5, mat: 0)
            for k in 0..<9 {
                let a = Float(k) * 2.4 + b.r(-0.3, 0.3), y = trunk + 0.9 + Float(k) / 9 * (H - trunk) * 0.72, q = R * 0.68 * sinf(.pi * min(0.95, 0.28 + Float(k) / 9 * 0.62))
                let e = SIMD3(cosf(a) * q, y + b.r(0, 0.6), sinf(a) * q); top.y = trunk + Float(k) * 0.42
                clumps.append((e, SIMD3(1.25, 0.95, 1.25) * b.r(0.85, 1.25)))
                if lod == 0 { b.tube([(top, 0.075), ((top + e) * 0.5 + SIMD3(0, 0.35, 0), 0.05), (e, 0.018)], sides: 5, mat: 0) }
            }
            if lod == 0 { b.crown(clumps: clumps, center: ctr, cards: 900, size: 0.82, mat: 2) }
            else if lod == 1 { b.crown(clumps: clumps, center: ctr, cards: 230, size: 1.6, mat: 2) }
            else { b.crown(clumps: clumps, center: ctr, cards: 60, size: 2.8, mat: 2) }
        case .firA, .firB:
            let H: Float = kind == .firA ? 15 : 11, R: Float = kind == .firA ? 2.7 : 2.4
            b.tube([(SIMD3(0, -0.4, 0), 0.26), (SIMD3(0, H * 0.5, 0), 0.13), (SIMD3(0, H * 0.97, 0), 0.02)], sides: lod == 0 ? 8 : 4, mat: 0)
            let layers = [30, 15, 7][lod], per = [9, 7, 5][lod]
            for l in 0..<layers {
                let t = Float(l) / Float(layers), y = 1.1 + (H - 1.3) * t, len = R * powf(1 - t, 0.82) + 0.35
                for k in 0..<per {
                    let a = Float(k) / Float(per) * 2 * .pi + Float(l) * 1.13 + b.r(-0.2, 0.2), d = simd_normalize(SIMD3(cosf(a), 0.18 - 0.55 * (1 - t), sinf(a)))
                    let side = simd_normalize(simd_cross(SIMD3(0, 1, 0), d) + SIMD3(0, b.r(-0.35, 0.35), 0)), L = len * b.r(0.85, 1.12)
                    b.card(SIMD3(0, y, 0), d, side, L, L * (lod == 0 ? 0.80 : lod == 1 ? 1.0 : 1.5), normal: simd_normalize(SIMD3(cosf(a) * 0.8, 0.65, sinf(a) * 0.8)), mat: 3, ao: (0.28, 1.0), sag: len * 0.10)
                }
            }
            b.card(SIMD3(0, H - 1.0, 0), SIMD3(0, 1, 0), SIMD3(1, 0, 0), 1.3, 0.7, normal: SIMD3(0, 1, 0), mat: 3, ao: (0.8, 1))
        case .palm:
            let H: Float = 8.5; let top = SIMD3<Float>(0.9, H, 0.2)
            b.tube([(SIMD3(0, -0.4, 0), 0.26), (SIMD3(0.05, 0.8, 0), 0.19), (SIMD3(0.35, H * 0.5, 0.05), 0.15), (top, 0.14)], sides: lod == 0 ? 10 : 5, mat: 1)
            let n = [26, 18, 11][lod]
            for k in 0..<n {
                let a = Float(k) * 2.39996, up = 0.95 - 1.15 * Float(k) / Float(n), L = b.r(2.7, 3.4); let h = SIMD3(cosf(a), 0, sinf(a)), side = SIMD3(-sinf(a), 0, cosf(a))
                // Two leaning halves joined at the midrib, bent down along their length.
                var p = top, d = simd_normalize(h + SIMD3(0, up, 0)); let segs = lod == 0 ? 5 : 3
                for s in 0..<segs {
                    let q = p + d * L / Float(segs), nd = simd_normalize(d + SIMD3(0, -1.5 / Float(segs), 0)), v0 = 1 - Float(s) / Float(segs), v1 = 1 - Float(s + 1) / Float(segs)
                    for sg in [Float(-1), 1] {
                        while b.mesh.vertices.count % 4 != 0 { b.mesh.vertices.append(b.mesh.vertices[b.mesh.vertices.count - 1]) }
                        let i = UInt32(b.mesh.vertices.count), out = simd_normalize(side * sg + SIMD3(0, -0.45, 0)) * 0.85, nn = simd_normalize(SIMD3(0, 1, 0) + h * 0.3 + side * sg * 0.4)
                        for (pt, u, vv) in [(p, Float(0.5), v0), (p + out, 0.5 + 0.5 * sg, v0), (q + out, 0.5 + 0.5 * sg, v1), (q, 0.5, v1)] {
                            b.mesh.vertices.append(CityTreeVertex(px: pt.x, py: pt.y, pz: pt.z, nx: nn.x, ny: nn.y, nz: nn.z, u: u, v: vv, m: 4, ao: s == 0 ? 0.6 : 1))
                        }
                        b.mesh.indices += [i, i + 1, i + 2, i, i + 2, i + 3]
                    }
                    p = q; d = nd
                }
            }
        case .acacia:
            let H: Float = 6.2; var clumps: [(SIMD3<Float>, SIMD3<Float>)] = []
            b.tube([(SIMD3(0, -0.4, 0), 0.24), (SIMD3(0.15, 1.8, 0), 0.15), (SIMD3(0.1, 2.4, 0), 0.12)], sides: lod == 0 ? 8 : 5, mat: 0)
            for k in 0..<9 {
                let a = Float(k) * 2.4, q = 0.6 + 2.6 * sqrtf(Float(k) / 9), e = SIMD3(cosf(a) * q, H - q * 0.16, sinf(a) * q)
                clumps.append((e, SIMD3(1.35, 0.42, 1.35)))
                b.tube([(SIMD3(0.1, 2.3, 0), 0.08), (SIMD3(e.x * 0.45, 3.9, e.z * 0.45), 0.055), (e, 0.02)], sides: lod == 0 ? 5 : 3, mat: 0)
            }
            b.crown(clumps: clumps, center: SIMD3(0, 3.4, 0), cards: [460, 150, 40][lod], size: [0.9, 1.5, 2.8][lod], mat: 5)
        case .bush:
            b.crown(clumps: [(SIMD3(0, 0.55, 0), SIMD3(0.75, 0.6, 0.75)), (SIMD3(0.5, 0.42, 0.2), SIMD3(0.5, 0.42, 0.5)), (SIMD3(-0.4, 0.45, -0.3), SIMD3(0.5, 0.45, 0.5))], center: SIMD3(0, 0.2, 0), cards: [130, 50, 16][lod], size: [0.42, 0.7, 1.2][lod], mat: 5)
        case .grass:
            for k in 0..<[5, 3, 2][lod] {
                let a = Float(k) * 1.9, d = SIMD3(cosf(a), 0, sinf(a))
                b.card(SIMD3(b.r(-0.12, 0.12), -0.03, b.r(-0.12, 0.12)), simd_normalize(SIMD3(b.r(-0.2, 0.2), 1, b.r(-0.2, 0.2))), d, b.r(0.38, 0.6), 0.6, normal: SIMD3(0, 1, 0), mat: 6, ao: (0.45, 1))
            }
        default: return crop(kind, lod: lod)
        }
        return b.mesh
    }
}

// MARK: - Vehicles and street furniture (instanced; colour alpha −2 takes the instance's paint)

enum CityProp: Int, CaseIterable { case sedan, hatch, suv, van, bus, oldCar, cart, lampModern, lampOld, lampTorch, bench, bin, signal, bollard, stall, crate, barrel, planter, stallOld, trawler, yacht, sailOld, canoe, railExpress, railCoach, railSteam, railWagon, jet, basket, firewood,
    rowboat, workBoat, longship, merchantman, cog, cogSail, carrack, carrackSail, barque, barqueSail, steamer, tug, boxShip, liner, barge,
    craneTop, craneHook, craneRope, digger }

enum CityPropBuilder {
    static let rubber = rgb(0.018, 0.018, 0.019), chrome = rgb(0.62, 0.62, 0.62), dark = rgb(0.02, 0.021, 0.023)

    static func make(_ kind: CityProp) -> [CityVertex] {
        var f = CityForge(); f.place(x: 0, y: 0, z: 0, yaw: 0)
        switch kind {
        case .craneTop, .craneHook, .craneRope, .digger: CityMachines.make(kind, &f)
        case .sedan: car(&f, L: 4.6, W: 1.82, H: 1.45, belt: 0.92, hood: 1.25, trunk: 0.85, rake: 0.75, rear: 0.62, wheel: 0.33)
        case .hatch: car(&f, L: 4.1, W: 1.78, H: 1.50, belt: 0.95, hood: 1.0, trunk: 0.12, rake: 0.72, rear: 0.38, wheel: 0.32)
        case .suv: car(&f, L: 4.7, W: 1.92, H: 1.74, belt: 1.10, hood: 1.15, trunk: 0.10, rake: 0.55, rear: 0.30, wheel: 0.38)
        case .van: car(&f, L: 5.4, W: 2.0, H: 2.30, belt: 1.25, hood: 0.75, trunk: 0.05, rake: 0.55, rear: 0.08, wheel: 0.35, panel: true)
        case .bus: bus(&f)
        case .oldCar: oldCar(&f)
        case .cart:
            f.box(-0.75, 0.75, 0.75, 0.85, -1.2, 1.2, Mat.planks, rgb(0.22, 0.14, 0.08), bottom: true)
            for x in [Float(-0.75), 0.70] { f.box(x, x + 0.05, 0.85, 1.25, -1.2, 1.2, Mat.weathered, rgb(0.24, 0.17, 0.10)) }
            f.box(-0.7, 0.7, 0.85, 1.2, -1.2, -1.15, Mat.weathered, rgb(0.24, 0.17, 0.10))
            for x in [Float(-0.45), 0.45] { f.beam(SIMD3(x, 0.78, 1.2), SIMD3(x, 0.55, 3.1), 0.08, Mat.timber, rgb(0.22, 0.15, 0.09)) }
            for x in [Float(-0.86), 0.86] { spokes(&f, x, 0.62, -0.1, 0.62) }
            f.dome(0, 0.9, -0.1, SIMD3(0.62, 0.45, 0.95), 0, 1.57, 12, 4, Mat.thatch, rgb(0.45, 0.33, 0.14))
        case .lampModern:
            f.cylinder(0, 0, 0, 0.5, 0.13, 0.11, 10, Mat.metal, rgb(0.16, 0.17, 0.18)); f.cylinder(0, 0, 0.5, 8.6, 0.085, 0.055, 10, Mat.metal, rgb(0.20, 0.21, 0.22))
            f.beam(SIMD3(0, 8.5, 0), SIMD3(0, 8.9, 1.7), 0.075, Mat.metal, rgb(0.20, 0.21, 0.22))
            f.box(-0.13, 0.13, 8.84, 8.95, 1.35, 2.15, Mat.paint, rgb(0.10, 0.10, 0.11)); f.box(-0.10, 0.10, 8.81, 8.84, 1.42, 2.08, Mat.emissive, rgb(1, 0.78, 0.5), e: 6, bottom: true)
        case .lampOld:
            let iron = rgb(0.022, 0.028, 0.026)
            f.cylinder(0, 0, 0, 0.35, 0.18, 0.15, 10, Mat.paint, iron); f.cylinder(0, 0, 0.35, 0.95, 0.10, 0.075, 10, Mat.paint, iron); f.cylinder(0, 0, 0.95, 3.4, 0.05, 0.038, 10, Mat.paint, iron)
            f.beam(SIMD3(-0.35, 3.05, 0), SIMD3(0.35, 3.05, 0), 0.035, Mat.paint, iron)
            f.cylinder(0, 0, 3.4, 3.5, 0.07, 0.16, 6, Mat.paint, iron); f.cylinder(0, 0, 3.5, 3.95, 0.13, 0.20, 6, Mat.emissive, rgb(1, 0.70, 0.38), e: 5)
            for k in 0..<6 { let a = Float(k) / 6 * 2 * .pi; f.beam(SIMD3(cosf(a) * 0.135, 3.5, sinf(a) * 0.135), SIMD3(cosf(a) * 0.205, 3.95, sinf(a) * 0.205), 0.02, Mat.paint, iron) }
            f.cylinder(0, 0, 3.95, 4.2, 0.24, 0.04, 6, Mat.paint, iron); f.cylinder(0, 0, 4.2, 4.35, 0.025, 0.01, 6, Mat.paint, iron)
        case .lampTorch:
            f.cylinder(0, 0, -0.2, 2.2, 0.07, 0.055, 7, Mat.timber, rgb(0.17, 0.11, 0.07)); f.cylinder(0, 0, 2.15, 2.4, 0.08, 0.15, 8, Mat.paint, rgb(0.03, 0.03, 0.03)); f.cylinder(0, 0, 2.38, 2.7, 0.12, 0.01, 8, Mat.emissive, rgb(1, 0.42, 0.10), e: 8)
        case .bench:
            for x in [Float(-0.75), 0.75] { f.box(x - 0.03, x + 0.03, 0, 0.44, -0.22, 0.20, Mat.paint, dark); f.beam(SIMD3(x, 0.42, -0.2), SIMD3(x, 0.88, -0.32), 0.05, Mat.paint, dark) }
            for k in 0..<4 { let z = -0.18 + Float(k) * 0.115; f.box(-0.95, 0.95, 0.44, 0.475, z, z + 0.095, Mat.planks, rgb(0.26, 0.15, 0.08), bottom: true) }
            for k in 0..<3 { let y = 0.55 + Float(k) * 0.115; f.box(-0.95, 0.95, y, y + 0.09, -0.27 - Float(k) * 0.03, -0.24 - Float(k) * 0.03, Mat.planks, rgb(0.26, 0.15, 0.08)) }
        case .bin:
            f.cylinder(0, 0, 0, 0.85, 0.24, 0.27, 14, Mat.paint, rgb(0.03, 0.05, 0.045), closed: false); f.cylinder(0, 0, 0.85, 0.95, 0.30, 0.22, 14, Mat.metal, rgb(0.3, 0.3, 0.3), cap: Mat.paint, capCol: dark)
        case .signal:
            f.cylinder(0, 0, 0, 3.4, 0.07, 0.055, 8, Mat.paint, rgb(0.06, 0.065, 0.07)); f.box(-0.16, 0.16, 2.45, 3.35, 0.06, 0.28, Mat.paint, dark, bottom: true)
            for (k, c) in [rgb(0.9, 0.04, 0.02), rgb(0.35, 0.18, 0.01), rgb(0.01, 0.16, 0.06)].enumerated() { let y = 3.2 - Float(k) * 0.29; f.dome(0, y, 0.28, SIMD3(0.10, 0.10, 0.03), 0, .pi, 12, 4, Mat.emissive, c, e: k == 0 ? 8 : 0.4) }
        case .bollard: f.cylinder(0, 0, 0, 0.85, 0.07, 0.06, 10, Mat.paint, rgb(0.03, 0.03, 0.035)); f.dome(0, 0.85, 0, SIMD3(0.085, 0.07, 0.085), 0, 1.6, 10, 3, Mat.paint, rgb(0.03, 0.03, 0.035))
        case .stall, .stallOld:
            for x in [Float(-1.3), 1.3] { for z in [Float(-0.9), 0.9] { f.beam(SIMD3(x, 0, z), SIMD3(x, z > 0 ? 2.15 : 2.55, z), 0.07, Mat.timber, rgb(0.24, 0.16, 0.10)) } }
            for k in 0..<8 { let x0 = -1.5 + Float(k) * 0.375; let a = k % 2 == 0 || kind == .stallOld
                var p = f; let c0 = SIMD4<Float>(a ? rgb(0, 0, 0) : rgb(0.62, 0.58, 0.48), a ? -2 : 0); let n = simd_normalize(SIMD3<Float>(0, 1, 0.22))
                let q = [SIMD3(x0, 2.12, 1.15), SIMD3(x0 + 0.375, 2.12, 1.15), SIMD3(x0 + 0.375, 2.62, -1.1), SIMD3(x0, 2.62, -1.1)]
                for i in [0, 1, 2, 0, 2, 3] { p.v(q[i], n, Mat.linen, c0) }
                let v = [SIMD3(x0, 1.88, 1.17), SIMD3(x0 + 0.375, 1.88, 1.17), SIMD3(x0 + 0.375, 2.12, 1.15), SIMD3(x0, 2.12, 1.15)]
                for i in [0, 1, 2, 0, 2, 3] { p.v(v[i], SIMD3(0, 0, 1), Mat.linen, c0) }
                f = p }
            f.box(-1.25, 1.25, 0.78, 0.84, -0.35, 0.95, Mat.planks, rgb(0.28, 0.19, 0.11), bottom: true)
            for x in [Float(-1.15), 1.10] { f.box(x, x + 0.06, 0, 0.78, 0.8, 0.86, Mat.timber, rgb(0.24, 0.16, 0.10)); f.box(x, x + 0.06, 0, 0.78, -0.3, -0.24, Mat.timber, rgb(0.24, 0.16, 0.10)) }
            let goods = [rgb(0.55, 0.05, 0.03), rgb(0.60, 0.26, 0.03), rgb(0.12, 0.26, 0.04), rgb(0.55, 0.42, 0.06)]
            var rng = SplitMix64(seed: 7)
            for g in 0..<4 { let x = -1.2 + Float(g) * 0.61; f.box(x, x + 0.55, 0.84, 0.97, -0.2, 0.85, Mat.weathered, rgb(0.30, 0.21, 0.12))
                for _ in 0..<34 { f.dome(x + 0.06 + rng.nextFloat() * 0.43, 0.98 + rng.nextFloat() * 0.05, -0.12 + rng.nextFloat() * 0.88, SIMD3(repeating: 0.05), 0, 1.8, 6, 3, Mat.paint, goods[g] * (0.75 + 0.5 * rng.nextFloat())) } }
        case .crate:
            f.box(-0.4, 0.4, 0, 0.62, -0.4, 0.4, Mat.planks, rgb(0.30, 0.21, 0.12))
            for y in [Float(0), 0.54] { f.band(0.8, 0.8, y, y + 0.09, 0.02, Mat.timber, rgb(0.25, 0.17, 0.10), thick: 0.02) }
        case .barrel:
            let w = rgb(0.24, 0.15, 0.08); f.cylinder(0, 0, 0, 0.45, 0.26, 0.33, 14, Mat.timber, w, closed: false); f.cylinder(0, 0, 0.45, 0.9, 0.33, 0.26, 14, Mat.timber, w)
            for y in [Float(0.12), 0.70] { f.cylinder(0, 0, y, y + 0.05, 0.312, 0.312, 14, Mat.metal, rgb(0.12, 0.11, 0.10), closed: false) }
        case .trawler, .yacht, .sailOld, .canoe, .railExpress, .railCoach, .railSteam, .railWagon, .jet: makeMover(kind, &f)
        case .rowboat, .workBoat, .longship, .merchantman, .cog, .cogSail, .carrack, .carrackSail, .barque, .barqueSail, .steamer, .tug, .boxShip, .liner, .barge: makeShip(kind, &f)
        case .basket: var a = CityArchitect(); a.rng = SplitMix64(seed: 5); a.basket(-0.28, 0); a.basket(0.30, 0.10); f = a.f
        case .firewood: var a = CityArchitect(); a.rng = SplitMix64(seed: 9); a.firewood(0, 0); f = a.f
        case .planter: f.box(-0.8, 0.8, 0, 0.5, -0.35, 0.35, Mat.concreteWorn, rgb(0.36, 0.35, 0.33), top: Mat.soil, topCol: rgb(0.08, 0.05, 0.03))
        }
        if kind == .bench { for i in f.out.indices { f.out[i].uv.z = 2 } }; return f.out
    }

    static func wheel(_ f: inout CityForge, _ x: Float, _ z: Float, _ r: Float, _ w: Float) {
        let n = 22, sg: Float = x > 0 ? 1 : -1
        func ring(_ rad: Float, _ xx: Float, _ i: Int) -> SIMD3<Float> { let a = Float(i) / Float(n) * 2 * .pi; return SIMD3(xx, r + sinf(a) * rad, z + cosf(a) * rad) }
        let xo = x + sg * w * 0.5, xi = x - sg * w * 0.5
        for i in 0..<n {
            let a = Float(i) / Float(n) * 2 * .pi, b = Float(i + 1) / Float(n) * 2 * .pi, n0 = SIMD3(0, sinf(a), cosf(a)), n1 = SIMD3(0, sinf(b), cosf(b)), k = SIMD4(rubber, 0)
            for (p, q) in [(ring(r, xi, i), n0), (ring(r, xi, i + 1), n1), (ring(r, xo, i + 1), n1), (ring(r, xi, i), n0), (ring(r, xo, i + 1), n1), (ring(r, xo, i), n0)] { f.v(p, q, Mat.paint, k) }
            f.quad(ring(r, xo, i), ring(r, xo, i + 1), ring(r * 0.66, xo + sg * 0.012, i + 1), ring(r * 0.66, xo + sg * 0.012, i), Mat.paint, rubber, hint: SIMD3(sg, 0, 0))
            let spoke = i % 4 < 2
            f.quad(ring(r * 0.66, xo + sg * 0.005, i), ring(r * 0.66, xo + sg * 0.005, i + 1), ring(r * 0.16, xo + sg * 0.02, i + 1), ring(r * 0.16, xo + sg * 0.02, i), spoke ? Mat.metal : Mat.paint, spoke ? rgb(0.42, 0.43, 0.44) : dark, hint: SIMD3(sg, 0, 0))
            f.tri(ring(r * 0.16, xo + sg * 0.02, i), ring(r * 0.16, xo + sg * 0.02, i + 1), SIMD3(xo + sg * 0.03, r, z), Mat.metal, rgb(0.35, 0.36, 0.37), hint: SIMD3(sg, 0, 0))
        }
    }
    static func spokes(_ f: inout CityForge, _ x: Float, _ y: Float, _ z: Float, _ r: Float, _ mat: Int = Mat.timber, _ wood: SIMD3<Float> = rgb(0.18, 0.12, 0.07)) {
        let n = mat == Mat.timber ? 16 : 28
        for i in 0..<n {
            let a = Float(i) / Float(n) * 2 * .pi, b = Float(i + 1) / Float(n) * 2 * .pi
            f.beam(SIMD3(x, y + sinf(a) * r, z + cosf(a) * r), SIMD3(x, y + sinf(b) * r, z + cosf(b) * r), 0.075, mat, wood)
            if i % 2 == 0 { f.beam(SIMD3(x, y, z), SIMD3(x, y + sinf(a) * r, z + cosf(a) * r), 0.045, mat, wood) }
        }
    }
    /// Rounded cross-section of a car body between y0 and y1.
    private static func section(_ w: Float, _ y0: Float, _ y1: Float, _ z: Float, tumble: Float, round: Float) -> [SIMD3<Float>] {
        let h = y1 - y0, r = min(round, h * 0.45), W = w / 2, T = W - tumble
        var p: [SIMD3<Float>] = [SIMD3(-W + 0.10, y0, z), SIMD3(W - 0.10, y0, z), SIMD3(W, y0 + min(0.12, h * 0.3), z), SIMD3(W + 0.005, y0 + h * 0.5, z)]
        for k in 0...4 { let a = Float(k) / 4 * .pi / 2; p.append(SIMD3(T - r + cosf(a) * r, y1 - r * 0.62 + sinf(a) * r * 0.62, z)) }
        for k in 0...4 { let a = Float.pi / 2 + Float(k) / 4 * .pi / 2; p.append(SIMD3(-T + r + cosf(a) * r, y1 - r * 0.62 + sinf(a) * r * 0.62, z)) }
        p.append(SIMD3(-W - 0.005, y0 + h * 0.5, z)); p.append(SIMD3(-W, y0 + min(0.12, h * 0.3), z)); return p
    }
    private static func car(_ f: inout CityForge, L: Float, W: Float, H: Float, belt: Float, hood: Float, trunk: Float, rake: Float, rear: Float, wheel r: Float, panel: Bool = false) {
        let z1 = L / 2, z0 = -L / 2, g: Float = 0.20
        // Lower body: nose, bonnet, waist and tail.
        let st: [(Float, Float, Float, Float)] = [(z0, W * 0.80, g + 0.18, belt - 0.16), (z0 + 0.05, W * 0.92, g + 0.08, belt - 0.05), (z0 + 0.22, W * 0.985, g + 0.02, belt), (z0 + 0.8, W, g, belt + 0.01), (0, W, g, belt),
            (z1 - hood - 0.2, W, g, belt - 0.02), (z1 - hood * 0.55, W * 0.99, g, belt - 0.09), (z1 - 0.28, W * 0.96, g + 0.02, belt - 0.19), (z1 - 0.08, W * 0.88, g + 0.06, belt - 0.29), (z1, W * 0.74, g + 0.14, belt - 0.40)]
        // Dense stations so the wheel arches can be cut in.
        var zs: [Float] = []; for i in 0..<(st.count - 1) { let n = max(1, Int((st[i + 1].0 - st[i].0) / 0.09)); for k in 0..<n { zs.append(st[i].0 + (st[i + 1].0 - st[i].0) * Float(k) / Float(n)) } }; zs.append(z1)
        let wf = z1 - 0.86, wr = z0 + 0.88; var rings: [[SIMD3<Float>]] = []
        for z in zs {
            var i = 0; while i < st.count - 2 && z > st[i + 1].0 { i += 1 }
            let t = (z - st[i].0) / (st[i + 1].0 - st[i].0), a = st[i], b = st[i + 1]
            var p = section(a.1 + (b.1 - a.1) * t, a.2 + (b.2 - a.2) * t, a.3 + (b.3 - a.3) * t, z, tumble: 0.05, round: 0.16)
            for wz in [wf, wr] { let d = abs(z - wz), R = r + 0.07; if d < R { let y = r + sqrtf(R * R - d * d); for k in [2, 3, p.count - 2, p.count - 1] { p[k].y = max(p[k].y, k == 3 || k == p.count - 2 ? y + 0.03 : y) }; for k in [0, 1] { p[k].y = max(p[k].y, y * 0.92); p[k].x *= 0.92 } } }
            rings.append(p)
        }
        let paint = SIMD4<Float>(0, 0, 0, -2)
        var g0 = CityForge(); g0.place(x: 0, y: 0, z: 0, yaw: 0)
        g0.loft(rings, { _, j in j == 0 ? (Mat.paint, dark) : (Mat.car, rgb(1, 1, 1)) })
        for v in g0.out { var q = v; if Int(v.normal.w) == Mat.car { q.color = paint }; f.out.append(q) }
        // Cabin: glass all round, painted roof and pillars.
        let c0 = z0 + trunk, c1 = z1 - hood, w1 = W - 0.10, w2 = W - 0.42, yb = belt - 0.06
        func cab(_ x: Float, _ y: Float, _ z: Float) -> SIMD3<Float> { SIMD3(x, y, z) }
        let B = [cab(-w1 / 2, yb, c1), cab(w1 / 2, yb, c1), cab(w1 / 2, yb, c0), cab(-w1 / 2, yb, c0)], T = [cab(-w2 / 2, H - 0.05, c1 - rake), cab(w2 / 2, H - 0.05, c1 - rake), cab(w2 / 2, H - 0.05, c0 + rear), cab(-w2 / 2, H - 0.05, c0 + rear)]
        let hints = [SIMD3<Float>(0, 0.3, 1), SIMD3<Float>(1, 0.2, 0), SIMD3<Float>(0, 0.3, -1), SIMD3<Float>(-1, 0.2, 0)]
        func painted(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>, _ d: SIMD3<Float>, _ h: SIMD3<Float>) { let s = f.out.count; f.quad(a, b, c, d, Mat.car, rgb(1, 1, 1), hint: h); for i in s..<f.out.count { f.out[i].color = paint } }
        for k in 0..<4 {
            let a = B[k], b = B[(k + 1) % 4], c = T[(k + 1) % 4], d = T[k], h = hints[k], n = simd_normalize(simd_cross(b - a, d - a)) * 0.006 * (simd_dot(simd_cross(b - a, d - a), h) < 0 ? -1 : 1)
            if panel && k != 0 && k % 2 == 1 {   // van side: window only by the driver
                let front = k == 1 ? 0 : 1; painted(a, b, c, d, h)
                let u0: Float = front == 0 ? 0.05 : 0.72, u1: Float = front == 0 ? 0.28 : 0.95
                func P(_ u: Float, _ v: Float) -> SIMD3<Float> { let lo = a + (b - a) * u, hi = d + (c - d) * u; return lo + (hi - lo) * v + n }
                f.quad(P(u0, 0.12), P(u1, 0.12), P(u1, 0.86), P(u0, 0.86), Mat.glass, rgb(0.06, 0.07, 0.08), hint: h); continue
            }
            f.quad(a, b, c, d, Mat.glass, rgb(0.055, 0.065, 0.075), hint: h)
            func P(_ u: Float, _ v: Float) -> SIMD3<Float> { let lo = a + (b - a) * u, hi = d + (c - d) * u; return lo + (hi - lo) * v + n }
            let e: Float = k % 2 == 1 ? 0.028 : 0.045
            painted(P(0, 0), P(e, 0), P(e, 1), P(0, 1), h); painted(P(1 - e, 0), P(1, 0), P(1, 1), P(1 - e, 1), h); painted(P(0, 0.93), P(1, 0.93), P(1, 1), P(0, 1), h); painted(P(0, 0), P(1, 0), P(1, 0.07), P(0, 0.07), h)
            if k % 2 == 1 { f.quad(P(0.50, 0.05), P(0.53, 0.05), P(0.53, 0.95), P(0.50, 0.95), Mat.paint, dark, hint: h) }
        }
        var roof: [[SIMD3<Float>]] = []; let rz0 = c0 + rear - 0.03, rz1 = c1 - rake + 0.03
        for k in 0...8 { let t = Float(k) / 8, z = rz0 + (rz1 - rz0) * t, bow = sinf(.pi * t) * 0.05; var ring: [SIMD3<Float>] = []; for j in 0...10 { let u = Float(j) / 10 * 2 - 1; ring.append(SIMD3(u * (w2 / 2 + 0.01), H - 0.05 + (bow + 0.035) * (1 - powf(abs(u), 3)), z)) }; for j in (0...10).reversed() { let u = Float(j) / 10 * 2 - 1; ring.append(SIMD3(u * (w2 / 2), H - 0.07, z)) }; roof.append(ring) }
        let s = f.out.count; f.loft(roof, { _, _ in (Mat.car, rgb(1, 1, 1)) }); for i in s..<f.out.count { f.out[i].color = paint; if f.out[i].normal.y < 0, f.out[i].pos.y > (H - 0.055) * cityMetre { f.out[i].normal = SIMD4(-f.out[i].normal.x, -f.out[i].normal.y, -f.out[i].normal.z, f.out[i].normal.w) } }
        for x in [-W / 2 + 0.10, W / 2 - 0.10] { CityPropBuilder.wheel(&f, x, wf, r, 0.21); CityPropBuilder.wheel(&f, x, wr, r, 0.21) }
        // Lamps, plates, grille, mirrors.
        for sg in [Float(-1), 1] {
            f.dome(sg * W * 0.35, belt - 0.33, z1 - 0.10, SIMD3(0.17, 0.075, 0.09), 0, .pi, 14, 7, Mat.emissive, rgb(1, 0.95, 0.85), e: 5)
            f.box(sg * W * 0.40 - 0.13, sg * W * 0.40 + 0.13, belt - 0.24, belt - 0.12, z0 + 0.0, z0 + 0.10, Mat.emissive, rgb(0.60, 0.02, 0.015), e: 1.6)
            f.dome(sg * (W / 2 + 0.09), belt + 0.08, c1 - 0.28, SIMD3(0.10, 0.07, 0.06), 0, .pi, 10, 5, Mat.paint, dark)
        }
        f.box(-W * 0.24, W * 0.24, g + 0.16, g + 0.34, z1 - 0.04, z1 + 0.012, Mat.paint, dark); f.box(-0.26, 0.26, g + 0.22, g + 0.33, z1, z1 + 0.02, Mat.paint, rgb(0.72, 0.72, 0.70)); f.box(-0.26, 0.26, belt - 0.36, belt - 0.25, z0 - 0.015, z0 + 0.03, Mat.paint, rgb(0.72, 0.72, 0.70))
    }
    private static func bus(_ f: inout CityForge) {
        let L: Float = 11.5, W: Float = 2.5, H: Float = 3.05; let s = f.out.count
        var rings: [[SIMD3<Float>]] = []
        for (z, w, y) in [(-L / 2, W - 0.16, H - 0.10), (-L / 2 + 0.12, W, H), (0, W, H), (L / 2 - 0.15, W, H), (L / 2, W - 0.20, H - 0.14)] { rings.append(section(w, 0.32, y, z, tumble: 0.03, round: 0.22)) }
        f.loft(rings, { _, j in j == 0 ? (Mat.paint, dark) : (Mat.car, rgb(1, 1, 1)) })
        for i in s..<f.out.count where Int(f.out[i].normal.w) == Mat.car { f.out[i].color = SIMD4(0, 0, 0, -2) }
        let gl = rgb(0.05, 0.06, 0.07)
        for sg in [Float(-1), 1] { for k in 0..<7 { let z = -L / 2 + 0.6 + Float(k) * 1.5; f.box(sg * W / 2 - 0.02, sg * W / 2 + 0.02, 1.25, 2.55, z, z + 1.40, Mat.glass, gl, e: 0.6) }
            wheel(&f, sg * (W / 2 - 0.16), L / 2 - 2.5, 0.48, 0.30); wheel(&f, sg * (W / 2 - 0.16), -L / 2 + 2.9, 0.48, 0.30)
            f.box(sg * 0.95 - 0.16, sg * 0.95 + 0.16, 0.62, 0.80, L / 2 - 0.05, L / 2 + 0.02, Mat.emissive, rgb(1, 0.95, 0.85), e: 5); f.box(sg * 1.02 - 0.1, sg * 1.02 + 0.1, 0.8, 1.15, -L / 2 - 0.02, -L / 2 + 0.05, Mat.emissive, rgb(0.6, 0.02, 0.015), e: 1.6) }
        f.box(-1.05, 1.05, 1.05, 2.45, L / 2 - 0.02, L / 2 + 0.03, Mat.glass, gl); f.box(-0.95, 0.95, 1.5, 2.45, -L / 2 - 0.03, -L / 2 + 0.02, Mat.glass, gl); f.box(-0.75, 0.75, 2.55, 2.82, L / 2 - 0.02, L / 2 + 0.03, Mat.emissive, rgb(1, 0.55, 0.1), e: 0.8)
    }
    private static func oldCar(_ f: inout CityForge) {
        let s = f.out.count; var r1: [[SIMD3<Float>]] = [], r2: [[SIMD3<Float>]] = []
        for (z, w, y) in [(Float(0.35), Float(1.05), Float(1.22)), (1.1, 0.86, 1.20), (1.62, 0.70, 1.16), (1.68, 0.62, 1.10)] { r1.append(section(w, 0.55, y, z, tumble: 0.02, round: 0.22)) }
        for (z, w, y) in [(Float(-1.75), Float(1.25), Float(1.80)), (-1.55, 1.42, 1.92), (-0.5, 1.46, 1.95), (0.30, 1.42, 1.90), (0.38, 1.36, 1.84)] { r2.append(section(w, 0.50, y, z, tumble: 0.03, round: 0.16)) }
        f.loft(r1, { _, _ in (Mat.car, rgb(1, 1, 1)) }); f.loft(r2, { _, _ in (Mat.car, rgb(1, 1, 1)) })
        for sg in [Float(-1), 1] { for z in [Float(1.18), -1.15] { var fd: [[SIMD3<Float>]] = []; for k in 0...8 { let a = Float(k) / 8 * 2.6 + 0.2, y = 0.40 + sinf(a) * 0.52, zz = z + cosf(a) * 0.56; fd.append([SIMD3(sg * 0.56, y, zz), SIMD3(sg * 0.86, y - 0.03, zz), SIMD3(sg * 0.86, y - 0.07, zz), SIMD3(sg * 0.56, y - 0.05, zz)]) }; f.loft(fd, { _, _ in (Mat.car, rgb(1, 1, 1)) }) } }
        for i in s..<f.out.count { f.out[i].color = SIMD4(0, 0, 0, -2) }
        let gl = rgb(0.06, 0.065, 0.06)
        for sg in [Float(-1), 1] { for z in [Float(-1.35), -0.45] { f.box(sg * 0.70 - 0.02, sg * 0.70 + 0.025, 1.25, 1.75, z, z + 0.68, Mat.glass, gl) }
            wheel(&f, sg * 0.72, 1.18, 0.39, 0.13); wheel(&f, sg * 0.72, -1.15, 0.39, 0.13); f.box(sg * 0.74 - 0.10, sg * 0.74 + 0.10, 0.42, 0.46, -0.6, 0.65, Mat.paint, dark)
            f.dome(sg * 0.46, 0.98, 1.70, SIMD3(0.12, 0.12, 0.12), 0, .pi, 12, 7, Mat.metal, chrome); f.dome(sg * 0.46, 0.98, 1.76, SIMD3(0.10, 0.10, 0.08), 0, .pi, 12, 7, Mat.emissive, rgb(1, 0.85, 0.6), e: 4) }
        f.box(-0.52, 0.52, 1.27, 1.74, 0.36, 0.41, Mat.glass, gl); f.box(-0.27, 0.27, 0.62, 1.10, 1.66, 1.71, Mat.metal, chrome); f.box(-0.75, 0.75, 0.48, 0.55, 1.88, 1.93, Mat.metal, chrome); f.box(-0.75, 0.75, 0.48, 0.55, -1.98, -1.93, Mat.metal, chrome)
    }
}
