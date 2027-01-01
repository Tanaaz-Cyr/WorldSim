import Foundation
import simd

/// The outline of one field and the lie of its furrows, in metres in the field's own frame.
///
/// Before machines a field took the shape of the land it was cleared from: uneven sides, blunt corners and
/// furrows that bend with the plough team. Fields laid out for tractors are straight, except where
/// smallholders still work the old plots, as in the warm countries.
///
/// A field is described in furrow space: rows run along z at constant x, between `low(x)` and `high(x)`,
/// and `bent` then curves them over the ground. The whole field stays inside the farm's plot.
struct CityFieldShape {
    /// 0 is a true rectangle, 1 as uneven as fields get.
    let uneven: Float
    /// Half-sizes of the plot, and the first and last place along x that the field reaches.
    let W: Float, D: Float, left: Float, right: Float
    /// `span` is the part of x with furrows long enough to work from end to end; the narrow tips are left out.
    /// A straight-sided piece in the middle, for teams that go round and round: centre and half-sizes.
    private(set) var span: (Float, Float) = (0, 0)
    private(set) var heart: (c: SIMD2<Float>, h: SIMD2<Float>)
    /// The boundary in furrow space.
    let outline: [SIMD2<Float>]
    private var lows: [Float] = [], highs: [Float] = []
    private let bow: Float, phase: Float, wave: Float

    static func unevenness(era: Int, seasons: Float, roll: Float) -> Float {
        if era <= 8 { return 0.75 + 0.25 * roll }
        if seasons < 0.55 { return era == 9 ? 0.8 : 0.55 + 0.3 * roll }        // smallholdings keep their old bounds
        if era == 9 { return 0.45 + 0.35 * roll }
        return roll < 0.65 ? 0 : 0.35
    }

    init(_ f: CityFarm, era: Int, seasons: Float) {
        var r = SplitMix64(seed: UInt64(f.x.bitPattern) << 32 ^ UInt64(f.z.bitPattern) ^ 0x4F55_544C_494E); func rnd(_ a: Float, _ b: Float) -> Float { a + (b - a) * r.nextFloat() }
        let W = f.halfW / cityMetre, D = f.halfD / cityMetre, k = Self.unevenness(era: era, seasons: seasons, roll: r.nextFloat()); self.W = W; self.D = D; uneven = k
        guard k > 0 else {
            left = -W; right = W; bow = 0; phase = 0; wave = 1; heart = (.zero, SIMD2(W, D)); span = (-W, W); outline = [SIMD2(-W, -D), SIMD2(W, -D), SIMD2(W, D), SIMD2(-W, D)]; split(); return
        }
        bow = k * rnd(1.2, 3.4) * (r.nextFloat() < 0.5 ? 1 : -1); phase = rnd(0, 6.28); wave = rnd(1.5, 2.9) / D
        let w = W - abs(bow) * 1.05
        // Four corners, each drawn in by its own amount, one of them often a good deal more; then a bend or two in every side.
        let cut = Int(rnd(0, 5.99)); var c: [SIMD2<Float>] = []
        for (i, s) in [SIMD2<Float>(-1, -1), SIMD2(1, -1), SIMD2(1, 1), SIMD2(-1, 1)].enumerated() {
            let deep: Float = i == cut ? 1.6 : 1, along = rnd(0, 0.31) * k * deep, across = rnd(0, 0.29) * k * deep; c.append(SIMD2(s.x * w * (1 - along), s.y * D * (1 - across)))
        }
        var p: [SIMD2<Float>] = []
        for i in 0..<4 { let a = c[i], b = c[(i + 1) % 4], d = b - a, L = simd_length(d), out = SIMD2(d.y, -d.x) / max(L, 0.01); p.append(a)
            let n = L > 34 ? 2 : 1; for j in 0..<n { let t = (Float(j) + rnd(0.35, 0.65)) / Float(n); p.append(a + d * t + out * L * rnd(-0.055, 0.10) * k) } }
        // Ploughs cannot turn in a sharp corner, so corners wear round.
        for _ in 0..<3 { var q: [SIMD2<Float>] = []; for i in p.indices { let a = p[i], b = p[(i + 1) % p.count]; q.append(a * 0.78 + b * 0.22); q.append(a * 0.22 + b * 0.78) }; p = q }
        p = p.map { SIMD2(min(w, max(-w, $0.x)), min(D, max(-D, $0.y))) }; outline = p
        let l = p.map(\.x).min()!, e = p.map(\.x).max()!; left = l; right = e
        // Where each furrow begins and ends.
        let n = max(8, Int((e - l) / 0.5)); for i in 0...n {
            let x = l + (e - l) * min(0.9995, max(0.0005, Float(i) / Float(n))); var lo: Float = 1e9, hi: Float = -1e9
            for j in p.indices { let a = p[j], b = p[(j + 1) % p.count]; if (a.x > x) == (b.x > x) { continue }; let z = a.y + (b.y - a.y) * (x - a.x) / (b.x - a.x); lo = min(lo, z); hi = max(hi, z) }
            if lo > hi { lo = lows.last ?? 0; hi = highs.last ?? 0 }; lows.append(lo); highs.append(hi)
        }
        let most = zip(lows, highs).map { $1 - $0 }.max()!, long = zip(lows, highs).enumerated().filter { $0.element.1 - $0.element.0 > most * 0.6 }.map(\.offset); span = (l + (e - l) * Float(long.first!) / Float(n), l + (e - l) * Float(long.last!) / Float(n))
        heart = (.zero, .zero); var best: Float = 0
        for i in 0..<16 { for j in (i + 1)...16 { let a = l + (e - l) * Float(i) / 16, b = l + (e - l) * Float(j) / 16; var lo: Float = -1e9, hi: Float = 1e9
            for s in 0...12 { let x = a + (b - a) * Float(s) / 12; lo = max(lo, low(x)); hi = min(hi, high(x)) }
            if hi > lo, (b - a) * (hi - lo) > best { best = (b - a) * (hi - lo); heart = (SIMD2(a + b, lo + hi) * 0.5, SIMD2(b - a, hi - lo) * 0.5) } } }
        split()
    }

