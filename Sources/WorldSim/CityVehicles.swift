import simd
import Foundation

/// Something that sails, rolls or flies through the city this frame.
enum CityMover {
    case boat(base: SIMD3<Float>, yaw: Float, size: Float, modern: Bool, era: Int, river: Bool, moored: Bool, hull: SIMD3<Float>, accent: SIMD3<Float>)
    case train(base: SIMD3<Float>, yaw: Float, modern: Bool, livery: SIMD3<Float>)
    case plane(base: SIMD3<Float>, yaw: Float, pitch: Float, scale: Float, livery: SIMD3<Float>)
}

extension CityProp {
    /// Height in world units, used for culling and for skipping tiny shadows.
    var tall: Float {
        switch self {
        case .sedan, .hatch: return 0.04
        case .suv, .oldCar, .cart, .bench: return 0.05
        case .van: return 0.06
        case .bus: return 0.08
        case .lampModern: return 0.23
        case .lampOld: return 0.11
        case .yacht: return 0.55
        case .trawler, .sailOld: return 0.36
        case .railExpress, .railCoach, .railSteam, .railWagon: return 0.24
        case .jet: return 0.30
        case .canoe, .rowboat: return 0.12
        case .workBoat: return 0.20
        case .longship, .merchantman, .tug: return 0.36
        case .cog, .cogSail, .barge: return 0.65
        case .carrack, .carrackSail, .steamer: return 0.90
        case .barque, .barqueSail: return 1.2
        case .boxShip, .liner: return 2.3
        case .craneTop: return 0.8
        case .digger: return 0.13
        default: return 0.07
        }
    }
}

/// Boats, trains and aircraft, modelled in metres with the front along +z.
extension CityPropBuilder {
    /// Stands for "take this copy's own paint colour"; replaced in `finish`.
    static let own = SIMD3<Float>(-1, -1, -1)
    static let glassCol = rgb(0.045, 0.055, 0.065), offWhite = rgb(0.74, 0.74, 0.72), steelCol = rgb(0.34, 0.35, 0.36)

    static func finish(_ f: inout CityForge) {
        for i in f.out.indices where f.out[i].color.x < 0 { f.out[i].color = SIMD4(0, 0, 0, -2) }
    }

    // MARK: Helpers

    static func circle(_ x: Float, _ y: Float, _ z: Float, _ rx: Float, _ ry: Float, _ n: Int) -> [SIMD3<Float>] {
        (0..<n).map { let a = Float($0) / Float(n) * 2 * .pi; return SIMD3(x + cosf(a) * rx, y + sinf(a) * ry, z) }
    }
    /// Round body lying along z, through (z, radius, height of the axis).
    static func turned(_ f: inout CityForge, x: Float = 0, _ st: [(Float, Float, Float)], _ n: Int, _ mat: Int, _ col: SIMD3<Float>, caps: Bool = true) {
        f.loft(st.map { circle(x, $0.2, $0.0, $0.1, $0.1, n) }, { _, _ in (mat, col) }, caps: caps)
    }
    /// Thin sheet seen from both sides.
    static func cloth(_ f: inout CityForge, _ nu: Int, _ nv: Int, _ mat: Int, _ col: SIMD3<Float>, _ p: (Float, Float) -> SIMD3<Float>) {
        func n(_ u: Float, _ v: Float) -> SIMD3<Float> {
            let e: Float = 0.02, a = p(min(u + e, 1), v) - p(max(u - e, 0), v), b = p(u, min(v + e, 1)) - p(u, max(v - e, 0)), c = simd_cross(a, b)
            return simd_length_squared(c) > 1e-14 ? simd_normalize(c) : SIMD3(0, 0, 1)
        }
        let k = SIMD4(col, 0)
        for i in 0..<nu { for j in 0..<nv {
            let u0 = Float(i) / Float(nu), u1 = Float(i + 1) / Float(nu), v0 = Float(j) / Float(nv), v1 = Float(j + 1) / Float(nv)
            for sg in [Float(1), -1] { for (u, v) in [(u0, v0), (u1, v0), (u1, v1), (u0, v0), (u1, v1), (u0, v1)] { let m = n(u, v) * sg; f.v(p(u, v) + m * 0.012, m, mat, k) } }
        } }
    }
    static func rail(_ f: inout CityForge, _ pts: [SIMD3<Float>], _ h: Float, _ col: SIMD3<Float>) {
        for i in pts.indices {
            let up = SIMD3<Float>(0, h, 0); f.beam(pts[i], pts[i] + up, 0.035, Mat.metal, col)
            if i > 0 { f.beam(pts[i - 1] + up, pts[i] + up, 0.035, Mat.metal, col); f.beam(pts[i - 1] + up * 0.5, pts[i] + up * 0.5, 0.02, Mat.metal, col) }
        }
    }

    // MARK: Boats

    struct Hull {
        var L: Float, beam: Float, keel: Float, sheer: Float, bowRise: Float, sternRise: Float, deck: Float, stern: Float, wall: Float
        /// Position along the boat (0 stern … 1 bow) → half beam and gunwale height.
        func half(_ t: Float) -> Float { let fwd = max(0, (t - 0.45) / 0.55), aft = max(0, (0.40 - t) / 0.40); return max(0.03, beam / 2 * (1 - powf(fwd, 2.3)) * (1 - (1 - stern) * aft * aft)) }
        func top(_ t: Float) -> Float { let fwd = max(0, (t - 0.35) / 0.65), aft = max(0, (0.35 - t) / 0.35); return sheer + bowRise * fwd * fwd + sternRise * aft * aft }
        func z(_ t: Float) -> Float { (t - 0.5) * L }
        func deckY(_ t: Float) -> Float { min(deck + (top(t) - sheer) * 0.8, top(t) - 0.06) }
        /// Half width available inside the planking at height y.
        func inside(_ t: Float, _ y: Float) -> Float {
            let fl = 0.82 - 0.22 * max(0, (t - 0.6) / 0.4), st = top(t) - 0.16, m = (0.10 + st) * 0.5, a = fl + 0.08, b = fl + 0.14
            let k = y < m ? a + (b - a) * max(0, y - 0.10) / (m - 0.10) : b + (0.99 - b) * min(1, (y - m) / max(0.02, st - m)); return max(0.012, half(t) * k - wall)
        }
    }
    static func hull(_ f: inout CityForge, _ h: Hull, bottom: (Int, SIMD3<Float>), side: (Int, SIMD3<Float>), strake: (Int, SIMD3<Float>), inner: (Int, SIMD3<Float>), deck: (Int, SIMD3<Float>)) {
        var rings: [[SIMD3<Float>]] = []; let n = 26
        for i in 0...n {
            let t = Float(i) / Float(n), b = h.half(t), s = h.top(t), fwd = max(0, (t - 0.6) / 0.4), k = -h.keel * (1 - powf(fwd, 3)), d = h.deckY(t), bi = max(0.012, b - h.wall), bd = h.inside(t, d), rake = fwd * fwd
            let flare = 0.82 - 0.22 * fwd
            func p(_ x: Float, _ y: Float) -> SIMD3<Float> { SIMD3(x, y, h.z(t) - (1 - (y - k) / (s - k)) * rake * h.L * 0.055) }
            let wl: Float = 0.10, st = s - 0.16
            let half = [p(b * 0.55, k * 0.80), p(b * flare, k * 0.32), p(b * (flare + 0.08), wl), p(b * (flare + 0.08), wl), p(b * (flare + 0.14), (wl + st) * 0.5), p(b * 0.99, st), p(b * 0.99, st), p(b, s), p(b, s), p(bi, s), p(bi, s), p(bd, d), p(bd, d)]
            rings.append([p(0, k)] + half + half.reversed().map { SIMD3(-$0.x, $0.y, $0.z) })
        }
        let m = rings[0].count, s0 = f.out.count
        f.loft(rings, { _, j in
            let q = j < 13 ? j : m - 1 - j
            switch q { case 0...2: return bottom; case 3...5: return side; case 6...7: return strake; case 8...9: return strake; case 10...11: return inner; default: return deck }
        }, caps: false)
        let tr = Array(rings[0][0...8]) + Array(rings[0][(m - 8)...]), mid = SIMD3<Float>(0, h.sheer * 0.45, tr[0].z)
        for i in tr.indices { f.tri(tr[i], tr[(i + 1) % tr.count], mid, side.0, side.1, hint: SIMD3(0, 0, -1)) }
        for i in s0..<f.out.count { f.out[i].uv.z = 1 }      // planks run from stem to stern
    }

