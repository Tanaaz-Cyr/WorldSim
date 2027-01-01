import Foundation
import simd

/// Homes of the Stone Age, built from what lies around: saplings, mud, grass, hides, bones and field stones.
extension CityArchitect {
    private typealias V = SIMD3<Float>
    private static let hides = [rgb(0.25, 0.165, 0.10), rgb(0.33, 0.235, 0.15), rgb(0.19, 0.12, 0.075), rgb(0.38, 0.29, 0.20), rgb(0.285, 0.18, 0.105)]
    private static let grasses = [rgb(0.31, 0.24, 0.125), rgb(0.27, 0.215, 0.135), rgb(0.35, 0.265, 0.13), rgb(0.235, 0.20, 0.145)]
    private static let earths = [rgb(0.29, 0.20, 0.125), rgb(0.34, 0.24, 0.15), rgb(0.25, 0.175, 0.115), rgb(0.37, 0.28, 0.185)]
    private static let bone = rgb(0.52, 0.47, 0.37), pole = rgb(0.15, 0.105, 0.07), soot = rgb(0.022, 0.017, 0.013)

    // MARK: Pieces

    /// A closed skin round the house: rows of points from the ground up, oval when `long` > 0, with a doorway at the front.
    private mutating func skin(rows: Int, seg: Int, long: Float = 0, door: Float = 0, doorRows: Int = 0, mat: Int, inside: Bool = false, _ at: (Int, Float) -> (Float, Float), _ col: (Int, Int) -> SIMD3<Float>) {
        let n = seg + 2; var ang = (0...seg).map { Float.pi / 2 + door + (2 * .pi - 2 * door) * Float($0) / Float(seg) }; ang.append(.pi * 2.5)
        if door == 0 { ang[seg] = .pi * 2.5 - 0.02 }
        let p = (0..<rows).map { r in ang.map { a -> V in let (q, y) = at(r, a); return V(cosf(a) * q + long * simd_clamp(cosf(a) * 1.5, -1, 1), y, sinf(a) * q) } }
        func nrm(_ r: Int, _ c: Int) -> V {
            let u = p[r][(c + 1) % n] - p[r][(c + n - 1) % n], w = p[min(r + 1, rows - 1)][c] - p[max(r - 1, 0)][c]; var k = simd_cross(u, w); let q = p[r][c], out = V(q.x - simd_clamp(q.x, -long, long), 0.02, q.z)
            if simd_length_squared(k) < 1e-10 { k = V(0, 1, 0) }; k = simd_normalize(k); if simd_dot(k, out) < 0 { k = -k }; return inside ? -k : k
        }
        let m = (0..<rows).map { r in (0..<n).map { nrm(r, $0) } }
        for r in 0..<(rows - 1) { for c in 0..<n where !(c >= seg && r < doorRows) {
            let d = (c + 1) % n; for (i, j) in [(r, c), (r, d), (r + 1, d), (r, c), (r + 1, d), (r + 1, c)] { f.v(p[i][j], m[i][j], mat, SIMD4(col(i, j), 0)) }
        } }
    }
    /// A round, tapering branch, tusk or rope through a row of points.
    mutating func stick(_ path: [SIMD3<Float>], _ r0: Float, _ r1: Float, _ mat: Int, _ col: SIMD3<Float>, sides: Int = 5) {
        var rings: [[(V, V)]] = []; for (i, q) in path.enumerated() {
            let t = simd_normalize(path[min(i + 1, path.count - 1)] - path[max(i - 1, 0)]), u = simd_normalize(simd_cross(t, abs(t.y) > 0.9 ? V(1, 0, 0) : V(0, 1, 0))), w = simd_cross(t, u), k = r0 + (r1 - r0) * Float(i) / Float(path.count - 1)
            rings.append((0..<sides).map { let a = Float($0) / Float(sides) * 2 * .pi, n = u * cosf(a) + w * sinf(a); return (q + n * k, n) }) }
        for i in 0..<(rings.count - 1) { for j in 0..<sides { let k = (j + 1) % sides; for (a, b) in [(i, j), (i, k), (i + 1, k), (i, j), (i + 1, k), (i + 1, j)] { f.v(rings[a][b].0, rings[a][b].1, mat, SIMD4(col, 0)) } } }
        for (e, h) in [(0, path[0] - path[1]), (path.count - 1, path[path.count - 1] - path[path.count - 2])] { for j in 1..<(sides - 1) { f.tri(rings[e][0].0, rings[e][j].0, rings[e][j + 1].0, mat, col * 1.25, hint: h) } }
    }
    mutating func stone(_ x: Float, _ y: Float, _ z: Float, _ s: Float, _ col: SIMD3<Float>? = nil) {
        let c = col ?? rgb(0.27, 0.26, 0.24) * r(0.7, 1.2), n = 6, a0 = r(0, 6), k = (0..<18).map { _ in r(0.78, 1.18) }, fl = r(0.6, 0.9)
        func p(_ i: Int, _ j: Int) -> V { if i == 3 { return V(x, y + s * fl, z) }; let a = a0 + Float(j) / Float(n) * 2 * .pi, q = [Float(0.88), 1, 0.66][i] * s * k[i * n + j]; return V(x + cosf(a) * q, y + [Float(-0.3), 0.32, 0.78][i] * s * fl, z + sinf(a) * q) }
        for i in 0..<3 { for j in 0..<n { let b = (j + 1) % n, h = p(i, j) + p(i, b) - V(x, y, z) * 2 + V(0, s * (i == 2 ? 1 : 0.2), 0); f.tri(p(i, j), p(i, b), p(i + 1, b), Mat.rock, c, hint: h); if i < 2 { f.tri(p(i, j), p(i + 1, b), p(i + 1, j), Mat.rock, c, hint: h) } } }
    }
    /// Grass or palm thatch laid in shaggy courses from the eave up. `lift` raises the eave over the doorway.
    private mutating func thatch(_ r0: Float, _ y0: Float, _ r1: Float, _ y1: Float, bulge: Float, courses: Int, long: Float, lift: Float, seg: Int, col: SIMD3<Float>, door: Float = 0, doorTop: Float = 0, fringe: Bool) {
        let ph = [r(0, 6), r(0, 6), r(0, 6)], sag = r(0.01, 0.03)
        func line(_ t: Float) -> (Float, Float) { let b = sinf(t * .pi) * bulge; return (r0 + (r1 - r0) * t + b, y0 + (y1 - y0) * t + b * 0.55) }
        for k in 0..<courses {
            let t0 = Float(k) / Float(courses), t1 = min(1, Float(k + 1) / Float(courses) + 0.05), a = line(t0), m = line((t0 + t1) / 2), b = line(t1), tone = r(0.82, 1.10), thick: Float = 0.085
            let up: (Float) -> Float = { an in let d = (sinf(an) > 0 ? cosf(an) : 9) * max(a.0, 0.3) / 0.75; return lift * exp(-d * d) * max(0, 1 - t0 * 2.2) }
            let hem: (Float) -> Float = { an in 0.030 * sinf(an * 13 + ph[0] + Float(k) * 2) + 0.022 * sinf(an * 23 + ph[1] + Float(k)) }, swell: (Float) -> Float = { an in 1 + sag * (sinf(an * 3 + ph[2]) + 0.6 * sinf(an * 5 + ph[0])) }
            let open = door > 0 && a.1 < doorTop, prof = [(a.0 - 0.13, a.1 + 0.05), (a.0 + thick * 0.75, a.1 - 0.03), (a.0 + thick, a.1 + 0.05), (m.0 + thick * 0.75, m.1 + 0.03), (b.0 + 0.012, b.1)]
            skin(rows: 5, seg: seg, long: long, door: door, doorRows: open ? 5 : 0, mat: Mat.thatch, { i, an in (max(prof[i].0, 0.02) * swell(an), prof[i].1 + (i < 3 ? hem(an) : 0) + up(an)) }, { i, j in col * tone * [0.25, 0.55, 0.88, 1.06, 0.72][i] * (0.93 + 0.14 * Float((j * 7 + k * 3) % 5) / 4) })
            if fringe {      // loose ends hanging from every course
                let count = Int(max(a.0, 0.4) * 34 + long * 24); for _ in 0..<count {
                    let an = r(0, 2 * .pi); if open, abs(atan2f(cosf(an), sinf(an))) < door + 0.03 { continue }
                    let q = (a.0 + thick * 0.75) * swell(an), y = a.1 - 0.01 + hem(an) + up(an), x = cosf(an) * q + long * simd_clamp(cosf(an) * 1.5, -1, 1), z = sinf(an) * q, o = V(cosf(an), 0, sinf(an)), s = V(-o.z, 0, o.x), w = r(0.02, 0.05), l = r(0.03, 0.10), p = V(x, y, z)
                    f.tri(p + s * w + V(0, 0.05, 0), p - s * w + V(0, 0.05, 0), p + o * r(0, 0.05) + s * r(-0.04, 0.04) - V(0, l, 0), Mat.thatch, col * r(0.45, 1.05), hint: o)
                } }
        }
    }
    /// What shows through the doorway: a dark, smoke-blackened inside and a trodden floor.
    private mutating func interior(_ wall: [(Float, Float)], long: Float = 0, door: Float, doorRows: Int) {
        let rad = wall[0].0, n = wall.count; skin(rows: n, seg: 16, long: long, door: door, doorRows: doorRows, mat: Mat.clay, inside: true, { i, _ in wall[i] }, { i, _ in rgb(0.075, 0.052, 0.035) * max(0.12, 1 - 1.3 * Float(i) / Float(n)) })
        for i in 0..<14 { let a = Float(i) / 14 * 2 * .pi, b = Float(i + 1) / 14 * 2 * .pi; func p(_ q: Float) -> V { V(cosf(q) * rad * 1.02 + long * simd_clamp(cosf(q) * 1.5, -1, 1), 0.025, sinf(q) * rad * 1.02) }; f.tri(V(0, 0.025, 0), p(a), p(b), Mat.mud, rgb(0.10, 0.072, 0.048), hint: V(0, 1, 0)) }
    }
    /// Doorway of rough poles with a hide pushed to one side.
    private mutating func doorway(_ hw: Float, _ h: Float, _ z: Float, lean: Float = 0) {
        for s in [Float(-1), 1] { stick([V(s * (hw + 0.03), -0.4, z), V(s * (hw + r(0, 0.03)), h * 0.5, z - lean * 0.5), V(s * (hw - 0.01), h + 0.12, z - lean)], 0.065, 0.05, Mat.bark, Self.pole * r(0.9, 1.3)) }
        stick([V(-hw - 0.2, h + 0.02, z - lean + 0.05), V(0, h + 0.05, z - lean + 0.07), V(hw + 0.18, h, z - lean + 0.05)], 0.05, 0.045, Mat.bark, Self.pole * 1.15)
        let side: Float = chance(0.5) ? 1 : -1, c = pick(Self.hides) * 0.9, wide = hw * r(0.6, 1.0); var prev: [V] = []
        for i in 0...5 { let t = Float(i) / 5, x = side * (hw - wide * t), z1 = z + 0.09 + 0.045 * sinf(t * 9); let q = [V(x, h, z - lean + 0.10), V(x + side * 0.03, h * 0.5, z - lean * 0.5 + z1 - z), V(x + side * 0.10 * t, 0.10 + 0.05 * sinf(t * 5), z1 + 0.03)]
            if i > 0 { for k in 0..<2 { f.quad(prev[k], q[k], q[k + 1], prev[k + 1], Mat.clay, c * (0.8 + 0.25 * sinf(t * 9 + 1)), hint: V(0, 0, 1)) } }; prev = q }
    }
    /// Roof top where the thatch is gathered and bound.
    private mutating func finial(_ y: Float, long: Float, col: SIMD3<Float>, sides: Int) {
        if long > 0.3 {      // a rolled ridge held down by crossed sticks
            stick((0...6).map { V(-long * 1.03 + long * 2.06 * Float($0) / 6, y + 0.02 + 0.03 * sinf(Float($0) * 2), 0) }, 0.17, 0.16, Mat.thatch, col * 0.8, sides: 8)
            var x = -long * 0.9; while x < long * 0.95 { for s in [Float(-1), 1] { stick([V(x - 0.05, y - 0.30, s * 0.42), V(x + 0.05, y + 0.36, -s * 0.12)], 0.025, 0.018, Mat.bark, Self.pole, sides: 4) }; x += 0.85 }; return }
        f.cylinder(0, 0, y - 0.12, y + 0.16, 0.16, 0.085, sides, Mat.thatch, col * 0.75, closed: false); f.cylinder(0, 0, y + 0.12, y + 0.17, 0.10, 0.10, sides, Mat.bark, Self.pole * 0.8, closed: false)
        for _ in 0..<(sides * 2) { let a = r(0, 6.28), o = V(cosf(a), 0, sinf(a)), s = V(-o.z, 0, o.x) * 0.02; f.tri(V(0, y + 0.12, 0) + o * 0.05 + s, V(0, y + 0.12, 0) + o * 0.05 - s, V(0, y + r(0.32, 0.5), 0) + o * r(0.08, 0.24), Mat.thatch, col * r(0.7, 1.1), hint: o) }
    }

