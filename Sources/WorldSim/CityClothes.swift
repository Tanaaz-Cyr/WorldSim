import Foundation
import Metal
import simd

/// One set of period clothes: which pieces are worn, cut in fractions of the wearer's height so
/// that the same pattern fits a man, a woman or a child.
struct CityWear: Hashable, Codable {
    enum Hat: Int, Codable { case none, band, cap, furCap, straw, cone, turban, beret, tricorne, bonnet, topHat, bowler, flatCap, cloche, fedora }
    struct Shell: Hashable, Codable {
        var hem: Float, slot = 0, ease: Float = 0.014, flare: Float = 0.10, folds: Float = 1, trim = false, belt = false
        var open: Float = 0          // half angle of an open front, in radians, at the hem
        var openTop: Float = 0       // the same at the neck: lapels over a waistcoat
        var waist: Float = 1         // how far the waist is drawn in
        var hoop: Float = 0          // gowns held out by petticoats, in metres
        var tiers = 0, neck: Float = 0, band: Float = 0.045, inset: Float = 0      // inner layers lie closer to the body
    }
    struct Sleeve: Hashable, Codable { var length: Float, slot = 0, ease: Float = 0.012, bell: Float = 0.01, puff: Float = 0, trim = false }
    var shells: [Shell] = []
    var sleeve: Sleeve?
    var cloak: Float = 0             // hem of a cloak, 0 = none
    var drape = false                // toga, himation or palla over the left shoulder
    var apron: Float = 0
    var hood = false, collar = false
    var seated = false               // cut to fold over the knees of someone sitting down
    var wrapOnly = false             // warm Stone Age: a wrap round the hips, for women another round the chest, and bare skin otherwise
    var bareArms = false, bareLegs = false      // skin below the sleeves, and below the hem
    var hat = Hat.none
}

/// A finished garment, skinned to the same bones as its wearer.
final class CityGarment {
    let vertices: MTLBuffer, indices: MTLBuffer, lods: [(first: Int, count: Int)]
    /// What the clothes hide of the scan: hem height, reach of the sleeves from the body's middle, the height above which hair is covered, and how far back a hood hides the head.
    let cover: SIMD4<Float>, cut: Float, knee: Float, legs: SIMD4<Float>
    /// The same clothes sewn from some forty times as many pieces, for the camera close by (see CityCloseUp.swift).
    var close: CityGarment?
    /// A beard: drawn strand by strand, with an edge that thins out.
    var hairy = false
    init?(_ t: CityTailor.Cut, device: MTLDevice) {
        guard !t.index.isEmpty, let v = device.makeBuffer(bytes: t.verts, length: t.verts.count * MemoryLayout<CityTailor.Vertex>.stride, options: .storageModeShared),
              let i = device.makeBuffer(bytes: t.index, length: t.index.count * 4, options: .storageModeShared) else { return nil }
        vertices = v; indices = i; lods = t.lods; cover = t.cover; cut = t.cut; knee = t.knee; legs = t.legs
    }
}

/// Measures a scan and cuts clothes to its body.
final class CityTailor {
    struct Vertex { var p: (Float, Float, Float), n: (Float, Float, Float), uv: (Float, Float), j: UInt32, w: UInt32, m: UInt32 }
    struct Cut { var verts: [Vertex] = [], index: [UInt32] = [], lods: [(first: Int, count: Int)] = [], cover = SIMD4<Float>.zero, cut: Float = 0, knee: Float = 0, legs = SIMD4<Float>.zero }
    typealias V = SIMD3<Float>
    struct Skin { var j = SIMD4<Int32>(0, 0, 0, 0), w = SIMD4<Float>(1, 0, 0, 0); func on(_ b: Int32) -> Float { (0..<4).reduce(0) { $0 + (j[$1] == b ? w[$1] : 0) } } }
    private struct Body { var p: V; var s: Skin; var part: UInt32; var arm: Bool; var n = V.zero }
    // Bones of the scans' shared skeleton.
    private static let pelvis: Int32 = 0, spine2: Int32 = 3, neck: Int32 = 4, head: Int32 = 5, clav: [Int32] = [34, 53], upper: [Int32] = [35, 54], fore: [Int32] = [36, 55], hand: [Int32] = [37, 56], thigh: [Int32] = [72, 76], calf: [Int32] = [73, 77]

    private var body: [Body] = [], face: [(Int, Int, Int)] = []
    private let H: Float, child: Bool, female: Bool
    private var shoulder: [V] = [], elbow: [V] = [], wrist: [V] = [], armR: [[Float]] = []
    private var neckY: Float = 0, hipY: Float = 0, kneeY: Float = 0, eyeY: Float = 0, legs = SIMD4<Float>.zero, topY: Float = 0, headC = V.zero, headR = SIMD2<Float>(0.09, 0.11)
    // Girth of the body: `rows` heights × 32 directions.
    private static let dirs = 32
    private let dy: Float = 0.025
    private var girth: [[Float]] = [], mid: [Float] = []

    init?(_ a: CityAvatar) {
        guard a.bones == 80 else { return nil }
        let n = a.vertices.length / 44, raw = a.vertices.contents(); H = a.height; child = a.height < 1.6; female = a.female
        body.reserveCapacity(n)
        for i in 0..<n {
            let q = raw + i * 44; func f(_ o: Int) -> Float { q.loadUnaligned(fromByteOffset: o, as: Float.self) }
            let j = q.loadUnaligned(fromByteOffset: 32, as: UInt32.self), w = q.loadUnaligned(fromByteOffset: 36, as: UInt32.self), m = q.loadUnaligned(fromByteOffset: 40, as: UInt32.self)
            var s = Skin(); for k in 0..<4 { s.j[k] = Int32((j >> (8 * UInt32(k))) & 255); s.w[k] = Float((w >> (8 * UInt32(k))) & 255) / 255 }
            var armW: Float = 0; for k in 0..<4 { let b = s.j[k]; if (b >= 35 && b <= 52) || (b >= 54 && b <= 71) { armW += s.w[k] } }
            body.append(Body(p: V(f(0), f(4), f(8)), s: s, part: m, arm: armW > 0.5, n: V(f(12), f(16), f(20))))
        }
        // The skin of head and neck, triangle by triangle.
        let ix = a.indices.contents().assumingMemoryBound(to: UInt32.self), part = a.lods[0][1]; for t in stride(from: part[0], to: part[0] + part[1] - 2, by: 3) { let q = (Int(ix[t]), Int(ix[t + 1]), Int(ix[t + 2])); if min(body[q.0].p.y, body[q.1].p.y, body[q.2].p.y) < 0.95 * H { face.append(q) } }
        // Joints lie where two neighbouring bones share the skin.
        func joint(_ a: Int32, _ b: Int32) -> V? {
            var c = V.zero, k: Float = 0
            for v in body where v.part != 2 { var x: Float = 0, y: Float = 0; for i in 0..<4 { if v.s.j[i] == a { x = v.s.w[i] }; if v.s.j[i] == b { y = v.s.w[i] } }; let g = min(x, y); if g > 0.05 { c += v.p * g * g; k += g * g } }
            return k > 0 ? c / k : nil
        }
        for s in 0..<2 {
            guard let e = joint(Self.upper[s], Self.fore[s]), let w = joint(Self.fore[s], Self.hand[s]) else { return nil }
            let sh = joint(Self.clav[s], Self.upper[s]) ?? V(e.x * 0.5, e.y + 0.12 * H, e.z); shoulder.append(sh); elbow.append(e); wrist.append(w)
        }
        kneeY = ((joint(Self.thigh[0], Self.calf[0]) ?? V(0, 0.27 * H, 0)).y + (joint(Self.thigh[1], Self.calf[1]) ?? V(0, 0.27 * H, 0)).y) / 2; hipY = 0.50 * H
        let kj = (0..<2).compactMap { joint(Self.thigh[$0], Self.calf[$0]) }, aj = (0..<2).compactMap { joint(Self.calf[$0], Self.calf[$0] + 1) }; if kj.count == 2, aj.count == 2 { legs = SIMD4((abs(kj[0].x) + abs(kj[1].x)) / 2, (kj[0].z + kj[1].z) / 2, (abs(aj[0].x) + abs(aj[1].x)) / 2, kneeY) }
        neckY = min((joint(Self.neck, Self.head) ?? V(0, 0.85 * H, 0)).y, 0.87 * H) - 0.022 * H
        let eyes = body.filter { $0.part == 3 }; eyeY = eyes.isEmpty ? 0.93 * H : eyes.map(\.p.y).reduce(0, +) / Float(eyes.count)
        let skull = body.filter { $0.part == 1 && $0.p.y > eyeY - 0.02 }; guard skull.count > 20 else { return nil }
        topY = skull.map(\.p.y).max()!
        let ring = skull.filter { abs($0.p.y - eyeY - 0.05) < 0.03 }.map(\.p), zs = ring.map(\.z), xs = ring.map(\.x); guard let z0 = zs.min(), let z1 = zs.max(), let x0 = xs.min(), let x1 = xs.max() else { return nil }
        headC = V((x0 + x1) / 2, eyeY + 0.01, (z0 + z1) / 2); headR = SIMD2((x1 - x0) / 2, (z1 - z0) / 2)
        measure()
        // Thickness of the arms at eight places between shoulder and wrist.
        for s in 0..<2 {
            var r = [[Float]](repeating: [], count: 9)
            for v in body where v.arm && v.part == 0 && (v.p.x > 0) == (elbow[s].x > 0) { let (t, d) = alongArm(s, v.p); if t >= 0, t <= 1 { r[min(8, Int(t * 8 + 0.5))].append(d) } }
            var o = r.map { l -> Float in if l.count < 3 { return 0 }; let q = l.sorted(); return q[Int(Float(q.count - 1) * 0.75)] }
            for i in o.indices where o[i] == 0 { o[i] = i > 0 ? o[i - 1] : 0.055 }; armR.append(o)
        }
    }

    private func alongArm(_ s: Int, _ p: V) -> (Float, Float) {
        func seg(_ a: V, _ b: V) -> (Float, Float) { let d = b - a, t = simd_dot(p - a, d) / simd_length_squared(d); return (t, simd_distance(p, a + d * min(1, max(0, t)))) }
        let u = seg(shoulder[s], elbow[s]), l = seg(elbow[s], wrist[s]); return u.1 < l.1 ? (min(u.0, 1) * 0.5, u.1) : (0.5 + max(l.0, 0) * 0.5, l.1)
    }

    /// The bare arm under a scanned sleeve: what the cloth adds to it is drawn in, cuff and all.
    func slim(_ p: V, _ n: V, joints: UInt32, weights: UInt32) -> (V, V)? {
        var w: Float = 0; for k in 0..<4 { let b = (joints >> (8 * UInt32(k))) & 255; if (b >= 35 && b <= 52) || (b >= 54 && b <= 71) { w += Float((weights >> (8 * UInt32(k))) & 255) / 255 } }; if w < 0.5 { return nil }
        let s = (p.x > 0) == (elbow[0].x > 0) ? 0 : 1, l = wrist[s] - elbow[s], f = simd_dot(p - elbow[s], l) / simd_length_squared(l); if f > 1.06 { return nil }
        let low = f > 0, a = low ? elbow[s] : shoulder[s], d = low ? l : elbow[s] - shoulder[s], t = simd_dot(p - a, d) / simd_length_squared(d), q = a + d * t, r = simd_distance(p, q), k = H / 1.8 * (female ? 0.90 : 1)
        let want = (low ? 0.041 + 0.005 * sinf(min(1, max(0, t) / 0.5) * .pi) - 0.014 * Self.ss(0.35, 0.95, t) : 0.051 - 0.010 * Self.ss(0.3, 1, t)) * k, on = 1 - Self.ss(0.98, 1.06, f); if r <= want || on <= 0 { return nil }
        let o = (p - q) / r, m = simd_normalize(n + (o - n) * 0.85 * on); return (q + o * (r + (want + (r - want) * 0.08 - r) * on), m)
    }