    static func trawler(_ f: inout CityForge) {
        let h = Hull(L: 8.4, beam: 3.0, keel: 0.55, sheer: 0.95, bowRise: 0.75, sternRise: 0.08, deck: 0.45, stern: 0.88, wall: 0.09)
        hull(&f, h, bottom: (Mat.paint, rgb(0.20, 0.035, 0.025)), side: (Mat.car, own), strake: (Mat.paint, offWhite), inner: (Mat.paint, rgb(0.50, 0.52, 0.52)), deck: (Mat.planks, rgb(0.30, 0.24, 0.17)))
        // Wheelhouse: raked front, window band, overhanging roof.
        let y0: Float = 0.45, y1: Float = 1.55, y2: Float = 2.25, w: Float = 0.88, z0: Float = -0.25, z1: Float = 1.70
        f.box(-w, w, y0, y1, z0, z1, Mat.paint, offWhite); f.box(-w + 0.04, w - 0.04, y1, y2, z0 + 0.04, z1 - 0.04, Mat.glass, glassCol, e: 0.5)
        for x in [-w, -0.30, 0.24, w - 0.06] { f.box(x, x + 0.06, y1, y2, z1 - 0.05, z1 - 0.01, Mat.paint, offWhite); f.box(x, x + 0.06, y1, y2, z0 + 0.01, z0 + 0.05, Mat.paint, offWhite) }
        for sg in [Float(-1), 1] { for z in [z0, 0.38, 1.02, z1 - 0.07] { let x = sg * (w - 0.025); f.box(x - 0.025, x + 0.025, y1, y2, z, z + 0.07, Mat.paint, offWhite) }
            f.box(sg * w - 0.02, sg * w + 0.02, y0 + 0.05, y1 + 0.55, z0 + 0.15, z0 + 0.72, Mat.planks, rgb(0.20, 0.12, 0.07)) }
        f.box(-w - 0.14, w + 0.14, y2, y2 + 0.09, z0 - 0.18, z1 + 0.28, Mat.paint, rgb(0.62, 0.63, 0.62), bottom: true)
        f.box(-0.45, 0.45, y2 + 0.09, y2 + 0.13, 0.2, 1.2, Mat.metal, steelCol)
        // Mast, gantry, radar, aerials and derrick.
        f.cylinder(0, 0.25, y2, 5.1, 0.055, 0.03, 10, Mat.paint, offWhite); f.beam(SIMD3(-0.65, 3.7, 0.25), SIMD3(0.65, 3.7, 0.25), 0.05, Mat.paint, offWhite)
        f.box(-0.45, 0.45, 3.02, 3.14, 0.42, 0.56, Mat.paint, offWhite); f.beam(SIMD3(0, 2.95, 0.25), SIMD3(0, 2.95, 0.52), 0.06, Mat.metal, steelCol)
        for x in [Float(-0.6), 0.6] { f.beam(SIMD3(x, y2, 0.0), SIMD3(x, 4.2, -0.1), 0.02, Mat.paint, offWhite) }
        f.dome(0, 5.12, 0.25, SIMD3(0.07, 0.07, 0.07), 0, .pi, 8, 5, Mat.emissive, rgb(1, 0.95, 0.8), e: 3)
        let post = rgb(0.55, 0.30, 0.03)
        for x in [Float(-1.05), 1.05] { f.beam(SIMD3(x, 0.45, -3.1), SIMD3(x * 0.8, 2.9, -3.35), 0.10, Mat.paint, post) }
        f.beam(SIMD3(-0.86, 2.9, -3.35), SIMD3(0.86, 2.9, -3.35), 0.10, Mat.paint, post); f.beam(SIMD3(0, 2.3, 0.1), SIMD3(0, 3.5, -2.9), 0.07, Mat.paint, post)
        for x in [Float(-0.8), 0.8] { f.beam(SIMD3(0, 5.0, 0.25), SIMD3(x, 2.9, -3.35), 0.015, Mat.metal, dark) }; f.beam(SIMD3(0, 5.0, 0.25), SIMD3(0, 1.75, 3.9), 0.015, Mat.metal, dark)
        // Net drum, hatch, fish boxes, coiled net.
        var drum: [[SIMD3<Float>]] = []; for (x, r) in [(Float(-0.75), Float(0.44)), (-0.68, 0.44), (-0.67, 0.30), (0.67, 0.30), (0.68, 0.44), (0.75, 0.44)] { drum.append((0..<16).map { let a = Float($0) / 16 * 2 * .pi; return SIMD3(x, 1.05 + sinf(a) * r, -2.45 + cosf(a) * r) }) }
        f.loft(drum, { i, _ in i == 2 ? (Mat.linen, rgb(0.04, 0.16, 0.12)) : (Mat.paint, rgb(0.12, 0.13, 0.13)) }, caps: false)
        f.box(-0.55, 0.55, 0.45, 0.68, -1.6, -0.75, Mat.paint, rgb(0.46, 0.47, 0.46), top: Mat.planks, topCol: rgb(0.30, 0.22, 0.14))
        for (x, z, c) in [(Float(0.95), Float(-1.4), rgb(0.03, 0.13, 0.36)), (0.95, -0.85, rgb(0.55, 0.20, 0.03)), (-0.98, -1.2, rgb(0.03, 0.13, 0.36))] { f.box(x - 0.2, x + 0.2, 0.45, 0.72, z - 0.24, z + 0.24, Mat.paint, c, top: Mat.paint, topCol: c * 0.45) }
        f.dome(0.1, 0.62, 2.55, SIMD3(0.45, 0.2, 0.42), 0, 1.6, 12, 4, Mat.linen, rgb(0.05, 0.17, 0.15)); f.cylinder(0, 3.15, 0.6, 1.15, 0.10, 0.10, 10, Mat.metal, steelCol)
        // Bow rail and tyre fenders.
        for sg in [Float(-1), 1] {
            rail(&f, [0.62, 0.70, 0.78, 0.86, 0.93, 0.985].map { t in SIMD3(sg * max(0.02, h.half(t) - 0.05), h.top(t), h.z(t)) }, 0.55, chrome)
            for t in [Float(0.22), 0.40, 0.56] { let x = sg * (h.half(t) + 0.06), z = h.z(t); for k in 0..<12 { let a = Float(k) / 12 * 2 * .pi, b = Float(k + 1) / 12 * 2 * .pi; f.beam(SIMD3(x, 0.55 + sinf(a) * 0.22, z + cosf(a) * 0.22), SIMD3(x, 0.55 + sinf(b) * 0.22, z + cosf(b) * 0.22), 0.12, Mat.paint, rubber) }; f.beam(SIMD3(x, 0.75, z), SIMD3(x - sg * 0.06, h.top(t), z), 0.02, Mat.linen, rgb(0.3, 0.26, 0.2)) }
            f.dome(sg * 0.98, 2.42, 1.2, SIMD3(0.07, 0.07, 0.09), 0, .pi, 8, 5, Mat.emissive, sg < 0 ? rgb(0.9, 0.03, 0.02) : rgb(0.02, 0.7, 0.15), e: 2)
        }
        f.beam(SIMD3(0, 0.2, -4.25), SIMD3(0, 1.1, -4.22), 0.08, Mat.metal, steelCol)
    }