    // MARK: Houses

    /// Any Stone Age dwelling for a plot; `grand` for the meeting house. `fine` adds the detail seen from close by.
    mutating func stoneAgeHome(_ w: Float, _ d: Float, grand: Bool = false, fine: Bool, yard: Bool = true) {
        let rad = simd_clamp(min(w, d) * 0.36, 1.5, grand ? 3.9 : 3.1), pickOne = r(); var front = rad
        switch trad {
        case .cold: if pickOne < 0.50 { hideTent(rad * 0.92, tall: true, fine) } else if pickOne < 0.75 { boneHouse(rad * 0.95, fine) } else { front = roundhouse(rad, long: 0, turf: true, fine) }
        case .arid: if pickOne < 0.68 { mudDome(rad * 0.95, fine) } else { hideTent(rad, tall: false, fine) }
        case .savanna: if pickOne < 0.55 { front = roundhouse(rad, long: 0, turf: false, fine) } else { beehive(rad * 0.95, fine) }
        case .tropical: if pickOne < 0.50 { beehive(rad, fine) } else { front = roundhouse(rad, long: grand || w > 8.5 ? min(2.6, w / 2 - rad) : 0, turf: false, fine) }
        case .temperate:
            if grand || (w > 7.6 && pickOne < 0.34) { front = roundhouse(min(rad, 2.7), long: max(0.8, min(grand ? 6 : 3, w / 2 - min(rad, 2.7) - 0.4)), turf: false, fine) }
            else if pickOne < 0.80 { front = roundhouse(rad, long: 0, turf: false, fine) } else if pickOne < 0.92 { beehive(rad * 0.95, fine) } else { hideTent(rad * 0.92, tall: true, fine) }
        }
        if yard { camp(front, w, d, fine) }; drape()      // huts are built on the slope as it lies
    }

