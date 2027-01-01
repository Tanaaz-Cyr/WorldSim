import Foundation
import simd

// MARK: - Sculpting in clay

/// A sculpture made of soft shapes that flow into one another, turned into a smooth mesh. `k` says how softly a shape melts into the rest.
struct CityClay {
    typealias V = SIMD3<Float>
    enum Shape { case cone(V, V, Float, Float), egg(V, V), ring(V, V, Float, Float), block(V, V, Float) }
    struct Lump { var shape: Shape, color: V, k: Float, metal: Bool; var mid: V, reach: Float }
    var lumps: [Lump] = []

    private mutating func add(_ s: Shape, _ c: V, _ k: Float, _ m: Bool) {
        let (o, r): (V, Float); switch s { case .cone(let a, let b, let p, let q): (o, r) = ((a + b) / 2, simd_distance(a, b) / 2 + max(p, q)); case .egg(let a, let e): (o, r) = (a, e.max()); case .ring(let a, _, let R, let t): (o, r) = (a, R + t); case .block(let a, let h, let t): (o, r) = (a, simd_length(h) + t) }
        lumps.append(Lump(shape: s, color: c, k: k, metal: m, mid: o, reach: r))
    }
    mutating func cone(_ a: V, _ b: V, _ ra: Float, _ rb: Float, _ c: V, _ k: Float = 0.018, metal: Bool = false) { add(.cone(a, b, ra, rb), c, k, metal) }
    mutating func egg(_ a: V, _ r: V, _ c: V, _ k: Float = 0.018, metal: Bool = false) { add(.egg(a, r), c, k, metal) }
    mutating func ring(_ a: V, axis n: V, _ R: Float, _ t: Float, _ c: V, _ k: Float = 0.003, metal: Bool = true) { add(.ring(a, simd_normalize(n), R, t), c, k, metal) }
    mutating func block(_ a: V, _ h: V, _ t: Float, _ c: V, _ k: Float = 0.003, metal: Bool = false) { add(.block(a, h, t), c, k, metal) }
    mutating func line(_ p: [V], _ ra: Float, _ rb: Float, _ c: V, _ k: Float = 0.010, metal: Bool = false) { let n = Float(p.count - 1); for i in 0..<(p.count - 1) { cone(p[i], p[i + 1], ra + (rb - ra) * Float(i) / n, ra + (rb - ra) * Float(i + 1) / n, c, k, metal: metal) } }

    @inline(__always) private static func distance(_ l: Lump, _ p: V) -> Float {
        switch l.shape {
        case .cone(let a, let b, let ra, let rb): let d = b - a, t = simd_clamp(simd_dot(p - a, d) / max(simd_length_squared(d), 1e-9), 0, 1); return simd_distance(p, a + d * t) - (ra + (rb - ra) * t)
        case .egg(let c, let r): let q = (p - c) / r, m = simd_length(q), g = simd_length(q / r); return g < 1e-6 ? -r.min() : m * (m - 1) / g
        case .ring(let c, let n, let R, let t): let q = p - c, h = simd_dot(q, n), w = simd_length(q - n * h) - R; return sqrtf(w * w + h * h) - t
        case .block(let c, let h, let t): let q = simd_abs(p - c) - h; return simd_length(simd_max(q, .zero)) + min(max(q.x, max(q.y, q.z)), 0) - t
        }
    }
    private static func field(_ l: [Lump], _ p: V) -> Float { var d: Float = 9; for q in l { let e = distance(q, p), h = max(q.k - abs(d - e), 0) / q.k; d = min(d, e) - h * h * q.k * 0.25 }; return d }