    static func yacht(_ f: inout CityForge) {
        let h = Hull(L: 8.4, beam: 2.6, keel: 0.45, sheer: 0.86, bowRise: 0.24, sternRise: 0.02, deck: 0.80, stern: 0.70, wall: 0.06)
        hull(&f, h, bottom: (Mat.paint, rgb(0.025, 0.05, 0.11)), side: (Mat.car, rgb(0.80, 0.80, 0.78)), strake: (Mat.car, own), inner: (Mat.paint, offWhite), deck: (Mat.planks, rgb(0.42, 0.29, 0.17)))
        // Low coachroof, long window, cockpit coamings.
        var cab: [[SIMD3<Float>]] = []
        for (z, w, y) in [(Float(-0.7), Float(0.78), Float(1.22)), (-0.6, 0.80, 1.30), (0.6, 0.74, 1.30), (1.6, 0.52, 1.20), (2.3, 0.28, 1.02)] { cab.append([SIMD3(-w, 0.78, z), SIMD3(w, 0.78, z), SIMD3(w - 0.03, y - 0.08, z), SIMD3(w - 0.14, y, z), SIMD3(-w + 0.14, y, z), SIMD3(-w + 0.03, y - 0.08, z)]) }
        f.loft(cab, { _, _ in (Mat.car, rgb(0.78, 0.78, 0.76)) })
        for sg in [Float(-1), 1] {
            f.quad(SIMD3(sg * 0.80, 0.97, -0.35), SIMD3(sg * 0.765, 0.97, 0.65), SIMD3(sg * 0.755, 1.15, 0.6), SIMD3(sg * 0.79, 1.15, -0.35), Mat.glass, glassCol, hint: SIMD3(sg, 0, 0), e: 0.4)
            f.quad(SIMD3(sg * 0.745, 0.97, 0.78), SIMD3(sg * 0.60, 0.97, 1.42), SIMD3(sg * 0.60, 1.09, 1.36), SIMD3(sg * 0.735, 1.13, 0.78), Mat.glass, glassCol, hint: SIMD3(sg, 0, 0), e: 0.4)
            f.box(sg * 0.78 - 0.06, sg * 0.78 + 0.06, 0.8, 1.08, -2.7, -0.7, Mat.planks, rgb(0.36, 0.22, 0.12)); f.cylinder(sg * 0.95, -1.4, 0.8, 1.0, 0.09, 0.07, 10, Mat.metal, chrome)
            rail(&f, stride(from: Float(0.04), through: 0.98, by: 0.134).map { t in SIMD3(sg * max(0.02, h.half(t) - 0.04), h.top(t), h.z(t)) }, 0.6, chrome)
        }
        for k in 0..<18 { let a = Float(k) / 18 * 2 * .pi, b = Float(k + 1) / 18 * 2 * .pi; f.beam(SIMD3(cosf(a) * 0.34, 1.35 + sinf(a) * 0.34, -2.6), SIMD3(cosf(b) * 0.34, 1.35 + sinf(b) * 0.34, -2.6), 0.03, Mat.metal, chrome) }
        f.beam(SIMD3(0, 0.8, -2.62), SIMD3(0, 1.35, -2.62), 0.12, Mat.paint, offWhite)
        // Rig: mast, boom, stays, and sails filled by the wind.
        let alu = rgb(0.48, 0.49, 0.50), mz: Float = 0.75, top: Float = 11.2
        f.cylinder(0, mz, 1.2, top, 0.075, 0.05, 12, Mat.metal, alu); f.beam(SIMD3(0, 1.95, mz), SIMD3(0.45, 1.95, -2.75), 0.09, Mat.metal, alu)
        f.beam(SIMD3(0, top - 0.3, mz), SIMD3(0, 1.1, 4.1), 0.018, Mat.metal, alu); f.beam(SIMD3(0, top, mz), SIMD3(0, 0.9, -4.1), 0.018, Mat.metal, alu)
        for sg in [Float(-1), 1] { f.beam(SIMD3(0, 6.9, mz), SIMD3(sg * 0.72, 6.8, mz - 0.1), 0.04, Mat.metal, alu); f.beam(SIMD3(0, top - 0.2, mz), SIMD3(sg * 0.72, 6.8, mz - 0.1), 0.014, Mat.metal, alu); f.beam(SIMD3(sg * 0.72, 6.8, mz - 0.1), SIMD3(sg * 1.18, 0.9, mz - 0.1), 0.014, Mat.metal, alu) }
        let sail = rgb(0.80, 0.79, 0.75)
        cloth(&f, 12, 16, Mat.linen, sail) { u, v in let c = (3.3 * (1 - v) + 0.12) * (1 + 0.16 * sinf(.pi * v)), s = u * c; return SIMD3(s * 0.135 * (1 + v) + sinf(.pi * powf(u, 0.75)) * 0.32 * (1 - v * 0.6), 2.08 + v * 8.8, mz - 0.09 - s) }
        cloth(&f, 10, 14, Mat.linen, sail) { u, v in
            let tack = SIMD3<Float>(0, 1.2, 4.02), head = SIMD3<Float>(0, 10.2, 1.05), clew = SIMD3<Float>(0.85, 1.6, 0.2), l = tack + (head - tack) * v, a = clew + (head - clew) * v
            return l + (a - l) * u + SIMD3(sinf(.pi * u) * 0.38 * (1 - v) + 0.02, 0, 0) }
    }