    /// How far the body reaches in every direction at every height, arms left out.
    private func measure() {
        let D = Self.dirs, rows = Int(neckY / dy) + 3; var raw = [[[Float]]](repeating: Array(repeating: [], count: D), count: rows); mid = [Float](repeating: 0, count: rows); var lo = [Float](repeating: 9, count: rows), hi = [Float](repeating: -9, count: rows)
        let trunk = body.filter { !$0.arm && $0.part < 2 && $0.p.y < neckY + dy * 2 && $0.p.y > 0.06 }
        for v in trunk { let r = min(rows - 1, Int(v.p.y / dy)); lo[r] = min(lo[r], v.p.z); hi[r] = max(hi[r], v.p.z) }
        for r in 0..<rows { mid[r] = lo[r] < hi[r] ? (lo[r] + hi[r]) / 2 : 0 }
        let hipM = mid[min(rows - 1, Int(hipY / dy))]; for r in 0..<rows where Float(r) * dy < hipY { mid[r] = hipM }
        for _ in 0..<3 { let m = mid; for r in 1..<(rows - 1) { mid[r] = (m[r - 1] + m[r] * 2 + m[r + 1]) / 4 } }
        for v in trunk { let y = v.p.y / dy, a = atan2f(v.p.x, v.p.z - mid[min(rows - 1, Int(y))]), rad = simd_length(SIMD2(v.p.x, v.p.z - mid[min(rows - 1, Int(y))])), k = Int((a / (2 * .pi) + 1) * Float(D) + 0.5) % D
            for r in [Int(y - 0.6), Int(y), Int(y + 0.6)] where r >= 0 && r < rows { for q in [k, (k + 1) % D, (k + D - 1) % D] { raw[r][q].append(q == k ? rad : rad * 0.97) } } }
        girth = (0..<rows).map { r in (0..<D).map { k in let l = raw[r][k].sorted(); return l.isEmpty ? 0 : l[Int(Float(l.count - 1) * 0.88)] } }
        for r in 0..<rows { let known = girth[r].filter { $0 > 0 }; let mean = known.isEmpty ? (r > 0 ? girth[r - 1].max()! : 0.13) : known.reduce(0, +) / Float(known.count)
            for k in 0..<D where girth[r][k] == 0 { var a: Float = 0; for q in 1..<D { let x = girth[r][(k + q) % D]; if x > 0 { a = x; break } }; girth[r][k] = a > 0 ? (a + mean) / 2 : mean } }
        for _ in 0..<2 { let g = girth; for r in 0..<rows { for k in 0..<D { let up = g[min(rows - 1, r + 1)][k], dn = g[max(0, r - 1)][k]; girth[r][k] = g[r][k] * 0.36 + (g[r][(k + 1) % D] + g[r][(k + D - 1) % D]) * 0.18 + (up + dn) * 0.14 } } }
    }
    /// The girth between the measured points: straight lines from afar, a smooth curve close by.
    private func reach(_ y: Float, _ a: Float) -> Float {
        if fine {
            let D = Self.dirs, r = min(max(y / dy - 0.5, 0), Float(girth.count) - 1.01), r0 = Int(r), k = (a / (2 * .pi) + 2) * Float(D), k0 = Int(k), f = k - Float(k0), g = r - Float(r0), n = girth.count - 1
            func cubic(_ a: Float, _ b: Float, _ c: Float, _ d: Float, _ t: Float) -> Float { b + 0.5 * t * (c - a + t * (2 * a - 5 * b + 4 * c - d + t * (3 * (b - c) + d - a))) }
            func row(_ i: Int) -> Float { let q = girth[min(n, max(0, i))]; return cubic(q[(k0 + D - 1) % D], q[k0 % D], q[(k0 + 1) % D], q[(k0 + 2) % D], f) }
            return cubic(row(r0 - 1), row(r0), row(r0 + 1), row(r0 + 2), g)
        }
        let D = Float(Self.dirs), r = min(max(y / dy - 0.5, 0), Float(girth.count) - 1.01), r0 = Int(r), k = (a / (2 * .pi) + 2) * D, k0 = Int(k), f = k - Float(k0), g = r - Float(r0)
        func row(_ i: Int) -> Float { girth[i][k0 % Self.dirs] * (1 - f) + girth[i][(k0 + 1) % Self.dirs] * f }; return row(r0) * (1 - g) + row(r0 + 1) * g
    }
    /// The same for the body itself, without the hems, pockets and creases of what the scan was wearing; at the shoulders as scanned.
    private func soft(_ y: Float, _ a: Float) -> Float {
        let up = Self.ss(0.72 * H, 0.77 * H, y); if up >= 1 { return reach(y, a) }; let h = max(y, 0.475 * H), z = centre(max(y, hipY)); var r: Float = 0.30
        if let g = girths?.at(max(h, 0.495 * H), a) { return up > 0 ? max(g, g + (reach(y, a) - g) * up) : g }
        for _ in 0..<14 { let d = flesh.chest(V(sinf(a) * r, h, z + cosf(a) * r)); r -= d * 0.9; if abs(d) < 0.0005 { break } }; return up > 0 ? r + (reach(y, a) - r) * up : r
    }
    private func centre(_ y: Float) -> Float { let r = min(max(y / dy - 0.5, 0), Float(mid.count) - 1.01), i = Int(r); return mid[i] + (mid[i + 1] - mid[i]) * (r - Float(i)) }
    private static func ss(_ a: Float, _ b: Float, _ x: Float) -> Float { let t = min(1, max(0, (x - a) / (b - a))); return t * t * (3 - 2 * t) }

    private var wrapped = false
    /// Cloth over the trunk moves with the body under it; a skirt is shared between both legs and the hips.
    private func skin(_ p: V, _ near: [Body], stiff: Float = 0) -> Skin {
        if seated, p.y < hipY {
            let k = Self.ss(hipY, hipY - 0.09 * H, p.y), low = Self.ss(kneeY + 0.05 * H, kneeY - 0.04 * H, p.y), s = Self.ss(-0.12, 0.12, p.x)
            if low > 0 { return Skin(j: SIMD4(Self.thigh[0], Self.thigh[1], Self.calf[0], Self.calf[1]), w: SIMD4((1 - low) * s, (1 - low) * (1 - s), low * s, low * (1 - s))) }
            return Skin(j: SIMD4(Self.pelvis, Self.thigh[0], Self.thigh[1], 0), w: SIMD4(1 - k, k * s, k * (1 - s), 0))
        }
        if wrapped, p.y < 0.53 * H {      // a hide round the hips, which lies on the thighs and goes where they go
            let k = Self.ss(0.53 * H, 0.42 * H, p.y), s = Self.ss(-0.085, 0.085, p.x), back = Self.ss(0.04, -0.08, p.z - centre(p.y)), hips = 1 - k * (0.98 - 0.03 * back)
            return Skin(j: SIMD4(Self.pelvis, Self.thigh[0], Self.thigh[1], 0), w: SIMD4(hips, (1 - hips) * s, (1 - hips) * (1 - s), 0))
        }
        if p.y < hipY {
            let k = Self.ss(hipY, kneeY, p.y), s = Self.ss(-0.17, 0.17, p.x), back = Self.ss(0.06, -0.10, p.z - centre(p.y)), hips = 1 - k * (0.92 - 0.24 * back) * (1 - stiff * 0.72), low = Self.ss(kneeY, 0.06, p.y) * 0.62 * (1 - stiff)
            let l = (1 - hips) * s, r = (1 - hips) * (1 - s), side = s > 0.5 ? 0 : 1, big = max(l, r), c = big * low * abs(2 * s - 1)
            return Skin(j: SIMD4(Self.pelvis, Self.thigh[0], Self.thigh[1], Self.calf[side]), w: SIMD4(hips, l - (side == 0 ? c : 0), r - (side == 1 ? c : 0), c))
        }
        if fine, let s = kernel(p, near) { return s }
        var best: [(Float, Int)] = []
        for (i, v) in near.enumerated() { let d = simd_distance_squared(v.p, p); if best.count < 5 || d < best.last!.0 { best.append((d, i)); best.sort { $0.0 < $1.0 }; if best.count > 5 { best.removeLast() } } }
        var sum: [Int32: Float] = [:]; for (d, i) in best { let g = 1 / (d + 0.0004); for k in 0..<4 where near[i].s.w[k] > 0 { sum[near[i].s.j[k], default: 0] += near[i].s.w[k] * g } }
        return waisted(&sum, p)
    }
    private func waisted(_ sum: inout [Int32: Float], _ p: V) -> Skin {
        // Ease from the trunk into the skirt so that the waist does not crease.
        let all = max(sum.values.reduce(0, +), 1e-9), ease = Self.ss(hipY + 0.10 * H, hipY, p.y); for k in sum.keys { sum[k]! *= (1 - ease) / all }; sum[Self.pelvis, default: 0] += ease
        let top = sum.sorted { $0.value > $1.value }.prefix(4), t = max(top.map(\.value).reduce(0, +), 1e-9); var o = Skin(w: .zero); for (k, e) in top.enumerated() { o.j[k] = e.key; o.w[k] = e.value / t }; return o
    }

    /// Every bit of the body within a hand's breadth has a say, so that neighbouring threads move as one.
    private func kernel(_ p: V, _ near: [Body]) -> Skin? {
        var w = [Float](repeating: 0, count: 80), any: Float = 0; let R: Float = 0.0081
        near.withUnsafeBufferPointer { q in for i in 0..<q.count { let d = simd_distance_squared(q[i].p, p); if d >= R { continue }; let g = (1 - d / R) * (1 - d / R) / (d + 0.0006); any += g; let s = q[i].s; for k in 0..<4 { w[Int(s.j[k])] += s.w[k] * g } } }
        if any <= 0 { return nil }; var sum: [Int32: Float] = [:]; for (i, x) in w.enumerated() where x > 0 { sum[Int32(i)] = x }; return waisted(&sum, p)
    }

    private struct Grid { var cols: Int, rows: Int, p: [V], s: [Skin], uv: [SIMD2<Float>], slot: [UInt32], closed: Bool, hole: [Bool] }
    private var out = Cut(), seated = false
    /// Cutting for the camera close by: `fine` asks for many small pieces, `under` is the cloth already worn beneath.
    private var fine = false, under = CityClothLayer()
    private func fold(_ x: Float, _ y: Float, _ z: Float) -> Float { CityClothLayer.noise(V(x, y, z)) }

