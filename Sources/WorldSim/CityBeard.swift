import Foundation
import Metal
import simd

// MARK: - Beards and moustaches

/// What grows on a man's face: a body of hair that follows cheek, jaw and chin and hangs from them, with single
/// tufts standing out of it. It is skinned to the bones of the face, so that it moves with the mouth.
enum CityBeard: Int, CaseIterable {
    case short, full, long, goatee, moustache, whiskers

    /// Lengths in metres on the upper lip, the chin, the jaw and before the ears.
    private var lengths: (lip: Float, chin: Float, jaw: Float, side: Float) {
        switch self {
        case .short: return (0.007, 0.013, 0.010, 0.005)
        case .full: return (0.012, 0.042, 0.024, 0.008)
        case .long: return (0.015, 0.095, 0.042, 0.010)
        case .goatee: return (0.011, 0.034, 0, 0)
        case .moustache: return (0.014, 0, 0, 0)
        case .whiskers: return (0.013, 0, 0.021, 0.014)
        }
    }

    /// How many of a hundred grown men wear hair on their faces, and how it is cut, age by age: nearly all while shaving
    /// was a labour with flint or bronze, few in the days of wigs, most again under Victoria, few since the safety razor.
    static func habit(_ era: Int) -> (share: Float, cuts: [(CityBeard, Float)]) {
        switch era {
        case 0: return (0.96, [(.long, 4), (.full, 5), (.short, 1)])
        case 1: return (0.90, [(.long, 4), (.full, 4), (.short, 2), (.goatee, 1)])
        case 2: return (0.88, [(.long, 3), (.full, 5), (.short, 2), (.goatee, 0.5)])
        case 3: return (0.78, [(.long, 1.5), (.full, 5), (.short, 4)])
        case 4: return (0.85, [(.long, 3), (.full, 5), (.short, 2), (.moustache, 1.5)])
        case 5: return (0.80, [(.long, 2), (.full, 5), (.short, 3), (.goatee, 1)])
        case 6: return (0.78, [(.long, 1), (.full, 4), (.short, 2.5), (.goatee, 3), (.moustache, 0.6)])
        case 7: return (0.60, [(.full, 2.5), (.short, 2), (.goatee, 4), (.moustache, 2)])
        case 8: return (0.25, [(.short, 2), (.full, 1.5), (.moustache, 1.5), (.whiskers, 2)])
        case 9: return (0.76, [(.full, 3), (.long, 1), (.short, 1), (.moustache, 3), (.whiskers, 3), (.goatee, 1)])
        case 10: return (0.45, [(.moustache, 6), (.full, 1), (.short, 1), (.goatee, 1)])
        case 11: return (0.18, [(.moustache, 4), (.short, 2), (.goatee, 1)])
        default: return (0.30, [(.short, 6), (.full, 1.2), (.goatee, 1), (.moustache, 0.7)])
        }
    }
    /// What a man wears, always the same for the same man and age: `lot` tells one from another. Boys have none, and a young man's has yet to grow.
    /// Dev tool: everybody wears this one.
    static var all: CityBeard?
    static func worn(lot: UInt64, age: Double, era: Int, east: Bool) -> CityBeard? {
        if let b = all { return b }; guard age >= 18 else { return nil }; var g = SplitMix64(seed: lot ^ 0xBEA2_D5); _ = g.next(); let h = habit(era), a = g.nextFloat(), b = g.nextFloat()
        guard a < h.share * (east ? 0.8 : 1) else { return nil }
        let cuts = east ? h.cuts.map { ($0.0, $0.1 * ($0.0 == .goatee ? 4 : $0.0 == .moustache ? 2 : 1)) } : h.cuts; var x = b * cuts.reduce(0) { $0 + $1.1 }, cut = cuts.last!.0; for (c, w) in cuts { if x < w { cut = c; break }; x -= w }
        if age < 22 { return cut == .moustache ? .moustache : .short }; if age < 27, cut == .long { return .full }; return cut
    }
    /// The colour a scan's hair is dyed to.
    static func color(_ hair: SIMD4<Float>, scan: String) -> SIMD4<Float> {
        let l = CityAvatar.look[scan]; if l?.tags.contains("h") == true || l == nil { return SIMD4(0.016, 0.011, 0.008, 1) }      // a cap or a scarf, not hair
        let c = SIMD3(hair.x, hair.y, hair.z) * max(l!.hair, 0.006) / 0.9, y = c.x * 0.2126 + c.y * 0.7152 + c.z * 0.0722; return SIMD4(y > 0.18 ? SIMD3(0.20, 0.185, 0.17) : simd_max(c, SIMD3(0.010, 0.007, 0.005)), 1)
    }