    private func read(_ t: [Float], _ x: Float) -> Float { let q = min(1, max(0, (x - left) / max(right - left, 0.01))) * Float(t.count - 1), i = min(t.count - 2, Int(q)); return t[i] + (t[i + 1] - t[i]) * (q - Float(i)) }
    func low(_ x: Float) -> Float { lows.isEmpty ? -D : read(lows, x) }
    func high(_ x: Float) -> Float { highs.isEmpty ? D : read(highs, x) }

    /// From furrow space to the plot.
    func bent(_ x: Float, _ z: Float) -> SIMD2<Float> { bow == 0 ? SIMD2(x, z) : SIMD2(x + bow * sinf(z * wave + phase), z) }
    /// How far a furrow is turned from the straight at z.
    func turn(_ z: Float) -> Float { bow == 0 ? 0 : atanf(bow * wave * cosf(z * wave + phase)) }
    /// Whether a place in furrow space lies inside, at least `e` from the edge.
    func holds(_ x: Float, _ z: Float, _ e: Float) -> Bool {
        if x < left + e || x > right - e || z < low(x) + e || z > high(x) - e { return false }
        return uneven == 0 || (z > max(low(x - e), low(x + e)) && z < min(high(x - e), high(x + e)))
    }
    /// The middle of the side by which people come in, `out` metres outside it.
    func gate(_ out: Float) -> SIMD2<Float> { let x = uneven == 0 ? 0 : (left + right) / 2, z = high(x) + out; return bent(x, z) }

    /// The boundary as four sides between its four corners, each running left to right or low to high.
    private(set) var sides: [[SIMD2<Float>]] = []
    private mutating func split() {
        let n = outline.count, k = [SIMD2<Float>(-1, -1), SIMD2(1, -1), SIMD2(1, 1), SIMD2(-1, 1)].map { s in outline.indices.max { simd_dot(outline[$0] / SIMD2(W, D), s) < simd_dot(outline[$1] / SIMD2(W, D), s) }! }
        sides = (0..<4).map { i in let m = (k[(i + 1) % 4] - k[i] + n) % n, p = (0...m).map { outline[(k[i] + $0) % n] }; return i >= 2 ? p.reversed() : p }
    }
    private func along(_ p: [SIMD2<Float>], _ t: Float) -> SIMD2<Float> {
        var L: Float = 0; for i in 1..<p.count { L += simd_distance(p[i - 1], p[i]) }; var d = min(1, max(0, t)) * L
        for i in 1..<p.count { let s = simd_distance(p[i - 1], p[i]); if d <= s || i == p.count - 1 { return p[i - 1] + (p[i] - p[i - 1]) * min(1, d / max(s, 1e-4)) }; d -= s }; return p[0]
    }
    /// A place on the ground by its share of the way across (s) and along (t) the field, following all four sides.
    func share(_ s: Float, _ t: Float) -> SIMD2<Float> {
        let a = along(sides[0], s), b = along(sides[2], s), c = along(sides[3], t), d = along(sides[1], t), p = sides[0][0], q = sides[0].last!, u = sides[2][0], v = sides[2].last!
        let m = a * (1 - t) + b * t + c * (1 - s) + d * s - (p * (1 - s) + q * s) * (1 - t) - (u * (1 - s) + v * s) * t; return bent(m.x, m.y)
    }

    /// The boundary on the ground, `out` metres outside the field, starting and ending at the gate.
    func rim(_ out: Float, gap: Float) -> [SIMD2<Float>] {
        var p: [SIMD2<Float>] = []; let n = outline.count
        for i in 0..<n { let a = outline[(i + n - 1) % n], b = outline[i], c = outline[(i + 1) % n]; func o(_ u: SIMD2<Float>, _ v: SIMD2<Float>) -> SIMD2<Float> { let d = v - u; return SIMD2(d.y, -d.x) / max(simd_length(d), 1e-4) }
            let m = o(a, b) + o(b, c), s = simd_length(m), q = b + (s > 1e-3 ? m / s * out / max(0.6, s * 0.5) : .zero); p.append(bent(q.x, q.y)) }
        // Even steps round the field, leaving out the gateway.
        var fine: [SIMD2<Float>] = []; for i in 0..<n { let a = p[i], b = p[(i + 1) % n], s = max(1, Int(simd_distance(a, b) / 0.4)); for j in 0..<s { fine.append(a + (b - a) * Float(j) / Float(s)) } }
        let g = gate(out), at = fine.indices.min { simd_distance_squared(fine[$0], g) < simd_distance_squared(fine[$1], g) } ?? 0
        return (0..<fine.count).map { fine[(at + $0) % fine.count] }.filter { simd_distance($0, g) > gap }
    }
}