    /// Low wall of woven saplings, usually daubed with mud, under a steep thatched cone. Returns how far the front stands out.
    private mutating func roundhouse(_ rad: Float, long: Float, turf: Bool, _ fine: Bool) -> Float {
        let h = r(1.30, 1.50), hw: Float = 0.44, da = asinf(hw / rad), seg = (fine ? 48 : 18) + (long > 0 ? 12 : 0), bare = !turf && chance(trad == .tropical ? 0.75 : 0.35), mud = turf ? rgb(0.15, 0.115, 0.07) : pick(Self.earths), posts = Float(fine ? 12 : 0), ph = r(0, 6), grass = trad == .tropical ? rgb(0.25, 0.215, 0.12) * r(0.85, 1.15) : pick(Self.grasses)
        if bare, fine {      // open wattle: withies woven in and out of the stakes
            let rows = 13; skin(rows: rows * 2, seg: seg, long: long, door: da, doorRows: rows * 2, mat: Mat.bark, { i, a in let row = i / 2, y = -0.3 + (h + 0.3) * (Float(row) + (i % 2 == 0 ? 0.04 : 0.96)) / Float(rows); return (rad + (row % 2 == 0 ? 1 : -1) * 0.030 * sinf(a * posts) + (i % 2 == 0 ? -0.012 : 0.012), y) }, { i, j in rgb(0.23, 0.165, 0.105) * ([0.55, 1.15][i % 2]) * (0.85 + 0.3 * Float((i / 2 * 5 + j / 9) % 4) / 3) })
        } else {
            let tone = (0..<8).map { _ in r(0.86, 1.1) }; skin(rows: 6, seg: seg, long: long, door: da, doorRows: 6, mat: turf ? Mat.soil : Mat.clay, { i, a in let y = [-1.5, 0.0, 0.3, 0.75, 1.15, h][i] as Float; return (rad + (i < 3 ? 0.10 - 0.03 * Float(i) : 0) + 0.035 * sinf(a * 7 + ph + y * 2) + 0.018 * sinf(a * 17 + y * 5), y) }, { i, j in mud * [0.5, 0.55, 0.78, 1, 1.02, 0.7][i] * tone[(j / 3 + i) % 8] })
        }
        if fine { let n = long > 0 ? 26 : 16; for i in 0..<n { let a = .pi / 2 + da + 0.12 + (2 * .pi - 2 * da - 0.24) * Float(i) / Float(n - 1), q = rad + (bare ? 0.02 : 0.045), x = cosf(a) * q + long * simd_clamp(cosf(a) * 1.5, -1, 1), z = sinf(a) * q; stick([V(x, -0.4, z), V(x + r(-0.02, 0.02), h * 0.6, z), V(x, h + 0.08, z)], 0.055, 0.045, Mat.bark, Self.pole * r(0.9, 1.5)) } }
        interior([(rad - 0.12, -0.4), (rad - 0.12, h * 0.95), (0.05, h + rad * 0.62)], long: long, door: da, doorRows: 1)
        doorway(hw, 1.36, rad + 0.05)
        let rise = rad * (trad == .tropical ? r(1.15, 1.35) : r(0.98, 1.18)), eave = h - (trad == .tropical ? 0.55 : 0.36)
        thatch(rad + 0.58, eave, 0.07, h + rise, bulge: rad * 0.05, courses: fine ? 7 : 4, long: long, lift: 1.52 - eave, seg: seg, col: turf ? rgb(0.17, 0.155, 0.075) : grass, fringe: fine)
        finial(h + rise, long: long, col: grass, sides: fine ? 9 : 5)
        if fine, long == 0 {      // poles that hold the thatch down in the wind
            let n = 9, turn = r(0, 0.6); for i in 0..<n { let a = turn + Float(i) / Float(n) * 2 * .pi, o = V(cosf(a), 0, sinf(a)); if o.z > 0.8 { continue }; func at(_ t: Float) -> V { let b = sinf(t * .pi) * rad * 0.05; return o * (rad + 0.58 + (0.07 - rad - 0.58) * t + b + 0.12) + V(0, eave + (h + rise - eave) * t + b * 0.55 + 0.03, 0) }; stick([at(0.10), at(0.4), at(0.7), at(0.97)], 0.028, 0.02, Mat.bark, Self.pole * 1.2, sides: 4) } }
        return rad + 0.55
    }
    /// Bent saplings thatched with grass or palm leaves right down to the ground.
    private mutating func beehive(_ rad: Float, _ fine: Bool) {
        let H = rad * r(1.15, 1.35), hw: Float = 0.42, top: Float = 1.25, da = asinf(hw / rad) * 1.08, n = fine ? 8 : 5, seg = fine ? 40 : 18, col = trad == .tropical ? rgb(0.23, 0.205, 0.115) * r(0.85, 1.2) : pick(Self.grasses), ph = r(0, 6)
        for k in 0..<n {      // courses follow a tall dome
            func at(_ t: Float) -> (Float, Float) { let a = t * .pi / 2; return (rad * powf(max(cosf(a), 0), 0.82), H * sinf(a)) }
            let a = at(Float(k) / Float(n)), b = at(min(1, Float(k + 1) / Float(n) + 0.04)), m = at((Float(k) + 0.52) / Float(n)), tone = r(0.82, 1.1), open = a.1 < top - 0.12, y0 = k == 0 ? Float(-0.8) : a.1 - 0.05
            let prof = [(a.0 - 0.10, y0 + 0.05), (a.0 + 0.07, y0), (a.0 + 0.085, a.1 + 0.08), (m.0 + 0.055, m.1 + 0.02), (max(b.0, 0.03) + 0.01, b.1)]
            skin(rows: 5, seg: seg, door: da, doorRows: open ? 5 : 0, mat: Mat.thatch, { i, an in (prof[i].0 * (1 + 0.018 * sinf(an * 5 + ph)), prof[i].1 + (i < 3 && k > 0 ? 0.03 * sinf(an * 13 + Float(k) * 2 + ph) + 0.02 * sinf(an * 29) : 0)) }, { i, j in col * tone * [0.3, 0.55, 0.9, 1.05, 0.72][i] * (0.92 + 0.16 * Float((j * 7 + k) % 5) / 4) })
            if fine { for _ in 0..<Int(a.0 * 30) { let an = r(0, 6.28); if open, abs(atan2f(cosf(an), sinf(an))) < da + 0.04 { continue }; let o = V(cosf(an), 0, sinf(an)), s = V(-o.z, 0, o.x) * r(0.02, 0.05), p = o * (a.0 + 0.075) + V(0, max(a.1 - 0.03, 0.1), 0); f.tri(p + s, p - s, p + o * r(0.01, 0.07) - V(0, r(0.05, 0.13), 0), Mat.thatch, col * r(0.45, 1.05), hint: o) } }
            if fine, k > 0, k % 2 == 0 { skin(rows: 2, seg: seg, door: da, doorRows: open ? 2 : 0, mat: Mat.bark, { i, an in (m.0 * (1 + 0.018 * sinf(an * 5 + ph)) + 0.082, m.1 + Float(i) * 0.035) }, { _, _ in Self.pole * 1.1 }) }      // ropes of twisted bark
        }
        interior((0...4).map { let a = Float($0) / 4 * .pi / 2; return (max(0.04, (rad - 0.16) * powf(max(cosf(a), 0), 0.9) - 0.02), $0 == 0 ? -0.3 : (H - 0.2) * sinf(a)) }, door: da, doorRows: 2); finial(H, long: 0, col: col, sides: fine ? 9 : 5)
        // A little arched porch.
        let z = rad + 0.10; for o in [Float(0), 0.16] { stick((0...8).map { let a = Float($0) / 8 * .pi; return V(cosf(a) * (hw + 0.05), sinf(a) * 0.42 + 0.85 - (($0 == 0 || $0 == 8) ? 1.2 : 0), z - o - 0.12 * sinf(a)) }, 0.05, 0.05, Mat.bark, Self.pole * 1.2, sides: fine ? 6 : 4) }
        doorway(hw - 0.03, 1.12, z - 0.10, lean: 0.14)
    }
    /// Hides stitched over a cone of poles, weighted with stones; low and wide in the desert.
    private mutating func hideTent(_ rad: Float, tall: Bool, _ fine: Bool) {
        let H = tall ? rad * r(1.35, 1.6) : rad * r(0.78, 0.9), n = fine ? 12 : 8, topR: Float = tall ? 0.17 : 0.34, da: Float = tall ? 0.24 : 0.22, seg = n * (fine ? 4 : 1), rows = fine ? 9 : 4, doorRow = fine ? 5 : 2, tones = (0..<24).map { _ in pick(Self.hides) * r(0.85, 1.2) }, ph = r(0, 6), step = Float.pi * 2 / Float(n)
        skin(rows: rows, seg: seg, door: da, doorRows: doorRow, mat: Mat.clay, { i, a in
            let t = i == 0 ? Float(0) : Float(i - 1) / Float(rows - 2), fold = powf(abs(sinf((a + ph) / step * .pi)), 0.8), q = (rad + (topR - rad) * t) * (1 - (fine ? 0.055 : 0.02) * fold * (1 - t * 0.5)) + (i == 0 ? 0.10 : 0)
            return (q, i == 0 ? -0.8 : 0.03 + H * t + 0.04 * sinf(a * 9 + ph) * (1 - t))
        }, { i, j in
            let patch = tones[(j / max(1, seg / 7) * 5 + (i + 1) / 3 * 3) % 24], seam: Float = fine && (j % max(1, seg / 7) == 0 || (i + 1) % 3 == 0) ? 0.66 : 1; return patch * seam * (i <= 1 ? 0.6 : i >= rows - 2 ? 0.42 : 1) })      // dirty hem, sooty smoke hole
        interior([(rad * 0.86, -0.1), (rad * 0.47, H * 0.5), (topR * 0.6, H * 0.90)], door: da, doorRows: 1)
        for i in 0..<n { let a = Float(i) * step - ph, o = V(cosf(a), 0, sinf(a)), over = tall ? r(0.18, 0.30) : r(0.05, 0.12), foot = o * (rad - 0.06), top = o * (topR - 0.03) + V(0, H, 0), dir = simd_normalize(top - foot); if o.z > cosf(da) { continue }; stick([foot + dir * (H * 0.72), top + dir * (H * over)], 0.036, 0.022, Mat.bark, Self.pole * r(1, 1.6), sides: fine ? 5 : 3) }
        f.cylinder(0, 0, H + 0.02, H + 0.09, topR * 0.95, topR * 0.8, fine ? 12 : 6, Mat.bark, rgb(0.20, 0.15, 0.09), closed: false)
        // Door flap thrown back, edges of the opening, and pins that close the front above it.
        let t = Float(doorRow - 1) / Float(rows - 2), y1 = 0.03 + H * t, q1 = rad + (topR - rad) * t, c = pick(Self.hides); func e(_ s: Float, _ q: Float, _ y: Float) -> V { V(sinf(da * s) * q, y, cosf(da * s) * q + 0.02) }
        for s in [Float(-1), 1] { stick([e(s, rad, -0.2), e(s, q1, y1 + 0.05)], 0.035, 0.03, Mat.bark, Self.pole * 1.3, sides: 4) }
        let s: Float = chance(0.5) ? 1 : -1, out = V(s * 0.62, 0, 0.12); f.quad(e(s, rad, 0.06), e(s, rad, 0.06) + out, e(s, q1, y1) + out * 0.35, e(s, q1, y1), Mat.clay, c * 1.25, hint: V(0, 0.2, 1)); f.quad(e(s, rad, 0.06) - V(0, 0, 0.02), e(s, rad, 0.06) + out - V(0, 0, 0.02), e(s, q1, y1) + out * 0.35 - V(0, 0, 0.02), e(s, q1, y1) - V(0, 0, 0.02), Mat.clay, c, hint: V(0, 0, -1))
        if fine { var y = y1 + 0.18; while y < H * 0.92 { let q = rad + (topR - rad) * (y / H) + 0.02; stick([V(-0.10, y, q), V(0.10, y + 0.01, q)], 0.011, 0.007, Mat.paint, Self.bone, sides: 4); y += 0.17 } }
        let stones = fine ? 17 : 7; for i in 0..<stones { let a = .pi / 2 + da + 0.12 + (2 * .pi - 2 * da - 0.24) * Float(i) / Float(stones - 1); stone(cosf(a) * (rad + 0.14), 0, sinf(a) * (rad + 0.14), r(0.13, 0.24)) }
    }
    /// Turf and skins over a frame of great bones, with tusks for a doorway, as on the mammoth steppe.
    private mutating func boneHouse(_ rad: Float, _ fine: Bool) {
        let H = rad * 0.80, hw: Float = 0.46, da = asinf(hw / rad) * 1.05, seg = fine ? 40 : 16, rows = fine ? 9 : 5, rise: (Int) -> Float = { H * sinf(Float($0 - 1) / Float(rows - 2) * .pi / 2) }, open = (1..<rows).first { rise($0) > 1.10 } ?? rows - 2, ph = r(0, 6), c = pick(Self.hides), tones = (0..<16).map { _ in r(0.75, 1.2) }
        skin(rows: rows, seg: seg, door: da, doorRows: open, mat: Mat.clay, { i, a in let t = i == 0 ? Float(0) : Float(i - 1) / Float(rows - 2) * .pi / 2; return (max(0.06, rad * powf(max(cosf(t), 0), 0.7)) * (1 + 0.035 * sinf(a * 5 + ph + t * 3) + 0.02 * sinf(a * 11 + t * 7)), i == 0 ? -0.9 : H * sinf(t)) }, { i, j in c * tones[(j / 5 + i / 2 * 5) % 16] * (i < 2 ? 0.55 : 1) })
        interior((0...4).map { let a = Float($0) / 4 * .pi / 2; return (max(0.04, (rad - 0.22) * powf(max(cosf(a), 0), 0.8)), $0 == 0 ? -0.3 : (H - 0.2) * sinf(a)) }, door: da, doorRows: 3)
        for s in [Float(-1), 1] { stick((0...9).map { let t = Float($0) / 9; return V(s * (hw + 0.16 + 0.20 * sinf(t * .pi) - 0.62 * t * t), -0.2 + 1.95 * t - 0.25 * t * t, rad * 0.98 + 0.28 * sinf(t * 2.6)) }, 0.105, 0.028, Mat.paint, Self.bone * r(0.85, 1.1), sides: fine ? 8 : 5) }
        // Jawbones and long bones heaped against the foot of the wall, ribs over the top.
        for i in 0..<(fine ? 22 : 8) { let a = .pi / 2 + da + 0.22 + (2 * .pi - 2 * da - 0.44) * Float(i) / Float(fine ? 21 : 7), o = V(cosf(a), 0, sinf(a)), s = V(-o.z, 0, o.x) * r(-0.25, 0.25), q = o * (rad + 0.16); stick([q + s - V(0, 0.1, 0), q + V(0, 0.38, 0) - o * 0.02, q - s * 0.6 + V(0, r(0.7, 0.95), 0) - o * 0.20], 0.085, 0.06, Mat.paint, Self.bone * r(0.65, 1.05), sides: fine ? 6 : 4) }
        if fine { for i in 0..<7 { let a = Float(i) / 7 * 2 * .pi + ph; if sinf(a) > 0.75 { continue }; stick((0...5).map { let t = (0.30 + 0.62 * Float($0) / 5) * .pi / 2; return V(cosf(a) * rad * powf(cosf(t), 0.7) * 1.03, H * sinf(t) + 0.05, sinf(a) * rad * powf(cosf(t), 0.7) * 1.03) }, 0.05, 0.03, Mat.paint, Self.bone * r(0.7, 1), sides: 5) } }
        let q = rad * powf(max(cosf(Float(open - 1) / Float(rows - 2) * .pi / 2), 0), 0.7); doorway(hw - 0.05, rise(open) - 0.03, rad + 0.04, lean: max(0.06, rad - q))
    }
    /// Field stones below, hand-shaped mud above: the round houses of the first desert farmers.
    private mutating func mudDome(_ rad: Float, _ fine: Bool) {
        let base = r(0.45, 0.7), H = base + rad * r(0.78, 0.95), hw: Float = 0.42, da = asinf(hw / rad) * 1.04, seg = fine ? 40 : 18, ph = r(0, 6), m = pick([rgb(0.42, 0.31, 0.20), rgb(0.47, 0.36, 0.24), rgb(0.37, 0.27, 0.175)]), rows = fine ? 11 : 6, tones = (0..<16).map { _ in r(0.9, 1.08) }, rise: (Int) -> Float = { H * sinf(Float($0 - 1) / Float(rows - 2) * .pi / 2) }, open = (1..<rows).first { rise($0) > 1.12 } ?? rows - 2
        skin(rows: rows, seg: seg, door: da, doorRows: open, mat: Mat.clay, { i, a in
            if i == 0 { return (rad, -1.2) }; let t = Float(i - 1) / Float(rows - 2), y = H * sinf(t * .pi / 2), q = rad * powf(max(cosf(t * .pi / 2), 0), 0.62); return (max(q, 0.20) * (1 + 0.012 * sinf(a * 4 + ph) + 0.010 * sinf(a * 9 + y * 4)), y) }, { i, j in m * tones[(j / 4 + i * 3) % 16] * (i >= rows - 2 ? 0.45 : i < 2 ? 0.75 : 1) })
        interior((0...4).map { let a = Float($0) / 4 * .pi / 2; return (max(0.04, (rad - 0.20) * powf(max(cosf(a), 0), 0.72)), $0 == 0 ? -0.3 : (H - 0.2) * sinf(a)) }, door: da, doorRows: 2); f.cylinder(0, 0, H - 0.05, H + 0.03, 0.27, 0.22, 12, Mat.clay, m * 0.7, cap: Mat.paint, capCol: Self.soot)
        let n = fine ? 30 : 12; for c in 0..<(fine ? 3 : 1) { for i in 0..<n { let a = .pi / 2 + da + 0.10 + (2 * .pi - 2 * da - 0.2) * (Float(i) + (c % 2 == 0 ? 0 : 0.5)) / Float(n); if a > .pi * 2.5 - da - 0.08 { continue }; stone(cosf(a) * (rad + 0.04), Float(c) * 0.21, sinf(a) * (rad + 0.04), r(0.19, 0.27) - Float(c) * 0.02, rgb(0.37, 0.30, 0.22) * r(0.75, 1.15)) } }
        if fine { for i in 0..<14 { let a = Float(i) / 14 * 2 * .pi + ph, t: Float = 0.66, q = rad * powf(cosf(t * .pi / 2), 0.62), o = V(cosf(a), 0.35, sinf(a)); stick([V(cosf(a) * q * 0.9, H * sinf(t * .pi / 2) - 0.03, sinf(a) * q * 0.9), V(cosf(a) * q, H * sinf(t * .pi / 2), sinf(a) * q) + o * 0.20], 0.032, 0.026, Mat.bark, Self.pole * 1.5, sides: 5) } }      // ends of the roof sticks
        let q = rad * powf(max(cosf(Float(open - 1) / Float(rows - 2) * .pi / 2), 0), 0.62); doorway(hw - 0.02, rise(open) - 0.04, rad + 0.05, lean: max(0.06, rad - q))
    }