    static func sailOld(_ f: inout CityForge) {
        let wood = rgb(0.24, 0.155, 0.09), darkWood = rgb(0.13, 0.085, 0.05), h = Hull(L: 8.4, beam: 2.5, keel: 0.45, sheer: 0.78, bowRise: 0.85, sternRise: 0.45, deck: 0.22, stern: 0.45, wall: 0.07)
        hull(&f, h, bottom: (Mat.weathered, darkWood), side: (Mat.planks, wood), strake: (Mat.timber, darkWood), inner: (Mat.weathered, wood * 0.85), deck: (Mat.planks, wood * 0.8))
        for t in [Float(0.20), 0.36, 0.66, 0.80] { let b = h.inside(t, 0.60), z = h.z(t); f.box(-b, b, 0.58, 0.64, z - 0.13, z + 0.13, Mat.planks, wood * 1.15, bottom: true) }
        for i in 0..<12 { let t = 0.10 + Float(i) * 0.068, b0 = h.inside(t, h.deckY(t)) - 0.03, b = h.inside(t, h.top(t)) - 0.02; for sg in [Float(-1), 1] { f.beam(SIMD3(sg * b0, h.deckY(t), h.z(t)), SIMD3(sg * b, h.top(t) - 0.02, h.z(t)), 0.06, Mat.timber, darkWood) } }
        f.beam(SIMD3(0, 0.4, 4.05), SIMD3(0, 2.05, 4.35), 0.13, Mat.timber, darkWood); f.beam(SIMD3(0, 0.3, -4.1), SIMD3(0, 1.65, -4.3), 0.13, Mat.timber, darkWood)
        // Mast, yard and a weathered square sail.
        let mz: Float = 0.55; f.cylinder(0, mz, 0.2, 7.2, 0.10, 0.055, 12, Mat.timber, wood); f.beam(SIMD3(-2.3, 6.35, mz + 0.14), SIMD3(2.3, 6.35, mz + 0.14), 0.10, Mat.timber, wood)
        cloth(&f, 14, 12, Mat.linen, rgb(0.55, 0.47, 0.34)) { u, v in let x = (u - 0.5) * (4.3 - 0.5 * v), belly = sinf(.pi * u) * sinf(.pi * (0.15 + 0.8 * v)); return SIMD3(x, 6.3 - v * 4.2 + 0.18 * v * abs(u - 0.5), mz + 0.20 + belly * 0.85) }
        let rope = rgb(0.30, 0.24, 0.16)
        for sg in [Float(-1), 1] {
            f.beam(SIMD3(0, 7.0, mz), SIMD3(sg * 1.18, 0.8, mz - 0.5), 0.022, Mat.linen, rope); f.beam(SIMD3(sg * 1.9, 2.2, mz + 0.3), SIMD3(sg * 0.95, 0.85, -2.3), 0.018, Mat.linen, rope)
            f.beam(SIMD3(sg * 0.55, 0.72, 1.9), SIMD3(sg * 0.72, 0.72, -2.4), 0.055, Mat.timber, wood * 1.3); f.box(sg * 0.95 - 0.03, sg * 0.95 + 0.03, 0.62, 0.84, -3.2, -2.55, Mat.timber, wood * 1.2)
        }
        f.beam(SIMD3(0, 7.0, mz), SIMD3(0, 1.75, 4.2), 0.022, Mat.linen, rope); f.beam(SIMD3(0, 7.0, mz), SIMD3(0, 1.4, -4.15), 0.022, Mat.linen, rope)
        f.dome(0.1, 0.24, -1.7, SIMD3(0.65, 0.35, 0.55), 0, 1.6, 12, 5, Mat.linen, rgb(0.17, 0.13, 0.08))
        for (x, z) in [(Float(0.5), Float(1.4)), (-0.45, 1.7), (-0.5, -0.6)] { f.cylinder(x, z, 0.22, 0.58, 0.20, 0.26, 14, Mat.thatch, rgb(0.36, 0.26, 0.13), cap: Mat.paint, capCol: rgb(0.10, 0.09, 0.08)) }
        f.beam(SIMD3(0.55, 1.45, -3.7), SIMD3(0.95, -0.4, -4.45), 0.10, Mat.timber, wood)
    }

    static func canoe(_ f: inout CityForge) {
        let wood = rgb(0.20, 0.125, 0.07), h = Hull(L: 6.6, beam: 1.05, keel: 0.22, sheer: 0.42, bowRise: 0.38, sternRise: 0.36, deck: 0.12, stern: 0.12, wall: 0.06)
        hull(&f, h, bottom: (Mat.bark, wood * 0.7), side: (Mat.timber, wood), strake: (Mat.timber, wood * 1.25), inner: (Mat.weathered, wood * 0.7), deck: (Mat.weathered, wood * 0.6))
        for t in [Float(0.28), 0.5, 0.72] { let b = h.inside(t, 0.36), z = h.z(t); f.box(-b, b, 0.34, 0.39, z - 0.09, z + 0.09, Mat.timber, wood * 1.3, bottom: true) }
        for (x, z) in [(Float(0.18), Float(-1.0)), (-0.15, 0.4)] { f.beam(SIMD3(x, 0.44, z), SIMD3(x * 0.6, 0.46, z + 1.5), 0.035, Mat.timber, wood * 1.6); f.box(x - 0.08, x + 0.08, 0.42, 0.45, z - 0.45, z, Mat.timber, wood * 1.6, bottom: true) }
        f.dome(0, 0.14, -0.6, SIMD3(0.3, 0.2, 0.4), 0, 1.6, 10, 4, Mat.linen, rgb(0.22, 0.17, 0.10))
    }

    // MARK: Trains