    /// Lays a piece over what is worn beneath it: wherever that would show through, the cloth is lifted clear.
    private func lay(_ g: inout Grid, clear: Float, follow: (Int) -> Float = { _ in 0 }) {
        guard fine, !under.p.isEmpty else { return }
        // Away from the middle of the body, and upwards on the shoulders: directions that do not depend on the folds.
        let way = g.p.map { p -> V in let q = V(p.x, 0, p.z - centre(min(max(p.y, hipY), neckY))), l = max(simd_length(q), 1e-4); return simd_normalize(q / l + V(0, 1.3 * Self.ss(neckY - 0.16, neckY - 0.03, p.y), 0)) }
        for _ in 0..<2 {
            var push = g.p.indices.map { under.lift(g.p[$0], way[$0], clear: clear) }
            for _ in 0..<14 { let q = push; for r in 0..<g.rows { for c in 0..<g.cols { let i = r * g.cols + c
                let l = g.closed ? r * g.cols + (c + g.cols - 1) % g.cols : max(i - 1, r * g.cols), e = g.closed ? r * g.cols + (c + 1) % g.cols : min(i + 1, r * g.cols + g.cols - 1), u = r > 0 ? i - g.cols : i, d = r < g.rows - 1 ? i + g.cols : i
                push[i] = max(q[i], (q[l] + q[e] + q[u] + q[d]) / 4) } } }
            for _ in 0..<3 { let q = push; for r in 1..<(g.rows - 1) { for c in 1..<(g.cols - 1) { let i = r * g.cols + c; push[i] = (q[i] * 2 + q[i - 1] + q[i + 1] + q[i - g.cols] + q[i + g.cols]) / 6 } } }
            for i in g.p.indices where push[i] > 0 { g.p[i] += way[i] * push[i] }
        }
        for i in g.p.indices { let k = follow(i); if k > 0, let s = under.skin(g.p[i]) { g.s[i] = CityClothLayer.mix(g.s[i], s, k) } }
    }
    private func normals(_ g: Grid) -> [V] {
        var n = [V](repeating: .zero, count: g.p.count); let last = g.closed ? g.cols : g.cols - 1
        for r in 0..<(g.rows - 1) { for c in 0..<last { let a = r * g.cols + c, b = r * g.cols + (c + 1) % g.cols, d = a + g.cols, e = b + g.cols, q = simd_cross(g.p[b] - g.p[d], g.p[e] - g.p[a]); n[a] += q; n[b] += q; n[d] += q; n[e] += q } }
        if !g.closed { for r in 0..<g.rows { let a = r * g.cols, b = a + g.cols - 1; if simd_distance(g.p[a], g.p[b]) < 1e-4 { n[a] += n[b]; n[b] = n[a] } } }
        return n.map { simd_length($0) > 1e-12 ? simd_normalize($0) : V(0, 1, 0) }
    }
    /// Turns the edge of a piece in, so that the cloth has a thickness: at the last row, or at the first.
    private func hemmed(_ g: Grid, first: Bool = false, thick: Float = 0.0035, deep: Float = 0.016) -> Grid {
        guard fine, g.hole.isEmpty, g.rows > 3 else { return g }; var o = g; let n = normals(g); var rows: [[V]] = []
        let edge = first ? 0 : g.rows - 1, back = first ? 1 : g.rows - 2
        for (d, t) in [(Float(-0.0012), thick * 0.5), (0.0005, thick), (deep * 0.5, thick * 1.2), (deep, thick * 1.3)] { rows.append((0..<g.cols).map { c in let e = edge * g.cols + c, b = back * g.cols + c, v = g.p[b] - g.p[e], l = max(simd_length(v), 1e-5); var m = n[e]; let p = g.p[e]; if m.x * p.x + m.z * (p.z - centre(min(p.y, neckY))) < 0 , !first { m = -m }; return p + v / l * d - m * t }) }
        func put(_ row: [V]) -> ([V], [Skin], [SIMD2<Float>], [UInt32]) { let a = edge * g.cols, e = a + g.cols; return (row, Array(g.s[a..<e]), Array(g.uv[a..<e]), Array(g.slot[a..<e])) }
        for r in rows { let (p, s, u, k) = put(r); if first { o.p = p + o.p; o.s = s + o.s; o.uv = u + o.uv; o.slot = k + o.slot } else { o.p += p; o.s += s; o.uv += u; o.slot += k }; o.rows += 1 }
        return o
    }
    /// Puts a point `off` above the scanned body: on the smooth surface that the skin and seams around it describe.
    private func fit(_ p0: V, _ on: [Body], off: Float, sigma: Float, axis: V) -> V? {
        var p = p0; for _ in 0..<3 {
            var c = V.zero, n = V.zero, w: Float = 0; let far = sigma * sigma * 9, k = -0.5 / (sigma * sigma), out = p - axis
            on.withUnsafeBufferPointer { q in for i in 0..<q.count { let d = q[i].p - p, l = simd_length_squared(d); if l > far || simd_dot(q[i].n, out) < 0 { continue }; let g = expf(l * k); c += q[i].p * g; n += q[i].n * g; w += g } }
            if w < 0.02 { return nil }; n = simd_normalize(n); p -= n * (simd_dot(p - c / w, n) - off)
        }
        return simd_distance(p, p0) < 0.13 ? p : nil
    }
    /// Where the scanned neck ends in every direction; clothes reach up to it.
    private lazy var collarLine: [Float] = {
        var low = [Float](repeating: 9, count: 24); let z = centre(neckY); for v in body where v.part == 1 { let k = Int((atan2f(v.p.x, v.p.z - z) / (2 * .pi) + 1) * 24 + 0.5) % 24; low[k] = min(low[k], v.p.y) }
        // A clean oval, higher at the back than in front, that covers the edge nearly everywhere.
        for i in low.indices where low[i] > 8 { low[i] = neckY }; let mean = low.reduce(0, +) / 24; var tilt: Float = 0; for i in 0..<24 { tilt += low[i] * cosf(Float(i) / 24 * 2 * .pi) / 12 }; tilt = min(0.004, max(-0.03, tilt))
        func oval(_ i: Int) -> Float { mean + tilt * cosf(Float(i) / 24 * 2 * .pi) }; let miss = (0..<24).map { low[$0] - oval($0) }.sorted()[21]; return (0..<24).map { oval($0) + min(0.02, max(0, miss)) }
    }()
    private func collarAt(_ a: Float) -> Float { let k = (a / (2 * .pi) + 2) * 24, i = Int(k), f = Self.ss(0, 1, k - Float(i)); return collarLine[i % 24] * (1 - f) + collarLine[(i + 1) % 24] * f }
    private func remember(_ g: Grid) { if fine { under.add(g.p, g.s) } }


    /// Joins a grid of points into cloth with smooth normals.
    private func add(_ g: Grid) {
        let base = UInt32(out.verts.count); var n = [V](repeating: .zero, count: g.p.count); let last = g.closed ? g.cols : g.cols - 1
        for r in 0..<(g.rows - 1) { for c in 0..<last {
            let a = r * g.cols + c, b = r * g.cols + (c + 1) % g.cols, d = a + g.cols, e = b + g.cols; if !g.hole.isEmpty, g.hole[a] || g.hole[b] || g.hole[d] || g.hole[e] { continue }
            let q = simd_cross(g.p[b] - g.p[d], g.p[e] - g.p[a]); for i in [a, b, d, e] { n[i] += q }
            for i in [a, b, d, b, e, d] { out.index.append(base + UInt32(i)) } } }
        if !g.closed { for r in 0..<g.rows { let a = r * g.cols, b = a + g.cols - 1; if simd_distance(g.p[a], g.p[b]) < 1e-4 { n[a] += n[b]; n[b] = n[a] } } }      // no crease where the cloth meets itself
        for i in g.p.indices {
            let v = simd_length(n[i]) > 1e-12 ? simd_normalize(n[i]) : V(0, 1, 0), s = g.s[i]; var j: UInt32 = 0, w: UInt32 = 0, left: Int32 = 255
            for k in 0..<4 { var x = Int32(s.w[k] * 255 + 0.5); x = k == 3 ? 0 : min(x, left); j |= UInt32(s.j[k]) << (8 * UInt32(k)); if k < 3 { left -= x; w |= UInt32(x) << (8 * UInt32(k)) } }
            w |= UInt32(max(left, 0)) << 24
            out.verts.append(Vertex(p: (g.p[i].x, g.p[i].y, g.p[i].z), n: (v.x, v.y, v.z), uv: (g.uv[i].x, g.uv[i].y), j: j, w: w, m: 4 + g.slot[i]))
        }
    }

    // MARK: pieces

    /// How far the cloth of `c` stands from the middle of the body.
    private func spread(_ c: CityWear.Shell, _ y: Float, _ a: Float, detail: Int) -> Float {
        let hem = c.hem * H, waistY = 0.605 * H, below = max(0, waistY - y); var R = soft(max(y, hipY), a) + c.ease
        if y < hipY { R = max(R * (1 - 0.015 * Self.ss(hipY, hipY - 0.10, y)), min(soft(y, a), R + 0.02)) + 0.026 * Self.ss(hipY, 0.36 * H, y) * (0.5 + 0.5 * cosf(a)) }      // the thighs, not the pockets and creases of the scan's trousers
        R *= 1 - (1 - c.waist) * exp(-powf((y - waistY) / 0.085, 2))
        if c.belt { R -= 0.010 * exp(-powf((y - waistY) / 0.018, 2)) }
        if hem < waistY {
            let q = min(1, below / (waistY - hem)), flare = c.flare * (hipY - hem) / max(hipY, 0.1); R += flare * Self.ss(0, 1, q) * (0.9 + 0.1 * cosf(2 * a)) + c.hoop * H / 1.8 * powf(q, 0.72) * (1 - 0.14 * q * q)
            if fine {
                // Folds that open towards the hem, each with its own width and wandering a little on the way down.
                let fall = min(1, below / 0.35), drift = a + 0.10 * sinf(y * 5 + a * 2), x = cosf(a), z = sinf(a); let f1 = sinf(drift * 9 + 1.3 * sinf(a * 2)), f2 = sinf(drift * 15 + 2 + 0.8 * fold(x * 1.3, y * 1.2, z * 1.3)), f3 = fold(x * 7, y * 1.5, z * 7)
                R += ((f1 * 0.6 + f2 * 0.4) * 0.012 + f3 * 0.0055) * c.folds * fall; if c.waist < 1 || c.belt { R += 0.0032 * sinf(a * 46 + 3 * fold(x * 3, 1, z * 3)) * expf(-below / 0.07) * min(1, below / 0.012) * min(1, c.folds) }
            } else if detail < 2 { R += (sinf(a * 9 + 1.3 * sinf(a * 2)) * 0.6 + sinf(a * 15 + 2) * 0.4) * 0.012 * c.folds * min(1, below / 0.35) }
            if c.tiers > 0 { R += 0.013 * (1 - (q * Float(c.tiers)).truncatingRemainder(dividingBy: 1)) * (below > 0.02 ? 1 : 0) }
        }
        if fine, y >= hipY - 0.05, c.folds > 0.2 {      // cloth pulled across the chest and the back, and loose above the belt
            let x = sinf(a), z = cosf(a), k = Self.ss(hipY - 0.05, hipY + 0.05, y) * Self.ss(neckY, neckY - 0.10, y); R += (fold(x * 3 + y * 5, y * 11 - abs(x) * 4, z * 3) * 0.0042 + fold(x * 7 - y * 8, y * 20 + abs(x) * 7, z * 7) * 0.0018) * k
            if c.belt { let up = max(0, y - waistY); R += (0.008 + 0.0035 * sinf(a * 31 + 2 * fold(x * 3, 2, z * 3))) * expf(-powf((up - 0.045) / 0.035, 2)) * min(1, up / 0.015) }
        }
        // The shoulders slope from the neck to the arms.
        let k = H / 1.8, down = max(0, neckY + 0.004 - y), f = powf(min(1, down / max(0.02, neckY - shoulder[0].y + 0.030 * k)), 0.72), side = (0.070 + 0.004 * f) * k + (abs(shoulder[0].x) + 0.018 * k - 0.070 * k) * f, front = 0.080 * k + 0.075 * k * f + (down > 0.13 * k ? 9 : 0)
        R -= c.inset; let sn = sinf(a) / side, cs = cosf(a) / front; return min(R, 1 / max(sqrtf(sn * sn + cs * cs), 1e-4) - c.inset * (0.35 + 0.65 * f) + (down > 0.15 * k ? 9 : 0))
    }

