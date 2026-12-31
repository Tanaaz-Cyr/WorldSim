import Foundation
import simd

/// Working boats and ships of every age, in metres with the bow along +z and the water at y = 0. Ships at their
/// moorings have their sails stowed; the ones under way have them set.
extension CityPropBuilder {
    private typealias V = SIMD3<Float>
    private static let pine = rgb(0.25, 0.165, 0.095), tar = rgb(0.085, 0.058, 0.038), oakOld = rgb(0.17, 0.115, 0.070), hemp = rgb(0.30, 0.24, 0.16), canvasC = rgb(0.56, 0.49, 0.37)

    // MARK: Pieces

    /// A sail rolled up along its yard and tied down with gaskets.
    private static func furled(_ f: inout CityForge, y: Float, z: Float, w: Float, r: Float, _ col: V, yard: Float = 0.16) {
        f.beam(V(-w / 2, y, z), V(w / 2, y, z), yard, Mat.timber, pine)
        let n = 10; func ring(_ i: Int) -> [V] { let t = Float(i) / Float(n), x = (t - 0.5) * w * 0.92, k = r * (0.30 + 0.70 * sinf(.pi * min(0.94, max(0.06, t)))) * (i % 2 == 0 ? 0.86 : 1.08); return (0..<8).map { let a = Float($0) / 8 * 2 * .pi; return V(x, y - yard * 0.5 - k * 0.72 + sinf(a) * k * 0.85, z + 0.10 + cosf(a) * k) } }
        f.loft((0...n).map(ring), { _, _ in (Mat.linen, col) }, caps: false)
    }
    private static func setSail(_ f: inout CityForge, top: Float, z: Float, w: Float, drop: Float, belly: Float, _ col: V, stripe: V? = nil) {
        f.beam(V(-w * 0.54, top, z), V(w * 0.54, top, z), 0.14 + w * 0.008, Mat.timber, pine); let s0 = f.out.count
        cloth(&f, 12, 9, Mat.linen, col) { u, v in V((u - 0.5) * w * (1 - v * 0.05), top - 0.1 - v * drop + 0.25 * v * abs(u - 0.5), z + 0.12 + sinf(.pi * u) * sinf(.pi * (0.15 + 0.75 * v)) * belly) }
        if let s = stripe { for i in stride(from: s0, to: f.out.count, by: 6) where ((i - s0) / 12 / 9) % 2 == 1 { for k in i..<min(i + 6, f.out.count) { f.out[k].color = SIMD4(s, 0) } } }
    }
    /// Mast with its stays and shrouds.
    private static func spar(_ f: inout CityForge, z: Float, y0: Float, h: Float, r: Float, side: Float, aft: Float, fore: Float, rail: Float) {
        f.cylinder(0, z, y0, h, r, r * 0.45, 10, Mat.timber, pine); let t = max(0.02, r * 0.16)
        for sg in [Float(-1), 1] { for k in 0..<3 { f.beam(V(0, h * 0.94, z), V(sg * side, rail, z - 0.4 - Float(k) * side * 0.32), t, Mat.linen, hemp * 0.6) } }
        f.beam(V(0, h * 0.97, z), V(0, rail + 0.6, fore), t, Mat.linen, hemp * 0.6); f.beam(V(0, h * 0.97, z), V(0, rail + 0.6, aft), t, Mat.linen, hemp * 0.6)
    }
    private static func ribs(_ f: inout CityForge, _ h: Hull, _ n: Int, _ t: Float, _ col: V) {
        for i in 0..<n { let q = 0.10 + 0.80 * Float(i) / Float(n - 1), b0 = h.inside(q, h.deckY(q)) - 0.03, b = h.inside(q, h.top(q)) - 0.02; for sg in [Float(-1), 1] { f.beam(V(sg * b0, h.deckY(q), h.z(q)), V(sg * b, h.top(q) - 0.02, h.z(q)), t, Mat.timber, col) } }
    }
    /// A curved stem or stern post through a few points.
    private static func post(_ f: inout CityForge, _ p: [V], _ t0: Float, _ t1: Float, _ col: V) {
        for i in 1..<p.count { f.beam(p[i - 1], p[i], t0 + (t1 - t0) * Float(i) / Float(p.count), Mat.timber, col) }
    }
    private static func bales(_ f: inout CityForge, _ y: Float, _ zs: [Float], _ w: Float) {
        for (i, z) in zs.enumerated() { let sg: Float = i % 2 == 0 ? 1 : -1; f.dome(sg * w * 0.42, y, z, V(w * 0.46, 0.55, 0.75), 0, 1.6, 10, 4, Mat.linen, [rgb(0.26, 0.20, 0.12), rgb(0.34, 0.27, 0.17), rgb(0.19, 0.14, 0.09)][i % 3]); f.box(-sg * w * 0.5 - 0.4, -sg * w * 0.5 + 0.4, y, y + 0.7, z - 0.4, z + 0.4, Mat.planks, pine * 0.9) }
    }

    // MARK: Boats and ships

