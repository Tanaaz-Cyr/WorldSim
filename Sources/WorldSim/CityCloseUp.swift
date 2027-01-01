import Foundation
import Metal
import simd

// MARK: - People seen from close by

/// The body and the head of a scan with every triangle split into sixteen. New points do not lie in the plane of the
/// old triangle but on the curve that its corners and their normals describe (Vlachos' PN triangles, 2001), so that
/// shoulders, cheeks and fingers are round instead of faceted. The points of the scan itself stay where they are.
final class CityCloseUp {
    let vertices: MTLBuffer, indices: MTLBuffer
    /// First index and number of indices of the body and of the head with its eyes.
    let parts: [(first: Int, count: Int)]
    var triangles: Int { parts.reduce(0) { $0 + $1.count } / 3 }

    init?(_ a: CityAvatar, device: MTLDevice, bareArms tailor: CityTailor? = nil, levels: Int = 2) {
        typealias Vertex = CityTailor.Vertex
        let all = a.vertices.contents().assumingMemoryBound(to: Vertex.self), idx = a.indices.contents().assumingMemoryBound(to: UInt32.self); guard MemoryLayout<Vertex>.stride == 44 else { return nil }
        var v: [Vertex] = [], tri: [[UInt32]] = [], new: [UInt32: UInt32] = [:]
        for part in 0..<2 { let r = a.lods[0][part]; tri.append((0..<r[1]).map { k in let o = idx[r[0] + k]; if let n = new[o] { return n }; let n = UInt32(v.count); new[o] = n; v.append(all[Int(o)]); return n }) }
        if let t = tailor { for i in v.indices where v[i].m == 0 { if let (p, n) = t.slim(SIMD3(v[i].p.0, v[i].p.1, v[i].p.2), SIMD3(v[i].n.0, v[i].n.1, v[i].n.2), joints: v[i].j, weights: v[i].w) { v[i].p = (p.x, p.y, p.z); v[i].n = (n.x, n.y, n.z) } } }
        // Points at the same place are one point of the surface, whichever way the textures are cut there.
        struct Spot: Hashable { var x: Int32, y: Int32, z: Int32, eye: Bool }
        func pos(_ q: Vertex) -> SIMD3<Float> { SIMD3(q.p.0, q.p.1, q.p.2) }
        func nor(_ q: Vertex) -> SIMD3<Float> { SIMD3(q.n.0, q.n.1, q.n.2) }
        var place: [Spot: UInt32] = [:], group: [UInt32] = [], gp: [SIMD3<Float>] = [], gn: [SIMD3<Float>] = []
        for q in v { let k = Spot(x: Int32((q.p.0 * 20000).rounded()), y: Int32((q.p.1 * 20000).rounded()), z: Int32((q.p.2 * 20000).rounded()), eye: q.m == 3)
            if let g = place[k] { group.append(g); gn[Int(g)] += nor(q) } else { let g = UInt32(gp.count); place[k] = g; group.append(g); gp.append(pos(q)); gn.append(nor(q)) } }
        for i in gn.indices { gn[i] = simd_length(gn[i]) > 1e-6 ? simd_normalize(gn[i]) : SIMD3(0, 1, 0) }
        func pair(_ a: UInt32, _ b: UInt32) -> UInt64 { a < b ? UInt64(a) << 32 | UInt64(b) : UInt64(b) << 32 | UInt64(a) }
        for _ in 0..<levels {
            var gMid: [UInt64: UInt32] = [:], vMid: [UInt64: UInt32] = [:]; gMid.reserveCapacity(gp.count * 3); vMid.reserveCapacity(v.count * 3)
            func middle(_ i: UInt32, _ j: UInt32) -> UInt32 {
                let key = pair(i, j); if let m = vMid[key] { return m }
                let a = v[Int(min(i, j))], b = v[Int(max(i, j))], ga = group[Int(min(i, j))], gb = group[Int(max(i, j))], gk = pair(ga, gb); let g: UInt32
                if let m = gMid[gk] { g = m } else {
                    let lo = Int(min(ga, gb)), hi = Int(max(ga, gb)), p0 = gp[lo], p1 = gp[hi], n0 = gn[lo], n1 = gn[hi], d = p1 - p0, l = simd_length(d), turn = simd_dot(n0, n1)
                    // Across a sharp edge (a lapel, a sole) the surface is left as it is.
                    let soft = min(1, max(0, (turn - 0.15) / 0.45)); var out = -(simd_dot(d, n0) * n0 - simd_dot(d, n1) * n1) / 8 * soft; let far = simd_length(out); if far > l * 0.16 { out *= l * 0.16 / far }
                    var n = n0 + n1; n = simd_length(n) > 1e-6 ? simd_normalize(n) : n0
                    g = UInt32(gp.count); gp.append((p0 + p1) / 2 + out); gn.append(n); gMid[gk] = g
                }
                let p = gp[Int(g)], n0 = nor(a); var n = n0 + nor(b); n = simd_length(n) > 1e-6 ? simd_normalize(n) : n0
                let (j4, w4) = Self.blend(a, b); let m = UInt32(v.count); v.append(Vertex(p: (p.x, p.y, p.z), n: (n.x, n.y, n.z), uv: ((a.uv.0 + b.uv.0) / 2, (a.uv.1 + b.uv.1) / 2), j: j4, w: w4, m: a.m)); group.append(g); vMid[key] = m; return m
            }
            for p in tri.indices { var out: [UInt32] = []; out.reserveCapacity(tri[p].count * 4); let t = tri[p]
                for k in stride(from: 0, to: t.count - 2, by: 3) { let a = t[k], b = t[k + 1], c = t[k + 2], ab = middle(a, b), bc = middle(b, c), ca = middle(c, a); out += [a, ab, ca, ab, b, bc, ca, bc, c, ab, bc, ca] }
                tri[p] = out }
        }
        let list = tri[0] + tri[1]; guard !list.isEmpty, let vb = device.makeBuffer(bytes: v, length: v.count * 44, options: .storageModeShared), let ib = device.makeBuffer(bytes: list, length: list.count * 4, options: .storageModeShared) else { return nil }
        vertices = vb; indices = ib; parts = [(0, tri[0].count), (tri[0].count, tri[1].count)]
    }