    /// Cloth around the trunk from the neck down to the hem.
    private func shell(_ c: CityWear.Shell, detail: Int, near: [Body], lowerOnly: Bool = false) {
        let cols = fine ? 176 : [40, 22, 12][detail], step: Float = fine ? 0.011 : [0.034, 0.07, 0.14][detail], hem = c.hem * H, top = lowerOnly ? min(neckY, 0.615 * H) : neckY - c.neck * H, waistY = 0.605 * H, open = c.open > 0 || c.openTop > 0
        wrapped = lowerOnly && !seated && !child; defer { wrapped = false }
        var ys = ([[0, 0.010, 0.024, 0.040, 0.060, 0.084, 0.112], [0, 0.026, 0.060, 0.110], [0, 0.045, 0.110]][detail] as [Float]).map { top - $0 * H / 1.8 }; let from = ys.last!, n = max(2, Int((from - hem) / step)); for i in 1...n { ys.append(from + (hem - from) * Float(i) / Float(n)) }
        if fine { ys = []; var y = top; while y > hem + 0.004 { ys.append(y); y -= top - y < 0.115 ? 0.0055 : step }; ys.append(hem) }
        if c.trim, detail < 2 { ys.insert(hem + c.band, at: ys.count - 1); ys.sort(by: >) }
        let across = cols + 1, hipR = reach(hipY, .pi / 2); var g = Grid(cols: across, rows: ys.count, p: [], s: [], uv: [], slot: [], closed: false, hole: []), move: [V] = [], sure: [Float] = []
        for y0 in ys {
            var gap: Float = 0; if open { gap = c.openTop + (c.open - c.openTop) * Self.ss(top, hem, y0); if c.openTop > 0 { gap *= 1 - 0.80 * exp(-powf((y0 - waistY - 0.05) / 0.10, 2)) }; gap = max(gap, 0.015) }
            for k in 0..<across {
                let a = open ? gap + (2 * .pi - 2 * gap) * Float(k) / Float(cols) : .pi + 2 * .pi * Float(k) / Float(cols); var y = y0; if hem < waistY { y += (sinf(a * 5 + 0.7) * 0.5 + sinf(a * 3)) * 0.006 * c.folds * Self.ss(waistY, hem, y0) * (hem > 0.38 * H ? 0.25 : 1) }
                var R = spread(c, y, a, detail: detail) + (open && (k == 0 || k == cols) ? 0.004 : 0); if lowerOnly { R = tied(R, y, a) }; let mid = V(0, y, centre(max(y, hipY))); var p = mid + V(sinf(a) * R, 0, cosf(a) * R)
                if fine, !lowerOnly { let (q, d) = worn(p, c, top: top, a: a, mid: mid, plain: R); p = q; move.append(d ?? .zero); sure.append(d == nil ? 0 : 1) }
                g.p.append(p); g.s.append(skin(p, near, stiff: c.hoop > 0 ? 1 : 0)); g.uv.append(SIMD2(a * max(hipR, 0.1), y))
                let band = (c.trim && (y0 <= hem + c.band + 0.001 || y0 > top - min(0.032, c.band))) || (c.belt && abs(y0 - waistY) < max(0.017, fine ? 0 : step * 0.45)); g.slot.append(band ? 2 : UInt32(c.slot))
            }
        }
        if !move.isEmpty { relax(&move, &sure, cols: across, closed: false, times: 7); for i in move.indices { g.p[i] += move[i] }
            hang(&g, ys, cols: cols, open: open)
            // The edge at the neck runs round evenly.
            for r in 0..<g.rows where ys[r] > top - 0.06 { let k = Self.ss(top - 0.06, top - 0.02, ys[r]), row = r * across; var q = Array(g.p[row..<(row + across)]); for _ in 0..<40 { let o = q; for c in 0..<across { let l = c > 0 ? c - 1 : open ? 0 : cols - 1, e = c < cols ? c + 1 : open ? cols : 1; q[c] = (o[l] + o[e] + o[c] * 2) / 4 } }; for c in 0..<across where !(open && (c == 0 || c == cols)) { g.p[row + c] += (q[c] - g.p[row + c]) * k } }
            if !open { for r in 0..<g.rows { let a = r * across; g.p[a + cols] = g.p[a] } } }
        for i in g.p.indices { g.s[i] = skin(g.p[i], near, stiff: c.hoop > 0 ? 1 : 0) }
        lay(&g, clear: 0.004); remember(g); add(hemmed(g))
    }
    /// Cloth hangs from what stands out and spans the hollows between: nothing small of the body shows through it.
    private func hang(_ g: inout Grid, _ ys: [Float], cols: Int, open: Bool) {
        let n = cols + 1, rows = g.rows, z = ys.map { _ in centre(hipY) }; func at(_ i: Int) -> V { V(g.p[i].x, 0, g.p[i].z - z[i / n]) }; let r0 = g.p.indices.map { simd_length(at($0)) }
        func blur(_ v: [Float], around: Int, along: Int) -> [Float] {
            var v = v
            for _ in 0..<around { let q = v; for r in 0..<rows { for c in 0..<n { let i = r * n + c, l = c > 0 ? i - 1 : open ? i : i + cols - 1, e = c < cols ? i + 1 : open ? i : i - cols + 1; v[i] = (q[l] + 2 * q[i] + q[e]) / 4 } } }
            for _ in 0..<along { let q = v; for r in 0..<rows { for c in 0..<n { let i = r * n + c; v[i] = (q[max(0, r - 1) * n + c] + 2 * q[i] + q[min(rows - 1, r + 1) * n + c]) / 4 } } }
            return v
        }
        let even = blur(r0, around: 36, along: 12); var over = zip(r0, even).map { max(0, $0 - $1) }
        for _ in 0..<3 { let q = over; for r in 0..<rows { for c in 0..<n { let i = r * n + c; over[i] = max(q[i], q[c > 0 ? i - 1 : open ? i : i + cols - 1], q[c < cols ? i + 1 : open ? i : i - cols + 1], q[max(0, r - 1) * n + c], q[min(rows - 1, r + 1) * n + c]) } } }
        over = blur(over, around: 24, along: 6)
        for r in 0..<rows { let y = ys[r], k = Self.ss(0.36 * H, 0.47 * H, y) * Self.ss(0.80 * H, 0.765 * H, y); if k <= 0 { continue }
            for c in 0..<n { let i = r * n + c, a = at(i), l = max(r0[i], 1e-4), x = a.x / l, f = a.z / l, pleat = fold(x * 4 + y * 3, y * 7 - abs(x) * 3, f * 4) * 0.0035; g.p[i] += a / l * (even[i] + over[i] + pleat - r0[i]) * k } }
        // From the widest place of the hips it falls straight, rather than clinging to what is below.
        guard !seated else { return }; var more = [Float](repeating: 0, count: g.p.count)
        for c in 0..<n { var run: Float = 0; for r in 0..<rows where ys[r] < 0.60 * H { let i = r * n + c, l = simd_length(at(i)); if r > 0 { run -= 0.05 * (ys[r - 1] - ys[r]) }; more[i] = max(0, run - l); run = max(run, l) } }
        more = blur(more, around: 12, along: 3); for i in more.indices where more[i] > 0 { let v = at(i); g.p[i] += simd_normalize(v) * more[i] }
    }
    /// A wrap round bare hips is pulled close at the belt and only hangs free below them.
    private func tied(_ R: Float, _ y: Float, _ a: Float) -> Float {
        let r = soft(y, a)
        let free = Self.ss(0.585 * H, 0.47 * H, y); return max(r + 0.006, (r + 0.008) * (1 - free) + min(R, r + 0.045 + 0.06 * Self.ss(0.50 * H, 0.34 * H, y)) * free)
    }
    /// Evens out how far points are moved, so that no thread strays from its neighbours; unsure ones take the word of the others.
    private func relax(_ d: inout [V], _ w: inout [Float], cols: Int, closed: Bool, times: Int) {
        let rows = d.count / cols; for i in d.indices { d[i] *= w[i] }
        for _ in 0..<times { let q = d, k = w; for r in 0..<rows { for c in 0..<cols { let i = r * cols + c, l = closed ? r * cols + (c + cols - 1) % cols : max(i - 1, r * cols), e = closed ? r * cols + (c + 1) % cols : min(i + 1, r * cols + cols - 1), u = r > 0 ? i - cols : i, b = r < rows - 1 ? i + cols : i; d[i] = (q[i] * 2 + q[l] + q[e] + q[u] + q[b]) / 6; w[i] = (k[i] * 2 + k[l] + k[e] + k[u] + k[b]) / 6 } } }
        for i in d.indices { d[i] = w[i] > 1e-4 ? d[i] / w[i] : .zero }
    }

    /// From the waist up the cloth lies on the body itself: over the chest and the shoulder blades, and up to the neck.
    private func worn(_ p: V, _ c: CityWear.Shell, top: Float, a: Float, mid: V, plain: Float) -> (V, V?) {
        let waistY = 0.605 * H, k = Self.ss(waistY + 0.015, waistY + 0.11, p.y); if k <= 0 { return (p, .zero) }
        let smooth = min(soft(max(p.y, hipY), a) + c.ease, 9), extra = p.y < neckY - 0.13 * H / 1.8 ? max(-0.006, min(0.02, plain - smooth + c.inset)) : 0, high = Self.ss(neckY - 0.10, neckY, p.y)
        var q = p; if c.neck < 0.01 { let up = collarAt(a) + 0.007 - top; if up > 0 { q.y += up * Self.ss(top - 0.075, top, p.y) } }
        let off = (c.ease * 0.62 + 0.003) * (1 - 0.45 * high) + extra - c.inset * 0.55; guard let f = flesh.above(q, off: max(0.0015, off + 0.0025)) ?? fit(q, trunk, off: max(0.0015, off), sigma: 0.020 - 0.006 * high, axis: V(0, q.y - 0.10 * high, mid.z)) else { return (q, nil) }; return (q, (f - q) * k)
    }
    private lazy var trunk: [Body] = body.filter { $0.part < 2 && $0.p.y > 0.56 * H && $0.p.y < neckY + 0.10 && (!$0.arm || abs($0.p.x) < abs(shoulder[0].x) * 1.05) }
    private lazy var arms: [[Body]] = (0..<2).map { s in body.filter { v in v.part == 0 && (v.p.x > 0) == (elbow[s].x > 0) && (v.arm || abs(v.p.x) > abs(shoulder[s].x) * 0.72 && v.p.y > shoulder[s].y - 0.10) } }

    private func sleeves(_ c: CityWear.Sleeve, detail: Int) {
        let cols = fine ? 56 : [12, 8, 5][detail], n = fine ? 120 : [18, 9, 5][detail]
        for s in 0..<2 {
            let S = shoulder[s], E = elbow[s], W = wrist[s], d0 = simd_normalize(E - S), d1 = simd_normalize(W - E), start = S - d0 * 0.046 * (H / 1.8), rows = max(3, Int(Float(n) * c.length) + 2)
            var g = Grid(cols: cols, rows: rows, p: [], s: [], uv: [], slot: [], closed: true, hole: []), move: [V] = [], sure: [Float] = [], rise: [V] = []; let side = simd_normalize(simd_cross(d0, V(0, 0, 1)))
            for r in 0..<rows {
                let t = (fine ? { let x = Float(r) / Float(rows - 1); return (x < 0.25 ? x * x * 2 : x - 0.125) / 0.875 * c.length }() : detail == 0 ? (r < 4 ? Float(r) * 0.0375 : 0.1125 + Float(r - 3) / Float(max(1, rows - 4)) * (c.length - 0.1125)) : powf(Float(r) / Float(rows - 1), 1.25) * c.length), q = t < 0.5 ? start + (E - start) * (t * 2) : E + (W - E) * ((t - 0.5) * 2), k = Self.ss(0.40, 0.60, t), d = simd_normalize(d0 * (1 - k) + d1 * k), u = simd_normalize(side - d * simd_dot(side, d)), v = simd_cross(d, u)
                let i = min(t * 8, 7.99), i0 = Int(i); var R = armR[s][i0] + (armR[s][i0 + 1] - armR[s][i0]) * (i - Float(i0)); R = min(R, (0.060 + 0.012 * Self.ss(0.1, 0.4, t)) * H / 1.8) + c.ease + c.bell * Self.ss(0.35, 1, t) + c.puff * sinf(min(1, t / 0.42) * .pi) ; R *= t < 0.15 ? 0.30 + 0.70 * sqrtf(max(0, 1 - powf(1 - t / 0.15, 2))) : 1
                let up = Self.ss(0.16, 0, t) * 0.70, el = Self.ss(0.44, 0.56, t), sk = Skin(j: SIMD4(Self.clav[s], Self.upper[s], Self.fore[s], 0), w: SIMD4(up, (1 - up) * (1 - el), (1 - up) * el, 0))
                for k in 0..<cols { let a = Float(k) / Float(cols) * 2 * .pi, fold = fine ? crease(s, t, a) : detail == 0 ? 0.004 * sinf(a * 3 + t * 19) + 0.003 * sinf(t * 46 + a) : 0, sag = c.bell * 1.6 * Self.ss(0.6, 1, t)
                    var p = q + (u * cosf(a) + v * sinf(a)) * (R + fold)
                    if fine { p = q + (u * cosf(a) + v * sinf(a)) * R; move.append(.zero); sure.append(1); let on = Self.ss(0.05, 0.13, t), line = q; if on > 0 { let more = c.bell * Self.ss(0.35, 1, t) + c.puff * sinf(min(1, t / 0.42) * .pi), last = move.count - 1, from = q + (u * cosf(a) + v * sinf(a)) * 0.055; let dir = u * cosf(a) + v * sinf(a)
                        // On the same body as the cloth of the trunk, just under its edge at the shoulder; a long sleeve ends outside the scan's own cuff.
                        let snug = flesh.out(q, dir, off: c.ease * 0.62 + 0.0040 - 0.0035 * Self.ss(0.30, 0.10, t) + more).map { q + dir * $0 }, end = Self.ss(0.72, 0.90, t), loose = end > 0 || snug == nil && t > 0.25 ? fit(from, arms[s], off: c.ease * 0.55 + 0.002 + more, sigma: 0.015, axis: line) : nil
                        if let f = snug, let g = loose { move[last] = (f + (g - f) * end - p) * on } else if let f = snug ?? loose { move[last] = (f - p) * on } else { sure[last] = 0 } }; rise.append((u * cosf(a) + v * sinf(a)) * fold) }
                    p.y -= sag * 0.35; g.p.append(p); g.s.append(sk); g.uv.append(SIMD2(a * 0.06, t * 0.6)); g.slot.append(c.trim && t > c.length - 0.05 ? 2 : UInt32(c.slot)) }
            }
            if fine { relax(&move, &sure, cols: cols, closed: true, times: 8); for i in move.indices { g.p[i] += move[i] + rise[i] } }
            remember(g); add(hemmed(g))
        }
    }
    /// Creases of a sleeve: gathered in the bend of the elbow and above the cuff, pulled slantwise from the shoulder.
    private func crease(_ s: Int, _ t: Float, _ a: Float) -> Float {
        let x = cosf(a), z = sinf(a), side = Float(s) * 7, bend = expf(-powf((t - 0.5) / 0.085, 2)), cuff = expf(-powf((t - 0.90) / 0.10, 2)), top = Self.ss(0.03, 0.14, t)
        let fine = fold(x * 1.3 + side, t * 34 + x * 1.5, z * 1.3), long = fold(x * 2.2 + t * 5 + side, t * 9, z * 2.2 - t * 4), tiny = fold(x * 3 - side, t * 70 + z * 3, z * 3)
        return ((fine * (0.0055 * bend + 0.0045 * cuff + 0.0014)) + long * 0.0055 + tiny * 0.0013) * top
    }

