import Foundation
import simd

/// The natural water's edge beside a city or a battlefield. Its broad course is the real coast or river of the
/// world map around the place; coves, points, spits and narrows too small for the map are added on top, so no
/// stretch of it is ever straight. Everything that has to know where the water is asks this one line.
struct CityShore {
    /// 1 river, 2 sea.
    let kind: Int
    /// Unit vectors: out over the water, and along the bank.
    let outward: SIMD2<Float>, along: SIMD2<Float>
    /// Where the town's ground ends; the water's edge always lies beyond this in front of the town.
    let base: Float
    /// Height of the water. The town stands a little above it.
    let level: Float

    private static let fineHalf: Float = 64, fineStep: Float = 0.05, farHalf: Float = 440
    private var nearFine: [Float] = [], nearFar: [Float] = [], overFine: [Float] = [], overFar: [Float] = []
    private let seed: Float

    static func axes(side: Int) -> (outward: SIMD2<Float>, along: SIMD2<Float>) {
        switch ((side % 4) + 4) % 4 {
        case 0: return (SIMD2(0, 1), SIMD2(1, 0))
        case 1: return (SIMD2(1, 0), SIMD2(0, 1))
        case 2: return (SIMD2(0, -1), SIMD2(1, 0))
        default: return (SIMD2(-1, 0), SIMD2(0, 1))
        }
    }

    /// `course`: how far the real shore bends out (+) or in (−) for every unit along it, centred on the town.
    /// `calm` < 1 keeps the line closer to its base where something depends on it (a battlefield).
    init(kind: Int, side: Int, base: Float, radius R: Float, halfSpan: Float, width: Float, seed s64: UInt64, course: [Float] = [], calm: Float = 1, level: Float = -0.032) {
        self.kind = kind; self.base = base; self.level = level; (outward, along) = Self.axes(side: side); let sd = Float(s64 % 9973) * 0.713; seed = sd
        func n(_ u: Float, _ cell: Float, _ k: Float) -> Float { CityGround.noise(SIMD2(u / cell + sd, k * 7.3 + sd * 0.31)) * 2 - 1 }
        func soft(_ x: Float, over lo: Float, _ k: Float) -> Float { let t = (x - lo) / k; return t > 12 ? x : lo + k * log1pf(expf(t)) }      // never flattens into a straight edge
        let mid = Float(course.count - 1) / 2
        func map(_ u: Float) -> Float { guard course.count > 2 else { return 0 }; let x = min(max(u + mid, 0), Float(course.count - 1) - 0.001), i = Int(x); return course[i] + (course[i + 1] - course[i]) * (x - Float(i)) }
        func bank(_ u: Float) -> Float {
            let a = abs(u), t = min(1, max(0, (a - halfSpan * 0.75) / (halfSpan * 1.6 + 1))), g = t * t * (3 - 2 * t)
            var off = calm < 1 ? 0 : 0.52 as Float
            off += (0.52 * n(u, 1.9, 1) + 0.20 * n(u, 0.7, 2) + 0.07 * n(u, 0.25, 3)) * calm + g * (1.3 * n(u, 4, 10) + 4.4 * n(u, 9, 4) + 8.0 * n(u, 26, 5) + map(u + g * (7.0 * n(u, 13, 11) + 3.6 * n(u, 5.5, 12) + 1.5 * n(u, 2.3, 13))))      // the shifts along the shore break up long slanting reaches
            // Never into the town; past its ends that limit falls back unevenly, or it would show as a straight shore.
            let m = max(0, a - R * 1.3), ragged = min(1, m / 4) * (3.4 * (n(u, 7.5, 14) + 1) + 1.5 * (n(u, 3.1, 15) + 1) + 0.5 * (n(u, 1.2, 16) + 1))
            return base + soft(off, over: (calm < 1 ? -0.3 : 0.17) - m * (0.85 + 0.35 * n(u, 17, 17)) - ragged, 0.06 + 0.5 * g)
        }
        func opposite(_ u: Float) -> Float {
            let a = abs(u), t = min(1, max(0, (a - halfSpan) / (halfSpan * 2 + 1)))
            let lean = (bank(u + 2) - bank(u - 2)) / 4      // a river running aslant is as wide across its own course
            return sqrtf(1 + lean * lean) * max(width * 0.45, width * (0.95 + 0.30 * n(u, 2.7, 6) + 0.10 * n(u, 0.9, 7) + 0.03 * n(u, 0.3, 8) + t * 0.55 * n(u, 10, 9)))
        }
        let nf = Int(Self.fineHalf * 2 / Self.fineStep), ff = Int(Self.farHalf * 2)
        nearFine = (0...nf).map { bank(-Self.fineHalf + Float($0) * Self.fineStep) }; nearFar = (0...ff).map { bank(-Self.farHalf + Float($0)) }
        if kind == 1 {
            overFine = (0...nf).map { nearFine[$0] + opposite(-Self.fineHalf + Float($0) * Self.fineStep) }; overFar = (0...ff).map { nearFar[$0] + opposite(-Self.farHalf + Float($0)) }
        }
    }