    private static func bogie(_ f: inout CityForge, _ z: Float) {
        for sg in [Float(-1), 1] { f.box(sg * 0.98 - 0.06, sg * 0.98 + 0.06, 0.42, 0.72, z - 1.55, z + 1.55, Mat.paint, rgb(0.05, 0.05, 0.055), bottom: true); f.cylinder(sg * 0.98, z, 0.72, 0.98, 0.16, 0.16, 10, Mat.paint, dark)
            for dz in [Float(-1.05), 1.05] { disc(&f, sg * 0.75, 0.44, z + dz, 0.44, 0.13) } }
    }
    private static func disc(_ f: inout CityForge, _ x: Float, _ y: Float, _ z: Float, _ r: Float, _ w: Float) {
        let sg: Float = x > 0 ? 1 : -1; var rg: [[SIMD3<Float>]] = []
        for (dx, k) in [(-w, Float(1.06)), (-w * 0.7, 1.06), (-w * 0.7, 1), (0, 1), (0, 1), (0.0, 0.84), (-0.03, 0.80), (-0.03, 0.26), (0.05, 0.22), (0.05, 0.01)] { rg.append((0..<20).map { let a = Float($0) / 20 * 2 * .pi; return SIMD3(x + sg * dx, y + sinf(a) * r * k, z + cosf(a) * r * k) }) }
        f.loft(rg, { i, _ in i < 5 ? (Mat.metal, rgb(0.36, 0.35, 0.34)) : (Mat.paint, rgb(0.07, 0.06, 0.055)) }, caps: false)
    }
    /// Closed coach section: sides lean in above the waist and roll into the roof.
    private static func shell(_ z: Float, _ w: Float, _ y0: Float, _ y1: Float) -> [SIMD3<Float>] {
        let W = w / 2, waist = y0 + (y1 - y0) * 0.36, band = y0 + (y1 - y0) * 0.24; var p = [SIMD3(-W * 0.86, y0, z), SIMD3(W * 0.86, y0, z), SIMD3(W * 0.98, y0 + 0.2, z), SIMD3(W, band, z), SIMD3(W, band, z), SIMD3(W, waist, z)]
        for k in 0...7 { let a = Float(k) / 7 * .pi / 2; p.append(SIMD3(W * 0.42 + cosf(a) * W * 0.54, y1 - 0.75 * min(1, (y1 - y0) / 3) * (1 - sinf(a)), z)) }
        for k in (0...7).reversed() { let a = Float(k) / 7 * .pi / 2; p.append(SIMD3(-W * 0.42 - cosf(a) * W * 0.54, y1 - 0.75 * min(1, (y1 - y0) / 3) * (1 - sinf(a)), z)) }
        p += [SIMD3(-W, waist, z), SIMD3(-W, band, z), SIMD3(-W, band, z), SIMD3(-W * 0.98, y0 + 0.2, z)]; return p
    }
    static let railLength: Float = 16.4
    static func railExpress(_ f: inout CityForge, nose: Bool) {
        let L: Float = 16, W: Float = 2.86, y0: Float = 0.62, y1: Float = 3.78, z0 = -L / 2, z1 = nose ? L / 2 - 4.2 : L / 2; var rg: [[SIMD3<Float>]] = [shell(z0, W - 0.12, y0 + 0.05, y1 - 0.08), shell(z0 + 0.10, W, y0, y1), shell(0, W, y0, y1), shell(z1 - 0.10, W, y0, y1)]
        if nose { for k in 1...16 { let t = Float(k) / 16, w = sqrtf(max(0, 1 - powf(t, 2.4))); rg.append(shell(z1 + t * 4.2, max(0.25, W * (0.22 + 0.78 * w)), y0 - 0.12 * t, max(y0 + 0.35, y0 + 0.55 + (y1 - y0 - 0.55) * powf(1 - powf(t, 1.7), 0.85)))) } } else { rg.append(shell(z1, W - 0.12, y0 + 0.05, y1 - 0.08)) }
        let n = rg[0].count
        f.loft(rg, { i, j in
            if j == 0 { return (Mat.paint, dark) }
            if nose, i >= 6, i <= 10, j >= 8, j <= n - 11 { return (Mat.glass, glassCol) }          // windscreen
            return j <= 3 || j >= n - 4 ? (Mat.car, own) : nose && i >= 12 ? (Mat.car, own) : (Mat.car, rgb(0.72, 0.73, 0.73)) })
        // Window band, doors, underframe and roof gear.
        let wl = z0 + 0.7, wr = z1 - 0.7, X = W / 2
        for sg in [Float(-1), 1] {
            func side(_ a: Float, _ b: Float, _ lo: Float, _ hi: Float, _ o: Float, _ m: Int, _ c: SIMD3<Float>, _ e: Float = 0) { func x(_ y: Float) -> Float { sg * (X + o - max(0, y - 1.80) * 0.052) }; f.quad(SIMD3(x(lo), lo, a), SIMD3(x(lo), lo, b), SIMD3(x(hi), hi, b), SIMD3(x(hi), hi, a), m, c, hint: SIMD3(sg, 0, 0), e: e) }
            side(wl + 1.5, wr - 1.5, 1.92, 2.88, 0.012, Mat.paint, dark)
            let cnt = Int((wr - wl - 3.0) / 1.55), step = (wr - wl - 3.0) / Float(cnt); for k in 0..<cnt { let z = wl + 1.5 + Float(k) * step; side(z + 0.08, z + step - 0.08, 1.99, 2.81, 0.020, Mat.glass, glassCol, 0.8) }
            for z in [wl + 0.2, wr - 1.3] { side(z, z + 1.1, 0.80, 2.95, 0.012, Mat.car, rgb(0.42, 0.43, 0.44)); side(z + 0.54, z + 0.56, 0.80, 2.95, 0.018, Mat.paint, dark); side(z + 0.14, z + 0.48, 1.85, 2.75, 0.020, Mat.glass, glassCol, 0.8); side(z + 0.62, z + 0.96, 1.85, 2.75, 0.020, Mat.glass, glassCol, 0.8) }
            f.box(sg * 1.05 - 0.28, sg * 1.05 + 0.28, 0.34, 0.66, -2.4, 2.4, Mat.paint, rgb(0.10, 0.10, 0.105), bottom: true)
            if nose { f.dome(sg * 0.56, 1.02, L / 2 - 0.95, SIMD3(0.20, 0.09, 0.45), 0, .pi, 12, 7, Mat.emissive, rgb(1, 0.96, 0.88), e: 5) }
            f.box(sg * 0.95 - 0.12, sg * 0.95 + 0.12, 1.02, 1.16, z0 - 0.03, z0 + 0.03, Mat.paint, rgb(0.35, 0.02, 0.015))
        }
        f.box(-0.95, 0.95, y1 - 0.04, y1 + 0.16, z0 + 2.0, z0 + 4.6, Mat.paint, rgb(0.42, 0.43, 0.44)); f.box(-0.95, 0.95, y1 - 0.04, y1 + 0.16, z1 - 5.0, z1 - 2.6, Mat.paint, rgb(0.42, 0.43, 0.44))
        if nose { let k = rgb(0.25, 0.25, 0.26); for x in [Float(-0.5), 0.5] { f.beam(SIMD3(x, y1, 1.2), SIMD3(x * 0.8, 4.35, 0.1), 0.05, Mat.metal, k); f.beam(SIMD3(x * 0.8, 4.35, 0.1), SIMD3(x * 0.9, 4.95, 1.0), 0.04, Mat.metal, k) }; f.beam(SIMD3(-0.85, 4.97, 1.0), SIMD3(0.85, 4.97, 1.0), 0.06, Mat.metal, k) }
        else { f.box(-0.75, 0.75, 0.7, 3.3, L / 2 - 0.02, L / 2 + 0.24, Mat.paint, dark) }
        f.box(-0.75, 0.75, 0.7, 3.3, z0 - 0.24, z0 + 0.02, Mat.paint, dark)
        bogie(&f, z0 + 2.6); bogie(&f, L / 2 - (nose ? 4.4 : 2.6))
    }