    /// Cloth hanging from the shoulders down the back.
    private func cloak(hem h: Float, detail: Int, near: [Body]) {
        let cols = fine ? 120 : [22, 12, 7][detail], step: Float = fine ? 0.013 : [0.045, 0.09, 0.18][detail], hem = h * H, top = neckY - 0.005, rows = max(4, Int((top - hem) / step) + 1), span: Float = 2.05; var g = Grid(cols: cols, rows: rows, p: [], s: [], uv: [], slot: [], closed: false, hole: [])
        let sh = abs(shoulder[0].x) + 0.050
        for r in 0..<rows { let y = top + (hem - top) * Float(r) / Float(rows - 1), down = top - y
            for k in 0..<cols { let u = Float(k) / Float(cols - 1) * 2 - 1, a = .pi + u * span
                // Over the shoulders the cloak spans the arms, then falls straight.
                let slope = Self.ss(0, 0.105 * H, down), over = V(sinf(a) * (0.075 + (sh - 0.075) * slope) , 0, cosf(a) * (0.085 + (0.115) * slope)), hang = 1 + 0.16 * Self.ss(0.1, 0.8, down), w = sinf(u * 13) * 0.012 * Self.ss(0.1, 0.5, down) + (fine ? (fold(u * 9, y * 1.6, 3) * 0.012 + fold(u * 22, y * 2.6, 9) * 0.004) * Self.ss(0.04, 0.5, down) : 0)
                let R = max(simd_length(SIMD2(over.x, over.z)) * hang + w, down < 0.16 ? reach(y, a) + 0.030 : 0), p = V(sinf(a) * R, y, centre(max(y, hipY)) + cosf(a) * R)
                let l = Self.ss(0.05, 0.9, down) * 0.62; g.p.append(p); g.s.append(Skin(j: SIMD4(Self.spine2, 2, Self.pelvis, Self.neck), w: SIMD4((1 - l) * 0.85, (1 - l) * 0.15, l, 0))); g.uv.append(SIMD2(u * 0.7, y)); g.slot.append((fine ? y < hem + 0.022 : r == rows - 1) && detail < 2 ? 2 : 6) } }
        let n = cols; lay(&g, clear: 0.006) { 0.9 * Self.ss(0.34, 0.05, Float($0 / n) * step) }; add(hemmed(g))
    }

    /// A long cloth wound round the body, over the left shoulder and under the right arm.
    private func drape(over c: CityWear.Shell, detail: Int, near: [Body]) {
        let cols = fine ? 176 : [36, 20, 10][detail], rows = fine ? 110 : [22, 11, 6][detail]; var g = Grid(cols: cols, rows: rows, p: [], s: [], uv: [], slot: [], closed: true, hole: [])
        for r in 0..<rows { let f = Float(r) / Float(rows - 1)
            for k in 0..<cols { let a = Float(k) / Float(cols) * 2 * .pi, left = 0.5 + 0.5 * sinf(a), top = 0.60 * H + (neckY - 0.012 - 0.60 * H) * powf(left, 0.8), hem = (0.20 + 0.10 * left) * H, y = top + (hem - top) * f
                var R = max(reach(y, a), y < hipY ? reach(hipY, a) * 0.96 : 0) + 0.034 + 0.05 * Self.ss(0.55 * H, hem, y); R += sinf((y - a * 0.17) * 62 + (fine ? 1.6 * fold(sinf(a) * 2, y * 4, cosf(a) * 2) : 0)) * 0.006 * (detail == 0 ? 1 : 0.4) + (fine ? fold(sinf(a) * 4, y * 16 - a * 2.7, cosf(a) * 4) * 0.004 : 0) + sinf(a * 8) * 0.008 * f; R = max(R, spread(c, y, a, detail: detail) + [0.016, 0.022, 0.032][detail]); if y > neckY - 0.06 { R = min(R, 0.155) }
                let p = V(sinf(a) * R, y, centre(max(y, hipY)) + cosf(a) * R); g.p.append(p); g.s.append(skin(p, near)); g.uv.append(SIMD2(a * 0.18, y)); g.slot.append(fine ? (f < 0.035 || f > 0.965 ? 2 : 6) : r == 0 || r == rows - 1 ? 2 : 6) } }
        lay(&g, clear: 0.006); remember(g); add(hemmed(hemmed(g), first: true))
    }

    private func apron(hem h: Float, over c: CityWear.Shell, detail: Int, near: [Body]) {
        let cols = fine ? 64 : [11, 7, 4][detail], rows = fine ? 80 : [16, 8, 4][detail], top = 0.61 * H, hem = h * H; var g = Grid(cols: cols, rows: rows, p: [], s: [], uv: [], slot: [], closed: false, hole: [])
        for r in 0..<rows { let y = top + (hem - top) * Float(r) / Float(rows - 1); for k in 0..<cols { let u = Float(k) / Float(cols - 1) * 2 - 1, a = u * (0.85 - (c.hoop > 0 ? 0.20 : 0)), R = spread(c, y, a, detail: detail) + [0.012, 0.018, 0.028][detail], p = V(sinf(a) * R, y, centre(max(y, hipY)) + cosf(a) * R); g.p.append(p); g.s.append(skin(p, near, stiff: c.hoop > 0 ? 1 : 0)); g.uv.append(SIMD2(u * 0.25, y)); g.slot.append(7) } }
        lay(&g, clear: 0.004); remember(g); add(hemmed(g))
    }

    /// Hood, wimple or veil: a shell round the head, open at the face, and a cape on the shoulders.
    private func hood(over s: CityWear.Shell?, detail: Int, near: [Body]) {
        let cols = fine ? 112 : [24, 14, 8][detail], rows = fine ? 72 : [13, 8, 5][detail]; var g = Grid(cols: cols, rows: rows, p: [], s: [], uv: [], slot: [], closed: true, hole: [])
        let rx = headR.x + 0.020, rz = headR.y + 0.018, up = topY - headC.y + 0.016
        for r in 0..<rows { let f = Float(r) / Float(rows - 1), phi = 1.10 + (Float.pi - 1.10) * f
            for k in 0..<cols { let a = Float(k) / Float(cols) * 2 * .pi, y = sinf(phi) * cosf(a), x = sinf(phi) * sinf(a), down = max(0, -y)
                var p = headC + V(x * rx * (1 - 0.18 * down), y > 0 ? y * up : y * (headC.y - neckY + 0.015), cosf(phi) * rz); if f < 0.12 { p.z += 0.006 }; p += simd_normalize(V(x, y, 0) + 1e-5) * (0.004 * sinf(a * 7) * f + (fine ? fold(x * 3, y * 5, phi * 5) * 0.0035 * min(1, f * 5) * (0.4 + 0.6 * down) : 0))
                let nk = Self.ss(eyeY - 0.06, neckY, p.y) * 0.8; g.p.append(p); g.s.append(Skin(j: SIMD4(Self.head, Self.neck, 0, 0), w: SIMD4(1 - nk, nk, 0, 0))); g.uv.append(SIMD2(a * 0.12, phi * 0.12)); g.slot.append(3) } }
        add(hemmed(g, first: true, thick: 0.004))
        let n = fine ? 30 : [6, 4, 3][detail]; var c = Grid(cols: cols, rows: n, p: [], s: [], uv: [], slot: [], closed: true, hole: [])
        for r in 0..<n { let f = Float(r) / Float(n - 1); for k in 0..<cols { let a = Float(k) / Float(cols) * 2 * .pi, y = neckY + 0.045 - f * 0.115 * H, w = 0.066 + (abs(shoulder[0].x) - 0.035) * powf(f, 0.62), d = 0.075 + 0.070 * powf(f, 0.7)
            let e = max(simd_length(SIMD2(sinf(a) * w, cosf(a) * d)), s.map { y < neckY ? spread($0, y, a, detail: detail) + [0.014, 0.020, 0.030][detail] : 0 } ?? 0), p = V(sinf(a) * e, y + 0.012 * cosf(2 * a) * f, centre(min(y, neckY)) + cosf(a) * e); c.p.append(p); c.s.append(Skin(j: SIMD4(Self.neck, Self.spine2, 0, 0), w: SIMD4(0.5 * (1 - f), 1 - 0.5 * (1 - f), 0, 0))); if fine { c.p[c.p.count - 1] += V(sinf(a), 0, cosf(a)) * (0.004 * sinf(a * 11) + 0.005 * fold(sinf(a) * 4, y * 5, cosf(a) * 4)) * f }; c.uv.append(SIMD2(a * 0.12, y)); c.slot.append(3) } }
        lay(&c, clear: 0.006) { Self.ss(0, 0.45, Float($0 / cols) / Float(n - 1)) }; add(hemmed(c))
    }