    static func rowboat(_ f: inout CityForge) {
        let h = Hull(L: 5.0, beam: 1.6, keel: 0.25, sheer: 0.50, bowRise: 0.34, sternRise: 0.14, deck: 0.10, stern: 0.55, wall: 0.045)
        hull(&f, h, bottom: (Mat.weathered, tar), side: (Mat.planks, pine), strake: (Mat.timber, oakOld), inner: (Mat.weathered, pine * 0.75), deck: (Mat.planks, pine * 0.7)); ribs(&f, h, 9, 0.045, oakOld)
        for t in [Float(0.18), 0.42, 0.66] { let b = h.inside(t, 0.38), z = h.z(t); f.box(-b, b, 0.36, 0.40, z - 0.12, z + 0.12, Mat.planks, pine * 1.2, bottom: true) }
        for sg in [Float(-1), 1] { f.beam(V(sg * 0.35, 0.44, 1.5), V(sg * 0.5, 0.46, -1.6), 0.045, Mat.timber, pine * 1.4); f.box(sg * 0.5 - 0.07, sg * 0.5 + 0.07, 0.44, 0.47, -2.05, -1.55, Mat.timber, pine * 1.4, bottom: true) }
    }
    /// Open fishing and trading boat with its sail stowed.
    static func workBoat(_ f: inout CityForge) {
        let h = Hull(L: 8.4, beam: 2.5, keel: 0.45, sheer: 0.78, bowRise: 0.85, sternRise: 0.45, deck: 0.22, stern: 0.45, wall: 0.07)
        hull(&f, h, bottom: (Mat.weathered, tar), side: (Mat.planks, pine * 0.92), strake: (Mat.timber, tar * 1.4), inner: (Mat.weathered, pine * 0.8), deck: (Mat.planks, pine * 0.75)); ribs(&f, h, 12, 0.06, tar * 1.4)
        for t in [Float(0.20), 0.36, 0.66, 0.80] { let b = h.inside(t, 0.60), z = h.z(t); f.box(-b, b, 0.58, 0.64, z - 0.13, z + 0.13, Mat.planks, pine * 1.1, bottom: true) }
        post(&f, [V(0, 0.4, 4.0), V(0, 1.5, 4.25), V(0, 2.1, 4.30)], 0.14, 0.10, tar * 1.5); post(&f, [V(0, 0.3, -4.1), V(0, 1.7, -4.3)], 0.14, 0.12, tar * 1.5)
        spar(&f, z: 0.55, y0: 0.2, h: 6.6, r: 0.10, side: 1.15, aft: -4.0, fore: 4.1, rail: 0.85); furled(&f, y: 3.4, z: 0.75, w: 4.2, r: 0.20, canvasC * 0.9, yard: 0.10)
        f.dome(0.1, 0.24, -1.7, V(0.65, 0.35, 0.55), 0, 1.6, 12, 5, Mat.linen, rgb(0.13, 0.10, 0.065)); for (x, z) in [(Float(0.5), Float(1.7)), (-0.45, 2.0)] { f.cylinder(x, z, 0.22, 0.58, 0.20, 0.26, 12, Mat.thatch, rgb(0.36, 0.26, 0.13), cap: Mat.metal, capCol: rgb(0.32, 0.34, 0.36)) }
        f.beam(V(0.55, 1.45, -3.7), V(0.95, -0.4, -4.45), 0.10, Mat.timber, pine)
    }
    /// Long, low, clinker-built, with a high curled prow and stern and shields along the rail.
    static func longship(_ f: inout CityForge) {
        let h = Hull(L: 21, beam: 4.3, keel: 0.7, sheer: 1.05, bowRise: 1.35, sternRise: 1.30, deck: 0.45, stern: 0.10, wall: 0.08)
        hull(&f, h, bottom: (Mat.weathered, tar), side: (Mat.planks, pine), strake: (Mat.timber, tar * 1.5), inner: (Mat.weathered, pine * 0.75), deck: (Mat.planks, pine * 0.85)); ribs(&f, h, 18, 0.09, tar * 1.5)
        for sg in [Float(-1), 1] { let z = sg * 10.2; post(&f, (0...9).map { k in let a = Float(k) / 9; return a < 0.55 ? V(0, 1.7 + a * 3.6, z + sg * (0.55 * sinf(a * 2.6))) : { let b = (a - 0.55) / 0.45 * 4.6; return V(0, 3.68 + 0.42 * sinf(b), z + sg * (0.55 - 0.42 + 0.42 * cosf(b))) }() }, 0.30, 0.13, oakOld)
            for i in 0..<11 { let t = 0.20 + Float(i) * 0.058, b = h.half(t) + 0.05, y = h.top(t) + 0.02, zz = h.z(t), c = [rgb(0.36, 0.05, 0.03), rgb(0.48, 0.38, 0.16), rgb(0.05, 0.07, 0.09), rgb(0.42, 0.38, 0.30)][i % 4]
                f.dome(sg * b, y, zz, V(0.07, 0.43, 0.43), 0, .pi, 14, 6, Mat.planks, c); f.dome(sg * (b + 0.05), y, zz, V(0.09, 0.11, 0.11), 0, .pi, 8, 5, Mat.metal, rgb(0.24, 0.23, 0.22)) }
            for i in 0..<5 { f.beam(V(sg * (0.55 + 0.06 * Float(i)), 0.62 + 0.05 * Float(i % 2), 4.4), V(sg * (0.65 + 0.06 * Float(i)), 0.62, -4.6), 0.06, Mat.timber, pine * 1.4) } }
        for i in 0..<9 { let t = 0.18 + Float(i) * 0.08, b = h.inside(t, 0.85), z = h.z(t); f.box(-b, b, 0.82, 0.88, z - 0.14, z + 0.14, Mat.planks, pine * 1.1, bottom: true) }
        spar(&f, z: 0.4, y0: 0.4, h: 9.6, r: 0.16, side: 2.0, aft: -9.6, fore: 9.6, rail: 1.2); furled(&f, y: 4.2, z: 0.7, w: 8.0, r: 0.30, rgb(0.40, 0.075, 0.045), yard: 0.15)
        f.beam(V(1.55, 2.2, -8.4), V(1.75, -0.7, -8.9), 0.16, Mat.timber, pine)
    }
    /// Round-bellied Mediterranean trader with a swan-necked stern.
    static func merchantman(_ f: inout CityForge) {
        let h = Hull(L: 20, beam: 6.2, keel: 1.1, sheer: 2.1, bowRise: 1.0, sternRise: 1.5, deck: 1.6, stern: 0.55, wall: 0.13)
        hull(&f, h, bottom: (Mat.weathered, tar), side: (Mat.planks, pine), strake: (Mat.paint, rgb(0.34, 0.06, 0.035)), inner: (Mat.weathered, pine * 0.8), deck: (Mat.planks, pine * 1.05))
        for sg in [Float(-1), 1] { for y in [Float(0.95), 1.45] { for i in 0..<20 { func p(_ j: Int) -> V { let t = 0.04 + Float(j) / 20 * 0.90; return V(sg * (h.half(t) * (0.88 + y * 0.05) + 0.05), y + (h.top(t) - h.sheer) * 0.7, h.z(t)) }; f.beam(p(i), p(i + 1), 0.15, Mat.timber, oakOld) } }; f.beam(V(sg * 2.3, 2.7, -8.0), V(sg * 3.0, -0.6, -9.6), 0.24, Mat.timber, pine) }
        post(&f, [V(0, 2.6, -9.7), V(0, 4.4, -10.5), V(0, 5.6, -10.4), V(0, 6.0, -9.7), V(0, 5.6, -9.2), V(0, 5.0, -9.4)], 0.34, 0.14, rgb(0.42, 0.30, 0.12)); post(&f, [V(0, 1.6, 9.8), V(0, 3.9, 10.5)], 0.32, 0.22, oakOld)
        f.box(-1.7, 1.7, 1.9, 3.5, -7.6, -4.9, Mat.planks, pine * 0.9); f.gable(3.4, 2.7, 3.5, 0.6, over: 0.2, alongX: true, Mat.planks, pine * 0.7, wall: Mat.planks, wallCol: pine, seed: 0.3, cz: -6.25); f.box(-1.3, 1.3, 1.7, 2.1, -2.2, 1.0, Mat.weathered, pine * 0.6)
        for i in 0..<14 { let x = -1.4 + Float(i % 5) * 0.62, z = 2.4 + Float(i / 5) * 0.62; f.cylinder(x, z, 1.7, 2.3, 0.10, 0.22, 9, Mat.clay, rgb(0.36, 0.19, 0.10)); f.cylinder(x, z, 2.3, 2.65, 0.19, 0.07, 9, Mat.clay, rgb(0.36, 0.19, 0.10)) }
        spar(&f, z: 0.9, y0: 1.5, h: 13.5, r: 0.24, side: 2.9, aft: -9.0, fore: 9.4, rail: 2.3); furled(&f, y: 10.2, z: 1.3, w: 11, r: 0.36, canvasC, yard: 0.22); f.beam(V(0, 2.8, 8.0), V(0, 6.0, 12.5), 0.20, Mat.timber, pine); furled(&f, y: 5.2, z: 11.6, w: 3.6, r: 0.16, canvasC, yard: 0.12)
    }
    static func cogShip(_ f: inout CityForge, sailing: Bool) {
        let h = Hull(L: 22, beam: 6.8, keel: 1.2, sheer: 2.8, bowRise: 1.2, sternRise: 1.2, deck: 2.1, stern: 0.72, wall: 0.15), wood = rgb(0.20, 0.135, 0.080)
        hull(&f, h, bottom: (Mat.weathered, tar), side: (Mat.planks, wood), strake: (Mat.timber, tar * 1.4), inner: (Mat.weathered, wood * 0.8), deck: (Mat.planks, wood * 1.1))
        for sg in [Float(-1), 1] { for k in 0..<5 { let y = 0.5 + Float(k) * 0.45; for i in 0..<18 { func p(_ j: Int) -> V { let t = 0.03 + Float(j) / 18 * 0.93; return V(sg * (h.half(t) * (0.90 + y * 0.035) + 0.02), y + (h.top(t) - h.sheer) * y / 2.8, h.z(t)) }; f.beam(p(i), p(i + 1), 0.07, Mat.timber, wood * 0.7) } } }
        for (z0, z1, w, y) in [(Float(-10.6), Float(-5.6), Float(2.7), Float(5.0)), (7.0, 10.6, 1.8, 5.1)] {      // castles
            f.box(-w, w, y - 0.22, y, z0, z1, Mat.planks, wood, bottom: true)
            for sg in [Float(-1), 1] { for z in [z0 + 0.3, (z0 + z1) / 2, z1 - 0.3] { f.beam(V(sg * w * 0.9, 2.4, z), V(sg * w * 0.9, y, z), 0.2, Mat.timber, wood * 0.8) }; f.box(min(sg * w, sg * (w - 0.1)), max(sg * w, sg * (w - 0.1)), y + 0.25, y + 0.9, z0, z1, Mat.planks, wood * 1.15) }
            for z in [z0, z1 - 0.1] { f.box(-w, w, y + 0.25, y + 0.9, z, z + 0.1, Mat.planks, wood * 1.15) }
            for i in 0..<Int(w * 2 / 0.9) { let x = -w + 0.2 + Float(i) * 0.9; f.box(x, x + 0.45, y + 0.9, y + 1.25, z1 - 0.1, z1, Mat.planks, wood * 1.15); f.box(x, x + 0.45, y + 0.9, y + 1.25, z0, z0 + 0.1, Mat.planks, wood * 1.15) } }
        spar(&f, z: 0, y0: 2.0, h: 16, r: 0.30, side: 3.2, aft: -9.6, fore: 9.8, rail: 3.0); f.cylinder(0, 0, 14.0, 15.1, 0.50, 0.72, 10, Mat.planks, wood); f.box(-0.02, 0.02, 15.7, 16.5, -2.0, 0, Mat.linen, own)
        if sailing { setSail(&f, top: 13.4, z: 0.4, w: 10.4, drop: 8.8, belly: 2.1, canvasC, stripe: own) } else { furled(&f, y: 8.6, z: 0.5, w: 10.4, r: 0.42, canvasC, yard: 0.24); bales(&f, 2.1, [-3.4, -1.9, 2.2, 3.9], 2.6) }
        f.box(-0.12, 0.12, -1.0, 3.2, -11.6, -10.8, Mat.timber, wood * 0.8)
    }
    /// Three-masted ship: high-castled when `old`, long and low later.
    static func tallShip(_ f: inout CityForge, old: Bool, sailing: Bool) {
        let L: Float = old ? 31 : 46, B: Float = old ? 8.6 : 9.2, S: Float = old ? 4.2 : 4.4, wood = old ? rgb(0.19, 0.115, 0.062) : rgb(0.030, 0.030, 0.032), deckC = rgb(0.36, 0.27, 0.16)
        let h = Hull(L: L, beam: B, keel: 1.9, sheer: S, bowRise: old ? 1.6 : 1.3, sternRise: old ? 3.0 : 0.9, deck: S - 0.8, stern: old ? 0.62 : 0.55, wall: 0.2)
        hull(&f, h, bottom: (Mat.weathered, old ? tar : rgb(0.20, 0.105, 0.055)), side: (Mat.planks, wood), strake: (Mat.paint, old ? rgb(0.40, 0.25, 0.08) : rgb(0.52, 0.49, 0.42)), inner: (Mat.planks, rgb(0.30, 0.20, 0.12)), deck: (Mat.planks, deckC))
        for sg in [Float(-1), 1] { for y in old ? [Float(1.4), 2.4, 3.3] : [Float(3.4)] { for i in 0..<24 { func p(_ j: Int) -> V { let t = 0.03 + Float(j) / 24 * 0.93; return V(sg * (h.half(t) * (0.90 + y * 0.024) + 0.05), y + (h.top(t) - S) * y / S, h.z(t)) }; f.beam(p(i), p(i + 1), old ? 0.20 : 0.34, old ? Mat.timber : Mat.paint, old ? tar * 1.6 : rgb(0.50, 0.47, 0.40)) } } }
        let zs = h.z(0.02)
        if old {      // stepped sterncastle with a galleried transom, and a forecastle over the bow
            f.box(-2.9, 2.9, 4.0, 7.2, zs, zs + 6.6, Mat.planks, wood * 1.15); f.box(-3.0, 3.0, 7.2, 7.45, zs - 0.2, zs + 6.8, Mat.planks, deckC, bottom: true); f.box(-2.4, 2.4, 7.4, 9.2, zs, zs + 3.4, Mat.planks, wood * 1.25); f.box(-2.5, 2.5, 9.2, 9.4, zs - 0.2, zs + 3.6, Mat.planks, deckC, bottom: true)
            for y in [Float(5.0), 7.9] { for i in 0..<4 { let x = -1.95 + Float(i) * 1.05; f.box(x, x + 0.75, y, y + 0.95, zs - 0.06, zs, Mat.glass, rgb(0.8, 0.55, 0.25), e: 1.0) } }; f.box(-3.0, 3.0, 4.5, 4.75, zs - 0.12, zs, Mat.paint, rgb(0.50, 0.33, 0.10)); f.box(-3.0, 3.0, 6.7, 6.95, zs - 0.12, zs, Mat.paint, rgb(0.50, 0.33, 0.10))
            for sg in [Float(-1), 1] { rail(&f, stride(from: Float(0), through: 6.4, by: 0.8).map { V(sg * 2.9, 7.45, zs + $0) }, 0.8, wood * 1.4) }
            let zb = h.z(0.80); f.box(-2.6, 2.6, 4.6, 6.6, zb, zb + 3.6, Mat.planks, wood * 1.15); f.box(-2.7, 2.7, 6.6, 6.8, zb - 0.2, zb + 4.2, Mat.planks, deckC, bottom: true)
        } else { f.box(-1.8, 1.8, S - 0.8, S + 1.5, -L * 0.30, -L * 0.17, Mat.planks, rgb(0.56, 0.54, 0.48)); f.box(-1.9, 1.9, S + 1.5, S + 1.6, -L * 0.305, -L * 0.165, Mat.planks, deckC, bottom: true); f.box(-1.4, 1.4, S - 0.8, S + 1.3, L * 0.16, L * 0.24, Mat.planks, rgb(0.56, 0.54, 0.48)) }
        for z in [-L * 0.08, L * 0.09] { f.box(-1.3, 1.3, S - 0.8, S - 0.35, z - 1.3, z + 1.3, Mat.weathered, rgb(0.16, 0.12, 0.08)) }
        let bow = h.z(0.97); f.beam(V(0, S + 1.0, bow - 2), V(0, S + (old ? 5.4 : 3.6), bow + L * 0.20), 0.36, Mat.timber, pine); let can = old ? canvasC : rgb(0.62, 0.59, 0.51)
        for (m, z, k) in [(0, L * 0.27, Float(old ? 0.82 : 0.95)), (1, -L * 0.03, 1.05), (2, -L * 0.31, 0.78)] {
            let H = L * (old ? 0.80 : 0.86) * k, y0 = S - 0.8, w = B * (old ? 1.55 : 1.95) * k
            spar(&f, z: z, y0: y0, h: H, r: 0.33 * k, side: B * 0.46, aft: max(z - L * 0.24, -L * 0.48), fore: min(z + L * 0.25, bow + 2), rail: S + 0.3)
            if m == 2, old { f.beam(V(0, y0 + 5.2, z + 4.6), V(0, H * 0.92, z - 4.4), 0.2, Mat.timber, pine); if sailing { cloth(&f, 8, 8, Mat.linen, can) { u, v in let a = V(0.05, y0 + 5.2, z + 4.6), b = V(0.05, H * 0.92, z - 4.4), c = V(1.3, y0 + 4.8, z - 5.4); let e = a + (b - a) * v; return e + (c - e) * u * (1 - v * 0.0) + V(sinf(.pi * u) * 0.5, 0, 0) } }; continue }
            for (j, t) in (old ? [Float(0.60), 0.90] : [Float(0.40), 0.60, 0.78, 0.92]).enumerated() { let q = 1 - Float(j) * (old ? 0.34 : 0.19), y = y0 + (H - y0) * t, prev = old ? [Float(0.20), 0.62][j] : [Float(0.13), 0.42, 0.62, 0.80][j]
                if sailing { setSail(&f, top: y, z: z + 0.42, w: w * q, drop: (H - y0) * (t - prev), belly: 1.9 * q, can) } else { furled(&f, y: y, z: z + 0.42, w: w * q, r: 0.30 * q, can, yard: 0.22 * q) } }
            if old || m == 1 { f.box(-0.02, 0.02, H + 0.1, H + 0.9, z - 2.2, z, Mat.linen, own); f.cylinder(0, z, H - 0.5, H + 1.0, 0.06, 0.04, 6, Mat.timber, pine) }
        }
    }
    static func steamer(_ f: inout CityForge) {
        let L: Float = 62, S: Float = 4.6, h = Hull(L: L, beam: 9.6, keel: 2.2, sheer: S, bowRise: 1.6, sternRise: 0.9, deck: S - 0.9, stern: 0.6, wall: 0.18), white = rgb(0.60, 0.59, 0.55), deckC = rgb(0.32, 0.24, 0.15)
        hull(&f, h, bottom: (Mat.paint, rgb(0.22, 0.045, 0.03)), side: (Mat.paint, rgb(0.030, 0.031, 0.034)), strake: (Mat.paint, white), inner: (Mat.metalPlate, rgb(0.28, 0.27, 0.25)), deck: (Mat.planks, deckC))
        f.box(-3.6, 3.6, S - 0.9, S + 1.7, -9, 8.5, Mat.paint, white); f.box(-4.1, 4.1, S + 1.7, S + 1.9, -9.6, 9.1, Mat.planks, deckC, bottom: true); f.box(-2.6, 2.6, S + 1.9, S + 4.2, 3.2, 7.4, Mat.paint, white); f.box(-4.2, 4.2, S + 4.2, S + 4.4, 2.6, 8.2, Mat.planks, deckC, bottom: true); f.box(-1.9, 1.9, S + 4.4, S + 6.5, 4.4, 7.2, Mat.planks, rgb(0.24, 0.13, 0.06)); f.box(-1.92, 1.92, S + 5.3, S + 6.1, 7.18, 7.24, Mat.glass, glassCol, e: 0.8)
        for sg in [Float(-1), 1] { for i in 0..<9 { let z = -8 + Float(i) * 1.9; f.dome(sg * 3.62, S + 0.7, z, V(0.05, 0.22, 0.22), 0, .pi, 10, 5, Mat.glass, rgb(0.9, 0.65, 0.3), e: 1.0) }; rail(&f, stride(from: Float(-9.4), through: 9.0, by: 1.5).map { V(sg * 4.05, S + 1.9, $0) }, 1.0, white)
            for z in [Float(-6.5), -2.4] { f.dome(sg * 3.3, S + 3.0, z, V(0.62, 0.42, 1.9), 0, .pi, 12, 6, Mat.paint, white); f.beam(V(sg * 3.7, S + 1.9, z - 1.4), V(sg * 3.2, S + 4.1, z - 1.4), 0.10, Mat.paint, white); f.beam(V(sg * 3.7, S + 1.9, z + 1.4), V(sg * 3.2, S + 4.1, z + 1.4), 0.10, Mat.paint, white) } }
        f.cylinder(0, -0.6, S + 1.8, S + 11.5, 1.25, 1.18, 20, Mat.paint, own); f.cylinder(0, -0.6, S + 9.9, S + 11.6, 1.28, 1.24, 20, Mat.paint, dark, cap: Mat.paint, capCol: rgb(0.01, 0.01, 0.01))
        for z in [Float(19), -19.5] { f.cylinder(0, z, S - 0.9, S + 13.5, 0.30, 0.16, 10, Mat.paint, rgb(0.34, 0.22, 0.09)); for d in [Float(-1), 1] { let b = z + d * 8.5; f.beam(V(0, S + 1.2, z + d * 0.4), V(d * 1.2, S + 9.0, b), 0.20, Mat.paint, rgb(0.34, 0.22, 0.09)); f.beam(V(0, S + 13, z), V(d * 1.2, S + 9.0, b), 0.05, Mat.metal, dark); f.box(-2.1, 2.1, S - 0.9, S - 0.1, z + d * 5.2 - 2.4, z + d * 5.2 + 2.4, Mat.metalPlate, rgb(0.13, 0.12, 0.11), top: Mat.linen, topCol: rgb(0.16, 0.155, 0.13)) }; for sg in [Float(-1), 1] { f.beam(V(0, S + 13, z), V(sg * 4.0, S, z - 1.4), 0.05, Mat.metal, dark) } }
        for sg in [Float(-1), 1] { rail(&f, stride(from: Float(0.72), through: 0.97, by: 0.05).map { t in V(sg * max(0.05, h.half(t) - 0.15), h.top(t), h.z(t)) }, 1.0, white) }
        f.box(-0.02, 0.02, S + 3.0, S + 4.6, -L / 2 - 1.0, -L / 2 + 1.4, Mat.linen, own); f.cylinder(0, -L / 2 + 1.4, S, S + 4.8, 0.06, 0.04, 6, Mat.metal, white)
    }
    static func tug(_ f: inout CityForge) {
        let h = Hull(L: 21, beam: 7.4, keel: 1.4, sheer: 1.9, bowRise: 1.9, sternRise: 0.1, deck: 1.4, stern: 0.86, wall: 0.2)
        hull(&f, h, bottom: (Mat.paint, rgb(0.20, 0.035, 0.025)), side: (Mat.paint, own), strake: (Mat.paint, rgb(0.02, 0.02, 0.022)), inner: (Mat.paint, rgb(0.30, 0.31, 0.31)), deck: (Mat.metalPlate, rgb(0.10, 0.16, 0.12)))
        f.box(-2.4, 2.4, 1.4, 4.2, -2.6, 5.6, Mat.paint, offWhite); f.box(-2.6, 2.6, 4.2, 4.35, -3.2, 6.0, Mat.paint, rgb(0.55, 0.22, 0.03), bottom: true); f.box(-1.9, 1.9, 4.35, 5.2, 0.6, 4.6, Mat.paint, offWhite); f.box(-1.85, 1.85, 5.2, 6.4, 0.65, 4.55, Mat.glass, glassCol, e: 0.6); f.box(-2.1, 2.1, 6.4, 6.6, 0.3, 4.9, Mat.paint, offWhite, bottom: true)
        for sg in [Float(-1), 1] { f.cylinder(sg * 1.6, -1.8, 4.3, 7.4, 0.42, 0.38, 12, Mat.paint, rgb(0.55, 0.22, 0.03), cap: Mat.paint, capCol: dark); for i in 0..<7 { let t = 0.16 + Float(i) * 0.11; f.dome(sg * (h.half(t) + 0.06), h.top(t) - 0.55, h.z(t), V(0.20, 0.46, 0.46), 0, .pi, 10, 6, Mat.paint, rubber) }; rail(&f, stride(from: Float(-2.4), through: 5.4, by: 1.3).map { V(sg * 2.4, 4.35, $0) }, 0.9, offWhite) }
        f.cylinder(0, 2.0, 6.6, 11.0, 0.10, 0.05, 8, Mat.paint, offWhite); f.box(-0.9, 0.9, 8.4, 8.6, 1.9, 2.1, Mat.paint, offWhite); f.box(-0.9, 0.9, 1.4, 2.6, -5.4, -4.2, Mat.metal, rgb(0.24, 0.22, 0.20)); f.cylinder(0, 9.4, 2.9, 3.6, 0.5, 0.5, 10, Mat.paint, rubber)
    }
    private static let boxes = [rgb(0.36, 0.045, 0.03), rgb(0.03, 0.12, 0.28), rgb(0.44, 0.17, 0.03), rgb(0.05, 0.20, 0.11), rgb(0.42, 0.42, 0.40), rgb(0.22, 0.10, 0.05), rgb(0.05, 0.26, 0.30), rgb(0.46, 0.34, 0.05)]
    /// One freight container, 12.2 m along z, with ribbed sides and door bars.
    static func container(_ f: inout CityForge, _ x: Float, _ y: Float, _ z: Float, _ k: Int, detail: Bool = true) {
        let c = boxes[((k % boxes.count) + boxes.count) % boxes.count] * (0.85 + 0.05 * Float(k % 5)); f.box(x - 1.2, x + 1.2, y, y + 2.55, z - 6.05, z + 6.05, Mat.iron, c, top: Mat.metalPlate, topCol: c * 0.8); guard detail else { return }
        for ex in [x - 1.21, x + 1.15] { for ez in [z - 6.08, z + 5.98] { f.box(ex, ex + 0.08, y, y + 2.58, ez, ez + 0.1, Mat.paint, c * 0.7) } }; for dx in [Float(-0.7), -0.25, 0.25, 0.7] { f.box(x + dx - 0.03, x + dx + 0.03, y + 0.1, y + 2.45, z + 6.05, z + 6.11, Mat.metal, rgb(0.4, 0.4, 0.4)) }
    }
    static func boxShip(_ f: inout CityForge) {
        let L: Float = 172, B: Float = 27, S: Float = 11, h = Hull(L: L, beam: B, keel: 6, sheer: S, bowRise: 4.0, sternRise: 0.2, deck: S - 0.1, stern: 0.93, wall: 0.4)
        hull(&f, h, bottom: (Mat.paint, rgb(0.24, 0.045, 0.03)), side: (Mat.paint, own), strake: (Mat.paint, own), inner: (Mat.paint, rgb(0.28, 0.29, 0.29)), deck: (Mat.paint, rgb(0.17, 0.07, 0.05)))
        let z0: Float = -L * 0.36; f.box(-11.5, 11.5, S, S + 23, z0, z0 + 11, Mat.paint, offWhite)      // bridge and quarters
        for k in 0..<7 { let y = S + 2.0 + Float(k) * 3.0; f.box(-11.56, 11.56, y, y + 0.9, z0 + 0.9, z0 + 10.1, Mat.glass, glassCol, e: 0.5); for i in 0..<9 { let x = -10 + Float(i) * 2.5; f.box(x - 0.5, x + 0.5, y, y + 0.9, z0 + 10.98, z0 + 11.05, Mat.glass, glassCol, e: 0.7) } }
        f.box(-13.6, 13.6, S + 23, S + 23.4, z0 + 1, z0 + 11.8, Mat.paint, offWhite, bottom: true); f.box(-9, 9, S + 23.4, S + 26.2, z0 + 3, z0 + 11, Mat.glass, glassCol, e: 0.5); f.box(-9.5, 9.5, S + 26.2, S + 26.6, z0 + 2.4, z0 + 11.6, Mat.paint, offWhite, bottom: true); f.cylinder(0, z0 + 6, S + 26.6, S + 35, 0.4, 0.15, 8, Mat.paint, offWhite); f.box(-2.6, 2.6, S + 23.9, S + 24.8, z0 + 5.5, z0 + 6.3, Mat.paint, offWhite)
        f.box(-3.4, 3.4, S, S + 26, z0 - 9, z0 - 3, Mat.paint, own); f.box(-3.5, 3.5, S + 22.5, S + 26.4, z0 - 9.1, z0 - 2.9, Mat.paint, dark); f.dome(9.5, S + 9, z0 + 1, V(1.3, 1.3, 3.2), 0, .pi, 10, 6, Mat.paint, rgb(0.55, 0.18, 0.02))
        var k = 3; for bay in 0..<9 { let z = z0 + 19 + Float(bay) * 12.7, t = z / L + 0.5, n = max(3, Int((h.half(min(0.98, t + 0.03)) * 2 - 1) / 2.5)), rows = min(10, n); for r in 0..<rows { let x = (Float(r) - Float(rows - 1) / 2) * 2.5; k = (k * 7 + r * 3 + bay + 5) % 97; let tall = 3 + (k % 3) - (bay == 8 ? 1 : 0); for y in 0..<tall { container(&f, x, S + 0.9 + Float(y) * 2.62, z, k + y * 5 + r, detail: r == 0 || r == rows - 1) } }
            f.box(-B / 2 + 0.6, B / 2 - 0.6, S, S + 0.9, z - 6.2, z + 6.2, Mat.metalPlate, rgb(0.17, 0.07, 0.05)); f.box(-B / 2 * min(1, h.half(t) / (B / 2)) + 0.4, B / 2 * min(1, h.half(t) / (B / 2)) - 0.4, S, S + 8.4, z + 6.2, z + 6.45, Mat.metal, rgb(0.24, 0.24, 0.24)) }
        f.cylinder(0, L * 0.45, S + 2, S + 14, 0.35, 0.2, 8, Mat.paint, offWhite)
    }
    static func liner(_ f: inout CityForge) {
        let L: Float = 150, B: Float = 22, S: Float = 9, h = Hull(L: L, beam: B, keel: 5, sheer: S, bowRise: 3.2, sternRise: 0.4, deck: S - 0.1, stern: 0.80, wall: 0.3), w = rgb(0.72, 0.72, 0.71)
        hull(&f, h, bottom: (Mat.paint, rgb(0.03, 0.05, 0.10)), side: (Mat.car, w), strake: (Mat.paint, own), inner: (Mat.paint, w), deck: (Mat.planks, rgb(0.34, 0.26, 0.17)))
        for k in 0..<7 { let y = S + Float(k) * 2.9, a = -L * 0.44 + Float(k) * 2.6, b = L * 0.30 - Float(k) * 3.6, W = B / 2 - 0.5 - Float(k / 3) * 0.8
            let c: Float = 5; f.loft([a, b - c * 2, b - c, b].enumerated().map { i, z in let q = W * [Float(1), 1, 0.86, 0.45][i]; return [V(-q, y, z), V(q, y, z), V(q, y + 2.55, z), V(-q, y + 2.55, z)] }, { _, _ in (Mat.paint, w) }); f.box(-W - 0.45, W + 0.45, y + 2.55, y + 2.8, a, b - c * 2, Mat.paint, w, bottom: true)
            for sg in [Float(-1), 1] { var z = a + 1.5; while z < b - c * 2 - 2 { f.box(min(sg * W, sg * (W + 0.05)), max(sg * W, sg * (W + 0.05)), y + 0.5, y + 2.2, z, z + 2.0, Mat.glass, rgb(0.10, 0.14, 0.17), e: 0.8); f.box(min(sg * W, sg * (W + 0.45)), max(sg * W, sg * (W + 0.45)), y, y + 1.0, z + 2.15, z + 2.3, Mat.paint, w); z += 2.6 } } }
        let top = S + 7 * 2.9; f.box(-8, 8, top - 3, top - 0.6, L * 0.30 - 26, L * 0.30 - 22.5, Mat.glass, glassCol, e: 0.5)
        f.loft([(top - 0.3, Float(4.4), Float(-30)), (top + 4, 3.8, -32), (top + 9, 3.0, -35)].map { y, r, z in (0..<16).map { let a = Float($0) / 16 * 2 * .pi; return V(cosf(a) * r * 0.75, y, z + sinf(a) * r * 1.3) } }, { i, _ in (Mat.paint, i == 0 ? own : own) }); f.cylinder(0, 8, top, top + 7, 0.4, 0.2, 8, Mat.paint, w)
        for sg in [Float(-1), 1] { for i in 0..<8 { f.dome(sg * (B / 2 + 0.2), S + 4.6, -L * 0.30 + Float(i) * 10, V(1.2, 1.2, 3.6), 0, .pi, 10, 6, Mat.paint, rgb(0.55, 0.20, 0.03)) } }; f.box(-5, 5, top - 0.2, top + 0.15, -20, -6, Mat.glass, rgb(0.02, 0.22, 0.30))
    }
    static func barge(_ f: inout CityForge) {
        let L: Float = 48, B: Float = 6.8, h = Hull(L: L, beam: B, keel: 1.0, sheer: 1.7, bowRise: 0.7, sternRise: 0.2, deck: 1.5, stern: 0.9, wall: 0.2)
        hull(&f, h, bottom: (Mat.paint, rgb(0.10, 0.03, 0.025)), side: (Mat.paint, own), strake: (Mat.paint, rgb(0.03, 0.03, 0.03)), inner: (Mat.metalPlate, rgb(0.2, 0.2, 0.2)), deck: (Mat.metalPlate, rgb(0.13, 0.12, 0.11)))
        f.box(-2.7, 2.7, 1.5, 2.5, -13, 18, Mat.metalPlate, rgb(0.15, 0.14, 0.13)); for i in 0..<7 { f.dome(Float(i % 2) * 0.8 - 0.4, 2.0, -11 + Float(i) * 4.4, V(2.2, 1.5 + 0.3 * Float(i % 3), 2.9), 0, 1.6, 14, 5, Mat.gravel, rgb(0.20, 0.17, 0.13)) }
        f.box(-2.4, 2.4, 1.5, 4.0, -21, -15, Mat.paint, offWhite); f.box(-2.2, 2.2, 4.0, 5.3, -19.5, -16, Mat.glass, glassCol, e: 0.6); f.box(-2.5, 2.5, 5.3, 5.5, -20, -15.6, Mat.paint, offWhite, bottom: true)
    }

    static func makeShip(_ kind: CityProp, _ f: inout CityForge) {
        switch kind {
        case .rowboat: rowboat(&f)
        case .workBoat: workBoat(&f)
        case .longship: longship(&f)
        case .merchantman: merchantman(&f)
        case .cog: cogShip(&f, sailing: false)
        case .cogSail: cogShip(&f, sailing: true)
        case .carrack: tallShip(&f, old: true, sailing: false)
        case .carrackSail: tallShip(&f, old: true, sailing: true)
        case .barque: tallShip(&f, old: false, sailing: false)
        case .barqueSail: tallShip(&f, old: false, sailing: true)
        case .steamer: steamer(&f)
        case .tug: tug(&f)
        case .boxShip: boxShip(&f)
        case .liner: liner(&f)
        case .barge: barge(&f)
        default: break
        }
        finish(&f)
    }
}