    static func railSteam(_ f: inout CityForge) {
        let black = rgb(0.028, 0.029, 0.032), brass = rgb(0.62, 0.42, 0.14), rod = rgb(0.45, 0.45, 0.46), red = rgb(0.30, 0.025, 0.02)
        // Frame, boiler with bands, smokebox and front.
        f.box(-0.62, 0.62, 0.85, 1.15, -4.2, 4.6, Mat.paint, black, bottom: true)
        turned(&f, [(-1.7, 0.86, 2.25), (3.0, 0.80, 2.25)], 26, Mat.car, own, caps: false); turned(&f, [(3.0, 0.80, 2.25), (3.02, 0.85, 2.25), (4.35, 0.85, 2.25), (4.40, 0.80, 2.25), (4.50, 0.45, 2.25)], 26, Mat.paint, black)
        for z in [Float(-1.5), -0.4, 0.8, 1.9, 2.98] { turned(&f, [(z - 0.04, 0.80, 2.25), (z - 0.04, 0.885, 2.25), (z + 0.04, 0.885, 2.25), (z + 0.04, 0.80, 2.25)], 26, Mat.metal, brass, caps: false) }
        f.cylinder(0, 3.75, 2.95, 4.05, 0.26, 0.24, 18, Mat.paint, black); f.cylinder(0, 3.75, 4.05, 4.28, 0.30, 0.38, 18, Mat.metal, brass, cap: Mat.paint, capCol: dark)
        f.cylinder(0, 1.35, 2.9, 3.40, 0.34, 0.33, 18, Mat.metal, brass); f.dome(0, 3.40, 1.35, SIMD3(0.33, 0.28, 0.33), 0, 1.57, 18, 5, Mat.metal, brass); f.cylinder(0, -0.9, 3.0, 3.55, 0.12, 0.10, 12, Mat.metal, brass)
        turned(&f, [(4.42, 0.02, 3.35), (4.42, 0.22, 3.35), (4.72, 0.24, 3.35)], 16, Mat.metal, brass); turned(&f, [(4.70, 0.20, 3.35), (4.74, 0.18, 3.35)], 16, Mat.emissive, rgb(1, 0.82, 0.55)); for i in f.out.indices where Int(f.out[i].normal.w) == Mat.emissive { f.out[i].color.w = 4 }
        f.box(-0.10, 0.10, 3.0, 3.16, 4.2, 4.7, Mat.paint, black, bottom: true)
        // Buffer beam, buffers, coupling, steps.
        f.box(-1.28, 1.28, 0.82, 1.20, 4.55, 4.70, Mat.paint, red, bottom: true); for x in [Float(-0.88), 0.88] { turned(&f, x: x, [(4.70, 0.10, 1.0), (5.05, 0.10, 1.0), (5.06, 0.23, 1.0), (5.12, 0.22, 1.0)], 14, Mat.metal, steelCol) }
        // Running plate, cab with openings, roof.
        for sg in [Float(-1), 1] {
            f.box(sg * 0.98 - 0.36, sg * 0.98 + 0.36, 1.42, 1.50, -1.8, 4.5, Mat.paint, black, bottom: true); f.beam(SIMD3(sg * 0.95, 2.62, -1.7), SIMD3(sg * 0.90, 2.62, 4.0), 0.04, Mat.metal, brass)
            let x = sg * 1.30; f.box(x - 0.03, x + 0.03, 1.2, 2.30, -4.1, -1.75, Mat.car, own); f.box(x - 0.03, x + 0.03, 2.3, 3.42, -2.02, -1.75, Mat.car, own); f.box(x - 0.03, x + 0.03, 2.3, 3.42, -3.25, -3.0, Mat.car, own); f.box(x - 0.03, x + 0.03, 3.2, 3.45, -4.1, -1.75, Mat.car, own)
            // Cylinder, piston, driving wheels and rods.
            turned(&f, x: sg * 1.12, [(2.75, 0.30, 0.95), (2.76, 0.34, 0.95), (3.75, 0.34, 0.95), (3.80, 0.26, 0.95)], 18, Mat.car, own)
            for z in [Float(-1.0), 0.62, 2.2] { spokes(&f, sg * 0.90, 0.78, z, 0.74, Mat.car, own); disc(&f, sg * 0.80, 0.78, z, 0.30, 0.10) }
            f.beam(SIMD3(sg * 1.06, 0.58, -1.0), SIMD3(sg * 1.06, 0.58, 2.2), 0.13, Mat.metal, rod); f.beam(SIMD3(sg * 1.16, 0.58, 0.62), SIMD3(sg * 1.12, 0.95, 2.8), 0.11, Mat.metal, rod); disc(&f, sg * 0.80, 0.46, 3.45, 0.44, 0.10); disc(&f, sg * 0.80, 0.46, -3.0, 0.44, 0.10)
        }
        f.box(-1.27, 1.27, 1.2, 3.45, -1.80, -1.72, Mat.car, own); for x in [Float(-0.98), 0.62] { f.box(x, x + 0.36, 2.75, 3.25, -1.74, -1.69, Mat.glass, glassCol, e: 0.5) }
        var roof: [[SIMD3<Float>]] = []; for z in [Float(-4.45), -1.5] { var r: [SIMD3<Float>] = []; for k in 0...10 { let a = Float(k) / 10 * 2 - 1; r.append(SIMD3(a * 1.46, 3.42 + 0.38 * (1 - a * a), z)) }; for k in (0...10).reversed() { let a = Float(k) / 10 * 2 - 1; r.append(SIMD3(a * 1.46, 3.36 + 0.38 * (1 - a * a), z)) }; roof.append(r) }
        f.loft(roof, { _, _ in (Mat.paint, black) }); f.box(-1.27, 1.27, 1.12, 1.22, -4.2, -1.75, Mat.planks, rgb(0.14, 0.09, 0.06), bottom: true); f.box(-0.7, 0.7, 1.2, 2.7, -2.4, -1.8, Mat.paint, black)
        // Tender heaped with coal.
        f.box(-1.30, 1.30, 1.10, 2.55, -8.7, -4.75, Mat.car, own, top: Mat.gravel, topCol: rgb(0.03, 0.03, 0.03)); f.box(-1.34, 1.34, 0.95, 1.12, -8.8, -4.6, Mat.paint, black, bottom: true); f.dome(0, 2.45, -6.5, SIMD3(1.15, 0.62, 1.75), 0, 1.57, 14, 5, Mat.gravel, rgb(0.03, 0.03, 0.03))
        for sg in [Float(-1), 1] { for z in [Float(-8.0), -6.75, -5.5] { disc(&f, sg * 0.80, 0.48, z, 0.46, 0.10); f.box(sg * 1.0 - 0.05, sg * 1.0 + 0.05, 0.40, 0.95, z - 0.22, z + 0.22, Mat.paint, black) } }
    }