    private func hat(_ h: CityWear.Hat, detail: Int) {
        let cols = fine ? 120 : [24, 14, 8][detail], brow = eyeY + 0.052 * (H < 1.6 ? 0.9 : 1), rise = topY - brow, rx = headR.x + 0.010, rz = headR.y + 0.010
        // Outline from the rim to the crown: how far out (metres past the head, or a share of it) and how high.
        var line: [(r: Float, add: Float, y: Float, slot: UInt32)]
        func dome(_ lift: Float, _ e: Float = 0, _ y0: Float = 0) -> [(r: Float, add: Float, y: Float, slot: UInt32)] { (0...6).map { i in let a = Float(i) / 6 * .pi / 2; return (cosf(a), e * cosf(a), y0 + sinf(a) * (rise + lift), 3) } }
        switch h {
        case .none: return
        case .band: line = [(1, -0.006, -0.004, 2), (1, -0.001, 0.000, 2), (1, -0.001, 0.014, 2), (1, -0.006, 0.018, 2)]
        case .cap: line = [(1, 0.004, -0.006, 3), (1, 0.009, 0.004, 3), (1, 0.005, 0.014, 3)] + dome(0.010, 0.003, 0.014)
        case .furCap: line = [(1, 0.004, -0.03, 3), (1, 0.034, -0.02, 3), (1, 0.040, 0.03, 3), (1, 0.022, 0.055, 3)] + dome(0.035, 0.018, 0.05)
        case .straw: line = [(1, 0.150, -0.022, 3), (1, 0.075, -0.004, 3), (1, 0.004, 0.006, 4), (1, 0.003, 0.030, 4)] + dome(0.012, 0.002, 0.034)
        case .cone: line = [(1, 0.150, -0.030, 3), (1, 0.060, 0.030, 3), (0.80, 0, 0.085, 3), (0.32, 0, 0.150, 3), (0, 0, 0.190, 3)]
        case .turban: line = [(1, 0.004, -0.012, 3), (1, 0.030, 0.000, 3), (1, 0.040, 0.022, 3), (1, 0.030, 0.040, 3), (1, 0.040, 0.056, 3), (1, 0.026, 0.080, 3), (0.7, 0.010, 0.100, 3), (0.3, 0, rise + 0.022, 3), (0, 0, rise + 0.026, 3)]
        case .beret: line = [(1, 0.002, -0.010, 3), (1, 0.005, 0.006, 3), (1, 0.040, 0.018, 3), (1, 0.047, 0.034, 3), (0.9, 0.010, 0.066, 3), (0.4, 0, rise + 0.014, 3), (0, 0, rise + 0.012, 3)]
        case .tricorne: line = [(1, 0.105, 0.050, 2), (1, 0.080, 0.036, 3), (1, 0.003, 0.004, 3)] + dome(0.014, 0.002, 0.016)
        case .bonnet: bonnet(detail: detail); return
        case .topHat: line = [(1, 0.050, 0.004, 3), (1, 0.046, 0.010, 3), (1, 0.002, 0.008, 4), (1, 0.001, 0.030, 4), (1, -0.002, 0.070, 3), (1, 0.004, rise + 0.075, 3), (0.96, 0, rise + 0.080, 3), (0, 0, rise + 0.080, 3)]
        case .bowler: line = [(1, 0.040, 0.012, 3), (1, 0.034, 0.004, 3), (1, 0.002, 0.004, 4), (1, 0.002, 0.020, 4)] + dome(0.016, 0.003, 0.024)
        case .flatCap: line = [(1, 0.003, -0.004, 3), (1, 0.012, 0.012, 3), (1, 0.020, 0.030, 3), (0.94, 0.008, 0.056, 3), (0.6, 0, rise + 0.010, 3), (0, 0, rise + 0.014, 3)]
        case .cloche: line = [(1, 0.030, -0.030, 3), (1, 0.010, -0.008, 3), (1, 0.006, 0.010, 4), (1, 0.006, 0.028, 4)] + dome(0.012, 0.005, 0.030)
        case .fedora: line = [(1, 0.066, 0.000, 3), (1, 0.030, 0.006, 3), (1, 0.003, 0.006, 4), (1, 0.002, 0.028, 4), (0.98, 0, 0.060, 3), (0.86, 0, rise + 0.030, 3), (0.62, 0, rise + 0.034, 3), (0, 0, rise + 0.018, 3)]
        }
        if fine { line = rounded(line, rise: rise, rx: rx) }
        var g = Grid(cols: cols, rows: line.count, p: [], s: [], uv: [], slot: [], closed: true, hole: [])
        for q in line { for k in 0..<cols { let a = Float(k) / Float(cols) * 2 * .pi; var e = q.add, y = q.y
            if h == .tricorne, q.add > 0.05 { let c = 0.5 + 0.5 * cosf(3 * a); e *= 0.42 + 0.66 * c; y += 0.034 * (1 - c) }
            if h == .flatCap, q.y < 0.02 { e += 0.050 * powf(max(0, cosf(a)), 3); y -= 0.008 * max(0, cosf(a)) }
            if h == .furCap { e += 0.004 * sinf(a * 11 + q.y * 90) }
            if h == .turban { y += 0.012 * sinf(a + q.y * 40); if fine { e += (0.0045 * sqrtf(abs(sinf(q.y * 105 + a + 0.5 * sinf(a * 2)))) + 0.002 * fold(sinf(a) * 3, q.y * 60 + a, cosf(a) * 3)) * min(1, q.r * 1.5) } }
            if fine, h == .straw || h == .cone { e += 0.0012 * sinf(q.add * 900 + q.y * 700) }
            if fine, h != .topHat, h != .turban, h != .band { e += 0.0016 * fold(sinf(a) * 3, q.y * 25, cosf(a) * 3) * q.r }
            if h == .cloche { y -= 0.018 * max(0, -cosf(a)) }
            let tilt = -0.10 * cosf(a) * rz * -1, p = V(headC.x + sinf(a) * (rx * q.r + e), brow + y + tilt * 0.5, headC.z + cosf(a) * (rz * q.r + e)); g.p.append(p); g.s.append(Skin(j: SIMD4(Self.head, 0, 0, 0), w: SIMD4(1, 0, 0, 0))); g.uv.append(SIMD2(a * 0.10, y)); g.slot.append(q.slot) } }
        add(g)
    }

    /// The outline of a hat drawn as a curve instead of corners, with an underside to its brim.
    private func rounded(_ l: [(r: Float, add: Float, y: Float, slot: UInt32)], rise: Float, rx: Float) -> [(r: Float, add: Float, y: Float, slot: UInt32)] {
        var l = l; if l[0].add > 0.02, let k = l.firstIndex(where: { $0.add < 0.012 }) { let brim = l[0..<max(k, 1)], q = l[k]; l = [(q.r, q.add - 0.002, q.y - 0.004, l[0].slot)] + brim.reversed().map { ($0.r, $0.add - 0.0015, $0.y - 0.0035, l[0].slot) } + l }
        func at(_ q: (r: Float, add: Float, y: Float, slot: UInt32)) -> V { V(q.r * rx, q.add, q.y) }; var o: [(r: Float, add: Float, y: Float, slot: UInt32)] = []
        func d(_ a: V, _ b: V) -> Float { sqrtf(max(simd_length(SIMD2(a.x + a.y - b.x - b.y, a.z - b.z)), 1e-4)) }
        for i in 0..<(l.count - 1) {
            let p1 = at(l[i]), p2 = at(l[i + 1]), p0 = i > 0 ? at(l[i - 1]) : p1 * 2 - p2, p3 = i + 2 < l.count ? at(l[i + 2]) : p2 * 2 - p1, t1 = d(p0, p1), t2 = t1 + d(p1, p2), t3 = t2 + d(p2, p3), len = simd_length(SIMD2(p1.x + p1.y - p2.x - p2.y, p1.z - p2.z)), n = max(2, min(14, Int(len / 0.005)))
            for j in 0..<n { let t = t1 + (t2 - t1) * Float(j) / Float(n)
                func m(_ a: V, _ b: V, _ x: Float, _ y: Float) -> V { a * ((y - t) / (y - x)) + b * ((t - x) / (y - x)) }
                let a1 = m(p0, p1, 0, t1), a2 = m(p1, p2, t1, t2), a3 = m(p2, p3, t2, t3), b1 = m(a1, a2, 0, t2), b2 = m(a2, a3, t1, t3), c = m(b1, b2, t1, t2); o.append((max(0, c.x / rx), c.y, c.z, j * 2 < n ? l[i].slot : l[i + 1].slot)) }
        }
        o.append(l[l.count - 1]); return o
    }

    /// A linen cap or bonnet: gathered round the back of the head, with a frill framing the face.
    private func bonnet(detail: Int) {
        let cols = fine ? 168 : [30, 16, 9][detail]; var line: [(phi: Float, out: Float, slot: UInt32)] = [(0.98, 0.030, 2), (1.12, 0.014, 2), (1.20, 0.004, 3), (1.45, 0.010, 3), (1.80, 0.016, 3), (2.20, 0.016, 3), (2.60, 0.010, 3), (.pi, 0.006, 3)]
        if fine { let l = line; line = (0...64).map { i in let phi = 0.98 + (Float.pi - 0.98) * Float(i) / 64, k = min(l.count - 2, max(0, (l.firstIndex { $0.phi > phi } ?? l.count) - 1)), t = Self.ss(l[k].phi, l[k + 1].phi, phi); return (phi, l[k].out + (l[k + 1].out - l[k].out) * t, phi < 1.17 ? 2 : 3) } }
        var g = Grid(cols: cols, rows: line.count, p: [], s: [], uv: [], slot: [], closed: true, hole: []); let rx = headR.x + 0.010, rz = headR.y + 0.012, up = topY - headC.y + 0.008, jaw = (headC.y - neckY) * 0.62
        for (r, q) in line.enumerated() { for k in 0..<cols { let a = Float(k) / Float(cols) * 2 * .pi, x = sinf(q.phi) * sinf(a), y = sinf(q.phi) * cosf(a), chin = Self.ss(-0.75, -1, y / max(sinf(q.phi), 0.01)), e = q.out + (fine ? (q.phi < 1.17 ? 0.005 * sinf(a * 28 + sinf(a * 5)) * Self.ss(1.19, 1.02, q.phi) : 0.0022 * sinf(a * 28 + sinf(a * 5)) * Self.ss(1.9, 1.2, q.phi)) + 0.003 * fold(x * 4, y * 4, q.phi * 4) * Self.ss(1.2, 1.6, q.phi) : r < 2 ? 0.006 * sinf(a * 14) : 0.003 * sinf(a * 14) * Float(max(0, 5 - r)) / 3)
            var p = headC + V(x * (rx + e), y > 0 ? y * (up + e) : y * (jaw + e * 0.5), cosf(q.phi) * (rz + e)); p.z -= 0.050 * chin * (cosf(q.phi) > -0.2 ? 1 : 0); g.p.append(p); g.s.append(Skin(j: SIMD4(Self.head, 0, 0, 0), w: SIMD4(1, 0, 0, 0))); g.uv.append(SIMD2(a * 0.10, q.phi * 0.11)); g.slot.append(q.slot) } }
        add(g)
    }

    private func collar(detail: Int, near: [Body]) {
        let cols = fine ? 96 : [20, 12, 7][detail], rows = fine ? 9 : 3; var g = Grid(cols: cols, rows: rows, p: [], s: [], uv: [], slot: [], closed: true, hole: [])
        for i in 0..<rows { let r = Float(i) * 2 / Float(rows - 1); for k in 0..<cols { let a = Float(k) / Float(cols) * 2 * .pi, z = H / 1.8, y = neckY - 0.014 * z + r * 0.015 * z, p = V(sinf(a) * (0.072 - 0.003 * r) * z, y - 0.012 * z * cosf(a), centre(neckY) + cosf(a) * (0.084 - 0.004 * r) * z); g.p.append(p); g.s.append(Skin(j: SIMD4(Self.neck, Self.spine2, 0, 0), w: SIMD4(0.5, 0.5, 0, 0))); g.uv.append(SIMD2(a * 0.07, y)); g.slot.append(2) } }
        add(hemmed(g))
    }

    // MARK: few clothes

