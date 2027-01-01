import Foundation
import Metal
import simd

/// Things the townspeople hold, carry, wear and work with, and the parts their animals are made of.
/// Hand tools have their grip at the origin and their working end up the Y axis; loads sit on the origin.
enum CityTool: Int, CaseIterable {
    // Hand tools.
    case hoeStone, hoe, spade, scythe, rake, broom, sickleFlint, sickle, axeStone, axe, pick, hammerStone, hammer, mallet, tongs, workpiece, scraper, plane, handstone, washing, paddle, spear, crook, lantern, rod, rope, stylus, clayTablet, book, clipboard, screen, trowel, brush, arrow, bow, bowString
    // Loads.
    case basket, grainBasket, fishBasket, sack, jar, jarHead, basketHead, crate, parcel, firewood, sheaf, breadTray, hides, pot, wetPot, bucket, seedbag, weaving, leather, cloth, planks, game, bricks, books, flintCore
    // Pushed along.
    case barrow, handTruck, plough, stroller
    // For feasts and games.
    case drum, pipe, lute, ball, swing, prayerMat, garland
    // Worn.
    case hardHat, headLamp
    // Standing about at a feast.
    case bonfire, maypole, feastTable, stage
    // Machines.
    case tractor
    // Animals: body, neck with head, front leg, hind leg.
    case cattleBody, cattleNeck, cattleFore, cattleHind, sheepBody, sheepNeck, sheepLeg, goatBody, goatNeck, goatLeg, pigBody, pigNeck, pigLeg, camelBody, camelNeck, camelLeg, deerBody, deerNeck, stagNeck, deerLeg, dogBody, dogNeck, dogLeg, henBody, henNeck, henLeg

    private typealias V = SIMD3<Float>
    private static let wood = rgb(0.21, 0.135, 0.075), pale = rgb(0.33, 0.235, 0.14), dark = rgb(0.10, 0.065, 0.04), iron = rgb(0.16, 0.16, 0.17), steel = rgb(0.48, 0.49, 0.51), flint = rgb(0.17, 0.165, 0.16), clay = rgb(0.36, 0.175, 0.095), own = CityPropBuilder.own
    static let straw = rgb(0.46, 0.35, 0.14)

    private static var cache: [(MTLBuffer, Int)] = []
    static func meshes(_ d: MTLDevice) -> [(MTLBuffer, Int)] {
        if cache.isEmpty { cache = allCases.map { let v = $0.build(); return (d.makeBuffer(bytes: v, length: max(64, v.count * 64))!, v.count) } }; return cache
    }
    /// Too small to matter in distant shadows.
    var small: Bool { rawValue < CityTool.bonfire.rawValue || rawValue >= CityTool.henBody.rawValue }

    private func build() -> [CityVertex] {
        var a = CityArchitect(); a.rng = SplitMix64(seed: UInt64(rawValue) &* 77 &+ 5); a.f.place(x: 0, y: 0, z: 0, yaw: 0); make(&a); CityPropBuilder.finish(&a.f)
        for i in a.f.out.indices { a.f.out[i].pos *= SIMD4(40, 40, 40, 1) }; return a.f.out
    }

    /// Smooth body through elliptical sections: centre, half width, half height, and the direction it runs in.
    private static func flesh(_ f: inout CityForge, _ s: [(V, Float, Float)], _ n: Int = 12, _ mat: Int = Mat.linen, fine: Int = 1, shape: ((V) -> V)? = nil, _ col: @escaping (Int, Int) -> SIMD3<Float>) {
        if fine > 1 {      // round off the stretches between the sections
            var t: [(V, Float, Float)] = []; func cr(_ a: Float, _ b: Float, _ c: Float, _ d: Float, _ u: Float) -> Float { 0.5 * (2 * b + (c - a) * u + (2 * a - 5 * b + 4 * c - d) * u * u + (3 * b - a - 3 * c + d) * u * u * u) }
            for i in 0..<(s.count - 1) { let a = s[max(0, i - 1)], b = s[i], c = s[i + 1], d = s[min(s.count - 1, i + 2)]; for k in 0..<fine { let u = Float(k) / Float(fine); t.append((V(cr(a.0.x, b.0.x, c.0.x, d.0.x, u), cr(a.0.y, b.0.y, c.0.y, d.0.y, u), cr(a.0.z, b.0.z, c.0.z, d.0.z, u)), max(0.001, cr(a.1, b.1, c.1, d.1, u)), max(0.001, cr(a.2, b.2, c.2, d.2, u)))) } }
            t.append(s[s.count - 1]); flesh(&f, t, n, mat, shape: shape) { i, j in col(min(s.count - 1, i / fine), j) }; return
        }
        let rings = s.indices.map { i -> [V] in
            let t = simd_normalize(s[min(i + 1, s.count - 1)].0 - s[max(i - 1, 0)].0), u = simd_normalize(simd_cross(t, V(1, 0, 0)))      // points up when the body runs forward
            return (0..<n).map { let a = Float($0) / Float(n) * 2 * .pi; let p = s[i].0 + V(cosf(a) * s[i].1, 0, 0) + u * sinf(a) * s[i].2; return shape?(p) ?? p } }
        f.loft(rings, { (mat, col($0, $1)) })
    }