    static func railWagon(_ f: inout CityForge) {
        let L: Float = 11, W: Float = 2.7, z0 = -L / 2, trim = rgb(0.50, 0.36, 0.14), cream = rgb(0.62, 0.55, 0.40), n = 6, step = (L - 1.0) / 6
        f.box(-W / 2, W / 2, 1.05, 2.05, z0, -z0, Mat.car, own, bottom: true); f.box(-W / 2 + 0.02, W / 2 - 0.02, 2.05, 3.10, z0 + 0.02, -z0 - 0.02, Mat.paint, cream); f.box(-W / 2 - 0.02, W / 2 + 0.02, 2.02, 2.08, z0 - 0.02, -z0 + 0.02, Mat.paint, trim)
        for sg in [Float(-1), 1] {
            for k in 0..<n { let z = z0 + 0.5 + Float(k) * step, x = sg * W / 2; f.box(x - 0.02, x + 0.015, 2.18, 2.98, z + 0.18, z + step / 2 - 0.05, Mat.glass, glassCol, e: 0.8); f.box(x - 0.02, x + 0.015, 2.18, 2.98, z + step / 2 + 0.05, z + step - 0.18, Mat.glass, glassCol, e: 0.8)
                f.box(x - 0.01, x + 0.012, 1.18, 1.22, z + 0.1, z + step - 0.1, Mat.paint, trim); f.box(x - 0.01, x + 0.02, 1.10, 3.02, z - 0.02, z + 0.02, Mat.paint, trim) }
            f.box(sg * 1.40 - 0.15, sg * 1.40 + 0.15, 0.62, 0.68, z0 + 0.3, -z0 - 0.3, Mat.planks, rgb(0.18, 0.12, 0.08), bottom: true); f.box(sg * 0.9 - 0.06, sg * 0.9 + 0.06, 0.75, 1.05, z0, -z0, Mat.paint, dark, bottom: true)
            for z in [Float(-3.9), -2.9, 2.9, 3.9] { disc(&f, sg * 0.80, 0.46, z, 0.44, 0.11) }
            for z in [z0 - 0.32, -z0] { turned(&f, x: sg * 0.88, [(z, 0.15, 1.0), (z + 0.32, 0.15, 1.0)], 12, Mat.metal, steelCol) }
        }
        var roof: [[SIMD3<Float>]] = []; for z in [z0 - 0.18, -z0 + 0.18] { var r: [SIMD3<Float>] = []; for k in 0...12 { let a = Float(k) / 12 * 2 - 1; r.append(SIMD3(a * (W / 2 + 0.12), 3.08 + 0.46 * (1 - a * a), z)) }; r += [SIMD3(W / 2 + 0.12, 3.0, z), SIMD3(-W / 2 - 0.12, 3.0, z)]; roof.append(r) }
        f.loft(roof, { _, _ in (Mat.paint, rgb(0.20, 0.20, 0.20)) }); for z in [Float(-3.6), -1.2, 1.2, 3.6] { f.cylinder(0, z, 3.5, 3.72, 0.12, 0.15, 10, Mat.paint, dark) }
    }

    // MARK: Aircraft