    private lazy var flesh: CityFlesh = {
        // The skin of the scanned neck, in 32 directions from its edge upwards.
        let D = 32, skin = body.filter { $0.part == 1 && $0.p.y < neckY + 0.07 }.map { v -> (a: Float, y: Float, r: Float) in let z = v.p.z - centre(v.p.y); return (atan2f(v.p.x, z), v.p.y, simd_length(SIMD2(v.p.x, z))) }
        func off(_ a: Float, _ b: Float) -> Float { let d = abs(a - b).truncatingRemainder(dividingBy: 2 * .pi); return min(d, 2 * .pi - d) }
        var low = (0..<D).map { k -> Float in let a = Float(k) / Float(D) * 2 * .pi; return skin.filter { off($0.a, a) < 0.16 }.map(\.y).min() ?? neckY }; for _ in 0..<2 { let q = low; for i in 0..<D { low[i] = (q[(i + D - 1) % D] + 2 * q[i] + q[(i + 1) % D]) / 4 } }
        let neck = (0..<D).map { k -> (low: Float, r: [Float]) in let a = Float(k) / Float(D) * 2 * .pi, near = skin.filter { off($0.a, a) < 0.42 }
            return (low[k], (0..<26).map { i in let y = low[k] + Float(i) * 0.01; var w: Float = 1e-6, r = 0.058 * H / 1.8 * w; for q in near { let u = off(q.a, a) / 0.16, v = (q.y - y) / 0.011, g = expf(-u * u - v * v); r += q.r * g; w += g }; return r / w }) }
        return CityFlesh(.init(height: H, female: female, shoulder: shoulder, elbow: elbow, wrist: wrist, kneeX: legs.w > 0 ? legs.x : 0.10 * H / 1.8, kneeY: kneeY, kneeZ: legs.y, ankleX: legs.w > 0 ? legs.z : 0.11 * H / 1.8, neckY: neckY, centre: { self.centre($0) }, reach: { self.reach($0, $1) },
            neck: neck))
    }()
    private lazy var bones: [Body] = { let all = body.filter { $0.part < 2 && $0.p.y < neckY + 0.14 }; return all.count > 3600 ? stride(from: 0, to: all.count, by: all.count / 3600 + 1).map { all[$0] } : all }()
    /// The trunk of the real body, which wraps move with.
    private lazy var torso: [Body]? = { guard real, let m = CityBodies.mesh(female: female, level: 1) else { return nil }; let l = m.p.indices.filter { m.arm[$0] < 0.5 && m.p[$0].y > hipY - 0.05 && m.p[$0].y < neckY }, k = l.count / 2400 + 1; return stride(from: 0, to: l.count, by: k).map { let i = l[$0]; return Body(p: m.p[i], s: Self.unpack(m.j[i], m.w[i]), part: 0, arm: false, n: m.n[i]) } }()
    /// How bare skin moves: like the scan round it, either leg by itself.
    private func living(_ p: V, _ round: [Body]? = nil) -> Skin {
        let bones = round ?? self.bones
        var w = [Float](repeating: 0, count: 80), any: Float = 0, R: Float = 0.0064; let apart = p.y < hipY - 0.06
        bones.withUnsafeBufferPointer { q in while any <= 0, R < 1 { for i in 0..<q.count { let d = simd_distance_squared(q[i].p, p); if d >= R || apart && (q[i].p.x > 0) != (p.x > 0) { continue }; let g = (1 - d / R) * (1 - d / R) / (d + 0.0008); any += g; let s = q[i].s; for k in 0..<4 { w[Int(s.j[k])] += s.w[k] * g } }; R *= 3 } }
        let top = w.enumerated().filter { $0.element > 0 }.sorted { $0.element > $1.element }.prefix(4), t = max(top.reduce(0) { $0 + $1.element }, 1e-9); var o = Skin(w: .zero); for (k, e) in top.enumerated() { o.j[k] = Int32(e.offset); o.w[k] = e.element / t }; return o
    }
    private static func unpack(_ j: UInt32, _ w: UInt32) -> Skin { var s = Skin(); for k in 0..<4 { s.j[k] = Int32((j >> (8 * UInt32(k))) & 255); s.w[k] = Float((w >> (8 * UInt32(k))) & 255) / 255 }; return s }
    private static func pack(_ s: Skin) -> (UInt32, UInt32) {
        var j: UInt32 = 0, w: UInt32 = 0, left: Int32 = 255; for k in 0..<4 { let x = k == 3 ? left : min(Int32(s.w[k] * 255 + 0.5), left); left -= x; j |= UInt32(s.j[k]) << (8 * UInt32(k)); w |= UInt32(x) << (8 * UInt32(k)) }; return (j, w)
    }
    /// The scanned skin at a height and in a direction, seen from the middle of the neck: how far out it is, how it moves and which way it faces.
    /// How far the innermost wall of a surface is from a point, level in a direction, and where on which triangle. Hair, chin and collar hang further out than the neck.
    /// `outer`: the outermost one instead, for the body, which has a throat inside.
    private static func wall(_ tri: [(Int, Int, Int)], _ at: (Int) -> V, _ o: V, _ a: Float, from least: Float = 0.026, outer: Bool = false) -> (r: Float, t: Int, x: Float, z: Float)? {
        let d = V(sinf(a), 0, cosf(a)); var near: Float = outer ? 0 : 0.13, on: (Float, Int, Float, Float)?
        for (e, t) in tri.enumerated() { let p = at(t.0), q = at(t.1), r = at(t.2); if max(p.y, q.y, r.y) < o.y || min(p.y, q.y, r.y) > o.y { continue }; let u = q - p, v = r - p, h = simd_cross(d, v), det = simd_dot(u, h); if abs(det) < 1e-10 { continue }; let s = o - p, x = simd_dot(s, h) / det; if x < -0.001 || x > 1.001 { continue }
            let k = simd_cross(s, u), z = simd_dot(d, k) / det; if z < -0.001 || x + z > 1.001 { continue }; let l = simd_dot(v, k) / det; if l > least, outer ? l > near && l < 0.095 : l < near { near = l; on = (l, e, x, z) } }
        return on.map { (r: $0.0, t: $0.1, x: $0.2, z: $0.3) }
    }
    /// The scanned skin at a height and in a direction, seen from the middle of the neck: how far out it is, how it moves and which way it faces.
    private func surface(_ y: Float, _ a: Float, _ middle: Float) -> (r: Float, s: Skin, n: V)? {
        guard let on = Self.wall(throatSkin, { body[$0].p }, V(0, y, middle), a) else { return nil }; let (i, j, k) = throatSkin[on.t], x = on.x, z = on.z; var w: [Int32: Float] = [:]; for (b, g) in [(body[i], 1 - x - z), (body[j], x), (body[k], z)] { for e in 0..<4 where b.s.w[e] > 0 { w[b.s.j[e], default: 0] += b.s.w[e] * max(g, 0) } }
        let top = w.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.prefix(4), all = max(top.reduce(0) { $0 + $1.value }, 1e-9); var m = Skin(w: .zero); for (e, q) in top.enumerated() { m.j[e] = q.key; m.w[e] = q.value / all }
        return (on.r, m, simd_normalize(body[i].n * (1 - x - z) + body[j].n * x + body[k].n * z + V(0, 0, 1e-6)))
    }
    /// The middle of the neck from back to front at a height: along the neck bones, which all scans of a sex share, and halfway between throat and nape.
    private func nape(_ y: Float) -> Float { bone(y) + napeOff }
    private func bone(_ y: Float) -> Float { female ? -0.072 + (y - 1.454) * 0.235 : -0.012 + (y - 1.521) * 0.303 }
    private lazy var napeOff: Float = {
        let y0 = flesh.cut().x; var l: [Float] = []
        for k in -3...2 { let y = y0 + Float(k) * 0.006 + 0.0004, o = V(0, y, bone(y)), at = { (i: Int) -> V in self.body[i].p }
            guard let front = Self.wall(throatSkin, at, o, 0, from: 0.012), front.r < 0.095 else { continue }
            let back = Self.wall(throatSkin, at, o, .pi, from: 0.012)?.r ?? 0.2; l.append(back < 0.08 ? (front.r - back) / 2 : front.r - 0.056) }
        l.sort(); return l.isEmpty ? 0 : min(max(l[l.count / 2], -0.03), 0.03)
    }()
    /// A slanting cut through the scanned neck where it is thinnest: height in the middle, and how much it rises per metre forwards. Lower is the collar of the shirt, higher chin and skull.
    private lazy var neckCut: SIMD2<Float> = {
        let old = flesh.cut(), m = nape(old.x), dirs = (0..<24).map { Float($0) / 24 * 2 * Float.pi }, lowest = old.x - 0.030, n = 26, lip = dirs.map { flesh.lip($0) }
        let r = dirs.map { a in (0..<n).map { k -> Float in let y = lowest - 0.035 + Float(k) * 0.005; return surface(y + 0.0003, a, nape(y))?.r ?? 0 } }; var best = (Float.infinity, old)
        for b in stride(from: Float(-0.6), through: 0.61, by: 0.1) { for h in stride(from: Float(-0.045), through: 0.046, by: 0.005) { let A = old.x + h; var cost: Float = 0
                for (e, a) in dirs.enumerated() { let y = A + b * cosf(a) * 0.06, k = (y - lowest + 0.035) / 0.005, i = Int(floorf(k)); if i < 2 || i > n - 4 { cost += 0.2; continue }; cost += min(0.1, max(0, lip[e] + 0.006 - y) * 8); let v = r[e][i], low = r[e][i - 2], up = r[e][i + 2]; cost += v == 0 ? 0.095 : v; if low == 0 { cost += 0.05 }; if up == 0 { cost += 0.02 } else if v > 0 { cost += max(0, up - v - 0.006) * 0.5 + abs(v - (r[(e + 1) % 24][i] == 0 ? v : r[(e + 1) % 24][i])) * 0.5 } }
                if cost < best.0 { best = (cost, SIMD2(A - b * m, b)) } } }
        return best.1
    }()
    private lazy var throatSkin: [(Int, Int, Int)] = face.filter { min(body[$0.0].p.y, body[$0.1].p.y, body[$0.2].p.y) < neckY + 0.17 }
    /// Where the scanned neck and the body's own meet, in 64 directions: how far out the scan is there, how far the body has to move to reach it, and how the scan moves and turns.
    private func meeting(_ m: CityBodies.Mesh, _ cut: SIMD2<Float>) -> [(r: Float, by: Float, s: Skin, n: V)] {
        func height(_ a: Float, _ r: Float) -> Float { var y = cut.x; for _ in 0..<3 { y = cut.x + cut.y * (nape(y) + cosf(a) * r) }; return y }
        let tri = stride(from: 0, to: m.index.count, by: 3).map { (Int(m.index[$0]), Int(m.index[$0 + 1]), Int(m.index[$0 + 2])) }.filter { t in let p = m.p[t.0]; return abs(p.x) < 0.14 && abs(p.y - cut.x) < 0.16 && m.arm[t.0] < 0.5 }
        var out: [(r: Float, by: Float, s: Skin, n: V)?] = (0..<64).map { d in let a = Float(d) / 64 * 2 * .pi
            var r: Float = 0.06, hit: (r: Float, s: Skin, n: V)?; for _ in 0..<3 { let y = height(a, r); hit = surface(y + 0.0003, a, nape(y)); if let h = hit { r = h.r } else { break } }
            guard let h = hit, h.r < 0.095 else { return nil }; var o = h.r; for _ in 0..<3 { let y = height(a, o); guard let w = Self.wall(tri, { m.p[$0] }, V(0, y + 0.0003, nape(y)), a, outer: true) else { return nil }; o = w.r }; return (h.r, h.r - o, h.s, h.n) }
        // Where the scan sticks out far beyond its neighbours it is a collar or a strand of hair.
        let seen = out.map { $0?.r ?? 0 }; for d in 0..<64 where seen[d] > 0 { let l = (-9...9).map { seen[(d + $0 + 64) % 64] }.filter { $0 > 0 }.sorted(); if seen[d] > l[l.count / 3] + 0.014 { out[d] = nil } }
        let shift = out.map { $0?.by }; for d in 0..<64 { if let b = shift[d] { let l = (-7...7).compactMap { shift[(d + $0 + 64) % 64] }.sorted(); if abs(b - l[l.count / 2]) > 0.040 { out[d] = nil } } }
        let all = out; for d in 0..<64 where out[d] == nil { out[d] = (1...32).compactMap { all[(d + $0) % 64] ?? all[(d + 64 - $0) % 64] }.first }
        var l = out.map { $0 ?? (0.06, 0, Skin(j: SIMD4(Self.neck, 0, 0, 0)), V(0, 0, 1)) }; for _ in 0..<2 { let q = l; for d in 0..<64 where all[d] == nil { l[d].by = (q[(d + 63) % 64].by + 2 * q[d].by + q[(d + 1) % 64].by) / 4 } }; return l
    }
    /// Grown people have a real body under their clothes; children, whose bones are others, a modelled one.
    private lazy var real: Bool = !child && CityBodies.mesh(female: female, level: 0) != nil
    private lazy var girths: CityBodies.Girth? = real ? CityBodies.mesh(female: female, level: 0).map { CityBodies.Girth($0, height: H) { self.centre($0) } } : nil
    /// The body from the neck to the wrists and the ankles in one piece.
    private func bareBody(detail: Int, hem: Float, all: Bool = true, arms: Float? = nil, legs: Bool = true) {
        if real, let m = CityBodies.mesh(female: female, level: fine ? 0 : detail + 1) {
            let base = UInt32(out.verts.count); var gone = [Bool](repeating: false, count: m.p.count); let cut = neckCut, ring = all ? meeting(m, cut) : [], over: Float = [0.020, 0.026, 0.040, 0.050][fine ? 0 : detail + 1]; if all { out.cut = (cut.x * 1000).rounded() + (cut.y + 1) / 2 }
            for i in m.p.indices { let p = m.p[i], arm = m.arm[i] > 0.5, side = (p.x > 0) == (elbow[0].x > 0) ? 0 : 1; var q = p, turn = m.n[i], j = m.j[i], w = m.w[i]
                if all { if p.y > neckY - 0.12, abs(p.x) < 0.16 {
                        let z = p.z - nape(p.y), r = simd_length(SIMD2(p.x, z)), a = atan2f(p.x, z), up = p.y - cut.x - cut.y * p.z, f = (a / (2 * .pi) + 2) * 64, d = Int(f), e0 = ring[d % 64], e1 = ring[(d + 1) % 64], u = f - Float(d), on = up > 0 ? surface(p.y, a, nape(p.y)) : nil
                        if up > over { gone[i] = true }
                        let own = e0.r - e0.by; if z > 0, up > -0.05, r > own + 0.022, Self.unpack(j, w).on(Self.head) > 0.5 { gone[i] = true }      // its own chin
                        let k = Self.ss(-0.065, 0, up) * (1 - Self.ss(0.05, 0.10, r - e0.r)), moved = r + (e0.by * (1 - u) + e1.by * u) * k, want = on.map { min($0.r - 0.0014 * Self.ss(0, 0.005, up), e0.r * (1 - u) + e1.r * u + 0.003 + up * 0.5) } ?? (up > 0 ? min(moved, e0.r * (1 - u) + e1.r * u - 0.001) : moved), g = want / max(r, 1e-5); q = V(p.x * g, p.y, p.z - z + z * g)
                        if k > 0.01 { let s = on?.s ?? CityClothLayer.mix(e0.s, e1.s, u), n = on?.n ?? simd_normalize(e0.n * (1 - u) + e1.n * u); (j, w) = Self.pack(CityClothLayer.mix(Self.unpack(j, w), s, k)); turn = simd_normalize(turn * (1 - k * k) + n * k * k) } }
                    // What a wrap covers is left out, so that it cannot come through when the wrap swings.
                    if !arm, p.y > max(hem * H + 0.045, 0.440 * H) && p.y < 0.609 * H || female && p.y > 0.655 * H + 0.022 && p.y < 0.766 * H - 0.034 && abs(p.x) < 0.19 { gone[i] = true } }
                else { gone[i] = !(arm ? arms.map { alongArm(side, p).0 > $0 - 0.07 } ?? false : legs && p.y < hem * H + 0.02 && p.y > 0.082) }
                if all, !arm, p.y > hem * H, p.y < 0.5 * H { q -= m.n[i] * (0.016 * Self.ss(hem * H, hem * H + 0.05, p.y)) }      // thighs, whole, a little inside the wrap
                let n = turn; out.verts.append(Vertex(p: (q.x, q.y, q.z), n: (n.x, n.y, n.z), uv: (m.uv[i].x, m.uv[i].y), j: j, w: w, m: 9)) }
            for t in stride(from: 0, to: m.index.count, by: 3) { let a = Int(m.index[t]), b = Int(m.index[t + 1]), c = Int(m.index[t + 2]); if gone[a] && gone[b] && gone[c] || all && m.p[a].y > neckY && (gone[a] || gone[b] || gone[c]) { continue }; out.index += [UInt32(a) + base, UInt32(b) + base, UInt32(c) + base] }
            return
        }
        let m = flesh.mesh(fine ? 0.0075 : [0.014, 0.020, 0.028][detail]), base = UInt32(out.verts.count); var s = [Skin](repeating: Skin(), count: m.p.count); _ = bones
        s.withUnsafeMutableBufferPointer { b in nonisolated(unsafe) let b = b; nonisolated(unsafe) let me = self; DispatchQueue.concurrentPerform(iterations: (m.p.count + 255) / 256) { j in for i in (j * 256)..<min(m.p.count, j * 256 + 256) { b[i] = me.living(m.p[i]) } } }
        for i in m.p.indices { let p = m.p[i], n = m.n[i], (j, w) = Self.pack(s[i]); out.verts.append(Vertex(p: (p.x, p.y, p.z), n: (n.x, n.y, n.z), uv: (-1 - abs(p.x + p.z * 0.6), p.y + p.z * 0.4), j: j, w: w, m: 9)) }
        // What a wrap covers is left out, so that it cannot come through when the wrap swings.
        let gone = m.p.map { p -> Bool in abs(p.x) < 0.30 && p.y > hem * H + 0.045 && p.y < 0.600 * H || female && p.y > 0.655 * H + 0.022 && p.y < 0.766 * H - 0.034 && abs(p.x) < 0.19 && flesh.chest(p) > -0.004 && abs(flesh.chest(p)) < 0.006 }
        // With clothes on, only the arms below the sleeves and the legs below the hem are seen.
        if !all { for t in stride(from: 0, to: m.index.count, by: 3) {
            let p = (m.p[Int(m.index[t])] + m.p[Int(m.index[t + 1])] + m.p[Int(m.index[t + 2])]) / 3, side = (p.x > 0) == (elbow[0].x > 0) ? 0 : 1, arm = abs(p.x) > 0.20 && p.y > hem * H - 0.10
            if arm ? arms.map { alongArm(side, p).0 > $0 - 0.07 } ?? false : legs && p.y < hem * H + 0.02 { for q in 0..<3 { out.index.append(m.index[t + q] + base) } } }; return }
        for t in stride(from: 0, to: m.index.count, by: 3) where !(gone[Int(m.index[t])] && gone[Int(m.index[t + 1])] && gone[Int(m.index[t + 2])]) { for q in 0..<3 { out.index.append(m.index[t + q] + base) } }
    }
    /// A hide wound round the chest. It is drawn tight, so that it lies straight across every hollow, and tucked in at the side.
    private func chestWrap(detail: Int) {
        let cols = fine ? 180 : [64, 36, 20][detail], rows = fine ? 26 : [9, 5, 4][detail], k = H / 1.8, top = 0.766 * H, low = 0.655 * H; var g = Grid(cols: cols, rows: rows, p: [], s: [], uv: [], slot: [], closed: true, hole: [])
        for r in 0..<rows { let t = Float(r) / Float(rows - 1), y0 = top + (low - top) * t
            func edge(_ a: Float) -> Float { y0 + (0.5 - t) * 2 * (0.008 * cosf(a) - 0.014 * (1 - cosf(a)) / 2) * k + 0.003 * k * sinf(a * 4 + 1) * abs(t - 0.5) * 2 }
            var ring = (0..<cols).map { c -> SIMD2<Float> in let a = Float(c) / Float(cols) * 2 * .pi, y = edge(a), z = centre(y); if let r = girths?.at(y, a) { return SIMD2(sinf(a) * r, cosf(a) * r) }; var R: Float = 0.30; for _ in 0..<12 { let d = flesh.chest(V(sinf(a) * R, y, z + cosf(a) * R)); R -= d * 0.9; if abs(d) < 0.0004 { break } }; return SIMD2(sinf(a) * R, cosf(a) * R) }
            // Tight: as far out in every direction as the line between its neighbours on either side.
            for _ in 0..<(cols * 2) { let q = ring; var moved = false; for c in 0..<cols { let a = q[(c + cols - 1) % cols], b = q[(c + 1) % cols], m = (a + b) / 2; if simd_length(m) > simd_length(q[c]) + 1e-5 { ring[c] = q[c] * (simd_length(m) / simd_length(q[c])); moved = true } }; if !moved { break } }
            for c in 0..<cols { let a = Float(c) / Float(cols) * 2 * .pi, y = edge(a), l = simd_length(ring[c]), turn = fine ? 0.0035 * powf(abs(sinf((t * 3.0 + a / (2 * .pi)) * .pi)), 6) + 0.0016 * fold(sinf(a) * 5, y * 42 + a * 2, cosf(a) * 5) : 0, off = 0.0065 * k + turn, q = ring[c] * ((l + off) / l)
                let p = V(q.x, y, centre(y) + q.y); g.p.append(p); g.s.append(living(p, torso)); g.uv.append(SIMD2(a * 0.13, y)); g.slot.append(1) } }
        remember(g); add(hemmed(g))
    }

