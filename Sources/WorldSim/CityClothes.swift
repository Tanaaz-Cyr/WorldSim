import Foundation
import Metal
import simd

/// One set of period clothes: which pieces are worn, cut in fractions of the wearer's height so
/// that the same pattern fits a man, a woman or a child.
struct CityWear: Hashable {
    enum Hat: Int { case none, band, cap, furCap, straw, cone, turban, beret, tricorne, bonnet, topHat, bowler, flatCap, cloche, fedora }
    struct Shell: Hashable {
        var hem: Float, slot = 0, ease: Float = 0.014, flare: Float = 0.10, folds: Float = 1, trim = false, belt = false
        var open: Float = 0          // half angle of an open front, in radians, at the hem
        var openTop: Float = 0       // the same at the neck: lapels over a waistcoat
        var waist: Float = 1         // how far the waist is drawn in
        var hoop: Float = 0          // gowns held out by petticoats, in metres
        var tiers = 0, neck: Float = 0, band: Float = 0.045, inset: Float = 0      // inner layers lie closer to the body
    }
    struct Sleeve: Hashable { var length: Float, slot = 0, ease: Float = 0.012, bell: Float = 0.01, puff: Float = 0, trim = false }
    var shells: [Shell] = []
    var sleeve: Sleeve?
    var cloak: Float = 0             // hem of a cloak, 0 = none
    var drape = false                // toga, himation or palla over the left shoulder
    var apron: Float = 0
    var hood = false, collar = false
    var seated = false               // cut to fold over the knees of someone sitting down
    var wrapOnly = false             // lower wrap only; leaves the torso/arms uncovered (warm Stone Age)
    var hat = Hat.none
}

/// A finished garment, skinned to the same bones as its wearer.
final class CityGarment {
    let vertices: MTLBuffer, indices: MTLBuffer, lods: [(first: Int, count: Int)]
    /// What the clothes hide of the scan: hem height, reach of the sleeves from the body's middle, the height above which hair is covered, and how far back a hood hides the head.
    let cover: SIMD4<Float>, knee: Float, legs: SIMD4<Float>
    init?(_ t: CityTailor.Cut, device: MTLDevice) {
        guard !t.index.isEmpty, let v = device.makeBuffer(bytes: t.verts, length: t.verts.count * MemoryLayout<CityTailor.Vertex>.stride, options: .storageModeShared),
              let i = device.makeBuffer(bytes: t.index, length: t.index.count * 4, options: .storageModeShared) else { return nil }
        vertices = v; indices = i; lods = t.lods; cover = t.cover; knee = t.knee; legs = t.legs
    }
}

/// Measures a scan and cuts clothes to its body.
final class CityTailor {
    struct Vertex { var p: (Float, Float, Float), n: (Float, Float, Float), uv: (Float, Float), j: UInt32, w: UInt32, m: UInt32 }
    struct Cut { var verts: [Vertex] = [], index: [UInt32] = [], lods: [(first: Int, count: Int)] = [], cover = SIMD4<Float>.zero, knee: Float = 0, legs = SIMD4<Float>.zero }
    private typealias V = SIMD3<Float>
    private struct Skin { var j = SIMD4<Int32>(0, 0, 0, 0), w = SIMD4<Float>(1, 0, 0, 0) }
    private struct Body { var p: V; var s: Skin; var part: UInt32; var arm: Bool }
    // Bones of the scans' shared skeleton.
    private static let pelvis: Int32 = 0, spine2: Int32 = 3, neck: Int32 = 4, head: Int32 = 5, clav: [Int32] = [34, 53], upper: [Int32] = [35, 54], fore: [Int32] = [36, 55], hand: [Int32] = [37, 56], thigh: [Int32] = [72, 76], calf: [Int32] = [73, 77]