    private func read(_ fine: [Float], _ far: [Float], _ u: Float) -> Float {
        if abs(u) < Self.fineHalf - 0.1 { let x = (u + Self.fineHalf) / Self.fineStep, i = Int(x); return fine[i] + (fine[i + 1] - fine[i]) * (x - Float(i)) }
        let x = min(max(u + Self.farHalf, 0), Self.farHalf * 2 - 0.001), i = Int(x); return far[i] + (far[i + 1] - far[i]) * (x - Float(i))
    }
    /// Distance from the town centre to the near bank, `u` units along the shore.
    func near(_ u: Float) -> Float { read(nearFine, nearFar, u) }
    /// Distance to a river's far bank.
    func over(_ u: Float) -> Float { kind == 1 ? read(overFine, overFar, u) : .greatestFiniteMagnitude }

    /// Signed distance to the water's edge: positive out on the water, negative on land.
    func distance(_ p: SIMD2<Float>) -> Float {
        let u = simd_dot(p, along), d = simd_dot(p, outward), e: Float = abs(u) < Self.fineHalf - 4 ? min(3, 0.12 + 0.6 * abs(d - near(u))) : 1.5
        let s = (near(u + e) - near(u - e)) / (2 * e), a = (d - near(u)) / sqrtf(1 + s * s); if kind != 1 || a < 0 { return a }
        let t = (over(u + e) - over(u - e)) / (2 * e); return min(a, (over(u) - d) / sqrtf(1 + t * t))
    }
    /// A point `out` units beyond the near bank (inland when negative), straight across from `u`.
    func point(_ u: Float, out: Float = 0) -> SIMD2<Float> { along * u + outward * (near(u) + out) }
    /// The way out over the water from the bank at `u`, averaged over a stretch of shore.
    func facing(_ u: Float, over e: Float = 0.35) -> SIMD2<Float> {
        let t = simd_normalize(along * (2 * e) + outward * (near(u + e) - near(u - e))), n = SIMD2(-t.y, t.x); return simd_dot(n, outward) < 0 ? -n : n
    }
    /// How far the bank takes to climb from the water to the height of the land, and how fast the bed falls away.
    func slopes(_ p: SIMD2<Float>) -> (bank: Float, bed: Float) {
        let u = simd_dot(p, along), d = simd_dot(p, outward), a = CityGround.noise(p * 0.55 + seed), b = CityGround.noise(p * 0.8 + seed + 19)
        var w = 0.14 + (kind == 2 ? 0.75 : 0.55) * a * a; if d < near(u) + 0.5, level < 0 { w = min(w, max(0.13, near(u) - base)) }
        return (w, 0.10 + 0.30 * b * b)
    }
}

// MARK: - Reading the shore off the world map