    // MARK: Life around the hut

    /// Hearth, drying hides, firewood and tools in front of the house.
    private mutating func camp(_ front: Float, _ w: Float, _ d: Float, _ fine: Bool) {
        let side: Float = chance(0.5) ? 1 : -1, x = side * min(1.45, w / 2 - 0.8), z = front + 1.0; if fine || chance(0.4) { hearth(x, z, fine) }; if !fine { return }
        let q = -side * min(w / 2 - 0.7, front * 0.80 + 0.5), z1 = min(front + 0.35, d / 2 + 0.6)
        switch Int(r(0, 3.99)) {
        case 0: hideRack(q, z1)
        case 1: firewood(q, z1 - 0.2); basket(q + side * 0.9, z1 + 0.25)
        case 2: pegged(q, z1 + 0.4)
        default: basket(q, z1); basket(q + side * 0.5, z1 + 0.32); quern(q + side * 0.2, z1 + 0.95)
        }
    }
    private mutating func hearth(_ x: Float, _ z: Float, _ fine: Bool) {
        let n = fine ? 10 : 6; for i in 0..<12 { let a = Float(i) / 12 * 2 * .pi, b = Float(i + 1) / 12 * 2 * .pi; f.tri(V(x, 0.045, z), V(x + cosf(a) * 0.5, 0.02, z + sinf(a) * 0.5), V(x + cosf(b) * 0.5, 0.02, z + sinf(b) * 0.5), Mat.soil, rgb(0.055, 0.05, 0.047), hint: V(0, 1, 0)) }
        for i in 0..<n { let a = Float(i) / Float(n) * 2 * .pi; stone(x + cosf(a) * 0.50, 0, z + sinf(a) * 0.50, r(0.11, 0.17), rgb(0.17, 0.16, 0.15) * r(0.7, 1.3)) }
        for i in 0..<5 { let a = Float(i) / 5 * 2 * .pi + r(0, 0.5), o = V(cosf(a), 0, sinf(a)); stick([V(x, 0.05, z) + o * 0.42, V(x, 0.24, z) - o * 0.04], 0.045, 0.03, Mat.bark, rgb(0.055, 0.04, 0.03)) }
        for _ in 0..<(fine ? 7 : 2) { let a = r(0, 6.28), q = r(0, 0.17); f.dome(x + cosf(a) * q, 0.06, z + sinf(a) * q, V(repeating: r(0.03, 0.055)), 0, 1.6, 5, 2, Mat.emissive, rgb(1, 0.30, 0.06), e: 3) }
    }
    private mutating func hideRack(_ x: Float, _ z: Float) {
        let W: Float = 0.8, H: Float = 1.55, c = pick(Self.hides); for s in [Float(-1), 1] { for k in [Float(-1), 1] { stick([V(x + s * W, -0.2, z + k * 0.36), V(x + s * W, H + 0.16, z - k * 0.07)], 0.032, 0.024, Mat.bark, Self.pole * 1.4) } }
        stick([V(x - W - 0.2, H, z), V(x + W + 0.2, H + 0.03, z)], 0.03, 0.026, Mat.bark, Self.pole * 1.3); var prev: [V] = []
        for i in 0...7 { let t = Float(i) / 7, px = x - W * 0.82 + W * 1.64 * t, low = H - 0.80 - 0.22 * sinf(t * .pi) - (i == 0 || i == 7 ? 0.16 : 0) + r(-0.05, 0.05), b = 0.05 * sinf(t * 8), q = [V(px, H + 0.03, z + 0.035), V(px, (H + low) / 2, z + 0.05 + b), V(px, low, z + 0.05 + b * 1.4)]
            if i > 0 { for k in 0..<2 { let kk = c * (k == 0 ? 1.0 : 0.93); f.quad(prev[k], q[k], q[k + 1], prev[k + 1], Mat.clay, kk, hint: V(0, 0, 1)); let o = V(0, 0, 0.012); f.quad(prev[k] - o, q[k] - o, q[k + 1] - o, prev[k + 1] - o, Mat.clay, kk * 1.5, hint: V(0, 0, -1)) } }; prev = q }
    }
    private mutating func pegged(_ x: Float, _ z: Float) {      // a skin stretched out to dry on the ground
        let c = pick(Self.hides) * 1.35, n = 14, a0 = r(0, 6), k: [Float] = [1.25, 0.86, 0.80, 0.92, 1.22, 0.9, 0.95, 1.22, 0.92, 0.80, 0.86, 1.25, 1.0, 1.0]; func p(_ i: Int, _ s: Float) -> V { let a = a0 + Float(i % n) / Float(n) * 2 * .pi, q = 0.66 * k[i % n] * s; return V(x + cosf(a) * q, 0.05, z + sinf(a) * q * 0.8) }
        for i in 0..<n { f.tri(V(x, 0.06, z), p(i, 0.7), p(i + 1, 0.7), Mat.clay, c, hint: V(0, 1, 0)); f.quad(p(i, 0.7), p(i, 1), p(i + 1, 1), p(i + 1, 0.7), Mat.clay, c * 0.7, hint: V(0, 1, 0)); if k[i] >= 0.95 { let q = p(i, 1.02); stick([q - V(0, 0.1, 0), q + V(0, 0.13, 0)], 0.016, 0.02, Mat.bark, Self.pole * 1.6, sides: 4) } }
    }
    mutating func firewood(_ x: Float, _ z: Float) {
        for row in 0..<4 { for i in 0..<(6 - row) { let y = 0.06 + Float(row) * 0.095, q = z + (Float(i) - Float(5 - row) / 2) * 0.12, l = r(0.42, 0.6); stick([V(x - l, y, q + r(-0.03, 0.03)), V(x, y + r(0, 0.02), q), V(x + l * r(0.8, 1), y, q + r(-0.03, 0.03))], r(0.04, 0.056), r(0.03, 0.045), Mat.bark, Self.pole * r(0.9, 1.7)) } }
    }
    mutating func basket(_ x: Float, _ z: Float) {
        let R = r(0.19, 0.27), H = r(0.26, 0.42), c = rgb(0.30, 0.215, 0.115) * r(0.8, 1.15), n = 16, rows = 7
        func p(_ i: Int, _ j: Int) -> V { let t = Float(i) / Float(rows), a = Float(j) / Float(n) * 2 * .pi, q = R * (0.72 + 0.42 * sinf(t * 2.0)) + ((i + j) % 2 == 0 ? 0.010 : -0.010); return V(x + cosf(a) * q, H * t, z + sinf(a) * q) }
        for i in 0..<rows { for j in 0..<n { let o = (p(i, j) - V(x, 0, z)) * V(1, 0, 1); f.quad(p(i, j), p(i, j + 1), p(i + 1, j + 1), p(i + 1, j), Mat.thatch, c * ((i + j) % 2 == 0 ? 1.12 : 0.74), hint: o) } }
        let fill = pick([rgb(0.20, 0.035, 0.04), rgb(0.30, 0.21, 0.11), rgb(0.17, 0.12, 0.07), rgb(0.10, 0.045, 0.10)]); for j in 0..<n { f.tri(V(x, H * 0.80, z), p(rows, j), p(rows, j + 1), Mat.soil, fill * 0.5, hint: V(0, 1, 0)) }
        for _ in 0..<18 { let a = r(0, 6.28), q = R * 0.85 * sqrtf(r()); f.dome(x + cosf(a) * q, H * 0.86, z + sinf(a) * q, V(repeating: r(0.028, 0.042)), 0, 1.8, 5, 2, Mat.paint, fill * r(0.7, 1.4)) }
    }
    private mutating func quern(_ x: Float, _ z: Float) { stone(x, 0, z, 0.27, rgb(0.33, 0.31, 0.28)); stone(x + 0.04, 0.17, z, 0.09, rgb(0.22, 0.21, 0.20)) }
}