    struct Mesh { var pos: [V] = [], normal: [V] = [], color: [SIMD4<Float>] = [], index: [UInt32] = [] }
    /// The surface, as a net of points half a cell or less from it. Only lumps whose middle passes `keep` are used.
    func mesh(cell: Float, keep: (V) -> Bool = { _ in true }) -> Mesh {
        let all = lumps.filter { keep($0.mid) }; var out = Mesh(); if all.isEmpty { return out }
        var lo = V(repeating: 9), hi = V(repeating: -9); for l in all { lo = simd_min(lo, l.mid - l.reach - 0.02); hi = simd_max(hi, l.mid + l.reach + 0.02) }
        let B = 8, size = (hi - lo) / cell, nb = SIMD3<Int>(Int(size.x) / B + 1, Int(size.y) / B + 1, Int(size.z) / B + 1), w = cell * Float(B); var ids: [SIMD3<Int32>: UInt32] = [:], solid: [(SIMD3<Int32>, Int, Bool)] = []
        for bz in 0..<nb.z { for by in 0..<nb.y { for bx in 0..<nb.x {
            let o = lo + V(Float(bx), Float(by), Float(bz)) * w, c = o + w / 2, near = all.filter { simd_distance($0.mid, c) < $0.reach + w * 1.2 + $0.k }; if near.isEmpty || abs(Self.field(near, c)) > w * 1.6 { continue }
            let n = B + 1; var d = [Float](repeating: 0, count: n * n * n); for z in 0..<n { for y in 0..<n { for x in 0..<n { d[(z * n + y) * n + x] = Self.field(near, o + V(Float(x), Float(y), Float(z)) * cell) } } }
            for z in 0..<B { for y in 0..<B { for x in 0..<B {
                func at(_ i: Int, _ j: Int, _ k: Int) -> Float { d[((z + k) * n + y + j) * n + x + i] }; var sum = V.zero, hits: Float = 0; let me = SIMD3<Int32>(Int32(bx * B + x), Int32(by * B + y), Int32(bz * B + z))
                for e in Self.edges { let a = at(e.0.x, e.0.y, e.0.z), b = at(e.1.x, e.1.y, e.1.z); if (a < 0) != (b < 0) { let t = a / (a - b), p = V(Float(e.0.x), Float(e.0.y), Float(e.0.z)), q = V(Float(e.1.x), Float(e.1.y), Float(e.1.z)); sum += p + (q - p) * t; hits += 1 } }
                if hits == 0 { continue }
                let p = o + (V(Float(x), Float(y), Float(z)) + sum / hits) * cell, h = cell * 0.5; let g = V(Self.field(near, p + V(h, 0, 0)) - Self.field(near, p - V(h, 0, 0)), Self.field(near, p + V(0, h, 0)) - Self.field(near, p - V(0, h, 0)), Self.field(near, p + V(0, 0, h)) - Self.field(near, p - V(0, 0, h)))
                ids[me] = UInt32(out.pos.count); out.pos.append(p); out.normal.append(simd_length(g) > 1e-9 ? simd_normalize(g) : V(0, 1, 0)); let best = near.min { Self.distance($0, p) < Self.distance($1, p) }!; out.color.append(SIMD4(best.color, best.metal ? 1 : 0))
                let s = at(0, 0, 0) < 0; for (k, v) in [at(1, 0, 0), at(0, 1, 0), at(0, 0, 1)].enumerated() where (v < 0) != s { solid.append((me, k, s)) }
            } } }
        } } }
        for (c, axis, inside) in solid {
            let u = axis == 0 ? SIMD3<Int32>(0, 1, 0) : axis == 1 ? SIMD3(0, 0, 1) : SIMD3(1, 0, 0), v = axis == 0 ? SIMD3<Int32>(0, 0, 1) : axis == 1 ? SIMD3(1, 0, 0) : SIMD3(0, 1, 0)
            guard let a = ids[c], let b = ids[c &- u], let e = ids[c &- u &- v], let f = ids[c &- v] else { continue }; out.index += inside ? [a, b, e, a, e, f] : [a, e, b, a, f, e]
        }
        return out
    }
    private static let edges: [(SIMD3<Int>, SIMD3<Int>)] = { var e: [(SIMD3<Int>, SIMD3<Int>)] = []; for a in 0..<2 { for b in 0..<2 { e.append((SIMD3(0, a, b), SIMD3(1, a, b))); e.append((SIMD3(a, 0, b), SIMD3(a, 1, b))); e.append((SIMD3(a, b, 0), SIMD3(a, b, 1))) } }; return e }()
}