extension WeatherSimulation {
    /// The real coastline or river around a map cell, one step per texel of the world's 4096 × 2048 water map
    /// (about 10 km), as an offset from its position in front of the city. A river's bends are taken along its
    /// own course, so they pass the side of the town the river is on.
    func shoreCourse(forCellIndex idx: Int, kind: Int, side: Int) -> [Float] {
        let tw = TerrainData.texW, th = TerrainData.texH; guard waterMap.count == tw * th, idx >= 0, idx < N, kind > 0 else { return [] }
        let r0 = (Float(idx / W) + 0.5) * Float(th) / Float(H), c0 = (Float(idx % W) + 0.5) * Float(tw) / Float(W), squeeze = 1 / max(0.3, cosf((90 - r0 / Float(th) * 180) * .pi / 180)), half = 64
        func at(_ e: Float, _ s: Float) -> UInt8 { let r = min(max(Int(r0 + s), 0), th - 1), c = ((Int((c0 + e * squeeze).rounded(.down)) % tw) + tw) % tw; return waterMap[r * tw + c] }      // east, south of the city
        var line = [Float](repeating: 0, count: half * 2 + 1)
        if kind == 2 {
            let (o, a) = CityShore.axes(side: side); func sea(_ u: Float, _ d: Float) -> Bool { let p = a * u + o * d; return at(p.x, p.y) > 200 }
            guard let start = (0..<48).first(where: { sea(0, Float($0)) }) else { return [] }; line[half] = Float(start)
            for dir in [-1, 1] { var d = Float(start); for k in 1...half {
                let u = Float(k * dir); var n = 0; if sea(u, d) { while n < 3, sea(u, d - 1) { d -= 1; n += 1 } } else { while n < 3, !sea(u, d) { d += 1; n += 1 } }
                line[half + k * dir] = d } }
        } else {
            func river(_ p: SIMD2<Float>) -> Float { let v = at(p.x, p.y); return v > 200 ? 0 : Float(v) }
            var here = SIMD2<Float>.zero, best: Float = 0
            for y in -9...9 { for x in -9...9 { let p = SIMD2(Float(x), Float(y)), v = river(p) - simd_length(p) * 4; if river(p) > 40, v > best || best == 0 { best = v; here = p } } }
            if best == 0 { return [] }
            func trace(_ first: SIMD2<Float>) -> [SIMD2<Float>] {      // follow the painted channel a few texels at a time
                var p = here, h = first, out: [SIMD2<Float>] = []
                for _ in 0..<26 { var top: Float = 20, to: SIMD2<Float>?; for k in -8...8 { let a = Float(k) * 0.16, q = SIMD2(h.x * cosf(a) - h.y * sinf(a), h.x * sinf(a) + h.y * cosf(a)), v = river(p + q * 3) + river(p + q * 1.5) - abs(a) * 25; if v > top { top = v; to = q } }
                    guard let q = to else { break }; h = simd_normalize(h * 0.4 + q * 0.6); p += q * 3; out.append(p) }
                return out
            }
            var head = SIMD2<Float>(1, 0), strong: Float = -1; for k in 0..<24 { let a = Float(k) / 24 * 2 * .pi, q = SIMD2(cosf(a), sinf(a)), v = river(here + q * 2) + river(here + q * 4) + river(here + q * 6); if v > strong { strong = v; head = q } }
            let down = trace(head), up = trace(-(down.first.map { simd_normalize($0 - here) } ?? head)), path = up.reversed() + [here] + down; guard path.count > 6 else { return [] }
            let chord = simd_normalize(path[path.count - 1] - path[0]), n = SIMD2(-chord.y, chord.x); if !chord.x.isFinite { return [] }
            var pts = path.map { SIMD2(simd_dot($0 - here, chord), simd_dot($0 - here, n)) }.sorted { $0.x < $1.x }; pts = pts.filter { $0.x.isFinite }
            var j = 0; for k in -half...half { let u = Float(k); while j < pts.count - 2, pts[j + 1].x < u { j += 1 }; let p = pts[j], q = pts[j + 1], t = min(1, max(0, (u - p.x) / max(q.x - p.x, 0.01))); line[k + half] = p.y + (q.y - p.y) * t }
        }
        for _ in 0..<2 { let s = line; for i in 1..<(line.count - 1) { line[i] = (s[i - 1] + 2 * s[i] + s[i + 1]) / 4 } }
        let zero = line[half]; for i in line.indices { line[i] -= zero }
        for dir in [-1, 1] { for k in 1...half { let i = half + k * dir; line[i] = min(max(line[i], line[i - dir] - 1.3), line[i - dir] + 1.3) } }
        for _ in 0..<8 { let s = line; for i in 1..<(line.count - 1) { line[i] = (s[i - 1] + 2 * s[i] + s[i + 1]) / 4 } }      // round the corners
        let mid = line[half]; return line.map { $0 - mid }
    }
}