    /// `close`: one set for the camera close by instead of the three for the street.
    func make(_ w: CityWear, close: Bool = false) -> Cut {
        fine = close; under = CityClothLayer(); defer { fine = false; under = CityClothLayer() }
        var w = w; seated = w.seated; if seated { w.drape = false; for i in w.shells.indices { w.shells[i].hoop *= 0.2; w.shells[i].flare *= 0.45 } }
        out = Cut(); let near = body.filter { $0.part < 2 && !$0.arm && $0.p.y > hipY - 0.05 && $0.p.y < neckY + 0.06 }, thin = near.count > 900 ? stride(from: 0, to: near.count, by: near.count / 900 + 1).map { near[$0] } : near
        for d in 0..<(close ? 1 : 3) { let first = out.index.count
            if w.wrapOnly { bareBody(detail: d, hem: w.shells.first?.hem ?? 0.33); if female { chestWrap(detail: d) } } else if (w.bareArms || w.bareLegs) && !seated, let hem = w.shells.map(\.hem).min() { bareBody(detail: d, hem: hem, all: false, arms: w.bareArms ? w.sleeve?.length ?? 0 : nil, legs: w.bareLegs) }
            for (i, s) in w.shells.enumerated() { var s = s; if i + 1 < w.shells.count { let o = w.shells[i + 1]; s.waist = min(s.waist, o.waist) - 0.02; s.ease = min(s.ease, o.ease); s.folds = 0.1; s.neck = 0.002; s.inset = 0.012 * H / 1.8 }; shell(s, detail: d, near: w.wrapOnly ? torso ?? thin : thin, lowerOnly: w.wrapOnly) }
            if let s = w.sleeve { sleeves(s, detail: d) }
            if w.drape { drape(over: w.shells.last!, detail: d, near: thin) }
            if w.apron > 0 { apron(hem: w.apron, over: w.shells.last!, detail: d, near: thin) }
            if w.cloak > 0 { cloak(hem: w.cloak, detail: d, near: thin) }
            if w.collar { collar(detail: d, near: thin) }
            if w.hood { hood(over: w.shells.last, detail: d, near: thin) }
            hat(w.hat, detail: d); out.lods.append((first, out.index.count - first)) }
        if let s = w.shells.map(\.hem).min() {
            let L = w.sleeve?.length ?? 0, x = L < 0.5 ? shoulder[0] + (elbow[0] - shoulder[0]) * (L * 2) : elbow[0] + (wrist[0] - elbow[0]) * ((L - 0.5) * 2)
            out.cover.x = s < 0.15 ? 0.17 * H : s * H + 0.02
            out.cover.y = max(abs(shoulder[0].x) * 0.98, abs(x.x) - 0.02)
            if w.bareArms, !seated { out.cover.y = real ? 9 : abs(wrist[0].x) - 0.012 }; if w.bareLegs, !seated { out.cover.x = 0.095 }
            if w.wrapOnly { out.cover.x = real ? 0.0004 : 0.095; out.cover.y = real ? 9 : abs(wrist[0].x) - 0.012 }      // of the scan only the head is left, and a child's hands and feet
        }
        // Hair stays under hats and inside hoods.
        out.cover.z = w.hood || w.hat == .bonnet ? 0.01 : w.hat == .none || w.hat == .band ? 9 : eyeY + (w.hat == .furCap || w.hat == .cloche ? 0.02 : 0.055); out.cover.w = w.hood || w.hat == .bonnet ? headC.z - 0.02 : w.wrapOnly && real ? (female ? -780 : -880) + nape(neckCut.x) : -9; out.knee = kneeY; out.legs = legs
        let r = out; out = Cut(); return r
    }
}