    private func make(_ a: inout CityArchitect) {
        typealias T = CityTool
        func haft(_ y0: Float, _ y1: Float, _ r: Float = 0.016, _ c: SIMD3<Float> = T.wood) { a.f.cylinder(0, 0, y0, y1, r, r * 0.92, 7, Mat.timber, c) }
        func plate(_ p: [V], _ t: Float, _ mat: Int, _ c: SIMD3<Float>) {      // a flat shape with some thickness along x
            let o = V(t / 2, 0, 0), m = p.reduce(V.zero, +) / Float(p.count); for i in p.indices { let q = p[(i + 1) % p.count]; a.f.tri(m + o, p[i] + o, q + o, mat, c, hint: V(1, 0, 0)); a.f.tri(m - o, p[i] - o, q - o, mat, c, hint: V(-1, 0, 0)); a.f.quad(p[i] - o, q - o, q + o, p[i] + o, mat, c, hint: (p[i] + q) / 2 - m) }
        }
        func jarShape(_ y: Float, _ k: Float, _ c: SIMD3<Float>, _ mat: Int = Mat.clay) {
            let s: [(Float, Float)] = [(0, 0.07), (0.05, 0.12), (0.14, 0.165), (0.23, 0.165), (0.30, 0.115), (0.335, 0.062), (0.37, 0.060), (0.39, 0.078)]; for i in 0..<(s.count - 1) { a.f.cylinder(0, 0, y + s[i].0 * k, y + s[i + 1].0 * k, s[i].1 * k, s[i + 1].1 * k, 14, mat, c * (i == 3 ? 0.62 : 1), closed: false) }
            a.f.cylinder(0, 0, y + 0.33 * k, y + 0.335 * k, 0.058 * k, 0.058 * k, 10, Mat.paint, rgb(0.012, 0.010, 0.009)); a.f.dome(0, y + 0.004, 0, V(0.07 * k, 0.004, 0.07 * k), 0, .pi, 10, 2, mat, c)
        }
        /// A woven basket from y up, heaped with something.
        func woven(_ y: Float, _ R: Float, _ H: Float, _ fill: SIMD3<Float>, lumps: Int = 22, lump: Float = 0.035, handle: Float = 0) {
            for r in 0..<5 { let t0 = Float(r) / 5, t1 = Float(r + 1) / 5, q0 = R * (0.72 + 0.28 * sqrtf(t0)), q1 = R * (0.72 + 0.28 * sqrtf(t1)); a.f.cylinder(0, 0, y + H * t0, y + H * t1, q0 + (r % 2 == 0 ? 0.006 : 0), q1 + (r % 2 == 0 ? 0.006 : 0), 16, Mat.thatch, rgb(0.33, 0.235, 0.125) * (r % 2 == 0 ? 1.1 : 0.78), closed: false) }
            a.f.cylinder(0, 0, y + 0.002, y + 0.006, R * 0.7, R * 0.7, 14, Mat.thatch, rgb(0.2, 0.14, 0.08)); a.f.dome(0, y + H * 0.84, 0, V(R * 0.95, R * 0.28, R * 0.95), 0, 1.57, 14, 3, Mat.soil, fill * 0.7)
            for _ in 0..<lumps { let g = a.r(0, 6.28), q = R * 0.82 * sqrtf(a.r()); a.f.dome(cosf(g) * q, y + H * 0.84 + R * 0.28 * sqrtf(max(0, 1 - q * q / (R * R))), sinf(g) * q, V(repeating: lump * a.r(0.8, 1.2)), 0, 2.0, 6, 3, Mat.paint, fill * a.r(0.7, 1.35)) }
            if handle > 0 { a.stick((0...8).map { let g = Float($0) / 8 * .pi; return V(0, y + H + sinf(g) * (handle - H), cosf(g) * R) }, 0.011, 0.011, Mat.thatch, rgb(0.30, 0.21, 0.11)) }
        }
        func jarAt(_ a: inout CityArchitect, _ x: Float, _ z: Float) { a.lathe(x, z, [(0.06, 0), (0.095, 0.08), (0.09, 0.17), (0.045, 0.24), (0.055, 0.28)], 12, Mat.clay, T.clay * 0.9, y: 0.795) }
        func boxLoad(_ w: Float, _ h: Float, _ d: Float, _ mat: Int, _ c: SIMD3<Float>) { a.f.box(-w / 2, w / 2, -h / 2, h / 2, -d / 2, d / 2, mat, c, bottom: true) }
        func cloth3(_ y: Float, _ c: SIMD3<Float>) { for i in 0..<3 { a.f.dome(0, y + Float(i) * 0.055, 0, V(0.20, 0.038, 0.14), 0, .pi, 12, 6, Mat.linen, c * a.r(0.75, 1.15)) } }
        func beast(_ L: Float, _ H: Float, _ w: Float, _ deep: Float, sag: Float = 0.02, hump: Float = 0, humpAt: Float = 0, belly: SIMD3<Float>? = nil, wool: Bool = false, patches: Bool = false, mat: Int = Mat.coat) {
            let prof: [(Float, Float, Float)] = [(-0.50, 0.30, 0.42), (-0.47, 0.62, 0.72), (-0.38, 0.88, 0.92), (-0.20, 0.98, 0.98), (0.0, 1.02, 1.04), (0.20, 0.98, 1.02), (0.36, 0.84, 0.98), (0.46, 0.60, 0.78), (0.52, 0.34, 0.46)]
            // Shoulders and haunches swell out of the barrel, the flank between them draws in, and the back runs to a ridge.
            let form: (V) -> V = { p in func g(_ x: Float, _ s: Float) -> Float { exp(-x * x / (s * s)) }; let z = p.z / L, y = (p.y - (H - deep)) / deep; var q = p
                q.x *= 1 + 0.26 * g(z - 0.33, 0.12) * g(y - 0.42, 0.40) + 0.30 * g(z + 0.35, 0.13) * g(y - 0.50, 0.42) - 0.10 * g(z + 0.14, 0.09) * g(y - 0.35, 0.3) - 0.22 * max(0, y - 0.80) / 0.2 * (hump > 0.1 ? 0.3 : 1); q.y += deep * (0.045 * g(z - 0.30, 0.10) + 0.03 * g(z + 0.36, 0.08)) * max(0, y - 0.5) - deep * 0.10 * g(abs(z) - 0.35, 0.09) * max(0, 0.4 - y); if hump > 0.1, p.y > H - deep * 0.12 { q.x *= 1 - 0.62 * min(1, (p.y - H + deep * 0.12) / (hump + deep * 0.12)) }; return q }
            T.flesh(&a.f, prof.map { (z, rx, ry) in let up = hump * exp(-powf((z - humpAt) / 0.13, 2)); return (V(0, H - deep * 0.5 - sag * cosf(z * 2.6) + up * 0.5 + (1 - ry) * deep * 0.16, z * L), w * 0.5 * rx, deep * 0.5 * ry + up * 0.5) }, 20, mat, fine: 4, shape: form) { i, j in
                if patches { let n = CityGround.noise(SIMD2(Float(i) * 0.55 + 3, Float(j) * 0.42 + 7)); return n > 0.52 ? rgb(0.030, 0.026, 0.024) : rgb(0.52, 0.49, 0.44) }; if let b = belly, j >= 10, j <= 17 { return b }; return T.own }
            if wool { for _ in 0..<190 { let z = a.r(-0.48, 0.45), g = a.r(-0.6, 3.74), k = 1 - powf(abs(z) * 1.9, 3) * 0.45; a.f.dome(cosf(g) * w * 0.47 * k, H - deep * 0.5 + sinf(g) * deep * 0.46 * k, z * L, V(0.056, 0.034, 0.056) * a.r(0.8, 1.35), 0, .pi, 6, 3, Mat.coat, T.own) } }
        }
        /// Neck and head from the shoulder: `up` is how high the poll stands over the shoulder, `out` how far ahead.
        func neck(_ up: Float, _ out: Float, _ thick: Float, head h: Float, _ muzzle: SIMD3<Float>, _ ear: Float, mat: Int = Mat.coat, drop: Float = 0.75) {
            let p = V(0, up, out), d = simd_normalize(V(0, -drop, 1)), mid = p * 0.5 + V(0, -0.04, 0.03)
            T.flesh(&a.f, [(V(0, -0.06, -0.10), thick * 0.60, thick * 1.05), (V(0, 0, 0), thick * 0.62, thick), (mid, thick * 0.48, thick * 0.72), (p - V(0, 0.02, 0.02), thick * 0.42, thick * 0.55)], 12, mat, fine: 3) { _, _ in T.own }
            T.flesh(&a.f, [(p - d * h * 0.22, h * 0.16, h * 0.18), (p - d * h * 0.05, h * 0.27, h * 0.27), (p + d * h * 0.22, h * 0.27, h * 0.27), (p + d * h * 0.52, h * 0.19, h * 0.21), (p + d * h * 0.80, h * 0.165, h * 0.165), (p + d * h * 0.94, h * 0.13, h * 0.12), (p + d * h * 0.97, h * 0.05, h * 0.04)], 12, mat, fine: 2) { i, _ in i >= 4 ? muzzle : T.own }
            for s in [Float(-1), 1] { a.f.dome(s * h * 0.23, p.y + d.y * h * 0.18 + h * 0.10, p.z + d.z * h * 0.18, V(repeating: h * 0.055), 0, .pi, 6, 4, Mat.metal, rgb(0.012, 0.010, 0.010)); let e = V(s * h * 0.22, p.y + h * 0.16, p.z - h * 0.06); a.stick([e, e + V(s * ear * 0.6, ear * 0.12, -ear * 0.1), e + V(s * ear, -ear * 0.05, -ear * 0.15)], ear * 0.24, ear * 0.05, Mat.coat, T.own, sides: 5) }
        }
        func leg(_ L: Float, _ r0: Float, _ r1: Float, hock: Float, hoof: SIMD3<Float>, sock: SIMD3<Float>? = nil) {
            T.flesh(&a.f, [(V(0, L * 0.24, -hock * 0.2), r0 * 0.55, r0 * 1.2), (V(0, L * 0.08, 0), r0 * 0.95, r0 * 1.75), (V(0, -L * 0.18, hock * 0.3), r0 * 0.95, r0 * 1.35), (V(0, -L * 0.48, -hock), r1 * 1.25, r1 * 1.35), (V(0, -L * 0.55, -hock), r1, r1), (V(0, -L * 0.88, 0), r1 * 0.95, r1 * 0.95), (V(0, -L * 0.93, 0.01), r1 * 1.2, r1 * 1.2)], 9, Mat.coat, fine: 2) { i, _ in i >= 4 ? sock ?? T.own : T.own }
            a.f.cylinder(0, 0.015, -L, -L * 0.92, r1 * 1.45, r1 * 1.1, 8, Mat.paint, hoof)
        }
        func horn(_ path: [V], _ r: Float, _ c: SIMD3<Float> = rgb(0.34, 0.29, 0.20)) { for s in [Float(-1), 1] { a.stick(path.map { V($0.x * s, $0.y, $0.z) }, r, r * 0.25, Mat.paint, c, sides: 6) } }

        switch self {
        case .hoeStone: a.stick([V(0, -0.5, 0), V(0.01, 0.3, 0.012), V(0, 1.10, 0)], 0.019, 0.015, Mat.bark, T.wood); a.stick([V(0, 1.08, -0.02), V(0, 1.12, 0.10), V(0, 1.10, 0.20)], 0.030, 0.012, Mat.paint, rgb(0.40, 0.35, 0.26)); a.f.cylinder(0, 0, 1.05, 1.13, 0.026, 0.026, 7, Mat.linen, rgb(0.26, 0.19, 0.11))      // antler lashed to a pole
        case .hoe: haft(-0.55, 1.12); a.f.box(-0.014, 0.014, 1.09, 1.13, 0, 0.06, Mat.metal, T.iron, bottom: true); a.f.quad(V(-0.085, 1.10, 0.055), V(0.085, 1.10, 0.055), V(0.10, 1.03, 0.24), V(-0.10, 1.03, 0.24), Mat.metal, T.steel * 0.7, hint: V(0, 1, 0)); a.f.quad(V(-0.085, 1.095, 0.055), V(0.085, 1.095, 0.055), V(0.10, 1.025, 0.24), V(-0.10, 1.025, 0.24), Mat.metal, T.steel * 0.5, hint: V(0, -1, 0))
        case .spade: haft(-0.58, 0.68, 0.018, T.pale); a.f.box(-0.065, 0.065, -0.62, -0.585, -0.016, 0.016, Mat.timber, T.pale, bottom: true); a.f.box(-0.10, 0.10, 0.66, 0.96, -0.006, 0.006, Mat.metal, T.steel * 0.22, bottom: true)
        case .scythe: a.stick([V(0, -0.55, 0), V(0, 0.2, 0.02), V(0, 0.8, -0.01), V(0, 1.24, 0)], 0.018, 0.016, Mat.timber, T.pale, sides: 7); a.f.beam(V(0, -0.42, 0), V(0, -0.42, 0.13), 0.024, Mat.timber, T.wood); a.f.beam(V(0, 0, 0), V(0, 0, 0.12), 0.024, Mat.timber, T.wood)
            var q = V(0.03, 1.24, 0), w: Float = 0.050; for i in 1...7 { let t = Float(i) / 7, p = V(0.03 - 0.80 * t, 1.25 + 0.05 * sinf(t * 3), -0.16 * t * t), k = 0.050 * (1 - t * 0.9); for h in [Float(-1), 1] { a.f.quad(q, p, p + V(0, -k * 0.4, k), q + V(0, -w * 0.4, w), Mat.metal, T.steel, hint: V(0, h, h * 0.4)) }; q = p; w = k }
        case .rake: haft(-0.55, 1.26, 0.016, T.pale); a.f.box(-0.34, 0.34, 1.25, 1.285, -0.018, 0.018, Mat.timber, T.pale, bottom: true); for i in 0..<9 { let x = -0.32 + Float(i) * 0.08; a.f.beam(V(x, 1.27, 0), V(x, 1.32, -0.085), 0.013, Mat.timber, T.wood) }
        case .broom: haft(-0.50, 1.02, 0.015, T.pale); for i in 0..<46 { let g = Float(i) * 2.4, q = sqrtf(Float(i) / 46); a.f.beam(V(cosf(g) * 0.018 * q, 0.94, sinf(g) * 0.018 * q), V(cosf(g) * 0.12 * q, 1.32 - 0.03 * q, sinf(g) * 0.06 * q), 0.010, Mat.thatch, T.straw * a.r(0.5, 0.9)) }; a.f.cylinder(0, 0, 1.0, 1.05, 0.034, 0.045, 8, Mat.linen, rgb(0.20, 0.10, 0.05))
        case .sickleFlint, .sickle: let old = self == .sickleFlint; haft(-0.07, 0.10, 0.016); var q = V(0, 0.09, 0); for i in 1...7 { let t = Float(i) / 7, g = t * 2.5, p = V(0, 0.09 + sinf(g) * 0.17 + 0.05 * t, 0.13 * (1 - cosf(g))); let n = simd_normalize(V(0, 0.20, 0.13) - p); let k: Float = 0.030 * (1.1 - t * 0.9), o = V(0.003, 0, 0); for s in [Float(-1), 1] { a.f.quad(q + o * s, p + o * s, p + n * k + o * s, q + n * (k + 0.004) + o * s, old ? Mat.rock : Mat.metal, old ? T.flint * a.r(0.8, 1.4) : T.steel * 0.8, hint: V(s, 0, 0)) }; if old { a.f.beam(q, p, 0.018, Mat.timber, T.wood) }; q = p }
        case .axeStone: a.stick([V(0, -0.30, 0), V(0.006, 0.2, 0.01), V(0, 0.66, 0)], 0.017, 0.021, Mat.bark, T.wood); plate([V(0, 0.53, -0.05), V(0, 0.60, -0.05), V(0, 0.62, 0.10), V(0, 0.565, 0.135), V(0, 0.51, 0.10)], 0.040, Mat.rock, T.flint * 1.4)
        case .axe: haft(-0.34, 0.66, 0.017, T.pale); plate([V(0, 0.555, -0.045), V(0, 0.625, -0.045), V(0, 0.625, 0.03), V(0, 0.665, 0.135), V(0, 0.50, 0.135), V(0, 0.555, 0.03)], 0.022, Mat.metal, T.steel * 0.75)
        case .pick: haft(-0.55, 0.82, 0.018, T.pale); a.stick([V(0, 0.74, 0.30), V(0, 0.81, 0.12), V(0, 0.82, 0), V(0, 0.80, -0.12), V(0, 0.75, -0.26)], 0.017, 0.012, Mat.metal, T.iron * 1.4)
        case .hammerStone: a.stone(0, -0.02, 0.02, 0.052, rgb(0.30, 0.29, 0.27))
        case .hammer: haft(-0.12, 0.28, 0.013, T.pale); a.f.box(-0.020, 0.020, 0.255, 0.300, -0.065, 0.060, Mat.metal, T.steel * 0.55, bottom: true)
        case .mallet: haft(-0.10, 0.20, 0.014, T.pale); a.f.box(-0.040, 0.040, 0.19, 0.27, -0.07, 0.07, Mat.timber, T.wood, bottom: true)
        case .tongs: for s in [Float(-1), 1] { a.f.beam(V(0, -0.22, s * 0.022), V(0, 0.24, -s * 0.006), 0.011, Mat.metal, T.iron); a.f.beam(V(0, 0.24, -s * 0.006), V(0, 0.34, s * 0.016), 0.012, Mat.metal, T.iron) }; a.f.box(-0.016, 0.016, 0.30, 0.52, -0.014, 0.014, Mat.emissive, rgb(1, 0.25, 0.04), e: 2.2, bottom: true)
        case .workpiece: a.f.box(-0.025, 0.025, -0.05, 0.42, -0.02, 0.02, Mat.planks, T.pale, bottom: true)
        case .scraper: a.f.cylinder(0, 0, -0.12, 0.40, 0.013, 0.013, 7, Mat.timber, T.wood); a.f.box(-0.004, 0.004, -0.08, 0.36, 0, 0.055, Mat.metal, T.steel * 0.8, bottom: true)
        case .plane: a.f.box(-0.035, 0.035, -0.18, 0.18, -0.02, 0.055, Mat.planks, T.pale, bottom: true); a.f.box(-0.012, 0.012, -0.05, -0.02, -0.075, 0.0, Mat.metal, T.steel, bottom: true)
        case .handstone: a.f.dome(0, -0.045, 0.01, V(0.17, 0.050, 0.062), 0, .pi, 12, 6, Mat.rock, rgb(0.30, 0.28, 0.25))
        case .washing: for i in 0..<5 { a.f.dome(a.r(-0.13, 0.13), -0.05 + a.r(-0.02, 0.02), a.r(-0.05, 0.05), V(0.11, 0.04, 0.09) * a.r(0.7, 1.2), 0, .pi, 8, 5, Mat.linen, i < 3 ? T.own : rgb(0.45, 0.42, 0.36)) }
        case .paddle: haft(-0.42, 0.80, 0.019, T.pale); a.f.box(-0.06, 0.06, 0.78, 1.06, -0.011, 0.011, Mat.timber, T.wood, bottom: true)
        case .arrow:      // the string at the origin, the point up the Y axis
            a.stick([V(0, -0.01, 0), V(0, 0.72, 0)], 0.0055, 0.0050, Mat.timber, T.pale, sides: 5); plate([V(0, 0.71, -0.007), V(0, 0.73, -0.014), V(0, 0.79, 0), V(0, 0.73, 0.014), V(0, 0.71, 0.007)], 0.006, Mat.rock, T.flint * 1.5)
            for g in [Float(0), 2.09, 4.19] { let o = V(sinf(g), 0, cosf(g)); a.f.quad(V(0, 0.03, 0) + o * 0.004, V(0, 0.16, 0) + o * 0.004, V(0, 0.13, 0) + o * 0.024, V(0, 0.02, 0) + o * 0.022, Mat.linen, rgb(0.50, 0.47, 0.42), hint: V(o.z, 0, -o.x)); a.f.quad(V(0, 0.03, 0) + o * 0.004, V(0, 0.16, 0) + o * 0.004, V(0, 0.13, 0) + o * 0.024, V(0, 0.02, 0) + o * 0.022, Mat.linen, rgb(0.50, 0.47, 0.42), hint: V(-o.z, 0, o.x)) }
        case .bow:
            let q: [V] = (0...12).map { let t = Float($0) / 6 - 1; return V(0, t * 0.74, 0.01 - 0.23 * t * t) }; for i in 0..<12 { let w: Float = 0.015 - 0.008 * abs(Float(i) - 5.5) / 6; a.stick([q[i], q[i + 1]], w, w, Mat.timber, T.wood * 1.15, sides: 6) }; a.f.cylinder(0, 0.01, -0.07, 0.07, 0.019, 0.019, 8, Mat.linen, rgb(0.20, 0.12, 0.07))
        case .bowString: a.f.cylinder(0, 0, 0, 1, 0.0032, 0.0032, 4, Mat.linen, rgb(0.50, 0.45, 0.34))
        case .spear: a.stick([V(0, -0.95, 0), V(0.005, 0.2, 0.004), V(0, 1.10, 0)], 0.016, 0.013, Mat.bark, T.wood, sides: 6); plate([V(0, 1.08, -0.018), V(0, 1.16, -0.032), V(0, 1.34, 0), V(0, 1.16, 0.032), V(0, 1.08, 0.018)], 0.014, Mat.rock, T.flint * 1.5); a.f.cylinder(0, 0, 1.03, 1.12, 0.021, 0.021, 6, Mat.linen, rgb(0.27, 0.19, 0.12))
        case .crook: a.stick([V(0, -1.08, 0), V(0.008, -0.2, 0.004), V(0, 0.52, 0), V(0, 0.64, 0.02), V(0, 0.71, 0.08), V(0, 0.70, 0.15), V(0, 0.63, 0.18)], 0.016, 0.011, Mat.bark, T.wood, sides: 7)
        case .lantern: a.stick([V(0, -1.08, 0), V(0, 0.80, 0), V(0, 0.84, 0.06), V(0, 0.82, 0.16)], 0.016, 0.012, Mat.timber, T.dark, sides: 6); a.f.cylinder(0, 0.16, 0.56, 0.58, 0.055, 0.06, 6, Mat.metal, T.iron); a.f.cylinder(0, 0.16, 0.58, 0.72, 0.045, 0.045, 6, Mat.emissive, rgb(1, 0.50, 0.14), e: 6); a.f.cylinder(0, 0.16, 0.72, 0.80, 0.07, 0.01, 6, Mat.metal, T.iron)
        case .rod: a.stick([V(0, -0.45, 0), V(0, 1.2, 0), V(0, 2.4, -0.05), V(0, 3.1, -0.16)], 0.014, 0.003, Mat.timber, rgb(0.30, 0.22, 0.10), sides: 5); a.f.beam(V(0, 3.1, -0.16), V(0, 3.4, -1.75), 0.004, Mat.linen, rgb(0.45, 0.43, 0.38))
        case .rope: a.stick([V(0, -0.35, 0.05), V(0, 0, 0), V(0, 0.6, -0.05), V(0, 1.5, -0.04)], 0.011, 0.011, Mat.linen, rgb(0.34, 0.26, 0.15), sides: 5)
        case .stylus: a.f.cylinder(0, 0, -0.11, 0.035, 0.005, 0.0035, 6, Mat.timber, T.dark)
        case .clayTablet: a.f.box(-0.075, 0.075, -0.10, 0.10, -0.013, 0.013, Mat.clay, rgb(0.34, 0.22, 0.13), bottom: true); for i in 0..<7 { a.f.box(-0.06, 0.055 - Float(i % 3) * 0.012, 0.075 - Float(i) * 0.024, 0.079 - Float(i) * 0.024, 0.013, 0.0145, Mat.paint, rgb(0.13, 0.08, 0.05)) }
        case .book: for s in [Float(-1), 1] { a.f.quad(V(0, -0.12, 0), V(s * 0.17, -0.12, 0.02), V(s * 0.17, 0.12, 0.02), V(0, 0.12, 0), Mat.paint, rgb(0.55, 0.50, 0.39), hint: V(0, 0, 1)); a.f.quad(V(0, -0.125, -0.014), V(s * 0.175, -0.125, 0.004), V(s * 0.175, 0.125, 0.004), V(0, 0.125, -0.014), Mat.linen, rgb(0.13, 0.045, 0.03), hint: V(0, 0, -1)); for i in 0..<8 { let y = 0.09 - Float(i) * 0.024; a.f.quad(V(s * 0.02, y, 0.004), V(s * 0.15, y, 0.0205), V(s * 0.15, y - 0.004, 0.0205), V(s * 0.02, y - 0.004, 0.004), Mat.paint, rgb(0.09, 0.07, 0.06), hint: V(0, 0, 1)) } }
        case .clipboard: a.f.box(-0.115, 0.115, -0.16, 0.16, -0.004, 0.002, Mat.planks, rgb(0.24, 0.14, 0.07), bottom: true); a.f.box(-0.10, 0.10, -0.15, 0.13, 0.002, 0.004, Mat.paint, rgb(0.66, 0.65, 0.62)); a.f.box(-0.04, 0.04, 0.13, 0.155, 0.002, 0.014, Mat.metal, T.steel)
        case .screen: a.f.box(-0.09, 0.09, -0.125, 0.125, -0.004, 0.004, Mat.paint, rgb(0.015, 0.016, 0.018), bottom: true); a.f.box(-0.082, 0.082, -0.112, 0.112, 0.004, 0.0045, Mat.emissive, rgb(0.35, 0.52, 0.70), e: 0.9)
        case .trowel: haft(-0.06, 0.06, 0.013, T.pale); plate([V(0, 0.09, -0.05), V(0, 0.27, 0), V(0, 0.09, 0.05)], 0.004, Mat.metal, T.steel)
        case .brush: haft(-0.10, 0.09, 0.011, T.pale); a.f.box(-0.035, 0.035, 0.09, 0.16, -0.010, 0.010, Mat.linen, T.own, bottom: true)

        case .drum: let w = T.pale; a.lathe(0, 0, [(0.155, -0.42), (0.17, -0.36), (0.205, -0.20), (0.19, -0.02), (0.185, 0)], 20, Mat.timber, w); a.f.cylinder(0, 0, -0.004, 0.004, 0.186, 0.186, 20, Mat.linen, rgb(0.55, 0.47, 0.35)); for k in 0..<9 { let g = Float(k) / 9 * 6.283, h = g + 0.35; a.f.beam(V(cosf(g) * 0.19, 0, sinf(g) * 0.19), V(cosf(h) * 0.20, -0.22, sinf(h) * 0.20), 0.008, Mat.linen, rgb(0.40, 0.33, 0.22)); a.f.beam(V(cosf(h) * 0.20, -0.22, sinf(h) * 0.20), V(cosf(h) * 0.17, -0.38, sinf(h) * 0.17), 0.008, Mat.linen, rgb(0.40, 0.33, 0.22)) }; for s in [Float(-1), 1] { a.stick([V(s * 0.17, -0.05, -0.05), V(s * 0.20, 0.20, -0.22), V(s * 0.14, 0.42, -0.30)], 0.012, 0.012, Mat.linen, T.dark, sides: 4) }
        case .pipe: a.stick([V(0, 0, 0), V(0, -0.14, 0.13), V(0, -0.30, 0.27)], 0.012, 0.017, Mat.timber, T.pale, sides: 8); a.f.dome(0, -0.31, 0.28, V(0.030, 0.030, 0.030), 0, .pi, 10, 6, Mat.timber, T.dark)
        case .lute: a.f.dome(0, 0, 0, V(0.17, 0.15, 0.07), 0, .pi, 18, 10, Mat.timber, rgb(0.33, 0.17, 0.06)); a.f.cylinder(0, 0, -0.001, 0.001, 0.001, 0.001, 4, Mat.timber, T.dark); let d = simd_normalize(V(0.9, 0.34, 0.03)); a.f.beam(d * 0.14 + V(0, 0, 0.045), d * 0.66 + V(0, 0, 0.02), 0.035, Mat.timber, T.dark); a.f.beam(d * 0.66 + V(0, 0, 0.02), d * 0.78 + V(0, 0, -0.03), 0.045, Mat.timber, T.wood); for k in -1...1 { let o = V(-d.y, d.x, 0) * Float(k) * 0.010 + V(0, 0, 0.078); a.f.beam(o - d * 0.09, o + d * 0.62 - V(0, 0, 0.03), 0.003, Mat.metal, T.steel) }
        case .ball: a.f.dome(0, 0, 0, V(repeating: 0.11), 0, .pi, 18, 12, Mat.paint, T.own)
        case .swing: for s in [Float(-1), 1] { a.f.beam(V(s * 0.24, 0, 0), V(s * 0.24, -1.87, 0), 0.016, Mat.linen, rgb(0.24, 0.19, 0.12)) }; a.f.box(-0.28, 0.28, -1.89, -1.85, -0.11, 0.13, Mat.planks, T.wood, bottom: true)
        case .prayerMat: a.f.box(-0.36, 0.36, 0, 0.018, -0.55, 0.62, Mat.linen, T.own); for s in [Float(-1), 1] { a.f.box(s * 0.30 - 0.02, s * 0.30 + 0.02, 0.018, 0.020, -0.48, 0.55, Mat.linen, rgb(0.50, 0.42, 0.28)) }; for z in [Float(-0.48), 0.53] { a.f.box(-0.32, 0.32, 0.018, 0.020, z, z + 0.04, Mat.linen, rgb(0.50, 0.42, 0.28)) }
        case .garland: for k in 0..<16 { let g = Float(k) / 16 * 6.283; a.f.dome(cosf(g) * 0.098, 0.165 + 0.012 * cosf(g * 3), sinf(g) * 0.108 + 0.01, V(repeating: 0.021), 0, .pi, 7, 5, Mat.paint, k % 3 == 0 ? rgb(0.62, 0.58, 0.50) : k % 3 == 1 ? rgb(0.60, 0.14, 0.16) : rgb(0.12, 0.24, 0.07)) }
        case .bonfire:
            for k in 0..<12 { let g = Float(k) / 12 * 6.283; a.stone(cosf(g) * 1.15, 0, sinf(g) * 1.15, 0.24) }; for k in 0..<9 { let g = Float(k) / 9 * 6.283; a.stick([V(cosf(g) * 0.95, 0.03, sinf(g) * 0.95), V(cosf(g) * 0.10, 1.35, sinf(g) * 0.10)], 0.075, 0.05, Mat.bark, T.dark * 0.6) }
            for k in 0..<11 { let g = Float(k) * 2.4, q = Float(k) * 0.055, h = 1.9 - Float(k) * 0.11; a.lathe(cosf(g) * q, sinf(g) * q, [(0.22, 0), (0.30, h * 0.16), (0.20, h * 0.45), (0.08, h * 0.78), (0, h)], 9, Mat.emissive, k % 3 == 0 ? rgb(1, 0.62, 0.18) : rgb(1, 0.34, 0.07), y: 0.15, e: 5) }
        case .maypole:
            a.f.cylinder(0, 0, -0.3, 6.2, 0.10, 0.07, 14, Mat.timber, T.pale); for k in 0..<22 { let g = Float(k) * 0.9, y = 0.3 + Float(k) * 0.26; a.f.beam(V(cosf(g) * 0.1, y, sinf(g) * 0.1), V(cosf(g + 0.9) * 0.1, y + 0.26, sinf(g + 0.9) * 0.1), 0.05, Mat.linen, k % 2 == 0 ? rgb(0.50, 0.07, 0.06) : rgb(0.60, 0.58, 0.52)) }
            for k in 0..<20 { let g = Float(k) / 20 * 6.283; a.f.dome(cosf(g) * 0.52, 5.6, sinf(g) * 0.52, V(repeating: 0.10), 0, .pi, 8, 6, Mat.paint, k % 3 == 0 ? rgb(0.60, 0.50, 0.08) : rgb(0.10, 0.24, 0.07)) }
            let c = [rgb(0.50, 0.07, 0.06), rgb(0.60, 0.58, 0.52), rgb(0.08, 0.18, 0.42), rgb(0.58, 0.42, 0.05)]; for k in 0..<16 { let g = Float(k) / 16 * 6.283, u = V(cosf(g), 0, sinf(g)), s = V(-u.z, 0, u.x) * 0.045; var p = u * 0.1 + V(0, 6.0, 0); for j in 1...6 { let t = Float(j) / 6, q = u * (0.1 + 3.3 * t) + V(0, 6.0 - 4.7 * t - 0.8 * sinf(t * .pi), 0); a.f.quad(p - s, p + s, q + s, q - s, Mat.linen, c[k % 4], hint: V(0, 1, 0)); a.f.quad(p - s, p + s, q + s, q - s, Mat.linen, c[k % 4], hint: V(0, -1, 0)); p = q } }
        case .feastTable:
            for x in [Float(-1.0), 1.0] { for z in [Float(-0.25), 0.25] { a.f.beam(V(x, 0, z * 1.3), V(x, 0.74, -z * 0.6), 0.06, Mat.timber, T.wood) } }; a.f.box(-1.3, 1.3, 0.74, 0.79, -0.40, 0.40, Mat.planks, T.pale, bottom: true); a.f.box(-1.05, 1.05, 0.79, 0.795, -0.41, 0.41, Mat.linen, rgb(0.52, 0.48, 0.40))
            for k in 0..<9 { let x = -1.15 + Float(k) * 0.28, z: Float = k % 2 == 0 ? 0.14 : -0.16; if k % 3 == 0 { jarAt(&a, x, z) } else { a.lathe(x, z, [(0.05, 0), (0.12, 0.04), (0.13, 0.08), (0.10, 0.06)], 12, Mat.clay, T.clay, y: 0.795); let c = k % 3 == 1 ? rgb(0.48, 0.07, 0.04) : rgb(0.40, 0.25, 0.09); for j in 0..<5 { let g = Float(j) * 1.26; a.f.dome(x + cosf(g) * 0.06, 0.865, z + sinf(g) * 0.06, V(0.045, 0.04, 0.045), 0, .pi, 8, 5, Mat.paint, c) } } }
        case .stage:
            a.f.box(-3.2, 3.2, 0, 0.62, -1.6, 1.6, Mat.planks, rgb(0.06, 0.055, 0.05)); for x in [Float(-3.1), 3.1] { for z in [Float(-1.5)] { a.f.cylinder(x, z, 0, 4.4, 0.07, 0.07, 8, Mat.metal, T.steel) } }; a.f.beam(V(-3.1, 4.35, -1.5), V(3.1, 4.35, -1.5), 0.14, Mat.metal, T.steel)
            for k in 0..<7 { let x = -2.7 + Float(k) * 0.9, c = [rgb(1, 0.25, 0.2), rgb(0.3, 0.5, 1), rgb(1, 0.75, 0.3)][k % 3]; a.f.cylinder(x, -1.4, 4.0, 4.28, 0.13, 0.09, 12, Mat.metal, T.dark); a.f.cylinder(x, -1.4, 3.98, 4.0, 0.12, 0.12, 12, Mat.emissive, c, e: 7) }; for s in [Float(-1), 1] { a.f.box(s * 2.75 - 0.35, s * 2.75 + 0.35, 0.62, 2.1, -0.6, 0.1, Mat.paint, rgb(0.03, 0.03, 0.032)); for y in [Float(1.0), 1.6] { a.f.dome(s * 2.75, y, 0.1, V(0.22, 0.22, 0.03), 0, .pi, 16, 6, Mat.paint, rgb(0.09, 0.09, 0.10)) } }
        case .basket: woven(0, 0.17, 0.20, rgb(0.24, 0.045, 0.045), handle: 0.40)
        case .grainBasket: woven(-0.14, 0.23, 0.24, rgb(0.50, 0.36, 0.12), lumps: 40, lump: 0.022)
        case .fishBasket: woven(-0.14, 0.23, 0.18, rgb(0.20, 0.22, 0.24), lumps: 0); for i in 0..<9 { let g = a.r(0, 6.28), c = V(a.r(-0.10, 0.10), 0.06 + Float(i) * 0.006, a.r(-0.10, 0.10)), d = V(cosf(g), 0.05, sinf(g)); a.stick([c - d * 0.13, c - d * 0.05, c + d * 0.06, c + d * 0.12], 0.010, 0.026, Mat.metal, rgb(0.30, 0.34, 0.37), sides: 6) }
        case .sack: T.flesh(&a.f, [(V(-0.02, -0.18, 0), 0.10, 0.07), (V(0, -0.14, 0), 0.19, 0.13), (V(0, 0, 0), 0.21, 0.155), (V(0, 0.14, 0), 0.18, 0.13), (V(0, 0.21, 0), 0.06, 0.05), (V(0, 0.26, 0), 0.09, 0.07)], 12, Mat.linen) { i, _ in i == 4 ? rgb(0.16, 0.11, 0.06) : rgb(0.38, 0.30, 0.19) }
        case .jar: jarShape(-0.20, 0.95, T.clay)
        case .jarHead: jarShape(0.02, 0.95, T.clay); a.f.cylinder(0, 0, -0.005, 0.03, 0.085, 0.085, 10, Mat.linen, T.own)
        case .basketHead: woven(0, 0.24, 0.17, rgb(0.42, 0.24, 0.06)); a.f.cylinder(0, 0, -0.012, 0.004, 0.085, 0.085, 10, Mat.linen, T.own)
        case .crate: boxLoad(0.42, 0.28, 0.32, Mat.planks, rgb(0.31, 0.22, 0.13)); for y in [Float(-0.09), 0.02] { a.f.box(-0.214, 0.214, y, y + 0.012, -0.164, 0.164, Mat.paint, rgb(0.05, 0.035, 0.02), bottom: true) }
        case .parcel: boxLoad(0.42, 0.26, 0.32, Mat.paint, rgb(0.33, 0.215, 0.115)); a.f.box(-0.212, 0.212, -0.131, 0.131, -0.028, 0.028, Mat.paint, rgb(0.48, 0.38, 0.24), bottom: true)
        case .firewood: for i in 0..<13 { let y = Float(i / 5) * 0.075 - 0.09 + a.r(-0.01, 0.01), z = Float(i % 5) * 0.072 - 0.14; a.stick([V(a.r(-0.36, -0.28), y, z), V(0, y + a.r(-0.01, 0.02), z), V(a.r(0.28, 0.38), y, z)], 0.030, 0.024, Mat.bark, rgb(0.17, 0.12, 0.08) * a.r(0.8, 1.6)) }
        case .sheaf: for i in 0..<70 { let g = Float(i) * 2.4, q = 0.085 * sqrtf(Float(i) / 70), s = V(0, cosf(g) * q, sinf(g) * q); a.f.beam(V(-0.34, 0, 0) + s * 1.7, s, 0.010, Mat.thatch, T.straw * a.r(0.7, 1.1)); a.f.beam(s, V(0.33, 0, 0) + s * 2.1, 0.013, Mat.thatch, T.straw * a.r(0.9, 1.4)) }; a.f.box(-0.02, 0.02, -0.09, 0.09, -0.09, 0.09, Mat.thatch, T.straw * 0.5, bottom: true)
        case .breadTray: a.f.box(-0.27, 0.27, -0.10, -0.075, -0.17, 0.17, Mat.planks, T.pale, bottom: true); for i in 0..<8 { a.f.dome(-0.19 + Float(i % 4) * 0.127, -0.07, Float(i / 4) * 0.16 - 0.08, V(0.058, 0.052, 0.074), 0, 1.57, 10, 4, Mat.paint, rgb(0.44, 0.22, 0.065) * a.r(0.75, 1.15)) }
        case .hides: for i in 0..<4 { a.f.dome(0, -0.10 + Float(i) * 0.052, 0, V(0.27, 0.036, 0.17), 0, .pi, 12, 5, Mat.clay, [rgb(0.25, 0.165, 0.10), rgb(0.36, 0.24, 0.14), rgb(0.19, 0.12, 0.075), rgb(0.40, 0.29, 0.18)][i]) }
        case .pot: jarShape(-0.17, 0.80, T.clay * 1.1)
        case .wetPot: jarShape(-0.12, 0.72, rgb(0.17, 0.095, 0.060), Mat.paint)
        case .bucket: a.f.cylinder(0, 0, -0.14, 0.13, 0.115, 0.145, 14, Mat.planks, T.wood, cap: Mat.paint, capCol: T.own); for y in [Float(-0.09), 0.07] { a.f.cylinder(0, 0, y, y + 0.022, 0.127 + y * 0.1, 0.129 + y * 0.1, 14, Mat.metal, T.iron, closed: false) }
        case .seedbag: T.flesh(&a.f, [(V(0, -0.16, 0), 0.07, 0.05), (V(0, -0.11, 0), 0.15, 0.09), (V(0, 0.02, 0), 0.14, 0.10), (V(0, 0.13, 0), 0.12, 0.09)], 12, Mat.linen) { _, _ in rgb(0.40, 0.33, 0.21) }; a.stick([V(-0.12, 0.12, 0), V(-0.24, 0.38, -0.02), V(-0.36, 0.60, -0.12)], 0.013, 0.013, Mat.linen, rgb(0.30, 0.23, 0.14))
        case .weaving: for r in 0..<5 { a.f.cylinder(0, 0, -0.13 + Float(r) * 0.032, -0.10 + Float(r) * 0.032, 0.13 + Float(r) * 0.009, 0.14 + Float(r) * 0.009, 16, Mat.thatch, rgb(0.34, 0.25, 0.13) * (r % 2 == 0 ? 1.1 : 0.8), closed: false) }; for i in 0..<14 { let g = Float(i) / 14 * 6.283; a.f.beam(V(cosf(g) * 0.17, 0.02, sinf(g) * 0.17), V(cosf(g) * 0.24, 0.20 + a.r(-0.04, 0.04), sinf(g) * 0.24), 0.007, Mat.thatch, rgb(0.36, 0.27, 0.14)) }
        case .leather: a.f.dome(0, -0.02, 0, V(0.17, 0.028, 0.13), 0, .pi, 12, 5, Mat.clay, rgb(0.30, 0.16, 0.08)); a.f.dome(0.06, 0.012, 0.02, V(0.10, 0.016, 0.075), 0, .pi, 10, 4, Mat.clay, rgb(0.20, 0.10, 0.05)); a.f.quad(V(-0.14, -0.03, 0.06), V(0.14, -0.03, 0.06), V(0.16, -0.24, 0.10), V(-0.15, -0.21, 0.11), Mat.clay, rgb(0.28, 0.15, 0.075), hint: V(0, 0.2, 1))
        case .cloth: cloth3(-0.09, T.own)
        case .planks: for i in 0..<4 { a.f.box(-0.10 + Float(i % 2) * 0.10, -0.006 + Float(i % 2) * 0.10, -0.75, 1.25, Float(i / 2) * 0.032, Float(i / 2) * 0.032 + 0.028, Mat.planks, T.pale * a.r(0.85, 1.15), bottom: true) }
        case .game:      // a small deer slung over the shoulder
            T.flesh(&a.f, [(V(0, 0.02, 0.04), 0.05, 0.05), (V(0, 0.12, 0.05), 0.11, 0.12), (V(0, 0.42, 0.07), 0.13, 0.14), (V(0, 0.68, 0.04), 0.10, 0.12), (V(0, 0.84, -0.02), 0.05, 0.06), (V(0, 0.98, -0.12), 0.045, 0.05), (V(0, 1.06, -0.22), 0.02, 0.025)], 10) { _, _ in rgb(0.25, 0.145, 0.075) }; for s in [Float(-1), 1] { a.stick([V(s * 0.05, 0.12, 0.10), V(s * 0.06, 0.02, 0.26), V(s * 0.04, -0.14, 0.24)], 0.026, 0.010, Mat.linen, rgb(0.23, 0.135, 0.07)); a.stick([V(s * 0.05, 0.62, 0.08), V(s * 0.09, 0.60, 0.28), V(s * 0.06, 0.48, 0.38)], 0.024, 0.010, Mat.linen, rgb(0.23, 0.135, 0.07)) }
        case .bricks: for r in 0..<3 { for i in 0..<4 { let x = Float(i) * 0.108 - 0.215, y = Float(r) * 0.072 - 0.14; a.f.box(x, x + 0.10, y, y + 0.066, -0.11, 0.11, Mat.clay, rgb(0.38, 0.14, 0.075) * a.r(0.8, 1.15), bottom: true) } }
        case .books: for i in 0..<4 { let y = -0.14 + Float(i) * 0.048; a.f.box(-0.13, 0.13, y, y + 0.044, -0.09, 0.09, Mat.linen, [rgb(0.22, 0.04, 0.03), rgb(0.05, 0.09, 0.16), rgb(0.08, 0.14, 0.07), rgb(0.26, 0.17, 0.08)][i], bottom: true); a.f.box(-0.125, 0.134, y + 0.006, y + 0.038, -0.086, 0.094, Mat.paint, rgb(0.52, 0.47, 0.37), bottom: true) }

        case .flintCore: a.stone(0, 0.0, 0, 0.062, T.flint * 0.8)

        case .barrow: for s in [Float(-1), 1] { a.f.beam(V(s * 0.27, 0.86, -0.08), V(s * 0.20, 0.42, 1.05), 0.045, Mat.timber, T.pale); a.f.beam(V(s * 0.24, 0.62, 0.42), V(s * 0.28, 0.02, 0.36), 0.045, Mat.timber, T.wood) }; a.f.box(-0.30, 0.30, 0.52, 0.56, 0.30, 0.98, Mat.planks, T.wood, bottom: true)
            for s in [Float(-1), 1] { a.f.box(s * 0.30 - 0.015, s * 0.30 + 0.015, 0.54, 0.80, 0.28, 1.0, Mat.planks, T.wood, bottom: true) }; for z in [Float(0.28), 0.98] { a.f.box(-0.30, 0.30, 0.54, 0.80, z, z + 0.025, Mat.planks, T.wood, bottom: true) }; a.f.dome(0, 0.74, 0.64, V(0.27, 0.18, 0.32), 0, 1.57, 12, 4, Mat.soil, T.own); CityPropBuilder.spokes(&a.f, 0, 0.22, 1.12, 0.22)
        case .handTruck: for s in [Float(-1), 1] { a.f.beam(V(s * 0.24, 0.12, 0.42), V(s * 0.24, 1.0, 0.02), 0.032, Mat.metal, rgb(0.30, 0.035, 0.025)); CityPropBuilder.wheel(&a.f, s * 0.26, 0.40, 0.11, 0.05) }; a.f.box(-0.25, 0.25, 0.05, 0.065, 0.40, 0.68, Mat.metal, T.steel, bottom: true); for i in 0..<3 { let y = 0.07 + Float(i) * 0.33; a.f.box(-0.23, 0.23, y, y + 0.32, 0.42 - Float(i) * 0.12, 0.76 - Float(i) * 0.12, Mat.paint, rgb(0.34, 0.22, 0.12) * a.r(0.85, 1.15), bottom: true) }
        case .plough: for s in [Float(-1), 1] { a.stick([V(s * 0.27, 0.90, -0.10), V(s * 0.22, 0.62, 0.22), V(0, 0.26, 0.74)], 0.026, 0.034, Mat.timber, T.wood) }; a.stick([V(0, 0.12, 0.50), V(0, 0.44, 0.90), V(0, 0.60, 1.7), V(0, 0.92, 2.8)], 0.050, 0.036, Mat.timber, T.wood, sides: 7); a.f.tri(V(-0.02, -0.08, 0.98), V(-0.16, 0.10, 0.52), V(0.03, 0.26, 0.56), Mat.metal, T.steel * 0.7, hint: V(-1, 0.4, 0.4)); a.f.tri(V(0.02, -0.08, 0.98), V(0.16, 0.10, 0.52), V(-0.03, 0.26, 0.56), Mat.metal, T.steel * 0.7, hint: V(1, 0.4, 0.4)); a.f.beam(V(-0.75, 0.98, 2.8), V(0.75, 0.98, 2.8), 0.09, Mat.timber, T.wood)
        case .stroller: for s in [Float(-1), 1] { a.f.beam(V(s * 0.25, 0.98, -0.06), V(s * 0.24, 0.14, 0.62), 0.022, Mat.metal, T.steel); a.f.beam(V(s * 0.24, 0.62, 0.24), V(s * 0.24, 0.14, 0.10), 0.022, Mat.metal, T.steel); for z in [Float(0.10), 0.62] { CityPropBuilder.wheel(&a.f, s * 0.25, z, 0.12, 0.035) } }; a.f.beam(V(-0.27, 0.88, 0), V(0.27, 0.88, 0), 0.03, Mat.paint, T.dark); T.flesh(&a.f, [(V(0, 0.45, 0.06), 0.16, 0.10), (V(0, 0.44, 0.20), 0.21, 0.17), (V(0, 0.42, 0.60), 0.20, 0.14), (V(0, 0.46, 0.78), 0.14, 0.08)], 12, Mat.linen) { _, _ in T.own }; a.f.dome(0, 0.58, 0.18, V(0.21, 0.26, 0.22), 0, 1.57, 12, 5, Mat.linen, T.own)

        case .hardHat: a.f.dome(0, 0.135, 0.015, V(0.125, 0.118, 0.150), 0, 1.6, 16, 6, Mat.paint, T.own); a.f.cylinder(0, 0.020, 0.128, 0.140, 0.150, 0.140, 18, Mat.paint, T.own); a.f.box(-0.018, 0.018, 0.20, 0.262, -0.11, 0.13, Mat.paint, T.own)
        case .headLamp: a.f.dome(0, 0.12, 0.015, V(0.118, 0.105, 0.142), 0, 1.6, 14, 5, Mat.clay, rgb(0.10, 0.06, 0.035)); a.f.cylinder(0, 0.155, 0.13, 0.19, 0.022, 0.028, 8, Mat.metal, rgb(0.45, 0.30, 0.10)); a.f.dome(0, 0.20, 0.165, V(0.014, 0.028, 0.014), 0, .pi, 6, 5, Mat.emissive, rgb(1, 0.6, 0.2), e: 6)

        case .tractor:      // the driver's hips are over the origin, about 1.05 m up
            let red = T.own; for s in [Float(-1), 1] { CityPropBuilder.wheel(&a.f, s * 0.86, 0.05, 0.80, 0.42); CityPropBuilder.wheel(&a.f, s * 0.70, 2.15, 0.42, 0.24); a.f.box(s * 0.80 - 0.26, s * 0.80 + 0.26, 1.62, 1.67, -0.62, 0.62, Mat.car, red, bottom: true); a.f.box(s * 0.80 - 0.26, s * 0.80 + 0.26, 1.25, 1.67, 0.58, 0.62, Mat.car, red, bottom: true) }
            a.f.box(-0.34, 0.34, 0.72, 1.36, 0.85, 2.45, Mat.car, red, bottom: true); a.f.box(-0.26, 0.26, 0.55, 1.28, 2.45, 2.52, Mat.metal, rgb(0.05, 0.05, 0.05), bottom: true); a.f.box(-0.30, 0.30, 0.45, 0.75, -0.5, 2.3, Mat.metal, rgb(0.06, 0.06, 0.06), bottom: true); a.f.box(-0.50, 0.50, 0.58, 0.63, 0.1, 0.90, Mat.metalPlate, rgb(0.10, 0.10, 0.10), bottom: true)
            a.f.box(-0.25, 0.25, 0.95, 1.05, -0.26, 0.20, Mat.paint, rgb(0.03, 0.03, 0.03), bottom: true); a.f.box(-0.24, 0.24, 1.05, 1.42, -0.30, -0.24, Mat.paint, rgb(0.03, 0.03, 0.03), bottom: true); a.f.cylinder(0.20, 1.5, 1.36, 2.25, 0.035, 0.035, 8, Mat.metal, rgb(0.09, 0.08, 0.07)); a.f.beam(V(0, 1.15, 0.86), V(0, 1.48, 0.50), 0.035, Mat.metal, T.iron)
            for i in 0..<16 { let g = Float(i) / 16 * 6.283, h = Float(i + 1) / 16 * 6.283; func p(_ q: Float) -> V { V(cosf(q) * 0.20, 1.48 + sinf(q) * 0.13, 0.48 + sinf(q) * 0.14) }; a.f.beam(p(g), p(h), 0.022, Mat.paint, rgb(0.02, 0.02, 0.02)) }; for s in [Float(-1), 1] { a.f.dome(s * 0.22, 1.18, 2.50, V(0.08, 0.08, 0.04), 0, .pi, 10, 6, Mat.glass, rgb(0.5, 0.5, 0.45)) }
            for s in [Float(-1), 1] { a.f.beam(V(s * 0.45, 0.60, -0.45), V(s * 0.45, 0.45, -1.3), 0.06, Mat.metal, T.iron) }; a.f.beam(V(-1.3, 0.45, -1.35), V(1.3, 0.45, -1.35), 0.10, Mat.metal, rgb(0.05, 0.10, 0.24)); for i in 0..<9 { let x = -1.2 + Float(i) * 0.3; a.stick([V(x, 0.45, -1.35), V(x, 0.30, -1.62), V(x, -0.05, -1.45)], 0.022, 0.014, Mat.metal, T.iron) }

        case .cattleBody: beast(1.55, 1.36, 0.60, 0.72, hump: 0.02, humpAt: 0.34, belly: nil, patches: false); a.stick([V(0, 1.26, -0.77), V(0, 1.02, -0.90), V(0, 0.62, -0.88)], 0.030, 0.016, Mat.coat, T.own); a.f.dome(0, 0.55, -0.88, V(0.04, 0.10, 0.04), 0, .pi, 6, 4, Mat.coat, rgb(0.03, 0.025, 0.02))
        case .cattleNeck: neck(0.10, 0.52, 0.27, head: 0.50, rgb(0.06, 0.045, 0.04), 0.19, drop: 0.9); horn([V(0.09, 0.20, 0.50), V(0.24, 0.24, 0.52), V(0.31, 0.36, 0.56), V(0.29, 0.46, 0.58)], 0.030)
        case .cattleFore: leg(0.80, 0.085, 0.046, hock: -0.01, hoof: rgb(0.04, 0.032, 0.026))
        case .cattleHind: leg(0.84, 0.115, 0.050, hock: 0.06, hoof: rgb(0.04, 0.032, 0.026))
        case .sheepBody: beast(0.92, 0.72, 0.38, 0.42, wool: true); a.stick([V(0, 0.60, -0.45), V(0, 0.44, -0.50)], 0.04, 0.025, Mat.coat, T.own)
        case .sheepNeck: neck(0.10, 0.25, 0.13, head: 0.25, rgb(0.05, 0.042, 0.038), 0.10); for _ in 0..<26 { a.f.dome(a.r(-0.08, 0.08), a.r(-0.05, 0.12), a.r(-0.06, 0.16), V(repeating: a.r(0.045, 0.065)), 0, .pi, 6, 4, Mat.coat, T.own) }
        case .sheepLeg: leg(0.40, 0.040, 0.020, hock: 0.01, hoof: rgb(0.03, 0.026, 0.022), sock: rgb(0.06, 0.05, 0.045))
        case .goatBody: beast(0.90, 0.74, 0.30, 0.37); a.stick([V(0, 0.68, -0.44), V(0, 0.76, -0.52)], 0.025, 0.012, Mat.coat, T.own)
        case .goatNeck: neck(0.20, 0.23, 0.10, head: 0.24, rgb(0.07, 0.05, 0.04), 0.12); horn([V(0.035, 0.27, 0.22), V(0.05, 0.38, 0.16), V(0.08, 0.42, 0.06), V(0.11, 0.38, -0.02)], 0.018, rgb(0.17, 0.14, 0.11)); a.stick([V(0, 0.07, 0.36), V(0, -0.03, 0.36)], 0.020, 0.004, Mat.coat, T.own)
        case .goatLeg: leg(0.44, 0.042, 0.018, hock: 0.015, hoof: rgb(0.03, 0.026, 0.022))
        case .pigBody: beast(1.05, 0.68, 0.40, 0.44, sag: -0.02, mat: Mat.clay); a.stick([V(0, 0.55, -0.53), V(0.03, 0.58, -0.58), V(-0.02, 0.54, -0.60)], 0.012, 0.006, Mat.clay, T.own)
        case .pigNeck: neck(-0.02, 0.20, 0.17, head: 0.36, rgb(0.40, 0.20, 0.16), 0.13, mat: Mat.clay, drop: 0.55)
        case .pigLeg: leg(0.31, 0.055, 0.028, hock: 0.01, hoof: rgb(0.05, 0.04, 0.035))
        case .camelBody: beast(1.60, 1.70, 0.58, 0.72, sag: -0.02, hump: 0.40, humpAt: 0.0); a.stick([V(0, 1.45, -0.80), V(0, 1.0, -0.86)], 0.028, 0.02, Mat.coat, T.own)
        case .camelNeck: T.flesh(&a.f, [(V(0, -0.05, -0.12), 0.15, 0.25), (V(0, -0.12, 0.10), 0.12, 0.19), (V(0, -0.12, 0.36), 0.095, 0.13), (V(0, 0.08, 0.60), 0.08, 0.11), (V(0, 0.40, 0.72), 0.07, 0.095), (V(0, 0.62, 0.76), 0.07, 0.08)], 10) { _, _ in T.own }; T.flesh(&a.f, [(V(0, 0.68, 0.66), 0.06, 0.07), (V(0, 0.70, 0.76), 0.095, 0.105), (V(0, 0.68, 0.92), 0.085, 0.09), (V(0, 0.63, 1.08), 0.062, 0.07), (V(0, 0.60, 1.18), 0.045, 0.05), (V(0, 0.59, 1.20), 0.02, 0.02)], 10) { i, _ in i > 3 ? T.own : T.own }; for s in [Float(-1), 1] { a.f.dome(s * 0.085, 0.72, 0.86, V(repeating: 0.020), 0, .pi, 6, 4, Mat.metal, rgb(0.01, 0.01, 0.01)); a.stick([V(s * 0.07, 0.78, 0.70), V(s * 0.12, 0.84, 0.68)], 0.025, 0.01, Mat.coat, T.own) }
        case .camelLeg: leg(1.08, 0.095, 0.046, hock: 0.03, hoof: rgb(0.16, 0.12, 0.08))
        case .deerBody: beast(1.05, 0.98, 0.32, 0.40, belly: rgb(0.42, 0.33, 0.23)); a.f.dome(0, 0.88, -0.54, V(0.05, 0.08, 0.04), 0, .pi, 8, 5, Mat.coat, rgb(0.55, 0.50, 0.42))
        case .deerNeck, .stagNeck: neck(0.36, 0.27, 0.105, head: 0.27, rgb(0.05, 0.04, 0.035), 0.15); if self == .stagNeck { horn([V(0.03, 0.44, 0.24), V(0.14, 0.62, 0.16), V(0.26, 0.82, 0.18), V(0.22, 1.02, 0.28)], 0.018); horn([V(0.12, 0.58, 0.17), V(0.13, 0.68, 0.32)], 0.012); horn([V(0.23, 0.76, 0.17), V(0.32, 0.92, 0.10)], 0.012) }
        case .deerLeg: leg(0.62, 0.050, 0.019, hock: 0.03, hoof: rgb(0.03, 0.025, 0.02))
        case .dogBody: beast(0.60, 0.55, 0.165, 0.215, sag: -0.012); a.stick([V(0, 0.48, -0.32), V(0, 0.52, -0.46), V(0, 0.62, -0.54)], 0.024, 0.012, Mat.coat, T.own)
        case .dogNeck: neck(0.14, 0.16, 0.085, head: 0.21, rgb(0.03, 0.025, 0.025), 0.07, drop: 0.35)
        case .dogLeg: leg(0.34, 0.032, 0.015, hock: 0.02, hoof: rgb(0.10, 0.08, 0.06))
        case .henBody: T.flesh(&a.f, [(V(0, 0.27, -0.17), 0.015, 0.05), (V(0, 0.23, -0.10), 0.055, 0.075), (V(0, 0.20, 0), 0.078, 0.085), (V(0, 0.22, 0.08), 0.055, 0.065), (V(0, 0.25, 0.12), 0.025, 0.03)], 10) { _, _ in T.own }
        case .henNeck: T.flesh(&a.f, [(V(0, -0.02, -0.02), 0.035, 0.045), (V(0, 0.05, 0.02), 0.024, 0.026), (V(0, 0.10, 0.03), 0.022, 0.024), (V(0, 0.115, 0.055), 0.010, 0.012)], 8) { _, _ in T.own }; a.f.box(-0.004, 0.004, 0.115, 0.15, 0.0, 0.045, Mat.paint, rgb(0.45, 0.02, 0.015), bottom: true); a.stick([V(0, 0.105, 0.05), V(0, 0.095, 0.085)], 0.008, 0.002, Mat.paint, rgb(0.50, 0.30, 0.05))
        case .henLeg: a.stick([V(0, 0.02, 0), V(0, -0.13, 0.005)], 0.007, 0.005, Mat.paint, rgb(0.48, 0.30, 0.06)); for x in [Float(-0.02), 0, 0.02] { a.f.beam(V(0, -0.128, 0), V(x, -0.13, 0.04), 0.006, Mat.paint, rgb(0.48, 0.30, 0.06)) }
        }
    }
}