    /// A point half-way between two others is moved by the bones of both.
    private static func blend(_ a: CityTailor.Vertex, _ b: CityTailor.Vertex) -> (UInt32, UInt32) {
        if a.j == b.j, a.w == b.w { return (a.j, a.w) }
        var l: [(bone: UInt32, w: Int)] = []
        for q in [a, b] { for k in 0..<4 { let w = Int((q.w >> (8 * UInt32(k))) & 255); if w == 0 { continue }; let j = (q.j >> (8 * UInt32(k))) & 255; if let i = l.firstIndex(where: { $0.bone == j }) { l[i].w += w } else { l.append((j, w)) } } }
        l.sort { $0.w != $1.w ? $0.w > $1.w : $0.bone < $1.bone }; if l.count > 4 { l.removeLast(l.count - 4) }
        let all = max(1, l.reduce(0) { $0 + $1.w }); var left = 255, j: UInt32 = 0, w: UInt32 = 0
        for (k, q) in l.enumerated().reversed() { let x = k == 0 ? left : min(left, (q.w * 255 + all / 2) / all); left -= x; j |= q.bone << (8 * UInt32(k)); w |= UInt32(x) << (8 * UInt32(k)) }
        return (j, w)
    }
}

/// Cloth already worn, for what is laid over it.
struct CityClothLayer {
    private(set) var p: [SIMD3<Float>] = [], s: [CityTailor.Skin] = []
    private var cells: [SIMD3<Int32>: [Int32]] = [:]
    private static let size: Float = 0.022
    private func cell(_ q: SIMD3<Float>) -> SIMD3<Int32> { SIMD3(Int32((q.x / Self.size).rounded(.down)), Int32((q.y / Self.size).rounded(.down)), Int32((q.z / Self.size).rounded(.down))) }
    mutating func add(_ q: [SIMD3<Float>], _ skins: [CityTailor.Skin]) { for (i, x) in q.enumerated() { cells[cell(x), default: []].append(Int32(p.count)); p.append(x); s.append(skins[i]) } }
    private func near(_ q: SIMD3<Float>, _ body: (Int) -> Void) { let c = cell(q); for x in Int32(-1)...1 { for y in Int32(-1)...1 { for z in Int32(-1)...1 { if let l = cells[c &+ SIMD3(x, y, z)] { for i in l { body(Int(i)) } } } } } }
    /// How far a thread at `q` has to move along `n` to lie `clear` above everything beneath it.
    func lift(_ q: SIMD3<Float>, _ n: SIMD3<Float>, clear: Float) -> Float {
        var up: Float = 0; for k in 0..<2 { let o = q + n * (0.022 * Float(k)); near(o) { i in let d = p[i] - q, h = simd_dot(d, n); if h > -clear, h < 0.050, simd_length_squared(d - n * h) < 0.000121 { up = max(up, h + clear) } } }; return up
    }
    /// How the cloth beneath `q` moves.
    func skin(_ q: SIMD3<Float>) -> CityTailor.Skin? {
        var w: [Int32: Float] = [:], any: Float = 0; near(q) { i in let d = simd_distance_squared(p[i], q); if d < 0.0009 { let g = (1 - d / 0.0009) * (1 - d / 0.0009); any += g; for k in 0..<4 where s[i].w[k] > 0 { w[s[i].j[k], default: 0] += s[i].w[k] * g } } }
        return any > 0 ? Self.pack(w) : nil
    }
    static func mix(_ a: CityTailor.Skin, _ b: CityTailor.Skin, _ t: Float) -> CityTailor.Skin { var w: [Int32: Float] = [:]; for k in 0..<4 { w[a.j[k], default: 0] += a.w[k] * (1 - t); w[b.j[k], default: 0] += b.w[k] * t }; return pack(w) }
    private static func pack(_ w: [Int32: Float]) -> CityTailor.Skin {
        let top = w.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.prefix(4), all = max(top.reduce(0) { $0 + $1.value }, 1e-9); var o = CityTailor.Skin(j: .zero, w: .zero); for (k, e) in top.enumerated() { o.j[k] = e.key; o.w[k] = e.value / all }; return o
    }
    /// Smooth noise between -1 and 1.
    static func noise(_ p: SIMD3<Float>) -> Float {
        let i = p.rounded(.down), f = p - i, u = f * f * (3 - 2 * f); func h(_ x: Float, _ y: Float, _ z: Float) -> Float { var n = UInt32(bitPattern: Int32(i.x + x)) &* 374761393 &+ UInt32(bitPattern: Int32(i.y + y)) &* 668265263 &+ UInt32(bitPattern: Int32(i.z + z)) &* 2147483647; n = (n ^ (n >> 13)) &* 1274126177; return Float((n ^ (n >> 16)) & 0xFFFF) / 32767.5 - 1 }
        func l(_ a: Float, _ b: Float, _ t: Float) -> Float { a + (b - a) * t }
        return l(l(l(h(0, 0, 0), h(1, 0, 0), u.x), l(h(0, 1, 0), h(1, 1, 0), u.x), u.y), l(l(h(0, 0, 1), h(1, 0, 1), u.x), l(h(0, 1, 1), h(1, 1, 1), u.x), u.y), u.z)
    }
}