    /// Twin-jet at half size (the airfield scales it by about two); wheels touch at y = −1.36.
    static func jet(_ f: inout CityForge) {
        let R: Float = 0.60, n = 28, st: [(Float, Float, Float)] = [(4.35, 0.02, -0.16), (4.30, 0.11, -0.155), (4.18, 0.21, -0.14), (3.98, 0.32, -0.115), (3.70, 0.43, -0.075), (3.36, 0.52, -0.035), (3.0, 0.575, -0.01), (2.6, R, 0), (-1.4, R, 0), (-2.1, 0.55, 0.045), (-2.8, 0.44, 0.13), (-3.5, 0.29, 0.24), (-4.0, 0.17, 0.32), (-4.25, 0.08, 0.36)]
        f.loft(st.map { circle(0, $0.2, $0.0, $0.1, $0.1, n) }, { i, j in let a = (Float(j) + 0.5) / Float(n) * 2 * .pi, y = sinf(a); return y < -0.55 ? (Mat.car, rgb(0.36, 0.37, 0.39)) : y < -0.33 && y > -0.62 ? (Mat.car, own) : (Mat.car, rgb(0.76, 0.77, 0.78)) })
        // Point on the skin, for windows and doors.
        func skin(_ z: Float, _ a: Float, _ o: Float) -> SIMD3<Float> { var i = 0; while i < st.count - 2 && z < st[i + 1].0 { i += 1 }; let t = (z - st[i].0) / (st[i + 1].0 - st[i].0), r = st[i].1 + (st[i + 1].1 - st[i].1) * t + o, y = st[i].2 + (st[i + 1].2 - st[i].2) * t; return SIMD3(cosf(a) * r, y + sinf(a) * r, z) }
        func patch(_ za: Float, _ zb: Float, _ a0: Float, _ a1: Float, _ m: Int, _ c: SIMD3<Float>, _ e: Float = 0, slant: Float = 0) {
            for k in 0..<4 { let p = a0 + (a1 - a0) * Float(k) / 4, q = a0 + (a1 - a0) * Float(k + 1) / 4, s0 = slant * Float(k) / 4, s1 = slant * Float(k + 1) / 4; f.quad(skin(za + s0, p, 0.008), skin(zb + s0, p, 0.008), skin(zb + s1, q, 0.008), skin(za + s1, q, 0.008), m, c, hint: SIMD3(cosf(p), sinf(p), 0.05), e: e) } }
        for sg in [Float(1), -1] {
            func A(_ a: Float) -> Float { sg > 0 ? a : .pi - a }
            for k in 0..<13 { let z = 2.15 - Float(k) * 0.29; patch(z, z + 0.125, A(0.10), A(0.42), Mat.glass, glassCol, 0.8) }
            patch(2.52, 2.90, A(-0.55), A(0.78), Mat.car, rgb(0.62, 0.63, 0.64)); patch(2.62, 2.80, A(0.14), A(0.45), Mat.glass, glassCol)
            patch(3.18, 3.42, A(0.42), A(0.86), Mat.glass, glassCol, 0.3, slant: -0.05); patch(3.46, 3.72, A(0.46), A(0.98), Mat.glass, glassCol, 0.3, slant: -0.08); patch(3.52, 3.80, A(1.03), A(1.53), Mat.glass, glassCol, 0.3)
        }
        // Lifting surfaces: rounded nose, sharp tail; stations are (span, height, leading edge z, chord, thickness).
        func wing(_ s: [(Float, Float, Float, Float, Float)], _ sg: Float, upright: Bool = false, _ paint: @escaping (Int) -> SIMD3<Float>) {
            let prof: [(Float, Float)] = [(0, 0), (0.02, 0.35), (0.10, 0.75), (0.30, 1), (0.60, 0.72), (1, 0.04), (1, -0.04), (0.60, -0.42), (0.30, -0.62), (0.10, -0.5), (0.02, -0.28)]
            let rg = s.map { q in prof.map { p in upright ? SIMD3(p.1 * q.4, q.1, q.2 - p.0 * q.3) : SIMD3(sg * q.0, q.1 + p.1 * q.4, q.2 - p.0 * q.3) } }
            f.loft(rg, { i, _ in (Mat.car, paint(i)) }, caps: false) }
        let grey = rgb(0.55, 0.56, 0.58)
        for sg in [Float(-1), 1] {
            wing([(0.30, -0.42, 1.15, 2.10, 0.14), (1.25, -0.34, 0.55, 1.45, 0.10), (2.6, -0.21, -0.25, 1.02, 0.065), (3.95, -0.08, -1.05, 0.62, 0.035), (4.10, 0.02, -1.20, 0.52, 0.03), (4.20, 0.52, -1.62, 0.26, 0.015), (4.20, 0.53, -1.66, 0.12, 0.004)], sg) { $0 >= 3 ? own : grey }
            // Flap line, engines on stub pylons, undercarriage.
            for (x, z) in [(Float(1.2), Float(-0.80)), (2.2, -0.98)] { f.box(sg * x - 0.03, sg * x + 0.03, -0.42, -0.30, z - 0.22, z + 0.35, Mat.car, grey, bottom: true) }
            let ex = sg * 0.98, ey: Float = 0.34
            f.box(min(sg * 0.45, ex), max(sg * 0.45, ex), ey - 0.05, ey + 0.05, -2.75, -1.85, Mat.car, grey, bottom: true)
            turned(&f, x: ex, [(-1.42, 0.20, ey), (-1.36, 0.255, ey), (-1.40, 0.30, ey), (-1.75, 0.335, ey), (-2.4, 0.32, ey), (-2.95, 0.22, ey)], 22, Mat.car, own, caps: false)
            turned(&f, x: ex, [(-1.37, 0.255, ey), (-1.60, 0.24, ey), (-1.61, 0.02, ey)], 22, Mat.metal, rgb(0.10, 0.10, 0.11), caps: false); turned(&f, x: ex, [(-1.42, 0.02, ey), (-1.62, 0.09, ey)], 12, Mat.metal, chrome); turned(&f, x: ex, [(-2.90, 0.20, ey), (-3.15, 0.15, ey), (-3.16, 0.02, ey)], 18, Mat.metal, rgb(0.13, 0.12, 0.11), caps: false)
            f.beam(SIMD3(sg * 0.98, -0.40, -0.25), SIMD3(sg * 0.98, -1.12, -0.28), 0.075, Mat.metal, chrome); f.beam(SIMD3(sg * 0.55, -0.45, -0.2), SIMD3(sg * 0.96, -0.95, -0.28), 0.04, Mat.metal, steelCol)
            for x in [Float(0.88), 1.08] { let s = f.out.count; wheel(&f, sg * x, -0.28, 0.24, 0.12); for i in s..<f.out.count { f.out[i].pos.y -= 1.36 * cityMetre } }
            let s = f.out.count; wheel(&f, sg * 0.08, 2.75, 0.17, 0.09); for i in s..<f.out.count { f.out[i].pos.y -= 1.36 * cityMetre }
            f.dome(sg * 4.10, 0.02, -1.22, SIMD3(0.04, 0.03, 0.07), 0, .pi, 8, 5, Mat.emissive, sg > 0 ? rgb(0.9, 0.03, 0.02) : rgb(0.02, 0.8, 0.2), e: 3); f.dome(sg * 0.42, -0.38, 1.18, SIMD3(0.06, 0.05, 0.05), 0, .pi, 8, 5, Mat.emissive, rgb(1, 0.97, 0.9), e: 6)
            wing([(0.02, 2.02, -3.62, 0.86, 0.045), (1.42, 2.07, -4.10, 0.46, 0.022), (1.45, 2.07, -4.16, 0.30, 0.004)], sg) { _ in rgb(0.74, 0.75, 0.76) }
        }
        f.beam(SIMD3(0, -0.5, 2.75), SIMD3(0, -1.2, 2.75), 0.065, Mat.metal, chrome)
        wing([(0, 0.35, -2.15, 1.95, 0.085), (0, 0.62, -2.55, 1.62, 0.075), (0, 2.02, -3.52, 0.98, 0.05), (0, 2.12, -3.66, 0.80, 0.02)], 1, upright: true) { _ in own }
        turned(&f, [(1.45, 0.02, -0.40), (1.2, 0.30, -0.40), (0.4, 0.38, -0.42), (-0.9, 0.36, -0.42), (-1.6, 0.05, -0.38)], 18, Mat.car, grey)
    }

    static func makeMover(_ kind: CityProp, _ f: inout CityForge) {
        switch kind {
        case .trawler: trawler(&f)
        case .yacht: yacht(&f)
        case .sailOld: sailOld(&f)
        case .canoe: canoe(&f)
        case .railExpress: railExpress(&f, nose: true)
        case .railCoach: railExpress(&f, nose: false)
        case .railSteam: railSteam(&f)
        case .railWagon: railWagon(&f)
        case .jet: jet(&f)
        default: break
        }
        finish(&f)
    }
}
