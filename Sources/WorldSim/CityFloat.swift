import Foundation
import simd

/// Developer tool: finds things that hang in the air. Everything built is taken apart into pieces that touch each other; a piece whose
/// lowest point is well above the ground and that touches nothing else has nothing to stand on.
extension CityWorld {
    func floating(limit: Float = 0.12) -> [String] {
        let grid: Float = 0.11 * cityMetre; func key(_ p: SIMD3<Float>) -> SIMD3<Int32> { SIMD3(Int32(floorf(p.x / grid)), Int32(floorf(p.y / grid)), Int32(floorf(p.z / grid))) }
        var out: [(Float, String)] = []
        for (_, mesh) in cells {
            var id: [SIMD3<Int32>: Int] = [:], up: [Int] = [], gap: [Float] = [], low: [SIMD3<Float>] = [], top: [Float] = [], mats: [Int] = [], count: [Int] = []
            func root(_ i: Int) -> Int { var i = i; while up[i] != i { up[i] = up[up[i]]; i = up[i] }; return i }
            func node(_ p: SIMD3<Float>, _ m: Int) -> Int { let k = key(p), h = (p.y - ground.height(SIMD2(p.x, p.z))) / cityMetre; if let i = id[k] { if h < gap[i] { gap[i] = h; low[i] = p; mats[i] = m }; top[i] = max(top[i], h); count[i] += 1; return i }; let i = up.count; id[k] = i; up.append(i); gap.append(h); low.append(p); top.append(h); mats.append(m); count.append(1); return i }
            for t in stride(from: 0, to: mesh.count - 2, by: 3) {
                let p = (0..<3).map { SIMD3(mesh[t + $0].pos.x, mesh[t + $0].pos.y, mesh[t + $0].pos.z) }, m = Int(mesh[t].normal.w); if m == Mat.soil { continue }; var last = -1
                func join(_ q: SIMD3<Float>) { let n = node(q, m); if last >= 0 { let a = root(last), b = root(n); if a != b { up[a] = b } }; last = n }
                // Long edges and wide faces are filled in, so that what leans on them counts as touching.
                let n = min(60, max(1, Int(max(simd_distance(p[0], p[1]), simd_distance(p[1], p[2]), simd_distance(p[2], p[0])) / grid))); if n == 1 { for q in p { join(q) }; continue }
                for i in 0...n { for j in 0...(n - i) { let u = Float(i) / Float(n), v = Float(j) / Float(n); join(p[0] + (p[1] - p[0]) * u + (p[2] - p[0]) * v) } }
            }
            for (k, i) in id { for dx in Int32(-1)...1 { for dy in Int32(-1)...1 { for dz in Int32(-1)...1 where dx != 0 || dy != 0 || dz != 0 { if let j = id[k &+ SIMD3(dx, dy, dz)] { let a = root(i), b = root(j); if a != b { up[a] = b } } } } } }
            var best: [Int: (Float, Int, Float, Int)] = [:]; for i in up.indices { let r = root(i); var b = best[r] ?? (9e9, i, -9e9, 0); if gap[i] < b.0 { b.0 = gap[i]; b.1 = i }; b.2 = max(b.2, top[i]); b.3 += count[i]; best[r] = b }
            // What the coarse net missed is settled exactly: how far is the piece from the nearest surface that is not its own?
            let T = mesh.count / 3, own = (0..<T).map { t -> Int in let v = mesh[t * 3].pos; return id[key(SIMD3(v.x, v.y, v.z))].map(root) ?? -1 }; func at(_ i: Int) -> SIMD3<Float> { SIMD3(mesh[i].pos.x, mesh[i].pos.y, mesh[i].pos.z) }
            for (me, b) in best where b.0 > limit && b.0 < 60 {
                let mine = (0..<T).filter { own[$0] == me }; var lo = SIMD3<Float>(repeating: 9e9), hi = -lo; for t in mine { for k in 0..<3 { lo = simd_min(lo, at(t * 3 + k)); hi = simd_max(hi, at(t * 3 + k)) } }; let near = limit * cityMetre, L = lo - near, H = hi + near; var gap = near
                let pts = stride(from: 0, to: mine.count * 3, by: max(1, mine.count * 3 / 240)).map { at(mine[$0 / 3] * 3 + $0 % 3) }
                for t in 0..<T where own[t] != me && Int(mesh[t * 3].normal.w) != Mat.soil { let p0 = at(t * 3), p1 = at(t * 3 + 1), p2 = at(t * 3 + 2), a = simd_min(p0, simd_min(p1, p2)), c = simd_max(p0, simd_max(p1, p2)); if any(a .> H) || any(c .< L) { continue }
                    for q in pts { gap = min(gap, Self.reach(q, p0, p1, p2)) }; if gap < 0.05 * cityMetre { break }; for q in [p0, p1, p2] { if mine.contains(where: { Self.reach(q, at($0 * 3), at($0 * 3 + 1), at($0 * 3 + 2)) < 0.05 * cityMetre }) { gap = 0; break } }; if gap == 0 { break } }
                if gap >= near { let p = low[b.1]; out.append((b.0, String(format: "%.2f m up, touches nothing, %.2f m high, %.1f wide, material %d, tx=%.3f tz=%.3f", b.0, b.2 - b.0, max(hi.x - lo.x, hi.z - lo.z) / cityMetre, mats[b.1], p.x, p.z))) }
            }
        }
        for (k, l) in props.enumerated() { guard let kind = CityProp(rawValue: k) else { continue }; for q in l { let p = SIMD3(q.posScale.x, q.posScale.y, q.posScale.z), h = (p.y - ground.height(SIMD2(p.x, p.z))) / cityMetre; if h <= limit || inWater(SIMD2(p.x, p.z), margin: 0.25) { continue }
            // On a pedestal or a roof there must be a surface right under it.
            var best: Float = 9e9; for (_, mesh) in cells { for t in stride(from: 0, to: mesh.count - 2, by: 3) { let a = SIMD3(mesh[t].pos.x, mesh[t].pos.y, mesh[t].pos.z), b = SIMD3(mesh[t + 1].pos.x, mesh[t + 1].pos.y, mesh[t + 1].pos.z), c = SIMD3(mesh[t + 2].pos.x, mesh[t + 2].pos.y, mesh[t + 2].pos.z); if min(a.x, b.x, c.x) > p.x || max(a.x, b.x, c.x) < p.x || min(a.z, b.z, c.z) > p.z || max(a.z, b.z, c.z) < p.z { continue }; best = min(best, Self.reach(p, a, b, c)) } }
            if best > limit * cityMetre { out.append((h, String(format: "%.2f m up, %.2f m from anything, prop %@, tx=%.3f tz=%.3f", h, min(99, best / cityMetre), "\(kind)", p.x, p.z))) } } }
        return out.sorted { $0.0 > $1.0 }.map(\.1)
    }
    /// Distance from a point to a triangle.
    private static func reach(_ p: SIMD3<Float>, _ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>) -> Float {
        func edge(_ u: SIMD3<Float>, _ v: SIMD3<Float>) -> Float { let d = v - u; return simd_distance(p, u + d * simd_clamp(simd_dot(p - u, d) / max(simd_length_squared(d), 1e-12), 0, 1)) }
        let n = simd_cross(b - a, c - a), l = simd_length(n); if l > 1e-12 { let m = n / l, h = simd_dot(p - a, m), q = p - m * h; if simd_dot(simd_cross(b - a, q - a), m) >= 0, simd_dot(simd_cross(c - b, q - b), m) >= 0, simd_dot(simd_cross(a - c, q - c), m) >= 0 { return abs(h) } }; return min(edge(a, b), edge(b, c), edge(c, a))
    }
}