/// Livestock and game: how each kind is put together and coloured.
enum CityBeast: Int {
    case cattle, sheep, goat, pig, camel, deer, stag, dog, hen
    struct Build { var body, neck, fore, hind: CityTool; var neckAt: SIMD3<Float>, foreAt: SIMD3<Float>, hindAt: SIMD3<Float>; var graze: Float, stride: Float, pace: Float, size: Float; var coats: [SIMD3<Float>] }
    var build: Build {
        typealias C = SIMD3<Float>
        switch self {
        case .cattle: return Build(body: .cattleBody, neck: .cattleNeck, fore: .cattleFore, hind: .cattleHind, neckAt: C(0, 1.14, 0.72), foreAt: C(0.19, 0.80, 0.56), hindAt: C(0.19, 0.84, -0.56), graze: 0.98, stride: 1.4, pace: 0.7, size: 1, coats: [C(0.24, 0.115, 0.055), C(0.36, 0.23, 0.13), C(0.045, 0.036, 0.032), C(0.50, 0.44, 0.36), C(0.17, 0.085, 0.045)])
        case .sheep: return Build(body: .sheepBody, neck: .sheepNeck, fore: .sheepLeg, hind: .sheepLeg, neckAt: C(0, 0.60, 0.42), foreAt: C(0.11, 0.40, 0.30), hindAt: C(0.11, 0.40, -0.32), graze: 1.0, stride: 0.7, pace: 0.6, size: 1, coats: [C(0.36, 0.32, 0.25), C(0.31, 0.27, 0.20), C(0.40, 0.365, 0.30), C(0.10, 0.075, 0.055)])
        case .goat: return Build(body: .goatBody, neck: .goatNeck, fore: .goatLeg, hind: .goatLeg, neckAt: C(0, 0.60, 0.42), foreAt: C(0.09, 0.44, 0.32), hindAt: C(0.09, 0.44, -0.33), graze: 1.15, stride: 0.7, pace: 0.6, size: 1, coats: [C(0.20, 0.12, 0.07), C(0.52, 0.48, 0.41), C(0.04, 0.034, 0.03), C(0.33, 0.22, 0.13)])
        case .pig: return Build(body: .pigBody, neck: .pigNeck, fore: .pigLeg, hind: .pigLeg, neckAt: C(0, 0.46, 0.46), foreAt: C(0.12, 0.31, 0.34), hindAt: C(0.12, 0.31, -0.36), graze: 0.42, stride: 0.6, pace: 0.5, size: 1, coats: [C(0.48, 0.27, 0.21), C(0.42, 0.25, 0.20), C(0.10, 0.075, 0.06), C(0.25, 0.15, 0.10)])
        case .camel: return Build(body: .camelBody, neck: .camelNeck, fore: .camelLeg, hind: .camelLeg, neckAt: C(0, 1.42, 0.74), foreAt: C(0.18, 1.08, 0.58), hindAt: C(0.18, 1.08, -0.58), graze: 1.05, stride: 1.9, pace: 0.8, size: 1, coats: [C(0.40, 0.27, 0.15), C(0.47, 0.35, 0.22), C(0.30, 0.19, 0.10)])
        case .deer, .stag: return Build(body: .deerBody, neck: self == .stag ? .stagNeck : .deerNeck, fore: .deerLeg, hind: .deerLeg, neckAt: C(0, 0.82, 0.48), foreAt: C(0.10, 0.62, 0.38), hindAt: C(0.10, 0.62, -0.38), graze: 1.45, stride: 1.2, pace: 0.8, size: self == .stag ? 1.12 : 0.98, coats: [C(0.25, 0.14, 0.07), C(0.29, 0.17, 0.09), C(0.21, 0.125, 0.07)])
        case .dog: return Build(body: .dogBody, neck: .dogNeck, fore: .dogLeg, hind: .dogLeg, neckAt: C(0, 0.46, 0.30), foreAt: C(0.06, 0.34, 0.22), hindAt: C(0.06, 0.34, -0.23), graze: 0.35, stride: 0.75, pace: 1.0, size: 1, coats: [C(0.085, 0.055, 0.035), C(0.035, 0.030, 0.028), C(0.14, 0.095, 0.055)])
        case .hen: return Build(body: .henBody, neck: .henNeck, fore: .henLeg, hind: .henLeg, neckAt: C(0, 0.27, 0.09), foreAt: C(0.03, 0.14, 0.01), hindAt: C(0.03, 0.14, 0.01), graze: 1.7, stride: 0.22, pace: 0.4, size: 1.1, coats: [C(0.28, 0.11, 0.045), C(0.55, 0.51, 0.44), C(0.05, 0.042, 0.04), C(0.36, 0.19, 0.07)])
        }
    }
}