    // MARK: Growing it on a face

    /// All heads are laid out alike on their pictures: `u` is how far from the middle of the face, `v` runs from brow to throat.
    private static func line(_ p: [(Float, Float)], _ x: Float) -> Float { var k = 1; while k < p.count - 1, x > p[k].0 { k += 1 }; let a = p[k - 1], b = p[k], t = min(1, max(0, (x - a.0) / (b.0 - a.0))); return a.1 + (b.1 - a.1) * t }
    private static func ss(_ a: Float, _ b: Float, _ x: Float) -> Float { let t = min(1, max(0, (x - a) / (b - a))); return t * t * (3 - 2 * t) }
    private static let top: [(Float, Float)] = [(0, 0.376), (0.03, 0.374), (0.055, 0.386), (0.08, 0.404), (0.12, 0.408), (0.155, 0.385), (0.18, 0.345), (0.205, 0.305)]
    private static let bottom: [(Float, Float)] = [(0, 0.545), (0.08, 0.540), (0.15, 0.510), (0.19, 0.450), (0.215, 0.380)]

    /// How thick the hair stands at a place of the face (0…1) and how long it is there.
    private func growth(_ uv: SIMD2<Float>) -> (thick: Float, long: Float) {
        let u = abs(uv.x - 0.5), v = uv.y, l = lengths; if u > 0.222 || v < 0.29 || v > 0.57 { return (0, 0) }
        var k = Self.ss(-0.002, 0.016, v - Self.line(Self.top, u)) * Self.ss(-0.002, 0.030, Self.line(Self.bottom, u) - v) * (1 - Self.ss(0.200, 0.216, u))
        let mouth = simd_length(SIMD2(u / 0.056, (v - 0.4135) / 0.0185)); k *= Self.ss(0.86, 1.22, mouth)
        let lip = (1 - Self.ss(0.400, 0.424, v)) * (1 - Self.ss(0.058, 0.082, u)), chin = (1 - Self.ss(0.030, 0.105, u)) * Self.ss(0.420, 0.450, v), side = Self.ss(0.135, 0.175, u) * (1 - Self.ss(0.36, 0.42, v)), jaw = max(0, 1 - lip - chin - side)
        var long = l.lip * lip + l.chin * chin + l.side * side + l.jaw * jaw
        // Shaved parts.
        if l.jaw == 0 { let keep: Float = l.chin == 0 ? lip : max(lip, (1 - Self.ss(0.048, 0.066, u)) * (1 - Self.ss(0.505, 0.525, v))); k *= Self.ss(0.25, 0.75, keep) } else if l.chin == 0 { k *= 1 - Self.ss(0.25, 0.7, chin) }
        long *= 0.35 + 0.65 * Self.ss(0.05, 0.8, k); long *= 1 - 0.5 * Self.ss(0.50, 0.545, v)      // shorter towards the throat
        return (k, long)
    }
    /// The way a hair of some length takes from its root: out of the skin, then down with its weight; on the lip it is combed aside.
    private static func path(_ p: SIMD3<Float>, _ n: SIMD3<Float>, _ uv: SIMD2<Float>, _ long: Float, _ t: Float, stray: SIMD3<Float> = .zero) -> SIMD3<Float> {
        let u = abs(uv.x - 0.5), lip = (1 - ss(0.400, 0.424, uv.y)) * (1 - ss(0.058, 0.082, u)), s: Float = p.x < 0 ? -1 : 1, steps = 5; var q = p
        let first = simd_normalize(n * (0.75 - 0.30 * lip) + SIMD3(s * 0.85 * lip * ss(0, 0.012, u), -0.45, 0.10 * (1 - lip)) + stray), fall = simd_normalize(SIMD3(s * 0.55 * lip - p.x * 2.2 * (1 - lip), -1, 0.10) + stray)
        for k in 0..<steps { let w = min(1, long / 0.030 * (Float(k) + 0.5) / Float(steps) * t * 1.1 + 0.15); q += simd_normalize(first * (1 - w) + fall * w) * (long * t / Float(steps)) }
        return q
    }