    private var body: [Body] = []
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
            body.append(Body(p: V(f(0), f(4), f(8)), s: s, part: m, arm: armW > 0.5))
        }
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
    private func reach(_ y: Float, _ a: Float) -> Float {
        let D = Float(Self.dirs), r = min(max(y / dy - 0.5, 0), Float(girth.count) - 1.01), r0 = Int(r), k = (a / (2 * .pi) + 2) * D, k0 = Int(k), f = k - Float(k0), g = r - Float(r0)
        func row(_ i: Int) -> Float { girth[i][k0 % Self.dirs] * (1 - f) + girth[i][(k0 + 1) % Self.dirs] * f }; return row(r0) * (1 - g) + row(r0 + 1) * g
    }
    private func centre(_ y: Float) -> Float { let r = min(max(y / dy - 0.5, 0), Float(mid.count) - 1.01), i = Int(r); return mid[i] + (mid[i + 1] - mid[i]) * (r - Float(i)) }
    private static func ss(_ a: Float, _ b: Float, _ x: Float) -> Float { let t = min(1, max(0, (x - a) / (b - a))); return t * t * (3 - 2 * t) }

    /// Cloth over the trunk moves with the body under it; a skirt is shared between both legs and the hips.
    private func skin(_ p: V, _ near: [Body], stiff: Float = 0) -> Skin {
        if seated, p.y < hipY {
            let k = Self.ss(hipY, hipY - 0.09 * H, p.y), low = Self.ss(kneeY + 0.05 * H, kneeY - 0.04 * H, p.y), s = Self.ss(-0.12, 0.12, p.x)
            if low > 0 { return Skin(j: SIMD4(Self.thigh[0], Self.thigh[1], Self.calf[0], Self.calf[1]), w: SIMD4((1 - low) * s, (1 - low) * (1 - s), low * s, low * (1 - s))) }
            return Skin(j: SIMD4(Self.pelvis, Self.thigh[0], Self.thigh[1], 0), w: SIMD4(1 - k, k * s, k * (1 - s), 0))
        }
        if p.y < hipY {
            let k = Self.ss(hipY, kneeY, p.y), s = Self.ss(-0.17, 0.17, p.x), back = Self.ss(0.06, -0.10, p.z - centre(p.y)), hips = 1 - k * (0.92 - 0.24 * back) * (1 - stiff * 0.72), low = Self.ss(kneeY, 0.06, p.y) * 0.62 * (1 - stiff)
            let l = (1 - hips) * s, r = (1 - hips) * (1 - s), side = s > 0.5 ? 0 : 1, big = max(l, r), c = big * low * abs(2 * s - 1)
            return Skin(j: SIMD4(Self.pelvis, Self.thigh[0], Self.thigh[1], Self.calf[side]), w: SIMD4(hips, l - (side == 0 ? c : 0), r - (side == 1 ? c : 0), c))
        }
        var best: [(Float, Int)] = []
        for (i, v) in near.enumerated() { let d = simd_distance_squared(v.p, p); if best.count < 5 || d < best.last!.0 { best.append((d, i)); best.sort { $0.0 < $1.0 }; if best.count > 5 { best.removeLast() } } }
        var sum: [Int32: Float] = [:]; for (d, i) in best { let g = 1 / (d + 0.0004); for k in 0..<4 where near[i].s.w[k] > 0 { sum[near[i].s.j[k], default: 0] += near[i].s.w[k] * g } }
        // Ease from the trunk into the skirt so that the waist does not crease.
        let all = max(sum.values.reduce(0, +), 1e-9), ease = Self.ss(hipY + 0.10 * H, hipY, p.y); for k in sum.keys { sum[k]! *= (1 - ease) / all }; sum[Self.pelvis, default: 0] += ease
        let top = sum.sorted { $0.value > $1.value }.prefix(4), t = max(top.map(\.value).reduce(0, +), 1e-9); var o = Skin(w: .zero); for (k, e) in top.enumerated() { o.j[k] = e.key; o.w[k] = e.value / t }; return o
    }

    private struct Grid { var cols: Int, rows: Int, p: [V], s: [Skin], uv: [SIMD2<Float>], slot: [UInt32], closed: Bool, hole: [Bool] }
    private var out = Cut(), seated = false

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
        let hem = c.hem * H, waistY = 0.605 * H, below = max(0, waistY - y); var R = reach(max(y, hipY), a) + c.ease
        if y < hipY { R = max(R * 0.985, min(reach(y, a), R + 0.02)) }
        R *= 1 - (1 - c.waist) * exp(-powf((y - waistY) / 0.085, 2))
        if c.belt { R -= 0.010 * exp(-powf((y - waistY) / 0.018, 2)) }
        if hem < waistY {
            let q = min(1, below / (waistY - hem)), flare = c.flare * (hipY - hem) / max(hipY, 0.1); R += flare * Self.ss(0, 1, q) * (0.9 + 0.1 * cosf(2 * a)) + c.hoop * H / 1.8 * powf(q, 0.72) * (1 - 0.14 * q * q)
            if detail < 2 { R += (sinf(a * 9 + 1.3 * sinf(a * 2)) * 0.6 + sinf(a * 15 + 2) * 0.4) * 0.012 * c.folds * min(1, below / 0.35) }
            if c.tiers > 0 { R += 0.013 * (1 - (q * Float(c.tiers)).truncatingRemainder(dividingBy: 1)) * (below > 0.02 ? 1 : 0) }
        }
        // The shoulders slope from the neck to the arms.
        let k = H / 1.8, down = max(0, neckY + 0.004 - y), f = powf(min(1, down / max(0.02, neckY - shoulder[0].y + 0.030 * k)), 0.72), side = (0.070 + 0.004 * f) * k + (abs(shoulder[0].x) + 0.018 * k - 0.070 * k) * f, front = 0.080 * k + 0.075 * k * f + (down > 0.13 * k ? 9 : 0)
        R -= c.inset; let sn = sinf(a) / side, cs = cosf(a) / front; return min(R, 1 / max(sqrtf(sn * sn + cs * cs), 1e-4) - c.inset * (0.35 + 0.65 * f) + (down > 0.15 * k ? 9 : 0))
    }

    /// Cloth around the trunk from the neck down to the hem.
    private func shell(_ c: CityWear.Shell, detail: Int, near: [Body], lowerOnly: Bool = false) {
        let cols = [40, 22, 12][detail], step: Float = [0.034, 0.07, 0.14][detail], hem = c.hem * H, top = lowerOnly ? min(neckY, 0.615 * H) : neckY - c.neck * H, waistY = 0.605 * H, open = c.open > 0 || c.openTop > 0
        var ys = ([[0, 0.010, 0.024, 0.040, 0.060, 0.084, 0.112], [0, 0.026, 0.060, 0.110], [0, 0.045, 0.110]][detail] as [Float]).map { top - $0 * H / 1.8 }; let from = ys.last!, n = max(2, Int((from - hem) / step)); for i in 1...n { ys.append(from + (hem - from) * Float(i) / Float(n)) }
        if c.trim, detail < 2 { ys.insert(hem + c.band, at: ys.count - 1); ys.sort(by: >) }
        let across = cols + 1, hipR = reach(hipY, .pi / 2); var g = Grid(cols: across, rows: ys.count, p: [], s: [], uv: [], slot: [], closed: false, hole: [])
        for y0 in ys {
            var gap: Float = 0; if open { gap = c.openTop + (c.open - c.openTop) * Self.ss(top, hem, y0); if c.openTop > 0 { gap *= 1 - 0.80 * exp(-powf((y0 - waistY - 0.05) / 0.10, 2)) }; gap = max(gap, 0.015) }
            for k in 0..<across {
                let a = open ? gap + (2 * .pi - 2 * gap) * Float(k) / Float(cols) : .pi + 2 * .pi * Float(k) / Float(cols); var y = y0; if hem < waistY { y += (sinf(a * 5 + 0.7) * 0.5 + sinf(a * 3)) * 0.006 * c.folds * Self.ss(waistY, hem, y0) * (hem > 0.38 * H ? 0.25 : 1) }
                let R = spread(c, y, a, detail: detail) + (open && (k == 0 || k == cols) ? 0.004 : 0), p = V(sinf(a) * R, y, centre(max(y, hipY)) + cosf(a) * R); g.p.append(p); g.s.append(skin(p, near, stiff: c.hoop > 0 ? 1 : 0)); g.uv.append(SIMD2(a * max(hipR, 0.1), y))
                let band = (c.trim && (y0 <= hem + c.band + 0.001 || y0 > top - min(0.032, c.band))) || (c.belt && abs(y0 - waistY) < max(0.017, step * 0.45)); g.slot.append(band ? 2 : UInt32(c.slot))
            }
        }
        add(g)
    }

    private func sleeves(_ c: CityWear.Sleeve, detail: Int) {
        let cols = [12, 8, 5][detail], n = [18, 9, 5][detail]
        for s in 0..<2 {
            let S = shoulder[s], E = elbow[s], W = wrist[s], d0 = simd_normalize(E - S), d1 = simd_normalize(W - E), start = S - d0 * 0.046 * (H / 1.8), rows = max(3, Int(Float(n) * c.length) + 2)
            var g = Grid(cols: cols, rows: rows, p: [], s: [], uv: [], slot: [], closed: true, hole: []); let side = simd_normalize(simd_cross(d0, V(0, 0, 1)))
            for r in 0..<rows {
                let t = (detail == 0 ? (r < 4 ? Float(r) * 0.0375 : 0.1125 + Float(r - 3) / Float(max(1, rows - 4)) * (c.length - 0.1125)) : powf(Float(r) / Float(rows - 1), 1.25) * c.length), q = t < 0.5 ? start + (E - start) * (t * 2) : E + (W - E) * ((t - 0.5) * 2), k = Self.ss(0.40, 0.60, t), d = simd_normalize(d0 * (1 - k) + d1 * k), u = simd_normalize(side - d * simd_dot(side, d)), v = simd_cross(d, u)
                let i = min(t * 8, 7.99), i0 = Int(i); var R = armR[s][i0] + (armR[s][i0 + 1] - armR[s][i0]) * (i - Float(i0)); R = min(R, (0.060 + 0.012 * Self.ss(0.1, 0.4, t)) * H / 1.8) + c.ease + c.bell * Self.ss(0.35, 1, t) + c.puff * sinf(min(1, t / 0.42) * .pi) ; R *= t < 0.15 ? 0.30 + 0.70 * sqrtf(max(0, 1 - powf(1 - t / 0.15, 2))) : 1
                let up = Self.ss(0.16, 0, t) * 0.70, el = Self.ss(0.44, 0.56, t), sk = Skin(j: SIMD4(Self.clav[s], Self.upper[s], Self.fore[s], 0), w: SIMD4(up, (1 - up) * (1 - el), (1 - up) * el, 0))
                for k in 0..<cols { let a = Float(k) / Float(cols) * 2 * .pi, fold = detail == 0 ? 0.004 * sinf(a * 3 + t * 19) + 0.003 * sinf(t * 46 + a) : 0, sag = c.bell * 1.6 * Self.ss(0.6, 1, t)
                    var p = q + (u * cosf(a) + v * sinf(a)) * (R + fold); p.y -= sag * 0.35; g.p.append(p); g.s.append(sk); g.uv.append(SIMD2(a * 0.06, t * 0.6)); g.slot.append(c.trim && t > c.length - 0.05 ? 2 : UInt32(c.slot)) }
            }
            add(g)
        }
    }

    /// Cloth hanging from the shoulders down the back.
    private func cloak(hem h: Float, detail: Int, near: [Body]) {
        let cols = [22, 12, 7][detail], step: Float = [0.045, 0.09, 0.18][detail], hem = h * H, top = neckY - 0.005, rows = max(4, Int((top - hem) / step) + 1), span: Float = 2.05; var g = Grid(cols: cols, rows: rows, p: [], s: [], uv: [], slot: [], closed: false, hole: [])
        let sh = abs(shoulder[0].x) + 0.050
        for r in 0..<rows { let y = top + (hem - top) * Float(r) / Float(rows - 1), down = top - y
            for k in 0..<cols { let u = Float(k) / Float(cols - 1) * 2 - 1, a = .pi + u * span
                // Over the shoulders the cloak spans the arms, then falls straight.
                let slope = Self.ss(0, 0.105 * H, down), over = V(sinf(a) * (0.075 + (sh - 0.075) * slope) , 0, cosf(a) * (0.085 + (0.115) * slope)), hang = 1 + 0.16 * Self.ss(0.1, 0.8, down), w = sinf(u * 13) * 0.012 * Self.ss(0.1, 0.5, down)
                let R = max(simd_length(SIMD2(over.x, over.z)) * hang + w, down < 0.16 ? reach(y, a) + 0.030 : 0), p = V(sinf(a) * R, y, centre(max(y, hipY)) + cosf(a) * R)
                let l = Self.ss(0.05, 0.9, down) * 0.62; g.p.append(p); g.s.append(Skin(j: SIMD4(Self.spine2, 2, Self.pelvis, Self.neck), w: SIMD4((1 - l) * 0.85, (1 - l) * 0.15, l, 0))); g.uv.append(SIMD2(u * 0.7, y)); g.slot.append(r == rows - 1 && detail < 2 ? 2 : 1) } }
        add(g)
    }

    /// A long cloth wound round the body, over the left shoulder and under the right arm.
    private func drape(over c: CityWear.Shell, detail: Int, near: [Body]) {
        let cols = [36, 20, 10][detail], rows = [22, 11, 6][detail]; var g = Grid(cols: cols, rows: rows, p: [], s: [], uv: [], slot: [], closed: true, hole: [])
        for r in 0..<rows { let f = Float(r) / Float(rows - 1)
            for k in 0..<cols { let a = Float(k) / Float(cols) * 2 * .pi, left = 0.5 + 0.5 * sinf(a), top = 0.60 * H + (neckY - 0.012 - 0.60 * H) * powf(left, 0.8), hem = (0.20 + 0.10 * left) * H, y = top + (hem - top) * f
                var R = max(reach(y, a), y < hipY ? reach(hipY, a) * 0.96 : 0) + 0.034 + 0.05 * Self.ss(0.55 * H, hem, y); R += sinf((y - a * 0.17) * 62) * 0.006 * (detail == 0 ? 1 : 0.4) + sinf(a * 8) * 0.008 * f; R = max(R, spread(c, y, a, detail: detail) + [0.016, 0.022, 0.032][detail]); if y > neckY - 0.06 { R = min(R, 0.155) }
                let p = V(sinf(a) * R, y, centre(max(y, hipY)) + cosf(a) * R); g.p.append(p); g.s.append(skin(p, near)); g.uv.append(SIMD2(a * 0.18, y)); g.slot.append(r == 0 || r == rows - 1 ? 2 : 1) } }
        add(g)
    }

    private func apron(hem h: Float, over c: CityWear.Shell, detail: Int, near: [Body]) {
        let cols = [11, 7, 4][detail], rows = [16, 8, 4][detail], top = 0.61 * H, hem = h * H; var g = Grid(cols: cols, rows: rows, p: [], s: [], uv: [], slot: [], closed: false, hole: [])
        for r in 0..<rows { let y = top + (hem - top) * Float(r) / Float(rows - 1); for k in 0..<cols { let u = Float(k) / Float(cols - 1) * 2 - 1, a = u * (0.85 - (c.hoop > 0 ? 0.20 : 0)), R = spread(c, y, a, detail: detail) + [0.012, 0.018, 0.028][detail], p = V(sinf(a) * R, y, centre(max(y, hipY)) + cosf(a) * R); g.p.append(p); g.s.append(skin(p, near, stiff: c.hoop > 0 ? 1 : 0)); g.uv.append(SIMD2(u * 0.25, y)); g.slot.append(3) } }
        add(g)
    }

    /// Hood, wimple or veil: a shell round the head, open at the face, and a cape on the shoulders.
    private func hood(over s: CityWear.Shell?, detail: Int, near: [Body]) {
        let cols = [24, 14, 8][detail], rows = [13, 8, 5][detail]; var g = Grid(cols: cols, rows: rows, p: [], s: [], uv: [], slot: [], closed: true, hole: [])
        let rx = headR.x + 0.020, rz = headR.y + 0.018, up = topY - headC.y + 0.016
        for r in 0..<rows { let f = Float(r) / Float(rows - 1), phi = 1.10 + (Float.pi - 1.10) * f
            for k in 0..<cols { let a = Float(k) / Float(cols) * 2 * .pi, y = sinf(phi) * cosf(a), x = sinf(phi) * sinf(a), down = max(0, -y)
                var p = headC + V(x * rx * (1 - 0.18 * down), y > 0 ? y * up : y * (headC.y - neckY + 0.015), cosf(phi) * rz); if f < 0.12 { p.z += 0.006 }; p += simd_normalize(V(x, y, 0) + 1e-5) * 0.004 * sinf(a * 7) * f
                let nk = Self.ss(eyeY - 0.06, neckY, p.y) * 0.8; g.p.append(p); g.s.append(Skin(j: SIMD4(Self.head, Self.neck, 0, 0), w: SIMD4(1 - nk, nk, 0, 0))); g.uv.append(SIMD2(a * 0.12, phi * 0.12)); g.slot.append(3) } }
        add(g)
        let n = [6, 4, 3][detail]; var c = Grid(cols: cols, rows: n, p: [], s: [], uv: [], slot: [], closed: true, hole: [])
        for r in 0..<n { let f = Float(r) / Float(n - 1); for k in 0..<cols { let a = Float(k) / Float(cols) * 2 * .pi, y = neckY + 0.045 - f * 0.115 * H, w = 0.066 + (abs(shoulder[0].x) - 0.035) * powf(f, 0.62), d = 0.075 + 0.070 * powf(f, 0.7)
            let e = max(simd_length(SIMD2(sinf(a) * w, cosf(a) * d)), s.map { y < neckY ? spread($0, y, a, detail: detail) + [0.014, 0.020, 0.030][detail] : 0 } ?? 0), p = V(sinf(a) * e, y + 0.012 * cosf(2 * a) * f, centre(min(y, neckY)) + cosf(a) * e); c.p.append(p); c.s.append(Skin(j: SIMD4(Self.neck, Self.spine2, 0, 0), w: SIMD4(0.5 * (1 - f), 1 - 0.5 * (1 - f), 0, 0))); c.uv.append(SIMD2(a * 0.12, y)); c.slot.append(3) } }
        add(c)
    }

    private func hat(_ h: CityWear.Hat, detail: Int) {
        let cols = [24, 14, 8][detail], brow = eyeY + 0.052 * (H < 1.6 ? 0.9 : 1), rise = topY - brow, rx = headR.x + 0.010, rz = headR.y + 0.010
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
        var g = Grid(cols: cols, rows: line.count, p: [], s: [], uv: [], slot: [], closed: true, hole: [])
        for q in line { for k in 0..<cols { let a = Float(k) / Float(cols) * 2 * .pi; var e = q.add, y = q.y
            if h == .tricorne, q.add > 0.05 { let c = 0.5 + 0.5 * cosf(3 * a); e *= 0.42 + 0.66 * c; y += 0.034 * (1 - c) }
            if h == .flatCap, q.y < 0.02 { e += 0.050 * powf(max(0, cosf(a)), 3); y -= 0.008 * max(0, cosf(a)) }
            if h == .furCap { e += 0.004 * sinf(a * 11 + q.y * 90) }
            if h == .turban { y += 0.012 * sinf(a + q.y * 40) }
            if h == .cloche { y -= 0.018 * max(0, -cosf(a)) }
            let tilt = -0.10 * cosf(a) * rz * -1, p = V(headC.x + sinf(a) * (rx * q.r + e), brow + y + tilt * 0.5, headC.z + cosf(a) * (rz * q.r + e)); g.p.append(p); g.s.append(Skin(j: SIMD4(Self.head, 0, 0, 0), w: SIMD4(1, 0, 0, 0))); g.uv.append(SIMD2(a * 0.10, y)); g.slot.append(q.slot) } }
        add(g)
    }

    /// A linen cap or bonnet: gathered round the back of the head, with a frill framing the face.
    private func bonnet(detail: Int) {
        let cols = [30, 16, 9][detail], line: [(phi: Float, out: Float, slot: UInt32)] = [(0.98, 0.030, 2), (1.12, 0.014, 2), (1.20, 0.004, 3), (1.45, 0.010, 3), (1.80, 0.016, 3), (2.20, 0.016, 3), (2.60, 0.010, 3), (.pi, 0.006, 3)]
        var g = Grid(cols: cols, rows: line.count, p: [], s: [], uv: [], slot: [], closed: true, hole: []); let rx = headR.x + 0.010, rz = headR.y + 0.012, up = topY - headC.y + 0.008, jaw = (headC.y - neckY) * 0.62
        for (r, q) in line.enumerated() { for k in 0..<cols { let a = Float(k) / Float(cols) * 2 * .pi, x = sinf(q.phi) * sinf(a), y = sinf(q.phi) * cosf(a), chin = Self.ss(-0.75, -1, y / max(sinf(q.phi), 0.01)), e = q.out + (r < 2 ? 0.006 * sinf(a * 14) : 0.003 * sinf(a * 14) * Float(max(0, 5 - r)) / 3)
            var p = headC + V(x * (rx + e), y > 0 ? y * (up + e) : y * (jaw + e * 0.5), cosf(q.phi) * (rz + e)); p.z -= 0.050 * chin * (cosf(q.phi) > -0.2 ? 1 : 0); g.p.append(p); g.s.append(Skin(j: SIMD4(Self.head, 0, 0, 0), w: SIMD4(1, 0, 0, 0))); g.uv.append(SIMD2(a * 0.10, q.phi * 0.11)); g.slot.append(q.slot) } }
        add(g)
    }

    private func collar(detail: Int, near: [Body]) {
        let cols = [20, 12, 7][detail]; var g = Grid(cols: cols, rows: 3, p: [], s: [], uv: [], slot: [], closed: true, hole: [])
        for r in 0..<3 { for k in 0..<cols { let a = Float(k) / Float(cols) * 2 * .pi, z = H / 1.8, y = neckY - 0.014 * z + Float(r) * 0.015 * z, p = V(sinf(a) * (0.072 - 0.003 * Float(r)) * z, y - 0.012 * z * cosf(a), centre(neckY) + cosf(a) * (0.084 - 0.004 * Float(r)) * z); g.p.append(p); g.s.append(Skin(j: SIMD4(Self.neck, Self.spine2, 0, 0), w: SIMD4(0.5, 0.5, 0, 0))); g.uv.append(SIMD2(a * 0.07, y)); g.slot.append(2) } }
        add(g)
    }

    /// Bare chest/back surface for warm Stone Age topless clothing. It replaces
    /// the scan's modern shirt with a smooth skin-shaded torso, sculpting visible
    /// breasts (and pectorals) and small darker areolae/nipples.
    private func bareTorso(detail: Int, near: [Body]) {
        let cols = [48, 24, 12][detail], step: Float = [0.020, 0.044, 0.085][detail]
        let k = H / 1.8
        let top = neckY - 0.004 * H, bottom = 0.565 * H
        let rows = max(3, Int(max(0.05, top - bottom) / step) + 1)
        let bx = 0.074 * k, by = 0.700 * H, sigma = 0.056 * k
        let amp: Float = female ? 0.062 * k : 0.018 * k
        let front = max(0, cosf(0))
        _ = front
        var g = Grid(cols: cols, rows: rows, p: [], s: [], uv: [], slot: [], closed: true, hole: [])
        for r in 0..<rows {
            let y0 = top + (bottom - top) * Float(r) / Float(rows - 1)
            for kk in 0..<cols {
                let a = 2 * .pi * Float(kk) / Float(cols)
                let R = reach(y0, a) + 0.0022
                var p = V(sinf(a) * R, y0, centre(y0) + cosf(a) * R)
                if cosf(a) > -0.08 {
                    let dxL = p.x + bx, dxR = p.x - bx, dy = y0 - by
                    let gL = expf(-(dxL * dxL + dy * dy) / (2 * sigma * sigma))
                    let gR = expf(-(dxR * dxR + dy * dy) / (2 * sigma * sigma))
                    let bump = amp * (gL + gR) * max(0, cosf(a))
                    p.x += sinf(a) * bump
                    p.z += cosf(a) * bump
                    p.y -= 0.14 * bump
                }
                g.p.append(p); g.s.append(skin(p, near)); g.uv.append(SIMD2(a * max(reach(y0, .pi / 2), 0.1), y0)); g.slot.append(0)
            }
        }
        add(g)

        func surfZ(_ x: Float, _ y: Float) -> Float {
            let R = reach(y, 0) + 0.0022
            let base = centre(y) + sqrtf(max(0, R * R - x * x))
            let gL = expf(-(powf(x + bx, 2) + powf(y - by, 2)) / (2 * sigma * sigma))
            let gR = expf(-(powf(x - bx, 2) + powf(y - by, 2)) / (2 * sigma * sigma))
            return base + amp * (gL + gR)
        }
        // Areolae with a raised nipple tip, in darker skin material (slot 2).
        let segs = detail == 0 ? 14 : (detail == 1 ? 9 : 6)
        let ar: Float = (female ? 0.017 : 0.011) * k
        for side in [-1 as Float, 1 as Float] {
            let cx = side * bx, cy = by - 0.004 * H
            var a = Grid(cols: segs, rows: 3, p: [], s: [], uv: [], slot: [], closed: true, hole: [])
            let fracs: [Float] = [0.0, 0.46, 1.0]
            let lifts: [Float] = [0.0045 * k, 0.0032 * k, 0.0008 * k]
            for r in 0..<3 {
                for kk in 0..<segs {
                    let ang = 2 * .pi * Float(kk) / Float(segs)
                    let x = cx + cosf(ang) * ar * fracs[r]
                    let y = cy + sinf(ang) * ar * fracs[r]
                    let p = V(x, y, surfZ(x, y) + lifts[r])
                    a.p.append(p); a.s.append(skin(p, near)); a.uv.append(SIMD2(x, y)); a.slot.append(2)
                }
            }
            add(a)
        }
    }

    func make(_ w: CityWear) -> Cut {
        var w = w; seated = w.seated; if seated { w.drape = false; for i in w.shells.indices { w.shells[i].hoop *= 0.2; w.shells[i].flare *= 0.45 } }
        out = Cut(); let near = body.filter { $0.part < 2 && !$0.arm && $0.p.y > hipY - 0.05 && $0.p.y < neckY + 0.06 }, thin = near.count > 900 ? stride(from: 0, to: near.count, by: near.count / 900 + 1).map { near[$0] } : near
        for d in 0..<3 { let first = out.index.count
            if w.wrapOnly { bareTorso(detail: d, near: thin) }
            for (i, s) in w.shells.enumerated() { var s = s; if i + 1 < w.shells.count { let o = w.shells[i + 1]; s.waist = min(s.waist, o.waist) - 0.02; s.ease = min(s.ease, o.ease); s.folds = 0.1; s.neck = 0.002; s.inset = 0.012 * H / 1.8 }; shell(s, detail: d, near: thin, lowerOnly: w.wrapOnly) }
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
            if w.wrapOnly { out.cover.y = max(out.cover.y, reach(hipY, .pi / 2) + 0.055) }
        }
        // Hair stays under hats and inside hoods.
        out.cover.z = w.hood || w.hat == .bonnet ? 0.01 : w.hat == .none || w.hat == .band ? 9 : eyeY + (w.hat == .furCap || w.hat == .cloche ? 0.02 : 0.055); out.cover.w = w.hood || w.hat == .bonnet ? headC.z - 0.02 : -9; out.knee = kneeY; out.legs = legs
        let r = out; out = Cut(); return r
    }
}