    private struct Point { var p: SIMD3<Float>, n: SIMD3<Float>, uv: SIMD2<Float>, j: UInt32, w: UInt32 }
    private static func middle(_ a: Point, _ b: Point) -> Point {
        func v(_ q: Point) -> CityTailor.Vertex { CityTailor.Vertex(p: (0, 0, 0), n: (0, 0, 0), uv: (0, 0), j: q.j, w: q.w, m: 1) }
        let (j, w) = CityCloseUp.blend(v(a), v(b)), n = a.n + b.n, d = b.p - a.p, out = -(simd_dot(d, a.n) * a.n - simd_dot(d, b.n) * b.n) / 8, l = simd_length(d)
        return Point(p: (a.p + b.p) / 2 + (simd_length(out) > l * 0.16 ? .zero : out), n: simd_length(n) > 1e-5 ? simd_normalize(n) : a.n, uv: (a.uv + b.uv) / 2, j: j, w: w)
    }

    /// `close`: for the camera before the face, instead of the three for the street.
    func make(_ a: CityAvatar, device: MTLDevice, close: Bool = false) -> CityGarment? {
        guard !a.female, MemoryLayout<CityTailor.Vertex>.stride == 44 else { return nil }
        let all = a.vertices.contents().assumingMemoryBound(to: CityTailor.Vertex.self), idx = a.indices.contents().assumingMemoryBound(to: UInt32.self), head = a.lods[0][1]
        var face: [[Point]] = []
        for t in stride(from: head[0], to: head[0] + head[1] - 2, by: 3) {
            let q = (0..<3).map { all[Int(idx[t + $0])] }; guard q.allSatisfy({ $0.m == 1 && $0.uv.0 > 0.26 && $0.uv.0 < 0.74 && $0.uv.1 > 0.27 && $0.uv.1 < 0.60 }) else { continue }
            face.append(q.map { Point(p: SIMD3($0.p.0, $0.p.1, $0.p.2), n: simd_normalize(SIMD3($0.n.0, $0.n.1, $0.n.2) + 1e-6), uv: SIMD2($0.uv.0, $0.uv.1), j: $0.j, w: $0.w) })
        }
        func finer(_ l: [[Point]]) -> [[Point]] { l.flatMap { t -> [[Point]] in let ab = Self.middle(t[0], t[1]), bc = Self.middle(t[1], t[2]), ca = Self.middle(t[2], t[0]); return [[t[0], ab, ca], [ab, t[1], bc], [ca, bc, t[2]], [ab, bc, ca]] } }
        func bearded(_ l: [[Point]]) -> [[Point]] { l.filter { $0.contains { growth($0.uv).thick > 0.01 } } }
        let rough = bearded(face), once = bearded(finer(face)); guard rough.count > 10 else { return nil }; let twice = close ? bearded(finer(once)) : []
        var out = CityTailor.Cut()
        /// The body of the beard. Its normals are as long as it is thick, for the edge to thin out.
        func solid(_ l: [[Point]]) {
            struct Spot: Hashable { var x: Int32, y: Int32, z: Int32 }; var at: [Spot: Int] = [:], pts: [Point] = [], tri: [Int] = [], turn: [SIMD3<Float>] = [], thick: [Float] = []; let base = UInt32(out.verts.count)
            for t in l { for q in t { let s = Spot(x: Int32((q.p.x * 20000).rounded()), y: Int32((q.p.y * 20000).rounded()), z: Int32((q.p.z * 20000).rounded())); if let k = at[s] { tri.append(k) } else { at[s] = pts.count; tri.append(pts.count)
                let g = growth(q.uv), lumps = CityClothLayer.noise(q.p * 95) * 0.16 + CityClothLayer.noise(q.p * 230) * 0.10; var r = q; r.p = Self.path(q.p + q.n * 0.0008, q.n, q.uv, g.long * (0.74 + lumps), 1); pts.append(r); thick.append(g.thick); turn.append(.zero) } } }
            for k in stride(from: 0, to: tri.count, by: 3) { let n = simd_cross(pts[tri[k + 1]].p - pts[tri[k]].p, pts[tri[k + 2]].p - pts[tri[k]].p); for e in 0..<3 { turn[tri[k + e]] += n } }
            for (i, q) in pts.enumerated() { var n = simd_length(turn[i]) > 1e-12 ? simd_normalize(turn[i]) : q.n; if simd_dot(n, q.n) < 0, simd_dot(turn[i], q.n) < 0 { n = simd_normalize(n + q.n * 1.2) }; n *= max(0.03, thick[i]); out.verts.append(.init(p: (q.p.x, q.p.y, q.p.z), n: (n.x, n.y, n.z), uv: (q.uv.x, q.uv.y), j: q.j, w: q.w, m: 40)) }
            out.index += tri.map { UInt32($0) + base }
        }
        /// Tufts that stand out of it.
        func tufts(_ l: [[Point]], _ count: Int, width: Float, parts: Int) {
            var rng = SplitMix64(seed: UInt64(rawValue + 1) &* 7_919), sum: Float = 0; let weight = l.map { t -> Float in let g = (growth(t[0].uv).thick + growth(t[1].uv).thick + growth(t[2].uv).thick) / 3; sum += simd_length(simd_cross(t[1].p - t[0].p, t[2].p - t[0].p)) * g; return sum }; guard sum > 0 else { return }
            for _ in 0..<count {
                let x = rng.nextFloat() * sum; var lo = 0, hi = weight.count - 1; while lo < hi { let m = (lo + hi) / 2; if weight[m] < x { lo = m + 1 } else { hi = m } }; let t = l[lo]; var b = rng.nextFloat(), c = rng.nextFloat(); if b + c > 1 { b = 1 - b; c = 1 - c }; let a = 1 - b - c
                let p = t[0].p * a + t[1].p * b + t[2].p * c, n = simd_normalize(t[0].n * a + t[1].n * b + t[2].n * c), uv = t[0].uv * a + t[1].uv * b + t[2].uv * c, g = growth(uv); if rng.nextFloat() > g.thick * 1.3 { continue }
                let near = a > b && a > c ? t[0] : b > c ? t[1] : t[2], long = g.long * rng.range(0.80, 1.16), stray = SIMD3(rng.range(-1, 1), rng.range(-0.6, 0.6), rng.range(-1, 1)) * 0.22, seed = rng.nextFloat(), from = g.long > 0.02 ? Float(0.30) : 0, wide = width * (0.55 + 0.45 * min(1, g.long / 0.02)), base = UInt32(out.verts.count)
                let lift = n * (0.0010 + rng.range(0, 0.0022) * min(1, g.long / 0.012)); var last = Self.path(p + lift, n, uv, long, max(0, from - 0.05), stray: stray)
                for k in 0...parts { let e = from + (1 - from) * Float(k) / Float(parts), q = Self.path(p + lift, n, uv, long, e, stray: stray), d = simd_normalize(q - last + SIMD3(0, -1e-5, 0)); last = q; var s = simd_cross(d, n); s = simd_length(s) > 1e-4 ? simd_normalize(s) : SIMD3(1, 0, 0); let h = wide * 0.5 * (k == parts ? 0.12 : 1 - 0.35 * e), up = simd_normalize(n + d * 0.25)
                    for z in [Float(-1), 1] { let w = q + s * h * z, N = simd_normalize(up + s * z * 0.45); out.verts.append(.init(p: (w.x, w.y, w.z), n: (N.x, N.y, N.z), uv: (seed + 2, e), j: near.j, w: near.w, m: 41)) }
                    if k > 0 { let o = base + UInt32(k) * 2; out.index += [o - 2, o - 1, o, o - 1, o + 1, o] } }
            }
        }
        func level(_ f: () -> Void) { let first = out.index.count; f(); out.lods.append((first, out.index.count - first)) }
        let share: Float = [0.8, 1, 1.25, 0.30, 0.22, 0.75][rawValue]
        if close { level { solid(twice); tufts(once, Int(7000 * share), width: 0.0011, parts: 5) } }
        else { level { solid(once); tufts(once, Int(1500 * share), width: 0.0024, parts: 3) }; level { solid(rough); tufts(rough, Int(220 * share), width: 0.0050, parts: 2) }; level { solid(rough) } }
        let g = CityGarment(out, device: device); g?.hairy = true; return g
    }
}
